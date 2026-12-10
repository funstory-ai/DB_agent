# 分语言概览看板：有效会员表加 MMR（先核现有 MMR 准确性）

- **需求编号**: T144
- **规范大类**: dashboard
- **状态**: ✅ 已完成（只读核查 + SQL 定稿；Superset 挂板由用户自行执行）
- **日期**: 2026-11-25
- **最终口径（14:20 用户明确「我要人民币」）**：定稿只用 `raw_mmr`（已折 CNY，不含 1.09211 港币系数），列名 **`MMR(CNY)`**；定稿 SQL 已精简为仅可挂板的 25 行，核查段全部移除（结论留在本档）。11-20 zh-CN 实测 MMR(CNY)=1,917,396.98（此前港币口径 2,094,008.42 ÷ 1.09211）。
- **定稿 SQL**: `sql/reports/dashboard_member_valid_with_mmr_20261125.sql`

## 初始需求

用户 11-25 新需求：此前已建 Superset「IMM-数据概览（分语言）」看板（Dashboard 136），想在「IMM-有效会员数」表格里加 MMR 数据。**先判断现成的 MMR 是否准确；准确后再给怎么加的比较方案**。本任务只做只读核查 + 交付 SQL/挂板建议；不改表、不建 TASK、不代跑写操作。

## 口径

| 项 | 定义 |
|----|------|
| 时间窗 | MMR 准确性核查：2026-11-16 ~ 2026-11-24（近 9 个北京日）；另核 `imm_daily_mmr_by_language` 全表水位与最近任务运行。挂板 SQL **沿用用户现用 Dataset 的全历史窗口**（会员表 2026-03-30 起，14,905 个 `日×语言` 行），不擅自缩成 90 天——首版曾加滚动 90 天窗，11-25 14:0x 用户贴出原 SQL 后按「最小改动」撤销。 |
| 主体 | 有效会员：`ads_member_valid_daily_snapshot`，粒度 `stat_date × native_language × subscriptiontype`，列转行后为截图中的 pro月/pro年/max年/家庭/两年。MMR：`imm_daily_mmr_by_language`，粒度 `stat_dt × native_language`，无套餐维度。 |
| MMR 权威定义 | `task_daily_mmr_by_language` 的 definition（T131 已查证）：`imt_subscriptiongoodsorder` 中 `amountpaid>0 AND orderstatus='finished' AND createtime<TODAY() AND createtime+subscriptionday>=TODAY()`，`amountpaid/100 × exchangerate`（外币→CNY，CNY=1、HKD=0.91743）按 subscriptiontype 摊月（月付原值/年付÷12/两年÷24）后求和 = **`raw_mmr`（CNY）**；再 × **1.09211** = **`daily_mmr`（港币面值近似，见「币种口径纠错」）**；`stat_dt` 是任务运行日（UTC 日），任务 UTC 02:00 跑。 |
| 日期对齐 | 有效会员 `stat_date` 与 MMR `stat_dt` 直接按日期字符串/date 对齐；须实测两侧语言值是否同名（尤其 `unknown`、NULL），若不一致在 SQL 里显式 COALESCE，禁止隐式丢行。语言不膨胀：会员 81 种、MMR 86 种；SQL 从 member 出发 LEFT JOIN，输出仍 81 种（实测 14,905 行）。 |
| 准确性判据 | ①表水位最新且任务成功；②`sum(daily_mmr)` 分语言合计 = 总量表 `imm_daily_mmr.daily_mmr`（分位精度）；③`daily_mmr/raw_mmr` = 1.09211；④抽 2 日按任务 definition 从订单重算与表一致；⑤按日期×语言与有效会员表 join 不重复放大、不无故丢行。 |
| 加数方式 | 本期只评估/给 SQL，**不改 Superset 配置**。优先「在用户现用 Dataset SQL 外面包 CTE + LEFT JOIN 现有 MMR 表，按 stat_date+native_language 补一列 MMR（CNY/月）」；**原时间列名 `event_datetime`、六个英文列名、全历史窗口一律不动**，避免 Chart 断列/丢历史。套餐级 MMR 需另建中间表，本期只作为备选说明。 |
| 不做 | 不认定 unknown 桶缺失语言是错误（T131 已定性为 87% 结构性缺口）；不改 T131 的 1.09211 系数（但必须标注它是港币汇率倒数，不是「人民币化」）；不把 MMR 与「有效会员数」做除法当 ARPU（除非用户明确要）。 |

