-- T137 直播助手「按平台」报表 unknown 来源核查（只读，immdata）
-- 时间窗：UTC 2026-11-16 00:00 ~ 11-23 00:00（与截图完全复现：402/185）
-- 结论：unknown = 客户端未上报 platform（ex_char_arg1 为 NULL），报表侧兜底显示；
--       库内不存在 'unknown' 字面量，PLATFORMS 枚举也无此值。
-- 源码依据：H:/BabelPerception/crates/babel-live-desktop-core/src/analytics/model.rs
--   to_log(): platform -> json!({"video_platform": platform}) -> ex_char_arg1
--   PLATFORMS = youtube/twitch/kick/tiktok/facebook/twitter_spaces（无 unknown）

-- @Q1 按平台复现截图（5 格逐字命中）
SELECT
  CASE WHEN ex_char_arg1 IS NULL THEN 'unknown'
       ELSE get(try_cast(ex_char_arg1 AS VARIANT), 'video_platform')::STRING END AS platform,
  count_if(event_name = 'live_assistant_subtitle_start') AS starts,
  count_if(event_name = 'live_assistant_subtitle_success') AS succ,
  round(100.0 * succ / nullif(starts, 0), 2) AS success_rate_pct
FROM immdata.user_behaviour
WHERE created_ts >= '2026-11-16 00:00:00' AND created_ts < '2026-11-23 00:00:00'
  AND event_name IN ('live_assistant_subtitle_start', 'live_assistant_subtitle_success')
GROUP BY platform
ORDER BY starts DESC;

-- @Q2 排除 unknown 字面量：0 命中；NULL 是唯一来源
SELECT
  count(*) AS total,
  count_if(ex_char_arg1 ILIKE '%unknown%') AS arg1_unknown_literal,
  count_if(event_name ILIKE '%unknown%') AS event_unknown,
  count_if(ex_char_arg1 IS NULL) AS arg1_null
FROM immdata.user_behaviour
WHERE created_ts >= '2026-11-16 00:00:00' AND created_ts < '2026-11-23 00:00:00'
  AND event_name IN ('live_assistant_subtitle_start', 'live_assistant_subtitle_success');

-- @Q3 unknown 的 version 分布：0.1.9 有 145 条也缺平台（与有平台记录同版本），
--      说明不是「某个旧版本缺字段」，是同版本内部分事件没带 platform。
SELECT version, count(*) AS n, min(created_ts) AS first_ts, max(created_ts) AS last_ts
FROM immdata.user_behaviour
WHERE created_ts >= '2026-11-16 00:00:00' AND created_ts < '2026-11-23 00:00:00'
  AND event_name = 'live_assistant_subtitle_start' AND ex_char_arg1 IS NULL
GROUP BY version ORDER BY n DESC;

-- @Q4 事件数 vs 尝试 ID（报表是事件数口径，不按 ex_char_arg9 去重）
SELECT
  CASE WHEN ex_char_arg1 IS NULL THEN 'unknown'
       ELSE get(try_cast(ex_char_arg1 AS VARIANT), 'video_platform')::STRING END AS platform,
  count(*) AS events, count(DISTINCT ex_char_arg9) AS attempts
FROM immdata.user_behaviour
WHERE created_ts >= '2026-11-16 00:00:00' AND created_ts < '2026-11-23 00:00:00'
  AND event_name = 'live_assistant_subtitle_start'
GROUP BY platform ORDER BY events DESC;

-- @Q5 原始行抽样：NULL 行其它槽位结构与有平台行一致，仅 ex_char_arg1 缺失
SELECT created_ts, event_name, device_id, version, ex_char_arg1, ex_char_arg9, trigger
FROM immdata.user_behaviour
WHERE created_ts >= '2026-11-16 00:00:00' AND created_ts < '2026-11-23 00:00:00'
  AND event_name IN ('live_assistant_subtitle_start', 'live_assistant_subtitle_success')
  AND ex_char_arg1 IS NULL
ORDER BY created_ts LIMIT 10;

-- ===== 11-23 14:54 追问：启动后各平台终态分布（attempt 级互斥归类）=====
-- @Q6 平台 × 终态矩阵：以 start 的 attempt 为主体，每个 attempt 只归一态
--     优先级 成功 > 失败 > 中断 > 关闭 > 无终态（同 attempt 可有 close 伴 success）
--     注意：402 个 start 事件 = 399 个 attempt（3 个 attempt 有 2 次 start），
--     与截图 402/185 的事件数口径不同，勿替换已交付格子（P044）
WITH a AS (
 SELECT ex_char_arg9 AS attempt,
  CASE WHEN ex_char_arg1 IS NULL THEN 'unknown'
       ELSE get(try_cast(ex_char_arg1 AS VARIANT),'video_platform')::STRING END AS platform,
  max(CASE WHEN event_name='live_assistant_subtitle_start' THEN 1 ELSE 0 END) AS s,
  max(CASE WHEN event_name='live_assistant_subtitle_success' THEN 1 ELSE 0 END) AS ok,
  max(CASE WHEN event_name='live_assistant_subtitle_failed' THEN 1 ELSE 0 END) AS fail,
  max(CASE WHEN event_name='live_assistant_subtitle_close' THEN 1 ELSE 0 END) AS cl,
  max(CASE WHEN event_name='live_assistant_subtitle_interrupted' THEN 1 ELSE 0 END) AS intr,
  max(CASE WHEN event_name='live_assistant_subtitle_retry' THEN 1 ELSE 0 END) AS retry
 FROM immdata.user_behaviour
 WHERE created_ts >= '2026-11-16 00:00:00' AND created_ts < '2026-11-23 00:00:00'
   AND event_name LIKE 'live_assistant_subtitle_%'
 GROUP BY ex_char_arg9, platform
)
SELECT platform,
 count(*) AS starts,
 count_if(ok=1) AS ok, count_if(fail=1) AS fail,
 count_if(cl=1) AS close, count_if(intr=1) AS intr,
 round(100.0*count_if(ok=1)/count(*),1) AS ok_pct,
 round(100.0*count_if(fail=1)/count(*),1) AS fail_pct,
 count_if(retry=1) AS with_retry
