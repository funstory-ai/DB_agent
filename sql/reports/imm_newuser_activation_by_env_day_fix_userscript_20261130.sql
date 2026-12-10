-- ============================================================
-- 【一次性修复补丁·单文件顺序执行】T153 补漏 userscript 集成剔除
-- 日期：2026-11-30 16:37  |  配套任务档：docs/tasks/dashboard_newuser_activation_by_env_20261130.md
--
-- 【为什么要修】
--   新表 ETL 只剔 Electron / 旧内核 / chrome_zip / dev，漏了原表 TASK RuleA 的
--   install_from='official_userscript' AND (iOS Safari OR macOS Maxthon)。
--   这批是 AI 第⑤类集成：12 天 7,389 新装、激活率仅 7.8%，
--   全落在 Safari(6,401)/Maxthon 正常端，压低 Safari 真实激活率（58.8% → 应 71.1%）。
--   逐日证据：11-29 Safari 1,474 新装中有 363 台 userscript（激活仅 3.7%）。
--
-- 【改了什么】
--   1) 新增 us_day CTE：按【设备-天】判定 userscript（与原表 RuleA 同粒度，
--      不能用 init 事件标记——实测少了 318 台）。
--   2) env_bucket 新增「userscript集成」桶，优先级最高（先剔，与原表一致）。
--   3) §3 TASK definition 同步修复；其余口径（Chromium 限定 154、版本组）不变。
--
-- 【执行顺序】§0 → §1 → §2 → §3 → §4，一次跑完，勿拆分。
-- 【幂等性】§1 TRUNCATE + §2 INSERT 全量重灌 11-18~29（12 天），重跑不叠加。
-- 【写仓边界】本仓只读，SQL 由你自己执行；建 TASK 用有写权限账号（如 account_admin）。
-- 【TASK】§0 SUSPEND → §3 CREATE OR REPLACE 重置 state → RESUME；CRON 6 段含秒。
-- 【语法坑】内核取 try_to_int32(split_part(browser_version,'.',1))，unknown 直接 to_int32 会报错。
-- ============================================================


-- ------------------------------------------------------------
-- §0  暂停 TASK（防止回填窗口与 TASK 触发重叠）
-- ------------------------------------------------------------
ALTER TASK update_imm_newuser_activation_by_env_day SUSPEND;


-- ------------------------------------------------------------
-- §1  清空旧口径数据（TRUNCATE + INSERT，全量回填幂等）
-- ------------------------------------------------------------
TRUNCATE TABLE immdata.imm_newuser_activation_by_env_day;


-- ------------------------------------------------------------
-- §2  全量回填（北京日 11-18 ~ 11-29，12 天）
--     UTC 边界：起 '2026-11-17 16:00:00'、止 '2026-11-29 16:00:00'
--     改范围：只改 us_day / day_new / day_act 三处 created_ts 边界。
-- ------------------------------------------------------------
INSERT INTO immdata.imm_newuser_activation_by_env_day
  (dates, browser_name, env_bucket, version_group, new_install, activation, update_time)
