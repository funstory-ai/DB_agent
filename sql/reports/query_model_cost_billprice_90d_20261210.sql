-- T164 最近 90 天真实模型 / 供应商×模型 token 成本（账单反推价优先）
-- 任务档: docs/tasks/query_model_cost_billprice_20261210.md
-- 导出脚本: scripts/export_t164_model_cost_billprice.py（须 WF_TASK=T164）
-- 口径: 北京 9/12-12/10（90 北京日）= UTC timestamp [2026-09-11 16:00, 12-10 16:00)
--       仅 recordtype='capture'；分组键 actualresourceid（真实模型）/ (providername, actualresourceid)
--       不输出 resourcename 桶、不输出价表 model_name
-- 单价: 账单反推价(T110 recon 实付$/用量×1e6) > 后端 H:\imt-api\docs\routable-models-pricing.md > 同族估算
--       成本 = 用量×单价；无价模型留空；12-10 查询当天不完整日保留

-- Q1 供应商×模型 聚合（两张表的唯一同源；表1=本结果按模型再汇总）
SELECT providername, actualresourceid,
       count(*) AS n_rows,
       sum(inputusage) AS in_tok,
       sum(outputusage) AS out_tok
FROM immdata.token_used_aw
WHERE timestamp >= '2026-09-11 16:00:00'
  AND timestamp < '2026-12-10 16:00:00'
  AND recordtype = 'capture'
GROUP BY 1, 2;

-- Q2 逐日覆盖（验 90 天 + 12-10 不完整）
SELECT to_date(date_add(hour, 8, timestamp)) AS bj_day, count(*) AS n_rows
FROM immdata.token_used_aw
WHERE timestamp >= '2026-09-11 16:00:00'
  AND timestamp < '2026-12-10 16:00:00'
  AND recordtype = 'capture'
GROUP BY 1 ORDER BY 1;

-- Q3 全窗加总（P019 锚点：244,728,290,790 / 59,738,230,265 / 599,283,914）
SELECT sum(inputusage) AS in_tok, sum(outputusage) AS out_tok, count(*) AS n_rows
FROM immdata.token_used_aw
WHERE timestamp >= '2026-09-11 16:00:00'
  AND timestamp < '2026-12-10 16:00:00'
  AND recordtype = 'capture';

-- Q4 recordtype 分布
SELECT recordtype, count(*) AS n
FROM immdata.token_used_aw
WHERE timestamp >= '2026-09-11 16:00:00'
  AND timestamp < '2026-12-10 16:00:00'
GROUP BY 1 ORDER BY n DESC;

-- 单价来源（不入库，脚本内常量表；可核对源如下）
-- [账单反推价] output/ucloud_funstory_bill_recon_202609_202610.xlsx「逐模型对账_9月/10月」
--   的 input单价$/1M、output单价$/1M 列（= 实付$÷用量×1e6）：
--   gpt-6-luna 0.0756/0.3765 · gpt-6-sol 1.5059/7.5206 · terra 1.6483/9.7984
--   gpt-5-mini 0.2299/1.465 · gpt-5.4 1.5168/9.0286 · kimi-k2.6 0.8341/3.4115
--   ⚠ gpt-5.6-luna 9月 output 多计 230×(T110) → 反推价弃用，取 8月 0.1603/0.9604(T105)
--   ⚠ qwen3.5-plus 账单反推 in>out 反常(T139 output 72×多计) → 弃用，取后端 0.0514/0.3086
-- [后端价表] H:\imt-api\docs\routable-models-pricing.md 官价 + 已确认链路折后价（按真实模型名）
-- tmp_model_price 桶价不用（官方价对，但折后价 3 处口径差异、1 处漏填、且无逐模型价）
