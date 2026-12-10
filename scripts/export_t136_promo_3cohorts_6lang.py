# -*- coding: utf-8 -*-
"""T136: 六国促销三类用户（高频免费 / 月费 / 年费到期，排除双十一已购）→ Excel。

口径见 sql/reports/query_promo_3cohorts_6lang_20261123.sql 头部注释。
运行：WF_TASK=T136 python scripts/export_t136_promo_3cohorts_6lang.py
输出列：userid, 邮箱, 母语, 近30天翻译次数, 到期时间, 会员类型。
"""
from __future__ import annotations

import sys
from collections import Counter
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))
from scripts.db import query  # noqa: E402
from openpyxl import Workbook  # noqa: E402
from openpyxl.styles import Font  # noqa: E402

try:
    from scripts import wf

    wf.require("T136", "sampled")
except Exception as e:
    print("WF-GATE:", e)
    sys.exit(1)

SQL_PATH = ROOT / "sql" / "reports" / "query_promo_3cohorts_6lang_20261123.sql"
OUT = ROOT / "output" / "promo_3cohorts_6lang_20261123_v3.xlsx"

SHEETS = {
    "高频免费用户": [
        ("userid", "userid"),
        ("email", "邮箱"),
        ("native_language", "母语"),
        ("translate_cnt_30d", "近30天翻译次数"),
        ("expire_time", "到期时间"),
        ("member_type", "会员类型"),
    ],
    "月费用户": [
        ("userid", "userid"),
        ("email", "邮箱"),
        ("native_language", "母语"),
        ("translate_cnt_30d", "近30天翻译次数"),
        ("expire_time", "到期时间"),
        ("member_type", "会员类型"),
    ],
    "年费到期用户": [
        ("userid", "userid"),
        ("email", "邮箱"),
        ("native_language", "母语"),
        ("translate_cnt_30d", "近30天翻译次数"),
        ("expire_time", "到期时间"),
        ("member_type", "会员类型"),
    ],
}


def main() -> None:
    cols, rows = query(SQL_PATH.read_text(encoding="utf-8"))
    print("cols", cols, "rows", len(rows), flush=True)
    idx = {c: i for i, c in enumerate(cols)}
    by = {k: [] for k in SHEETS}
    for r in rows:
        if r[idx["cohort_label"]] in by:
            by[r[idx["cohort_label"]]].append(r)

    wb = Workbook()
    wb.remove(wb.active)
    sm = wb.create_sheet("汇总", 0)
    sm.append(["人群", "人数", "有邮箱人数", "备注"])
    for cell in sm[1]:
        cell.font = Font(bold=True)
    sm.append([
        "口径", "", "",
        "母语 ja/ko/en/fr/de/es；排除北京日11/2-11/15全站付费单用户；"
        "月费+年费到期<=2026-11-25（无下限，含历史到期）；免费=近30天翻译过至少1次的全部免费用户（不限前10%，与付费名单互斥）；"
        "翻译频次锚点2026-11-23 14:00",
    ])
    for name, fields in SHEETS.items():
        data = by[name]
        ne = sum(1 for r in data if r[idx["email"]] not in (None, ""))
        note = ""
        if name == "高频免费用户" and data:
            lang_cnt = Counter(r[idx["native_language"]] for r in data)
            note = "各国人数 " + " / ".join(f"{k} {v}" for k, v in sorted(lang_cnt.items()))
        elif name == "月费用户" and data:
            note = "到期 " + str(min(r[idx["expire_time"]] for r in data))[:19] + " ~ " + str(max(r[idx["expire_time"]] for r in data))[:19]
        elif name == "年费到期用户" and data:
            note = "到期 " + str(min(r[idx["expire_time"]] for r in data))[:19] + " ~ " + str(max(r[idx["expire_time"]] for r in data))[:19]
        sm.append([name, len(data), ne, note])
        print(f"sheet {name}: {len(data)} (email:{ne})", flush=True)
        ws = wb.create_sheet(name)
        ws.append([h for _, h in fields])
        for cell in ws[1]:
            cell.font = Font(bold=True)
        for r in data:
            ws.append([r[idx[k]] for k, _ in fields])

    OUT.parent.mkdir(exist_ok=True)
    wb.save(OUT)
    print("wrote", OUT, flush=True)


if __name__ == "__main__":
    main()
