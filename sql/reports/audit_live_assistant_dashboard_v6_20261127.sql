-- T150 直播助手桌面端 HTML 看板 v6 数据源核对（只读）
-- 窗口：本期 UTC 2026-11-19 ~ 11-26；上期 UTC 2026-11-12 ~ 11-19（均 7 整日）
-- 版本：version='0.1.9'（窗口内 >=0.1.9 只此一档；0.1.7/0.1.2 共 70 条已剔除）
-- 设备去重 device_id；尝试去重 ex_char_arg9；平台取 ex_char_arg1 的 video_platform（NULL→unknown）
-- 注：本仓审计通过 Python 一次性拉回 4096 行原始事件同批派生全部指标（P044 同粒度同锚点），
--     下列 SQL 为等价口径的独立复算路径，可按块单独执行核对。

-- ============ Q1 版本过滤自洽：本期 0.1.9 占 96.6%，剔除 70 条 ============
SELECT to_date(created_ts) d, version, count(*) c, count(distinct device_id) dev
FROM immdata.user_behaviour
WHERE created_ts >= '2026-11-19 00:00:00' AND created_ts < '2026-11-26 00:00:00'
  AND event_name LIKE 'live_assistant_%'
GROUP BY to_date(created_ts), version ORDER BY d, version;

-- ============ Q2 活跃设备 / 新装（新装=install_day 北京日落在窗口内）============
SELECT 'cur' win, count(distinct device_id) active,
       count(distinct CASE WHEN install_day >= '2026-11-19' AND install_day < '2026-11-26' THEN device_id END) new_dev
FROM immdata.user_behaviour
WHERE created_ts >= '2026-11-19 00:00:00' AND created_ts < '2026-11-26 00:00:00'
  AND event_name LIKE 'live_assistant_%' AND version = '0.1.9'
UNION ALL
SELECT 'prev', count(distinct device_id),
       count(distinct CASE WHEN install_day >= '2026-11-12' AND install_day < '2026-11-19' THEN device_id END)
FROM immdata.user_behaviour
WHERE created_ts >= '2026-11-12 00:00:00' AND created_ts < '2026-11-19 00:00:00'
  AND event_name LIKE 'live_assistant_%' AND version = '0.1.9';
-- 期望 cur 81/51，prev 75/66

-- ============ Q3 尝试级 / 设备级成功率（本期）============
SELECT
  count(distinct CASE WHEN event_name='live_assistant_subtitle_start' THEN ex_char_arg9 END) att_start,
  count(distinct CASE WHEN event_name='live_assistant_subtitle_success' THEN ex_char_arg9 END) att_success,
  count(distinct CASE WHEN event_name='live_assistant_subtitle_start' THEN device_id END) dev_start,
  count(distinct CASE WHEN event_name='live_assistant_subtitle_success' THEN device_id END) dev_success
FROM immdata.user_behaviour
WHERE created_ts >= '2026-11-19 00:00:00' AND created_ts < '2026-11-26 00:00:00'
  AND event_name LIKE 'live_assistant_%' AND version = '0.1.9';
-- 期望 375/216/43/41 ⇒ 尝试级 57.6%、设备级 95.3%、激活 41/81=50.6%

-- ============ Q4 分平台尝试数（本期）============
WITH e AS (
  SELECT ex_char_arg9, device_id, event_name,
    CASE WHEN ex_char_arg1 IS NULL THEN 'unknown'
         ELSE get(try_cast(ex_char_arg1 AS VARIANT),'video_platform')::STRING END AS plat
  FROM immdata.user_behaviour
  WHERE created_ts >= '2026-11-19 00:00:00' AND created_ts < '2026-11-26 00:00:00'
    AND event_name LIKE 'live_assistant_%' AND version = '0.1.9'
)
SELECT coalesce(plat,'unknown') plat,
  count(distinct CASE WHEN event_name='live_assistant_subtitle_start' THEN ex_char_arg9 END) attempts,
  count(distinct CASE WHEN event_name='live_assistant_subtitle_success' THEN ex_char_arg9 END) success,
  count(distinct CASE WHEN event_name='live_assistant_subtitle_start' THEN device_id END) devices_window,
  count(distinct CASE WHEN event_name='live_assistant_subtitle_success' THEN device_id END) devices_success
