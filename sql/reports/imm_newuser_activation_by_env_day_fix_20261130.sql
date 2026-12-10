-- ============================================================
-- 【一次性修复补丁·单文件顺序执行】T153 分桶规则修正
-- 日期：2026-11-30 16:20  |  配套任务档：docs/tasks/dashboard_newuser_activation_by_env_20261130.md
--
-- 【为什么必须修】
--   原 ETL 的 is_oldkernel = try_to_int32(split_part(browser_version,'.',1)) <= 154
--   只对 Chromium 内核系（Chrome/Edge 内核号 134/157/158）成立。
--   但 Safari(7~27)/UC(4~19)/Miui(1~20)/Opera(95~140)/WeChat(7~8) 上报的是
--   各自的产品版本号，天然 <154 ⇒ 整类被误判「旧内核」，正常端桶一行不剩
--   （Safari 图卡筛正常端 = 0 行）。同理 is_unkkernel 也须限定 Chromium 系。
--
-- 【改了什么】
--   1) is_oldkernel / is_unkkernel 加限定：browser_name IN ('Chrome','Microsoft Edge','Chromium')
--      Opera 虽是 Chromium 系，但实测 921 台激活率 87%（真用户），不纳入 154 判定。
--   2) 非 Chromium 浏览器（Safari/UC/Miui/ImtiOS/Firefox/Opera 等）不再套内核阈值，
--      除 Electron / install_from=chrome_zip / dev 外，一律落「正常端」。
--
-- 【执行顺序】§0 → §1 → §2 → §3 → §4，一次跑完，勿拆分。
-- 【幂等性】§1 TRUNCATE + §2 INSERT 全量重灌 11-18~29（12 天），重跑不叠加。
-- 【写仓边界】本仓只读，SQL 由你自己执行；建表/建 TASK 用有写权限账号（如 account_admin）。
-- 【TASK】§0 SUSPEND（防回填期间触发）→ §3 CREATE OR REPLACE 重置 state → RESUME。
--         CREATE TASK 不支持 COMMENT；SCHEDULE 必须 6 段含秒（P035）。
-- 【语法坑】内核取 try_to_int32(split_part(browser_version,'.',1))，unknown 直接 to_int32 会报错。
-- ============================================================


-- ------------------------------------------------------------
-- §0  暂停 TASK（防止回填窗口与 TASK 触发重叠）
-- ------------------------------------------------------------
ALTER TASK update_imm_newuser_activation_by_env_day SUSPEND;


-- ------------------------------------------------------------
-- §1  清空旧口径数据（TRUNCATE + INSERT，不用 DELETE+INSERT，P 全量回填幂等）
-- ------------------------------------------------------------
TRUNCATE TABLE immdata.imm_newuser_activation_by_env_day;


-- ------------------------------------------------------------
-- §2  全量回填（北京日 11-18 ~ 11-29，12 天）
--     UTC 边界：起 '2026-11-17 16:00:00'、止 '2026-11-29 16:00:00'
--     改范围：只改 day_new / day_act 两处 created_ts 边界即可。
-- ------------------------------------------------------------
INSERT INTO immdata.imm_newuser_activation_by_env_day
  (dates, browser_name, env_bucket, version_group, new_install, activation, update_time)