## 需求覆盖对照

| 条目 | 落点 | 状态 |
|------|------|------|
| 现有 MMR 准不准（口径/水位/重算/对账） | 本档「核查证据」+ 定稿 SQL Q1~Q6 | ✅ 已完成 |
| 准的话怎么加比较好（推荐方案 + 备选） | 本档「加数方案」+ 可挂板 Dataset SQL | ✅ 已完成 |
| 抽样复核（P019） | 本档「抽样复核」 | ✅ 已完成 |
| 用户贴出的旧 Dataset SQL 是否本仓产出 / 怎么改 | 本档「旧 Dataset SQL 出处与兼容性」+ 定稿 SQL Q7 | ✅ 已完成（非本仓产出；按最小改动改） |

## 币种口径纠错（11-25 14:2x 用户质疑后复核）

用户指出「1.09211 之前是算 Stripe 港币的，含系数为什么叫 CNY」。**用户是对的，首版标 CNY 错误。**

### 算法链（任务 definition 原文，11-25 14:2x 从 `system.tasks` 实读）

```
订单 imt_subscriptiongoodsorder：amountpaid（分）
  → /100
  → × exchangerate（按 currency 关联；CNY=1.00000、HKD=0.91743、USD=7.14790 …
     即「外币 → CNY」乘数）
  → 按套餐摊月：monthly 原值 / yearly·family·max* ÷12 / two_yearly ÷24
  → SUM = raw_mmr              ← 这是 CNY 月化额
  → × 1.09211
  → daily_mmr                  ← 数值近似等于港币面值
```

### 证据

| 证据 | 实测 |
|------|------|
| 系数与汇率互为倒数 | `1/1.09211 = 0.915659`；汇率表 HKD→CNY = `0.91743`（差 0.19%，汇率快照版本不同） |
| HKD 订单 | 79.00 港币（monthly）→ `raw_mmr`=72.48 CNY → `daily_mmr`=**79.15**，几乎还原为原港币面值 |
| CNY 订单 | 69.00 元（monthly）→ `raw_mmr`=69.00 → `daily_mmr`=**75.36**（=69×1.09211，即按旧汇率折成港币） |
| 项目定案 | `docs/tasks/series_core_monthly_report.md`：「MRR / 净收入列单位为**港币**」；`audit_datapack_2026q3_20261117.md`：B=自建 MRR(**港币**)÷**1.164144** 才是人民币（另一汇率快照） |
| 币种构成（11-25 活跃订阅） | CNY raw 1,909,899.92 / TWD 421,875.87 / USD 216,434.12 / HKD 68,337.21 …；所有币种统一 ×1.09211，产物都是「按旧汇率表达的港币近似值」 |

**结论**：`raw_mmr` = CNY；`daily_mmr` = 港币。首版把 `daily_mmr` 叫什么 CNY、列名 `MMR(CNY)` 都是错的，已改为 **`MMR(港币)`**。若看板要人民币 MMR，应改用 `raw_mmr`（定稿 SQL Q8-d 给出改法）；若要与历史 MRR/datapack 对齐，用现在的 `daily_mmr` 并保留港币列名。

## 表用途与语言过滤（11-25 14:2x 补查）

- **表用途**：`ads_member_valid_daily_snapshot` 是 ADS 层**每日有效会员数快照**（ETL 日更），字段只有 `stat_date / native_language / subscriptiontype / valid_member_cnt / created_at`。粒度 = 日 × 母语 × 套餐；看板六列是把套餐透视成列后求和，**不是订单表、不是实时、不是「当日曾有效」**（表文档明确提示快照时点差异）。
- **语言数**：会员表 **81 种**（`af`…`zh-TW`），MMR 表 **86 种**。MMR 独有 6 种（`is/lv/pa/sw/uz/wyw`），会员独有 1 种（`es-ES`）。
- **不会让语言过滤爆炸**：新 SQL 从 `member` 出发 `LEFT JOIN mmr`，输出列只暴露 `m.native_language`，实测输出语言仍 **81 种、14,905 行**，与旧 SQL 完全一致；MMR 独有的 6 种语言不进 Dataset，Filter 值域不变。`es-ES` 等无 MMR 桶的行留空（340 行 MMR 空值的一部分）。

