-- T166 繁中盘子核对 + 新增三格子（当前付费 / 免费 / 近30天月活）
-- 锚点 2026-12-06（北京）；只读。口径见 docs/tasks/audit_zhTW_paid_free_mau_20261210.md
-- 翻译事件 union 见 docs/norms/translate_biz.md（11 类业务事件）

-- ============================================================
-- N1 当前付费会员（在期快照，新增格子）
-- 结果：zh-TW 8,950 / zh-HK 153（逐 subscriptiontype 加总）
-- ============================================================
SELECT native_language, sum(valid_member_cnt) AS valid_member
FROM immdata.ads_member_valid_daily_snapshot
WHERE stat_date = '2026-12-06' AND native_language IN ('zh-TW','zh-HK')
GROUP BY native_language;

-- ============================================================
-- N2 历史曾付费（订单表，核对 16,245 / 229）
-- 结果：zh-TW 16,215~16,259（锚点敏感）/ zh-HK 227~228
-- ============================================================
SELECT v.native_language AS lang, count(DISTINCT o.userid) AS payers
FROM immdata.imt_subscriptiongoodsorder o
JOIN immdata.vw_user_native_language v ON o.userid = v.userid
WHERE o.isdeleted = 0 AND o.orderstatus = 'finished' AND o.amountpaid > 0
  AND o.createtime < '2026-12-06 16:00:00'   -- 北京 12-06 24:00 = UTC 12-06 16:00
  AND v.native_language IN ('zh-TW','zh-HK')
GROUP BY v.native_language;

-- ============================================================
-- N3 近30天月活（翻译设备 union，新增格子）
-- 北京 11-07~12-06 = UTC [11-06 16:00, 12-06 16:00)
-- 结果：zh-TW 362,552（用户 361,301，差 0.35%）/ zh-HK 33,734（用户 3.37万）
-- ============================================================
SELECT interface_language AS lang, count(DISTINCT device_id) AS mau_devices
FROM immdata.user_behaviour
WHERE created_ts >= '2026-11-06 16:00:00'
  AND created_ts <  '2026-12-06 16:00:00'
  AND interface_language IN ('zh-TW','zh-HK')
  AND event_name IN (
    'translate_page','translate_video_subtitle','use_ai_subtitle',
    'translate_image','translate_image_client','translate_manga',
    'selection_translate','translate_input','translateTextInSidePanel',
    'screenshot_area_translate','mouse_hover_translate')
GROUP BY interface_language;

-- ============================================================
-- N4 免费用户拆分（近30天 zh-TW 翻译设备按登录态）
-- 结果：全部 362,552 / 有登录 133,102（≈付费会员13,017+已登录免费119,745）
--       / 未登录 261,632（用户 228,539，判定层级更细）
-- ============================================================
SELECT
  count(DISTINCT device_id) AS all_dev,
  count(DISTINCT CASE WHEN ex_int_arg1 > 0 THEN device_id END) AS logged_dev,
  count(DISTINCT CASE WHEN ex_int_arg1 <= 0 OR ex_int_arg1 IS NULL THEN device_id END) AS anon_dev
FROM immdata.user_behaviour
WHERE created_ts >= '2026-11-06 16:00:00'
  AND created_ts <  '2026-12-06 16:00:00'
  AND interface_language = 'zh-TW'
  AND event_name IN (
    'translate_page','translate_video_subtitle','use_ai_subtitle',
    'translate_image','translate_image_client','translate_manga',
    'selection_translate','translate_input','translateTextInSidePanel',
    'screenshot_area_translate','mouse_hover_translate');

-- ============================================================
-- N5 近90天月活（核对 53.12万）
-- 北京 09-08~12-06 = UTC [09-07 16:00, 12-06 16:00)
-- 结果：zh-TW 532,330（用户 53.12万）
-- ============================================================
SELECT count(DISTINCT device_id) AS mau90_devices
FROM immdata.user_behaviour
WHERE created_ts >= '2026-09-07 16:00:00'
  AND created_ts <  '2026-12-06 16:00:00'
  AND interface_language = 'zh-TW'
  AND event_name IN (
    'translate_page','translate_video_subtitle','use_ai_subtitle',
    'translate_image','translate_image_client','translate_manga',
    'selection_translate','translate_input','translateTextInSidePanel',
    'screenshot_area_translate','mouse_hover_translate');

-- ============================================================
-- C1 核对：user_tag_metrics_current 曾付费（用户 11,851）
-- 结果：zh-TW 11,861（差 10）
-- ============================================================
SELECT native_language, count(*) AS paid_users
FROM immdata.user_tag_metrics_current
WHERE (total_paid_amount_all > 0 OR paid_order_count_all > 0)
  AND native_language IN ('zh-TW','zh-HK')
GROUP BY native_language;

-- ============================================================
-- C2 核对：账号级母语视图注册数（用户 462,634 / 0.77万）
-- 结果：zh-TW 463,173 / zh-HK 7,726
-- ============================================================
SELECT native_language, count(*) AS accounts
FROM immdata.vw_user_native_language
WHERE native_language IN ('zh-TW','zh-HK')
GROUP BY native_language;

-- ============================================================
-- C3 核对：累计安装设备（用户 249.09万 / 21.07万）
-- 结果：zh-TW 2,493,013 / zh-HK 211,534（母语表设备数）
-- ============================================================
SELECT native_language, count(*) AS devices
FROM immdata.imm_device_native_language
WHERE native_language IN ('zh-TW','zh-HK')
GROUP BY native_language;
