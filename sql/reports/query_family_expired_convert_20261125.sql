-- T146 到期家庭用户转付费（总额 + 分会员类型）
-- 留档：docs/tasks/query_family_expired_convert_20261125.md
-- 口径：家庭版 = 付费 family/onetime_family 单（sd 恒 365）；到期锚点 = MAX(createtime+sd) < asof，
--       无下限；转化 = 该锚点之后至 asof 的任意付费单（P013 全类型）；主体 userid。
-- 只读 immdata。asof = 2026-11-25 00:00:00（固定锚点）。

-- ===== Q1 总览：到期家庭用户数 / 转化人数 / 转化率 =====
WITH paid AS (
  SELECT userid, createtime,
         DATEADD(day, COALESCE(subscriptionday,0), createtime) AS cover_end,
         LOWER(COALESCE(subscriptiontype,'')) AS st,
         LOWER(COALESCE(dateperiod,'')) AS dp,
         LOWER(COALESCE(membership,'')) AS mem
  FROM immdata.imt_subscriptiongoodsorder
  WHERE COALESCE(isdeleted,0)=0 AND orderstatus='finished' AND userid IS NOT NULL
    AND (COALESCE(amountpaid,0)>0
         OR CAST(subscriptiongoodssnap AS STRING) LIKE '%"SubscriptionType":"onetime%'
         OR LOWER(COALESCE(ordertype,''))='code')
),
fam AS (SELECT * FROM paid WHERE st IN ('family','onetime_family')),
fam_expiry AS (
  SELECT userid, MAX(cover_end) AS fam_end FROM fam GROUP BY userid
),
cohort AS (
  SELECT userid, fam_end FROM fam_expiry WHERE fam_end < TIMESTAMP '2026-11-25 00:00:00'
),
conv AS (
  SELECT DISTINCT c.userid
  FROM cohort c
  JOIN paid p ON p.userid = c.userid
   AND p.createtime > c.fam_end
   AND p.createtime < TIMESTAMP '2026-11-25 00:00:00'
)
SELECT
  (SELECT COUNT(*) FROM cohort) AS expired_family_users,
  (SELECT COUNT(*) FROM conv)   AS converted_users,
  ROUND(100.0 * (SELECT COUNT(*) FROM conv) / NULLIF((SELECT COUNT(*) FROM cohort),0), 2) AS conv_rate_pct;

-- ===== Q2 分会员类型（去重 userid，一人可多桶 ⇒ 各桶之和 ≥ 转化总数）=====
WITH paid AS (
  SELECT userid, createtime,
         DATEADD(day, COALESCE(subscriptionday,0), createtime) AS cover_end,
         LOWER(COALESCE(subscriptiontype,'')) AS st
  FROM immdata.imt_subscriptiongoodsorder
  WHERE COALESCE(isdeleted,0)=0 AND orderstatus='finished' AND userid IS NOT NULL
    AND (COALESCE(amountpaid,0)>0
         OR CAST(subscriptiongoodssnap AS STRING) LIKE '%"SubscriptionType":"onetime%'
         OR LOWER(COALESCE(ordertype,''))='code')
),
fam_expiry AS (
  SELECT userid, MAX(cover_end) AS fam_end
  FROM paid WHERE st IN ('family','onetime_family') GROUP BY userid
),
cohort AS (SELECT userid, fam_end FROM fam_expiry WHERE fam_end < TIMESTAMP '2026-11-25 00:00:00'),
conv_orders AS (
  SELECT c.userid,
         CASE
           WHEN p.st IN ('monthly','onetime_dogpay_monthly') THEN 'Pro月费'
           WHEN p.st IN ('yearly','onetime_yearly','onetime_dogpay_yearly') THEN 'Pro年费'
           WHEN p.st = 'two_yearly' THEN 'Pro两年'
           WHEN p.st IN ('max_monthly','onetime_dogpay_max_monthly') THEN 'Max月费'
           WHEN p.st IN ('max_yearly','onetime_max_yearly','onetime_dogpay_max_yearly') THEN 'Max年费'
           WHEN p.st IN ('family','onetime_family') THEN '家庭版'
           WHEN p.st LIKE 'onetime_%day' OR p.st IN ('max_onetime_7day','onetime_max_7day') THEN '短期卡'
           WHEN p.st LIKE 'package_%' THEN '加购包'
           WHEN p.st LIKE 'team_%' THEN '团队版'
           ELSE '其它:' || p.st
         END AS member_type
  FROM cohort c
  JOIN paid p ON p.userid=c.userid AND p.createtime>c.fam_end
                AND p.createtime<TIMESTAMP '2026-11-25 00:00:00'
)
SELECT member_type, COUNT(DISTINCT userid) AS users, COUNT(*) AS orders
FROM conv_orders GROUP BY member_type ORDER BY users DESC, orders DESC;

