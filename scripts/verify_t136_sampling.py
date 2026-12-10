# -*- coding: utf-8 -*-
"""T136 抽样复核（P019）：验证三类名单的频次、订阅状态、母语、双十一排除。
抽样结果只打印到 stdout，不落文件。
"""
from __future__ import annotations

import random
import sys
from collections import defaultdict
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from db import query

ROOT = Path(__file__).resolve().parents[1]
SQL_PATH = ROOT / "sql" / "reports" / "query_promo_3cohorts_6lang_20261123.sql"
sql = SQL_PATH.read_text(encoding="utf-8")
cte = sql.split("SELECT\n  '高频免费用户' AS cohort_label")[0]

cols, rows = query(sql)
idx = {c: i for i, c in enumerate(cols)}
by = defaultdict(list)
for r in rows:
    by[r[idx["cohort_label"]]].append(r)

random.seed(42)
sample_hf = []
for lang in sorted({r[idx["native_language"]] for r in by["高频免费用户"]}):
    pool = [r for r in by["高频免费用户"] if r[idx["native_language"]] == lang]
    sample_hf.extend(random.sample(pool, min(2, len(pool))))
sample_paid = by["月费用户"][:10] + by["年费到期用户"][:]
all_ids = [r[idx["userid"]] for r in rows]
hf_ids = [r[idx["userid"]] for r in sample_hf]
paid_ids = [r[idx["userid"]] for r in sample_paid]

fails = []


def check(cond: bool, msg: str) -> None:
    print(("PASS " if cond else "FAIL ") + msg)
    if not cond:
        fails.append(msg)


# ① 高频免费样本：翻译次数 + 非在效 + 母语
idlist = ",".join(str(x) for x in hf_ids)
c2, r2 = query(
    cte
    + "SELECT t.userid, t.c30, l.native_language, a.userid AS active_uid, "
    "am.userid AS m_uid, ay.userid AS y_uid "
    "FROM translate_cnt t JOIN lang l ON t.userid=l.userid "
    "LEFT JOIN active_now a ON t.userid=a.userid "
    "LEFT JOIN active_monthly am ON t.userid=am.userid "
    "LEFT JOIN active_yearly_expiring ay ON t.userid=ay.userid "
    f"WHERE t.userid IN ({idlist})"
)
v = {int(x[0]): (int(x[1]), x[2], x[3], x[4], x[5]) for x in r2}
for r in sample_hf:
    uid = r[idx["userid"]]
    got = v.get(uid)
    check(
        got is not None
        and got[0] == r[idx["translate_cnt_30d"]]
        and got[1] == r[idx["native_language"]]
        and all(g is None for g in got[2:]),
        f"高频 uid={uid} 次数={r[idx['translate_cnt_30d']]} 母语={r[idx['native_language']]} 非在效且不在付费名单",
    )

# ② 付费样本（月费前10 + 年费全量）：订单类型 + 到期 + 双十一订单 + 母语
idlist = ",".join(str(x) for x in paid_ids)
order_sql = f"""
SELECT userid,
       MAX(CASE WHEN dateperiod='monthly' THEN cover_end END) AS m_ce,
       MAX(CASE WHEN dateperiod='yearly' THEN cover_end END) AS y_ce,
       MAX(cover_end) AS last_ce,
       COUNT(*) AS n_orders,
       SUM(CASE WHEN bj_ts >= TIMESTAMP '2026-11-02 00:00:00' AND bj_ts < TIMESTAMP '2026-11-16 00:00:00' THEN 1 ELSE 0 END) AS d11_orders
FROM (
  SELECT userid,
         DATEADD(day, COALESCE(subscriptionday,0), createtime) AS cover_end,
         LOWER(COALESCE(dateperiod,'')) AS dateperiod,
         date_add(hour,8,createtime) AS bj_ts
  FROM immdata.imt_subscriptiongoodsorder
  WHERE COALESCE(isdeleted,0)=0 AND orderstatus='finished' AND userid IN ({idlist})
    AND (COALESCE(amountpaid,0)>0
         OR CAST(subscriptiongoodssnap AS STRING) LIKE '%\"SubscriptionType\":\"onetime%'
         OR LOWER(COALESCE(ordertype,''))='code')
) t GROUP BY userid
"""
c3, r3 = query(order_sql)
ov = {int(x[0]): x[1:] for x in r3}
for r in sample_paid:
    uid = r[idx["userid"]]
    lab, mt, lang, exp = (
        r[idx["cohort_label"]],
        r[idx["member_type"]],
        r[idx["native_language"]],
        r[idx["expire_time"]],
    )
    got = ov.get(uid)
    ok = got is not None and str(got[2]).startswith(str(exp)[:19]) and got[4] == 0
    ok = ok and ((mt == "月费" and got[0] is not None) or (mt == "年费" and got[1] is not None))
    ok = ok and str(exp)[:19] <= "2026-11-25 23:59:59"
    check(ok, f"{lab} uid={uid} {mt} 到期={exp} 双十一订单={got[4] if got else 'NA'} 母语={lang}")

# ③ 双十一排除：抽 10 个双十一付费用户，确认不在输出
# 单独查订单表：Databend 只引用 double11_buyers 单个 CTE 会触发物化列缺失 bug
c4, r4 = query(
    "SELECT userid FROM immdata.imt_subscriptiongoodsorder "
    "WHERE COALESCE(isdeleted,0)=0 AND orderstatus='finished' AND userid IS NOT NULL "
    "AND date_add(hour,8,createtime) >= TIMESTAMP '2026-11-02 00:00:00' "
    "AND date_add(hour,8,createtime) < TIMESTAMP '2026-11-16 00:00:00' "
    "AND COALESCE(amountpaid,0)>0 GROUP BY userid ORDER BY userid LIMIT 10"
)
b11 = [int(x[0]) for x in r4]
check(not (set(b11) & set(all_ids)), f"双十一付费样本 {b11} 均未出现在输出名单")

# ④ 三类互斥 + 邮箱
check(len(set(all_ids)) == len(all_ids), f"输出 userid 唯一：{len(all_ids)} 行 / {len(set(all_ids))} 人")
for lab in ("高频免费用户", "月费用户", "年费到期用户"):
    ne = sum(1 for r in by[lab] if r[idx["email"]] not in (None, ""))
    print(f"INFO {lab}: {len(by[lab])} 人，有邮箱 {ne}")

print("FAILED:", len(fails))
if fails:
    sys.exit(1)
