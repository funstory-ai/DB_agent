-- T157 全功能翻译日活/周活/留存观察指标（飞书表格载体）
-- 复用现有 TASK：imm_event_device_count_by_utf8_day / imm_device_event_by_utf8_week /
--                imm_translate_biz_firstuse_weekly_retention —— 均不新建/不改定义
-- 事件全集 = T025 的 14 业务剔除侧栏(translateTextInSidePanel) = 13 个
-- 主体 device_id；全功能汇总必须跨事件 COUNT(DISTINCT device_id)，禁止相加

-- ============================================================
-- §1 全功能日活（飞书概览 new 加列）—— 北京日 T-1，直查 user_behaviour
--     实测单日 1.4s / 1292 万行，无需新中间表。
--     FEISHU_DATE_FILTER 由同步脚本注入，例如：
--       AND created_ts >= '2026-12-07 16:00:00' AND created_ts < '2026-12-08 16:00:00'
-- ============================================================
SELECT DATE(add_hours(created_ts, 8)) AS dates,
       COUNT(DISTINCT device_id) AS dau_all_func
FROM immdata.user_behaviour
WHERE version <> '1.11.4'
  /* FEISHU_DATE_FILTER */
  AND event_name IN (
    'translate_page','translate_video_subtitle','selection_translate','translate_input',
    'mouse_hover_translate','translate_image_client','translate_image','use_ai_subtitle',
    'translate_manga','screenshot_area_translate','translate_pdf','translate_pdf_pro','translate_ebook'
  )
  /* Rule A 油猴集成流量：与日表 TASK update_imm_event_device_count_by_utf8_day 一致 */
  /* ★坑：子查询必须 device_id IS NOT NULL，否则 NULL 混进 NOT IN 会让主查询全变 UNKNOWN→日活恒 0。
          实测 2026-12-06 RuleA 子集 28,092 行里有 3,282 行 NULL device_id，不修则 dau=0。 */
  AND device_id NOT IN (
    SELECT DISTINCT device_id FROM immdata.user_behaviour
    WHERE version <> '1.11.4'
      /* FEISHU_DATE_FILTER */
      AND device_id IS NOT NULL
      AND LOWER(TRIM(install_from)) = 'official_userscript'
      AND (LOWER(TRIM(os_name)) = 'ios' AND TRIM(browser_name) = 'Safari'
        OR LOWER(TRIM(os_name)) = 'macos' AND TRIM(browser_name) = 'Maxthon')
  )
GROUP BY dates;

-- ============================================================
-- §2 全功能周活（核对用；挂板实际用 §6 长表）—— 上一完整周，读周表（周一 UTC 00:02 就绪）
--     周表已含 14 事件，剔除侧栏后跨事件去重。
--     FEISHU_DATE_FILTER 注入：AND week_start_day = '2026-11-30'
-- ============================================================
SELECT week_start_day,
       COUNT(DISTINCT device_id) AS wau_all_func
FROM immdata.imm_device_event_by_utf8_week
WHERE event_name IN (
  'translate_page','translate_video_subtitle','selection_translate','translate_input',
  'mouse_hover_translate','translate_image_client','translate_image','use_ai_subtitle',
  'translate_manga','screenshot_area_translate','translate_pdf','translate_pdf_pro','translate_ebook'
)
  /* FEISHU_DATE_FILTER */
GROUP BY week_start_day;

-- ============================================================
-- §3 分功能周活 + 全功能汇总（核对用宽表，勿挂板：26 周 96s；挂板用 §6 长表）
--     同一 cohort 周内每业务去重设备；全功能列跨事件去重。
-- ============================================================
SELECT week_start_day,
  COUNT(DISTINCT IF(event_name='translate_page', device_id, NULL))            AS web,
  COUNT(DISTINCT IF(event_name='translate_video_subtitle', device_id, NULL))  AS video,
  COUNT(DISTINCT IF(event_name='selection_translate', device_id, NULL))       AS selection,
  COUNT(DISTINCT IF(event_name='translate_input', device_id, NULL))           AS input_space,
  COUNT(DISTINCT IF(event_name='mouse_hover_translate', device_id, NULL))     AS hover,
  COUNT(DISTINCT IF(event_name='translate_pdf', device_id, NULL))             AS pdf,
  COUNT(DISTINCT IF(event_name='translate_image_client', device_id, NULL))    AS image_free,
  COUNT(DISTINCT IF(event_name='translate_image', device_id, NULL))           AS image_pro,
  COUNT(DISTINCT IF(event_name='use_ai_subtitle', device_id, NULL))           AS ai_subtitle,
  COUNT(DISTINCT IF(event_name='translate_manga', device_id, NULL))           AS manga,
  COUNT(DISTINCT IF(event_name='translate_pdf_pro', device_id, NULL))         AS pdf_pro,
  COUNT(DISTINCT IF(event_name='translate_ebook', device_id, NULL))           AS ebook,
  COUNT(DISTINCT IF(event_name='screenshot_area_translate', device_id, NULL)) AS area_select,
  COUNT(DISTINCT device_id) AS all_func
FROM immdata.imm_device_event_by_utf8_week
WHERE event_name IN (
  'translate_page','translate_video_subtitle','selection_translate','translate_input',
  'mouse_hover_translate','translate_image_client','translate_image','use_ai_subtitle',
  'translate_manga','screenshot_area_translate','translate_pdf','translate_pdf_pro','translate_ebook'
)
  /* FEISHU_DATE_FILTER */
GROUP BY week_start_day;

