-- ============================================================
-- 【11-30 单日补数·一次性】T153 分桶抗衰减补丁的窗口缝补齐
-- 日期：2026-12-07  |  配套任务档：docs/tasks/dashboard_newuser_activation_by_env_20261130.md
--
-- 【为什么要补】抗衰减补丁 §2 只回填北京日 11-18~29，§3 重建的 TASK 首次处理 12-01，
--   中间的 11-30 卡在调度缝里没人跑。实测：新表 11-29 直接跳到 12-01，
--   而明细表北京日 11-30 有 99,454 行 init_page_daily 新装（数据齐全）。
--
-- 【改了什么】只 INSERT 北京日 11-30 一天，口径与抗衰减补丁 §2 完全相同
--   （版本水位动态判旧 + userscript/Electron/zip/dev 分桶），不动其它日期、不动 TASK。
-- 【幂等性】用 REPLACE INTO + ON(dates,browser_name,env_bucket,version_group)，
--   重跑不叠加；若 11-30 已有行会被同粒度替换。
-- 【窗口】北京日 11-30 = UTC 2026-11-29 16:00:00 ~ 2026-11-30 16:00:00。
-- 【写仓边界】本仓只读，SQL 由你自己执行；本文件跑完按 §2 验收。
-- ============================================================


-- ------------------------------------------------------------
-- §0  补数前现状（只读，确认 11-30 确实缺失）
--      预期：n_rows=0。若已有行也不影响，REPLACE 会覆盖。
-- ------------------------------------------------------------
SELECT COUNT(*) AS n_rows_before
FROM immdata.imm_newuser_activation_by_env_day
WHERE dates = '2026-11-30';


-- ------------------------------------------------------------
-- §1  补北京日 11-30（单日、幂等）
-- ------------------------------------------------------------
REPLACE INTO immdata.imm_newuser_activation_by_env_day
  (dates, browser_name, env_bucket, version_group, new_install, activation, update_time)
ON (dates, browser_name, env_bucket, version_group)
SELECT * FROM (
WITH us_day AS (
  SELECT DISTINCT DATE(add_hours(created_ts, 8)) AS dates, device_id
  FROM immdata.user_behaviour
  WHERE created_ts >= '2026-11-29 16:00:00'
    AND created_ts <  '2026-11-30 16:00:00'
    AND version <> '1.11.4'
    AND LOWER(TRIM(install_from)) = 'official_userscript'
    AND (
      (LOWER(TRIM(os_name)) = 'ios' AND TRIM(browser_name) = 'Safari')
      OR
      (LOWER(TRIM(os_name)) = 'macos' AND TRIM(browser_name) = 'Maxthon')
    )
),
day_new AS (
  SELECT
    DATE(add_hours(created_ts, 8)) AS dates,
    device_id,
    MAX(TRIM(browser_name)) AS browser_name,
    MAX(CASE WHEN TRIM(browser_name) = 'Electron' THEN 1 ELSE 0 END) AS is_electron,
    MAX(CASE WHEN TRIM(browser_name) IN ('Chrome','Microsoft Edge','Chromium')
              AND try_to_int32(split_part(browser_version,'.',1)) <= 154
             THEN 1 ELSE 0 END) AS is_oldkernel_k,
    MAX(CASE WHEN TRIM(browser_name) IN ('Chrome','Microsoft Edge','Chromium')
              AND try_to_int32(split_part(browser_version,'.',1)) IS NULL
             THEN 1 ELSE 0 END) AS is_unkkernel,
    MAX(CASE WHEN LOWER(TRIM(install_from)) = 'chrome_zip' THEN 1 ELSE 0 END) AS is_zip,
    MAX(CASE WHEN LOWER(TRIM(install_from)) = 'dev' THEN 1 ELSE 0 END) AS is_dev,
    MAX(try_to_int32(split_part(version,'.',1))*100
        + try_to_int32(split_part(version,'.',2))) AS vcode,
    MAX(LOWER(TRIM(install_from))) AS inst,
    MAX(CASE WHEN version LIKE '1.35%' THEN 1 ELSE 0 END) AS v135,
    MAX(CASE WHEN version LIKE '1.34%' THEN 1 ELSE 0 END) AS v134,
    MAX(CASE WHEN version LIKE '1.33%' THEN 1 ELSE 0 END) AS v133,
    MAX(CASE WHEN version LIKE '1.32%' THEN 1 ELSE 0 END) AS v132
  FROM immdata.user_behaviour
  WHERE created_ts >= '2026-11-29 16:00:00'
    AND created_ts <  '2026-11-30 16:00:00'
    AND event_name = 'init_page_daily'
    AND is_new_user_today = '1'
    AND version <> '1.11.4'
  GROUP BY DATE(add_hours(created_ts, 8)), device_id
),
day_act AS (
  SELECT DISTINCT DATE(add_hours(created_ts, 8)) AS dates, device_id
  FROM immdata.user_behaviour
  WHERE created_ts >= '2026-11-29 16:00:00'
    AND created_ts <  '2026-11-30 16:00:00'
    AND event_name = 'translate_page'
    AND is_new_user_today = '1'
    AND version <> '1.11.4'
),
ver_wl AS (
  SELECT dates, quantile_disc(0.9)(vcode) AS v90
  FROM day_new
  WHERE inst LIKE '%store%'
    AND browser_name IN ('Chrome','Microsoft Edge','Chromium')
    AND vcode IS NOT NULL
  GROUP BY dates
),
j AS (
  SELECT n.*,
    CASE WHEN a.device_id IS NULL THEN 0 ELSE 1 END AS a,
    CASE WHEN u.device_id IS NULL THEN 0 ELSE 1 END AS is_us,
    w.v90
  FROM day_new n
  LEFT JOIN day_act a ON n.dates = a.dates AND n.device_id = a.device_id
  LEFT JOIN us_day u ON n.dates = u.dates AND n.device_id = u.device_id
  LEFT JOIN ver_wl w ON n.dates = w.dates
),
c AS (
  SELECT *,
    CASE
      WHEN is_us        = 1 THEN 'userscript集成'
      WHEN is_electron  = 1 THEN 'Electron封装'
      WHEN browser_name IN ('Chrome','Microsoft Edge','Chromium')
           AND (is_oldkernel_k = 1 OR vcode <= v90 - 4) THEN '旧内核154及以下'
      WHEN is_zip       = 1 THEN 'chrome_zip离线包'
      WHEN is_dev       = 1 THEN 'dev测试'
      WHEN is_unkkernel = 1 THEN '内核未知'
      ELSE '正常端'
    END AS env_bucket,
    CASE
      WHEN v135 = 1 THEN '1.35.x'
      WHEN v134 = 1 THEN '1.34.x'
      WHEN v133 = 1 THEN '1.33.x'
      WHEN v132 = 1 THEN '1.32.x'
      ELSE '其它/更旧'
    END AS version_group
  FROM j
)
SELECT dates, browser_name, env_bucket, version_group,
  COUNT(*)      AS new_install,
  SUM(a)        AS activation,
  now()         AS update_time
FROM c
GROUP BY dates, browser_name, env_bucket, version_group
ORDER BY dates, browser_name, env_bucket, version_group
);


