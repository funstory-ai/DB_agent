-- T133 定稿 SQL（2026-11-23 修订）
-- 需求：双十一期间 11/2-11/15 全站【总营收】+ 繁中地区 + 打折力度作为边界
-- 修订说明：初版误把口径做成"双十一券营收"(¥79.6万)。用户澄清"总营收"= 全站全量付费
--   营收（与其收入看板 SQL 同口径），"双十一"仅限定时间窗 11/2-11/15，"打折力度作为边界"
--   = 在总营收里用券号切出打折/非打折单。本 SQL 按此定稿。
-- 口径：北京日 = date_add(hour,8,createtime) ∈ [2026-11-02, 2026-11-16)
--       有效单 isdeleted=0 / orderstatus='finished' / amountpaid>0
--       营收 = SUM(amountpaid/100 * exchangerate) 折 CNY，币种 UPPER
--       繁中货币口径 = currency in (TWD,HKD,MOP)；繁中母语口径 = native_language='zh-tw'
-- 引擎：Databend（immdata 副本）；源库看板用 MySQL 语法 add_hours()/to_start_of_week()，此处等价改写。

WITH paid AS (
  SELECT userid,
         upper(coalesce(currency,'CNY')) AS cur,
         amountpaid, couponname,
         date_add(hour,8,createtime) AS bj_ts,
         createtime AS utc_ts
  FROM immdata.imt_subscriptiongoodsorder
  WHERE coalesce(isdeleted,0)=0
    AND orderstatus='finished'
    AND coalesce(amountpaid,0)>0
),
native AS (
  SELECT CAST(userid AS BIGINT) AS userid, native_language
  FROM (
    SELECT userid, native_language,
           ROW_NUMBER() OVER (PARTITION BY userid ORDER BY SUM(COALESCE(cnt,0)) DESC, native_language) AS rn
    FROM immdata.imm_device_native_language
    WHERE userid IS NOT NULL AND CAST(userid AS STRING)<>'' AND native_language IS NOT NULL AND native_language<>''
    GROUP BY userid, native_language
  ) t WHERE rn=1
),
xr AS (SELECT currency, exchangerate AS rate FROM immdata.exchangerates)

-- ① 总览：总营收 + 繁中两口径 + 打折边界
SELECT count(*) AS 订单数,
       count(DISTINCT p.userid) AS 付费人数,
       round(sum(amountpaid/100.0*coalesce(x.rate,0)),2) AS 总营收CNY,
       round(sum(CASE WHEN p.cur IN ('TWD','HKD','MOP') THEN amountpaid/100.0*coalesce(x.rate,0) ELSE 0 END),2) AS 繁中货币口径CNY,
       round(sum(CASE WHEN lower(n.native_language)='zh-tw' THEN amountpaid/100.0*coalesce(x.rate,0) ELSE 0 END),2) AS 繁中母语口径CNY,
       round(sum(CASE WHEN p.couponname='2026 Double 11 Mega Sale' THEN amountpaid/100.0*coalesce(x.rate,0) ELSE 0 END),2) AS 双十一券营收CNY,
       round(sum(CASE WHEN p.couponname='2026 Double 11 Mega Sale' THEN 0 ELSE amountpaid/100.0*coalesce(x.rate,0) END),2) AS 非券营收CNY
FROM paid p
LEFT JOIN native n ON n.userid=p.userid
LEFT JOIN xr x ON x.currency=p.cur
WHERE p.bj_ts>='2026-11-02' AND p.bj_ts<'2026-11-16';

-- ② 逐日（北京日）
SELECT to_char(p.bj_ts,'YYYY-MM-DD') AS 北京日, count(*) AS 订单数,
       round(sum(amountpaid/100.0*coalesce(x.rate,0)),2) AS 总营收CNY,
       round(sum(CASE WHEN p.couponname='2026 Double 11 Mega Sale' THEN amountpaid/100.0*coalesce(x.rate,0) ELSE 0 END),2) AS 双十一券营收CNY,
       round(sum(CASE WHEN p.couponname='2026 Double 11 Mega Sale' THEN 0 ELSE amountpaid/100.0*coalesce(x.rate,0) END),2) AS 非券营收CNY
FROM paid p LEFT JOIN xr x ON x.currency=p.cur
WHERE p.bj_ts>='2026-11-02' AND p.bj_ts<'2026-11-16'
GROUP BY 北京日 ORDER BY 北京日;

-- ③ 时区对照（北京日 vs UTC 日）
SELECT '北京日 11/2-11/15' AS 口径, count(*) AS 订单数, round(sum(amountpaid/100.0*coalesce(x.rate,0)),2) AS 总营收CNY
FROM paid p LEFT JOIN xr x ON x.currency=p.cur
WHERE p.bj_ts>='2026-11-02' AND p.bj_ts<'2026-11-16'
UNION ALL
SELECT 'UTC日 11/2-11/15', count(*), round(sum(amountpaid/100.0*coalesce(x.rate,0)),2)
FROM paid p LEFT JOIN xr x ON x.currency=p.cur
WHERE p.utc_ts>='2026-11-02' AND p.utc_ts<'2026-11-16';

-- ④ 打折边界四象限（币种归属 × 是否双十一券）
SELECT CASE WHEN p.cur IN ('TWD','HKD','MOP') THEN '繁中货币' ELSE '其它货币' END AS 币种归属,
       CASE WHEN p.couponname='2026 Double 11 Mega Sale' THEN '双十一券(打折)' ELSE '非券' END AS 打折边界,
       count(*) AS 订单数, round(sum(amountpaid/100.0*coalesce(x.rate,0)),2) AS 营收CNY
FROM paid p LEFT JOIN xr x ON x.currency=p.cur
WHERE p.bj_ts>='2026-11-02' AND p.bj_ts<'2026-11-16'
GROUP BY 币种归属, 打折边界 ORDER BY 币种归属, 打折边界;

-- ⑤ 繁中两口径交集（全量）
SELECT CASE WHEN p.cur IN ('TWD','HKD','MOP') AND lower(n.native_language)='zh-tw' THEN 'both'
            WHEN p.cur IN ('TWD','HKD','MOP') THEN 'cur_only'
            WHEN lower(n.native_language)='zh-tw' THEN 'native_only' ELSE 'neither' END AS 归属,
       count(*) AS 订单数, round(sum(amountpaid/100.0*coalesce(x.rate,0)),2) AS 营收CNY
FROM paid p LEFT JOIN native n ON n.userid=p.userid LEFT JOIN xr x ON x.currency=p.cur
WHERE p.bj_ts>='2026-11-02' AND p.bj_ts<'2026-11-16'
GROUP BY 归属 ORDER BY 归属;
