-- T139 GCP 2026-09 / 2026-10 账单 vs immdata.token_used_aw（Google / Vertex Gemini）
-- 账单：C:\Users\86933\Downloads\沉浸式翻译 9-10 (1).xlsx；口径同 T013(7月)/T039(8月)
-- 价格（官方 Vertex 标价，与账单反推完全一致，见任务文档）：
--   Gemini 3 Flash:  text in $0.5/1M, out $3.0/1M, caching $0.05/1M
--   Gemini 3.0/3.1 Pro: text in $2.0/1M, out $12.0/1M, caching $0.2/1M
--   65折 = ×0.65（整票，含 $2000/月 Enterprise Plus 订阅）
-- 库内 resourcename 仍为旧值：gemini=Flash, gemini_25_pro_preview=Pro
-- cachedinputusage 全 0（已折进 inputusage，imt-api 硬编码）
-- 9月账单主行使用窗 9/1–9/30；10月账单主行标注 9/25–10/31（对齐窗含 9/25–9/30）
-- timestamp 为 UTC，与 T039 相同不做 +8h（GCP 账单按 UTC 使用日）

-- 1) 9 月：日历窗 9/1–10/1 标价 / 65折
WITH u AS (
  SELECT resourcename,
         SUM(COALESCE(inputusage,0)) AS in_t,
         SUM(COALESCE(outputusage,0)) AS out_t
  FROM immdata.token_used_aw
  WHERE providername='Google' AND recordtype='capture'
    AND timestamp >= '2026-09-01' AND timestamp < '2026-10-01'
  GROUP BY resourcename
)
SELECT 'sep_calendar' AS win, resourcename, in_t, out_t,
  ROUND(CASE resourcename
    WHEN 'gemini' THEN in_t/1e6*0.5 + out_t/1e6*3.0
    WHEN 'gemini_25_pro_preview' THEN in_t/1e6*2.0 + out_t/1e6*12.0
    ELSE 0 END, 2) AS list_usd,
  ROUND(CASE resourcename
    WHEN 'gemini' THEN in_t/1e6*0.33 + out_t/1e6*1.95
    WHEN 'gemini_25_pro_preview' THEN in_t/1e6*1.3 + out_t/1e6*7.8
    ELSE 0 END, 2) AS usd_65pct
FROM u ORDER BY resourcename;

-- 2) 10 月：日历窗 10/1–11/1
WITH u AS (
  SELECT resourcename,
         SUM(COALESCE(inputusage,0)) AS in_t,
         SUM(COALESCE(outputusage,0)) AS out_t
  FROM immdata.token_used_aw
  WHERE providername='Google' AND recordtype='capture'
    AND timestamp >= '2026-10-01' AND timestamp < '2026-11-01'
  GROUP BY resourcename
)
SELECT 'oct_calendar' AS win, resourcename, in_t, out_t,
  ROUND(CASE resourcename
    WHEN 'gemini' THEN in_t/1e6*0.5 + out_t/1e6*3.0
    WHEN 'gemini_25_pro_preview' THEN in_t/1e6*2.0 + out_t/1e6*12.0
    ELSE 0 END, 2) AS list_usd,
  ROUND(CASE resourcename
    WHEN 'gemini' THEN in_t/1e6*0.33 + out_t/1e6*1.95
    WHEN 'gemini_25_pro_preview' THEN in_t/1e6*1.3 + out_t/1e6*7.8
    ELSE 0 END, 2) AS usd_65pct
FROM u ORDER BY resourcename;

-- 3) 10 月账单对齐窗 9/25–11/1（主行使用起止 9/25–10/31）
WITH u AS (
  SELECT resourcename,
         SUM(COALESCE(inputusage,0)) AS in_t,
         SUM(COALESCE(outputusage,0)) AS out_t
  FROM immdata.token_used_aw
  WHERE providername='Google' AND recordtype='capture'
    AND timestamp >= '2026-09-25' AND timestamp < '2026-11-01'
  GROUP BY resourcename
)
SELECT 'oct_bill_window' AS win, resourcename, in_t, out_t,
  ROUND(CASE resourcename
    WHEN 'gemini' THEN in_t/1e6*0.5 + out_t/1e6*3.0
    WHEN 'gemini_25_pro_preview' THEN in_t/1e6*2.0 + out_t/1e6*12.0
    ELSE 0 END, 2) AS list_usd,
  ROUND(CASE resourcename
    WHEN 'gemini' THEN in_t/1e6*0.33 + out_t/1e6*1.95
    WHEN 'gemini_25_pro_preview' THEN in_t/1e6*1.3 + out_t/1e6*7.8
    ELSE 0 END, 2) AS usd_65pct
FROM u ORDER BY resourcename;

-- 4) 9/25–9/30 尾部（判断 10 月账单窗是否含这段）
SELECT resourcename,
  SUM(COALESCE(inputusage,0)) AS in_t,
  SUM(COALESCE(outputusage,0)) AS out_t,
  ROUND(CASE resourcename
    WHEN 'gemini' THEN SUM(inputusage)/1e6*0.5 + SUM(outputusage)/1e6*3.0
    WHEN 'gemini_25_pro_preview' THEN SUM(inputusage)/1e6*2.0 + SUM(outputusage)/1e6*12.0
    ELSE 0 END, 2) AS list_usd
FROM immdata.token_used_aw
WHERE providername='Google' AND recordtype='capture'
  AND timestamp >= '2026-09-25' AND timestamp < '2026-10-01'
GROUP BY resourcename ORDER BY resourcename;

-- 5) 日级完整性（9/1–10/31）
SELECT to_date(timestamp) AS dt,
  SUM(COALESCE(inputusage,0) + COALESCE(outputusage,0)) AS total_tokens,
  COUNT(*) AS row_cnt
FROM immdata.token_used_aw
WHERE providername='Google' AND recordtype='capture'
  AND timestamp >= '2026-09-01' AND timestamp < '2026-11-01'
GROUP BY 1 ORDER BY 1;
