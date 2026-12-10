# 全功能翻译日活/周活/留存观察指标（飞书表格载体）

- **需求编号**: T157
- **规范大类**: dashboard
- **状态**: 进行中
- **12-09 追加**: 月活表 wbiWtt 加 R 列全功能月活（13 事件并集），并入现有月初 `sync` / 周一 `sync-rolling` 两个 CronJob；详见文末「12-09 追加」节。
- **日期**: 2026-12-08
- **定稿 SQL**: `sql/reports/dashboard_fullfunction_translate_metrics_20261208.sql`
- **载体（12-08 15:xx 用户调整）**: 飞书**只要一个总功能日活列**；**分功能周活改挂 Superset 看板**；分功能留存沿用 T025 现成看板。飞书侧不再建周活/周留存 sheet。
- **飞书产物**: `H:\imt-feishu-ga-sync`（现有「沉浸式GA数据」工作簿），仅 `fullfunction_daily.sql` + `sync_fullfunction.py daily`

## 初始需求

1. 现有 DAU / 日留存都以网页翻译（`translate_page`）为基础，新增"完整翻译功能"口径作为**新观察指标**，原指标保留不动。
2. 日活：在飞书概览 sheet **新建一列**即可；周活、周留存需**新建表**。
3. 最终目的：每个翻译功能都要有独立的**新激活 / 日活 / 留存**看板数据。
4. 侧栏（`translateTextInSidePanel`）**不算**翻译功能，剔除。
5. 分功能范围：T025 的 14 业务剔除侧栏 = 13 个；另加"全功能任一翻译"汇总列。
6. 尽量错峰，别给数据库集群太大压力。
7. **优先复用 databend 已有自动任务基建，不新建数据 TASK**（集群压力）。

**12-08 载体调整（用户明确）**：「分功能周活建在**看板**（Superset）里，飞书表里**只要新增一个总功能日活**」。据此收敛：飞书只留一张日活列；分功能周活落 Superset Dataset；分功能留存沿用 T025 现成看板（不新建）；全功能周留存 §5 保留为观察指标 SQL，不上飞书。原「飞书新建周活/周留存 sheet」方案作废，相关 SQL 与 sync 命令已删。

## 口径

| 项 | 定义 |
|---|---|
| 时间窗 | 日活=北京自然日 T-1（日表已落库）；周活/周留存=上一完整周一~周日；留存 cohort=首次使用周，W1~W4 |
| 主体 | **device_id**（与 P034 / T025 一致，浏览器插件口径） |
| 分母/分子 | 日活=当日有任一纳入事件的去重设备；周活=该周有该事件的去重设备；留存=首次使用周设备中出现于第 N 周的比例 |
| 事件全集（13） | `translate_page`, `translate_video_subtitle`, `selection_translate`, `translate_input`, `mouse_hover_translate`, `translate_image_client`, `translate_image`, `use_ai_subtitle`, `translate_manga`, `screenshot_area_translate`, `translate_pdf`¹, `translate_pdf_pro`¹, `translate_ebook`¹ |
| 剔除 | 侧栏 `translateTextInSidePanel`（用户 12-08 明确剔除）；BabelDoc（账号级、不走 behaviour）；`version='1.11.4'`；Rule A 油猴集成流量（与日表 TASK 一致） |
| 全功能汇总 | 13 事件并集，`COUNT(DISTINCT device_id)` 跨事件去重（**不可**把各事件 device_count 相加） |
| 复用基建 | 日表 `imm_event_device_count_by_utf8_day`（TASK UTC 17:00）；周表 `imm_device_event_by_utf8_week`（TASK 周一 UTC 00:02）；分业务留存 `imm_translate_biz_firstuse_weekly_retention`（TASK 周一 10:00 上海）——**均不新建 TASK、不改定义** |

¹ PDF/PDFPro/电子书是 `translate_page` 按 `page_type` 切出的合成事件，存在于周表与留存表；日表直查时对应 `translate_page` 的 page_type 切片。

### 新激活口径（待用户最终确认）

每个功能的"新激活"有两种可选：
- **A（周级，零建表）**：留存表 `cohort_devices` = 该功能首次使用周的设备数（T025 现有口径，直接读）。
- **B（日级）**：日表 `new_device_count`（`is_new_user_today='1'`）= 当日新装且翻译该功能的设备数，是设备新装口径、非功能首用。

本任务默认交付 A（与 T025 留存同一 cohort，口径自洽）；B 如需另加列再补。

