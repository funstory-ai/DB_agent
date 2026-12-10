-- T161 / 2026-12-09
-- TW 11 月激活下降汇总：总降 / 集成 / 真实流失
-- 圈人：母语 zh-TW（主）、界面语 zh-TW（交叉）；设备-日级；北京日；只读
-- 对比窗：2026-10-01~10-29 vs 2026-11-01~11-29（同为 29 天）
-- 北京日 D 00:00 = UTC (D-1) 16:00

-- ============================================================
-- Q1 总量（换圈人只需把 native_language 子查询换成 interface_language='zh-TW'）
-- ============================================================
WITH raw AS (
  SELECT device_id, version, install_from, event_name,
         to_date(date_add(hour, 8, created_ts)) AS dt_bj
  FROM immdata.user_behaviour
  WHERE created_ts >= '2026-09-30 16:00:00' AND created_ts < '2026-11-29 16:00:00'
    AND event_name IN ('init_page_daily', 'translate_page')
    AND is_new_user_today = '1'
    AND device_id IN (SELECT device_id FROM immdata.imm_device_native_language
                      WHERE LOWER(native_language) = 'zh-tw')
), d AS (
  SELECT dt_bj, device_id,
         MAX(CASE WHEN event_name = 'init_page_daily' THEN 1 ELSE 0 END) AS inst,
         MAX(CASE WHEN event_name = 'translate_page'   THEN 1 ELSE 0 END) AS act,
         MAX(CASE WHEN event_name = 'init_page_daily' THEN version END)      AS ver,
         MAX(CASE WHEN event_name = 'init_page_daily' THEN install_from END) AS sf
  FROM raw GROUP BY dt_bj, device_id
)
SELECT CASE WHEN dt_bj < DATE '2026-11-01' THEN 'OCT_1_29' ELSE 'NOV_1_29' END AS per,
       SUM(inst) AS inst, SUM(act) AS act
FROM d WHERE inst = 1
GROUP BY per ORDER BY per;
-- 母语 zh-TW：OCT 61,370 / 34,874（56.83%）；NOV 48,938 / 28,233（57.69%）
--   Δ激活 −6,641（−19.0%）、Δ新装 −12,432（−20.3%）、激活率 +0.87pp
-- 界面语 zh-TW：OCT 67,365 / 35,165（52.20%）；NOV 54,708 / 28,546（52.18%）
--   Δ激活 −6,619（−18.8%）、Δ新装 −12,657（−18.8%）

-- ============================================================
-- Q2 判据 A：渠道法（zip / 离线 / 内测分发）
-- ============================================================
-- 在 Q1 的 d 上：
SELECT CASE WHEN dt_bj < DATE '2026-11-01' THEN 'OCT' ELSE 'NOV' END AS per,
       CASE WHEN sf IN ('chrome_zip','dev','cn_chrome_zip') THEN 'zip_dev' ELSE 'store_official' END AS seg,
       SUM(inst) AS inst, SUM(act) AS act
FROM d WHERE inst = 1 GROUP BY per, seg ORDER BY per, seg;
-- 母语：zip_dev    inst 7,907→3,005（−4,902） act 231→149（−82，占总降 1.2%）
--       store/official inst 53,463→45,933（−7,530） act 34,643→28,084（−6,559，占 98.8%）
-- 界面语：zip_dev  act 508→295（−213，占总降 3.2%）

-- ============================================================
-- Q3 判据 B：版本法（当月激活率 <20% 且新装 >200 台 = 版本冻结的低激活块）
-- ============================================================
-- 在 Q1 的 d 上按 ver 分组，逐版本算两月激活率，再挑出低激活块：
SELECT ver,
       SUM(CASE WHEN dt_bj BETWEEN DATE '2026-10-01' AND DATE '2026-10-29' THEN inst ELSE 0 END) AS i0,
       SUM(CASE WHEN dt_bj BETWEEN DATE '2026-10-01' AND DATE '2026-10-29' THEN act  ELSE 0 END) AS a0,
       SUM(CASE WHEN dt_bj BETWEEN DATE '2026-11-01' AND DATE '2026-11-29' THEN inst ELSE 0 END) AS i1,
       SUM(CASE WHEN dt_bj BETWEEN DATE '2026-11-01' AND DATE '2026-11-29' THEN act  ELSE 0 END) AS a1
FROM d WHERE inst = 1
GROUP BY ver
ORDER BY (a1 - a0);
-- 母语判定为低激活块的版本：1.10.6 / 1.15.10 / 1.17.2 / 1.20.13 / 1.20.6 / 1.26.6 / 1.27.2 / 1.32.2
--   合计 inst 13,506→8,932（−4,574） act 320→174（−146，占总降 2.2%），激活率 2.4%→1.9%
-- 其余（当期在售版本 + 长尾） act 34,554→28,059（−6,495，占 97.8%）
-- 界面语低激活块 act 555→468（−87，占总降 1.3%）

