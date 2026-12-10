# `immdata.imm_newuser_activation_by_env_day` — 新装/激活按环境分桶日表

> **2026-12-10 补录** INDEX（T153 建表，用户自跑 ETL，本仓只读未代跑）。定稿 SQL：`sql/reports/imm_newuser_activation_by_env_day_etl.sql`；任务档：`docs/tasks/dashboard_newuser_activation_by_env_20261130.md`。

## 基本信息

| 项 | 内容 |
|----|------|
| 类型 | BASE TABLE（FUSE） |
| 全量行数 | 2,136（2026-12-10 只读实测；首日回填 11-18~24 共 7 天，之后 TASK 每日增） |
| 粒度 | `dates × browser_name × env_bucket × version_group`，一行一组当日新装/激活设备数 |
| 更新 | TASK `update_imm_newuser_activation_by_env_day`，UTC 17:00（北京前一日）|
| 上游 | `user_behaviour`（`init_page_daily` + `translate_page`，`is_new_user_today='1'`）|
| 目的 | 把 Electron 封装 / 旧内核 / chrome_zip / dev 等**低激活集成环境**单列，给看板「干净真实激活率」（隔离方案，不动原表原 TASK）|

## 来源与用途（手工维护）

- 分母 `new_install` = `init_page_daily` 且 `is_new_user_today='1'` 的 `COUNT(DISTINCT device_id)`（P034 设备级）；分子 `activation` = 同一北京日同设备出现 `translate_page` 且 `is_new_user_today='1'`。
- 激活率 = `SUM(activation)/SUM(new_install)`（先聚合再相除，禁止 AVG 日率）。
- **环境桶互斥**（优先级从上到下）：Electron 封装 → 旧内核≤154 → chrome_zip → dev 测试 → 内核未知 → 正常端。`内核未知` 激活率 77% 是真用户，单列不误删。
- `version_group` 是正常端内按版本再拆（如 `1.35.x`）；要「最新正常端」：`env_bucket='正常端' AND version_group='1.35.x'`。
- 语法坑：内核取 `try_to_int32(split_part(browser_version,'.',1))`（`unknown` 直接 to_int32 会报错）；`both` 是保留字不能做别名。
- ⚠️ **判据漂移（T158 追加订正）**：`chrome_store+内核>154` 这种 clean 判据会随内核升级漂移（旧版本块被误当真实盘），不能用于长期趋势；本表的 `env_bucket` 同理，跨版本比较需看 `version_group`。

## 字段说明

| 字段 | 说明 |
|------|------|
| `dates` | 北京日 |
| `browser_name` | 浏览器（Chrome / Edge / …） |
| `env_bucket` | 环境桶（Electron封装 / 旧内核≤154 / chrome_zip / dev测试 / 内核未知 / 正常端）|
| `version_group` | 版本组（如 `1.35.x`） |
| `new_install` | 当日新装设备数（去重） |
| `activation` | 当日激活设备数（去重） |
| `update_time` | 写入时间 |

<!-- AUTO:SCHEMA:START -->
## 字段结构（自动同步，勿手改本段）

| # | 字段 | 类型 | 可空 | 默认 | 注释 |
|---|------|------|------|------|------|
| 1 | `dates` | `date` | NO |  |  |
| 1 | `browser_name` | `varchar` | NO |  |  |
| 1 | `env_bucket` | `varchar` | NO |  |  |
| 1 | `version_group` | `varchar` | NO |  |  |
| 1 | `new_install` | `bigint unsigned` | NO |  |  |
| 1 | `activation` | `bigint unsigned` | NO |  |  |
| 1 | `update_time` | `timestamp` | NO |  |  |

<!-- AUTO:SCHEMA:END -->