## 需求覆盖对照

| 条目 | 落点 | 状态 |
|------|------|------|
| 全功能日活（飞书概览加列） | SQL §1；飞书 `fullfunction_daily.sql` + `sync_fullfunction.py daily` | ✅ 待用户建列填号 |
| 分功能周活（看板） | SQL §6【可挂 Superset】`ds_fullfunction_weekly_active` | ✅ 待用户在 Superset 建 Dataset |
| 全功能周活（看板） | SQL §6 的 `__all_func__` series | ✅ 同上 |
| 分功能留存 W1–W4 + 新激活 | 沿用 T025 现成看板 `ds_retention_by_biz`（SQL §4 仅供核对） | ✅ 不新建 |
| 全功能周留存 W1–W4 | SQL §5（观察指标，观察窗内首用口径；本期不上飞书/看板） | ✅ SQL 留档 |
| 侧栏剔除 | 事件全集不含 `translateTextInSidePanel` | ✅ |
| 原指标保留不动 | 不改任何现有 TASK / 现有 sheet 已写格 | ✅ |
| 不新建数据 TASK | 全部读现有表；单日直查 1.4s、看板长表 7.2s | ✅ |

## 数据集一览

| 数据集 | SQL 段 | 粒度 | 挂板状态 |
|--------|--------|------|----------|
| `ds_fullfunction_weekly_active` | `dashboard_fullfunction_translate_metrics_20261208.sql` §6 | `event_datetime × event_name`（14 series） | ✅ 可挂 Superset（长表滚动窗；宽表 96s 禁用） |

## Superset 挂板对照表

Dashboard 建议：**全功能翻译周活（分功能）**，与 T025「翻译业务周留存（分业务）」并列。

| 图# | 需求来源 | 指标 | 数据集 | 图表类型 | X 轴 | Metrics（Y） | Series | Dashboard Filter | 备注 |
|----|----------|------|--------|----------|------|--------------|--------|------------------|------|
| 1 | 需求#3（分功能周活） | 分功能周活 | `ds_fullfunction_weekly_active` | Line | `event_datetime` | `MAX(wau)` | `event_name`（13 业务 + `__all_func__`） | `event_datetime` 时间筛选绑 26 周内 | Filter 空=全量；`__all_func__` 是跨事件去重汇总，勿与 13 业务相加 |
| 2 | 需求#3（全功能周活） | 全功能周活 | 同上 | Line | `event_datetime` | `MAX(wau)` | `event_name = '__all_func__'` | 同上 | 与图#1 同 Dataset；可只在图#1 用 Series 切换，不强制另建 |

> 图#1/图#2 同一 Dataset，Series 用 `event_name`，不新建第二个 Dataset。
> 全功能周留存（§5）因口径是"观察窗内首用"、与 T025 全历史 cohort 不可比，本期**不挂板**。

## 验收清单

| 项 | 结果 |
|----|------|
| 需求#3 分功能周活有对应 Chart 行 | ✅ 图#1（13 业务 + 全功能） |
| 无未标注加项 | ✅ |
| 抽日对账（P019） | ✅ 见下「抽样复核」 |
| 日期新鲜度 | ✅ 源周表周一北京 08:02 就绪；Dataset 滚动 26 周窗，CURRENT_DATE() 动态 |
| grain / 行数 | ✅ 长表 26 周 350 行 = 25 周 × 14 series；宽表 grain 唯一 |
| 挂板操作 | 用户在 Superset Edit SQL → Save → Refresh；本仓不代改 |

## 抽样复核（正式交付）

**P019：通过。** 2026-12-08 只读实测：

| 检查 | 结果 |
|---|---|
| §1 单日全功能日活耗时 | 1.4s / 1292 万行；Rule A 过滤前后 831,738 → 831,057（剔 681，0.08%，量级合理） |
| §2/§3 周表 grain | 2026-11-23 抽周 rows=grain=3,904,592（唯一）；全功能 2,909,582 介于 MAX(web 2,170,135) 与分功能之和之间，符合跨事件去重 |
| §4 分功能留存 | web×2026-11-23 cohort 253,803 / W1 62,362（24.57%）；剔侧栏后 1,312 行；更新至 12-07 02:00、cohort max 11-30 |
| §5 全功能周留存 | 8 周观察窗 4.4s；11-23 cohort 458,375 / W1 122,175 / W2 0（未满窗） |
| 不重复计人 | 全功能列一律 `COUNT(DISTINCT device_id)`，未相加各事件 device_count |
| 侧栏剔除 | 13 事件全集不含 `translateTextInSidePanel`；`openSidePanel` 本就不进周表/留存 |