## 旧 Dataset SQL 出处与兼容性（11-25 14:0x 追加）

用户 11-25 14:0x 贴出看板现用 Dataset SQL（`stat_date AS event_datetime` + 六个 `*_cnt` 列，`GROUP BY event_datetime,native_language`，无 WHERE）：

| 查法 | 结果 | 判定 |
|------|------|------|
| `Grep event_datetime|two_yearly_cnt|monthly_cnt` 全仓 | 只命中其它看板/飞书 SQL；`two_yearly_cnt` 0 命中 | ❌ 本仓无此 SQL |
| `git log --all -S "event_datetime"` / `-S "two_yearly_cnt"` | 仅有 v2026.11.18 发版提交里 `event_datetime` 的旧用法，`two_yearly_cnt` 无任何提交 | ❌ git 全历史无此 SQL |
| `conversation_search` 历史对话（限定本 SQL 特征） | 0 条相关记录 | ❌ 非本会话/历史 AI 产出 |
| 全仓 `Grep ads_member_valid_daily_snapshot` | 仅本任务 11-25 定稿 SQL 与表文档 | ❌ 此前无该表 Dataset SQL |

**结论：这段 SQL 不是本项目（本仓/历史 AI 会话）出的**，应是看板维护者在 Superset 上自行编写。但其六列套餐口径与本任务 T144 核查结论**完全一致**（monthly / yearly / max_monthly / max_yearly / family / two_yearly 的 `onetime_*` 归并），因此口径无需争论，只需补 MMR。

**兼容性修订（重要）**：首版 T144 定稿把列名改成中文 `pro月` 等、时间列改成 `stat_date`、并加了滚动 90 天窗——若直接替换 Dataset，会断掉 Chart 现有列引用、丢掉 2026-03-30~08-27 历史。已就地覆盖 SECTION A 为**基于原 SQL 的最小改动版**：原 SELECT 原封不动包进 `member` CTE，仅外层 `LEFT JOIN (SELECT stat_dt,native_language,SUM(daily_mmr)...) mmr`，新增一列（首版误命名为 `MMR(CNY)`，已纠错为 `MMR(港币)`）。

## 核查证据

> 全部为 11-25 13:4x 只读实查；定稿 SQL `sql/reports/dashboard_member_valid_with_mmr_20261125.sql` 的 SECTION B Q1~Q6 可复现。

### 结论：现成 MMR 准，可直接用；但它是「月化经常性收入」，不是当月现金收入

| 判据 | 实测 | 判定 |
|------|------|------|
| 水位 / 任务 | `imm_daily_mmr_by_language` MAX=`2026-11-25`、40,291 行、`update_time=11-25 02:00`；`task_daily_mmr_by_language` Started，last=11-25 02:00:04 UTC，next=11-26 02:00 | ✅ 日更正常 |
| 分语言 vs 总量 | 11-16~24 每日 `sum(daily_mmr)` vs `imm_daily_mmr.daily_mmr` 差 −0.000001~+0.000004 CNY；订单数完全一致 | ✅ 无非预期桶 |
| 系数 | 551 行 grain 唯一；`daily_mmr/raw_mmr` ∈ [1.092109988848, 1.092110011373]（decimal 精度误差）。`1/1.09211=0.915659` ≈ 旧 HKD→CNY 汇率；汇率表现值 HKD=0.91743 ⇒ 系数实质是把 CNY 还原成港币面值 | ✅ 恒 1.09211，但币种是**港币**（首版标 CNY 已纠错） |
| 订单重算（总量） | 按 T131 任务 definition 时间旅行到 11-20 01:59 / 11-24 01:59 UTC：11-20 重算 raw=2,986,646.826390、daily=3,261,746.865569、53,214 单/52,472 人；11-24 raw=2,984,922.226236、daily=3,259,863.412495、53,168 单/52,468 人 —— 与表内逐分一致 | ✅ 不是自对账 |
| 分语言重算（11-24） | 62 个语言桶逐桶重算 vs 表值，最大差 −0.000196 CNY（zh-CN），订单数逐桶全相等 | ✅ 归因逻辑与任务一致 |
| 语言值对齐 | 11-20 有效会员 61 桶、MMR 61 桶；仅 `hi` 会员有 1 行而 MMR 无该桶 ⇒ LEFT JOIN 留空，不填 0；两侧都无 NULL 语言，unknown 同名 | ✅ 可直连 |
| 套餐映射 | 11-20~24 共 313 个 `stat_date × native_language` 行，六列（pro月/pro年/max月/max年/家庭/两年）之和 = `sum(valid_member_cnt)`，0 行不守恒；11-20 zh-CN 六列 6,618/26,227/187/1,742/98/722 与截图完全一致 | ✅ 沿用原口径 |

