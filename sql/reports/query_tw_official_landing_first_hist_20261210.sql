-- T161 追加（订正版）：官网 zh-TW 新客「第一次进官网的落地页」
-- 与 query_tw_official_landing_20261210.sql 的差别（P044 同锚点订正，勿混用）：
--   1) 落地页改为「该指纹历史上第一次出现的那一条官网页」的 site_host|trigger，不再取窗口内最早；
--      回溯窗拉到 2025-06-01（旧版 2026-01-01），新客判定更严格。
--      （对「新客」而言两者近似等价，因为新客本就定义为窗口首日之后才首次出现；实测差 151 人 / 0.3%）
--   2) 落地页按三类分桶，onboarding 与 webapp 功能页不再当营销落地页：
--      onboarding = onboarding.immersivetranslate.com（安装插件后的引导页，94% 带 device_id，不是入口）
--      webapp     = /translate /document /video ...（网页版功能页，属"用服务"，不是营销着陆）
--      marketing  = 其余官网页面（首页 /pricing /docs ...）
--   3) 输出增加 has_dev（该指纹首次出现时是否已带 device_id），用于区分「没装过插件的纯网页访客」
-- 其它口径同前：
--   窗口：北京日 2026-10-01~10-29 vs 2026-11-01~11-29（各 29 天；UTC 半开区间）
--   圈站：ex_char_arg1 路径首段 = 'zh-TW'，且 ex_char_arg3 非空
--   新客：first_dt >= 窗口首日（勿用 is_new_user_today，见 P053）
--   点击：该指纹在窗口内是否出现 official_download_extension_click / official_download_click（不限页面，
--         因此点击率是"这个人整段窗口的转化"，不是落地页按钮 CTR）
WITH firstev AS (
  SELECT COALESCE(NULLIF(ex_char_arg3,''),'') AS fp,
         arg_min(concat(COALESCE(site_host,'?'),'|',COALESCE(trigger,'?')), created_ts) AS land,
         arg_min(CASE WHEN device_id IS NULL OR device_id = '' THEN 0 ELSE 1 END, created_ts) AS has_dev,
         MIN(to_date(date_add(hour,8,created_ts))) AS first_dt
  FROM immdata.user_behaviour
  WHERE created_ts >= TIMESTAMP '2025-06-01 00:00:00' AND created_ts < TIMESTAMP '2026-11-29 16:00:00'
    AND event_name = 'official_page_view'
    AND regexp_extract(ex_char_arg1,'^https?://[^/]+/([^/?#]*)',1) = 'zh-TW'
    AND ex_char_arg3 <> ''
  GROUP BY 1
), ev AS (
  SELECT
    CASE WHEN created_ts < TIMESTAMP '2026-10-29 16:00:00' THEN 'OCT' ELSE 'NOV' END AS per,
    COALESCE(NULLIF(ex_char_arg3,''),'') AS fp,
    event_name
  FROM immdata.user_behaviour
  WHERE ((created_ts >= TIMESTAMP '2026-09-30 16:00:00' AND created_ts < TIMESTAMP '2026-10-29 16:00:00')
      OR (created_ts >= TIMESTAMP '2026-10-31 16:00:00' AND created_ts < TIMESTAMP '2026-11-29 16:00:00'))
    AND event_name IN ('official_page_view','official_download_extension_click','official_download_click')
    AND regexp_extract(ex_char_arg1,'^https?://[^/]+/([^/?#]*)',1) = 'zh-TW'
    AND ex_char_arg3 <> ''
), u AS (
  SELECT e.per, e.fp, f.land, f.has_dev, f.first_dt,
    SUM(CASE WHEN e.event_name LIKE 'official_download%' THEN 1 ELSE 0 END) AS clk
  FROM ev e JOIN firstev f ON e.fp = f.fp
  GROUP BY 1,2,3,4,5
)
SELECT per,
  CASE WHEN per = 'OCT' AND first_dt >= DATE '2026-10-01' THEN 'NEW'
       WHEN per = 'NOV' AND first_dt >= DATE '2026-11-01' THEN 'NEW' ELSE 'OLD' END AS nf,
  CASE
    WHEN land LIKE 'onboarding.immersivetranslate.com%' THEN 'C_onboarding'
    WHEN split_part(land,'|',2) = '/' THEN '/ (home)'
    ELSE concat('/', split_part(trim(split_part(land,'|',2),'/'),'/',1))
  END AS land_grp,
  has_dev,
  COUNT(*) AS visitors,
  SUM(CASE WHEN clk > 0 THEN 1 ELSE 0 END) AS clickers,
  SUM(clk) AS click_pv
FROM u
GROUP BY 1,2,3,4
ORDER BY 1,2,3,4;
-- 分桶需在结果层做：land_grp 属于
--   webapp    = /translate /document /video /image /text /subtitle /pdf /word /ebook /record /babel-doc /webpage /topup /exchange /input
--   marketing = 其余以 / 开头的页面
--   其它（land 不以 / 开头，如脏值或空路径）剔除
