-- T159 繁体中文新装/激活下降：第三方结论口径复核（只读，北京日）
-- 目的：复核另一 AI 的结论（zh-TW+zh-HK 母语口径，9–10 平台、11 台阶；旧版本块退潮；当前版本平）
--       与 T158（仅 zh-TW 母语）对齐差异，定位分歧来源：人群 / 版本分段 / 去重规则。
-- 口径：周界 = 北京时间周一 00:00，UTC = 前一日 16:00（P017 常量边界）；
--       新装 = init_page_daily + is_new_user_today='1' 的设备（P034）；
--       激活 = 同日同 device 有 translate_page + is_new_user_today='1'；
--       版本段：vcode = major*100+minor，old = vcode<133（<1.33），cur = >=133；
--       设备级去重：同一设备一周内多版本时取 init 事件的最高 vcode（避免同设备被两个版本重复计）。

-- ============================================================
-- Q1 月度（母语画像，看板表）：zh-TW / zh-HK / 合计
-- 实测：8 月 88,669/41,000；9 月 84,712/42,727；10 月 81,262/41,768；
--       11 月 1–29 日 63,990/32,407（整月 66,013/33,381）
-- ============================================================
SELECT date_trunc('month', dt) AS m,
  SUM(CASE WHEN native_language='zh-TW' THEN new_install ELSE 0 END) AS tw_ins,
  SUM(CASE WHEN native_language='zh-TW' THEN new_activation ELSE 0 END) AS tw_act,
  SUM(CASE WHEN native_language='zh-HK' THEN new_install ELSE 0 END) AS hk_ins,
  SUM(CASE WHEN native_language='zh-HK' THEN new_activation ELSE 0 END) AS hk_act
FROM immdata.ads_language_daily_overview
WHERE dt >= DATE '2026-07-01' AND dt < DATE '2026-12-01'
GROUP BY m ORDER BY m;

-- 11 月截 29 日（与对方口径一致）
SELECT SUM(CASE WHEN native_language IN ('zh-TW','zh-HK') THEN new_install ELSE 0 END) AS ins,
       SUM(CASE WHEN native_language IN ('zh-TW','zh-HK') THEN new_activation ELSE 0 END) AS act
FROM immdata.ads_language_daily_overview
WHERE dt >= DATE '2026-11-01' AND dt <= DATE '2026-11-29';

-- ============================================================
-- Q2 周（母语 zh-TW+zh-HK 合计）：实测 6/1 11,798、9/7 10,221、10/12 9,417、11/23 7,359（激活）
-- ============================================================
SELECT DATE_ADD(DAY, -(DAYOFWEEK(dt)+5)%7, dt) AS wk_mon,  -- 周界已验证易偏，实际按 dt 明细在 Python 分组
       dt, new_install, new_activation
FROM immdata.ads_language_daily_overview
WHERE dt >= DATE '2026-05-25' AND dt < DATE '2026-12-01'
  AND native_language IN ('zh-TW','zh-HK')
ORDER BY dt;

-- ============================================================
-- Q3 界面语口径：浏览器 × 版本段（设备级去重）
-- 替换 lo/hi：[9/7] 2026-09-06 16:00 ~ 09-13 16:00；[10/12] 10-11 16:00 ~ 10-18 16:00；[11/23] 11-22 16:00 ~ 11-29 16:00
-- 实测 Chrome：old 9,432 → 6,305 → 2,727；cur 9,867 → 12,731 → 9,942
-- ============================================================
WITH raw AS (
  SELECT device_id, browser_name, version, event_name,
    try_to_int32(split_part(version,'.',1))*100 + COALESCE(try_to_int32(split_part(version,'.',2)),0) AS vcode
  FROM immdata.user_behaviour
  WHERE created_ts >= '2026-11-22 16:00:00' AND created_ts < '2026-11-29 16:00:00'   -- ← 换周
    AND event_name IN ('init_page_daily','translate_page')
    AND is_new_user_today='1'
    AND interface_language IN ('zh-TW','zh-HK')
), d AS (
  SELECT device_id, browser_name,
    MAX(CASE WHEN event_name='init_page_daily' THEN vcode END) AS vinit,
    MAX(CASE WHEN event_name='init_page_daily' THEN 1 ELSE 0 END) AS inst,
    MAX(CASE WHEN event_name='translate_page' THEN 1 ELSE 0 END) AS act
  FROM raw GROUP BY device_id, browser_name
)
SELECT browser_name,
  CASE WHEN vinit < 133 THEN 'old(<1.33)' ELSE 'cur(>=1.33)' END AS seg,
  SUM(inst) AS new_install, SUM(act) AS activation,
  ROUND(SUM(act)*100.0/NULLIF(SUM(inst),0),1) AS rate_pct