-- ============================================================
-- §4 分功能留存 W1–W4 + 新激活（核对用；沿用 T025 现成看板，不新建）—— 直接读 T025 现成表
--     新激活 = cohort_devices（首次使用周设备数）；侧栏已剔除。
--     FEISHU_DATE_FILTER 注入：AND cohort_week_start = '2026-11-23'
-- ============================================================
SELECT biz_code, biz_name, cohort_week_start,
       cohort_devices AS new_activation,
       ret_w1_devices, ret_w2_devices, ret_w3_devices, ret_w4_devices,
       w1_retention_rate, w2_retention_rate, w3_retention_rate, w4_retention_rate
FROM immdata.imm_translate_biz_firstuse_weekly_retention
WHERE biz_code <> 'side_panel'
  /* FEISHU_DATE_FILTER */
ORDER BY biz_code, cohort_week_start;

-- ============================================================
-- §5 全功能周留存（观察指标 SQL；本期不上飞书/看板）—— 首次任意翻译周 cohort，W1–W4 任意翻译回访
--     需从周表按 device 聚合出"首次任一周"→ 与 T025 单业务留存同期形态。
--     观察窗内首次使用（窗口下界见 FEISHU_DATE_FILTER，实测 8 周窗 4.4s）；
--     与 T025 全历史首次 cohort 略有区别——老设备会被算作窗口首周，标注为观察指标。
--     FEISHU_DATE_FILTER 注入到 ev 的 week_start_day 过滤（下界 + 上界）。
-- ============================================================
WITH ev AS (
  SELECT DISTINCT week_start_day, device_id
  FROM immdata.imm_device_event_by_utf8_week
  WHERE event_name IN (
    'translate_page','translate_video_subtitle','selection_translate','translate_input',
    'mouse_hover_translate','translate_image_client','translate_image','use_ai_subtitle',
    'translate_manga','screenshot_area_translate','translate_pdf','translate_pdf_pro','translate_ebook'
  )
    /* FEISHU_DATE_FILTER */
),
firsts AS (
  SELECT device_id, MIN(week_start_day) AS first_week
  FROM ev GROUP BY device_id
),
labeled AS (
  SELECT f.first_week, f.device_id,
    MAX(CASE WHEN e.week_start_day = DATE_ADD(DAY, 7,  f.first_week) THEN 1 ELSE 0 END) AS r1,
    MAX(CASE WHEN e.week_start_day = DATE_ADD(DAY, 14, f.first_week) THEN 1 ELSE 0 END) AS r2,
    MAX(CASE WHEN e.week_start_day = DATE_ADD(DAY, 21, f.first_week) THEN 1 ELSE 0 END) AS r3,
    MAX(CASE WHEN e.week_start_day = DATE_ADD(DAY, 28, f.first_week) THEN 1 ELSE 0 END) AS r4
  FROM firsts f LEFT JOIN ev e ON e.device_id = f.device_id
    AND e.week_start_day >= DATE_ADD(DAY, 7, f.first_week)
    AND e.week_start_day <= DATE_ADD(DAY, 28, f.first_week)
  GROUP BY f.first_week, f.device_id
)
SELECT first_week AS cohort_week_start,
       COUNT(*) AS cohort_devices,
       SUM(r1) AS ret_w1_devices, SUM(r2) AS ret_w2_devices,
       SUM(r3) AS ret_w3_devices, SUM(r4) AS ret_w4_devices,
       SUM(r1)*1.0/COUNT(*) AS w1_retention_rate,
       SUM(r2)*1.0/COUNT(*) AS w2_retention_rate,
       SUM(r3)*1.0/COUNT(*) AS w3_retention_rate,
       SUM(r4)*1.0/COUNT(*) AS w4_retention_rate
FROM labeled
GROUP BY first_week
ORDER BY first_week;

-- ============================================================
-- §6 【可挂 Superset】分功能周活看板（飞书不建此表，改挂看板）
--     Dataset: ds_fullfunction_weekly_active
--     长表形态：week × event_name × wau，14 个 series
--     （13 业务 + __all_func__ 跨事件去重汇总）；Series 用 event_name，
--     __all_func__ 一条即"全功能周活"。滚动 26 周窗，实测 7.2s / 350 行。
--     源 imm_device_event_by_utf8_week（周一北京 08:02 就绪），无需新 TASK。
--     对比：宽表 13 列 COUNT(DISTINCT) 同窗要 96s，故挂板禁用宽表，必用本长表。
--     侧栏 translateTextInSidePanel 不在事件全集；__all_func__ 是合成 series 名，
--     不是库里事件，看板 Series 排序/筛选需显式识别。
-- ============================================================
WITH ev AS (
  SELECT week_start_day, event_name, device_id
  FROM immdata.imm_device_event_by_utf8_week
  WHERE event_name IN (
    'translate_page','translate_video_subtitle','selection_translate','translate_input',
    'mouse_hover_translate','translate_image_client','translate_image','use_ai_subtitle',
    'translate_manga','screenshot_area_translate','translate_pdf','translate_pdf_pro','translate_ebook'
  )
    AND week_start_day >= DATE_ADD(WEEK, -26, CURRENT_DATE())
), per_biz AS (
  SELECT week_start_day AS event_datetime, event_name, COUNT(DISTINCT device_id) AS wau
  FROM ev GROUP BY week_start_day, event_name
), all_biz AS (
  SELECT week_start_day AS event_datetime, '__all_func__' AS event_name,
         COUNT(DISTINCT device_id) AS wau
  FROM ev GROUP BY week_start_day
)
SELECT * FROM per_biz
UNION ALL
SELECT * FROM all_biz
ORDER BY event_datetime, event_name;