-- ===== Q3 互斥口径：按「到期后第一笔付费单」类型分桶（每桶互斥，和=转化总数）=====
WITH paid AS (
  SELECT userid, createtime,
         DATEADD(day, COALESCE(subscriptionday,0), createtime) AS cover_end,
         LOWER(COALESCE(subscriptiontype,'')) AS st
  FROM immdata.imt_subscriptiongoodsorder
  WHERE COALESCE(isdeleted,0)=0 AND orderstatus='finished' AND userid IS NOT NULL
    AND (COALESCE(amountpaid,0)>0
         OR CAST(subscriptiongoodssnap AS STRING) LIKE '%"SubscriptionType":"onetime%'
         OR LOWER(COALESCE(ordertype,''))='code')
),
fam_expiry AS (
  SELECT userid, MAX(cover_end) AS fam_end
  FROM paid WHERE st IN ('family','onetime_family') GROUP BY userid
),
cohort AS (SELECT userid, fam_end FROM fam_expiry WHERE fam_end < TIMESTAMP '2026-11-25 00:00:00'),
first_conv AS (
  SELECT userid, st, createtime,
         ROW_NUMBER() OVER (PARTITION BY userid ORDER BY createtime ASC, st ASC) AS rn
  FROM (
    SELECT c.userid, p.st, p.createtime
    FROM cohort c JOIN paid p ON p.userid=c.userid AND p.createtime>c.fam_end
                  AND p.createtime<TIMESTAMP '2026-11-25 00:00:00'
  ) x
)
SELECT
  CASE
    WHEN st IN ('monthly','onetime_dogpay_monthly') THEN 'Pro月费'
    WHEN st IN ('yearly','onetime_yearly','onetime_dogpay_yearly') THEN 'Pro年费'
    WHEN st = 'two_yearly' THEN 'Pro两年'
    WHEN st IN ('max_monthly','onetime_dogpay_max_monthly') THEN 'Max月费'
    WHEN st IN ('max_yearly','onetime_max_yearly','onetime_dogpay_max_yearly') THEN 'Max年费'
    WHEN st IN ('family','onetime_family') THEN '家庭版'
    WHEN st LIKE 'onetime_%day' OR st IN ('max_onetime_7day','onetime_max_7day') THEN '短期卡'
    WHEN st LIKE 'package_%' THEN '加购包'
    WHEN st LIKE 'team_%' THEN '团队版'
    ELSE '其它:' || st
  END AS first_member_type,
  COUNT(*) AS users
FROM first_conv WHERE rn=1 GROUP BY 1 ORDER BY users DESC;

