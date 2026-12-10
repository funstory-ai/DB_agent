"""T133: 双十一期间(11/2-11/15)全站总营收 + 繁中地区 + 打折边界 -> Excel。只读。需 WF_TASK=T133。

修订说明(2026-11-23): 初版误把"总营收"做成双十一券口径(¥79.6万)。用户澄清"总营收"
= 全站全量付费营收(与其看板 SQL 同口径)，"双十一"仅限定时间窗 11/2-11/15，
"打折力度作为边界"= 在总营收里用券号切出打折/非打折单。本版按此定稿。
"""
import os
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from scripts.db import query
from openpyxl import Workbook
from openpyxl.styles import Font, Alignment

try:
    from scripts import wf
    wf.require("T133", "sampled")
except Exception as e:
    print("WF-GATE:", e)
    sys.exit(1)

XR = "SELECT currency, exchangerate AS rate FROM immdata.exchangerates"
D11 = "p.couponname='2026 Double 11 Mega Sale'"
PAID = """
  SELECT userid, upper(coalesce(currency,'CNY')) AS cur, amountpaid, couponname,
         date_add(hour,8,createtime) AS bj_ts, createtime AS utc_ts
  FROM immdata.imt_subscriptiongoodsorder
  WHERE COALESCE(isdeleted,0)=0 AND orderstatus='finished' AND COALESCE(amountpaid,0)>0
"""
NATIVE = """
  SELECT CAST(userid AS BIGINT) AS userid, native_language
  FROM (
    SELECT userid, native_language,
           ROW_NUMBER() OVER (PARTITION BY userid ORDER BY SUM(COALESCE(cnt,0)) DESC, native_language) AS rn
    FROM immdata.imm_device_native_language
    WHERE userid IS NOT NULL AND CAST(userid AS STRING)<>'' AND native_language IS NOT NULL AND native_language<>''
    GROUP BY userid, native_language
  ) t WHERE rn=1
"""
CTE = f"WITH p AS ({PAID}), native AS ({NATIVE}), xr AS ({XR})"
WIN = "p.bj_ts>='2026-11-02' AND p.bj_ts<'2026-11-16'"
AMT = "amountpaid/100.0*coalesce(x.rate,0)"

