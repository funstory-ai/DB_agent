-- T138 视频翻译用设备数上周暴增核查（北京日 2026-11-16~11-22 vs 11-09~11-15）
-- 只读。user_behaviour 百亿级：一律用 created_ts 常量范围粗过滤保分区裁剪，
-- 北京日切分用 date_add(hour,8,created_ts)，禁止 WHERE 里对时间列套函数（P017）。

-- Q1 全平台逐日设备数/事件数/新设备数（imm_view_dau 同源，基准曲线）
SELECT dates, translate_video_subtitle AS dev, translate_video_subtitle_event AS ev,
       round(translate_video_subtitle_event / nullif(translate_video_subtitle,0),2) AS ev_per_dev
FROM immdata.imm_view_dau
WHERE dates BETWEEN '2026-10-12' AND '2026-11-22'
ORDER BY dates;

-- Q2 周汇总对照（上周 vs 前一周）
SELECT CASE WHEN dates BETWEEN '2026-11-16' AND '2026-11-22' THEN 'W_last' ELSE 'W_prev' END wk,
       sum(device_count) dev_sum, round(avg(device_count),0) dev_per_dimrow,
       sum(event_count) ev_sum, sum(new_device_count) newdev_sum
FROM immdata.imm_event_device_count_by_utf8_day
WHERE dates BETWEEN '2026-11-09' AND '2026-11-22'
  AND event_name='translate_video_subtitle'
GROUP BY wk ORDER BY wk;

-- Q3 按 os/browser 分组定位增量来源（w_this 为 7 天合计；w_prev 为前 14 天合计/2 = 7 天等价）
SELECT os_name, browser_name,
       sum(if(dates BETWEEN '2026-11-16' AND '2026-11-22', device_count,0)) w_this,
       sum(if(dates BETWEEN '2026-11-02' AND '2026-11-15', device_count,0))/2 w_prev_week_eq,
       sum(if(dates BETWEEN '2026-11-16' AND '2026-11-22', event_count,0)) ev_this,
       sum(if(dates BETWEEN '2026-11-02' AND '2026-11-15', event_count,0))/2 ev_prev_week_eq
FROM immdata.imm_event_device_count_by_utf8_day
WHERE dates BETWEEN '2026-11-02' AND '2026-11-22'
  AND event_name='translate_video_subtitle'
GROUP BY os_name,browser_name ORDER BY w_this DESC;

-- Q4 Windows Edge/Chrome/Opera 逐日细看（起点）
SELECT dates, browser_name, sum(device_count) dev, sum(new_device_count) newdev, sum(event_count) ev
FROM immdata.imm_event_device_count_by_utf8_day
WHERE dates BETWEEN '2026-11-02' AND '2026-11-22'
  AND event_name='translate_video_subtitle' AND os_name='Windows'
  AND browser_name IN ('Microsoft Edge','Chrome','Opera')
GROUP BY dates,browser_name ORDER BY dates,browser_name;

-- Q5 原始行为表逐日（北京日）× 浏览器 × bilibili 平台设备数（交叉验证 Q4）
SELECT to_date(date_add(hour,8,created_ts)) bj, browser_name,
       count(distinct device_id) dev, count(*) n,
       count(distinct if(ex_char_arg2='bilibili',device_id,null)) bili_dev
FROM immdata.user_behaviour
WHERE created_ts >= '2026-11-13 16:00:00' AND created_ts < '2026-11-20 16:00:00'
  AND event_name='translate_video_subtitle' AND os_name='Windows'
  AND browser_name IN ('Microsoft Edge','Chrome')
GROUP BY bj,browser_name ORDER BY bj,browser_name;

-- Q6 Edge 增量分解：bilibili vs 非 bilibili（结论核心）
SELECT to_date(date_add(hour,8,created_ts)) bj,
       count(distinct device_id) dev,
       count(distinct if(ex_char_arg2='bilibili',device_id,null)) bili,
       count(distinct if(ex_char_arg2<>'bilibili' OR ex_char_arg2 IS NULL,device_id,null)) nonbili