### 已知限制（不影响加列，但不要误读）

- T131 已定性：MMR 的 `unknown` 桶约 87% 是账号没绑设备、结构性缺口，13% 是设备 ID 两套体系错配；**不是本次算错**，但按语言看会少一块（11-24 unknown MMR ¥186,191.52，占总量 5.7%）。
- 两个任务同一日期标签对应的快照时点不同：有效会员 `stat_date` 是 Asia/Shanghai 00:01 写入（任务 definition 用 `TODAY()`，实测 11-24 16:01 UTC 提交 → 标 11-24），MMR `stat_dt` 是 UTC 02:00 写入（11-25 02:00 → 标 11-25）。看板按日期标签对齐即可，**不要拿 MMR÷有效会员数当精确 ARPU**。
- **`daily_mmr` 含 1.09211 系数，数值是港币面值近似，不是 CNY**；`raw_mmr` 才是按汇率表折出来的 CNY 月化额。两个口径都**不是当月现金收入**。若财务对人民币口径，datapack 定案是「自建港币 MRR ÷ 1.164144」（另一汇率快照），不要用 daily_mmr 直接当人民币。

## 加数方案

### 需求#1：在「IMM-有效会员数」表格加 MMR

状态：✅ 做（SQL 已按旧 Dataset 最小改动定稿，待用户在 Superset 自行替换 Dataset）
口径（14:20 用户定案：人民币）：同一 `event_datetime(=stat_date) × native_language` 行，LEFT JOIN `imm_daily_mmr_by_language` 的 **`raw_mmr`**（已按汇率表折 CNY），字段显示名 **`MMR(CNY)`**；不用 `daily_mmr`（那是港币面值）。
→ 数据集：`ds_member_valid_with_mmr`（SECTION A，可挂 Superset）
→ 库表：`immdata.ads_member_valid_daily_snapshot` × `immdata.imm_daily_mmr_by_language`
→ Chart 类型：Table（沿用现有「IMM-有效会员数」表格，不新建 Chart）
→ X：`event_datetime`、`native_language`（**沿用旧列名，Chart 不用改时间字段**）
→ Columns：原六列 `monthly_cnt / yearly_cnt / max_monthly_cnt / max_yearly_cnt / family_cnt / two_yearly_cnt` 原样保留 + 新增 `MMR(CNY)`；MMR 仅展示，**不再做二次 SUM**
→ Dashboard Filter：`native_language`（无需改，按语言筛时 MMR 自动同筛）
→ 备注：**全历史不缩窗**（2026-03-30 起，14,905 行）；MMR 表覆盖 2025-01-01 起，历史可补；`hi` 等 MMR 缺桶 340 行留空而非 0。

### 为什么这样加最好

1. **零写库**：两张都是现成日更表，Dataset SQL 里 LEFT JOIN 即可；不建中间表、不建 TASK，风险最小。
2. **粒度天然对齐**：有效会员 MMR 都是 `日 × 语言`；套餐列在 CTE 内透视成一行，JOIN 不放大行数（实测 14,905 行、0.74s，与旧 SQL 行数完全相同）。
3. **筛选不打架**：Filter 仍只作用 `native_language`，MMR 同语言同日取数，不会出现「全站 MMR 配单语言会员数」。
4. **备选（本期不做）**：若以后要按套餐看 MMR（pro月/max年各自贡献），现有 MMR 表没有 `subscriptiontype` 维度，需新增日更中间表 + TASK 写库，必须另行审批；本期不擅自做。

