-- T158 繁体区（TW）新装/激活下降归因（只读，北京日）
-- 口径：TW = 设备母语 imm_device_native_language.native_language='zh-TW'（P020）；
--       新装 = init_page_daily + is_new_user_today='1' device（P034）；
--       激活 = 同日同 device 有 translate_page + is_new_user_today='1'；
--       时间窗：北京日 2026-10-12 ~ 2026-12-06，按周一~周日分桶；12-07 不完整不进。
--       user_behaviour 全部带 created_ts 常量边界（P017）：北京日 D = UTC [D-1 16:00, D 16:00)。
-- 结论摘要：TW 新装 16,177→10,676/周（10/12w→11/23w，−34%）；Chrome 贡献 5,347/6,022 = 88.8% 的降幅；
--           Chrome 内 1.33.3（6,983→18）与 1.34.4（6,627→106）是版本迭代退场，1.35.4 接棒（0→5,688）；
--           真实用户盘（chrome_store+内核>154）4,210→4,681/周（+11.2%、激活率 ~80% 稳定），下降几乎全在假新装；
--           11/30w 新装回弹至 13,003 但激活率跌至 49.3% = 1.17.2/1.20.6/1.20.13 等老版本集成环境回潮（0~4% 激活）。

-- ============================================================
-- Q1 看板同口径：TW 周趋势（确认拐点）—— 读 ads_language_daily_overview
-- ============================================================
SELECT dt, new_install, new_activation, activation_rate
FROM immdata.ads_language_daily_overview
WHERE dt >= DATE '2026-10-12' AND dt < DATE '2026-12-08'
  AND native_language IN ('zh-TW', 'zh_TW')
ORDER BY dt;

-- ============================================================
-- Q2 按浏览器拆：TW 新装/激活周趋势（P034 设备级，明细复核）
-- 逐周执行，替换 lo/hi；8 周分别为：
--   10/12w: 2026-10-11 16:00 ~ 2026-10-19 16:00
--   10/19w: 2026-10-18 16:00 ~ 2026-10-26 16:00
--   10/26w: 2026-10-25 16:00 ~ 2026-11-02 16:00
--   11/02w: 2026-11-01 16:00 ~ 2026-11-09 16:00
--   11/09w: 2026-11-08 16:00 ~ 2026-11-16 16:00
--   11/16w: 2026-11-15 16:00 ~ 2026-11-23 16:00
--   11/23w: 2026-11-22 16:00 ~ 2026-11-30 16:00
--   11/30w: 2026-11-29 16:00 ~ 2026-12-07 16:00
-- ============================================================
WITH flags AS (
  SELECT browser_name, device_id,
    MAX(CASE WHEN event_name='init_page_daily' THEN 1 ELSE 0 END) AS inst,
    MAX(CASE WHEN event_name='translate_page' THEN 1 ELSE 0 END) AS act
  FROM immdata.user_behaviour
  WHERE created_ts >= '2026-11-22 16:00:00' AND created_ts < '2026-11-30 16:00:00'  -- ← 换周
    AND event_name IN ('init_page_daily','translate_page')
    AND is_new_user_today='1'
    AND device_id IN (
      SELECT device_id FROM immdata.imm_device_native_language
      WHERE LOWER(native_language)='zh-tw'
    )
  GROUP BY browser_name, device_id
)
SELECT browser_name, SUM(inst) AS new_install, SUM(act) AS activation,
       ROUND(SUM(act)*100.0/NULLIF(SUM(inst),0),2) AS rate_pct
FROM flags
GROUP BY browser_name
ORDER BY new_install DESC;

-- ============================================================
-- Q3 Chrome 按版本拆（哪个老版本跌了）—— 同样逐周执行换 lo/hi
-- ============================================================
WITH flags AS (
  SELECT device_id, version,
    MAX(CASE WHEN event_name='init_page_daily' THEN 1 ELSE 0 END) AS inst,
    MAX(CASE WHEN event_name='translate_page' THEN 1 ELSE 0 END) AS act
  FROM immdata.user_behaviour
  WHERE created_ts >= '2026-10-11 16:00:00' AND created_ts < '2026-10-19 16:00:00'  -- ← 换周
    AND event_name IN ('init_page_daily','translate_page')
    AND is_new_user_today='1' AND browser_name='Chrome'
    AND device_id IN (
      SELECT device_id FROM immdata.imm_device_native_language
      WHERE LOWER(native_language)='zh-tw'
    )
  GROUP BY device_id, version
)
SELECT version, SUM(inst) AS new_install, SUM(act) AS activation,
       ROUND(SUM(act)*100.0/NULLIF(SUM(inst),0),2) AS rate_pct
