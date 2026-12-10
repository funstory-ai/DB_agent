-- T161 追加 / 2026-12-09
-- chrome_store 内部拆解：商店 4,613 到底是「量少了」还是「率掉了」
-- 圈人：母语 zh-TW（imm_device_native_language）、设备-日级、北京日
-- 渠道：install_from='chrome_store'（商店 4,613 的主体，占 83%）
-- 对比窗：2026-10-01~10-29 vs 2026-11-01~11-29（同 29 天）
-- 北京日 D 00:00 = UTC (D-1) 16:00
-- 只读；两次单月跑（8 周一次查会 proxy 超时），Python 合并

-- ============================================================
-- Q1 版本 × 内核段（每月各跑一次，替换 __T0__/__T1__）
--   OCT: 2026-09-30 16:00:00 ~ 2026-10-29 16:00:00
--   NOV: 2026-10-31 16:00:00 ~ 2026-11-29 16:00:00
-- ============================================================
WITH raw AS (
    SELECT device_id, event_name, version, browser_version,
           to_date(date_add(hour,8,created_ts)) AS dt_bj
    FROM immdata.user_behaviour
    WHERE created_ts >= TIMESTAMP '__T0__' AND created_ts < TIMESTAMP '__T1__'
      AND event_name IN ('init_page_daily','translate_page')
      AND is_new_user_today='1' AND install_from='chrome_store'
      AND device_id IN (SELECT device_id FROM immdata.imm_device_native_language
                        WHERE LOWER(native_language)='zh-tw')
), d AS (
    SELECT dt_bj, device_id,
        MAX(CASE WHEN event_name='init_page_daily' THEN 1 ELSE 0 END) AS inst,
        MAX(CASE WHEN event_name='translate_page' THEN 1 ELSE 0 END) AS act,
        MAX(CASE WHEN event_name='init_page_daily' THEN version END) AS ver,
        MAX(CASE WHEN event_name='init_page_daily' THEN browser_version END) AS bv
    FROM raw GROUP BY dt_bj, device_id
)
SELECT COALESCE(ver,'(null)') AS ver,
    CASE WHEN bv IS NULL OR bv='' OR LOWER(bv)='unknown' OR try_to_int32(split_part(bv,'.',1)) IS NULL THEN '未知'
         WHEN try_to_int32(split_part(bv,'.',1)) <= 150 THEN '<=150'
         WHEN try_to_int32(split_part(bv,'.',1)) <= 154 THEN '151-154'
         WHEN try_to_int32(split_part(bv,'.',1)) <= 157 THEN '155-157'
         ELSE '>=158' END AS kseg,
    SUM(inst) AS inst, SUM(act) AS act
FROM d WHERE inst=1 GROUP BY 1,2;

-- ============================================================
-- 结果（10 月 → 11 月，chrome_store 总量 32,530/19,531 → 27,926/15,722）
-- 逐版本（新装合计 >=50）：
--   1.33.3   16,827->   71  act 12,645->   21  r 75.1%->29.6%
--   1.34.2    5,939->   71  act  4,009->   60  r 67.5%->84.5%
--   1.34.4    3,906->12,059  act  2,490->8,910  r 63.7%->73.9%
--   1.35.2        0-> 3,176  act      0->2,016  r   -- ->63.5%
--   1.35.4        0-> 5,858  act      0->4,239  r   -- ->72.4%
--   1.35.3        0->   492  act      0->  330  r   -- ->67.1%
--   1.20.13   3,850-> 4,162  act     19->   14  r  0.5%-> 0.3%   <- 冻结低激活
--   1.26.6      665->   973  act     94->   34  r 14.1%-> 3.5%   <- 低激活且量增
--   1.10.6      427->   246  act      9->    1  r  2.1%-> 0.4%
--   1.27.2        8->   263  act      3->    1  r 37.5%-> 0.4%   <- 新增低激活
--   1.15.10     167->    88  act      0->    2  r  0.0%-> 2.3%
--
-- 分三组：
--   A 退场主线(1.33.3/1.34.1/1.34.2/1.34.3)  i 22,766->  142  a 16,654->   81  dact -16,573
--   B 接棒(1.34.4/1.35.x)                     i  3,906->21,585  a  2,490->15,495  dact +13,005
--   C 低激活冻结版(1.10.6/1.15.10/1.17.2/1.20.13/1.20.6/1.26.6/1.27.2/1.32.2)
--                                             i  5,117-> 5,732  a    125->   52  dact     -73
--   D 其他长尾                                 i    741->  467  a    262->   94  dact    -168
--
-- 真用户主线（A+B）：
--   新装 26,672 -> 21,727（-4,945，-18.5%）
--   激活 19,144 -> 15,576（-3,568）
--   激活率 71.78% -> 71.69%（-0.09pp，不变）
--   => chrome_store 的 -3,811 里约 -3,568（94%）是「真用户少装了 18.5%」，率没掉。
--
-- 总率 60.0% -> 56.3% 的 -3.7pp 是结构假象：
--   C 组（低激活）新装占比 15.7% -> 20.5%，把总率拉低；
--   按 10 月结构还原：71.8%*0.815 + 2.4%*0.157 + 35.4%*0.028 ≈ 59.9%（实测 60.0%）
--   按 11 月结构：      71.7%*0.778 + 0.9%*0.205 + 20.1%*0.017 ≈ 56.3%（实测 56.3%）
--   => 真用户率不动，总率下滑全部来自假量占比上升（辛普森）。
--
-- 内核段：
--   151-154  i 10,199-> 1,001  a 8,033->  610  dact -7,423（老内核退场）
--   155-157  i 12,253->14,551  a 9,826->11,508  dact +1,682（接棒，率 80.2%->79.1%）
--   >=158    i      7-> 3,323  a     7-> 2,519  dact +2,512（新内核接棒，率 75.8%）
--   <=150    i 10,002-> 8,974  a 1,606-> 1,027  dact   -579（低激活老内核池，率 16.1%->11.4%）
--   => 内核换代净差 -3,229，与版本换代 -3,568 同源。
--
-- 限制（P043）：
--   - 低激活冻结版（C 组）是「反推」出来的，不是直接证据；T153 已证集成方可贴 chrome_store 标签。
--   - 本拆解只看 chrome_store；edge_store(-103)/safari(-678)/firefox_store(-21) 未展开。
--   - 版本换代 vs 用户换代不可区分（无跨周 cohort 键）。
