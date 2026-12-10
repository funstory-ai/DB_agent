"""T163: 最近 90 天（北京 9/12–12/10）各模型 / 各供应商 token 消耗估算成本 + 两套单价。
只读。默认需 WF_TASK=T163 且 stage>=sampled；加 --dry 跳过门禁仅打印聚合供抽样。

口径见 docs/tasks/query_model_token_cost_90d_20261210.md。
- 用量 immdata.token_used_aw，recordtype='capture'，UTC timestamp [09-11 16:00, 12-10 16:00)
- 单价 immdata.tmp_model_price，按 resourcename 桶对齐（16 桶），官方标价 + 折后价两套
- 成本 = in/1e6*in价 + out/1e6*out价；无价桶成本留空
- 12-10 为查询当天不完整日，按要求保留并标注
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
        wf.require("T163", "sampled")
    except Exception as e:
        print("WF-GATE:", e)
        sys.exit(1)

WIN = "timestamp >= '2026-09-11 16:00:00' AND timestamp < '2026-12-10 16:00:00'"

# 一次查询：供应商 × 真实模型 × 价格桶；分模型、分供应商两张表都从这一份结果聚合（P044 同源）
Q_TOKENS = f"""
SELECT providername, actualresourceid, resourcename,
       count(*) AS n_rows,
       sum(inputusage) AS in_tok,
       sum(outputusage) AS out_tok
FROM immdata.token_used_aw
WHERE {WIN} AND recordtype='capture'
GROUP BY 1,2,3
"""

Q_PRICE = """
SELECT resourcename, model_name, model_tier,
       official_input_price_per_1m, official_output_price_per_1m,
       input_price_per_1m, output_price_per_1m, discount_note, price_note
FROM immdata.tmp_model_price
"""

Q_DAY = f"""
SELECT to_date(date_add(hour,8,timestamp)) AS bj_day,
       count(*) AS n_rows, sum(inputusage) AS in_tok, sum(outputusage) AS out_tok
