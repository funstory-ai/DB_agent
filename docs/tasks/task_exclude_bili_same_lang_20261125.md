# T143 剔除口径下沉到日表 TASK（解决看板查询慢）

- **需求编号**: T143
- **规范大类**: dashboard
- **状态**: ✅ 已完成（wf audit T143 通过）
- **日期**: 2026-11-25
- **定稿文件**:
  - TASK 新定义：`sql/reports/task_update_imm_event_device_count_by_utf8_day_exclude_bili_20261125.sql`
  - 原定义备份：`sql/reports/task_backup_update_imm_event_device_count_by_utf8_day_20261125.sql`
  - 看板 SQL（简化）：`sql/reports/dashboard_video_exclude_bili_site_subtitle_20261125.sql`（就地覆盖 T141 现算版）
  - 数据集 SQL（简化）：`sql/reports/dataset_video_exclude_bili_same_lang_20261125.sql`（就地覆盖 T142 现算版）

## 初始需求

用户 11-25 12:30 反馈：T141/T142 的查询层现算每次都扫百亿级 `user_behaviour`，**查询很慢**；日级数据本来就该由汇总表落表，要求「自己看一下自动任务，然后在那里去改」——把剔除口径下沉到落表 TASK，查询层恢复读日表。

## 口径

| 项 | 定义 |
|----|------|
| 时间窗 | 回填与核验窗：北京日 **2026-11-16 ~ 2026-11-24**（UTC `2026-11-15 16:00:00` ~ `2026-11-24 16:00:00`）。TASK 常态每次写「北京昨天」一天（动态 `add_hours(date(add_hours(now(),8)),-32)` ~ `-8`），调度 UTC 17:00 ≈ 北京 01:00。 |
| 落表 TASK | `update_imm_event_device_count_by_utf8_day`（db=write, warehouse=write, 原 schedule `CRON 0 0 17 * * * TIMEZONE UTC`=北京约 01:00，REPLACE INTO ... ON 主键 `(dates,event_name,os_name,platform_type,browser_name)`，每次写「北京昨天」一天）。 |
| 改动 | 仅在 `day_events` CTE 的 WHERE 增加：`AND CASE WHEN event_name='translate_video_subtitle' AND ex_char_arg2='bilibili' AND ex_char_arg7='site' AND source_language=target_language THEN 0 ELSE 1 END = 1`。Rule A / JOIN / 聚合表达式 / 输出列 / 调度全部逐字不变。 |
| 剔除口径 | 与 T141 一致：B 站 site + 源=目标语言（挂原文即上报、无真实翻译）才剔；B 站跨语言真翻译、非 B 站流量保留。11-16 前 arg7 填充率 0.06%，该路径未上线。 |
| 回填 | 历史 11-16~23 用同一 definition 把动态窗口替换为固定 UTC 日界逐日 REPLACE 回填；11-24 由手动 `EXECUTE TASK` 落表。 |
| 环境边界 | 只读纪律例外：本次经用户明确授权改生产 TASK + 回填日表；未碰其它表/TASK。 |

## 需求覆盖对照

| 条目 | 落点 | 状态 |
|------|------|------|
| 找到真实自动任务并改在落表侧 | 库内 `system.tasks` 实证（非文档推测） | 完成 |
| 查询不再现扫明细、恢复秒级 | 两份看板/数据集 SQL 简化为读日表 | 完成 |
| 历史数据补齐剔后值 | 11-16~24 回填 | 完成 |
| 非视频指标不受影响 | 抽样复核 | 完成 |
| 生产变更留痕（备份/语法坑/owner） | 备份 SQL + 本档 | 完成 |

## 抽样复核（正式交付）

- **P019-1 原 TASK 实证**：`system.tasks` 取到真实 definition（1843 字符）；备份到 `task_backup_...sql`。dry-run 单日（11-17）证明改动只影响视频两列：视频设备 397,967→343,091、事件 8,090,676→7,944,720；其它事件聚合表达式逐字未动。
- **P019-2 落表生效**：`EXECUTE TASK` 后 `system.task_history` 显示 SUCCEEDED（errcode=0），11-24 日表视频 dev 430,410→366,799、ev 16,461,150→16,291,691，update_time 变为执行时刻。8 天回填（11-16~23）全部成功。
- **P019-3 日表剔后逐日值（设备/事件）**：11-16 347,215/7,072,809；11-17 343,091/7,944,720；11-18 356,191/8,983,191；11-19 357,751/10,036,739；11-20 334,690/8,910,405；11-21 274,828/7,403,828；11-22 270,713/7,832,367；11-23 348,685/9,755,387；11-24 366,799/16,291,691。相对 T141 查询层现算值差 ≤21 台（0.006%），原因是 TASK 用**设备级** Rule A（按天整台剔），现算版用事件级过滤——TASK 为日表权威口径。
- **P019-4 非视频指标不变**：回填后 11-17 dau 784,836 / new_user 113,960 / AI字幕 4,464 / 漫画 882，11-19 770,599/96,594/4,831/849，与原看板逐项完全相等。
- **P019-5 查询性能**：简化后数据集 SQL 26 列 797 行 **1.42 秒**、看板 SQL 2 列 797 行 **0.51 秒**（原现算版单日就需数十秒且多日超时）。
- **P019-6 交付 SQL 实跑**：数据集版输出 26 列、看板版输出 `MAX(translate_video_subtitle)` 列名不变；11-24/23/22 视频日活 366,799/348,685/270,713 与日表一致。

## 风险与留痕（P043）

- **owner 变化**：`CREATE OR REPLACE TASK` 把 owner 从 `account_admin` 重置为 `public`（当前 `cloudapp@%` 只有 public 角色），且 state 变 Suspended。已 `ALTER TASK ... RESUME` 恢复 Started，调度/仓库经查与原值一致；`EXECUTE TASK` 实测 SUCCEEDED 可正常写日表。本版本不支持 `ALTER TASK ... OWNER TO` / `GRANT OWNERSHIP ON TASK`，owner 无法改回；若后续需以 account_admin 身份运行，须用有该角色的账号重建 TASK。
- **语法坑**：CREATE TASK 不支持 COMMENT；CRON 必须写 `SCHEDULE = USING CRON '0 0 17 * * *' 'UTC'`。已写进 TASK DDL 文件注释。
- **comment 丢失**：原 TASK comment「统计前一天使用数据（RuleA剔 userscript×iOS Safari / macOS Maxthon）；北京约每天01:00」因语法不支持而清空，语义已由新 definition 保留。

## 用户执行后验收（2026-11-25 13:32，用户口头「已验收」）

用户自行执行改造版 SQL（`task_update_imm_event_device_count_by_utf8_day_exclude_bili_20261125.sql`）后，AI 只读核对（未连库写）：

- TASK `update_imm_event_device_count_by_utf8_day`：definition 含 B 站剔除条件（bilibili + site + source_language=target_language）；state=Started；schedule=`CRON 0 0 17 * * * TIMEZONE UTC`；warehouse=write。
- 日表 11-16~24 九天视频列均为剔后值，update_time 均在 04:41~05:29 UTC（对应用户执行时刻）。
- 遗留：owner 仍 public（需 account_admin 角色账号执行 Part 1 才能改回）；comment 仍空（CREATE TASK 不支持 COMMENT，须控制台手工补）。
- 错误产物 `sql/reports/restore_task_and_data_20261125.sql`（曾误生成的「恢复原始」方向 SQL）已删除。
