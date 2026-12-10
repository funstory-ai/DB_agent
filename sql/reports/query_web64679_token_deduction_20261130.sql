-- Web #64679 额度扣减流水核查（T152）
-- 账号：2130309726@qq.com -> imt_userinfo.id = 7821502
-- 需求窗：北京 11-29 全天 + 北京 11-30 12:55-13:15（仅查历史，工单保持 Open）
-- 结论提要：两窗均 0 笔；全历史 2,002 笔全部落在 UTC 11-29 16:17:15~17:04:32
--          = 北京 11-30 00:17:15~01:04:32。所有关联键唯一，无重复扣减。
-- 只读；token_used_aw 约 12.5 亿行，务必带 userid + UTC 粗过滤。

-- Q1 账号定位
SELECT id, email, createtime, isdeleted
FROM immdata.imt_userinfo
WHERE LOWER(email) = '2130309726@qq.com';

-- Q2 两需求窗命中数（UTC 粗过滤，北京日换算）
SELECT
  COUNT(*) AS total_rows,
  SUM(CASE WHEN timestamp >= '2026-11-28 16:00:00' AND timestamp < '2026-11-29 16:00:00'
           THEN 1 ELSE 0 END) AS bj_1129_full_day,
  SUM(CASE WHEN timestamp >= '2026-11-30 04:55:00' AND timestamp < '2026-11-30 05:15:00'
           THEN 1 ELSE 0 END) AS bj_1130_1255_1315,
  SUM(CASE WHEN timestamp >= '2026-11-29 16:00:00' AND timestamp < '2026-11-30 16:00:00'
           THEN 1 ELSE 0 END) AS bj_1130_full_day,
  SUM(CASE WHEN timestamp >= '2026-11-29 00:00:00' AND timestamp < '2026-11-30 00:00:00'
           THEN 1 ELSE 0 END) AS utc_1129_raw
FROM immdata.token_used_aw
WHERE userid = 7821502
  AND timestamp >= '2026-11-28 16:00:00'
  AND timestamp <  '2026-11-30 16:00:00';

-- Q3 全历史起止 + token 合计（确认唯一一批）
SELECT
  COUNT(*) AS n,
  MIN(timestamp) AS utc_first, MAX(timestamp) AS utc_last,
  MIN(date_add(hour, 8, timestamp)) AS bj_first, MAX(date_add(hour, 8, timestamp)) AS bj_last,
  SUM(inputusage) AS in_tok, SUM(outputusage) AS out_tok,
  SUM(inputusage + outputusage) AS total_tok
FROM immdata.token_used_aw
WHERE userid = 7821502;

-- Q4 重复扣减检测：关联键唯一性（应各 = 行数，routeattemptid 1 个 NULL）
SELECT
  COUNT(*) AS n,
  COUNT(DISTINCT businessid)   AS u_businessid,
  COUNT(DISTINCT actionid)     AS u_actionid,
  COUNT(DISTINCT traceid)      AS u_traceid,
  COUNT(DISTINCT routeattemptid) AS u_routeattemptid,
  SUM(CASE WHEN routeattemptid IS NULL THEN 1 ELSE 0 END) AS null_routeattemptid
FROM immdata.token_used_aw
WHERE userid = 7821502;

-- Q4b 精确重复键（若有应为空）
SELECT businessid, COUNT(*) AS c
FROM immdata.token_used_aw
WHERE userid = 7821502
GROUP BY businessid HAVING COUNT(*) > 1;

SELECT routeattemptid, COUNT(*) AS c
FROM immdata.token_used_aw
WHERE userid = 7821502 AND routeattemptid IS NOT NULL
GROUP BY routeattemptid HAVING COUNT(*) > 1;

-- Q5 逐分钟扣减分布（北京时间）
SELECT
  date_add(hour, 8, timestamp) AS bj_ts,
  inputusage, outputusage, inputusage + outputusage AS token,
  recordtype, countername, productline, providername,
  businessid, actionid, traceid, routeattemptid
FROM immdata.token_used_aw
WHERE userid = 7821502
ORDER BY timestamp;