SELECT * FROM (
WITH us_day AS (
  -- ★新增：按设备-天判定 userscript 集成（与原表 RuleA 同粒度）
  SELECT DISTINCT DATE(add_hours(created_ts, 8)) AS dates, device_id
  FROM immdata.user_behaviour
  WHERE created_ts >= '2026-11-17 16:00:00'
    AND created_ts <  '2026-11-29 16:00:00'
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
             THEN 1 ELSE 0 END) AS is_oldkernel,
    MAX(CASE WHEN TRIM(browser_name) IN ('Chrome','Microsoft Edge','Chromium')
              AND try_to_int32(split_part(browser_version,'.',1)) IS NULL
             THEN 1 ELSE 0 END) AS is_unkkernel,
    MAX(CASE WHEN LOWER(TRIM(install_from)) = 'chrome_zip' THEN 1 ELSE 0 END) AS is_zip,
    MAX(CASE WHEN LOWER(TRIM(install_from)) = 'dev' THEN 1 ELSE 0 END) AS is_dev,
    MAX(CASE WHEN version LIKE '1.35%' THEN 1 ELSE 0 END) AS v135,
    MAX(CASE WHEN version LIKE '1.34%' THEN 1 ELSE 0 END) AS v134,
    MAX(CASE WHEN version LIKE '1.33%' THEN 1 ELSE 0 END) AS v133,
    MAX(CASE WHEN version LIKE '1.32%' THEN 1 ELSE 0 END) AS v132
  FROM immdata.user_behaviour
  WHERE created_ts >= '2026-11-17 16:00:00'
    AND created_ts <  '2026-11-29 16:00:00'
    AND event_name = 'init_page_daily'
    AND is_new_user_today = '1'
    AND version <> '1.11.4'
  GROUP BY DATE(add_hours(created_ts, 8)), device_id
),
day_act AS (
  SELECT DISTINCT DATE(add_hours(created_ts, 8)) AS dates, device_id
  FROM immdata.user_behaviour
  WHERE created_ts >= '2026-11-17 16:00:00'
    AND created_ts <  '2026-11-29 16:00:00'
    AND event_name = 'translate_page'
    AND is_new_user_today = '1'
    AND version <> '1.11.4'
),
j AS (
  SELECT n.*,
    CASE WHEN a.device_id IS NULL THEN 0 ELSE 1 END AS a,
    CASE WHEN u.device_id IS NULL THEN 0 ELSE 1 END AS is_us
  FROM day_new n
  LEFT JOIN day_act a ON n.dates = a.dates AND n.device_id = a.device_id
  LEFT JOIN us_day u ON n.dates = u.dates AND n.device_id = u.device_id
),
c AS (
  SELECT *,
    CASE
      WHEN is_us        = 1 THEN 'userscript集成'   -- ★新增，优先级最高
      WHEN is_electron  = 1 THEN 'Electron封装'
      WHEN is_oldkernel = 1 THEN '旧内核154及以下'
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
-- §3  重建 TASK（definition 同步为修复口径）+ RESUME
--     调度 UTC 17:00 = 北京次日 01:00，与原 TASK 同刻；
--     窗口 add_hours(date(add_hours(now(),8)),-32) ~ -8 = 北京前一日。
-- ------------------------------------------------------------
CREATE OR REPLACE TASK update_imm_newuser_activation_by_env_day
  WAREHOUSE = 'write'
  SCHEDULE = USING CRON '0 0 17 * * *' 'UTC'
AS
REPLACE INTO immdata.imm_newuser_activation_by_env_day
  (dates, browser_name, env_bucket, version_group, new_install, activation, update_time)
ON (dates, browser_name, env_bucket, version_group)
SELECT * FROM (
WITH us_day AS (
  SELECT DISTINCT DATE(add_hours(created_ts, 8)) AS dates, device_id
  FROM immdata.user_behaviour
  WHERE created_ts >= add_hours(date(add_hours(now(), 8)), -32)
    AND created_ts <  add_hours(date(add_hours(now(), 8)), -8)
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
             THEN 1 ELSE 0 END) AS is_oldkernel,
    MAX(CASE WHEN TRIM(browser_name) IN ('Chrome','Microsoft Edge','Chromium')
              AND try_to_int32(split_part(browser_version,'.',1)) IS NULL
             THEN 1 ELSE 0 END) AS is_unkkernel,
    MAX(CASE WHEN LOWER(TRIM(install_from)) = 'chrome_zip' THEN 1 ELSE 0 END) AS is_zip,
    MAX(CASE WHEN LOWER(TRIM(install_from)) = 'dev' THEN 1 ELSE 0 END) AS is_dev,
    MAX(CASE WHEN version LIKE '1.35%' THEN 1 ELSE 0 END) AS v135,
    MAX(CASE WHEN version LIKE '1.34%' THEN 1 ELSE 0 END) AS v134,
    MAX(CASE WHEN version LIKE '1.33%' THEN 1 ELSE 0 END) AS v133,
    MAX(CASE WHEN version LIKE '1.32%' THEN 1 ELSE 0 END) AS v132
  FROM immdata.user_behaviour
  WHERE created_ts >= add_hours(date(add_hours(now(), 8)), -32)
    AND created_ts <  add_hours(date(add_hours(now(), 8)), -8)
    AND event_name = 'init_page_daily'
    AND is_new_user_today = '1'
    AND version <> '1.11.4'
  GROUP BY DATE(add_hours(created_ts, 8)), device_id
),
day_act AS (
  SELECT DISTINCT DATE(add_hours(created_ts, 8)) AS dates, device_id
  FROM immdata.user_behaviour
  WHERE created_ts >= add_hours(date(add_hours(now(), 8)), -32)
    AND created_ts <  add_hours(date(add_hours(now(), 8)), -8)
    AND event_name = 'translate_page'
    AND is_new_user_today = '1'
    AND version <> '1.11.4'
),
j AS (
  SELECT n.*,
    CASE WHEN a.device_id IS NULL THEN 0 ELSE 1 END AS a,
    CASE WHEN u.device_id IS NULL THEN 0 ELSE 1 END AS is_us
  FROM day_new n
  LEFT JOIN day_act a ON n.dates = a.dates AND n.device_id = a.device_id
  LEFT JOIN us_day u ON n.dates = u.dates AND n.device_id = u.device_id
),
c AS (
  SELECT *,
    CASE
      WHEN is_us        = 1 THEN 'userscript集成'
      WHEN is_electron  = 1 THEN 'Electron封装'
      WHEN is_oldkernel = 1 THEN '旧内核154及以下'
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

-- CREATE OR REPLACE 会把 state 置为 Suspended，必须 RESUME
ALTER TASK update_imm_newuser_activation_by_env_day RESUME;


-- ------------------------------------------------------------
-- §4  验收 SELECT（跑完逐条核对，下面数字是修复前只读模拟的预期值）
-- ------------------------------------------------------------
-- A. 结构：n_rows=1316、n_days=12、min=11-18、max=11-29、
--    n_dup=0（grain 唯一）。注：1,098,932 是 new_install 合计，不是行数。
SELECT COUNT(*) AS n_rows, COUNT(DISTINCT dates) AS n_days,
       MIN(dates) AS min_d, MAX(dates) AS max_d,
       SUM(new_install) AS total_new, SUM(activation) AS total_act,
       COUNT(DISTINCT update_time) AS n_batch
FROM immdata.imm_newuser_activation_by_env_day;

-- B. 分桶汇总：正常端 369534/63.1%、旧内核 441255/17.5%、
--    Electron 269815/16.5%、chrome_zip 7533/34.9%、
--    userscript集成 7389/7.8%（★新增）、dev 3389/2.8%、内核未知 17/88.2%
SELECT env_bucket, SUM(new_install) AS ni, SUM(activation) AS ac,
  ROUND(100.0*SUM(activation)/NULLIF(SUM(new_install),0),1) AS rate
FROM immdata.imm_newuser_activation_by_env_day
GROUP BY env_bucket ORDER BY ni DESC;

-- C. Safari（决定性）：正常端 14257/10137/71.1%（修复前 20658/50.2%）、
--    userscript集成 6401/239/3.7%（★这批已剔出正常端）、dev 167、旧内核 42、chrome_zip 19
SELECT env_bucket, SUM(new_install) AS ni, SUM(activation) AS ac,
  ROUND(100.0*SUM(activation)/NULLIF(SUM(new_install),0),1) AS rate
FROM immdata.imm_newuser_activation_by_env_day
WHERE browser_name = 'Safari'
GROUP BY env_bucket ORDER BY ni DESC;

-- D. 11-29 分桶：正常端 26494/64.1%，其中 Safari 正常端 1111/843/75.9%
SELECT env_bucket, SUM(new_install) AS ni, SUM(activation) AS ac,
  ROUND(100.0*SUM(activation)/NULLIF(SUM(new_install),0),1) AS rate
FROM immdata.imm_newuser_activation_by_env_day
WHERE dates = '2026-11-29'
GROUP BY env_bucket ORDER BY ni DESC;

-- E. TASK 状态：state=Started、owner=account_admin、
--    schedule=CRON 0 0 17 * * * TIMEZONE UTC
SELECT name, state, owner, warehouse, schedule, next_schedule_time
FROM system.tasks WHERE name='update_imm_newuser_activation_by_env_day';

-- F. TASK definition 必须含 userscript 新口径
--    （应见 official_userscript + 'userscript集成'）
SELECT name, definition FROM system.tasks WHERE name='update_imm_newuser_activation_by_env_day';