FROM e GROUP BY plat ORDER BY attempts DESC;
-- 期望 youtube 187/108/26/25、twitch 44/37/10/10、tiktok 94/44/8/7、kick 13/11/5/5、
--        facebook 7/5/2/2、twitter_spaces 3/1/1/1、unknown 27/10/3/2；合计 375/216/348known/206known

-- ============ Q5 失败形态 / 耗时（本期）============
SELECT
  ex_char_arg2 stage, count(*) events,
  count(distinct ex_char_arg9) attempts,
  sum(CASE WHEN ex_int_arg2 < 1000 THEN 1 ELSE 0 END) within_1s_events,
  sum(CASE WHEN ex_int_arg2 >= 90000 THEN 1 ELSE 0 END) timeout_90s
FROM immdata.user_behaviour
WHERE created_ts >= '2026-11-19 00:00:00' AND created_ts < '2026-11-26 00:00:00'
  AND event_name='live_assistant_subtitle_failed' AND version='0.1.9'
GROUP BY ex_char_arg2;
-- 期望 session_start 106、host_connect 11、source_resolve 3；118 attempts；秒拒 64 attempts(=66 事件-2 重复)、90s 12

-- ============ Q6 逐日（本期）============
SELECT to_date(created_ts) d,
  count(distinct device_id) devices,
  count(CASE WHEN event_name='live_assistant_subtitle_start' THEN 1 END) starts,
  count(CASE WHEN event_name='live_assistant_subtitle_success' THEN 1 END) success,
  count(CASE WHEN event_name='live_assistant_subtitle_failed' THEN 1 END) fails
FROM immdata.user_behaviour
WHERE created_ts >= '2026-11-19 00:00:00' AND created_ts < '2026-11-26 00:00:00'
  AND event_name LIKE 'live_assistant_%' AND version='0.1.9'
GROUP BY to_date(created_ts) ORDER BY d;
-- 期望 7 行逐日与文档 daily 完全一致

-- ============ Q7 周回访（上期 75 台本期仍活跃 25 台）============
SELECT count(*) AS returned
FROM (
  SELECT DISTINCT device_id FROM immdata.user_behaviour
  WHERE created_ts >= '2026-11-12 00:00:00' AND created_ts < '2026-11-19 00:00:00'
    AND event_name LIKE 'live_assistant_%' AND version='0.1.9'
) p
WHERE p.device_id IN (
  SELECT DISTINCT device_id FROM immdata.user_behaviour
  WHERE created_ts >= '2026-11-19 00:00:00' AND created_ts < '2026-11-26 00:00:00'
    AND event_name LIKE 'live_assistant_%' AND version='0.1.9'
);
-- 期望 25/75=33.3%

-- ============ Q8 高频失败设备 top5（本期）============
SELECT left(device_id,8) code, count(*) failed,
  sum(CASE WHEN ex_int_arg2 < 1000 THEN 1 ELSE 0 END) within_1s,
  sum(CASE WHEN ex_int_arg2 >= 90000 THEN 1 ELSE 0 END) timeout_90s
FROM immdata.user_behaviour
WHERE created_ts >= '2026-11-19 00:00:00' AND created_ts < '2026-11-26 00:00:00'
  AND event_name='live_assistant_subtitle_failed' AND version='0.1.9'
GROUP BY left(device_id,8) ORDER BY failed DESC LIMIT 5;
-- 期望 db32adf6 27/16/8、7f552626 22/17/0、4813842f 18/18/0、2982f0a9 13/0/0、b4a5fc69 11/9/2