FROM immdata.user_behaviour
WHERE created_ts >= '2026-11-15 16:00:00' AND created_ts < '2026-11-18 16:00:00'
  AND event_name='translate_video_subtitle' AND os_name='Windows' AND browser_name='Microsoft Edge'
GROUP BY bj ORDER BY bj;

-- Q7 版本放量：BJ11-16 → BJ11-17 v1.35.2 从 6k 跳到 66k 台（Edge）
SELECT to_date(date_add(hour,8,created_ts)) bj, version,
       count(distinct device_id) dev, count(*) n
FROM immdata.user_behaviour
WHERE created_ts >= '2026-11-15 16:00:00' AND created_ts < '2026-11-20 16:00:00'
  AND event_name='translate_video_subtitle' AND os_name='Windows' AND browser_name='Microsoft Edge'
GROUP BY bj,version HAVING dev>100 ORDER BY bj,dev DESC;

-- Q8 上报字段变更旁证：v1.35.2+ 才填 ex_char_arg2(视频平台)/ex_char_arg7(字幕来源)
SELECT version,
       CASE WHEN ex_char_arg2 IS NULL OR ex_char_arg2='' THEN 'NULL' ELSE 'FILLED' END arg2,
       count(*) n, count(distinct device_id) dev
FROM immdata.user_behaviour
WHERE created_ts >= '2026-11-15 16:00:00' AND created_ts < '2026-11-20 16:00:00'
  AND event_name='translate_video_subtitle' AND os_name='Windows' AND browser_name='Microsoft Edge'
GROUP BY version,arg2 ORDER BY n DESC LIMIT 12;

-- Q9 新增设备是否真新账号：11-17 Edge 视频设备里，前一日已用视频/已活跃/全新
WITH d16v AS (SELECT DISTINCT device_id FROM immdata.user_behaviour
 WHERE created_ts >= '2026-11-15 16:00:00' AND created_ts < '2026-11-16 16:00:00'
 AND event_name='translate_video_subtitle'),
 any16 AS (SELECT DISTINCT device_id FROM immdata.user_behaviour
 WHERE created_ts >= '2026-11-15 16:00:00' AND created_ts < '2026-11-16 16:00:00'),
 e17 AS (SELECT DISTINCT device_id FROM immdata.user_behaviour
 WHERE created_ts >= '2026-11-16 16:00:00' AND created_ts < '2026-11-17 16:00:00'
 AND event_name='translate_video_subtitle' AND os_name='Windows' AND browser_name='Microsoft Edge')
SELECT count(*) edge_dev_17,
       count_if(d16v.device_id IS NOT NULL) seen_video_prev_day,
       count_if(d16v.device_id IS NULL AND any16.device_id IS NOT NULL) active_other_event_prev_day,
       count_if(d16v.device_id IS NULL AND any16.device_id IS NULL) truly_absent_prev_day
FROM e17 LEFT JOIN d16v ON e17.device_id=d16v.device_id
LEFT JOIN any16 ON e17.device_id=any16.device_id;

-- Q10 渠道构成：bilibili 新增视频设备 × 安装渠道（imt_deviceinfo 仅覆盖桌面，移动端 P037 缺口）
WITH v AS (SELECT DISTINCT device_id FROM immdata.user_behaviour
 WHERE created_ts >= '2026-11-16 16:00:00' AND created_ts < '2026-11-19 16:00:00'
 AND event_name='translate_video_subtitle' AND ex_char_arg2='bilibili'),
 di AS (SELECT deviceid, max(installchannel) ch FROM immdata.imt_deviceinfo GROUP BY deviceid)
SELECT coalesce(di.ch,'(no deviceinfo)') ch, count(*) dev
FROM v LEFT JOIN di ON v.device_id=di.deviceid GROUP BY ch ORDER BY dev DESC;