异常：§5 采用"观察窗内首次使用"，与 T025 全历史 cohort 口径有差异（窗口下界的老设备会被算作窗口首周）——已标注为观察指标，不与 T025 历史数对比。

## ★严重 bug 修复（12-08 16:xx，回填时发现）

**现象**：按 §1 / 飞书 `fullfunction_daily.sql` 原样查历史日，全功能日活**恒为 0**（2026-01-02 / 06-15 / 12-06 全 0）。

**根因**：Rule A 子查询 `device_id NOT IN (SELECT DISTINCT device_id …)` 的子集里含 **NULL device_id**（实测 2026-12-06 的 RuleA 子集 28,092 行中有 **3,282 行 NULL**）。Databend（同 SQL 标准）下 `x NOT IN (…, NULL, …)` 结果为 UNKNOWN ⇒ 主查询每行都被过滤。此前抽样阶段用 CTE/CASE 等价改写验证过 Rule A 剔 681 设备，但**没实跑 §1 原版 SQL**，漏掉了这个坑。

**修复**：子查询加 `device_id IS NOT NULL`（两处：本仓 §1、飞书 `fullfunction_daily.sql`）。修复后 2026-12-06 全功能日活 = **1,169,958**（修复前 0；不带 Rule A 1,170,666，剔 708 台，0.06%）。LEFT JOIN anti-join 写法结果同为 1,169,958，交叉验证通过。主查询侧 `COUNT(DISTINCT device_id)` 天然不计 NULL，实测主查询 NULL 行 0，无需额外处理。

**教训**：NOT IN 子查询必须先证子查询键无 NULL；后续凡用 NOT IN 剔集成/黑名单，一律加 `IS NOT NULL`。

## 12-08 16:xx 飞书插列与回填

- 用户在概览new（自建）`yMUE15` **B 列插入「全功能日活」**，原字段整体右移一位（A=dates 不动）。飞书表头实测逐列确认：B=全功能日活、C=网页翻译日活(dau)、E=翻译网页(事件)、G=翻译事件/日活(=E/C 公式)、H=新安装……AR=html(事件)。
- **原自动任务 `overview_new.sql` 未改**（git 无 diff）；只修 `sync_overview.py` 的 `SQL_TO_COL` 全部 +1、`LAST_DATA_COL` 42→43、`GAP_COLS` (2,4,7,9)→(3,5,8,10)、格式列字母右移。**B 列由 `sync_fullfunction.py` 独占写入，原脚本不碰**。
- 验证原任务未改坏：`sync_overview.py map` 逐列对齐；`smoke` 对最后一天 2026-12-07 = `smoke: ok`；抽 2026-11-30 与 SQL 逐列比对 mismatch=0。
- 历史日抽样（修复后；**11-30 数字已在 12-08 17:36 重算验证时纠正**：旧记录 1,190,345 实为 12-01 值，错位一天；正确 11-30 all=1,177,207）：01-02 all=776,254（见下方全量验证）、06-15 见下方、11-30 all=1,177,207/web=774,149(1.52×)、12-06 all=1,169,958/web=534,464(2.19×)。全功能 ≥ 网页，比值随功能渗透逐步上升，无异常突变。
- 回填（**已完成 12-08 17:01**）：2026-01-02 ~ 12-07 共 **340 天连续无缺口**，B443:B782 全部填满；`filled=339 skipped=1`（01-02 首格在排错时已手工写入后被脚本跳过），EXIT=0。逐日单查（本地游标 2.3~4.1s/日，避开飞书查询通道 30s 轮询），只填 B 列空单元格、已填跳过、可断点续跑。飞书 v2 单格写入须 `B443:B443` 区间格式（只写 `B443` 报 90202 wrong range）。
- 回填验收：直接查表抽 2026-01-02=776,254 / 06-21=838,710 / 12-07=1,169,958，与飞书 B 列逐日一致（无错位）；A 列日期 340 行连续 `gaps=0`。

## ★上线前重算一致性验证（12-08 17:36，用户明确要求）

用户要求：今天（12-08）用**新 SQL**（= 自动任务 `sync_fullfunction.py daily` 同一路径 `_dau_for_day` → `fullfunction_daily.sql`）重算过去某天的值，与飞书 B 列已填值对比，**确认新自动任务上线后数据不会跳、平滑过渡**。

