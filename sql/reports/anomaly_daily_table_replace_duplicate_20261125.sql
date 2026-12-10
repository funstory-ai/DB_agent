-- T148 核查：今天回填后日表是否残留老行、视频汇总是否翻倍（只读）
-- 窗口：北京日 2026-11-16 ~ 2026-11-24
-- 判断：主键重复行数 = 0，且视频逐日汇总 = T143 剔后基准，则无翻倍。

-- ===QUERY===
-- Q1 主键重复明细（老行未覆盖会在这里出现，同一主键 >1 行）
SELECT dates, event_name, os_name, platform_type, browser_name,
       COUNT(*) AS n_rows, COUNT(DISTINCT update_time) AS n_update_times,
       MIN(update_time) AS first_update, MAX(update_time) AS last_update
FROM immdata.imm_event_device_count_by_utf8_day
WHERE dates >= '2026-11-16' AND dates <= '2026-11-24'
GROUP BY dates, event_name, os_name, platform_type, browser_name
HAVING COUNT(*) > 1
ORDER BY n_rows DESC
LIMIT 50;

-- ===QUERY===
-- Q2 每日主键数 vs 行数 + 视频汇总（与 T143 P019-3 剔后基准对比）
SELECT dates,
       COUNT(*) AS n_rows,
       SUM(CASE WHEN n > 1 THEN 1 ELSE 0 END) AS dup_keys,
       SUM(CASE WHEN n > 1 THEN n ELSE 0 END) AS rows_in_dup_keys,
       MAX(n) AS max_rows_per_key,
       SUM(video_dev) AS video_device_sum,
       SUM(video_ev) AS video_event_sum,
       SUM(web_dau) AS web_dau_sum,
       MIN(first_update) AS min_update,
       MAX(last_update) AS max_update
FROM (
  SELECT dates, event_name, os_name, platform_type, browser_name,
         COUNT(*) AS n,
         SUM(IF(event_name='translate_video_subtitle', device_count, 0)) AS video_dev,
         SUM(IF(event_name='translate_video_subtitle', event_count, 0)) AS video_ev,
         SUM(IF(event_name='translate_page', device_count, 0)) AS web_dau,
         MIN(update_time) AS first_update, MAX(update_time) AS last_update
  FROM immdata.imm_event_device_count_by_utf8_day
  WHERE dates >= '2026-11-16' AND dates <= '2026-11-24'
  GROUP BY dates, event_name, os_name, platform_type, browser_name
) t
GROUP BY dates
ORDER BY dates;

-- ===QUERY===
-- Q3 今日写入戳覆盖哪些日期（是否只动了回填窗）
SELECT dates, COUNT(*) AS n_rows,
       MIN(update_time) AS min_update, MAX(update_time) AS max_update
FROM immdata.imm_event_device_count_by_utf8_day
WHERE update_time >= '2026-11-25 00:00:00'
GROUP BY dates
ORDER BY dates;

-- ===QUERY===
-- Q4 视频行按 update_time 日期分层（同一天视频行是否出现两个写入批次）
SELECT dates,
       to_date(update_time) AS update_date,
       COUNT(*) AS n_rows,
       SUM(device_count) AS video_device_sum,
       SUM(event_count) AS video_event_sum
FROM immdata.imm_event_device_count_by_utf8_day
WHERE dates >= '2026-11-16' AND dates <= '2026-11-24'
  AND event_name = 'translate_video_subtitle'
GROUP BY dates, to_date(update_time)
ORDER BY dates, update_date;