FROM immdata.token_used_aw
WHERE {WIN} AND recordtype='capture'
GROUP BY 1 ORDER BY 1
"""


def f(v):
    return None if v is None else float(v)


def main():
    pcols, prows = query(Q_PRICE)
    price = {}
    for r in prows:
        price[r[0]] = {
            "model_name": r[1], "tier": r[2],
            "o_in": f(r[3]), "o_out": f(r[4]),
            "d_in": f(r[5]), "d_out": f(r[6]),
            "disc": r[7] or "", "note": r[8] or "",
        }

    tcols, trows = query(Q_TOKENS)
    dcols, drows = query(Q_DAY)

    # 逐 (provider, model, bucket) 行算成本与单价标记
    detail = []
    for prov, model, bucket, n_rows, in_tok, out_tok in trows:
        in_tok, out_tok = int(in_tok or 0), int(out_tok or 0)
        p = price.get(bucket)
        has_price = bool(p) and not (
            (p["d_in"] in (0, None)) and (p["d_out"] in (0, None))
        )
        if has_price:
            if (model or "").lower() == (p["model_name"] or "").lower():
                mark = "精确"
            else:
                mark = "桶代理"
            c_off = in_tok / 1e6 * (p["o_in"] or 0) + out_tok / 1e6 * (p["o_out"] or 0)
            c_dis = in_tok / 1e6 * (p["d_in"] or 0) + out_tok / 1e6 * (p["d_out"] or 0)
            o_in, o_out, d_in, d_out = p["o_in"], p["o_out"], p["d_in"], p["d_out"]
        else:
            mark = "无单价"
            c_off = c_dis = None
            o_in = o_out = d_in = d_out = None
        detail.append({
            "prov": prov or "(NULL)", "model": model or "(NULL)", "bucket": bucket or "(NULL)",
            "n": int(n_rows or 0), "in": in_tok, "out": out_tok,
            "mark": mark, "o_in": o_in, "o_out": o_out, "d_in": d_in, "d_out": d_out,
            "c_off": c_off, "c_dis": c_dis,
        })

    # ---------- Sheet1 分模型 ----------
    m = defaultdict(lambda: {"prov": set(), "n": 0, "in": 0, "out": 0, "marks": set()})
    for d in detail:
        k = d["model"]
        m[k]["prov"].add(d["prov"]); m[k]["n"] += d["n"]
        m[k]["in"] += d["in"]; m[k]["out"] += d["out"]
        m[k]["marks"].add(d["mark"])
        if "bucket" not in m[k]:
            m[k]["bucket"] = d["bucket"]
            m[k]["pname"] = price.get(d["bucket"], {}).get("model_name", "")
            m[k]["o_in"] = d["o_in"]; m[k]["o_out"] = d["o_out"]
            m[k]["d_in"] = d["d_in"]; m[k]["d_out"] = d["d_out"]

    model_rows = []
    for k, v in m.items():
        mark = ("精确" if v["marks"] == {"精确"} else
                "无单价" if v["marks"] == {"无单价"} else
                "混合(含无单价)" if "无单价" in v["marks"] else "桶代理")
        if "无单价" in v["marks"]:
            c_off = c_dis = None
        else:
            c_off = v["in"] / 1e6 * (v["o_in"] or 0) + v["out"] / 1e6 * (v["o_out"] or 0)
            c_dis = v["in"] / 1e6 * (v["d_in"] or 0) + v["out"] / 1e6 * (v["d_out"] or 0)
        model_rows.append([
            k, v["bucket"], v["pname"], len(v["prov"]), v["n"], v["in"], v["out"],
            v["o_in"], v["o_out"], v["d_in"], v["d_out"], mark,
            None if c_off is None else round(c_off, 2),
            None if c_dis is None else round(c_dis, 2),
        ])
    model_rows.sort(key=lambda r: (r[6] or 0) + (r[5] or 0), reverse=True)

    # ---------- Sheet2 分供应商 ----------
    g = defaultdict(lambda: {"models": set(), "n": 0, "in": 0, "out": 0,
                             "pin": 0, "pout": 0, "c_off": 0.0, "c_dis": 0.0})
    for d in detail:
        x = g[d["prov"]]
        x["models"].add(d["model"]); x["n"] += d["n"]
        x["in"] += d["in"]; x["out"] += d["out"]
        if d["mark"] != "无单价":
            x["pin"] += d["in"]; x["pout"] += d["out"]
            x["c_off"] += d["c_off"]; x["c_dis"] += d["c_dis"]
    prov_rows = []
    for k, v in g.items():
        tok = v["pin"] + v["pout"]
        off_price = v["c_off"] / (tok / 1e6) if tok else None   # 加权混算单价 USD/1M（有价部分）
        dis_price = v["c_dis"] / (tok / 1e6) if tok else None
        prov_rows.append([
            k, len(v["models"]), v["n"], v["in"], v["out"], v["pin"], v["pout"],
            None if off_price is None else round(off_price, 4),
            None if dis_price is None else round(dis_price, 4),
            round(v["c_off"], 2), round(v["c_dis"], 2),
            "" if (v["in"] + v["out"]) == tok else "含无单价token(未计价)",
        ])
    prov_rows.sort(key=lambda r: (r[10] or 0), reverse=True)

    # ---------- 合计 ----------
    total_off = sum(r[12] for r in model_rows if r[12] is not None)
    total_dis = sum(r[13] for r in model_rows if r[13] is not None)

    if DRY:
        print("== 分模型（前 12）==")
        for r in model_rows[:12]:
            print(r[0], r[1], r[11], "in", r[5], "out", r[6], "折后成本", r[13])
        print("== 分供应商 ==")
        for r in prov_rows:
            print(r[0], "模型", r[1], "in", r[3], "out", r[4], "折后单价", r[8], "折后成本", r[10])
        print("行数: 模型", len(model_rows), "供应商", len(prov_rows), "天数", len(drows))
        print("合计 官方", round(total_off, 2), "折后", round(total_dis, 2))
        print("按日首末:", drows[0], drows[-1])
        return

    wb = Workbook()
    wb.remove(wb.active)

    h1 = ["真实模型(actualresourceid)", "价格桶(resourcename)", "价表模型名", "供应商数", "请求行数",
          "Input token", "Output token", "官方输入价USD/1M", "官方输出价USD/1M",
          "折后输入价USD/1M", "折后输出价USD/1M", "单价标记",
          "官方标价估算成本USD", "折后价估算成本USD"]
    ws = wb.create_sheet("分模型")
    ws.append(h1)
    for r in model_rows:
        ws.append(r)
    ws.append(["合计", "", "", "", sum(r[4] for r in model_rows), sum(r[5] for r in model_rows),
               sum(r[6] for r in model_rows), "", "", "", "", "",
               round(total_off, 2), round(total_dis, 2)])
    for c in ws[1]:
        c.font = Font(bold=True); c.alignment = Alignment(horizontal="center")
    for c in ws[ws.max_row]:
        c.font = Font(bold=True)
    for i in range(1, len(h1) + 1):
        ws.column_dimensions[ws.cell(row=1, column=i).column_letter].width = \
            min(max([len(str(h1[i - 1]))] + [len(str(r[i - 1])) for r in model_rows] + [10]) + 2, 30)

    h2 = ["供应商(providername)", "模型数", "请求行数", "Input token", "Output token",
          "有价Input token", "有价Output token", "官方加权单价USD/1M", "折后加权单价USD/1M",
          "官方标价估算成本USD", "折后价估算成本USD", "备注"]
    ws2 = wb.create_sheet("分供应商")
    ws2.append(h2)
    for r in prov_rows:
        ws2.append(r)
    ws2.append(["合计", "", sum(r[2] for r in prov_rows), sum(r[3] for r in prov_rows),
                sum(r[4] for r in prov_rows), sum(r[5] for r in prov_rows), sum(r[6] for r in prov_rows),
                "", "", round(sum(r[9] for r in prov_rows), 2), round(sum(r[10] for r in prov_rows), 2), ""])
    for c in ws2[1]:
        c.font = Font(bold=True); c.alignment = Alignment(horizontal="center")
    for c in ws2[ws2.max_row]:
        c.font = Font(bold=True)
    for i in range(1, len(h2) + 1):
        ws2.column_dimensions[ws2.cell(row=1, column=i).column_letter].width = \
            min(max([len(str(h2[i - 1]))] + [len(str(r[i - 1])) for r in prov_rows] + [10]) + 2, 32)

    ws3 = wb.create_sheet("口径说明")
    notes = [
        ("需求", "T163 最近90天各模型/各供应商 token 消耗估算成本（含两套单价）"),
        ("时间窗", "北京 2026-09-12 ~ 12-10（90 个北京日）；UTC timestamp [2026-09-11 16:00, 12-10 16:00)"),
        ("不完整日", "12-10 为查询当天，capture 仅约 156 万行（12-09 约 738 万行），按要求保留；解读时勿当完整日"),
        ("用量账本", "immdata.token_used_aw，recordtype='capture'；preauth/refund 不计；cachedinputusage 全 0 已折进 inputusage"),
        ("成本性质", "库内无法币金额字段，成本=用量×单价的估算（P043）；官方标价与折后价两套并列，非财务实际结算额"),
        ("单价来源", "immdata.tmp_model_price 按 resourcename 桶对齐（16 桶），每桶一行价；两套：官方标价 + 折后价"),
        ("单价标记", "精确=实际模型名与价表 model_name 一致；桶代理=同桶不同模型借桶价；无单价=桶无价或价 0，成本留空"),
        ("已知偏差", "openai 桶价代表 gpt-5-mini(0.15/1.2)，桶内 gpt-6-luna/gpt-5.6-luna 实际结算价不同（T071：gpt-6 约 0.08/0.40）"),
        ("无单价桶", "auto(babelfast)、deepl、babel_doc、pdf_pro、comics、asr_audio、pics、doubao(价0待补) —— 用量计入 token，成本留空"),
        ("分供应商单价", "加权混算单价 = 有价部分估算成本 ÷ (有价 token/1e6)，官方/折后各一列；无单价 token 不进分母"),
        ("一致性", "分模型与分供应商两表均由同一份 (供应商×模型×桶) 聚合结果派生；合计列来自分模型逐行相加"),
        ("天数", f"窗口内 capture 有数北京日 {len(drows)} 天；首日 {drows[0][0]}、末日 {drows[-1][0]}（末日不完整）"),
    ]
    ws3.append(["项", "说明"])
    for k, v in notes:
        ws3.append([k, v])
    for c in ws3[1]:
        c.font = Font(bold=True); c.alignment = Alignment(horizontal="center")
    ws3.column_dimensions["A"].width = 16
    ws3.column_dimensions["B"].width = 110
    for row in ws3.iter_rows(min_row=2):
        row[1].alignment = Alignment(wrap_text=True, vertical="top")

    out = Path(__file__).resolve().parents[1] / "output" / "model_token_cost_90d_20261210.xlsx"
    out.parent.mkdir(exist_ok=True)
    wb.save(out)
    print("SAVED", out)
    print("合计 官方USD", round(total_off, 2), "折后USD", round(total_dis, 2))
    print("模型", len(model_rows), "供应商", len(prov_rows))


if __name__ == "__main__":
    main()
