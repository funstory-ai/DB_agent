-- T160 / 2026-12-09
-- TW 11 月激活下降分解（不设版本阈值、逐版本可加总）
-- 圈人：母语 zh-TW（主）/ 界面语 zh-TW（交叉）；设备-日级；北京日；只读
-- 对比窗：2026-10-01~10-29 vs 2026-11-01~11-29（同为 29 天）
-- 北京日 D 00:00 = UTC (D-1) 16:00

-- ============================================================
-- Q1 总量与激活率（看板表，entity 级，先定水位）
-- ============================================================
SELECT date_trunc('month', dt) AS m,
       SUM(new_install)    AS inst,
       SUM(new_activation) AS act,
       ROUND(SUM(new_activation) * 100.0 / NULLIF(SUM(new_install), 0), 2) AS rate
FROM immdata.ads_language_daily_overview
WHERE dt >= DATE '2026-09-01' AND dt < DATE '2026-12-01'
  AND native_language = 'zh-TW'
GROUP BY m ORDER BY m;
-- 结果：9 月 67,765 / 38,823 (57.29%)；10 月 64,866 / 38,070 (58.69%)；11 月 50,194 / 30,126 (60.02%)
-- 11 月 1–29：48,715 / 29,245

-- ============================================================
-- Q2 设备级明细：渠道 × 激活（真实字段，不涉及版本截断）
-- ============================================================
WITH raw AS (
  SELECT b.device_id, b.install_from, b.event_name, b.version,
         to_date(date_add(hour, 8, b.created_ts)) AS dt_bj
  FROM immdata.user_behaviour b
  WHERE b.created_ts >= '2026-09-30 16:00:00' AND b.created_ts < '2026-11-29 16:00:00'
    AND b.event_name IN ('init_page_daily', 'translate_page')
    AND b.is_new_user_today = '1'
    AND b.device_id IN (SELECT device_id FROM immdata.imm_device_native_language
                        WHERE LOWER(native_language) = 'zh-tw')
), d AS (
  SELECT dt_bj, device_id,
         MAX(CASE WHEN event_name = 'init_page_daily' THEN 1 ELSE 0 END) inst,
         MAX(CASE WHEN event_name = 'translate_page' THEN 1 ELSE 0 END) act,
         MAX(CASE WHEN event_name = 'init_page_daily' THEN install_from END) sf,
         MAX(CASE WHEN event_name = 'init_page_daily' THEN version END) ver
  FROM raw GROUP BY dt_bj, device_id
)
SELECT CASE WHEN dt_bj < DATE '2026-11-01' THEN 'OCT_1_29' ELSE 'NOV_1_29' END AS per,
       COALESCE(sf, '(null)') AS channel,
       SUM(inst) AS inst, SUM(act) AS act
FROM d
WHERE inst = 1 AND dt_bj BETWEEN DATE '2026-10-01' AND DATE '2026-11-29'
GROUP BY per, channel ORDER BY per, inst DESC;
-- 实测（母语 zh-TW）：
--   OCT inst=61,370 act=34,874 rate=56.83% | NOV inst=48,938 act=28,233 rate=57.69%
--   Δinst=-12,432(-20.3%)  Δact=-6,641(-19.0%)  Δrate=+0.87pp  ⇒ 激活率没跌，跌的是量
--   渠道 Δact：chrome_store -3,811 / official_userscript -1,183 / firefox_zip -736
--              safari -678 / edge_store -103 / dev -65 / chrome_zip -14
--   渠道 Δinst：chrome_store -4,606 / chrome_zip -3,705 / official_userscript -1,942
--              dev -1,194 / firefox_zip -793 / safari -688

-- ============================================================
-- Q3 逐版本贡献（不设阈值，逐版本加总必须等于总额）
-- ============================================================
-- 同 Q2 的 d，按 ver 分组后逐版本求 Δ：
WITH raw AS (
  SELECT b.device_id, b.event_name, b.version,
         to_date(date_add(hour, 8, b.created_ts)) AS dt_bj
  FROM immdata.user_behaviour b
  WHERE b.created_ts >= '2026-09-30 16:00:00' AND b.created_ts < '2026-11-29 16:00:00'
    AND b.event_name IN ('init_page_daily', 'translate_page')
    AND b.is_new_user_today = '1'
    AND b.device_id IN (SELECT device_id FROM immdata.imm_device_native_language
                        WHERE LOWER(native_language) = 'zh-tw')
), d AS (
  SELECT dt_bj, device_id, version,
         MAX(CASE WHEN event_name = 'init_page_daily' THEN 1 ELSE 0 END) inst,
         MAX(CASE WHEN event_name = 'translate_page' THEN 1 ELSE 0 END) act
  FROM raw GROUP BY dt_bj, device_id, version
)
SELECT version,
       SUM(CASE WHEN dt_bj BETWEEN DATE '2026-10-01' AND DATE '2026-10-29' AND inst = 1 THEN inst ELSE 0 END) AS i_oct,
       SUM(CASE WHEN dt_bj BETWEEN DATE '2026-10-01' AND DATE '2026-10-29' THEN act ELSE 0 END)             AS a_oct,
       SUM(CASE WHEN dt_bj BETWEEN DATE '2026-11-01' AND DATE '2026-11-29' AND inst = 1 THEN inst ELSE 0 END) AS i_nov,
       SUM(CASE WHEN dt_bj BETWEEN DATE '2026-11-01' AND DATE '2026-11-29' THEN act ELSE 0 END)             AS a_nov
