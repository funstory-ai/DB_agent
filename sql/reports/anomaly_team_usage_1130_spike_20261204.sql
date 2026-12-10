-- T155：团队版用量看板 11-30 突增定位（只读诊断）
-- 留档：docs/tasks/anomaly_team_usage_1130_spike_20261204.md
-- 结论：原表 11-30 / 12-01 两个业务日被写入「全局量复制到每个租户」的脏数据；
--       看板 SQL 三层聚合与原表同粒度完全一致，不是看板放大。
-- 注意：Q0 外层写死日期是用户调试窗，按 P029 不可直接挂 Superset。

-- Q0 用户提供的看板 SQL（原样复现，仅诊断用）
SELECT to_start_of_day(TO_DATETIME(usage_date)) AS usage_date,
tenant_name AS tenant_name,
sum("SUM(daily_usage)") AS "SUM(SUM(daily_usage))"
FROM
(SELECT CAST(usage_date AS DATE) AS usage_date,
tenant_name AS tenant_name,
sum(daily_usage) AS "SUM(daily_usage)"
FROM
(SELECT CAST(u.tenantdate AS DATE) AS usage_date,
t.id AS tenant_id,
COALESCE(t.tenantname, CONCAT('tenant_', CAST(u.tenantid AS STRING))) AS tenant_name,
SUM(u.usage) AS daily_usage
FROM immdata.imt_teamusagedaily u
LEFT JOIN immdata.imt_teamtenant t ON u.tenantid = t.id
AND COALESCE(t.isdeleted, 0) = 0
WHERE COALESCE(u.isdeleted, 0) = 0
AND (u.modelname LIKE '%Input'
OR u.modelname LIKE '%Output')
GROUP BY CAST(u.tenantdate AS DATE),
t.id,
COALESCE(t.tenantname, CONCAT('tenant_', CAST(u.tenantid AS STRING)))) AS virtual_table
WHERE usage_date >= DATEADD(day, -90, NOW())
AND usage_date < NOW()
GROUP BY CAST(usage_date AS DATE),
tenant_name
ORDER BY "SUM(daily_usage)" DESC) AS virtual_table
WHERE usage_date >= to_date('2026-11-04')
AND usage_date < to_date('2026-12-04')
GROUP BY to_start_of_day(TO_DATETIME(usage_date)),
tenant_name
ORDER BY "SUM(SUM(daily_usage))" DESC
LIMIT 10000;

-- Q1 原表同口径日总量：与 Q0 逐日逐格相等（11-30 = 1,364,987,083）
SELECT CAST(tenantdate AS DATE) AS d,
       COUNT(*) AS rows_cnt,
       COUNT(DISTINCT tenantid) AS tenants,
       SUM(usage) AS usage_sum
FROM immdata.imt_teamusagedaily
WHERE COALESCE(isdeleted,0)=0
  AND CAST(tenantdate AS DATE)>=to_date('2026-11-04')
  AND CAST(tenantdate AS DATE)<to_date('2026-12-04')
  AND (modelname LIKE '%Input' OR modelname LIKE '%Output')
GROUP BY CAST(tenantdate AS DATE) ORDER BY d;

-- Q2 11-30 逐租户：10/25 租户超过 5,400 万，平时只有 1~2 个租户有用量
SELECT u.tenantid, t.tenantname, SUM(u.usage) AS raw_sum,
       MAX(CASE WHEN u.modelname='DeepSeekInput' THEN u.usage END) AS deepseek_input
FROM immdata.imt_teamusagedaily u
LEFT JOIN immdata.imt_teamtenant t ON u.tenantid=t.id AND COALESCE(t.isdeleted,0)=0
WHERE COALESCE(u.isdeleted,0)=0
  AND CAST(u.tenantdate AS DATE)=to_date('2026-11-30')
  AND (u.modelname LIKE '%Input' OR u.modelname LIKE '%Output')
GROUP BY u.tenantid, t.tenantname ORDER BY raw_sum DESC;

-- Q3 11-30 每个模型 25 个租户的 usage 取值个数：DeepSeekInput 只有 4 个取值，20 个租户完全相同
SELECT modelname, COUNT(*) AS n, COUNT(DISTINCT usage) AS distinct_usage,
       MIN(usage) AS mn, MAX(usage) AS mx
FROM immdata.imt_teamusagedaily
WHERE COALESCE(isdeleted,0)=0
  AND CAST(tenantdate AS DATE)=to_date('2026-11-30')
  AND (modelname LIKE '%Input' OR modelname LIKE '%Output')
GROUP BY modelname ORDER BY mx DESC;

-- Q4 决定性反证：9 个 quota=1,000,000 的试用租户，11-30 却各记 26,912,084、12-01 各记 7,985,829
SELECT t.id, t.tenantname, t.tokensquotamax,
  MAX(CASE WHEN CAST(u.tenantdate AS DATE)=to_date('2026-11-30') THEN u.usage END) AS u1130,
  MAX(CASE WHEN CAST(u.tenantdate AS DATE)=to_date('2026-12-01') THEN u.usage END) AS u1201
FROM immdata.imt_teamtenant t
JOIN immdata.imt_teamusagedaily u ON u.tenantid=t.id
WHERE u.modelname='DeepSeekInput' AND COALESCE(u.isdeleted,0)=0
  AND t.tokensquotamax=1000000
  AND CAST(u.tenantdate AS DATE) IN (to_date('2026-11-30'),to_date('2026-12-01'))
GROUP BY t.id, t.tenantname, t.tokensquotamax ORDER BY t.id;

-- Q5 全历史扫描：找出「所有租户同日都有非零且取值高度集中」的日期
SELECT CAST(tenantdate AS DATE) AS d,
  COUNT(*) AS rows_cnt,
  SUM(CASE WHEN usage>0 THEN 1 ELSE 0 END) AS nonzero_rows,
  COUNT(DISTINCT usage) AS distinct_usage,
  MIN(usage) AS min_u, MAX(usage) AS max_u, SUM(usage) AS total
FROM immdata.imt_teamusagedaily
WHERE COALESCE(isdeleted,0)=0 AND modelname='DeepSeekInput'
GROUP BY CAST(tenantdate AS DATE) ORDER BY d;

-- Q6 离散度对照：11-30 / 12-01 max/min≈1，11-09 / 11-10 为 5~10 倍（后者更像真实多租户分布）
SELECT CAST(tenantdate AS DATE) AS d,
  SUM(CASE WHEN usage>0 THEN 1 ELSE 0 END) AS nonzero,
  MIN(usage) AS mn, MAX(usage) AS mx,
  ROUND(MAX(usage)*1.0/NULLIF(MIN(usage),0),2) AS max_min_ratio,
  COUNT(DISTINCT usage) AS du
FROM immdata.imt_teamusagedaily
WHERE COALESCE(isdeleted,0)=0 AND modelname='DeepSeekInput'
  AND CAST(tenantdate AS DATE) IN
    (to_date('2026-11-09'),to_date('2026-11-10'),to_date('2026-11-30'),to_date('2026-12-01'))
GROUP BY CAST(tenantdate AS DATE) ORDER BY d;