-- Q11 对照：直播助手字幕事件同窗（排除「暴增来自直播助手」的可能）
SELECT to_date(date_add(hour,8,created_ts)) bj, event_name, count(*) n, count(distinct device_id) dev
FROM immdata.user_behaviour
WHERE created_ts >= '2026-11-09 16:00:00' AND created_ts < '2026-11-23 00:00:00'
  AND event_name IN ('live_assistant_subtitle_start','live_assistant_subtitle_success')
GROUP BY bj,event_name ORDER BY bj,event_name;

-- ===== 二次复核（11-23）：AI 字幕是独立功能，与视频翻译分开 =====

-- Q12 插件自身 AI 字幕独立事件 use_ai_subtitle / ai_subtitle_click 逐日（暴增期应平稳）
SELECT to_date(date_add(hour,8,created_ts)) bj, event_name,
       count(*) n, count(distinct device_id) dev
FROM immdata.user_behaviour
WHERE created_ts >= '2026-11-13 16:00:00' AND created_ts < '2026-11-20 16:00:00'
  AND event_name IN ('use_ai_subtitle','ai_subtitle_click')
GROUP BY bj,event_name ORDER BY bj,event_name;

-- Q13 暴增主体来源构成：translate_video_subtitle 按 subtitle_source(ex_char_arg7) 拆
--     site=B站站点字幕轨(aisubtitle.hdslb.com)；unknown=插件AI字幕挂载；auto_adapt=自动适配
SELECT to_date(date_add(hour,8,created_ts)) bj, coalesce(ex_char_arg7,'(null)') src,
       count(distinct device_id) dev, count(*) n
FROM immdata.user_behaviour
WHERE created_ts >= '2026-11-15 16:00:00' AND created_ts < '2026-11-19 16:00:00'
  AND event_name='translate_video_subtitle' AND os_name='Windows'
GROUP BY bj,src ORDER BY bj,dev DESC;

-- Q14 全平台版本切换：v1.34.x → v>=1.35.2 在 11-16/17 的放量（真实增长伴随版本升级）
SELECT to_date(date_add(hour,8,created_ts)) bj,
       CASE WHEN version>='1.35.2' THEN 'v>=1.35.2'
            WHEN version>='1.35.0' THEN 'v1.35.0-1'
            WHEN version>='1.34.0' THEN 'v1.34.x' ELSE 'other' END ver,
       count(distinct device_id) dev, count(*) n
FROM immdata.user_behaviour
WHERE created_ts >= '2026-11-14 16:00:00' AND created_ts < '2026-11-20 16:00:00'
  AND event_name='translate_video_subtitle'
GROUP BY bj,ver ORDER BY bj,ver;

-- Q15 判定「补上报 vs 真新增」：BJ11-17 B站site翻译设备的上一日行为分层
--     did_video_prev=老用户新增行为 / active_other_prev=存量活跃设备 / absent_prev=真新设备
WITH cur AS (
 SELECT DISTINCT device_id FROM immdata.user_behaviour
 WHERE created_ts >= '2026-11-16 16:00:00' AND created_ts < '2026-11-17 16:00:00'
  AND event_name='translate_video_subtitle' AND ex_char_arg2='bilibili' AND ex_char_arg7='site'),
v16 AS (SELECT DISTINCT device_id FROM immdata.user_behaviour
 WHERE created_ts >= '2026-11-15 16:00:00' AND created_ts < '2026-11-16 16:00:00'
  AND event_name='translate_video_subtitle'),
a16 AS (SELECT DISTINCT device_id FROM immdata.user_behaviour
 WHERE created_ts >= '2026-11-15 16:00:00' AND created_ts < '2026-11-16 16:00:00')
SELECT count(*) bili_site_dev,
       count_if(v16.device_id IS NOT NULL) did_video_prev,
       count_if(v16.device_id IS NULL AND a16.device_id IS NOT NULL) active_other_prev,
       count_if(v16.device_id IS NULL AND a16.device_id IS NULL) absent_prev