FROM d
GROUP BY version ORDER BY (a_nov - a_oct);
-- 结果（母语 zh-TW，Δact 降序）：
--   1.33.3  i 29,311→962    a 22,423→795    Δ -21,628  (激活率 76.5% → 82.6%)
--   1.34.2  i  7,683→99     a  5,307→80     Δ  -5,227
--   1.32.7  i    864→127    a    671→33     Δ    -638
--   1.34.3  i    577→2      a    379→0      Δ    -379
--   ... 低激活老版本合计 Δ≈-146
--   1.35.3  i      0→623    a      0→397    Δ    +397
--   1.35.4  i      0→6,912  a      0→4,884  Δ  +4,884
--   1.35.2  i      0→8,953  a      0→6,357  Δ  +6,357
--   1.34.4  i  6,948→20,195 a  4,723→14,638 Δ  +9,915
--   合计 Δact = -6,641（与 Q2 总额一致 ✓ 逐版本可加总、无截断）

-- ============================================================
-- Q4 分组与两因子分解（结论算术）
-- ============================================================
-- A 退场主线 1.33.3 + 1.34.1/1.34.2/1.34.3：i 37,612→1,065  a 28,136→876   Δact -27,260
-- B 接棒版本 1.34.4 + 1.35.x            ：i  6,948→36,730 a  4,723→26,304 Δact +21,581
-- C 低激活老版本(<20%, 量>200)          ：i 13,506→8,932  a    320→174    Δact    -146
-- D 其它长尾                            ：i  3,304→2,211  a  1,695→879    Δact    -816
-- 合计 -6,641 ✓
--
-- 主线（A+B 合并，即当期在售版本）两因子：
--   OCT i=44,560 a=32,859 rate=73.74% | NOV i=37,795 a=27,180 rate=71.91%
--   量效应 = Δi × rate_oct = (-6,765) × 0.7374 = -4,988
--   率效应 = i_nov × Δrate  = 37,795 × (-0.0183) =   -692
--   合计 ≈ -5,680（实测 -5,679）

-- ============================================================
-- Q5 「集成」判据：同一周、同一浏览器、不同版本的激活率梯度
-- ============================================================
SELECT version,
       SUM(inst) AS inst, SUM(act) AS act,
       ROUND(SUM(act) * 100.0 / NULLIF(SUM(inst), 0), 1) AS rate
FROM (
  SELECT device_id, version,
         MAX(CASE WHEN event_name = 'init_page_daily' THEN 1 ELSE 0 END) inst,
         MAX(CASE WHEN event_name = 'translate_page' THEN 1 ELSE 0 END) act
  FROM immdata.user_behaviour
  WHERE created_ts >= '2026-10-31 16:00:00' AND created_ts < '2026-11-29 16:00:00'
    AND event_name IN ('init_page_daily', 'translate_page') AND is_new_user_today = '1'
    AND browser_name = 'Chrome'
    AND device_id IN (SELECT device_id FROM immdata.imm_device_native_language
                      WHERE LOWER(native_language) = 'zh-tw')
  GROUP BY device_id, version
) t
WHERE inst = 1
GROUP BY version HAVING SUM(inst) > 200 ORDER BY inst DESC;
-- 11 月实测：主线 1.35.4 72.4% / 1.35.2 71.0% / 1.34.4 72.5% / 1.33.3 82.6%
--           低激活 1.20.13 0.4% / 1.17.2 1.1% / 1.20.6 3.4% / 1.26.6 3.8% / 1.10.6 1.2%
--           ⇒ 同月同浏览器，最大梯度 82.6% vs 0.4%（约 200 倍）

-- ============================================================
-- Q6 抽样（P019）：独立路径（LEFT JOIN 半连接，不用 MAX(CASE) 聚合）
-- ============================================================
-- S1 10 月 1.33.3：独立路径 29,359 / 22,470 vs 主查询 29,311 / 22,423（+0.16% / +0.21%）
--    差因：主查询要求 translate_page 也带 is_new_user_today='1'，独立路径未带该条件，主查询更严
-- S2 11 月 1.35.4：独立路径 6,912 / 4,884 = 主查询逐格一致
-- S3 看板表核对：11 月 1–29 看板 48,715 vs 设备级 48,938 (+0.5%)；
--    10 月整月看板 64,866 vs 设备级 64,569 (-0.5%) —— entity/device 差 <1%