-- Q6 日汇总时区确认：dt_bj 由 ETL 用 DATE(add_hours(created_ts,8)) 生成 = 北京自然日；
--     水位停留 11-29（12:55 时 11-30 日汇总尚未产出）。
SELECT dt_bj, SUM(events) AS events, MIN(update_time) AS update_time
FROM immdata.imm_translate_model_daily_perf
WHERE dt_bj >= '2026-11-27'
GROUP BY dt_bj ORDER BY dt_bj;

-- 附：相似邮箱账号（6161374）在两窗的命中，排除串号
SELECT COUNT(*) AS n, MIN(timestamp) AS mn, MAX(timestamp) AS mx
FROM immdata.token_used_aw
WHERE userid = 6161374;

-- ===== 追加：请求形状 / 是否同一请求反复打 =====
-- A1 token 形状 + 关联键唯一性（一次出全）
SELECT COUNT(*) AS n,
  COUNT(DISTINCT businessid) AS u_biz, COUNT(DISTINCT actionid) AS u_act,
  COUNT(DISTINCT traceid) AS u_trace, COUNT(DISTINCT routeattemptid) AS u_route,
  quantile_cont(0.25)(inputusage) AS in_p25, quantile_cont(0.5)(inputusage) AS in_med,
  quantile_cont(0.75)(inputusage) AS in_p75, MAX(inputusage) AS in_max,
  quantile_cont(0.25)(outputusage) AS out_p25, quantile_cont(0.5)(outputusage) AS out_med,
  quantile_cont(0.75)(outputusage) AS out_p75, MAX(outputusage) AS out_max,
  COUNT(DISTINCT clientip) AS ip_cnt
FROM immdata.token_used_aw
WHERE userid = 7821502
  AND timestamp >= '2026-11-29 16:00:00' AND timestamp < '2026-11-30 05:15:00';

-- A2 重复 token 组合（按次数排序；若为同内容重放会集中）
SELECT inputusage, outputusage, COUNT(*) AS c
FROM immdata.token_used_aw
WHERE userid = 7821502
GROUP BY inputusage, outputusage
HAVING COUNT(*) > 1
ORDER BY c DESC LIMIT 20;

-- A3 6 秒内同 token 对（重试嫌疑；逐一核对键是否不同）
SELECT a.timestamp AS t1, b.timestamp AS t2,
  a.inputusage, a.outputusage,
  a.providername AS p1, b.providername AS p2,
  a.businessid AS biz1, b.businessid AS biz2,
  a.traceid AS tr1, b.traceid AS tr2
FROM immdata.token_used_aw a
JOIN immdata.token_used_aw b
  ON a.userid = b.userid AND a.inputusage = b.inputusage AND a.outputusage = b.outputusage
 AND b.timestamp > a.timestamp
 AND b.timestamp <= date_add(second, 6, a.timestamp)
WHERE a.userid = 7821502
  AND a.timestamp >= '2026-11-29 16:00:00' AND a.timestamp < '2026-11-30 05:15:00';

-- A4 埋点扇出：Netflix 字幕事件（同设备、同窗）
SELECT created_ts, ex_char_arg1, ex_char_arg2, ex_int_arg1
FROM immdata.user_behaviour
WHERE device_id = 'pvwF6z62OpsqqaDLvWBJTk2TQpFkIaisSCY0k0KF1BMTJlVl0EAB3Ghy8uIfjjZF'
  AND event_name = 'translate_video_subtitle'
  AND created_ts >= '2026-11-29 16:00:00' AND created_ts < '2026-11-30 05:15:00'
ORDER BY created_ts;

-- A5 routing_ledger 水位（证明无 attemptindex 可用）
SELECT MAX(startedat) AS max_startedat, COUNT(*) AS n
FROM immdata.routing_ledger
WHERE startedat >= '2026-11-28 00:00:00';

-- ===== 追加 2：剩余 1,970,622 token 的场景 / 站点归因 =====
-- A6 场景维度：productline 分组（unknow = 未标注，不是具体场景）
SELECT productline, COUNT(*) AS n, SUM(inputusage + outputusage) AS tok
FROM immdata.token_used_aw
WHERE userid = 7821502
  AND timestamp >= '2026-11-29 16:00:00' AND timestamp < '2026-11-30 05:15:00'
GROUP BY productline ORDER BY n DESC;

