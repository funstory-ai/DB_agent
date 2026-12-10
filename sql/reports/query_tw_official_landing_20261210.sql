-- T161 追加：官网 zh-TW 新客的落地页分布（10 月 vs 11 月）
-- 口径：
--   窗口：北京日 2026-10-01~10-29 vs 2026-11-01~11-29（各 29 天；UTC 半开区间）
--   圈站：ex_char_arg1 路径首段='zh-TW'；仅取有指纹(ex_char_arg3)的行
--   新客：指纹自 2026-01-01 起最早可见日 >= 窗口首日（历史首访口径；勿用 is_new_user_today，见 P053）
--   落地页：该指纹在窗口内最早一条官网页事件的 site_host|trigger（arg_min by created_ts）
--   点击：该指纹窗口内是否有 official_download_extension_click / official_download_click（不限页面）
--   分组：trigger 首段；'/' 单列 home，onboarding 子域单列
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
    created_ts, event_name, site_host, trigger
  FROM immdata.user_behaviour
  WHERE ((created_ts >= TIMESTAMP '2026-09-30 16:00:00' AND created_ts < TIMESTAMP '2026-10-29 16:00:00')
      OR (created_ts >= TIMESTAMP '2026-10-31 16:00:00' AND created_ts < TIMESTAMP '2026-11-29 16:00:00'))
    AND event_name IN ('official_page_view','official_download_extension_click','official_download_click')
    AND regexp_extract(ex_char_arg1,'^https?://[^/]+/([^/?#]*)',1) = 'zh-TW'
    AND ex_char_arg3 <> ''
), u AS (
  SELECT e.per, e.fp, MIN(h.first_dt) AS first_dt,
    arg_min(concat(COALESCE(e.site_host,'?'),'|',COALESCE(e.trigger,'?')), e.created_ts) AS land,
    SUM(CASE WHEN e.event_name LIKE 'official_download%' THEN 1 ELSE 0 END) AS clk
  FROM ev e JOIN hist h ON e.fp = h.fp
  GROUP BY 1,2
)
SELECT per,
  CASE WHEN per='OCT' AND first_dt >= DATE '2026-10-01' THEN 'NEW'
       WHEN per='NOV' AND first_dt >= DATE '2026-11-01' THEN 'NEW' ELSE 'OLD' END AS nf,
  CASE WHEN land LIKE 'onboarding.immersivetranslate.com%' THEN 'onboarding'
       WHEN split_part(land,'|',2) = '/' THEN '/ (home)'
       WHEN split_part(land,'|',2) = '?' THEN '(no path)'
       ELSE concat('/', split_part(trim(split_part(land,'|',2),'/'),'/',1)) END AS land_grp,
  COUNT(*) AS visitors,
  SUM(CASE WHEN clk>0 THEN 1 ELSE 0 END) AS clickers,
  SUM(clk) AS click_pv
FROM u GROUP BY 1,2,3 ORDER BY 1,2,4 DESC;