方法：走自动任务同一函数 `_dau_for_day(env, day, cur)`（本地游标直查，与回填同源），逐日重算后读飞书 `yMUE15` B 列已填值比对，并取 C 列网页日活算新/旧比。

| 验证集 | 样本 | 差异非 0 | 最大绝对差异 | 新/旧比值范围 |
|---|---|---|---|---|
| 连续 14 天（11-24~12-07，含点名的 11-30） | 14 | 0 | **0** | 1.501~1.555 |
| 全年 12 个月各抽 1 天（01-15~12-03） | 12 | 0 | **0** | 1.313~1.528 |

**点名的 11-30**：新 SQL 重算 **1,177,207** = 飞书 B 列 **1,177,207**，delta=0。

**结论**：新 SQL 与已回填的 340 天历史值**逐日完全一致**（26/26 样本 delta=0），上线后 T-1 新值沿用同一 SQL 同一路径，不会跳变，平滑过渡。新/旧比值从 1 月 1.32 平滑升到 12 月 1.53，是功能渗透的真实增长，无异常突变。此为**重算一致性**（同一 SQL 重算历史），与上方 P044 原任务验证（原任务数据未变）是两个独立维度，均通过。

## 抽样复核补记（12-08 15:xx 载体调整后，长表看板 SQL）

| 检查 | 结果 |
|---|---|
| §6 长表 CTE 合并 | 7.2s / 350 行；14 series（13 业务 + `__all_func__`）× 25 周 ✅ |
| 宽表对比 | 13 列 `COUNT(DISTINCT IF(...))` 同窗 96.2s，**挂板禁用**；长表 5.5s、全功能单列 4.3s ✅ |
| 11-30 周分功能 | 13 业务逐一：web 2,154,965 / video 1,131,810 / selection 614,647 / input 244,925 / hover 75,070 / pdf 61,413 / image_free 28,781 / image_pro 22,567 / ai_subtitle 16,593 / manga 5,075 / pdf_pro 2,534 / ebook 1,886 / area_select 2 ✅ |
| 去重关系 | sum13=4,360,268；max13=2,154,965；all_func=2,995,040 介于两者之间；25 周 rows=grain ✅ |
| 侧栏 | 11-30 周 `translateTextInSidePanel` 9,281 行存在周表，但不在 §6 事件全集 ✅ |

## 三表并入现有 CronJob（12-08 17:50，用户明确"单表一个自动任务"）

用户要求：每张表维持一个自动任务，不能因为加了指标就新建 CronJob；新指标并进各自现有 sync 脚本，一次运行把该表所有列写完。**三个现有 CronJob 命令一行未改**（概览 08:00 / 周活周一 08:15 / 周留存周一 08:40 北京）。

| 表 | 现有 CronJob（命令不变） | 并入的全功能列 | sync 末尾调用 |
|---|---|---|---|
| yMUE15 概览 | `sync_overview.py sync` | B(索引1) 全功能日活 | `fullfunction_lib.ensure_daily_column`（只填空） |
| FS1rre 周活 | `sync_weekly_active.py sync` | K(索引10) 全功能周活 | `fullfunction_lib.ensure_weekly_column`（只填空） |
| K9u08q 周留存 | `sync_weekly_retention.py sync` | N(索引13) 全功能周活 | 同上 |

- 共享库 `sync/fullfunction_lib.py`：13 事件并集去重；日活单日直查 user_behaviour（Rule A 加 IS NOT NULL），周活按周查 `imm_device_event_by_utf8_week`（新 `sql/fullfunction_weekly.sql`）；整列一次读取、只填空、断点续跑；已填格绝不覆盖。
- 一次性回填（已完成）：日活 `sync_fullfunction.py backfill yMUE15 --col 1`（340 天，12-07 已完成）；周活 `sync_weekly_active.py fullfunction --start 2026-01-05 --end 2026-11-30`（48 周，filled=48）；周留存 `sync_weekly_retention.py fullfunction` 同参（filled=48）。表头 K1/N1 均写入"全功能周活"。
- 验证：周活 K107=2,850,220 / K154=2,995,040；周留存 N142/N189 同值；两表同周值完全一致；周留存 F189:M189 留存格未动；再跑 dry-run filled=0（幂等）。概览 map 逐列对齐、smoke ok、sync dry-run filled=0。
- `sheets.yaml` 删掉独立 `fullfunction_daily` 条目（并入 overview 条目说明）；AGENTS.md 命令清单改为"三个现有 sync 即覆盖全功能"，fullfunction 命令降级为一次性补历史。

