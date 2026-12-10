-- T165 繁中（zh-TW）历史累计：新装量 / 激活量 / 注册量
-- 锚点：最近完整日 2026-12-09（北京）= UTC 2026-12-09 16:00 上界
-- 主体：新装/激活=设备 device；注册=账号 userid（P020 母语归并）
-- 全历史扫描重，三查询分开跑；只读。
-- 口径见 docs/tasks/query_zhtw_cumulative_install_activation_register_20261210.md

-- ============================================================
-- Q1 新装量（设备级，累计去重）
-- init_page_daily + is_new_user_today='1'，限母语 zh-TW 设备
-- created_ts 上界用常量，保分区裁剪；禁对时间列套函数
-- ============================================================
SELECT count(DISTINCT b.device_id) AS inst_devices
FROM immdata.user_behaviour b
INNER JOIN (
    SELECT device_id
    FROM immdata.imm_device_native_language
    WHERE native_language = 'zh-TW'
) n ON b.device_id = n.device_id
WHERE b.created_ts >= '2024-09-01 00:00:00'
  AND b.created_ts <  '2026-12-10 16:00:00'
  AND b.event_name = 'init_page_daily'
  AND b.is_new_user_today = '1';

-- ============================================================
-- Q2 激活量（设备级，累计去重）
-- translate_page + is_new_user_today='1'，限母语 zh-TW 设备
-- ============================================================
SELECT count(DISTINCT b.device_id) AS act_devices
FROM immdata.user_behaviour b
INNER JOIN (
    SELECT device_id
    FROM immdata.imm_device_native_language
    WHERE native_language = 'zh-TW'
) n ON b.device_id = n.device_id
WHERE b.created_ts >= '2024-09-01 00:00:00'
  AND b.created_ts <  '2026-12-10 16:00:00'
  AND b.event_name = 'translate_page'
  AND b.is_new_user_today = '1';

-- ============================================================
-- Q3 注册量（账号级，P020 母语归并）
-- 账号母语 = 该 userid 下所有设备按 native_language 对 cnt 求和，最大者
-- 取母语=zh-TW 的账号；createtime 为注册时间（锚点前）
-- 注意：userid 对齐 imt_userinfo.id（非 uid）
-- ============================================================
WITH u AS (
    SELECT userid, native_language, SUM(cnt) AS s
    FROM immdata.imm_device_native_language
    WHERE native_language IS NOT NULL AND native_language <> ''
      AND userid IS NOT NULL AND userid <> ''
    GROUP BY userid, native_language
), ranked AS (
    SELECT userid, native_language, s,
           ROW_NUMBER() OVER (PARTITION BY userid ORDER BY s DESC, native_language) AS rn
    FROM u
)
SELECT count(*) AS zhtw_accounts
FROM ranked r
JOIN immdata.imt_userinfo ui ON CAST(r.userid AS BIGINT) = ui.id
WHERE r.rn = 1
  AND r.native_language = 'zh-TW'
  AND ui.createtime < '2026-12-10 16:00:00';

-- ============================================================
-- 抽样对照（P019）：日表 2026-11 zh-TW 新装/激活，与同月行为表 JOIN 口径交叉
-- 日表：sum(new_install)=50194, sum(new_activation)=30126
-- 行为表同月 JOIN：inst=50321（差 0.25%），act 见任务文档
-- ============================================================
SELECT date_format(dt, '%Y-%m') AS ym,
       sum(new_install) AS inst, sum(new_activation) AS act, count(*) AS d
FROM immdata.ads_language_daily_overview
WHERE native_language = 'zh-TW'
  AND dt >= '2026-11-01' AND dt < '2026-12-01'
GROUP BY date_format(dt, '%Y-%m');
