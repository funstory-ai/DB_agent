-- T131 定稿 SQL：imm_daily_mmr_by_language 未归因桶下降核查
-- 规范大类 anomaly；只读；所有时间旅行点均为 UTC（任务在 UTC 02:00 运行，TODAY()=UTC 日）

-- Q1 生成任务定义与上游依赖（权威来源：system.tasks）
SELECT name, id, owner, schedule, state, created_on, definition
FROM system.tasks
WHERE name IN ('task_daily_mmr_by_language','task_daily_mmr',
               'update_imm_device_native_language','update_imm_device_native_language_fallback',
               'update_imm_device_native_language_without_fb')
ORDER BY name;

-- Q2 未归因桶形态定义：实测全表只有 'unknown'，无 NULL / 空串
SELECT native_language, count(*) AS n_days, min(stat_dt), max(stat_dt)
FROM immdata.imm_daily_mmr_by_language
WHERE native_language IS NULL OR trim(native_language) = '' OR lower(native_language) = 'unknown'
GROUP BY native_language;

-- Q3 逐日总量 + 未归因桶（复现 10/05 241,241 / 11/16 184,674；总量 −2.7%）
SELECT stat_dt, count(*) AS buckets, sum(daily_mmr) AS total_mmr, sum(order_cnt) AS total_orders,
       sum(CASE WHEN native_language = 'unknown' THEN daily_mmr ELSE 0 END) AS unattr_mmr,
       sum(CASE WHEN native_language = 'unknown' THEN raw_mmr ELSE 0 END) AS unattr_raw,
       sum(CASE WHEN native_language = 'unknown' THEN order_cnt ELSE 0 END) AS unattr_orders,
       sum(CASE WHEN native_language = 'unknown' THEN user_cnt ELSE 0 END) AS unattr_users
FROM immdata.imm_daily_mmr_by_language
WHERE stat_dt BETWEEN '2026-10-01' AND '2026-11-20'
GROUP BY stat_dt ORDER BY stat_dt;

-- Q4 全语言桶 delta（10/05 vs 11/16）：证明 zh-CN 与 unknown 同步大跌，其他桶只小涨
SELECT COALESCE(a.native_language, b.native_language) AS lang,
       a.daily_mmr AS mmr_1005, b.daily_mmr AS mmr_1116, b.daily_mmr - a.daily_mmr AS delta_mmr,
       a.order_cnt AS ord_1005, b.order_cnt AS ord_1116, b.order_cnt - a.order_cnt AS delta_ord
FROM (SELECT * FROM immdata.imm_daily_mmr_by_language WHERE stat_dt = '2026-10-05') a
FULL OUTER JOIN (SELECT * FROM immdata.imm_daily_mmr_by_language WHERE stat_dt = '2026-11-16') b
  ON a.native_language = b.native_language
ORDER BY delta_mmr;

-- Q5 10/10→10/11→10/12 断点：全桶同步挖坑再回填（总量表无语言维度，同样形态）
SELECT stat_dt, daily_mmr, order_cnt FROM immdata.imm_daily_mmr
WHERE stat_dt BETWEEN '2026-10-07' AND '2026-10-14' ORDER BY stat_dt;
SELECT COALESCE(a.native_language, b.native_language) AS lang,
       a.daily_mmr AS mmr_1010, b.daily_mmr AS mmr_1011, b.daily_mmr - a.daily_mmr AS delta_mmr
FROM (SELECT * FROM immdata.imm_daily_mmr_by_language WHERE stat_dt = '2026-10-10') a
FULL OUTER JOIN (SELECT * FROM immdata.imm_daily_mmr_by_language WHERE stat_dt = '2026-10-11') b
  ON a.native_language = b.native_language
ORDER BY delta_mmr;

-- Q6 上游订单表同步快照：10/10 缺快照（10/09 直接跳 10/11）⇒ 10/11 任务读到旧水位
SELECT timestamp, row_count FROM fuse_snapshot('immdata','imt_subscriptiongoodsorder')
WHERE timestamp >= '2026-10-05' AND timestamp <= '2026-10-15' ORDER BY timestamp;

-- Q7 时间旅行重算两时点有效订单集（验证 10/11 vs 10/12 水位差）
SELECT 't1011' AS tag, count(*) AS n_ord, count(DISTINCT userid) AS n_usr
FROM immdata.imt_subscriptiongoodsorder AT (TIMESTAMP => '2026-10-11 01:59:00'::TIMESTAMP)
WHERE amountpaid > 0 AND orderstatus = 'finished' AND createtime < '2026-10-11'
  AND DATE_ADD(DAY, subscriptionday, createtime) >= '2026-10-11'