## 产物映射（最终）

| 层 | 文件 | 内容 |
|---|---|---|
| 本仓定稿 SQL | `sql/reports/dashboard_fullfunction_translate_metrics_20261208.sql` | §1 飞书日活 / §4 留存核对 / §5 全功能留存观察 / §6【可挂 Superset】分功能周活看板 |
| 飞书日活 | `H:\imt-feishu-ga-sync/sql/fullfunction_daily.sql` | 并入 `sync_overview.py sync`，写 yMUE15 B |
| 飞书周活 | `H:\imt-feishu-ga-sync/sql/fullfunction_weekly.sql`（新建） | 并入 `sync_weekly_active.py sync` / `sync_weekly_retention.py sync`，写 K / N |
| 飞书共享 | `H:\imt-feishu-ga-sync/sync/fullfunction_lib.py`（新建） | 全功能取数 + 填空，三个脚本共用 |
| 一次性工具 | `sync/sync_fullfunction.py`（日活 backfill）、两周表 sync 的 `fullfunction` 子命令 | 补历史用，日常不跑 |

## 待用户执行（不在本仓只读范围内）

1. **飞书定时任务**：三个现有 CronJob 命令不用改（已含全功能写入），无需新建任务；确认部署后按 08:00 / 周一 08:15 / 周一 08:40 自动更新即可。
2. **Superset**（用户说先不急）：新建 Virtual Dataset `ds_fullfunction_weekly_active`，SQL 用定稿 §6；Line Chart，X=`event_datetime`、Metric=`MAX(wau)`、Series=`event_name`（含 `__all_func__`）。
3. **留存**：沿用 T025 现成看板，无需新增。
4. 本仓只交付 SQL / 同步脚本，不代跑飞书写入、Superset 配置或定时任务部署。

## 12-09 追加：月活表 R 列全功能月活（用户要求「月活也加全功能列、补 26 年」）

- **载体**：飞书月活 `wbiWtt`，A~Q 已有内容，**R（索引17）** 是第一个空列，写入「全功能月活」表头 + 各月值。原 E 列网页月活不动。
- **口径**：13 事件并集跨事件 `COUNT(DISTINCT device_id)` + Rule A（与日活 `fullfunction_daily.sql` 同源）+ `version <> '1.11.4'`。
  - 自然月行：北京时间切月，`created_ts >= add_hours(TO_TIMESTAMP(月初), -8)` 且 `< add_hours(TO_TIMESTAMP(次月初), -8)`，与 `monthly_active.sql` 一致。
  - 最近30天行：UTC 日窗口不 +8，与 `monthly_active_30d.sql` 一致。
- **飞书取数**：`H:\imt-feishu-ga-sync/sql/fullfunction_monthly.sql`（新建）；共享库 `fullfunction_lib.py` 加 `monthly_value()` / `ensure_monthly_column()`。
- **不新建任务**：并入月活表现有两个 CronJob —— 月初 `sync_monthly_active.py sync` 末尾补最新闭合月 R；周一 `sync-rolling` 末尾补「最近30天」R。命令一行未改。历史由一次性命令 `sync_monthly_active.py fullfunction --start 2026-01-01 --end 2026-11-01` 逐月补（只填空、断点续跑）。
- **耗时实测**：2026-01 151s / 06 388s / 11 487s（整月全表扫 + Rule A 子查询，单月一次），11 个月约 40 分钟；禁止全年一次聚合。Rule A `NOT IN` 与行内判断日活差 91/117 万（0.008%），为与 T157 定案一致仍用 `NOT IN`（子查询含 `device_id IS NOT NULL`）。
- **抽样**：2026-11 全功能月活 5,510,760，E 列网页月活 4,498,018，比值 1.225，与日活(1.53)/周活(1.39)渗透方向一致；最近30天 5,528,190。dry-run 三处 fills 正常、表头幂等。
- **回填验收（12-09 17:20 完成）**：2026-01~11 + 最近30天 **12/12 全填**，R1 表头「全功能月活」；逐月值 01=5,266,070 / 02=4,638,154 / 03=5,685,956 / 04=5,670,112 / 05=5,731,224 / 06=5,722,035 / 07=5,576,811 / 08=5,372,124 / 09=5,382,134 / 10=5,442,172 / 11=5,510,760 / 最近30天=5,528,190；各月 R/E 比值 1.17~1.23，无突变。总耗时 17m42s（单月 62~134s）。再跑 dry-run 13 次 filled=0（幂等，不扫库）。
- **commit**：飞书仓 `b01163d`（概览插列修复+三表并入）、`fdff46a`（月活 R 列）、`cc71af3`（文档），均已推送 main 触发部署。