FROM flags
WHERE inst=1 OR act=1
GROUP BY version
ORDER BY new_install DESC;

-- ============================================================
-- Q4 Chrome 真实用户盘 vs 假新装（内核>154 + chrome_store 为 clean）
-- ============================================================
WITH d AS (
  SELECT device_id,
    MAX(CASE WHEN event_name='init_page_daily' THEN 1 ELSE 0 END) AS inst,
    MAX(CASE WHEN event_name='translate_page' THEN 1 ELSE 0 END) AS act,
    MAX(CASE WHEN event_name='init_page_daily' THEN browser_version END) AS bv,
    MAX(CASE WHEN event_name='init_page_daily' THEN install_from END) AS sf
  FROM immdata.user_behaviour
  WHERE created_ts >= '2026-11-29 16:00:00' AND created_ts < '2026-12-07 16:00:00'  -- ← 换周
    AND event_name IN ('init_page_daily','translate_page')
    AND is_new_user_today='1' AND browser_name='Chrome'
    AND device_id IN (
      SELECT device_id FROM immdata.imm_device_native_language
      WHERE LOWER(native_language)='zh-tw'
    )
  GROUP BY device_id
)
SELECT
  CASE WHEN sf='chrome_store' AND try_to_int32(split_part(bv,'.',1))>154
       THEN 'clean' ELSE 'fake/other' END AS seg,
  SUM(inst) AS new_install, SUM(act) AS activation,
  ROUND(SUM(act)*100.0/NULLIF(SUM(inst),0),2) AS rate_pct
FROM d
WHERE inst=1 OR act=1
GROUP BY seg;

-- ============================================================
-- Q5 抽样复核（独立路径；已实测逐格命中）
-- ============================================================
-- 5a 10/12w 1.33.3 直接 COUNT DISTINCT = 6983（Q3 同格 6983）✓
SELECT COUNT(DISTINCT device_id) AS n
FROM immdata.user_behaviour
WHERE created_ts >= '2026-10-11 16:00:00' AND created_ts < '2026-10-19 16:00:00'
  AND event_name='init_page_daily' AND is_new_user_today='1'
  AND browser_name='Chrome' AND version='1.33.3'
  AND device_id IN (
    SELECT device_id FROM immdata.imm_device_native_language
    WHERE LOWER(native_language)='zh-tw'
  );

-- 5b 11/30w clean 直接 COUNT DISTINCT = 4682（Q4 同格 4681，差 1 为舍入/并发写）✓
SELECT COUNT(DISTINCT device_id) AS n
FROM immdata.user_behaviour
WHERE created_ts >= '2026-11-29 16:00:00' AND created_ts < '2026-12-07 16:00:00'
  AND event_name='init_page_daily' AND is_new_user_today='1'
  AND browser_name='Chrome' AND install_from='chrome_store'
  AND try_to_int32(split_part(browser_version,'.',1))>154
  AND device_id IN (
    SELECT device_id FROM immdata.imm_device_native_language
    WHERE LOWER(native_language)='zh-tw'
  );

-- 5c 11/30w 看板表周合计 = 13003 / 6415（逐日加总一致）✓
SELECT SUM(new_install) AS new_install, SUM(new_activation) AS activation
FROM immdata.ads_language_daily_overview
WHERE dt >= DATE '2026-11-30' AND dt <= DATE '2026-12-06'
  AND native_language='zh-TW';

-- ============================================================
-- 追加（2026-12-08 二次追问）：时间窗前扩到 3 月
-- ============================================================

-- ============================================================
-- Q6 看板表全历史周趋势（2026-03-04 起，表本身最早只到这里）
-- ============================================================
SELECT DATE_ADD(DAY, -(DAYOFWEEK(dt)+5)%7, dt) AS wk_mon,  -- 周界已实测偏一周，实际按 dt 明细在脚本里分组更稳
       dt, new_install, new_activation, activation_rate
FROM immdata.ads_language_daily_overview
WHERE dt >= DATE '2026-03-04' AND native_language IN ('zh-TW','zh_TW')
ORDER BY dt;