-- ===== Q4  sanity：家庭到期年份分布 + 到期→转化间隔分布 =====
WITH paid AS (
  SELECT userid, createtime,
         DATEADD(day, COALESCE(subscriptionday,0), createtime) AS cover_end,
         LOWER(COALESCE(subscriptiontype,'')) AS st
  FROM immdata.imt_subscriptiongoodsorder
  WHERE COALESCE(isdeleted,0)=0 AND orderstatus='finished' AND userid IS NOT NULL
    AND (COALESCE(amountpaid,0)>0
         OR CAST(subscriptiongoodssnap AS STRING) LIKE '%"SubscriptionType":"onetime%'
         OR LOWER(COALESCE(ordertype,''))='code')
),
fam_expiry AS (
  SELECT userid, MAX(cover_end) AS fam_end
  FROM paid WHERE st IN ('family','onetime_family') GROUP BY userid
),
cohort AS (SELECT userid, fam_end FROM fam_expiry WHERE fam_end < TIMESTAMP '2026-11-25 00:00:00'),
first_after AS (
  SELECT c.userid, c.fam_end, MIN(p.createtime) AS first_pay
  FROM cohort c JOIN paid p ON p.userid=c.userid AND p.createtime>c.fam_end
                AND p.createtime<TIMESTAMP '2026-11-25 00:00:00'
  GROUP BY c.userid, c.fam_end
)
SELECT
  YEAR(cohort.fam_end) AS fam_end_year,
  COUNT(*) AS cohort_users,
  COUNT(first_after.first_pay) AS converted_users,
  SUM(CASE WHEN first_after.first_pay IS NOT NULL AND DATE_DIFF('day', cohort.fam_end, first_after.first_pay) <= 7 THEN 1 ELSE 0 END) AS conv_within_7d,
  SUM(CASE WHEN first_after.first_pay IS NOT NULL AND DATE_DIFF('day', cohort.fam_end, first_after.first_pay) <= 30 THEN 1 ELSE 0 END) AS conv_within_30d
FROM cohort LEFT JOIN first_after ON cohort.userid=first_after.userid
GROUP BY YEAR(cohort.fam_end) ORDER BY fam_end_year;

-- ===== Q5 原始问法对齐：到期后转「年费或月费」的人数（Pro+Max 年/月，去重）=====
WITH paid AS (
  SELECT userid, createtime,
         DATEADD(day, COALESCE(subscriptionday,0), createtime) AS cover_end,
         LOWER(COALESCE(subscriptiontype,'')) AS st
  FROM immdata.imt_subscriptiongoodsorder
  WHERE COALESCE(isdeleted,0)=0 AND orderstatus='finished' AND userid IS NOT NULL
    AND (COALESCE(amountpaid,0)>0
         OR CAST(subscriptiongoodssnap AS STRING) LIKE '%"SubscriptionType":"onetime%'
         OR LOWER(COALESCE(ordertype,''))='code')
),
fam_expiry AS (
  SELECT userid, MAX(cover_end) AS fam_end
  FROM paid WHERE st IN ('family','onetime_family') GROUP BY userid
),
cohort AS (SELECT userid, fam_end FROM fam_expiry WHERE fam_end < TIMESTAMP '2026-11-25 00:00:00'),
conv AS (
  SELECT c.userid,
         MAX(CASE WHEN p.st IN ('monthly','onetime_dogpay_monthly',
                               'yearly','onetime_yearly','onetime_dogpay_yearly') THEN 1 ELSE 0 END) AS pro_ym,
         MAX(CASE WHEN p.st IN ('max_monthly','onetime_dogpay_max_monthly',
                               'max_yearly','onetime_max_yearly','onetime_dogpay_max_yearly') THEN 1 ELSE 0 END) AS max_ym,
         MAX(CASE WHEN p.st LIKE 'package_%' THEN 1 ELSE 0 END) AS pkg,
         MAX(CASE WHEN p.st LIKE 'onetime_%day' OR p.st IN ('max_onetime_7day','onetime_max_7day') THEN 1 ELSE 0 END) AS shortcard
  FROM cohort c JOIN paid p ON p.userid=c.userid AND p.createtime>c.fam_end
                AND p.createtime<TIMESTAMP '2026-11-25 00:00:00'
  GROUP BY c.userid
)
SELECT
  COUNT(*) AS any_paid_users,
  SUM(pro_ym) AS pro_year_or_month_users,
  SUM(max_ym) AS max_year_or_month_users,
  SUM(CASE WHEN pro_ym=1 OR max_ym=1 THEN 1 ELSE 0 END) AS any_year_or_month_users,
  SUM(pkg) AS package_users,
  SUM(shortcard) AS short_card_users
FROM conv;