FROM d WHERE inst=1
GROUP BY browser_name, seg
ORDER BY new_install DESC;

-- ============================================================
-- Q4 母语拆开 zh-TW vs zh-HK（定位"平"是人群造成的还是真实）
-- 实测：zh-TW cur 7,545 → 7,010 → 5,153（−32%）；zh-HK cur 852 → 3,756 → 3,083（激活率 14.6%）
-- ============================================================
WITH raw AS (
  SELECT b.device_id, l.lang, b.event_name,
    try_to_int32(split_part(b.version,'.',1))*100 + COALESCE(try_to_int32(split_part(b.version,'.',2)),0) AS vcode
  FROM immdata.user_behaviour b
  JOIN (SELECT device_id, LOWER(native_language) lang FROM immdata.imm_device_native_language
        WHERE LOWER(native_language) IN ('zh-tw','zh-hk')) l
    ON b.device_id = l.device_id
  WHERE b.created_ts >= '2026-11-22 16:00:00' AND b.created_ts < '2026-11-29 16:00:00'   -- ← 换周
    AND b.event_name IN ('init_page_daily','translate_page')
    AND b.is_new_user_today='1' AND b.browser_name='Chrome'
), d AS (
  SELECT device_id, lang,
    MAX(CASE WHEN event_name='init_page_daily' THEN vcode END) AS vinit,
    MAX(CASE WHEN event_name='init_page_daily' THEN 1 ELSE 0 END) AS inst,
    MAX(CASE WHEN event_name='translate_page' THEN 1 ELSE 0 END) AS act
  FROM raw GROUP BY device_id, lang
)
SELECT lang,
  CASE WHEN vinit < 133 THEN 'old(<1.33)' ELSE 'cur(>=1.33)' END AS seg,
  SUM(inst) AS new_install, SUM(act) AS activation,
  ROUND(SUM(act)*100.0/NULLIF(SUM(inst),0),1) AS rate_pct
FROM d WHERE inst=1
GROUP BY lang, seg ORDER BY lang, seg;

-- ============================================================
-- Q5 全站 Chrome 版本段（验证对方"全站旧版本退潮、当前版本涨"）
-- 实测：old 356,326 → 217,194（−39.0%）；cur 117,656 → 162,928（+38.5%）
-- ============================================================
WITH raw AS (
  SELECT device_id, event_name,
    try_to_int32(split_part(version,'.',1))*100 + COALESCE(try_to_int32(split_part(version,'.',2)),0) AS vcode
  FROM immdata.user_behaviour
  WHERE created_ts >= '2026-11-22 16:00:00' AND created_ts < '2026-11-29 16:00:00'   -- ← 换周
    AND event_name IN ('init_page_daily','translate_page')
    AND is_new_user_today='1' AND browser_name='Chrome'
), d AS (
  SELECT device_id,
    MAX(CASE WHEN event_name='init_page_daily' THEN vcode END) AS vinit,
    MAX(CASE WHEN event_name='init_page_daily' THEN 1 ELSE 0 END) AS inst,
    MAX(CASE WHEN event_name='translate_page' THEN 1 ELSE 0 END) AS act
  FROM raw GROUP BY device_id
)
SELECT CASE WHEN vinit < 133 THEN 'old(<1.33)'
            WHEN vinit >= 133 THEN 'cur(>=1.33)' ELSE 'unknown' END AS seg,
  SUM(inst) AS new_install, SUM(act) AS activation
FROM d WHERE inst=1 GROUP BY seg;

-- ============================================================
-- Q6 语言表唯一性（排一设备多语言导致重复计）
-- 实测 2,701,686 台、多语言 0
-- ============================================================
SELECT COUNT(*) AS devices, SUM(CASE WHEN n>1 THEN 1 ELSE 0 END) AS multi FROM (
  SELECT device_id, COUNT(DISTINCT LOWER(native_language)) AS n
  FROM immdata.imm_device_native_language
  WHERE LOWER(native_language) IN ('zh-tw','zh-hk')
  GROUP BY device_id
) t;