-- ============================================================
-- Q4 上界：并集（zip/dev 渠道 ∪ 低激活版本）——放宽判据后的最大可能
-- ============================================================
-- 母语：act 381→237（−144，占总降 2.2%）；inst 13,614→9,064
-- 界面语：act 633→546（−87，占总降 1.3%）
-- 说明：并集与版本法几乎相同 ⇒ zip/dev 设备本来就几乎全落在低激活版本里，两种判据不打架

-- ============================================================
-- Q5 三段汇总的自洽性（必须 100%）
-- ============================================================
-- 母语 zh-TW，总降 −6,641 = 100%：
--   集成        −146  → 2.2%   （区间 −82 ~ −146，即 1.2%~2.2%）
--   真实·主线换代 −5,679  → 85.5%（1.33.3/1.34.x 退场 44,560 台 → 1.34.4/1.35.x 37,795 台，−15.2%）
--   真实·长尾退场 −816   → 12.3%（1.32.7 占 −638）
-- 界面语 zh-TW，总降 −6,619 = 100%：集成 −87~−213（1.3%~3.2%）、其余 96.8%~98.7%

-- ============================================================
-- Q6 抽样（P019）
-- ============================================================
-- S1 与 T160 独立路径交叉：10 月 1.33.3 用 LEFT JOIN 半连接得 29,359/22,470
--    vs 本口径 29,311/22,423，差 +0.16%/+0.21%（本口径要求 translate 事件也带 is_new_user_today='1'，更严）
-- S2 三种集成判据（渠道 / 版本 / 并集）在母语口径下分别给出 −82 / −146 / −144，区间收敛到 1.2%~2.2%
-- S3 换圈人（界面语）总分降 −6,619 与母语 −6,641 相差 0.3%，集成占比区间 1.3%~3.2%，结论方向不变
-- S4 加总自洽：2.2% + 85.5% + 12.3% = 100.0%

-- ============================================================
-- Q7 按 install_from 三分类核实「无法追踪的非官网安装占大头」
-- 口径与 Q1 完全一致（母语 zh-TW、设备-日级、10/01-10/29 vs 11/01-11/29）
-- ============================================================
-- 结果（Δact 合计 −6,641）：
--   应用/扩展商店（chrome_store, safari, edge_store, firefox_store）  −4,613  = 69.5%
--   官网脚本（official_userscript, official_jssdk）                    −1,213  = 18.3%
--   离线/侧载（firefox_zip, dev, chrome_zip, cn_chrome_zip）           −818   = 12.3%
--   未标（null）                                                        +3
-- 组合：除商店外全部 −2,031（30.6%）；T161 低激活线 chrome_zip+dev+cn_chrome_zip −82（1.2%）
-- 注：official_userscript 是官网用户脚本，不是商店渠道；初版误归商店导致 87.7% 虚高，已订正
WITH raw AS (
    SELECT
        CASE WHEN created_ts < TIMESTAMP '2026-10-29 16:00:00' THEN 'OCT' ELSE 'NOV' END AS per,
        device_id, install_from, event_name,
        to_date(date_add(hour, 8, created_ts)) AS dt_bj
    FROM immdata.user_behaviour
    WHERE ((created_ts >= TIMESTAMP '2026-09-30 16:00:00' AND created_ts < TIMESTAMP '2026-10-29 16:00:00')
        OR (created_ts >= TIMESTAMP '2026-10-31 16:00:00' AND created_ts < TIMESTAMP '2026-11-29 16:00:00'))
      AND event_name IN ('init_page_daily', 'translate_page')
      AND is_new_user_today = '1'
      AND device_id IN (
          SELECT device_id FROM immdata.imm_device_native_language
          WHERE LOWER(native_language) = 'zh-tw'
      )
), d AS (
    SELECT per, dt_bj, device_id,
        MAX(CASE WHEN event_name = 'init_page_daily' THEN 1 ELSE 0 END) AS inst,
        MAX(CASE WHEN event_name = 'translate_page' THEN 1 ELSE 0 END) AS act,
        MAX(CASE WHEN event_name = 'init_page_daily' THEN install_from END) AS sf
    FROM raw GROUP BY per, dt_bj, device_id
)
SELECT
    CASE
        WHEN sf IN ('chrome_zip', 'cn_chrome_zip', 'dev', 'firefox_zip') THEN '离线/侧载'
        WHEN sf IN ('official_userscript', 'official_jssdk') THEN '官网脚本'
        WHEN sf IS NULL THEN '未标'
        ELSE '应用/扩展商店'
    END AS channel_group,
    SUM(CASE WHEN per = 'OCT' THEN inst ELSE 0 END) AS inst_oct,
    SUM(CASE WHEN per = 'OCT' THEN act  ELSE 0 END) AS act_oct,
    SUM(CASE WHEN per = 'NOV' THEN inst ELSE 0 END) AS inst_nov,
    SUM(CASE WHEN per = 'NOV' THEN act  ELSE 0 END) AS act_nov,
    SUM(CASE WHEN per = 'NOV' THEN act ELSE 0 END) - SUM(CASE WHEN per = 'OCT' THEN act ELSE 0 END) AS d_act
FROM d WHERE inst = 1
GROUP BY 1
ORDER BY d_act;
