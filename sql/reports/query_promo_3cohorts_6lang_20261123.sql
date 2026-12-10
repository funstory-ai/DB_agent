-- T136 六国促销三类用户（高频免费 / 月费 / 年费到期），排除双十一已购
-- 留档：docs/tasks/query_promo_3cohorts_6lang_20261123.md
-- 基于 T089（query_promo_3cohorts_20261028.sql）改：
--   1) 只出账号级母语 ja/ko/en/fr/de/es 六类用户（P020，按 userid 汇总 cnt 取最大语言）
--   2) 双十一北京日 11/2-11/15 全站付费单用户全部剔除（与 T133 总营收口径一致）
--   3) 免费用户 = 近30天翻译过至少 1 次的全部免费用户（用户 11-23 16:29 取消前10%限制）
--      仍与月费/年费名单互斥；翻译次数列保留供排序参考
--   4) 月费与年费只要求 cover_end <= 2026-11-25 23:59:59，无下限（用户 11-23 14:47 纠正：
--      「11/25 前到期」只给上限，初版自加的 cover_end > asof 下限已去掉）
--      三类互斥：已过期但落在月费/年费名单的用户，从高频免费中剔除
-- 固定锚点 asof = 2026-11-23 14:00:00（便于复现）
-- 输出列：cohort_label, userid, email, native_language, translate_cnt_30d, expire_time, member_type

WITH member_cover AS (
  SELECT
    userid,
    createtime,
    DATEADD(day, COALESCE(subscriptionday, 0), createtime) AS cover_end,
    LOWER(COALESCE(dateperiod, '')) AS dateperiod
  FROM immdata.imt_subscriptiongoodsorder
  WHERE COALESCE(isdeleted, 0) = 0
    AND orderstatus = 'finished'
    AND userid IS NOT NULL
    AND COALESCE(subscriptionday, 0) > 0
    AND (
      COALESCE(amountpaid, 0) > 0
      OR CAST(subscriptiongoodssnap AS STRING) LIKE '%"SubscriptionType":"onetime%'
      OR LOWER(COALESCE(ordertype, '')) = 'code'
    )
),
user_cover AS (
  SELECT userid, MAX(cover_end) AS last_cover_end
  FROM member_cover GROUP BY userid
),
active_now AS (
  SELECT userid FROM user_cover WHERE last_cover_end >= TIMESTAMP '2026-11-23 14:00:00'
),
active_monthly AS (
  SELECT DISTINCT uc.userid, uc.last_cover_end
  FROM user_cover uc
  JOIN member_cover m ON m.userid = uc.userid AND m.cover_end = uc.last_cover_end
  WHERE m.dateperiod = 'monthly'
    AND uc.last_cover_end <= TIMESTAMP '2026-11-25 23:59:59'
),
active_yearly_expiring AS (
  SELECT DISTINCT uc.userid, uc.last_cover_end
  FROM user_cover uc
  JOIN member_cover m ON m.userid = uc.userid AND m.cover_end = uc.last_cover_end
  WHERE m.dateperiod = 'yearly'
    AND uc.last_cover_end <= TIMESTAMP '2026-11-25 23:59:59'
),
beh_30d AS (
  SELECT device_id, created_ts, ex_int_arg1
  FROM immdata.user_behaviour
  WHERE created_ts >= DATEADD(day, -30, TIMESTAMP '2026-11-23 14:00:00')
    AND created_ts < TIMESTAMP '2026-11-23 14:00:00'
    AND event_name = 'translate_page'
),
dev_userid AS (
  SELECT DISTINCT deviceid, userid FROM immdata.imt_deviceinfo
  WHERE COALESCE(isdeleted, 0) = 0 AND userid IS NOT NULL AND deviceid IS NOT NULL AND deviceid <> ''
),
path_device AS (
  SELECT d.userid, b.device_id, b.created_ts
  FROM beh_30d b INNER JOIN dev_userid d ON b.device_id = d.deviceid
),
path_ex AS (
  SELECT CAST(b.ex_int_arg1 AS BIGINT) AS userid, b.device_id, b.created_ts
  FROM beh_30d b
  WHERE b.ex_int_arg1 IS NOT NULL
    AND CAST(b.ex_int_arg1 AS STRING) <> ''
    AND CAST(b.ex_int_arg1 AS STRING) <> '0'
),
translate_hits AS (
  SELECT userid, device_id, created_ts FROM path_device
  UNION
  SELECT userid, device_id, created_ts FROM path_ex
),
translate_cnt AS (
  SELECT userid, COUNT(*) AS c30 FROM translate_hits GROUP BY userid
),
-- 三类互斥：在效用户 + 已到期但落入月费/年费名单的用户，都不作为「免费」候选
free_base AS (
  SELECT t.userid, t.c30
  FROM translate_cnt t
  LEFT JOIN active_now a ON t.userid = a.userid
  LEFT JOIN active_monthly am ON t.userid = am.userid
  LEFT JOIN active_yearly_expiring ay ON t.userid = ay.userid
  WHERE a.userid IS NULL AND am.userid IS NULL AND ay.userid IS NULL
),
-- P020：账号级母语 = 该 userid 下各设备按语言合计 cnt 最大者
lang AS (
  SELECT CAST(userid AS BIGINT) AS userid, LOWER(native_language) AS native_language
  FROM (
    SELECT userid, native_language,
           ROW_NUMBER() OVER (PARTITION BY userid ORDER BY SUM(COALESCE(cnt, 0)) DESC, native_language) AS rn
    FROM immdata.imm_device_native_language
    WHERE userid IS NOT NULL AND CAST(userid AS STRING) <> ''
      AND native_language IS NOT NULL AND native_language <> ''
    GROUP BY userid, native_language
  ) t
  WHERE rn = 1 AND LOWER(native_language) IN ('ja', 'ko', 'en', 'fr', 'de', 'es')
),
-- 近30天翻译过至少1次的全部免费用户，不再按频次取前10%（用户 11-23 16:29 要求）
free_high_freq AS (
  SELECT t.userid, t.c30, l.native_language
  FROM free_base t
  JOIN lang l ON t.userid = l.userid
),
double11_buyers AS (
  SELECT DISTINCT userid
  FROM immdata.imt_subscriptiongoodsorder
  WHERE COALESCE(isdeleted, 0) = 0
    AND orderstatus = 'finished'
    AND userid IS NOT NULL
    AND date_add(hour, 8, createtime) >= TIMESTAMP '2026-11-02 00:00:00'
    AND date_add(hour, 8, createtime) <  TIMESTAMP '2026-11-16 00:00:00'
    AND (
      COALESCE(amountpaid, 0) > 0
      OR CAST(subscriptiongoodssnap AS STRING) LIKE '%"SubscriptionType":"onetime%'
      OR LOWER(COALESCE(ordertype, '')) = 'code'
    )
),
email AS (
  SELECT id AS userid, email
  FROM immdata.imt_userinfo
  WHERE COALESCE(isdeleted, 0) = 0
)
SELECT
  '高频免费用户' AS cohort_label,
  CAST(fh.userid AS BIGINT) AS userid,
  e.email,
  fh.native_language,
  CAST(fh.c30 AS BIGINT) AS translate_cnt_30d,
  CAST(NULL AS STRING) AS expire_time,
  '免费' AS member_type
