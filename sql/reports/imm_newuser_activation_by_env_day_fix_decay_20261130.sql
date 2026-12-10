-- ============================================================
-- 【一次性修复补丁·单文件顺序执行】T153 分桶抗时间衰减
-- 日期：2026-11-30 17:40  |  配套任务档：docs/tasks/dashboard_newuser_activation_by_env_20261130.md
--
-- 【为什么要修】
--   现行分桶用固定阈值「内核<=154」判旧内核集成。但：
--     1) 集成方已把内核升到 155~158 并顶 chrome_store 标签绕过：
--        158+chrome_store+1.23.9 1,342台激活0.5%、155+chrome_store+1.29.1 629台0.3%、
--        156/157+chrome_store+1.34.4 共4,782台18~20%；
--     2) 内核随浏览器自然升级，固定 154 会随时间两头失效（误杀老内核真用户 +
--        放过升级内核的集成）。
--
-- 【改了什么】只改 is_oldkernel 的判定，输出表字段/桶名/粒度一个不动 ⇒ 看板数据集与图卡零改动。
--   旧内核桶 = 内核<=154  OR  插件版本 < 当天商店渠道版本水位 P90 - 4
--   版本编码 vmaj*100+vmin（1.35 -> 135）。水位按天从当天商店渠道样本 quantile_disc(0.9) 计算，
--   随插件商店更新自动滚动；集成镜像固化旧版本即被抓出，无需手工改阈值数字。
--   其余口径（us/Electron/zip/dev/内核未知/版本组/env_bucket 优先级）完全不变。
--
-- 【实测效果】12 天：正常端 352,862 / 64.7%（现行 369,534/63.1%，同水位），
--   Chrome 正常端 68.1%、Edge 72.0%、Safari 71.2%——看板数字无突跳；
--   新抓固定154漏网的旧版本集成（内核158但版本1.23/1.29）约 2.2 万台、激活率25%。
--   Safari/其它桶数字与现行一致，不受影响。
--
-- 【边界】本补丁不回填历史（仍 11-18~29）。9~10 月正常 Chrome 内核最高才 155/157、
--   内核<=154 占 100%，任何含该条件的口径都不能直接套到历史；历史维持现状。
--
-- 【执行顺序】§0 → §1 → §2 → §3 → §4，一次跑完，勿拆分。
-- 【幂等性】§1 TRUNCATE + §2 INSERT 全量重灌 11-18~29（12 天），重跑不叠加。
-- 【写仓边界】本仓只读，SQL 由你自己执行；建 TASK 用有写权限账号（如 account_admin）。
-- 【TASK】§0 SUSPEND → §3 CREATE OR REPLACE 重置 state → RESUME；CRON 6 段含秒。
-- 【语法坑】内核/版本用 try_to_int32(split_part(...))，unknown 直接 to_int32 会报错；
--   quantile_disc(p)(expr) 作聚合函数，按天 GROUP BY 算水位。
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
--     改范围：改 us_day / day_new / day_act 三处 created_ts 边界即可。
-- ------------------------------------------------------------
INSERT INTO immdata.imm_newuser_activation_by_env_day
  (dates, browser_name, env_bucket, version_group, new_install, activation, update_time)