FROM a WHERE s=1
GROUP BY platform ORDER BY starts DESC;

-- @Q7 关闭原因（ex_char_arg2）：page_navigation / tab_closed / quick_menu / other
--     无 live_ended / unknown；设计稿的 manual_close 事件仍 0 条 ⇒ 这些不是「手动取消」
SELECT
 CASE WHEN ex_char_arg1 IS NULL THEN 'unknown'
      ELSE get(try_cast(ex_char_arg1 AS VARIANT),'video_platform')::STRING END AS platform,
 ex_char_arg2 AS close_reason, count(*) AS n
FROM immdata.user_behaviour
WHERE created_ts >= '2026-11-16 00:00:00' AND created_ts < '2026-11-23 00:00:00'
  AND event_name='live_assistant_subtitle_close'
GROUP BY platform, close_reason ORDER BY platform, n DESC;

-- @Q8 失败阶段 × 错误码（unknown 与 youtube 以 session_start_failed 为主）
SELECT
 CASE WHEN ex_char_arg1 IS NULL THEN 'unknown'
      ELSE get(try_cast(ex_char_arg1 AS VARIANT),'video_platform')::STRING END AS platform,
 ex_char_arg2 AS fail_stage, ex_char_arg3 AS err, count(*) AS n
FROM immdata.user_behaviour
WHERE created_ts >= '2026-11-16 00:00:00' AND created_ts < '2026-11-23 00:00:00'
  AND event_name='live_assistant_subtitle_failed'
GROUP BY platform, fail_stage, err ORDER BY platform, n DESC;

-- ===== 14:59 追问：启动->结果的闭合机制 =====
-- @Q9 每个 start attempt 的结果事件种类数（1 或 2，无 0 = 必有结果）
WITH starts AS (
 SELECT ex_char_arg9 AS attempt,
  CASE WHEN ex_char_arg1 IS NULL THEN 'unknown'
       ELSE get(try_cast(ex_char_arg1 AS VARIANT),'video_platform')::STRING END AS platform
 FROM immdata.user_behaviour
 WHERE created_ts >= '2026-11-16 00:00:00' AND created_ts < '2026-11-23 00:00:00'
   AND event_name='live_assistant_subtitle_start' GROUP BY ex_char_arg9, platform
), results AS (
 SELECT ex_char_arg9 AS attempt, count(DISTINCT event_name) AS kinds
 FROM immdata.user_behaviour
 WHERE created_ts >= '2026-11-16 00:00:00' AND created_ts < '2026-11-23 00:00:00'
   AND event_name IN ('live_assistant_subtitle_success','live_assistant_subtitle_failed',
                      'live_assistant_subtitle_close','live_assistant_subtitle_interrupted')
 GROUP BY ex_char_arg9
)
SELECT s.platform, coalesce(r.kinds,-1) AS result_kinds, count(*) AS attempts
FROM starts s LEFT JOIN results r ON s.attempt=r.attempt
GROUP BY s.platform, result_kinds ORDER BY s.platform, result_kinds;

-- @Q10 孤儿结果：结果事件找不到对应 start（本窗应为空）
WITH starts AS (
 SELECT DISTINCT ex_char_arg9 AS attempt FROM immdata.user_behaviour
 WHERE created_ts >= '2026-11-16 00:00:00' AND created_ts < '2026-11-23 00:00:00'
   AND event_name='live_assistant_subtitle_start'
)
SELECT event_name, count(*) AS orphan_events, count(DISTINCT ex_char_arg9) AS orphan_attempts
FROM immdata.user_behaviour
WHERE created_ts >= '2026-11-16 00:00:00' AND created_ts < '2026-11-23 00:00:00'
  AND event_name IN ('live_assistant_subtitle_success','live_assistant_subtitle_failed',
                     'live_assistant_subtitle_close','live_assistant_subtitle_interrupted')
  AND ex_char_arg9 NOT IN (SELECT attempt FROM starts)
GROUP BY event_name;

-- @Q11 双结果组合与结果相对 start 的时间顺序
WITH st AS (
 SELECT ex_char_arg9 AS attempt, min(created_ts) AS t0 FROM immdata.user_behaviour
 WHERE created_ts >= '2026-11-16 00:00:00' AND created_ts < '2026-11-23 00:00:00'
   AND event_name='live_assistant_subtitle_start' GROUP BY ex_char_arg9
)
SELECT r.event_name, count(*) AS events,
 count_if(r.created_ts < s.t0) AS before_start,
 round(avg(date_diff('second', s.t0, r.created_ts)),1) AS avg_lag_s
FROM immdata.user_behaviour r JOIN st s ON r.ex_char_arg9=s.attempt
WHERE r.created_ts >= '2026-11-16 00:00:00' AND r.created_ts < '2026-11-23 00:00:00'
  AND r.event_name IN ('live_assistant_subtitle_success','live_assistant_subtitle_failed',
                       'live_assistant_subtitle_close','live_assistant_subtitle_interrupted')
GROUP BY r.event_name ORDER BY events DESC;