-- ------------------------------------------------------------
-- §2  验收 SELECT（预期值均为 §1 SELECT 体只读实跑所得）
-- ------------------------------------------------------------
-- A. 11-30 单日：n_rows=100、ni=87517、ac=30575、rate=34.9%、dup=0
SELECT COUNT(*) AS n_rows, SUM(new_install) AS ni, SUM(activation) AS ac,
  ROUND(100.0*SUM(activation)/NULLIF(SUM(new_install),0),1) AS rate
FROM immdata.imm_newuser_activation_by_env_day WHERE dates='2026-11-30';

-- A2. grain 唯一：dup=0
SELECT COUNT(*) AS dup FROM (
  SELECT dates,browser_name,env_bucket,version_group,COUNT(*) c
  FROM immdata.imm_newuser_activation_by_env_day
  WHERE dates='2026-11-30' GROUP BY 1,2,3,4 HAVING c>1
);

-- B. 分桶：旧内核37790/19.5%、正常端28196/68.7%、Electron20874/17.3%、
--    userscript422/9.5%、chrome_zip216/82.9%、dev19/10.5%
SELECT env_bucket, SUM(new_install) AS ni, SUM(activation) AS ac,
  ROUND(100.0*SUM(activation)/NULLIF(SUM(new_install),0),1) AS rate
FROM immdata.imm_newuser_activation_by_env_day
WHERE dates='2026-11-30' GROUP BY env_bucket ORDER BY ni DESC;

-- C. 正常端分浏览器：Chrome 11314/75.1%、Edge 6549/73.6%、UC 3718/44.7%、
--    Miui 1569/57.0%、Safari 1325/66.9%
SELECT browser_name, SUM(new_install) AS ni, SUM(activation) AS ac,
  ROUND(100.0*SUM(activation)/NULLIF(SUM(new_install),0),1) AS rate
FROM immdata.imm_newuser_activation_by_env_day
WHERE dates='2026-11-30' AND env_bucket='正常端'
GROUP BY browser_name ORDER BY ni DESC LIMIT 8;

-- D. 连续性：11-29 / 11-30 / 12-01 三天应都有数据
SELECT dates, COUNT(*) AS n_rows, SUM(new_install) AS ni
FROM immdata.imm_newuser_activation_by_env_day
WHERE dates BETWEEN '2026-11-29' AND '2026-12-01'
GROUP BY dates ORDER BY dates;