SELECT * FROM (
WITH us_day AS (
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
    -- ★保留固定内核判定（原口径的一部分）
    MAX(CASE WHEN TRIM(browser_name) IN ('Chrome','Microsoft Edge','Chromium')
              AND try_to_int32(split_part(browser_version,'.',1)) <= 154
             THEN 1 ELSE 0 END) AS is_oldkernel_k,
    MAX(CASE WHEN TRIM(browser_name) IN ('Chrome','Microsoft Edge','Chromium')
              AND try_to_int32(split_part(browser_version,'.',1)) IS NULL
             THEN 1 ELSE 0 END) AS is_unkkernel,
    MAX(CASE WHEN LOWER(TRIM(install_from)) = 'chrome_zip' THEN 1 ELSE 0 END) AS is_zip,
    MAX(CASE WHEN LOWER(TRIM(install_from)) = 'dev' THEN 1 ELSE 0 END) AS is_dev,
    -- ★新增插件版本编码 vmaj*100+vmin（1.35 -> 135）与渠道，供版本水位判定
    MAX(try_to_int32(split_part(version,'.',1))*100
        + try_to_int32(split_part(version,'.',2))) AS vcode,
    MAX(LOWER(TRIM(install_from))) AS inst,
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
-- ★新增：按天算商店渠道插件版本水位 P90（随插件更新自动滚动）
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
      -- ★核心改动：固定内核<=154  OR  版本落后当期 P90-4（抓升级内核的旧版集成）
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
-- §3  重建 TASK（definition 同步为抗衰减口径）+ RESUME
--     调度 UTC 17:00 = 北京次日 01:00，与原 TASK 同刻；
--     窗口 add_hours(date(add_hours(now(),8)),-32) ~ -8 = 北京前一日。
--     版本水位按该窗口当天样本计算，随插件商店更新自动滚动。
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

-- CREATE OR REPLACE 会把 state 置为 Suspended，必须 RESUME
ALTER TASK update_imm_newuser_activation_by_env_day RESUME;


-- ------------------------------------------------------------
-- §4  验收 SELECT（跑完逐条核对，下面数字是修复前只读模拟的预期值）
-- ------------------------------------------------------------
-- A. 结构：n_rows=1228、n_days=12、min=11-18、max=11-29、
--    总新装 1,098,932 / 总激活 357,989、n_batch=1（单批次灌入）。
--    注：1,098,932 是 new_install 合计，不是行数。
SELECT COUNT(*) AS n_rows, COUNT(DISTINCT dates) AS n_days,
       MIN(dates) AS min_d, MAX(dates) AS max_d,
       SUM(new_install) AS total_new, SUM(activation) AS total_act,
       COUNT(DISTINCT update_time) AS n_batch
FROM immdata.imm_newuser_activation_by_env_day;

-- A2. grain 唯一：dup=0
SELECT COUNT(*) AS dup FROM (
  SELECT dates,browser_name,env_bucket,version_group,COUNT(*) c
  FROM immdata.imm_newuser_activation_by_env_day
  GROUP BY 1,2,3,4 HAVING c>1
);

-- B. 分桶汇总（抗衰减后）：
--    旧内核 463598/17.8%、正常端 352862/64.7%、
--    Electron 269815/16.5%、userscript集成 7389/7.8%、
--    chrome_zip 5076/34.9%、dev 175/4.6%、内核未知 17/88.2%
SELECT env_bucket, SUM(new_install) AS ni, SUM(activation) AS ac,
  ROUND(100.0*SUM(activation)/NULLIF(SUM(new_install),0),1) AS rate
FROM immdata.imm_newuser_activation_by_env_day
GROUP BY env_bucket ORDER BY ni DESC;

-- C. Safari（应不受影响）：正常端 14299/10177/71.2%、
--    userscript集成 6401/239/3.7%、dev 167、chrome_zip 19
SELECT env_bucket, SUM(new_install) AS ni, SUM(activation) AS ac,
  ROUND(100.0*SUM(activation)/NULLIF(SUM(new_install),0),1) AS rate
FROM immdata.imm_newuser_activation_by_env_day
WHERE browser_name = 'Safari'
GROUP BY env_bucket ORDER BY ni DESC;

-- D. 正常端分浏览器：Chrome 133603/68.1%、Edge 76304/72.0%、
--    UC 48878/47.2%、Miui 26661/55.2%、Safari 14299/71.2%
SELECT browser_name, SUM(new_install) AS ni, SUM(activation) AS ac,
  ROUND(100.0*SUM(activation)/NULLIF(SUM(new_install),0),1) AS rate
FROM immdata.imm_newuser_activation_by_env_day
WHERE env_bucket = '正常端'
GROUP BY browser_name ORDER BY ni DESC LIMIT 8;

-- E. 11-29 单日分桶：正常端 25518/65.4%、Electron 19917/18.1%、
--    旧内核 19108/20.0%、chrome_zip 1421/9.2%、userscript 418/11.5%
SELECT env_bucket, SUM(new_install) AS ni, SUM(activation) AS ac,
  ROUND(100.0*SUM(activation)/NULLIF(SUM(new_install),0),1) AS rate
FROM immdata.imm_newuser_activation_by_env_day
WHERE dates = '2026-11-29'
GROUP BY env_bucket ORDER BY ni DESC;

-- F. TASK 状态：state=Started、owner=account_admin、
--    schedule=CRON 0 0 17 * * * TIMEZONE UTC
SELECT name, state, owner, warehouse, schedule, next_schedule_time
FROM system.tasks WHERE name='update_imm_newuser_activation_by_env_day';

-- G. TASK definition 必须含抗衰减新口径
--    （应见 vcode、quantile_disc、v90 - 4）
SELECT name, definition FROM system.tasks WHERE name='update_imm_newuser_activation_by_env_day';
