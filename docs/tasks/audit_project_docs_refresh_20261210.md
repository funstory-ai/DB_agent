# 项目文档体系更新：单次需求索引精简 + 新避坑/新表 + 活跃口径统一 13 事件

- **需求编号**: T167
- **规范大类**: audit（文档体系核对与更新）
- **状态**: 进行中
- **日期**: 2026-12-10
- **定稿 SQL**: 无 / 仅文档更新 + 只读元数据核查
- **上游**: T157（13 事件定案）、T153/T162（三张新表）、T148–T166（新避坑与单次需求）

## 初始需求

用户 12-10 提出四项：

1. 距上次发版（v2026.11.18 + 11-20 表目录同步）已积累大量需求，**再次更新项目文档**；
2. **单次需求进行整理，别占太多篇幅**（索引瘦身，细节留在任务文档）；
3. **新的避坑 / 注意点 / 新表更新上去**；
4. **最重要**：此前日活/月活/留存以网页翻译为主，**今后涉及活跃的查询任务统一以 13 个翻译事件为基础**；**老报表数字仍按老口径**。

## 口径

| 项 | 定义 |
|----|------|
| 时间窗 | 本次为文档更新，无查询窗口；只读元数据核查锚点 2026-12-10 16:xx（本地时间） |
| 只读边界 | 仅 SELECT `information_schema` / `COUNT(*)`；未执行任何 DDL/DML/CREATE TASK，未回填老报表 |
| 活跃新口径 | 13 翻译事件并集（T025 14 业务剔侧栏 `translateTextInSidePanel`），跨事件 `COUNT(DISTINCT device_id)`；见 `docs/norms/active_metrics.md` |
| 老报表 | 飞书已填列 / 核心月报 / datapack / 既有 Superset 图保持老口径，**不回填、不重算、不替换**（P044） |
| 新表范围 | `immdata` schema，库内实测 89 张（86 BASE + 3 VIEW）；INDEX 原 86 张，补录 3 张 |

## 需求覆盖对照

| # | 条目 | 落点 | 状态 |
|---|------|------|------|
| 1 | 单次需求索引精简 | `docs/tasks/README.md` 从 278 行压到 228 行；157 任务保留为「编号/大类/状态/文档/一句话」，细节留在任务文档；系列任务与编号规范保留 | ✅ |
| 2a | 新避坑：NOT IN NULL → 日活恒 0 | P058（T157 坑，此前只在任务文档） | ✅ |
| 2b | 新避坑：13 事件 vs 老口径 | P059 + `docs/norms/active_metrics.md` | ✅ |
| 2c | 已有新坑复核 | P051–P057 已在工作区（NULL 键翻倍、语言列错位、网页 is_new_user_today、TODAY UTC、ARG_MAX、会员时效性、退款优先级）— 本次确认保留并接入索引 | ✅ |
| 2d | 新注意点入口 | `AGENTS.md` 硬规则 + `.cursor/rules/activity-caliber.mdc`（新建）+ `docs/norms/README.md` + `translate_biz.md` 互链 | ✅ |
| 3a | 新表补录：`imm_newuser_activation_by_env_day` | `docs/tables/immdata/imm_newuser_activation_by_env_day.md` + INDEX + OVERVIEW（T153） | ✅ |
| 3b | 新表补录：`imm_user_active_day` / `imm_user_tag_wide` | 两表文档（宽表文档从根目录移入 immdata/）+ INDEX + OVERVIEW（T162） | ✅ |
| 3c | 表目录一致性 | 库 89 = INDEX 89 = 单表文档 89；未重跑 sync 脚本（避免丢手工注释） | ✅ |
| 4a | 13 事件统一口径成文 | `docs/norms/active_metrics.md`（事件全集、三表覆盖差异、主体/时间、剔除、SQL 骨架、新老隔离、检查单） | ✅ |
| 4b | 老报表不动 | P044 + P059 + active_metrics §6 明确不回填不重算；本次未改任何飞书/月报/看板数字 | ✅ |

## 抽样复核（P019：文档一致性 + 只读元数据，通过）

| 检查 | 证据 |
|------|------|
| 库表数 | `information_schema.tables WHERE table_schema='immdata'` → BASE TABLE 86 + VIEW 3 = 89（2026-12-10 实测） |
| 库 vs INDEX 差异 | 脚本比对：库仅多 `imm_newuser_activation_by_env_day` / `imm_user_active_day` / `imm_user_tag_wide` 三张；INDEX 无孤儿；补录后应归零 |
| 三表行数 | 2,136 / 34,271,536 / 7,868,056（`SELECT COUNT(*)` 实测） |
| 三表字段 | `information_schema.columns` 逐列核对，与 ETL SQL 建表定义一致（宽表 20 列、活跃日表 5 列、环境分桶 7 列） |
| 13 事件三表覆盖 | `GROUP BY event_name` 实测：`user_behaviour` 与日表命中 10 原生 + 侧栏（无 3 合成），周表命中 14（含 3 合成 + 侧栏）；与 active_metrics §2 表格一致 |
| 索引完整性 | 157 个 T 编号全部保留（124 完成 / 16 进行中 / 16 搁置）；161 个文档链接校验 **broken=0**；无异常行（列数正确） |
| 索引压缩比 | `git show HEAD:docs/tasks/README.md` 278 行 → 现 228 行；超长单行（最长 ~2000 字）已拆为 ≤34 字一句话 |
| 断链修复 | T074/T075 原指向不存在的文档 → 改为「文档缺失」标注；T097 因原表多一列错位 → 归位进行中；T017 指向「见搁置」占位 → 改为真实文档 |
| 规则入口 | `AGENTS.md` / `.cursor/rules/activity-caliber.mdc` / `docs/norms/README.md` / `translate_biz.md` 四处均可检索到 13 事件口径 |
| 只读验证 | 全程未执行写操作；仅 Python `db.query()` 的 SELECT 与文件编辑 |

## 产物清单

| 文件 | 变更 |
|------|------|
| `docs/norms/active_metrics.md` | **新建**：13 翻译事件统一活跃口径（本次核心） |
| `.cursor/rules/activity-caliber.mdc` | **新建**：Cursor 自动加载的活跃口径规则 |
| `AGENTS.md` | 新增活跃口径硬约束 + 活跃≠转化主体 |
| `docs/norms/README.md` | 全局底线新增 active_metrics 入口 |
| `docs/norms/translate_biz.md` | 头部互链 active_metrics |
| `docs/pitfalls.md` | 新增 P058（NOT IN NULL）、P059（13 事件 vs 老口径） |
| `docs/tasks/README.md` | 索引压缩（157 任务全保留、零断链）+ T167 自身登记前为 278 行 |
| `docs/tables/INDEX.md` | 86 → 89，补三张新表 + 补录说明 |
| `docs/tables/OVERVIEW.md` | 查数捷径新增活跃/新表入口；维护段 89 张 |
| `docs/tables/README.md` | 刷新说明改为 12-10 补录 |
| `docs/tables/immdata/imm_user_tag_wide.md` | 从 `docs/tables/` 根目录移入并补 AUTO:SCHEMA/基本信息 |
| `docs/tables/immdata/imm_user_active_day.md` | **新建** |
| `docs/tables/immdata/imm_newuser_activation_by_env_day.md` | **新建** |

## 待用户执行（不在本仓只读范围）

无。本次纯文档与只读核查；不涉及飞书 / Superset / 数据库写操作。

## 验收结论

四项需求逐项覆盖（见上表），抽样通过，未触碰老报表数字。待 `wf audit T167` 落定。