FROM cur LEFT JOIN v16 ON cur.device_id=v16.device_id
LEFT JOIN a16 ON cur.device_id=a16.device_id;

-- Q16 字段填充率：验证 arg7 是版本切换时才打上（旧版空≠旧版无该行为）
SELECT CASE WHEN version>='1.35.2' THEN 'v>=1.35.2' ELSE 'v<1.35.2' END ver,
       count(*) n, count_if(ex_char_arg7 IS NOT NULL AND ex_char_arg7<>'') arg7_filled
FROM immdata.user_behaviour
WHERE created_ts >= '2026-11-15 16:00:00' AND created_ts < '2026-11-17 16:00:00'
  AND event_name='translate_video_subtitle'
GROUP BY ver;

-- Q17 【四次复核·机制】设备级追踪：11-16 旧版(v<1.34.5,无add_v规则块)视频设备 → 11-17 升级跨门槛后 site 上报
--     upgraded_and_site / upgraded_over_gate ≈ 100% 证明「B站站点字幕暴增」由客户端版本跨过规则门槛驱动
WITH old16 AS (
 SELECT DISTINCT device_id FROM immdata.user_behaviour
 WHERE created_ts >= '2026-11-15 16:00:00' AND created_ts < '2026-11-16 16:00:00'
  AND event_name='translate_video_subtitle' AND version < '1.34.5'
), n17 AS (
 SELECT device_id, max(version) mv,
  count_if(ex_char_arg7='site') site_rows,
  count_if(ex_char_arg2='bilibili') bili_rows, count(*) n
 FROM immdata.user_behaviour
 WHERE created_ts >= '2026-11-16 16:00:00' AND created_ts < '2026-11-17 16:00:00'
  AND event_name='translate_video_subtitle' GROUP BY device_id)
SELECT count(*) old_dev_lowver,
       count_if(n17.device_id IS NOT NULL) continued_17,
       count_if(n17.mv >= '1.35.1') upgraded_over_gate,
       count_if(n17.mv >= '1.35.1' AND n17.site_rows>0) upgraded_and_site,
       count_if(n17.mv < '1.35.1') stayed_below_gate
FROM old16 LEFT JOIN n17 ON old16.device_id=n17.device_id;

-- Q18 【四次复核·机制】逐日×版本带 的 site/bilibili 设备：旧版 site 恒为 0，v1.35.2 从 4.8万→27万
SELECT to_date(date_add(hour,8,created_ts)) bj,
 CASE WHEN version>='1.35.2' THEN 'v1.35.2' WHEN version>='1.35.1' THEN 'v1.35.1'
      WHEN version>='1.34.5' THEN 'v1.34.5-1.35.0' ELSE 'v<1.34.5' END vb,
 count(distinct device_id) dev,
 count(distinct if(ex_char_arg7='site',device_id,null)) site_dev,
 count(distinct if(ex_char_arg2='bilibili',device_id,null)) bili_dev
FROM immdata.user_behaviour
WHERE created_ts >= '2026-11-15 16:00:00' AND created_ts < '2026-11-18 16:00:00'
  AND event_name='translate_video_subtitle' AND os_name='Windows'
GROUP BY bj,vb ORDER BY bj,vb;

-- ============ 五次纠偏（用户问「视频翻译设备周涨13%为何」，前四轮答偏B站）============
-- Q19 用户口径：周环比 device_count（视频+13.4% / AI字幕+9.1% / 其余业务跌）——字幕类逆势涨、非普涨
SELECT event_name,
 sum(if(dates BETWEEN '2026-11-16' AND '2026-11-22', device_count,0)) dev_last,
 sum(if(dates BETWEEN '2026-11-09' AND '2026-11-15', device_count,0)) dev_prev,
 round(100.0*(sum(if(dates BETWEEN '2026-11-16' AND '2026-11-22', device_count,0))-sum(if(dates BETWEEN '2026-11-09' AND '2026-11-15', device_count,0)))/nullif(sum(if(dates BETWEEN '2026-11-09' AND '2026-11-15', device_count,0)),0),1) pct
