# -*- coding: utf-8 -*-
"""T136 口径核查：多次购买用户的「到期」取哪一笔。

对比两种口径：
  A. 当前 SQL 用的 MAX(cover_end) —— 覆盖结束时间最晚的那笔订单
  B. 用户问的「最后一次购买」= MAX(createtime) —— 下单时间最晚的那笔订单
cover_end = createtime + subscriptionday，两者在混买月费/年费时可能分叉。

范围与 T136 已交付 SQL 完全一致（member_cover 同一 CTE、同一过滤条件）。
"""
from __future__ import annotations

import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))
from scripts.db import query  # noqa: E402

SQL_PATH = ROOT / "sql" / "reports" / "query_promo_3cohorts_6lang_20261123.sql"
sql = SQL_PATH.read_text(encoding="utf-8")
mc = sql.split("user_cover AS (")[0]  # WITH member_cover AS (...),

COMPARE = mc + """
last_purchase AS (
  SELECT userid, createtime, cover_end, dateperiod
  FROM (
    SELECT userid, createtime, cover_end, dateperiod,
           ROW_NUMBER() OVER (PARTITION BY userid ORDER BY createtime DESC, cover_end DESC) AS rn
    FROM member_cover
  ) t WHERE rn = 1
),
last_cover AS (
  SELECT userid, createtime AS buy_ts, cover_end, dateperiod
  FROM (
    SELECT userid, createtime, cover_end, dateperiod,
           ROW_NUMBER() OVER (PARTITION BY userid ORDER BY cover_end DESC, createtime DESC) AS rn
    FROM member_cover
  ) t WHERE rn = 1
),
joined AS (
  SELECT lp.userid,
         lp.createtime AS last_buy_ts, lp.cover_end AS last_buy_end, lp.dateperiod AS last_buy_dp,
         lc.buy_ts AS cover_buy_ts, lc.cover_end AS cover_end, lc.dateperiod AS cover_dp
  FROM last_purchase lp JOIN last_cover lc ON lp.userid = lc.userid
)
"""

# ① 全局分叉统计
cols, rows = query(
    COMPARE
    + """SELECT COUNT(*) AS users,
       SUM(CASE WHEN last_buy_end = cover_end THEN 1 ELSE 0 END) AS end_same,
       SUM(CASE WHEN last_buy_end <> cover_end THEN 1 ELSE 0 END) AS end_diff,
       SUM(CASE WHEN last_buy_dp = cover_dp THEN 1 ELSE 0 END) AS dp_same,
       SUM(CASE WHEN last_buy_dp <> cover_dp THEN 1 ELSE 0 END) AS dp_diff
FROM joined"""
)
print("全局（member_cover 范围内付费用户）:", cols, rows)

# ② 分叉样例：最后买的和到期最晚的不是同一笔
cols, rows = query(
    COMPARE
    + """SELECT userid, last_buy_ts, last_buy_end, last_buy_dp,
       cover_buy_ts, cover_end, cover_dp
FROM joined WHERE last_buy_end <> cover_end OR last_buy_dp <> cover_dp
ORDER BY userid LIMIT 12"""
)
print("\n分叉样例（最后下单 vs 到期最晚）:")
print(cols)
for r in rows:
    print(r)

# ③ 已交付名单中的分叉：先用定稿 SQL 取付费用户，再对比
cols, rows = query(sql)
idx = {c: i for i, c in enumerate(cols)}
paid_ids = [
    r[idx["userid"]]
    for r in rows
    if r[idx["cohort_label"]] in ("月费用户", "年费到期用户")
]
idlist = ",".join(str(x) for x in paid_ids)
print(f"\n已交付付费名单 {len(paid_ids)} 人（月费+年费）")
cols, rows = query(
    COMPARE
    + f"""SELECT COUNT(*) AS users,
       SUM(CASE WHEN last_buy_end = cover_end THEN 1 ELSE 0 END) AS end_same,
       SUM(CASE WHEN last_buy_end <> cover_end THEN 1 ELSE 0 END) AS end_diff,
       SUM(CASE WHEN last_buy_dp = cover_dp THEN 1 ELSE 0 END) AS dp_same,
       SUM(CASE WHEN last_buy_dp <> cover_dp THEN 1 ELSE 0 END) AS dp_diff,
       SUM(CASE WHEN last_buy_end <= TIMESTAMP '2026-11-25 23:59:59' THEN 1 ELSE 0 END) AS last_buy_end_le_1125
FROM joined WHERE userid IN ({idlist})"""
)
print("交付名单内对比:", cols, rows)

cols, rows = query(
    COMPARE
    + f"""SELECT j.userid, j.last_buy_ts, j.last_buy_end, j.last_buy_dp,
       j.cover_buy_ts, j.cover_end, j.cover_dp
FROM joined j WHERE j.userid IN ({idlist})
  AND (j.last_buy_end <> j.cover_end OR j.last_buy_dp <> j.cover_dp)
ORDER BY j.userid LIMIT 12"""
)
print("\n交付名单内分叉样例:")
print(cols)
for r in rows:
    print(r)
