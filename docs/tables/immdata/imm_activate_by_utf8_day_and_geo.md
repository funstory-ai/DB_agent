# `immdata.imm_activate_by_utf8_day_and_geo`

## 基本信息

| 项 | 内容 |
|----|------|
| 全名 | `immdata.imm_activate_by_utf8_day_and_geo` |
| 类型 | BASE TABLE / FUSE |
| 约行数 | 74462635 |
| 创建时间 | 2025-06-06 01:53:33.986863 |
| 表注释 | （待补充） |

## 来源与用途（手工维护）

- **数据来源**：待补充（业务库同步 / 埋点 / ETL 任务名 / 上游表）
- **同步方式**：待补充（实时 / 日批 / 一次性导入）
- **更新频率**：待补充
- **业务含义**：待补充
- **建议粒度**：待补充（如 user_id × day）
- **主键 / 唯一键**：待补充
- **常用过滤**：待补充（软删、测试账号、有效状态等）
- **关联建议**：待补充（与哪些表 join、用什么键）
- **勿想当然**（2026-12-08 实测，T158）：**列名与内容错位**——`is_new_user_today` 里存的是界面语言（`zh-CN/en/ru/zh-TW`），`interface_language` 里存的是新用户标记（只有 `'1'`），`target_language` 正常。判新装要写 `event_name='init_page_daily' AND interface_language='1'`；按 `is_new_user_today='1'` 过滤会永远 0 行。详见 `docs/pitfalls.md` P052。

<!-- AUTO:SCHEMA:START -->
## 字段结构（自动同步，勿手改本段）

| # | 字段 | 类型 | 可空 | 默认 | 注释 |
|---|------|------|------|------|------|
| 1 | `device_id` | `varchar(16382)` | YES |  |  |
| 1 | `created_ts` | `timestamp` | YES |  |  |
| 1 | `real_ip` | `varchar(16382)` | YES |  |  |
| 1 | `real_geo` | `varchar(16382)` | YES |  |  |
| 1 | `event_name` | `varchar(16382)` | YES |  |  |
| 1 | `install_day` | `varchar(16382)` | YES |  |  |
| 1 | `is_new_user_today` | `varchar(16382)` | YES |  |  |
| 1 | `interface_language` | `varchar(16382)` | YES |  |  |
| 1 | `target_language` | `varchar(16382)` | YES |  |  |
| 1 | `userid` | `varchar(16382)` | YES |  |  |

<!-- AUTO:SCHEMA:END -->

## 样例核对（可选）

```sql
SELECT * FROM immdata.imm_activate_by_utf8_day_and_geo LIMIT 20;
```
