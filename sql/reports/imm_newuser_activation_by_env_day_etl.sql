-- ============================================================
-- 新装 / 激活按「环境桶」分好，给看板干净的真实激活率
-- 需求：T153（上游 T151 口径验证）；日期 2026-11-30
--
-- 【目的】把自动化环境 / 指纹浏览器 / 离线包 / dev 测试等低激活
--         新装单独分桶，看板默认只看「正常端」，不再被垃圾分母稀释。
--         全端 31.9% → 正常端 66.3%，正常端 1.35.x 73.6%。
--
-- 【隔离】新建 immdata.imm_newuser_activation_by_env_day + 新 TASK。
--         原 imm_event_device_count_by_utf8_day 与原 TASK 一律不动，
--         其它读原表的看板零影响。
--
-- 【执行人】由你自己执行（本仓只读，不代跑任何 DDL/DML）。
-- 【执行账号】建表 / 建 TASK 请用有写权限的账号（如 account_admin）：
--             CREATE OR REPLACE TASK 会把 owner 重置为执行者角色。
-- 【幂等性】REPLACE INTO ... ON 主键，重跑不会叠加、不会重复计数。
--
-- 【口径速记】
--   北京日 D = DATE(add_hours(created_ts,8))；UTC 边界 = (D-1)16:00 ~ D16:00
--   新装 = init_page_daily 且 is_new_user_today='1' 的 COUNT(DISTINCT device_id)
--   激活 = 同日同 device 出现 translate_page 且 is_new_user_today='1'
--   排除 version='1.11.4'（与原 TASK 一致）
--   同一 device 当日多行先用标志位聚合成一行再分桶 ⇒ 桶互斥
--
-- 【语法坑】
--   1) 内核取 try_to_int32(split_part(browser_version,'.',1))；
--      browser_version 有 'unknown' 等值，直接 to_int32 会报错。
--   2) CREATE TASK 不支持 COMMENT 参数；建完须 ALTER TASK ... RESUME
--      （CREATE OR REPLACE 会把 state 置为 Suspended）。
--   3) SCHEDULE 必须写 USING CRON '0 0 17 * * *' 'UTC'
--      （UTC 17:00 = 北京次日 01:00，与原 TASK 同刻）。
-- ============================================================


-- ------------------------------------------------------------
-- Part 0：新建干净表（若已存在则跳过；结构变更需你自己评估）
-- ------------------------------------------------------------
CREATE TABLE IF NOT EXISTS immdata.imm_newuser_activation_by_env_day (
  dates         DATE           NOT NULL,
  browser_name  VARCHAR(255)   NOT NULL,
  env_bucket    VARCHAR(255)   NOT NULL,
  version_group VARCHAR(255)   NOT NULL,
  new_install   BIGINT UNSIGNED NOT NULL,
  activation    BIGINT UNSIGNED NOT NULL,
  update_time   TIMESTAMP      NOT NULL
) ENGINE=FUSE;


-- ------------------------------------------------------------
-- Part 1：历史回填（北京日 2026-11-18 ~ 11-24，7 天，一条语句覆盖多天）
--   改任意范围：只改下面 day_new / day_act 两处 created_ts 边界即可。
--   北京日 D 对应 UTC：>= (D-1)16:00:00  AND  < D 16:00:00
--   dates 由 DATE(add_hours(created_ts,8)) 自动按天分组，无需逐日写。
-- ------------------------------------------------------------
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
    MAX(CASE WHEN try_to_int32(split_part(browser_version,'.',1)) <= 154 THEN 1 ELSE 0 END) AS is_oldkernel,
    MAX(CASE WHEN try_to_int32(split_part(browser_version,'.',1)) IS NULL THEN 1 ELSE 0 END) AS is_unkkernel,
    MAX(CASE WHEN LOWER(TRIM(install_from)) = 'chrome_zip' THEN 1 ELSE 0 END) AS is_zip,
    MAX(CASE WHEN LOWER(TRIM(install_from)) = 'dev' THEN 1 ELSE 0 END) AS is_dev,
    MAX(CASE WHEN version LIKE '1.35%' THEN 1 ELSE 0 END) AS v135,
    MAX(CASE WHEN version LIKE '1.34%' THEN 1 ELSE 0 END) AS v134,
    MAX(CASE WHEN version LIKE '1.33%' THEN 1 ELSE 0 END) AS v133,
    MAX(CASE WHEN version LIKE '1.32%' THEN 1 ELSE 0 END) AS v132
  FROM immdata.user_behaviour
  WHERE created_ts >= '2026-11-17 16:00:00'
    AND created_ts <  '2026-11-24 16:00:00'
    AND event_name = 'init_page_daily'
    AND is_new_user_today = '1'
    AND version <> '1.11.4'
  GROUP BY DATE(add_hours(created_ts,8)), device_id
),
day_act AS (
  SELECT DISTINCT DATE(add_hours(created_ts,8)) AS dates, device_id
  FROM immdata.user_behaviour
  WHERE created_ts >= '2026-11-17 16:00:00'
    AND created_ts <  '2026-11-24 16:00:00'
    AND event_name = 'translate_page'
    AND is_new_user_today = '1'
    AND version <> '1.11.4'
),
j AS (
  SELECT n.*, CASE WHEN a.device_id IS NULL THEN 0 ELSE 1 END AS a
  FROM day_new n
  LEFT JOIN day_act a ON n.dates = a.dates AND n.device_id = a.device_id
),
c AS (
  SELECT *,
    CASE
      WHEN is_electron = 1  THEN 'Electron封装'
      WHEN is_oldkernel = 1 THEN '旧内核154及以下'
      WHEN is_zip = 1       THEN 'chrome_zip离线包'
      WHEN is_dev = 1       THEN 'dev测试'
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
SELECT
  dates, browser_name, env_bucket, version_group,
  COUNT(*)      AS new_install,
  SUM(a)        AS activation,
  now()         AS update_time
FROM c
GROUP BY dates, browser_name, env_bucket, version_group
ORDER BY dates, browser_name, env_bucket, version_group
);


