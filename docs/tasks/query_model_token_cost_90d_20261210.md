# 最近 90 天各模型 / 各供应商 token 消耗估算成本（含两套单价）

- **需求编号**: T163
- **规范大类**: query
- **状态**: ✅ 已完成（wf audited 2026-12-10）
- **日期**: 2026-12-10
- **定稿 SQL**: `sql/reports/query_model_token_cost_90d_20261210.sql`
- **导出脚本**: `scripts/export_t163_model_token_cost.py`（`WF_TASK=T163`）
- **交付物**: `output/model_token_cost_90d_20261210.xlsx`（3 sheet：分模型 / 分供应商 / 口径说明）

## 初始需求

> 新需求，拉一下最近 3 个月各模型的消耗总金额，一张表分模型，一张表分供应商，记得写上单价。

用户 2026-12-10 澄清：
- 时间窗 = **滚动近 90 天**（不是三个完整自然月）
- 模型分组字段 = **`actualresourceid` 真实模型名**（不是 `resourcename` 桶）
- 单价 = **两套都列**（官方标价 + 折后价）
- 交付 = **Excel 两个 sheet**（分模型 / 分供应商）

## 口径

| 项 | 定义 |
|----|------|
| 时间窗 | 北京 `[2026-09-12, 2026-12-11)` 共 90 个北京自然日；等价 UTC `timestamp >= '2026-09-11 16:00:00' AND timestamp < '2026-12-10 16:00:00'`。⚠️ 12-10 为查询当天不完整日（capture 仅 156 万行 vs 12-09 738 万行），按要求保留并标注 |
| 用量账本 | `immdata.token_used_aw`，`recordtype='capture'`（preauth/refund 不算消耗）；`inputusage`/`outputusage` 分列；`cachedinputusage` 全 0（已折进 inputusage，不重复计） |
| 模型 | 分组键 = `actualresourceid`（90 天内 77 个真实模型）；同时带出 `resourcename` 价格桶 |
| 供应商 | 分组键 = `providername`（15 个取值，含 Unknown/Internal） |
| 单价来源 | `immdata.tmp_model_price`，**只按 `resourcename` 桶对齐**（16 桶，每桶一行）；两套：`official_input/output_price_per_1m`（官方标价）+ `input/output_price_per_1m`（折后价） |
| 估算成本 | `成本 = input/1e6×in_price + output/1e6×out_price`，分别算官方标价与折后价两列；**总金额无库内法币字段，属用量×单价估算**（P043） |
| 单价映射标记 | 逐行标注：`精确`（actualresourceid == 价表 model_name）/ `桶代理`（同桶不同模型，单价取桶代表模型）/ `无单价`（桶无价行或价 0，成本留空） |
| 供应商表单价 | 单个供应商含多模型，给**加权混算单价 USD/1M** = 该供应商估算成本 ÷（有价 token/1e6），官方/折后各一列 |
| 已知偏差 | `openai` 桶代表模型是 gpt-5-mini(0.15/1.2)，但桶内 gpt-6-luna/gpt-5.6-luna 实际结算价不同（T071：gpt-6 约 0.08/0.40）；`babelfast`/`deepl`/`babel_doc`/`pdf_pro`/`comics`/`asr_audio`/`pics`/`doubao` 无 token 单价 → 成本留空并在口径说明列清单 |
| 交付 | Excel 三 sheet：分模型 / 分供应商 / 口径说明；定稿 SQL + canonical 导出脚本带 `WF_TASK=T163` |

## 需求覆盖对照

| 条目 | 落点 | 状态 |
|------|------|------|
| 最近 3 个月（滚动 90 天） | 北京 9/12–12/10，UTC 粗过滤保裁剪 | ✅ |
| 各模型消耗总金额 | 分模型 sheet：77 模型 × 官方/折后估算成本（合计 $159,281.38 / $105,224.07） | ✅ |
| 一张表分供应商 | 分供应商 sheet：15 供应商 × 混算单价/成本 | ✅ |
| 写上单价 | 分模型两套单价列；分供应商加权混算单价列 | ✅ |
| 无单价/不完整日诚实标注 | 口径说明 sheet + 单价标记列 | ✅ |

## 抽样复核（P019，2026-12-10）

通过。`--dry` 非门禁模式跑出聚合后逐项核：

1. **同源加总自洽**：(供应商×模型×桶) 分组加总 = 全窗合计，input **244,728,290,790** / output **59,738,230,265** / 行数 **599,283,914** 三项逐字相等；77 个真实模型均 1:1 映射到单一价格桶（无多桶模型），故模型级成本用桶价无歧义。
2. **单价映射抽检**：`gemini-3-flash-preview`→gemini 桶标记「精确」，`gpt-6-luna`→openai 桶标记「桶代理」，`DeepSeek-V4-Flash`→deepseek 桶「精确」；逐笔重算成本与聚合一致（gemini 官方 52,675.43 / 折后 34,442.32；gpt-6-luna 折后 23,777.03）。
3. **recordtype**：窗内 capture 599,283,914 / preauth 235,022 / refund 112,124；只取 capture，preauth/refund 未混入。
4. **无价行处理**：auto(babelfast) 287.5亿 input、deepl 115.2亿 input、doubao 等共 8 桶 input 占全窗 16.61%；token 计入、成本留空，未用 0 价伪装成免费。
5. **不完整日**：12-10 capture 1,563,314 行 vs 12-09 7,387,866 行，口径说明 sheet 显式标注；90 个北京日全有数。
6. **两表总额**：分模型折后合计 105,224.07 USD，分供应商折后合计 105,224.04 USD，0.03 差来自逐行保留 2 位小数的舍入位置不同（原始 token 与成本均同源，见第 1 条）；未当作数据错误。
7. **合理性**：折后单价 min 0.1034(DashScope)/max 0.6871(Google) USD/1M 落在价表区间内；gpt-6-luna 桶代理价 0.15/1.2 高于其实际结算价（T071 约 0.08/0.40），已在口径说明列为已知偏差，未冒充精确成本。
