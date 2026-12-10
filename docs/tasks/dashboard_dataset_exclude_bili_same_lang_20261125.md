# T142 数据集 SQL：视频翻译剔除 B 站 site 同语言（T141 同口径）

- **需求编号**: T142
- **规范大类**: dashboard
- **状态**: ✅ 已完成（wf audit T142 通过）
- **日期**: 2026-11-25
- **定稿 SQL**: `sql/reports/dataset_video_exclude_bili_same_lang_20261125.sql`

## 初始需求

用户 11-25 12:03 提供**数据集的底层 SELECT**（26 列：e 表 18 列 + t 表 8 列），说明此前提供的是看板图表外层 `max(translate_video_subtitle)` 过滤后的版本；要求给出数据集原 SQL 的改法。约束：数据集字段映射不能断 ⇒ 输出列名、顺序、别名逐字不变；只改视频翻译两列。

## 口径

| 项 | 定义 |
|----|------|
| 改造范围 | 仅 `e.translate_video_subtitle` / `e.translate_video_subtitle_event` 两列；其余 24 列表达式、来源表、JOIN、排序全部沿用原 SQL。 |
| 剔除条件 | 与 T141 完全一致：`event_name='translate_video_subtitle' AND ex_char_arg2='bilibili' AND ex_char_arg7='site' AND source_language=target_language`（挂原文即上报、未调用翻译服务）。B 站跨语言、非 B 站 site、unknown/auto_adapt/NULL 来源全部保留。 |
| 时间窗 | 明细 `created_ts >= '2026-11-15 16:00:00'`（北京日 11-16 00:00），上界 `add_hours(date(add_hours(now(),8)),-8)` 动态对齐日表水位。**11-16 前该上报路径尚未上线（arg7 填充率 0.06%，T141 实测前周仅剔掉 683 设备-日/1,181 事件）⇒ 11-16 前视频两列直接读原日表原值，保留全历史**；11-16 起读剔除后现算值。 |
| 替代方式 | `all_dim` = 原日表（`event_name<>'translate_video_subtitle' OR dates<'2026-11-16'`）`UNION ALL` 明细现算（`video_clean_dim`，北京日 × os × platform × browser 同 ETL 粒度，`version<>'1.11.4'`、Rule A、分维度 `COUNT(DISTINCT device_id)`）。 |
| 环境边界 | `user_behaviour` 百亿级，`created_ts` 常量粗过滤保分区裁剪；Databend `NOT <等值式>` 有 bug，统一 `CASE WHEN … THEN 0 ELSE 1 END = 1`；全程只读，不建表不写库。 |

## 需求覆盖对照

| 条目 | 落点 | 状态 |
|------|------|------|
| 数据集 26 列输出列名/顺序不变 | 定稿 SQL 末段 SELECT | 完成 |
| 只改视频翻译两列，其余 24 列不动 | `all_dim` / `e` 层 | 完成 |
| 不丢 11-16 之前历史 | `all_dim` 中 `OR dates < '2026-11-16'` | 完成 |
| 与看板图表版（T141）剔后数一致 | 抽样复核 | 进行中 |

## 抽样复核（正式交付）

- **P019-1 全量实跑通过**：输出 26 列，列名/顺序与用户原 SQL 逐字一致（Databend 返回列名小写，与原 SQL 返回一致）；全历史 797 行，首行 2026-11-24、末行 2024-09-18，历史未丢。
- **P019-2 逐列对比（11-01~24 共 24 天，与原 SQL 同窗）**：缺失 0 天；**只有 `translate_video_subtitle` 与 `translate_video_subtitle_event` 两列在 11-16~24（9 天）出现差异，11-16 前零差异**；其余 24 列（dau、eventCount、新用户、漫画/图片/输入/划词/AI 字幕各项、t 表 8 列）24 天全部逐日完全相等。
- **P019-3 与看板图表版（T141）交叉核对**：11-16~24 逐日设备/事件数完全相等，例：11-17 343,110 / 7,945,055，11-24 366,820 / 16,291,993。数据集与看板同口径。
- **P019-4 边界**：11-16 前视频列读原日表原值（那段路径未上线、原值已干净），不是"剔除后重算"；不写库、不改 TASK，其他业务读原表完全不受影响。
