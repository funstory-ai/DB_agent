-- T156 团队版用量 12-05/12-06 偏低诊断（只读）
-- 口径：Input/Output 模型，COALESCE(isdeleted,0)=0，按 tenantdate 分日；主体 tenantid
-- 结论：数仓 = OSS 直抽快照 = MySQL 源表实时，同步未缩小；源表数据为正常分租户形态，非脏数据

-- 1. 数仓逐日总量（定位低量日与写入时间）
SELECT CAST(tenantdate AS DATE) AS d,
       COUNT(*) AS rows_cnt,
       COUNT(DISTINCT tenantid) AS tenants,
       SUM(CASE WHEN usage > 0 THEN 1 ELSE 0 END) AS nonzero_rows,
       SUM(CASE WHEN modelname LIKE '%Input%' OR modelname LIKE '%Output%' THEN usage ELSE 0 END) AS io_usage,
       SUM(usage) AS all_usage,
       MAX(updatetime) AS max_ut
FROM immdata.imt_teamusagedaily
WHERE COALESCE(isdeleted, 0) = 0
  AND CAST(tenantdate AS DATE) >= to_date('2026-11-28')
  AND CAST(tenantdate AS DATE) <= to_date('2026-12-07')
GROUP BY CAST(tenantdate AS DATE)
ORDER BY d;

-- 2. 主要租户 10 日合计（找贡献最大的租户）
SELECT u.tenantid,
       COALESCE(t.tenantname, CONCAT('tenant_', CAST(u.tenantid AS STRING))) AS tname,
       SUM(u.usage) AS total_10d
FROM immdata.imt_teamusagedaily u
LEFT JOIN immdata.imt_teamtenant t ON u.tenantid = t.id AND COALESCE(t.isdeleted, 0) = 0
WHERE COALESCE(u.isdeleted, 0) = 0
  AND (u.modelname LIKE '%Input%' OR u.modelname LIKE '%Output%')
  AND CAST(u.tenantdate AS DATE) >= to_date('2026-11-28')
  AND CAST(u.tenantdate AS DATE) <= to_date('2026-12-07')
GROUP BY u.tenantid, COALESCE(t.tenantname, CONCAT('tenant_', CAST(u.tenantid AS STRING)))
ORDER BY total_10d DESC
LIMIT 10;

-- 3. 具体账号前后对比：租户 22（大同人和数据）逐日 Input/Output 合计
SELECT CAST(u.tenantdate AS DATE) AS d, u.tenantid, t.tenantname,
       SUM(u.usage) AS usage, MAX(u.updatetime) AS max_ut
FROM immdata.imt_teamusagedaily u
LEFT JOIN immdata.imt_teamtenant t ON u.tenantid = t.id AND COALESCE(t.isdeleted, 0) = 0
WHERE u.tenantid = 22 AND COALESCE(u.isdeleted, 0) = 0
  AND (u.modelname LIKE '%Input%' OR u.modelname LIKE '%Output%')
  AND CAST(u.tenantdate AS DATE) >= to_date('2026-11-28')
  AND CAST(u.tenantdate AS DATE) <= to_date('2026-12-07')
GROUP BY CAST(u.tenantdate AS DATE), u.tenantid, t.tenantname
ORDER BY d;

-- 4. 租户 22 模型级逐日（确认是「逐个模型停用」而非「整体被写零」）
SELECT modelname,
       MAX(CASE WHEN CAST(tenantdate AS DATE) = to_date('2026-11-29') THEN usage END) AS d1129,
       MAX(CASE WHEN CAST(tenantdate AS DATE) = to_date('2026-11-30') THEN usage END) AS d1130,
       MAX(CASE WHEN CAST(tenantdate AS DATE) = to_date('2026-12-01') THEN usage END) AS d1201,
       MAX(CASE WHEN CAST(tenantdate AS DATE) = to_date('2026-12-02') THEN usage END) AS d1202,
       MAX(CASE WHEN CAST(tenantdate AS DATE) = to_date('2026-12-04') THEN usage END) AS d1204,
       MAX(CASE WHEN CAST(tenantdate AS DATE) = to_date('2026-12-05') THEN usage END) AS d1205,
       MAX(CASE WHEN CAST(tenantdate AS DATE) = to_date('2026-12-06') THEN usage END) AS d1206
FROM immdata.imt_teamusagedaily
WHERE tenantid = 22 AND COALESCE(isdeleted, 0) = 0
  AND (modelname LIKE '%Input%' OR modelname LIKE '%Output%')
  AND CAST(tenantdate AS DATE) IN (to_date('2026-11-29'), to_date('2026-11-30'), to_date('2026-12-01'),
                                   to_date('2026-12-02'), to_date('2026-12-04'), to_date('2026-12-05'),
                                   to_date('2026-12-06'))
GROUP BY modelname
ORDER BY d1130 DESC;

-- 5. 脏数据形态对照：若「全局量复制到每租户」，应出现非零行多、取值集中、max/min≈1
--    12-06 实测：800 行仅 18 非零、19 个不同取值、max/min 不≈1 ⇒ 不是 T155 同类脏数据
SELECT CAST(tenantdate AS DATE) AS d,
       COUNT(*) AS rows_cnt,
       SUM(CASE WHEN usage > 0 THEN 1 ELSE 0 END) AS nz,
       COUNT(DISTINCT usage) AS du,
       MIN(usage) AS mn,
       MAX(usage) AS mx,
       MAX(updatetime) AS max_ut
FROM immdata.imt_teamusagedaily
WHERE COALESCE(isdeleted, 0) = 0
  AND (modelname LIKE '%Input%' OR modelname LIKE '%Output%')
  AND CAST(tenantdate AS DATE) IN (to_date('2026-12-04'), to_date('2026-12-05'), to_date('2026-12-06'))
GROUP BY CAST(tenantdate AS DATE)
ORDER BY d;

-- 6. 源表侧对照（在 H:\imt_data_synch 用只读账号经 SSH 隧道执行；Usage 在 MySQL 是保留字需反引号）
-- SELECT DATE(TenantDate) d, COUNT(*) n,
--        SUM(CASE WHEN `Usage`>0 THEN 1 ELSE 0 END) nonzero, SUM(`Usage`) total, MAX(UpdateTime) max_ut
-- FROM imt.IMT_TeamUsageDaily
-- WHERE COALESCE(IsDeleted,0)=0 AND (ModelName LIKE '%Input%' OR ModelName LIKE '%Output%')
--   AND DATE(TenantDate) IN ('2026-12-02','2026-12-03','2026-12-04','2026-12-05','2026-12-06','2026-12-07')
-- GROUP BY DATE(TenantDate) ORDER BY d;
--
-- 实测：12-05 = 1,173,952（UT 12-06 09:35）、12-06 = 127,626（UT 12-07 05:05）、12-07 = 425,910（UT 12-07 05:05）
-- 与数仓逐日一致 ⇒ 同步链路未缩小；OSS extract/2026-12-07 快照同样为 127,626。