QUERIES = {
    "01_总览": f"""
{CTE}
SELECT count(*) 订单数, count(DISTINCT p.userid) 付费人数,
       round(sum({AMT}),2) 总营收CNY,
       round(sum(CASE WHEN p.cur IN ('TWD','HKD','MOP') THEN {AMT} ELSE 0 END),2) 繁中货币口径CNY,
       round(sum(CASE WHEN lower(n.native_language)='zh-tw' THEN {AMT} ELSE 0 END),2) 繁中母语口径CNY,
       round(sum(CASE WHEN {D11} THEN {AMT} ELSE 0 END),2) 双十一券营收CNY,
       round(sum(CASE WHEN {D11} THEN 0 ELSE {AMT} END),2) 非券营收CNY
FROM p LEFT JOIN native n ON n.userid=p.userid LEFT JOIN xr x ON x.currency=p.cur
WHERE {WIN}
""",
    "02_逐日营收": f"""
{CTE}
SELECT to_char(p.bj_ts,'YYYY-MM-DD') 北京日, count(*) 订单数,
       round(sum({AMT}),2) 总营收CNY,
       round(sum(CASE WHEN {D11} THEN {AMT} ELSE 0 END),2) 双十一券营收CNY,
       round(sum(CASE WHEN {D11} THEN 0 ELSE {AMT} END),2) 非券营收CNY
FROM p LEFT JOIN xr x ON x.currency=p.cur
WHERE {WIN}
GROUP BY 北京日 ORDER BY 北京日
""",
    "03_时区对照": f"""
{CTE}
SELECT '北京日 11/2-11/15' 口径, count(*) 订单数, round(sum({AMT}),2) 总营收CNY
FROM p LEFT JOIN xr x ON x.currency=p.cur WHERE {WIN}
UNION ALL
SELECT 'UTC日 11/2-11/15', count(*), round(sum({AMT}),2)
FROM p LEFT JOIN xr x ON x.currency=p.cur
WHERE p.utc_ts>='2026-11-02' AND p.utc_ts<'2026-11-16'
""",
    "04_繁中_货币口径": f"""
{CTE}
SELECT CASE WHEN p.cur IN ('TWD','HKD','MOP') THEN '繁中(TWD/HKD/MOP)' ELSE '其它' END 口径,
       CASE WHEN {D11} THEN '双十一券' ELSE '非券' END 打折边界,
       count(*) 订单数, count(DISTINCT p.userid) 付费人数, round(sum({AMT}),2) 营收CNY
FROM p LEFT JOIN xr x ON x.currency=p.cur
WHERE {WIN}
GROUP BY 口径, 打折边界 ORDER BY 口径, 打折边界
""",
    "05_繁中_母语口径": f"""
{CTE}
SELECT CASE WHEN lower(n.native_language)='zh-tw' THEN '繁中母语(zh-TW)' ELSE '其它' END 口径,
       CASE WHEN {D11} THEN '双十一券' ELSE '非券' END 打折边界,
       count(*) 订单数, count(DISTINCT p.userid) 付费人数, round(sum({AMT}),2) 营收CNY
FROM p LEFT JOIN native n ON n.userid=p.userid LEFT JOIN xr x ON x.currency=p.cur
WHERE {WIN}
GROUP BY 口径, 打折边界 ORDER BY 口径, 打折边界
""",
    "06_两口径交集": f"""
{CTE}
SELECT CASE WHEN p.cur IN ('TWD','HKD','MOP') AND lower(n.native_language)='zh-tw' THEN 'both(货币+母语均繁中)'
            WHEN p.cur IN ('TWD','HKD','MOP') THEN 'cur_only(仅货币繁中)'
            WHEN lower(n.native_language)='zh-tw' THEN 'native_only(仅母语繁中)'
            ELSE 'neither' END 归属,
       count(*) 订单数, round(sum({AMT}),2) 营收CNY
FROM p LEFT JOIN native n ON n.userid=p.userid LEFT JOIN xr x ON x.currency=p.cur
WHERE {WIN}
GROUP BY 归属 ORDER BY 归属
""",
    "07_打折边界_四象限": f"""
{CTE}
SELECT CASE WHEN p.cur IN ('TWD','HKD','MOP') THEN '繁中货币' ELSE '其它货币' END 币种归属,
       CASE WHEN {D11} THEN '双十一券(打折)' ELSE '非券' END 打折边界,
       count(*) 订单数, round(sum({AMT}),2) 营收CNY
FROM p LEFT JOIN xr x ON x.currency=p.cur
WHERE {WIN}
GROUP BY 币种归属, 打折边界 ORDER BY 币种归属, 打折边界
""",
    "08_币种拆分_TWD": f"""
{CTE}
SELECT p.cur 币种,
       count(*) 订单数, count(DISTINCT p.userid) 付费人数,
       max(x.rate) 汇率,
       round(sum({AMT}),2) 营收CNY,
       round(sum(CASE WHEN {D11} THEN {AMT} ELSE 0 END),2) 双十一券CNY,
       round(sum(CASE WHEN {D11} THEN 0 ELSE {AMT} END),2) 非券CNY
FROM p LEFT JOIN xr x ON x.currency=p.cur
WHERE {WIN}
GROUP BY p.cur HAVING sum({AMT})>0
ORDER BY 营收CNY DESC
""",
}

def main():
    wb = Workbook()
    wb.remove(wb.active)
    for sheet, sql in QUERIES.items():
        cols, rows = query(sql)
        ws = wb.create_sheet(sheet[:31])
        ws.append(cols)
        for r in rows:
            ws.append(list(r))
        for c in ws[1]:
            c.font = Font(bold=True)
            c.alignment = Alignment(horizontal="center")
        for i, c in enumerate(ws[1], 1):
            width = max([len(str(c.value))] + [len(str(row[i-1])) for row in rows if i-1 < len(row)] + [8])
            ws.column_dimensions[c.column_letter].width = min(width + 2, 34)
        print(f"[{sheet}] {len(rows)} rows")
    out = Path(__file__).resolve().parents[1] / "output" / "double11_revenue_zhhant_20261123.xlsx"
    out.parent.mkdir(exist_ok=True)
    wb.save(out)
    print("SAVED", out)

if __name__ == "__main__":
    main()
