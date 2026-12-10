# -*- coding: utf-8 -*-
"""T136 补充核查：当前有效会员 vs 已过期会员（六国 + 排除双十一范围）。

口径与定稿 SQL 一致：每 userid 取 MAX(cover_end) 那笔订单的 dateperiod，
asof = 2026-11-23 14:00:00，cover_end = createtime + subscriptionday。
"""
from __future__ import annotations

import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))
from scripts.db import query  # noqa: E402

SQL_PATH = ROOT / "sql" / "reports" / "query_promo_3cohorts_6lang_20261123.sql"
sql = SQL_PATH.read_text(encoding="utf-8")
mc = sql.split("user_cover AS (")[0]

BASE = mc + """
user_cover AS (SELECT userid, MAX(cover_end) AS last_cover_end FROM member_cover GROUP BY userid),
last_order AS (
  SELECT uc.userid, uc.last_cover_end, m.dateperiod
  FROM user_cover uc
  JOIN member_cover m ON m.userid = uc.userid AND m.cover_end = uc.last_cover_end
),
lang AS (
  SELECT CAST(userid AS BIGINT) AS userid, LOWER(native_language) AS native_language
  FROM (
    SELECT userid, native_language,
           ROW_NUMBER() OVER (PARTITION BY userid ORDER BY SUM(COALESCE(cnt,0)) DESC, native_language) AS rn
    FROM immdata.imm_device_native_language
    WHERE userid IS NOT NULL AND CAST(userid AS STRING)<>'' AND native_language IS NOT NULL AND native_language<>''
    GROUP BY userid, native_language
  ) t WHERE rn=1 AND LOWER(native_language) IN ('ja','ko','en','fr','de','es')
),
d11 AS (
  SELECT DISTINCT userid FROM immdata.imt_subscriptiongoodsorder
  WHERE COALESCE(isdeleted,0)=0 AND orderstatus='finished' AND userid IS NOT NULL
    AND date_add(hour,8,createtime) >= TIMESTAMP '2026-11-02 00:00:00'
    AND date_add(hour,8,createtime) <  TIMESTAMP '2026-11-16 00:00:00'
    AND (COALESCE(amountpaid,0)>0
         OR CAST(subscriptiongoodssnap AS STRING) LIKE '%"SubscriptionType":"onetime%'
         OR LOWER(COALESCE(ordertype,''))='code')
),
scoped AS (
  SELECT lo.userid, lo.last_cover_end, lo.dateperiod
  FROM last_order lo
  JOIN lang l ON lo.userid=l.userid
  LEFT JOIN d11 ON lo.userid=d11.userid
  WHERE d11.userid IS NULL
)
"""

# ① 全站（不受六国/双十一限制）
ALL_SCOPE = (
    mc.rstrip().rstrip(",")
    + ",\nuser_cover AS (SELECT userid, MAX(cover_end) AS last_cover_end FROM member_cover GROUP BY userid)\n"
)
c, r = query(
    ALL_SCOPE
    + """SELECT CASE WHEN last_cover_end >= TIMESTAMP '2026-11-23 14:00:00' THEN '当前有效' ELSE '已过期' END AS status,
       CASE WHEN dateperiod='monthly' THEN '月费' WHEN dateperiod='yearly' THEN '年费' ELSE '其它(day/空等)' END AS mtype,
       COUNT(DISTINCT userid) AS users
FROM (SELECT uc.userid, uc.last_cover_end, m.dateperiod
      FROM user_cover uc JOIN member_cover m ON m.userid=uc.userid AND m.cover_end=uc.last_cover_end) t
GROUP BY 1,2 ORDER BY 1,2"""
)
print("【全站】有效/过期 × 会员类型:")
print(c)
for x in r:
    print(x)

# ② 六国 + 排除双十一
c, r = query(
    BASE
    + """SELECT CASE WHEN last_cover_end >= TIMESTAMP '2026-11-23 14:00:00' THEN '当前有效' ELSE '已过期' END AS status,
       CASE WHEN dateperiod='monthly' THEN '月费' WHEN dateperiod='yearly' THEN '年费' ELSE '其它(day/空等)' END AS mtype,
       COUNT(DISTINCT userid) AS users
FROM scoped GROUP BY 1,2 ORDER BY 1,2"""
)
print("\n【六国+排除双十一】有效/过期 × 会员类型:")
print(c)
for x in r:
    print(x)

# ③ 有效会员里，到期<=11/25（在名单内）vs >11/25（名单外）
c, r = query(
    BASE
    + """SELECT CASE WHEN dateperiod='monthly' THEN '月费' WHEN dateperiod='yearly' THEN '年费' ELSE '其它' END AS mtype,
       SUM(CASE WHEN last_cover_end <= TIMESTAMP '2026-11-25 23:59:59' THEN 1 ELSE 0 END) AS expire_le_1125,
       SUM(CASE WHEN last_cover_end >  TIMESTAMP '2026-11-25 23:59:59' THEN 1 ELSE 0 END) AS expire_gt_1125
FROM scoped WHERE last_cover_end >= TIMESTAMP '2026-11-23 14:00:00'
GROUP BY 1 ORDER BY 1"""
)
print("\n【六国+排除双十一】当前有效会员：到期<=11/25 vs >11/25:")
print(c)
for x in r:
    print(x)