-- A6b 站点可得性：流水无 site 字段；clientip 是出口 IP，不等于站点
SELECT COUNT(*) AS n,
  COUNT(DISTINCT productline) AS u_productline,
  COUNT(DISTINCT clientip) AS u_clientip,
  COUNT(DISTINCT businessid) AS u_businessid,
  SUM(inputusage + outputusage) AS tok
FROM immdata.token_used_aw
WHERE userid = 7821502
  AND timestamp >= '2026-11-29 16:00:00' AND timestamp < '2026-11-30 05:15:00';

-- A7 剩余 1,968 笔按模型拆分（非场景维度）
SELECT productline, resourcename, actualresourceid,
  COUNT(*) AS n, SUM(inputusage + outputusage) AS tok
FROM immdata.token_used_aw
WHERE userid = 7821502
  AND timestamp >= '2026-11-29 16:00:00' AND timestamp < '2026-11-30 05:15:00'
  AND productline = 'unknow'
GROUP BY productline, resourcename, actualresourceid ORDER BY tok DESC;

-- A8 剩余 1,968 笔按上游拆分（非场景维度）
SELECT providername, COUNT(*) AS n, SUM(inputusage + outputusage) AS tok
FROM immdata.token_used_aw
WHERE userid = 7821502
  AND timestamp >= '2026-11-29 16:00:00' AND timestamp < '2026-11-30 05:15:00'
  AND productline = 'unknow'
GROUP BY providername ORDER BY tok DESC;

-- A9 对照：正常日 productline 有多种场景取值，证明 unknow 是兜底/未标注
SELECT productline, COUNT(*) AS n
FROM immdata.token_used_aw
WHERE timestamp >= '2026-11-29 00:00:00' AND timestamp < '2026-11-30 00:00:00'
GROUP BY productline ORDER BY n DESC LIMIT 20;

-- A10 更正证据：字幕埋点 translation_service 时段（服务/模型双对齐）
SELECT created_ts, translation_service, ex_char_arg1, ex_char_arg2, site_host, real_ip
FROM immdata.user_behaviour
WHERE device_id = 'pvwF6z62OpsqqaDLvWBJTk2TQpFkIaisSCY0k0KF1BMTJlVl0EAB3Ghy8uIfjjZF'
  AND event_name = 'translate_video_subtitle'
  AND created_ts >= '2026-11-29 16:00:00' AND created_ts < '2026-11-30 05:15:00'
ORDER BY created_ts;

-- A11 unknow 各模型时段（与 A10 服务时段对照：
--     openai-pro 00:20:50–00:21:25(BJ) ≈ openai/gpt-6-luna 账本 00:20:51–00:21:43）
SELECT resourcename, COUNT(*) AS n,
  date_add(hour, 8, MIN(timestamp)) AS bj_first,
  date_add(hour, 8, MAX(timestamp)) AS bj_last,
  SUM(inputusage + outputusage) AS tok
FROM immdata.token_used_aw
WHERE userid = 7821502
  AND timestamp >= '2026-11-29 16:00:00' AND timestamp < '2026-11-30 05:15:00'
  AND productline = 'unknow'
GROUP BY resourcename ORDER BY tok DESC;

-- A12 分钟级对齐：主体 1,304 笔在 00:24-00:30 无任何埋点（决定性问题）
SELECT date_add(hour, 8, timestamp) AS bj_ts, COUNT(*) AS n,
  SUM(inputusage + outputusage) AS tok, resourcename, clientip
FROM immdata.token_used_aw
WHERE userid = 7821502 AND productline = 'unknow'
  AND timestamp >= '2026-11-29 16:00:00' AND timestamp < '2026-11-30 05:15:00'
GROUP BY bj_ts, resourcename, clientip ORDER BY bj_ts;

-- A13 IP 链路分离：unknow 全 119.4.133.76，subtitle_* 全 185.220.239.18
SELECT productline, clientip, COUNT(*) AS n, SUM(inputusage + outputusage) AS tok
FROM immdata.token_used_aw
WHERE userid = 7821502
GROUP BY productline, clientip ORDER BY n DESC;

-- A14 设备登录 IP（=埋点 real_ip，≠ unknow clientip）
SELECT deviceid, lastloginip FROM immdata.imt_deviceinfo WHERE userid = 7821502;

