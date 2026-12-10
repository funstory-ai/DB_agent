"""T164: 最近 90 天真实模型 / 供应商×模型 token 成本 + 两套单价（账单反推价优先）。
只读。默认需 WF_TASK=T164 且 stage>=sampled；加 --dry 跳过门禁仅打印聚合供抽样。

口径见 docs/tasks/query_model_cost_billprice_20261210.md。
- 时间窗：北京 2026-09-12~12-10（90 日）= UTC [09-11 16:00, 12-10 16:00)
- 分组键：actualresourceid 真实模型（表1）/ (providername, actualresourceid) 交叉（表2）
- 不输出 resourcename 价格桶、不输出价表 model_name
- 单价：账单反推价（T110 recon，实付$/用量×1e6）> 后端 routable-models-pricing.md > 同族估算
"""
import os
import sys
from collections import defaultdict
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from scripts.db import query
from openpyxl import Workbook
from openpyxl.styles import Font, Alignment

DRY = "--dry" in sys.argv
if not DRY:
    try:
        from scripts import wf
        wf.require("T164", "sampled")
    except Exception as e:
        print("WF-GATE:", e)
        sys.exit(1)

WIN = "timestamp >= '2026-09-11 16:00:00' AND timestamp < '2026-12-10 16:00:00'"

