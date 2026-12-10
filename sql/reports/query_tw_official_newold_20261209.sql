-- T161 追加：官网 zh-TW 入站——剔除 WebApp/onboarding，按「历史首访」分新老访客
-- 口径：
--   窗口：北京日 2026-10-01~10-29 vs 2026-11-01~11-29（同为 29 天；UTC 半开区间）
--   圈站：ex_char_arg1 路径首段 = 'zh-TW'（T123 同法，避开 WebApp hash 路由）
--   页面分类：onboarding.* = 引导页；路径二级段属 translate/document/video/image/text/subtitle/pdf/word/ebook/record/babel-doc/topup = WebApp 功能页；其余 = 官网营销页
--   新老：指纹 ex_char_arg3 在 2026-01-01 起的 history 中最早可见日 >= 窗口首日 → NEW，否则 OLD
--   指标：visitors=指纹去重人数；click_uv=窗口内有过下载点击的指纹数
-- 注意：官网事件的 is_new_user_today / install_day 是「当日」标记（同指纹连续多日均为 1、install_day 随日变化），不能当历史首访用
WITH hist AS (
  SELECT COALESCE(NULLIF(ex_char_arg3,''),'') AS fp, MIN(to_date(date_add(hour,8,created_ts))) AS first_dt
  FROM immdata.user_behaviour
  WHERE created_ts >= TIMESTAMP '2026-01-01 00:00:00' AND created_ts < TIMESTAMP '2026-11-29 16:00:00'
    AND event_name = 'official_page_view'
    AND regexp_extract(ex_char_arg1,'^https?://[^/]+/([^/?#]*)',1) = 'zh-TW'
    AND ex_char_arg3 <> ''
  GROUP BY 1
), ev AS (
  SELECT
    CASE WHEN created_ts < TIMESTAMP '2026-10-29 16:00:00' THEN 'OCT' ELSE 'NOV' END AS per,
    COALESCE(NULLIF(ex_char_arg3,''),'') AS fp,
    event_name,
    CASE WHEN site_host = 'onboarding.immersivetranslate.com' THEN '2_onboarding'
         WHEN regexp_extract(ex_char_arg1,'^https?://[^/]+/[^/?#]*/([^/?#]*)',1)
              IN ('translate','document','video','image','text','subtitle','pdf','word','ebook','record','babel-doc','topup') THEN '1_webapp'
         ELSE '0_marketing' END AS pclass
  FROM immdata.user_behaviour
  WHERE ((created_ts >= TIMESTAMP '2026-09-30 16:00:00' AND created_ts < TIMESTAMP '2026-10-29 16:00:00')
      OR (created_ts >= TIMESTAMP '2026-10-31 16:00:00' AND created_ts < TIMESTAMP '2026-11-29 16:00:00'))
    AND event_name IN ('official_page_view','official_download_extension_click','official_download_click')
    AND regexp_extract(ex_char_arg1,'^https?://[^/]+/([^/?#]*)',1) = 'zh-TW'
    AND ex_char_arg3 <> ''
), u AS (
  SELECT e.per, e.pclass, e.fp, MIN(h.first_dt) AS first_dt,
    SUM(CASE WHEN e.event_name='official_page_view' THEN 1 ELSE 0 END) AS pv,
    SUM(CASE WHEN e.event_name LIKE 'official_download%' THEN 1 ELSE 0 END) AS clk
  FROM ev e JOIN hist h ON e.fp = h.fp
  GROUP BY 1,2,3
)
SELECT per, pclass,
  CASE WHEN per='NOV' AND first_dt >= DATE '2026-11-01' THEN 'NEW'
       WHEN per='OCT' AND first_dt >= DATE '2026-10-01' THEN 'NEW'
       ELSE 'OLD' END AS nf,
  COUNT(*) AS visitors, SUM(pv) AS pv, SUM(clk) AS click_pv,
  SUM(CASE WHEN clk>0 THEN 1 ELSE 0 END) AS click_uv
FROM u GROUP BY 1,2,3 ORDER BY 2,1,3;