### 数据集一览

| 数据集 | SQL 段 | 粒度 | 挂板状态 |
|--------|--------|------|----------|
| `ds_member_valid_with_mmr` | `sql/reports/dashboard_member_valid_with_mmr_20261125.sql` SECTION A | `event_datetime × native_language` | ✅ 可挂 Superset（旧 SQL 最小改动） |

### Superset 挂板对照表

| 图# | 需求来源 | 指标 | 数据集 | 图表类型 | X 轴 | Metrics（Y） | Series | Dashboard Filter | 备注 |
|----|----------|------|--------|----------|------|--------------|--------|------------------|------|
| 1 | 需求#1 | 有效会员数 + MMR(CNY) | `ds_member_valid_with_mmr` | Table（现有 Chart 改 Dataset SQL） | `event_datetime`, `native_language` | monthly_cnt/yearly_cnt/max_monthly_cnt/max_yearly_cnt/family_cnt/two_yearly_cnt + `MMR(CNY)` | - | `native_language` | 原八列不动，只在 Chart Columns 加 `MMR(CNY)`；勿 SUM；Edit SQL → Save → Refresh |

### 验收清单

| 项 | 结果 |
|----|------|
| 需求#1 有对应 Chart 行 | ✅ 图#1 |
| 无未标注加项 | ✅ 无加项 |
| 抽日对账（P019） | ✅ 见下 |
| 日期新鲜度 | ✅ 会员 11-24（任务 11-25 00:01 BJ）、MMR 11-25（02:00 UTC），均为最新 |
| 行数 / grain | ✅ SECTION A 实跑 14,905 行（旧 SQL 同 14,905 行）；MMR 全表 40,291 行 = 40,291 唯一 grain |
| 套餐 SUM | ✅ 313 行、0 行不守恒 |
| 挂板操作 | 用户在 Superset Edit SQL → Save → Refresh Dashboard；本仓不代改 |

## 抽样复核（正式交付）

- **P019 通过（截图复现）**：11-20 zh-CN 六列重算 6,618 / 26,227 / 187 / 1,742 / 98 / 722，与截图 6.62k / 26.2k / 187 / 1.74k / 98 / 722 一致；同日 MMR ¥2,094,008.42。✅
- **P019 通过（重算）**：按任务 definition 从订单表重算 11-20、11-24 总量，与 `imm_daily_mmr_by_language` 分语言合计逐分相等；11-24 逐语言 62 桶最大差 0.000196 CNY、订单数逐桶相等。✅
- **P019 通过（JOIN）**：SECTION A（最小改动版）实跑 14,905 行、0.74s；抽 11-20 / 11-24 × zh-CN / zh-TW / unknown 六行，六列会员与 MMR 分语言表逐列一致，无重复放大。✅
- **P019 通过（旧 SQL 兼容）**：用户现用旧 SQL 原样实跑 14,905 行、0.71s；新 SECTION A 与之八列逐列 JOIN 对比 14,905 行，`diff_dt/diff_lang/diff_monthly/diff_yearly/diff_maxm/diff_maxy/diff_family/diff_2y` 全为 0；MMR 缺桶 340 行留空。复现 SQL = 定稿 SECTION B Q7。✅
- **P019 通过（对账）**：分语言合计 vs 总量表 9 天每日差 ≤0.000004（港币口径数值）；系数 1.09211；`hi` 缺 MMR 桶按 LEFT JOIN 留空。✅
- **P019 通过（币种复核）**：`1/1.09211=0.915659` ≈ HKD→CNY 旧汇率；HKD 订单 79.00 → daily 79.15、CNY 订单 69.00 → daily 75.36；项目定案「自建 MRR 港币、÷1.164144 转人民币」；输出语言 81 种不膨胀（Q8 可复现）。✅
