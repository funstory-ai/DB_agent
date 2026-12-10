# 系列：GCP 账单 vs 库内 Google/Vertex 用量对账（每月一期，持续）

> **本文件是系列主档**：立项约定、期次台账、每月 SOP、口径与避坑清单。
> 单月任务仍各自占 `T###` 并单独建档；**本文件不替代单期任务文档**，只负责跨月的连续性与口径不漂移。

- **系列代号**: `SERIES-GCP-BILL`
- **立项**: 2026-11-27（T139 验收后用户指示「暂挂，后续每个月都会继续查」）
- **频次**: 每月一期（Google 出账后由用户提供 GCP Billing Export Excel，次月对上月账单）
- **规范大类**: `audit`
- **当前开放项**: ⏸ 暂挂——9–10 月 $2,563.95 差异追查，待用户提供 GCP 按日 usage export（见 §五）
- **每月取号**: 开查当天按 `docs/tasks/README.md` 取下一可用 `T###`，不预先占号

## 一、立项约定（用户 2026-11-27 原话要点）

1. 「暂挂」——9–10 月差异定位到计量口径方向后暂停深挖，不倒推、不编原因。
2. 「后续每个月都会继续查」——对账成为**跨月连续序列**，同口径、同价格映射、同留档方式，不是一次性专项。

**推论**：系列价值在跨月可比——每月差额率（账单−库内）要放在同一张台账里看趋势，口径一旦确立不要每月换切法。

## 二、期次台账（每期开查 / 验收后更新本表）

| 数据月 | 编号 | 任务文档 | 账单金额（标价） | 对账差额（账单−库内） | 状态 |
|--------|------|----------|------------------|----------------------|------|
| 2026-07 | T013 | [audit_gcp_bill_202607.md](audit_gcp_bill_202607.md) | $21,594.76 | +$188（0.88%，标价） | ✅ 已验收 |
| 2026-08 | T039 | [audit_gcp_bill_202608.md](audit_gcp_bill_202608.md) | $20,438.07 | 对齐窗 −$148（0.7%，库内略多） | ✅ 已验收 |
| 2026-09 + 10 | T139 | [audit_gcp_bill_20260910_20261124.md](audit_gcp_bill_20260910_20261124.md) | $43,516.30 | +$2,563.95（6.3%，日历窗） | ✅ 主体已验收 / ⏸ 差异追查暂挂 |
| 2026-11 | 待开查 | 开查当天取下一可用 `T###` | — | — | ⏳ 未启动 |

> 7/8 月差额率 ~1%，9–10 月扩大到 3%–9%，且**按天×SKU 每天都对不上**（用户实测），不是账期错位能解释。

## 三、每月 SOP（固定五步）

1. **取账单**：用户提供 GCP Billing Export Excel（多 sheet：总计 / 数据月），核 sheet 集合、微单位合计 vs 总计行、65折行。
2. **反推单价**：从明细「未舍入费用 ÷ 使用量金额 × 1e6」核对官方标价，防止价格映射漂移（新模型上来时必做）。
3. **查库**：`immdata.token_used_aw`，`providername='Google'`、`recordtype='capture'`，按 `actualresourceid` / `resourcename` 分模型，套 Vertex 标价。
4. **出差额**：日历月为主口径；若账单主行标注的「使用开始日期」跨月，另出对齐窗作对照，双口径都写进任务文档，不择一。
5. **留档**：任务文档 + 定稿 SQL（`sql/reports/audit_gcp_bill_<YYYYMM>.sql`）+ 抽样复核 + wf 门禁（briefed→…→audited）。**不改用户桌面原 Excel**。

## 四、固定口径与价格映射（勿每月重造）

| 项 | 定义 |
|----|------|
| 库内表 | `immdata.token_used_aw`；`providername='Google'`、`recordtype='capture'`；**唯一通道拼写**（实测无其它 Google 变体） |
| 模型映射 | `resourcename`: `gemini`=Flash、`gemini_25_pro_preview`=Pro；`actualresourceid` 细分 3-flash / 3.1-pro / 2.5 系 |
| 标价（$/1M） | Flash: in 0.5 / out 3.0 / cache 0.05；3.0·3.1 Pro: in 2.0 / out 12.0 / cache 0.2（T013/T039/T139 反推全中） |
| 65折 | 整票 ×0.65（含固定订阅）；总计页 `B4=B3*0.65`，先取整后乘与未舍入直接乘差 <$0.01 |
| 固定订阅 | `Gemini Enterprise Plus: Subscription - one year term` $2,000/月（Vertex AI Search，非 token），**单列不进 token 估算**，但计入账单总额 |
| cache | 库内 `cachedinputusage` 全 0（imt-api 硬编码），缓存 token 折在 inputusage；缓存价差 <$0.2/月可忽略 |
| 主体 | 用量主体是 API 调用（token），不涉及 userid / device 口径 |

## 五、开放项与避坑（⏸ 暂挂，恢复时从这里接）

1. **9–10 月差异定位（开放）**：账单标价 43,516.30 vs 库内 40,952.35（含订阅），账单多 $2,563.95（6.3%）。9 月 Flash output 差 5.09%、10 月 Flash in/out 各差约 9%，83%/98% 集中在 `gemini-3-flash-preview`。
2. **已排除的原因**（勿重复查）：luna（在 OneRouter/UCloud/OpenRouter，`resourcename='openai'`，与 GCP 无关）；单价（反推全中）；账期切分（按天×SKU 每天都对不上）；我方漏记（11/2 逐条 RL↔TU 相等率 99.926%，金额影响 <$0.5/天）；其它 Google 通道拼写（只有 `Google` 一个）。
3. **桥接键缺失**：`routing_ledger` Google 通道 `upstreamrequestid` 全空、`rawusagejson` 无 request id（2,328.9 万行实测），**逐请求 join 做不了**；RL 也只从 10/29 起。即使要到 GCP 逐请求日志也接不上，只能做聚合口径核对。
4. **恢复条件（P043）**：需用户拿到 **GCP 按日 × SKU 的 usage export**（`usage_start_time`、SKU、usage amount=token 数、cost），按天×模型逐段验证账单侧计量规则。**注意**：用户已确认此前按天×SKU 对不上，所以这份明细要的是「账单侧计量规则」而非再对一遍数字；不要承诺拿到就能定论。
5. **勿复述的作废说法**：「差异是 luna」「账期错位」「我方少记」「换时间窗就能对上」。

## 六、关联任务

- 系列主档（月报）：[series_core_monthly_report.md](series_core_monthly_report.md)（本系列不涉及正文/看板，仅账单成本对账）
- 单期：T013（7 月）、T039（8 月）、T139（9–10 月）
- 相关坑：T082（UCloud 三方逐条 100% 相等，Google 通道**不适用**，别套用其桥接结论）