FROM immdata.imm_event_device_count_by_utf8_day
WHERE dates BETWEEN '2026-11-09' AND '2026-11-22'
 AND event_name IN ('translate_video_subtitle','use_ai_subtitle','translate_page','selection_translate','translate_input','translate_image','mouse_hover_translate')
GROUP BY event_name ORDER BY pct DESC;

-- Q20 反证：网页翻译同样 11-16→17 切 v1.35.2，但周涨仅0.4% ⇒ 版本升级是全端背景、非字幕涨幅的充分原因
SELECT to_date(date_add(hour,8,created_ts)) bj,
 CASE WHEN version>='1.35.2' THEN 'v1.35.2' WHEN version>='1.34.0' THEN 'v1.34.x' ELSE 'other' END vb,
 count(distinct device_id) dev
FROM immdata.user_behaviour
WHERE created_ts >= '2026-11-15 16:00:00' AND created_ts < '2026-11-19 16:00:00'
 AND event_name='translate_page'
GROUP BY bj,vb ORDER BY bj,vb;

-- Q21 存量 vs 拉新（周级）：上周视频翻译设备94.4%前一周已有任意事件，真新设备仅5.6%
WITH lastweek AS (
 SELECT DISTINCT device_id FROM immdata.user_behaviour
 WHERE created_ts >= '2026-11-15 16:00:00' AND created_ts < '2026-11-22 16:00:00'
  AND event_name='translate_video_subtitle'),
pool AS (
 SELECT DISTINCT device_id FROM immdata.user_behaviour
 WHERE created_ts >= '2026-11-08 16:00:00' AND created_ts < '2026-11-16 16:00:00')
SELECT count(*) video_dev_lastweek,
 count_if(p.device_id IS NOT NULL) seen_prior_week_any_event,
 count_if(p.device_id IS NULL) truly_new_device
FROM lastweek l LEFT JOIN pool p ON l.device_id=p.device_id;

-- ============ 六次追踪·终答：聚焦视频翻译 device_count 周涨13% ============
-- Q22 全站去重设备盘子：前周 vs 上周（+0.7%，否证「全站流量变大」）
SELECT count(distinct if(created_ts >= '2026-11-08 16:00:00' AND created_ts < '2026-11-15 16:00:00', device_id, null)) prev_all_dev,
       count(distinct if(created_ts >= '2026-11-15 16:00:00' AND created_ts < '2026-11-22 16:00:00', device_id, null)) last_all_dev
FROM immdata.user_behaviour
WHERE created_ts >= '2026-11-08 16:00:00' AND created_ts < '2026-11-22 16:00:00';

-- Q23 视频翻译按平台周涨幅：Windows Edge +117.8% 占净增78%，其余平台基本持平
SELECT os_name, browser_name,
 sum(if(dates BETWEEN '2026-11-09' AND '2026-11-15', device_count,0)) prev_dev,
 sum(if(dates BETWEEN '2026-11-16' AND '2026-11-22', device_count,0)) last_dev,
 round(100.0*(sum(if(dates BETWEEN '2026-11-16' AND '2026-11-22', device_count,0))-sum(if(dates BETWEEN '2026-11-09' AND '2026-11-15', device_count,0)))/nullif(sum(if(dates BETWEEN '2026-11-09' AND '2026-11-15', device_count,0)),0),1) pct
FROM immdata.imm_event_device_count_by_utf8_day
WHERE dates BETWEEN '2026-11-09' AND '2026-11-22' AND event_name='translate_video_subtitle'
GROUP BY os_name,browser_name HAVING prev_dev>5000 ORDER BY last_dev DESC;

