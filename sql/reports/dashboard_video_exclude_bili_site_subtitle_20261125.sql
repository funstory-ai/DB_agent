-- T143 看板图表 SQL（口径已下沉到日表 TASK，查询不再现扫 user_behaviour）
-- 背景：T140→T141 曾把「剔 B 站 site 同语言未真翻译」放在查询层现算（慢）。
--       现已把同一剔除条件写进落表 TASK update_imm_event_device_count_by_utf8_day：
--       日表 imm_event_device_count_by_utf8_day 的 translate_video_subtitle 两列本身就是剔后值，
--       且已回填 2026-11-16~24。故看板 SQL 恢复为直接读日表，查询秒级。
-- 口径：剔 event_name='translate_video_subtitle' AND ex_char_arg2='bilibili'
--       AND ex_char_arg7='site' AND source_language=target_language（挂原文即上报、无真实翻译）；
--       B 站跨语言真翻译、非 B 站流量全部保留。
-- 边界：日表该剔除从 2026-11-16 起生效（此前 arg7 填充率仅 0.06%，路径未上线）。
-- 只读查询，输出列名与原看板一致，图表配置不用改。

SELECT to_start_of_day(TO_DATETIME(event_datetime)) AS dates,
       max(translate_video_subtitle) AS "MAX(translate_video_subtitle)"
FROM
  (SELECT e.dates as event_datetime,
          e.dau as dau,
          e.eventCount as eventCount,
          e.translated_new_user as translated_new_user,
          e.new_user as new_user,
          e.rate_of_new_user_translate as rate_of_new_user_translate,
          e.translate_video_subtitle as translate_video_subtitle,
          e.translate_video_subtitle_event as translate_video_subtitle_event,
          e.translate_manga as translate_manga,
          e.translate_manga_event as translate_manga_event,
          e.translate_input as translate_input,
          e.translate_input_event as translate_input_event,
          e.translate_image as translate_image,
          e.translate_image_event as translate_image_event,
          e.use_ai_subtitle as use_ai_subtitle,
          e.use_ai_subtitle_event as use_ai_subtitle_event,
          e.selection_translate as selection_translate,
          e.selection_translate_event as selection_translate_event,
          t.pdfReader as pdfReader,
          t.pdfReader_event as pdfReader_event,
          t.pdfProReader as pdfProReader,
          t.pdfProReader_event as pdfProReader_event,
          t.ebookBuilder as ebookBuilder,
          t.ebookBuilder_event as ebookBuilder_event,
          t.subtitleBuilder as subtitleBuilder,
          t.subtitleBuilder_event as subtitleBuilder_event
   FROM
     (SELECT dates,
             sum(IF(event_name='translate_page', device_count, 0)) as dau,
             sum(IF(event_name='translate_page', event_count, 0)) as eventCount,
             sum(IF(event_name='translate_page', new_device_count, 0)) as translated_new_user,
             sum(IF(event_name='init_page_daily', new_device_count, 0)) as new_user,
             sum(IF(event_name='translate_page', new_device_count, 0))/NULLIF(sum(IF(event_name='init_page_daily', new_device_count, 0)), 0) as rate_of_new_user_translate,
             sum(IF(event_name='translate_video_subtitle', device_count, 0)) as translate_video_subtitle,
             sum(IF(event_name='translate_video_subtitle', event_count, 0)) as translate_video_subtitle_event,
             sum(IF(event_name='translate_manga', device_count, 0)) as translate_manga,
             sum(IF(event_name='translate_manga', event_count, 0)) as translate_manga_event,
             sum(IF(event_name='translate_input', device_count, 0)) as translate_input,
             sum(IF(event_name='translate_input', event_count, 0)) as translate_input_event,
             sum(IF(event_name='translate_image', device_count, 0)) as translate_image,
             sum(IF(event_name='translate_image', event_count, 0)) as translate_image_event,
             sum(IF(event_name='use_ai_subtitle', device_count, 0)) as use_ai_subtitle,
             sum(IF(event_name='use_ai_subtitle', event_count, 0)) as use_ai_subtitle_event,
             sum(IF(event_name='selection_translate', device_count, 0)) as selection_translate,
             sum(IF(event_name='selection_translate', event_count, 0)) as selection_translate_event
      FROM immdata.imm_event_device_count_by_utf8_day
      GROUP BY dates) e
   LEFT JOIN
     (SELECT dates,
             sum(IF(page_type='pdfReader', device_count, 0)) as pdfReader,
             sum(IF(page_type='pdfReader', event_count, 0)) as pdfReader_event,
             sum(IF(page_type='pdfProReader', device_count, 0)) as pdfProReader,
             sum(IF(page_type='pdfProReader', event_count, 0)) as pdfProReader_event,
             sum(IF(page_type='ebookBuilder', device_count, 0)) as ebookBuilder,
             sum(IF(page_type='ebookBuilder', event_count, 0)) as ebookBuilder_event,
             sum(IF(page_type='subtitleBuilder', device_count, 0)) as subtitleBuilder,
             sum(IF(page_type='subtitleBuilder', event_count, 0)) as subtitleBuilder_event
      FROM immdata.imm_translate_page_device_count_by_utf8_day
      GROUP BY dates) t on e.dates = t.dates
   ORDER BY e.dates desc) AS virtual_table
GROUP BY to_start_of_day(TO_DATETIME(event_datetime))
ORDER BY dates DESC