SELECT * FROM (
WITH day_new AS (
  SELECT
    DATE(add_hours(created_ts,8)) AS dates,
    device_id,
    MAX(TRIM(browser_name)) AS browser_name,
    MAX(CASE WHEN TRIM(browser_name) = 'Electron' THEN 1 ELSE 0 END) AS is_electron,
    -- ★修复点：旧内核判定只限 Chromium 内核系（Chrome/Edge/Chromium）
    MAX(CASE WHEN TRIM(browser_name) IN ('Chrome','Microsoft Edge','Chromium')
              AND try_to_int32(split_part(browser_version,'.',1)) <= 154
             THEN 1 ELSE 0 END) AS is_oldkernel,
    -- ★修复点：内核未知同样只限 Chromium 系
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
  GROUP BY DATE(add_hours(created_ts,8)), device_id
),
day_act AS (
  SELECT DISTINCT DATE(add_hours(created_ts,8)) AS dates, device_id
  FROM immdata.user_behaviour
  WHERE created_ts >= '2026-11-17 16:00:00'
    AND created_ts <  '2026-11-29 16:00:00'
    AND event_name = 'translate_page'
    AND is_new_user_today = '1'
    AND version <> '1.11.4'
),
j AS (
  SELECT n.*, CASE WHEN a.device_id IS NULL THEN 0 ELSE 1 END AS a
  FROM day_new n LEFT JOIN day_act a ON n.dates = a.dates AND n.device_id = a.device_id
),
c AS (
  SELECT *,
    CASE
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
WITH day_new AS (
  SELECT
    DATE(add_hours(created_ts,8)) AS dates,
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
  GROUP BY DATE(add_hours(created_ts,8)), device_id
),
day_act AS (
  SELECT DISTINCT DATE(add_hours(created_ts,8)) AS dates, device_id
  FROM immdata.user_behaviour
  WHERE created_ts >= add_hours(date(add_hours(now(), 8)), -32)
    AND created_ts <  add_hours(date(add_hours(now(), 8)), -8)
    AND event_name = 'translate_page'
    AND is_new_user_today = '1'
    AND version <> '1.11.4'
),
j AS (
  SELECT n.*, CASE WHEN a.device_id IS NULL THEN 0 ELSE 1 END AS a
  FROM day_new n LEFT JOIN day_act a ON n.dates = a.dates AND n.device_id = a.device_id
),
c AS (
  SELECT *,
    CASE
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
-- A. 行数 / 日期覆盖 / grain 唯一：n_rows=1225、n_days=12、min=11-18、max=11-29、
--    n_rows = n_grain（不相等说明叠层）。注：1,098,932 是 new_install 合计，不是行数。
SELECT COUNT(*) AS n_rows, COUNT(DISTINCT dates) AS n_days,
       MIN(dates) AS min_d, MAX(dates) AS max_d,
       COUNT(DISTINCT (dates, browser_name, env_bucket, version_group)) AS n_grain
FROM immdata.imm_newuser_activation_by_env_day;

-- B. 分桶汇总：旧内核441259/17.5%、正常端376919/62.0%、Electron 269815/16.5%、
--    chrome_zip 7533/34.9%、dev 3389/2.8%、内核未知 17/88.2%
SELECT env_bucket, SUM(new_install) AS ni, SUM(activation) AS ac,
  ROUND(100.0*SUM(activation)/NULLIF(SUM(new_install),0),1) AS rate
FROM immdata.imm_newuser_activation_by_env_day
GROUP BY env_bucket ORDER BY ni DESC;

-- C. Safari 已在正常端（决定性）：正常端 20658/10376/50.2%；
--    另 dev 167/3.0%、旧内核 42、chrome_zip 19。Safari 正常端不再为 0。
SELECT browser_name, env_bucket, SUM(new_install) AS ni, SUM(activation) AS ac,
  ROUND(100.0*SUM(activation)/NULLIF(SUM(new_install),0),1) AS rate
FROM immdata.imm_newuser_activation_by_env_day
WHERE browser_name = 'Safari'
GROUP BY browser_name, env_bucket ORDER BY ni DESC;

-- D. 正常端分浏览器：Chrome 147143/64.8%、Edge 79494/69.4%、
--    Safari 20658/50.2%、UC 48872/47.2%、Miui 26660/55.2%
SELECT browser_name, SUM(new_install) AS ni, SUM(activation) AS ac,
  ROUND(100.0*SUM(activation)/NULLIF(SUM(new_install),0),1) AS rate
FROM immdata.imm_newuser_activation_by_env_day
WHERE env_bucket = '正常端'
GROUP BY browser_name ORDER BY ni DESC LIMIT 10;

-- E. TASK 状态：state=Started、owner=account_admin、
--    schedule=CRON 0 0 17 * * * TIMEZONE UTC
SELECT name, state, owner, warehouse, schedule, next_schedule_time
FROM system.tasks WHERE name='update_imm_newuser_activation_by_env_day';

-- F. TASK definition 必须含修复后的限定条件
--    （应见 TRIM(browser_name) IN ('Chrome', 'Microsoft Edge', 'Chromium')）
SELECT name, definition FROM system.tasks WHERE name='update_imm_newuser_activation_by_env_day';