-- ------------------------------------------------------------
-- Part 2：新建每日 TASK（不动原 TASK），并恢复运行
--   调度 UTC 17:00 = 北京次日 01:00，与原 TASK 同刻
--   窗口 add_hours(date(add_hours(now(),8)),-32) ~ -8 = 北京前一日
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
    MAX(CASE WHEN try_to_int32(split_part(browser_version,'.',1)) <= 154 THEN 1 ELSE 0 END) AS is_oldkernel,
    MAX(CASE WHEN try_to_int32(split_part(browser_version,'.',1)) IS NULL THEN 1 ELSE 0 END) AS is_unkkernel,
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
  FROM day_new n
  LEFT JOIN day_act a ON n.dates = a.dates AND n.device_id = a.device_id
),
c AS (
  SELECT *,
    CASE
      WHEN is_electron = 1  THEN 'Electron封装'
      WHEN is_oldkernel = 1 THEN '旧内核154及以下'
      WHEN is_zip = 1       THEN 'chrome_zip离线包'
      WHEN is_dev = 1       THEN 'dev测试'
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
SELECT
  dates, browser_name, env_bucket, version_group,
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
-- Part 3：看板数据集 SQL（Superset 直接可用）
--   user 原看板里 new_user = init_page_daily 的 new_device_count，
--   translated_new_user = translate_page 的 new_device_count，
--   激活率 = translated_new_user / new_user。
--   本表 new_install ↔ new_user，activation ↔ translated_new_user，
--   字段名沿用 event_datetime 便于直接接原图卡。
-- ------------------------------------------------------------

-- 3A【默认】只看正常端 = 真实激活率（分浏览器 × 日）
SELECT dates AS event_datetime, browser_name,
  SUM(new_install) AS new_user,
  SUM(activation)  AS translated_new_user,
  ROUND(100.0 * SUM(activation) / NULLIF(SUM(new_install),0), 1) AS activation_rate
FROM immdata.imm_newuser_activation_by_env_day
WHERE env_bucket = '正常端'
  AND dates >= '2026-11-18' AND dates <= '2026-11-24'
GROUP BY dates, browser_name
ORDER BY dates, browser_name;

-- 3B【可选】只看「最新正常端」= 正常端 + 1.35.x（与 AI 70.4% 同水位，73.6%）
SELECT dates AS event_datetime, browser_name,
  SUM(new_install) AS new_user,
  SUM(activation)  AS translated_new_user,
  ROUND(100.0 * SUM(activation) / NULLIF(SUM(new_install),0), 1) AS activation_rate
FROM immdata.imm_newuser_activation_by_env_day
WHERE env_bucket = '正常端' AND version_group = '1.35.x'
  AND dates >= '2026-11-18' AND dates <= '2026-11-24'
GROUP BY dates, browser_name
ORDER BY dates, browser_name;

-- 3C【可选】分桶对比 = 看垃圾占比与各桶激活率
SELECT dates AS event_datetime, browser_name, env_bucket, version_group,
  SUM(new_install) AS new_user,
  SUM(activation)  AS translated_new_user,
  ROUND(100.0 * SUM(activation) / NULLIF(SUM(new_install),0), 1) AS activation_rate
FROM immdata.imm_newuser_activation_by_env_day
WHERE dates >= '2026-11-18' AND dates <= '2026-11-24'
GROUP BY dates, browser_name, env_bucket, version_group
ORDER BY dates, browser_name, new_user DESC;