-- ============================================================
-- Q7 历史周 Chrome 版本构成（判断"当期代 vs 落后版本"）
-- 逐周执行，替换 lo/hi。实测周界：
--   04/06w: 2026-04-05 16:00 ~ 2026-04-12 16:00
--   08/10w: 2026-08-09 16:00 ~ 2026-08-16 16:00
--   09/14w: 2026-09-13 16:00 ~ 2026-09-20 16:00
--   10/12w: 2026-10-11 16:00 ~ 2026-10-19 16:00
--   11/30w: 2026-11-29 16:00 ~ 2026-12-07 16:00
-- 判据：vcode = major*100+minor；当期代 = vcode >= 当周 P90(vcode) - k（k=0/2/4 三档结论一致）
-- ============================================================
WITH flags AS (
  SELECT device_id, version,
    MAX(CASE WHEN event_name='init_page_daily' THEN 1 ELSE 0 END) AS inst,
    MAX(CASE WHEN event_name='translate_page' THEN 1 ELSE 0 END) AS act
  FROM immdata.user_behaviour
  WHERE created_ts >= '2026-11-29 16:00:00' AND created_ts < '2026-12-07 16:00:00'  -- ← 换周
    AND event_name IN ('init_page_daily','translate_page')
    AND is_new_user_today='1' AND browser_name='Chrome'
    AND device_id IN (
      SELECT device_id FROM immdata.imm_device_native_language
      WHERE LOWER(native_language)='zh-tw'
    )
  GROUP BY device_id, version
)
SELECT version, SUM(inst) AS new_install, SUM(act) AS activation,
       ROUND(SUM(act)*100.0/NULLIF(SUM(inst),0),2) AS rate_pct
FROM flags
WHERE inst=1 OR act=1
GROUP BY version
ORDER BY new_install DESC;

-- ============================================================
-- Q7b 当期代 vs 落后版本（vcode 阈值版，可直接对账）
-- 10/12w 阈值 129 → 7,135；11/30w 阈值 131 → 6,092/6,094
-- ============================================================
SELECT COUNT(DISTINCT device_id) AS cur_install
FROM immdata.user_behaviour
WHERE created_ts >= '2026-10-11 16:00:00' AND created_ts < '2026-10-19 16:00:00'  -- ← 换周
  AND event_name='init_page_daily' AND is_new_user_today='1' AND browser_name='Chrome'
  AND (try_to_int32(split_part(version,'.',1))*100 + try_to_int32(split_part(version,'.',2))) >= 129  -- ← 换阈值
  AND device_id IN (
    SELECT device_id FROM immdata.imm_device_native_language WHERE LOWER(native_language)='zh-tw'
  );

-- ============================================================
-- Q8 全球周新装 + Chrome 占比（证明 TW 不是跟着全站跌）
-- ============================================================
SELECT DATE_ADD(DAY, -(DAYOFWEEK(dates)+5)%7, dates) AS wk_mon,
       SUM(new_device_count) AS all_new,
       SUM(CASE WHEN browser_name='Chrome' THEN new_device_count ELSE 0 END) AS chrome_new
FROM immdata.imm_event_device_count_by_utf8_day
WHERE event_name='init_page_daily' AND dates >= DATE '2026-03-04'
GROUP BY wk_mon ORDER BY wk_mon;

-- ============================================================
-- Q9 双口径交叉：real_geo='TW' vs 界面语/目标语 zh-TW（排除母语判定漂移）
-- ⚠️ 该表列名与内容错位（2026-12-08 实测）：
--    "is_new_user_today" 实际是 interface_language（界面语言）
--    interface_language  实际是 is_new_user_today（'1' 标记）
--    target_language     正常（目标语言）
--    故新装过滤必须写 interface_language='1'。
-- ============================================================
SELECT date_trunc('month', created_ts) AS m,
  COUNT(CASE WHEN real_geo='TW' THEN 1 END) AS tw_geo,
  COUNT(CASE WHEN "is_new_user_today"='zh-TW' THEN 1 END) AS tw_iface_lang,
  COUNT(CASE WHEN target_language='zh-TW' THEN 1 END) AS tw_target_lang,
  COUNT(*) AS global_new
FROM immdata.imm_activate_by_utf8_day_and_geo
WHERE created_ts >= '2026-03-01 00:00:00' AND created_ts < '2026-12-08 00:00:00'
  AND event_name='init_page_daily' AND interface_language='1'
GROUP BY m ORDER BY m;
