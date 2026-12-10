-- T163 最近 90 天各模型 / 各供应商 token 消耗估算成本（含两套单价）
-- 任务档: docs/tasks/query_model_token_cost_90d_20261210.md
-- 导出脚本: scripts/export_t163_model_token_cost.py（须 WF_TASK=T163）
-- 口径: 北京 9/12-12/10（90 北京日）= UTC timestamp [2026-09-11 16:00, 2026-12-10 16:00)
--       仅 recordtype='capture'；cachedinputusage 全 0 已折进 inputusage
--       单价按 resourcename 桶对齐 tmp_model_price（官方标价 + 折后价两套）
--       成本 = in/1e6*in价 + out/1e6*out价；无价桶成本留空（auto/deepl/doubao/...）
--       12-10 为查询当天不完整日，保留并标注

-- Q0 价格桶表（16 桶，两套单价）
SELECT resourcename, model_name, model_tier,
       official_input_price_per_1m, official_output_price_per_1m,
       input_price_per_1m, output_price_per_1m, discount_note, price_note
FROM immdata.tmp_model_price
ORDER BY resourcename;

-- Q1 分模型 / 分供应商共用的同源聚合（供应商 × 真实模型 × 价格桶）
-- 两张 Excel 表都从这一份结果在 Python 侧派生（P044 同源）
SELECT providername, actualresourceid, resourcename,
       count(*) AS n_rows,
       sum(inputusage) AS in_tok,
       sum(outputusage) AS out_tok
FROM immdata.token_used_aw
WHERE timestamp >= '2026-09-11 16:00:00'
  AND timestamp < '2026-12-10 16:00:00'
  AND recordtype = 'capture'
GROUP BY 1, 2, 3;

-- Q2 逐日覆盖（验 90 天全有数 + 12-10 不完整）
SELECT to_date(date_add(hour, 8, timestamp)) AS bj_day,
       count(*) AS n_rows,
       sum(inputusage) AS in_tok,
       sum(outputusage) AS out_tok
FROM immdata.token_used_aw
WHERE timestamp >= '2026-09-11 16:00:00'
  AND timestamp < '2026-12-10 16:00:00'
  AND recordtype = 'capture'
GROUP BY 1 ORDER BY 1;

-- Q3 全窗加总（P019 对账锚点：244,728,290,790 / 59,738,230,265 / 599,283,914）
SELECT sum(inputusage) AS in_tok, sum(outputusage) AS out_tok, count(*) AS n_rows
FROM immdata.token_used_aw
WHERE timestamp >= '2026-09-11 16:00:00'
  AND timestamp < '2026-12-10 16:00:00'
  AND recordtype = 'capture';

-- Q4 recordtype 分布（preauth/refund 不计入消耗）
SELECT recordtype, count(*) AS n
FROM immdata.token_used_aw
WHERE timestamp >= '2026-09-11 16:00:00'
  AND timestamp < '2026-12-10 16:00:00'
GROUP BY 1 ORDER BY n DESC;

-- Q5 无单价桶用量（成本留空、token 仍计）
SELECT resourcename, sum(inputusage) AS in_tok, sum(outputusage) AS out_tok
FROM immdata.token_used_aw
WHERE timestamp >= '2026-09-11 16:00:00'
  AND timestamp < '2026-12-10 16:00:00'
  AND recordtype = 'capture'
  AND resourcename IN ('auto','deepl','doubao','babel_doc','pdf_pro','comics','asr_audio','pics')
GROUP BY 1 ORDER BY in_tok DESC;
