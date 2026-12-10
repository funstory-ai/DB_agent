-- ============================================================
-- 【可挂 Superset】（P029：本段为生产用数据集，非探查）
-- Superset 数据集 SQL：新装 / 激活分环境桶，看真实激活率
-- 需求：T153  |  日期：2026-11-30
--
-- 【用法】Superset → Data → Datasets → + DATASET → 选 immdata 数据库
--         → SQL 模式，把下面这条 SELECT 整段贴进去保存。
--
-- 【数据源】只读 immdata.imm_newuser_activation_by_env_day（干净表），
--           不读原历史宽表，不含任何业务事件指标。
--
-- 【字段】event_datetime 日期 / browser_name 浏览器 / env_bucket 环境桶
--         version_group 版本组 / new_user 新装 / translated_new_user 激活
--         activation_rate 激活率(%) / dau 日活(当天翻译去重设备，全量)
--         全历史、无日期窗。
--
-- 【★dau 列口径】dau = 原表 imm_event_device_count_by_utf8_day 中
--   event_name='translate_page' 的 device_count（当天翻译去重设备），**全量口径**：
--   含所有环境桶 / 老用户 / 集成垃圾，不随 env_bucket、version_group 变化。
--   ⇒ 本 SQL 已用 ROW_NUMBER 把 dau 只保留在每个「日×浏览器」的唯一一行，其余行填 0，
--     因此图卡无论用 SUM(dau) 还是 MAX(dau) 都不会重复计数（2026-11-30 修复）。
--     原理：日活是全量、无桶维度，硬铺在每个「日×浏览器×桶×版本组」行上会被 SUM 加 16 次。
--   ⇒ 筛 env_bucket='正常端' 时 dau 仍是全量日活，不是「正常端日活」——
--      日活无法按新装环境桶拆（老设备没有新装环境判定），两种口径不要混读。
--
-- 【看板怎么读】
--   · 主图卡：env_bucket 筛选 = 正常端 ⇒ 真实激活率（全端 31.9% → 66.3%）
--   · 若要看「最新正常端」：env_bucket=正常端 且 version_group=1.35.x ⇒ 73.6%
--   · 若要看垃圾占比：不筛 env_bucket，按 env_bucket 分系列画堆叠图
--
-- 【P029 关键：激活率算法】本粒度是 日×浏览器×桶×版本组，一行已有 activation_rate。
--   图表若是「多天/多桶/多版本组汇总」，激活率必须用 SUM(translated_new_user)/SUM(new_user)
--   的比率 Metric（先聚合再相除），禁止 AVG(activation_rate) 把日率平均。
--   单日单行明细展示时才可直接用 activation_rate 列。
-- 【时间列】event_datetime 是 dates(DATE) 别名，Superset 里标 Temporal，Dashboard 时间筛选绑它。
-- 【刷新】Edit SQL → Save → Refresh（规范 §Superset board SQL 交付）；本仓不代改 Superset。
-- ============================================================

WITH base AS (
  SELECT
    n.dates AS event_datetime,
    n.browser_name,
    n.env_bucket,
    n.version_group,
    SUM(n.new_install) AS new_user,
    SUM(n.activation)  AS translated_new_user,
    ROUND(100.0 * SUM(n.activation) / NULLIF(SUM(n.new_install), 0), 1) AS activation_rate,
    MAX(COALESCE(d.dau, 0)) AS dau_all
  FROM immdata.imm_newuser_activation_by_env_day n
  LEFT JOIN (
    SELECT dates, browser_name,
           SUM(IF(event_name = 'translate_page', device_count, 0)) AS dau
    FROM immdata.imm_event_device_count_by_utf8_day
    GROUP BY dates, browser_name
  ) d ON n.dates = d.dates AND n.browser_name = d.browser_name
  GROUP BY n.dates, n.browser_name, n.env_bucket, n.version_group
),
picked AS (
  SELECT *,
    ROW_NUMBER() OVER (
      PARTITION BY event_datetime, browser_name
      ORDER BY CASE WHEN env_bucket = '正常端' THEN 0 ELSE 1 END,
               CASE WHEN version_group = '1.35.x' THEN 0 ELSE 1 END,
               version_group
    ) AS rn
  FROM base
)
SELECT
  event_datetime,
  browser_name,
  env_bucket,
  version_group,
  new_user,
  translated_new_user,
  activation_rate,
  CASE WHEN rn = 1 THEN dau_all ELSE 0 END AS dau
FROM picked
ORDER BY event_datetime, browser_name, env_bucket, version_group;