UNION ALL
SELECT 't1012', count(*), count(DISTINCT userid)
FROM immdata.imt_subscriptiongoodsorder AT (TIMESTAMP => '2026-10-12 01:59:00'::TIMESTAMP)
WHERE amountpaid > 0 AND orderstatus = 'finished' AND createtime < '2026-10-12'
  AND DATE_ADD(DAY, subscriptionday, createtime) >= '2026-10-12';

-- Q8 同一批 10/05 有效订单，分别用 10/05 与 11/16 两时点的母语映射重跑任务归因逻辑
-- 结果：un 2,945 → 2,839（归因覆盖变化仅 106 单），证明下降主因不是"重新归因"
WITH vo AS (
  SELECT id, userid FROM immdata.imt_subscriptiongoodsorder AT (TIMESTAMP => '2026-10-05 01:59:00'::TIMESTAMP)
  WHERE amountpaid > 0 AND orderstatus = 'finished' AND createtime < '2026-10-05'
    AND DATE_ADD(DAY, subscriptionday, createtime) >= '2026-10-05'
),
dev AS (
  SELECT d.userid, n.native_language, SUM(n.cnt) AS total_cnt, MAX(n.update_time) AS lu
  FROM immdata.imt_deviceinfo AT (TIMESTAMP => '2026-10-05 01:59:00'::TIMESTAMP) d
  INNER JOIN immdata.imm_device_native_language AT (TIMESTAMP => '2026-10-05 01:59:00'::TIMESTAMP) n
    ON d.deviceid = n.device_id
  WHERE d.userid IS NOT NULL GROUP BY d.userid, n.native_language
),
un AS (SELECT userid FROM (SELECT userid, ROW_NUMBER() OVER (PARTITION BY userid ORDER BY total_cnt DESC, lu DESC, native_language) AS rn FROM dev) WHERE rn = 1)
SELECT count(*) AS orders_1005, sum(CASE WHEN un.userid IS NULL THEN 1 ELSE 0 END) AS unknown_at_1005
FROM vo LEFT JOIN un ON vo.userid = un.userid;
-- 把上面所有 AT (TIMESTAMP => '2026-10-05 ...') 换成 '2026-11-16 01:59:00' 即得 unknown_at_1116 = 2,839

-- Q9 P019 抽样：系数恒定 + 分语言合计 = 总量表
SELECT stat_dt, raw_mmr, daily_mmr, daily_mmr / raw_mmr AS coef
FROM immdata.imm_daily_mmr_by_language
WHERE native_language = 'unknown' AND stat_dt IN ('2026-10-05','2026-11-16');
SELECT stat_dt, sum(daily_mmr) AS sum_lang, sum(order_cnt) AS sum_ord
FROM immdata.imm_daily_mmr_by_language WHERE stat_dt IN ('2026-10-05','2026-11-16') GROUP BY stat_dt;
SELECT stat_dt, daily_mmr, order_cnt FROM immdata.imm_daily_mmr WHERE stat_dt IN ('2026-10-05','2026-11-16');

-- Q_A~Q_F unknown 桶成因拆解（11/16 01:59 UTC 时点，完整复刻任务归因逻辑）
-- Q_A 拿 unknown 订单明细（userid + mmr），落 CSV 供抽样
-- Q_B 按成因聚合：A 订单userid空 / B 无设备记录 / C 有设备无语言映射 / D 有设备有映射仍unknown
--     结果：B 2204单/2178人/160941.67；C 332单/323人/23732.46；合计=表内184674 ✅
-- Q_D 字段类型核验：order.userid=BIGINT, device.userid=BIGINT, device.deviceid=VARCHAR, lang.device_id=VARCHAR
-- Q_E 抽样 7 个 userid 直接回查设备表存在性；Q_F 导出逐 userid 分类明细（2501 人）供 P019 抽样
-- 完整 CTE 见任务档 docs/tasks/anomaly_mmr_unattributed_drop_20261120.md；因含 REPLACE/DELETE 关键字的
-- 任务 definition 需 get_cursor() 直读，拆解 SQL 在输出目录 _t131_q{a,b,d,e,f}.sql（一次性探针，验后清理）。