# 真实模型单价表 (官方in, 官方out, 折后in, 折后out, 来源)
# 来源: BILL=账单反推 (T110 recon 实付$/用量×1e6, UCloud); DOC=后端价表; FAMILY=同族估算; NONE=无价
# 账单反推价即折后口径; 官方价取后端 doc（gpt-6 系列 doc 无 → 官方留空）
P = {
    # === 账单反推价 (T110, 真实模型名, USD/1M) ===
    "gpt-6-luna":      (None, None, 0.0756, 0.3765, "BILL 10月 UCloud"),
    "gpt-6-sol":       (None, None, 1.5059, 7.5206, "BILL 10月 UCloud"),
    "gpt-5.6-terra":   (2.00, 12.00, 1.6483, 9.7984, "BILL 9月 UCloud"),
    "gpt-5-mini":      (0.25, 2.00, 0.2299, 1.4650, "BILL 9月 UCloud"),
    "gpt-5.4":         (2.50, 15.00, 1.5168, 9.0286, "BILL 9月 UCloud"),
    # gpt-5.6-luna 9月账单 output 多计 230×(T110)，反推价 0.9179 不可用 → 取 8月账单 0.1603/0.9604 (T105)
    "gpt-5.6-luna":    (0.20, 1.20, 0.1603, 0.9604, "BILL 8月 UCloud(doc同)"),
    "kimi-k2.6":       (None, None, 0.8341, 3.4115, "BILL 9月 UCloud"),
    # qwen3.5-plus 账单反推价 input 0.7511 > output 0.4198（反常），T139 记 output 账单 72× 多计 → 不可用作 source，改后端 DashScope 45%
    "qwen3.5-plus":    (0.114, 0.686, 0.0514, 0.3086, "DOC DashScope 45%(账单价噪声弃用)"),
    # === 后端价表 doc 官价 + 已确认链路折后价 ===
    "gpt-5.2-chat":           (1.75, 14.00, 1.75, 14.00, "DOC 生产不命中"),
    "claude-haiku-4.5-20251001": (1.00, 5.00, 0.55, 2.75, "DOC Sophnet 55%"),
    "claude-3-5-haiku-20241022": (1.00, 5.00, 0.55, 2.75, "DOC 共节点→haiku4.5"),
    "claude-sonnet-4.6":      (3.00, 15.00, 1.65, 8.25, "DOC Sophnet 55%"),
    "claude-sonnet-4.5-20250929": (3.00, 15.00, 1.65, 8.25, "DOC 共节点→sonnet4.6"),
    "claude-sonnet-4-6":      (3.00, 15.00, 1.65, 8.25, "DOC 共节点→sonnet4.6"),
    "claude-sonnet-4-20250514": (3.00, 15.00, 1.65, 8.25, "DOC 共节点→sonnet4.6"),
    "gemini-3-flash-preview": (0.50, 3.00, 0.325, 1.95, "DOC Vertex 65%"),
    "gemini-2.5-flash":       (0.50, 3.00, 0.325, 1.95, "DOC redirect→flash"),
    "gemini-3.1-pro-preview": (2.00, 12.00, 1.30, 7.80, "DOC Vertex 65%"),
    "gemini-3-pro-preview":   (2.00, 12.00, 1.30, 7.80, "DOC redirect→3.1-pro"),
    "gemini-2.5-pro":         (2.00, 12.00, 1.30, 7.80, "DOC redirect→3.1-pro"),
    "gemini-2.5-pro-preview": (2.00, 12.00, 1.30, 7.80, "DOC redirect→3.1-pro"),
    "DeepSeek-V4-Flash":      (0.143, 0.286, 0.143, 0.286, "DOC 全链路无折扣"),
    "DeepSeek-V4.1-Flash":    (0.143, 0.286, 0.143, 0.286, "DOC 同族 V4-Flash"),
    "deepseek-v4.1-flash-1017": (0.143, 0.286, 0.143, 0.286, "DOC 同族 V4-Flash"),
    "DeepSeek-V4-Flash-0731": (0.143, 0.286, 0.143, 0.286, "DOC 同族 V4-Flash"),
    "deepseek-v4-flash":      (0.143, 0.286, 0.143, 0.286, "DOC 同族 V4-Flash"),
    "DeepSeek-V3.2":          (0.286, 0.429, 0.114, 0.171, "DOC Sophnet 40%"),
    "deepseek-chat":          (0.286, 0.429, 0.114, 0.171, "DOC 共节点→V3.2"),
    "DeepSeek-V3.2-Fast":     (0.143, 0.286, 0.143, 0.286, "DOC redirect→V4-Flash"),
    "deepseek-v3.2-fast":     (0.143, 0.286, 0.143, 0.286, "DOC redirect→V4-Flash"),
    "grok-4-3":               (1.25, 2.50, 1.10, 2.20, "DOC OneRouter 88%"),
    "GLM-4.7":                (0.286, 1.143, 0.286, 1.143, "DOC 折扣未确认按官价"),
    "glm-4.7":                (0.286, 1.143, 0.286, 1.143, "DOC 同族 GLM-4.7"),
    "GLM-5":                  (0.571, 2.571, 0.286, 1.286, "DOC Sophnet 50%"),
    "glm-5.2":                (0.571, 2.571, 0.286, 1.286, "DOC 同族 GLM-5"),
    "glm-5.3":                (0.571, 2.571, 0.286, 1.286, "DOC 同族 GLM-5"),
    "glm-5.4":                (0.571, 2.571, 0.286, 1.286, "DOC 同族 GLM-5"),
    "kimi-k2.5":              (0.40, 1.90, 0.40, 1.90, "DOC OpenRouter 无折扣"),
    "Kimi-K2.5":              (0.40, 1.90, 0.40, 1.90, "DOC 同族 kimi-k2.5"),
    "Kimi-K2-0905":           (0.40, 1.90, 0.40, 1.90, "DOC alias→kimi-k2.5"),
    "kimi-k3":                (None, None, None, None, "NONE 后端无价"),
    "doubao":                 (0.086, 0.514, 0.086, 0.514, "DOC 全链路无折扣"),
    "doubao-seed-2-0-lite-260215": (0.086, 0.514, 0.086, 0.514, "DOC 全链路无折扣"),
    "hunyuan-2.0-instruct":   (0.454, 1.136, 0.318, 0.795, "DOC 70%"),
    "plamo-2.2-prime":        (0.40, 1.67, 0.40, 1.67, "DOC 全链路无折扣"),
    "qwen3":                  (0.114, 0.686, 0.0514, 0.3086, "DOC DashScope 45%"),
    "qwen_plus":              (0.114, 0.686, 0.0514, 0.3086, "DOC DashScope 45%"),
    "Qwen3.5-Plus":           (0.114, 0.686, 0.0514, 0.3086, "DOC 同族 qwen3.5-plus"),
    "qwen-plus-latest":       (0.114, 0.686, 0.0514, 0.3086, "DOC 生产不命中"),
    "qwen-plus":              (0.114, 0.686, 0.0514, 0.3086, "DOC 生产不命中"),
    "qwen-1":                 (0.114, 0.686, 0.0514, 0.3086, "DOC 生产不命中"),
    # === 同族估算（新模型，后端 doc 无）===
    "gpt-6.1-sol":            (None, None, 1.5059, 7.5206, "FAMILY≈gpt-6-sol(BILL)"),
    "gpt-6.2-sol":            (None, None, 1.5059, 7.5206, "FAMILY≈gpt-6-sol(BILL)"),
    "claude-haiku-5-5":       (1.00, 5.00, 0.55, 2.75, "FAMILY≈haiku-4.5(DOC)"),
    "claude-sonnet-5-5":      (3.00, 15.00, 1.65, 8.25, "FAMILY≈sonnet-4.6(DOC)"),
    "claude-sonnet-5":        (3.00, 15.00, 1.65, 8.25, "FAMILY≈sonnet-4.6(DOC)"),
    "glm-5.3-flash":          (0.571, 2.571, 0.286, 1.286, "FAMILY≈GLM-5(DOC)"),
    "glm-paid-1":             (0.286, 1.143, 0.286, 1.143, "FAMILY≈GLM-4.7(DOC)"),
    "qwen3.8-flash":          (0.114, 0.686, 0.0514, 0.3086, "FAMILY≈qwen3.5-plus"),
    "gemini-4-neon":          (2.00, 12.00, 1.30, 7.80, "FAMILY≈gemini-3.1-pro"),
    "doubao-seed-2-0-lite":   (0.086, 0.514, 0.086, 0.514, "FAMILY≈doubao"),
    "plamo-3.0-prime":        (0.40, 1.67, 0.40, 1.67, "FAMILY≈plamo-2.2-prime"),
    "grok-4-1-fast-non-reasoning": (1.25, 2.50, 1.10, 2.20, "FAMILY≈grok-4.3"),
    # === 无价（非 LLM token 计费 / Unknown 测试流量）===
    "babelfast":     (None, None, None, None, "NONE 自建翻译服务"),
    "deepl":         (None, None, None, None, "NONE 按字符非token"),
    "kimi+deepseek": (None, None, None, None, "NONE 混合Unknown"),
    "kimi+qwen":     (None, None, None, None, "NONE 混合Unknown"),
    "gpt-1":         (None, None, None, None, "NONE Unknown测试流量"),
    "gemini-1":      (None, None, None, None, "NONE Unknown测试流量"),
    "deepseek":      (None, None, None, None, "NONE Unknown测试流量"),
    "babel_doc":     (None, None, None, None, "NONE 非LLM"),
    "pdf_pro":       (None, None, None, None, "NONE 非LLM"),
    "comics":        (None, None, None, None, "NONE 非LLM"),
    "asr_audio":     (None, None, None, None, "NONE 非LLM"),
    "pics":          (None, None, None, None, "NONE 非LLM"),
}