FROM free_high_freq fh
LEFT JOIN email e ON fh.userid = e.userid
LEFT JOIN double11_buyers d ON fh.userid = d.userid
WHERE d.userid IS NULL

UNION ALL

SELECT
  '月费用户' AS cohort_label,
  CAST(am.userid AS BIGINT) AS userid,
  e.email,
  l.native_language,
  COALESCE(tc.c30, 0) AS translate_cnt_30d,
  CAST(am.last_cover_end AS STRING) AS expire_time,
  '月费' AS member_type
FROM active_monthly am
JOIN lang l ON am.userid = l.userid
LEFT JOIN email e ON am.userid = e.userid
LEFT JOIN translate_cnt tc ON am.userid = tc.userid
LEFT JOIN double11_buyers d ON am.userid = d.userid
WHERE d.userid IS NULL

UNION ALL

SELECT
  '年费到期用户' AS cohort_label,
  CAST(ay.userid AS BIGINT) AS userid,
  e.email,
  l.native_language,
  COALESCE(tc.c30, 0) AS translate_cnt_30d,
  CAST(ay.last_cover_end AS STRING) AS expire_time,
  '年费' AS member_type
FROM active_yearly_expiring ay
JOIN lang l ON ay.userid = l.userid
LEFT JOIN email e ON ay.userid = e.userid
LEFT JOIN translate_cnt tc ON ay.userid = tc.userid
LEFT JOIN double11_buyers d ON ay.userid = d.userid
WHERE d.userid IS NULL
;