-- A15 日表仅有模型维度、无业务场景（translatetype=模型名）
SELECT dates, deepseek, openai, deepseek__translatetype, openai__translatetype
FROM immdata.imm_token_used WHERE userid = 7821502 AND dates >= '2026-11-28';

-- ===== 追问：119.4.133.76 全库出现范围 + 是否机房/服务 IP =====
-- A16 IP 全历史：3,667 笔 / 2 账号 / 11-28~11-29，productline 全 unknow
SELECT clientip, COUNT(*) AS n, COUNT(DISTINCT userid) AS u,
  MIN(timestamp) AS mn, MAX(timestamp) AS mx,
  COUNT(DISTINCT productline) AS u_pl
FROM immdata.token_used_aw WHERE clientip = '119.4.133.76';

-- A17 按账号拆：工单账号 1,968 vs 共用设备老账号 7377474 1,699
SELECT userid, COUNT(*) AS n, SUM(inputusage + outputusage) AS tok,
  MIN(timestamp) AS mn, MAX(timestamp) AS mx
FROM immdata.token_used_aw WHERE clientip = '119.4.133.76'
GROUP BY userid ORDER BY n DESC;

-- A18 同段其它 IP（119.4.133.x）跨月分散、每 IP 1~2 账号
SELECT clientip, COUNT(*) AS n, COUNT(DISTINCT userid) AS u,
  MIN(timestamp) AS mn, MAX(timestamp) AS mx
FROM immdata.token_used_aw WHERE clientip LIKE '119.4.133.%'
GROUP BY clientip ORDER BY n DESC LIMIT 20;

-- A19 两个账号共用同一 deviceid；lastloginip 都不是 119.4.133.76
SELECT userid, deviceid, useremail, lastloginip, lastlogintime, createtime
FROM immdata.imt_deviceinfo
WHERE deviceid = 'pvwF6z62OpsqqaDLvWBJTk2TQpFkIaisSCY0k0KF1BMTJlVl0EAB3Ghy8uIfjjZF';

-- A20 对照：真正服务型出口的形态（193.123.225.66 单账号 1.76 亿笔）
SELECT clientip, COUNT(*) AS n, COUNT(DISTINCT userid) AS u
FROM immdata.token_used_aw
WHERE clientip IN ('193.123.225.66', '64.110.83.35', '2a06:98c0:3600::103')
GROUP BY clientip ORDER BY n DESC;

-- A21 该 IP 在埋点/访问日志 0 命中（11-28~11-30，仅举 user_behaviour）
SELECT COUNT(*) AS n
FROM immdata.user_behaviour
WHERE real_ip = '119.4.133.76'
  AND created_ts >= '2026-11-28 00:00:00' AND created_ts < '2026-11-30 12:00:00';

-- 归属查证（库外，RDAP 公开注册信息，非 SQL）：
--   119.4.0.0-119.7.255.255 = UNICOM-SC / China Unicom 四川省网（ALLOCATED PORTABLE, CN）
--   185.220.238.0-185.220.239.255 = AKARI-JP-TYO1-01 / Akari Networks Tokyo（对照）
--   结论：非机房/服务 IP，系普通宽带出口；RDAP 只证注册归属，不证是否代理。

-- ===== 追问：197万 token 的模型/上游可疑点 =====
-- A22 模型 x 上游矩阵（每模型分散到 3 家上游，但每笔 businessid 唯一）
SELECT resourcename, requestedresourceid, actualresourceid, providername,
 COUNT(*) AS n, SUM(inputusage) AS i, SUM(outputusage) AS o, SUM(inputusage+outputusage) AS tok
FROM immdata.token_used_aw
WHERE userid = 7821502 AND productline = 'unknow'
  AND timestamp >= '2026-11-29 16:00:00' AND timestamp < '2026-11-30 05:15:00'
GROUP BY resourcename, requestedresourceid, actualresourceid, providername
ORDER BY tok DESC;

-- A23 各上游时段：openai 155 笔全部挤在 BJ 00:20:51-00:21:43（52 秒）
SELECT providername, resourcename, COUNT(*) AS n, SUM(inputusage+outputusage) AS tok,
  date_add(hour, 8, MIN(timestamp)) AS bj_first, date_add(hour, 8, MAX(timestamp)) AS bj_last
FROM immdata.token_used_aw
WHERE userid = 7821502 AND productline = 'unknow'
  AND timestamp >= '2026-11-29 16:00:00' AND timestamp < '2026-11-30 05:15:00'
