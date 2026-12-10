-- ============================================================
-- T149 清理：REPLACE INTO ... ON 主键遇 NULL 未覆盖导致的同键重复行
-- 生成日期：2026-11-25  核查任务：T149（docs/tasks/anomaly_replace_null_key_fullscan_20261125.md）
--
-- 【执行人】由用户自行执行（AI 不连库写）
-- 【范围】immdata.imm_event_device_count_by_utf8_day（主表，全历史重复）
--         immdata.imm_event_device_count_by_utf8_day_M（M 表，2026-03-09 一天）
-- 【策略】同键多行只保留 MAX(update_time) 一行；删掉所有「存在同键更新行」的旧行。
--        键列含 NULL，故用 COALESCE 哨兵做 NULL 安全比较（哨兵实测 0 碰撞）。
-- 【实测】主表重复键 452,313（含 11-16~24 的 383,126 + 历史 2025-04/05/11 等），
--        待删行 549,758；M 表重复键 9,134（2026-03-09），待删行 21,366。
--        同键同 update_time 的行实测 0 组 ⇒ 保留行唯一、不会误删。
-- 【边界】非 NULL 键全表 1,954,792 个键重复数 0 ⇒ 不会被碰。
--         11-17 视频那条老行（unknown/unknown/Chrome, device=1）无可覆盖它的新行
--         （该键只有 1 行），不会被删；T143 交付的 343,091 保持不变。
-- 【安全】先跑 §0 预检 → §1/§2 删除 → §3 验收；每步单独执行。
--         删除是 DML，执行前请自行确认备份/时间旅行可用。
-- ============================================================

-- ------------------------------------------------------------
-- §0 预检（只读）：确认待删行数与预期一致
-- ------------------------------------------------------------
-- 主表待删 = 549,758；M 表待删 = 21,366；11-16~24 子集 = 424,540
SELECT 'main_all' AS scope, COUNT(*) AS rows_to_delete
FROM immdata.imm_event_device_count_by_utf8_day AS a
WHERE EXISTS (
  SELECT 1 FROM immdata.imm_event_device_count_by_utf8_day AS b
  WHERE a.dates = b.dates
    AND COALESCE(a.event_name, '__WB_NULL_SENTINEL__') = COALESCE(b.event_name, '__WB_NULL_SENTINEL__')
    AND COALESCE(a.os_name, '__WB_NULL_SENTINEL__') = COALESCE(b.os_name, '__WB_NULL_SENTINEL__')
    AND COALESCE(a.platform_type, '__WB_NULL_SENTINEL__') = COALESCE(b.platform_type, '__WB_NULL_SENTINEL__')
    AND COALESCE(a.browser_name, '__WB_NULL_SENTINEL__') = COALESCE(b.browser_name, '__WB_NULL_SENTINEL__')
    AND b.update_time > a.update_time
)
UNION ALL
SELECT 'main_1116_1124', COUNT(*)
FROM immdata.imm_event_device_count_by_utf8_day AS a
WHERE a.dates >= '2026-11-16' AND a.dates <= '2026-11-24'
  AND EXISTS (
    SELECT 1 FROM immdata.imm_event_device_count_by_utf8_day AS b
    WHERE a.dates = b.dates
      AND COALESCE(a.event_name, '__WB_NULL_SENTINEL__') = COALESCE(b.event_name, '__WB_NULL_SENTINEL__')
      AND COALESCE(a.os_name, '__WB_NULL_SENTINEL__') = COALESCE(b.os_name, '__WB_NULL_SENTINEL__')
      AND COALESCE(a.platform_type, '__WB_NULL_SENTINEL__') = COALESCE(b.platform_type, '__WB_NULL_SENTINEL__')
      AND COALESCE(a.browser_name, '__WB_NULL_SENTINEL__') = COALESCE(b.browser_name, '__WB_NULL_SENTINEL__')
      AND b.update_time > a.update_time
  )
UNION ALL
SELECT 'M_all', COUNT(*)
FROM immdata.imm_event_device_count_by_utf8_day_M AS a
WHERE EXISTS (
  SELECT 1 FROM immdata.imm_event_device_count_by_utf8_day_M AS b
  WHERE a.dates = b.dates
    AND COALESCE(a.event_name, '__WB_NULL_SENTINEL__') = COALESCE(b.event_name, '__WB_NULL_SENTINEL__')
    AND COALESCE(a.os_name, '__WB_NULL_SENTINEL__') = COALESCE(b.os_name, '__WB_NULL_SENTINEL__')
    AND COALESCE(a.platform_type, '__WB_NULL_SENTINEL__') = COALESCE(b.platform_type, '__WB_NULL_SENTINEL__')
    AND COALESCE(a.browser_name, '__WB_NULL_SENTINEL__') = COALESCE(b.browser_name, '__WB_NULL_SENTINEL__')
    AND b.update_time > a.update_time
);