-- Q24 Edge 视频翻译逐日×版本门槛(1.35.1)：11-16前 >=1.35.1 仅90台，11-17 暴增66267台，旧版崩塌
SELECT to_date(date_add(hour,8,created_ts)) bj,
       CASE WHEN version>='1.35.1' THEN '>=1.35.1(new rule)' WHEN version>='1.34.5' THEN '1.34.5-1.35.0' ELSE '<1.34.5' END vb,
       count(distinct device_id) dev, count(*) n
FROM immdata.user_behaviour
WHERE created_ts >= '2026-11-13 16:00:00' AND created_ts < '2026-11-23 00:00:00'
  AND event_name='translate_video_subtitle' AND os_name='Windows' AND browser_name='Microsoft Edge'
GROUP BY bj,vb ORDER BY bj,vb;

-- Q25 AI字幕逐日×版本：同样 11-16→17 从 v1.34.x 切 v1.35.2（跨站点共同原因=同一版本放量，承载平台不同）
SELECT to_date(date_add(hour,8,created_ts)) bj,
       CASE WHEN version>='1.35.2' THEN 'v1.35.2' WHEN version>='1.35.0' THEN 'v1.35.0-1' WHEN version>='1.34.0' THEN 'v1.34.x' ELSE 'v<1.34' END vb,
       count(distinct device_id) dev, count(*) n
FROM immdata.user_behaviour
WHERE created_ts >= '2026-11-13 16:00:00' AND created_ts < '2026-11-23 00:00:00'
  AND event_name='use_ai_subtitle'
GROUP BY bj,vb ORDER BY bj,vb;

-- ============ 七次追踪·机制闭环：回答「只是发版凭什么涨13%」 ============
-- Q26 Edge 视频翻译总量周对比：205,963→448,556（+117.8%，新功能触达面扩大）
SELECT sum(if(dates BETWEEN '2026-11-09' AND '2026-11-15', device_count,0)) prev_dev,
       sum(if(dates BETWEEN '2026-11-16' AND '2026-11-22', device_count,0)) last_dev
FROM immdata.imm_event_device_count_by_utf8_day
WHERE dates BETWEEN '2026-11-09' AND '2026-11-22'
  AND event_name='translate_video_subtitle' AND os_name='Windows' AND browser_name='Microsoft Edge';

-- Q27 11-17 新增 Edge 视频设备来源构成：52,225 台中 50,410 (96.5%) 是 site（B站站点字幕自动挂载路径）
WITH cur AS (
 SELECT device_id, min(if(ex_char_arg7='site',0,1)) has_non_site
 FROM immdata.user_behaviour
 WHERE created_ts >= '2026-11-16 16:00:00' AND created_ts < '2026-11-17 16:00:00'
   AND event_name='translate_video_subtitle' AND os_name='Windows' AND browser_name='Microsoft Edge'
 GROUP BY device_id),
pv AS (SELECT DISTINCT device_id FROM immdata.user_behaviour
 WHERE created_ts >= '2026-11-15 16:00:00' AND created_ts < '2026-11-16 16:00:00'
   AND event_name='translate_video_subtitle')
SELECT count(*) new_edge_dev, count_if(c.has_non_site=0) site_only, count_if(c.has_non_site=1) has_non_site
FROM cur c LEFT JOIN pv ON c.device_id=pv.device_id WHERE pv.device_id IS NULL;

-- ============ 八次追踪·目标语言核查：回答「B站都是中文，为什么会自动翻译」============
-- Q28 Edge 视频翻译前后周同语言设备：净增13.8万全来自同语言(+15.1万)，跨语言反降1.3万
SELECT wk,
 count(distinct device_id) dev,
 count(distinct if(src=tgt,device_id,null)) same_lang,
 count(distinct if(src='zh-CN' AND tgt='zh-CN',device_id,null)) zh2zh,
 count(distinct if(src<>tgt,device_id,null)) diff_lang