GROUP BY providername, resourcename ORDER BY bj_first;

-- A24 扣减额恒等式：delta = input+output 全 2002/2002 命中，无额外倍数
SELECT SUM(delta) AS sum_delta, SUM(inputusage+outputusage) AS sum_tok,
 SUM(CASE WHEN delta = inputusage+outputusage THEN 1 ELSE 0 END) AS eq, COUNT(*) AS n
FROM immdata.token_used_aw WHERE userid = 7821502;

-- A25 同 IP 老账号 7377474 的形状对照（output/input 比 0.525 vs 0.520，稳定模式）
SELECT userid, COUNT(*) AS n, AVG(inputusage) AS avg_i, AVG(outputusage) AS avg_o,
 AVG(outputusage / inputusage) AS ratio
FROM immdata.token_used_aw
WHERE userid IN (7821502, 7377474) AND productline = 'unknow' AND clientip = '119.4.133.76'
GROUP BY userid;

-- A26 视频/字幕文件 34 笔的模型构成：全部 deepseek-v4.1-flash-1017（与 197万主力同模型）
SELECT productline, resourcename, requestedresourceid, actualresourceid, providername,
 COUNT(*) AS n, SUM(inputusage + outputusage) AS tok,
 date_add(hour, 8, MIN(timestamp)) AS bj_first, date_add(hour, 8, MAX(timestamp)) AS bj_last
FROM immdata.token_used_aw
WHERE userid = 7821502 AND productline IN ('subtitle_video', 'subtitle_file')
GROUP BY productline, resourcename, requestedresourceid, actualresourceid, providername
ORDER BY productline, tok DESC;

-- ===== 追问：哪些正常服务会报 unknown/unknow =====
-- A27 全库 productline 取值分布（近2天）：注意 unknow(错拼) 与 unknown(正确拼) 是两类
SELECT productline, COUNT(*) AS n, COUNT(DISTINCT userid) AS u, SUM(inputusage+outputusage) AS tok
FROM immdata.token_used_aw
WHERE timestamp >= '2026-11-28 00:00:00' AND timestamp < '2026-11-30 12:00:00'
GROUP BY productline ORDER BY n DESC;

-- A28 unknown(正确拼) = DeepL 专属额度，与 unknow 完全不同源
SELECT productline, resourcename, providername, countername, COUNT(*) AS n
FROM immdata.token_used_aw
WHERE productline IN ('unknow','unknown')
  AND timestamp >= '2026-11-28 00:00:00' AND timestamp < '2026-11-30 12:00:00'
GROUP BY productline, resourcename, providername, countername ORDER BY n DESC LIMIT 20;

-- A29 unknow 里 auto 路由占一半（262万/517万，6万账号）
SELECT CASE WHEN requestedresourceid='auto' THEN 'auto' ELSE 'named' END AS req_type,
 COUNT(*) AS n, COUNT(DISTINCT userid) AS u
FROM immdata.token_used_aw
WHERE productline='unknow' AND timestamp >= '2026-11-28 00:00:00' AND timestamp < '2026-11-30 12:00:00'
GROUP BY req_type;

-- A30 同账号同时出现 unknow + 明确功能标签（32/80 账号）
SELECT userid, productline, COUNT(*) AS n
FROM immdata.token_used_aw
WHERE userid IN (SELECT DISTINCT userid FROM immdata.token_used_aw
  WHERE productline='unknow' AND timestamp >= '2026-11-29 00:00:00' AND timestamp < '2026-11-30 00:00:00' LIMIT 80)
  AND timestamp >= '2026-11-29 00:00:00' AND timestamp < '2026-11-30 00:00:00'
GROUP BY userid, productline ORDER BY userid, n DESC;

-- 设备-时间对齐（Python 侧跑，非 SQL）：80 账号 / 968 设备 / 7,909 笔 unknow 中
-- 2,651 笔在前 60s 匹配到埋点事件：translate_page 1,930 / translate_video_subtitle 519 /
-- mouse_hover_translate 159 / open_pdf_page 34 / selection_translate 8 / translate_input 1
-- ⇒ 网页、视频字幕、悬停、PDF、划词、输入框等正常功能都会产生 unknow 扣减。