Q_TOKENS = f"""
SELECT providername, actualresourceid,
       count(*) AS n_rows,
       sum(inputusage) AS in_tok,
       sum(outputusage) AS out_tok
FROM immdata.token_used_aw
WHERE {WIN} AND recordtype='capture'
GROUP BY 1, 2
"""

Q_DAY = f"""
SELECT to_date(date_add(hour,8,timestamp)) AS bj_day, count(*) AS n_rows
FROM immdata.token_used_aw
WHERE {WIN} AND recordtype='capture'
GROUP BY 1 ORDER BY 1
"""


def price_of(model):
    return P.get(model, P.get(model.lower(), (None, None, None, None, "NONE 未在价表")))


def main():
    cols, rows = query(Q_TOKENS)
    dcols, drows = query(Q_DAY)
    print("聚合行数:", len(rows), "天数:", len(drows), "首末:", drows[0], drows[-1])

    # 表2 供应商×模型 明细
    detail = []
    for prov, model, n_rows, in_tok, out_tok in rows:
        in_tok, out_tok = int(in_tok or 0), int(out_tok or 0)
        oi, oo, di, do, src = price_of(model or "")
        has = di is not None and do is not None
        c_off = None if oi is None else in_tok / 1e6 * oi + out_tok / 1e6 * oo
        c_dis = None if not has else in_tok / 1e6 * di + out_tok / 1e6 * do
        detail.append({
            "prov": prov or "(NULL)", "model": model or "(NULL)",
            "n": int(n_rows or 0), "in": in_tok, "out": out_tok,
            "oi": oi, "oo": oo, "di": di, "do": do, "src": src,
            "c_off": c_off, "c_dis": c_dis,
        })

    # 表1 分模型：跨供应商汇总
    m = defaultdict(lambda: {"n": 0, "in": 0, "out": 0, "srcs": set()})
    for d in detail:
        x = m[d["model"]]
        x["n"] += d["n"]; x["in"] += d["in"]; x["out"] += d["out"]
        x["srcs"].add(d["src"])
    model_rows = []
    for model, x in m.items():
        oi, oo, di, do, src = price_of(model)
        has = di is not None and do is not None
        c_off = None if oi is None else x["in"] / 1e6 * oi + x["out"] / 1e6 * oo
        c_dis = None if not has else x["in"] / 1e6 * di + x["out"] / 1e6 * do
        model_rows.append([
            model, x["n"], x["in"], x["out"],
            oi, oo, di, do, src,
            None if c_off is None else round(c_off, 2),
            None if c_dis is None else round(c_dis, 2),
        ])
    model_rows.sort(key=lambda r: r[2] + r[3], reverse=True)

    prov_rows = [[
        d["prov"], d["model"], d["n"], d["in"], d["out"],
        d["oi"], d["oo"], d["di"], d["do"], d["src"],
        None if d["c_off"] is None else round(d["c_off"], 2),
        None if d["c_dis"] is None else round(d["c_dis"], 2),
    ] for d in detail]
    prov_rows.sort(key=lambda r: (-(r[10] if r[10] is not None else -1), r[0]))

    total_off = sum(r[9] for r in model_rows if r[9] is not None)
    total_dis = sum(r[10] for r in model_rows if r[10] is not None)

    if DRY:
        print("=== 分模型 (前 15) ===")
        for r in model_rows[:15]:
            print(r[0], "in", r[2], "out", r[3], "折后价", r[6], r[7], r[8], "折后成本", r[10])
        print("=== 供应商×模型 (前 12) ===")
        for r in prov_rows[:12]:
            print(r[0], "|", r[1], "in", r[3], "折后成本", r[11])
        print("模型", len(model_rows), "供应商×模型", len(prov_rows))
        print("合计 官方", round(total_off, 2), "折后", round(total_dis, 2))
        return

    wb = Workbook()
    wb.remove(wb.active)

    h1 = ["真实模型(actualresourceid)", "请求行数", "Input token", "Output token",
          "官方输入价USD/1M", "官方输出价USD/1M", "折后输入价USD/1M", "折后输出价USD/1M",
          "单价来源", "官方标价估算成本USD", "折后价估算成本USD"]
    ws = wb.create_sheet("分模型")
    ws.append(h1)
    for r in model_rows:
        ws.append(r)
    ws.append(["合计", sum(r[1] for r in model_rows), sum(r[2] for r in model_rows),
               sum(r[3] for r in model_rows), "", "", "", "", "",
               round(total_off, 2), round(total_dis, 2)])
    _style(ws, h1, len(model_rows))

    h2 = ["供应商(providername)", "真实模型(actualresourceid)", "请求行数", "Input token", "Output token",
          "官方输入价USD/1M", "官方输出价USD/1M", "折后输入价USD/1M", "折后输出价USD/1M",
          "单价来源", "官方标价估算成本USD", "折后价估算成本USD"]
    ws2 = wb.create_sheet("分供应商")
    ws2.append(h2)
    for r in prov_rows:
        ws2.append(r)
    ws2.append(["合计", "", sum(r[2] for r in prov_rows), sum(r[3] for r in prov_rows),
                sum(r[4] for r in prov_rows), "", "", "", "", "",
                round(sum(r[10] for r in prov_rows if r[10] is not None), 2),
                round(sum(r[11] for r in prov_rows if r[11] is not None), 2)])
    _style(ws2, h2, len(prov_rows))

    ws3 = wb.create_sheet("口径说明")
    notes = [
        ("需求", "T164 最近90天真实模型/供应商×模型 token 成本（两套单价，账单反推价优先）"),
        ("时间窗", "北京 2026-09-12 ~ 12-10（90 北京日）；UTC timestamp [2026-09-11 16:00, 12-10 16:00)"),
        ("不完整日", "12-10 为查询当天，保留并标注；勿当完整日"),
        ("用量账本", "immdata.token_used_aw，recordtype='capture'；preauth/refund 不计；cache 全 0 折进 inputusage"),
        ("成本性质", "库内无法币金额字段，成本=用量×单价估算（P043）；官方标价/折后价两套并列，非财务结算额"),
        ("★单价来源①", "账单反推价 BILL = UCloud 订单明细实付USD ÷ 用量 ×1e6（T105/T106/T110 口径，之前对账单就是这么算的）"),
        ("账单反推价取值", "gpt-6-luna 0.0756/0.3765、gpt-6-sol 1.5059/7.5206、terra 1.6483/9.7984、gpt-5-mini 0.2299/1.465、gpt-5.4 1.5168/9.0286、kimi-k2.6 0.8341/3.4115 (USD/1M)"),
        ("★qwen价弃用", "qwen3.5-plus 账单反推价 input 0.7511 > output 0.4198 反常（T139：账单 output 被 72× 多计），弃用 → 改后端 DashScope 45% 0.0514/0.3086"),
        ("★跨供应商价", "账单反推价来自 UCloud 账单；同一真实模型在其他供应商（OneRouter/Google 等）沿用同一价作参考，因无各供应商账单。表2 拆行是为看用量分布，价按模型统一，非逐供应商实测价"),
        ("★gpt-5.6-luna", "9月账单 output 多计 230×(T110)，反推价 0.9179 不可用 → 改取 8月 0.1603/0.9604（T105）"),
        ("单价来源②", "后端 H:\\imt-api\\docs\\routable-models-pricing.md 官价 + 已确认链路折后价（DOC），按真实模型名"),
        ("单价来源③", "同族估算 FAMILY：新模型按同族价（gpt-6.1/6.2-sol≈6-sol、haiku-5-5≈4.5、glm-5.x≈GLM-5 等），逐行标注"),
        ("tmp表单价核对", "官方价16/16对；折后价12对/3处口径差异(GLM-4.7折扣未确认、grok多算5%手续费、kimi多算11%手续费)/1处漏填(doubao)。本表不用 tmp 桶价"),
        ("无价模型", "babelfast/deepl/babel_doc/pdf_pro/comics/asr_audio/pics 非LLM token计费；kimi+qwen 等 Unknown 测试流量 → 单价/成本留空"),
        ("表结构", "表1 分模型：一行一个真实模型，跨供应商汇总；表2 分供应商：供应商×模型交叉明细，一行=供应商+模型"),
        ("一致性", "两表由同一份 (供应商×模型) 聚合派生；表1=表2按模型再汇总（P044 同源）"),
        ("天数", f"窗口内 capture 有数北京日 {len(drows)} 天；末日 {drows[-1][0]}（不完整）"),
    ]
    ws3.append(["项", "说明"])
    for k, v in notes:
        ws3.append([k, v])
    for c in ws3[1]:
        c.font = Font(bold=True); c.alignment = Alignment(horizontal="center")
    ws3.column_dimensions["A"].width = 18
    ws3.column_dimensions["B"].width = 110
    for row in ws3.iter_rows(min_row=2):
        row[1].alignment = Alignment(wrap_text=True, vertical="top")

    out = Path(__file__).resolve().parents[1] / "output" / "model_cost_by_real_model_90d_20261210.xlsx"
    out.parent.mkdir(exist_ok=True)
    wb.save(out)
    print("SAVED", out)
    print("合计 官方USD", round(total_off, 2), "折后USD", round(total_dis, 2))
    print("模型", len(model_rows), "供应商×模型", len(prov_rows))


def _style(ws, header, nrows):
    for c in ws[1]:
        c.font = Font(bold=True); c.alignment = Alignment(horizontal="center")
    for c in ws[ws.max_row]:
        c.font = Font(bold=True)
    for i in range(1, len(header) + 1):
        ws.column_dimensions[ws.cell(row=1, column=i).column_letter].width = \
            min(max([len(str(header[i - 1]))] + [len(str(ws.cell(row=r, column=i).value or "")) for r in range(2, min(nrows + 2, 30))] + [10]) + 2, 34)


if __name__ == "__main__":
    main()