FROM (
 SELECT device_id,
  CASE WHEN created_ts >= '2026-11-15 16:00:00' THEN 'LAST_11-16_22' ELSE 'PREV_11-09_15' END wk,
  arg_min(source_language,created_ts) src, arg_min(target_language,created_ts) tgt
 FROM immdata.user_behaviour
 WHERE created_ts >= '2026-11-08 16:00:00' AND created_ts < '2026-11-22 16:00:00'
  AND event_name='translate_video_subtitle' AND os_name='Windows' AND browser_name='Microsoft Edge'
 GROUP BY device_id, wk) t
GROUP BY wk ORDER BY wk;

-- Q29 11-17 新增 Edge 设备语言对：zh-CN→zh-CN 37975/52225=72.7%，真正 en→zh-CN 仅5852
WITH cur AS (
 SELECT device_id, arg_min(source_language,created_ts) src, arg_min(target_language,created_ts) tgt
 FROM immdata.user_behaviour
 WHERE created_ts >= '2026-11-16 16:00:00' AND created_ts < '2026-11-17 16:00:00'
  AND event_name='translate_video_subtitle' AND os_name='Windows' AND browser_name='Microsoft Edge'
 GROUP BY device_id),
pv AS (SELECT DISTINCT device_id FROM immdata.user_behaviour
 WHERE created_ts >= '2026-11-15 16:00:00' AND created_ts < '2026-11-16 16:00:00'
  AND event_name='translate_video_subtitle')
SELECT c.src, c.tgt, count(*) dev
FROM cur c LEFT JOIN pv ON c.device_id=pv.device_id
WHERE pv.device_id IS NULL
GROUP BY c.src,c.tgt ORDER BY dev DESC LIMIT 10;

-- Q30 semver 数值分带同语言占比：v<1.34.5 15.6% → v>=1.35.1 74.7%（避免字符串比较把 1.9.8 排在 1.35 之后）
SELECT CASE WHEN vnum>=13501 THEN 'v>=1.35.1' WHEN vnum>=13405 THEN 'v1.34.5-1.35.0' ELSE 'v<1.34.5' END vb,
 count(distinct device_id) dev,
 count(distinct if(source_language=target_language,device_id,null)) same_lang
FROM (
 SELECT device_id, source_language, target_language,
  try_to_int64(split_part(version,'.',1))*10000+try_to_int64(split_part(version,'.',2))*100+try_to_int64(split_part(version,'.',3)) vnum
 FROM immdata.user_behaviour
 WHERE created_ts >= '2026-11-13 16:00:00' AND created_ts < '2026-11-23 00:00:00'
  AND event_name='translate_video_subtitle' AND os_name='Windows' AND browser_name='Microsoft Edge')
GROUP BY vb ORDER BY vb;

-- ============ 九次追踪·是否真实翻译：触发即上报 vs 真翻译 ============
-- Q31 人均事件数：同语言5.66次/设备 vs 跨语言39.28次/设备（7倍），同语言38.2%只触发1次
SELECT CASE WHEN src=tgt THEN 'same_lang' ELSE 'cross_lang' END grp,
 count(*) dev, sum(n) ev, round(sum(n)/count(*),2) ev_per_dev,
 count_if(n=1) only_once, round(100.0*count_if(n=1)/count(*),1) pct_once
FROM (
 SELECT device_id, arg_min(source_language,created_ts) src, arg_min(target_language,created_ts) tgt, count(*) n
 FROM immdata.user_behaviour
 WHERE created_ts >= '2026-11-16 16:00:00' AND created_ts < '2026-11-22 16:00:00'
  AND event_name='translate_video_subtitle' AND os_name='Windows' AND browser_name='Microsoft Edge'
 GROUP BY device_id) t
GROUP BY grp;

-- Q32 伴随事件：performance 是 report.ts 自动加后缀的伴随事件，device_id 全空，不能当翻译证据
SELECT event_name, count(*) n, count(distinct device_id) dev
FROM immdata.user_behaviour
WHERE created_ts >= '2026-11-16 16:00:00' AND created_ts < '2026-11-19 16:00:00'
 AND event_name IN ('translate_video_subtitle','translate_video_subtitle_performance')
GROUP BY event_name;