-- ------------------------------------------------------------
-- §1 删除主表旧行（只删有更新同键行的那些；保留每键最新一行）
-- ------------------------------------------------------------
DELETE FROM immdata.imm_event_device_count_by_utf8_day AS a
WHERE EXISTS (
  SELECT 1 FROM immdata.imm_event_device_count_by_utf8_day AS b
  WHERE a.dates = b.dates
    AND COALESCE(a.event_name, '__WB_NULL_SENTINEL__') = COALESCE(b.event_name, '__WB_NULL_SENTINEL__')
    AND COALESCE(a.os_name, '__WB_NULL_SENTINEL__') = COALESCE(b.os_name, '__WB_NULL_SENTINEL__')
    AND COALESCE(a.platform_type, '__WB_NULL_SENTINEL__') = COALESCE(b.platform_type, '__WB_NULL_SENTINEL__')
    AND COALESCE(a.browser_name, '__WB_NULL_SENTINEL__') = COALESCE(b.browser_name, '__WB_NULL_SENTINEL__')
    AND b.update_time > a.update_time
);

-- 若只想先处理今天回填的 9 天（更保守），改用下面这条替代 §1：
-- DELETE FROM immdata.imm_event_device_count_by_utf8_day AS a
-- WHERE a.dates >= '2026-11-16' AND a.dates <= '2026-11-24'
--   AND EXISTS (
--     SELECT 1 FROM immdata.imm_event_device_count_by_utf8_day AS b
--     WHERE a.dates = b.dates
--       AND COALESCE(a.event_name, '__WB_NULL_SENTINEL__') = COALESCE(b.event_name, '__WB_NULL_SENTINEL__')
--       AND COALESCE(a.os_name, '__WB_NULL_SENTINEL__') = COALESCE(b.os_name, '__WB_NULL_SENTINEL__')
--       AND COALESCE(a.platform_type, '__WB_NULL_SENTINEL__') = COALESCE(b.platform_type, '__WB_NULL_SENTINEL__')
--       AND COALESCE(a.browser_name, '__WB_NULL_SENTINEL__') = COALESCE(b.browser_name, '__WB_NULL_SENTINEL__')
--       AND b.update_time > a.update_time
--   );

-- ------------------------------------------------------------
-- §2 删除 M 表旧行（2026-03-09 一天，重复键 9,134）
-- ------------------------------------------------------------
DELETE FROM immdata.imm_event_device_count_by_utf8_day_M AS a
WHERE EXISTS (
  SELECT 1 FROM immdata.imm_event_device_count_by_utf8_day_M AS b
  WHERE a.dates = b.dates
    AND COALESCE(a.event_name, '__WB_NULL_SENTINEL__') = COALESCE(b.event_name, '__WB_NULL_SENTINEL__')
    AND COALESCE(a.os_name, '__WB_NULL_SENTINEL__') = COALESCE(b.os_name, '__WB_NULL_SENTINEL__')
    AND COALESCE(a.platform_type, '__WB_NULL_SENTINEL__') = COALESCE(b.platform_type, '__WB_NULL_SENTINEL__')
    AND COALESCE(a.browser_name, '__WB_NULL_SENTINEL__') = COALESCE(b.browser_name, '__WB_NULL_SENTINEL__')
    AND b.update_time > a.update_time
);

-- ------------------------------------------------------------
-- §3 验收（只读）：三项都应为 0 / 相符
-- ------------------------------------------------------------
-- A. 两表重复键应为 0
SELECT 'main_dup' AS scope, COUNT(*) AS dup_keys FROM (
  SELECT dates, event_name, os_name, platform_type, browser_name, COUNT(*) n
  FROM immdata.imm_event_device_count_by_utf8_day
  GROUP BY dates, event_name, os_name, platform_type, browser_name HAVING COUNT(*) > 1
) UNION ALL
SELECT 'M_dup', COUNT(*) FROM (
  SELECT dates, event_name, os_name, platform_type, browser_name, COUNT(*) n
  FROM immdata.imm_event_device_count_by_utf8_day_M
  GROUP BY dates, event_name, os_name, platform_type, browser_name HAVING COUNT(*) > 1
);

-- B. 看板 8 事件 11-16~24 合计应与下列期望逐项相等（与清理前一致）
-- init_page_daily 33,439,550 / selection_translate 1,216,310 / translate_image 45,639
-- translate_input 521,859 / translate_manga 8,105 / translate_page 6,537,721
-- translate_video_subtitle 2,999,963 / use_ai_subtitle 41,521
SELECT event_name, SUM(device_count) AS total
FROM immdata.imm_event_device_count_by_utf8_day
WHERE dates >= '2026-11-16' AND dates <= '2026-11-24'
  AND event_name IN ('translate_page','init_page_daily','translate_video_subtitle',
                     'translate_manga','translate_input','translate_image',
                     'use_ai_subtitle','selection_translate')
GROUP BY event_name ORDER BY event_name;

-- C. 卸载事件 11-16~23 应回到日均约 7.3k（不再是 2×），11-24 约 7,459（不再是 3×）
SELECT dates, SUM(device_count) AS uninstall_dev
FROM immdata.imm_event_device_count_by_utf8_day
WHERE event_name = 'uninstall' AND dates >= '2026-11-09' AND dates <= '2026-11-24'
GROUP BY dates ORDER BY dates;
