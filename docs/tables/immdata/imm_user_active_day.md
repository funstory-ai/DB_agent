# `immdata.imm_user_active_day` — 用户×北京日翻译活跃增量日表

> **2026-12-10 补录** INDEX（T162 建表，用户自跑 ETL，本仓只读未代跑）。定稿 SQL：`sql/reports/dashboard_user_tag_wide_20261209_etl.sql`；任务档：`docs/tasks/dashboard_user_tag_wide_20261209.md`。

## 基本信息

| 项 | 内容 |
|----|------|
| 类型 | BASE TABLE（FUSE） |
| 全量行数 | 34,271,536（2026-12-10 只读实测） |
| 粒度 | `dt_bj × userid`；一行一个用户一个北京日，标记当天是否有 cn/com 端翻译行为 |
| 更新 | TASK `update_imm_user_active_day`，每天算北京昨日，`REPLACE INTO … ON (dt_bj, userid)` 增量 |
| 下游 | `imm_user_tag_wide.active_days_7d` / `active_days_30d`（滚动窗聚合本表） |
| 上游 | `user_behaviour`（**13 个翻译事件并集**；不复用 `user_translate_day` 的 8 事件/UTC/单路径） |

## 来源与用途（手工维护）

- 用户维的「近 N 天有翻译行为的活跃天数」底表，账号主体（`userid` 来自行为表 `ex_int_arg1` 双路径归并，P016）。
- **活跃口径 = 13 个翻译事件并集**（见 `docs/norms/active_metrics.md`）；`has_cn` / `has_com` 分别标记当日是否用国内版 / 国际版翻译。
- 移动端 `device_id` 归 userid 时受 P037 缺口影响 — 本表是**账号级活跃下界**。
- ⚠️ 北京日锚点：TASK 在北京 01:00（UTC 前日 17:00）跑，`dt_bj` 必须显式 `CAST(DATEADD(hour,8,now()) AS DATE) - 1`，**不能用 `TODAY()`**（UTC 日期，P054）。

## 字段说明

| 字段 | 说明 |
|------|------|
| `dt_bj` | 北京日（快照日） |
| `userid` | 账号 ID（= `imt_userinfo.id`） |
| `has_cn` | 当日是否有 cn（国内版）翻译行为 |
| `has_com` | 当日是否有 com（国际版）翻译行为 |
| `update_time` | 写入时间 |

<!-- AUTO:SCHEMA:START -->
## 字段结构（自动同步，勿手改本段）

| # | 字段 | 类型 | 可空 | 默认 | 注释 |
|---|------|------|------|------|------|
| 1 | `dt_bj` | `date` | YES |  |  |
| 1 | `userid` | `bigint` | YES |  |  |
| 1 | `has_cn` | `tinyint` | YES |  |  |
| 1 | `has_com` | `tinyint` | YES |  |  |
| 1 | `update_time` | `timestamp` | YES |  |  |

<!-- AUTO:SCHEMA:END -->