## 12-09 追加：周活/周留存全功能列统一挪到「周活+增长率」右侧并配增长率（用户要求）

- **需求**：周留存 K9u08q 的「全功能周活」从 N 列挪到周活(B)/周活增长率(C)右边，并新增全功能周活增长率；周活表 FS1rre 同步统一（用户二次确认"两张表都统一"）。
- **★锚点歧义（已确认）**：FS1rre 表头写 D=周活/E=增幅但那是 2024 老数据（86 行停更），当前真正每周在写的是 H=周活/I=增幅（119 行）。用户明确"全功能周活挪到当前活跃 H/I 右边"⇒ 新 J=全功能周活、K=增长率。
- **列改造（一次性脚本 `sync/migrate_fullfunction_columns_20261209.py`，幂等）**：
  - K9u08q：在 D 插 2 列 ⇒ D=全功能周活、E=全功能周活增长率、F/G=startDay/endDay、H~O=1~8周留存、原 N 清空到 P。
  - FS1rre：在 J 插 2 列 ⇒ J=全功能周活、K=全功能周活增长率、原 J(空)右移到 L、原 K 清空到 M。A~I 不动。
  - 迁移值取自改造前备份 `output/backup_columns_20261209.json`（已 gitignore）；48 个周值全量迁入；增长率用公式 `=(X{r}-X{r-1})/X{r-1}`，首行留空（无前一周）⇒ 各 47 个公式。
  - 插列后读回验证左侧公式未被改写（K9u08q C185=`=(B185-B184)/B184`、FS1rre I154=`=(H154-H153)/H153`）。
- **改造后独立读回**：两表表头正确；K9u08q D 值 48/48、E 公式 47/48；FS1rre J 值 48/48、K 公式 47/48；首行增长率均留空。
- **同步脚本改动**：`sync_weekly_retention.py`（RET_COL0 5→7、COL_FULLFUNCTION 13→3、COL_GROWTH=4、find_rows 读 A1:O 并取 padded[5] 为 monday、append 写 A/B/C+F/G、表头 D/E）；`sync_weekly_active.py`（COL_FULLFUNCTION 10→9、COL_GROWTH=10、表头 J/K）；共享库加 `ensure_growth_formulas()`（幂等补公式）。不新建 CronJob，仍并进各表现有 sync。
- **验证**：两表 smoke 通过（锚点 11-30 对得上）；fullfunction dry-run 48/48 已填、to_query=0；增长率列已由迁移脚本填满，幂等不重复写。
- **commit**：飞书仓 `0f178d4`，已推送 main 触发部署。

## 12-10 追加：月活表用户插 F 列，全功能月活 R→F，全列映射右移

- **触发**：用户在飞书月活表 wbiWtt 的 F 列插入「全功能月活」（值已手工就位，12 个月+最近30天全对），原 R 列全功能月活取消。这是**整列插入**，导致 F 之后所有列右移一位。
- **新列映射（实测表头）**：A yearMonth / E 月活(user自建) / **F 全功能月活** / G 月新增活跃 / H 月新增活跃(user自建, 公式 `=E-Eprev`) / I 累计激活(万) / J 调用AI(万, 公式 `=SUM(K:N)`) / K 网页翻译 / L PDF / M EPUB / N 视频 / O 漫画 / P translate_page_html / Q tanslate_page / R rate。
- **脚本修正（系统右移，A/E 不变）**：`sync_monthly_active.py` 的 `COL_FULLFUNCTION` 17→5；`find_rows` 读累计激活 row[7]→row[8]；`write_month_row` 的 G:I→H:J、SUM(J:M)→SUM(K:N)、J:O→K:P；`COLUMN_FORMAT`/apply_formats/rolling 公式/滚动行全 +1；`cmd_map` owned 同步；`fullfunction_lib.py` docstring 与 AGENTS.md 全部 R→F。
- **验证**：smoke 读到 I 列累计激活 3215 通过；map 映射与表头逐列对齐；fullfunction/sync/sync-rolling 三条 dry-run 全 `filled=0`（F 列已填、幂等不重扫库、不写错列）。
- **commit**：飞书仓 `7bd7402`，已推送 main 触发部署。
