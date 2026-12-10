-- =============================================================================
-- 用户标签宽表（运营随时查单用户标签）· 建表 + 辅助日表 + 两个 TASK
-- 规范大类：dashboard；任务：docs/tasks/dashboard_user_tag_wide_20261209.md（T162）
--
-- 【执行人】由你执行（我不连库做写操作）
-- 【执行账号】account_admin（CREATE TASK owner 才是 account_admin）
-- 【幂等】全部 DROP+CREATE；TASK 内 REPLACE ON 主键；整段重跑不叠层
--
-- 交付 2 张表 + 2 个 TASK：
--   T1 immdata.imm_user_active_day   用户×北京日「当天有翻译行为 + cn/com 标记」增量日表
--   T2 immdata.imm_user_tag_wide     最终宽表（当前快照，一行一 userid）
--   TASK1 update_imm_user_active_day 每天算昨天活跃（北京日），REPLACE 增量
--   TASK2 update_imm_user_tag_wide   每天全量覆盖宽表（只读日表+订单表，不碰 user_behaviour）
--
-- 【口径定案（T162，均已实测原始数据）】
--   活跃天数 = 有翻译行为的北京日期去重（不按登录）；13 事件复用 T157 全功能翻译清单；
--             双路径归 userid（ex_int_arg1 直连 + device_id→单账号设备），
--             不能复用 user_translate_day（它只 8 事件 + UTC 日 + 单路径）。
--             多账号设备（P018-E）：ex_int_arg1 优先；未登录且 device 挂多账号 → 丢弃。
--   客户端类型 cn/com = 近 30 天行为 ex_char_arg10 聚合（用户确认）；也走增量日表。
--   历史会员时长 = 累计实付月数 = SUM(subscriptionday)/30；兑换码（含 onetime_3/7/14day，
--             淘宝购买付费卡）全部计入。onetime 卡 amountpaid 虽被误标 0，但 snap 里
--             GoodsName="3天会员(淘宝，使用中)"、Amount=15，实为付费。
--   当前订阅 = 最近一笔真付费单，且其到期日 >= 今天（★ 定案：到期锚点统一到「最近一笔」，
--             不再用「最晚到期」那笔）。member_tier/billing_period/current_channel/
--             special_member 全部只反映「当前有效档位」；已过期/已退款 → 这些字段全 NULL。
--   断会员天数 = 上次到期日(最近一笔真付费单的到期日) 到今天的北京天数。
--   支付渠道 = 当前生效订阅渠道（最近一笔真付费单）；同时存历史渠道。
--   续订开关 / 订阅状态(待到期末) / 退款(争议) = 本版留空（用户确认，Stripe 后续接）。
--   退款次数/最近退款日期 = orderstatus='refunded' 直算。
--   会员类型 = membership 只有 pro/max；Lite 未上线，字段预留。
--   用户全集 = imt_userinfo（主档，过滤软删），非 imt_deviceinfo（后者漏 6.3 万付费用户/13%）。
--   活跃归因 P037 缺口：移动端未登录 userid 会漏，本版接受并标注。
-- =============================================================================


-- -----------------------------------------------------------------------------
-- §0 暂停/删除旧 TASK（重建前）
--   注意：先删子任务(TASK2，AFTER 依赖 TASK1)，再删父任务(TASK1)，否则报 dependent task 错
-- -----------------------------------------------------------------------------
ALTER TASK IF EXISTS update_imm_user_active_day SUSPEND;
ALTER TASK IF EXISTS update_imm_user_tag_wide SUSPEND;
DROP TASK IF EXISTS update_imm_user_tag_wide;
DROP TASK IF EXISTS update_imm_user_active_day;


-- -----------------------------------------------------------------------------
-- §1 建表（幂等 DROP+CREATE）
-- -----------------------------------------------------------------------------

-- T1 用户×北京日 活跃日表（有翻译行为 + cn/com 标记）
DROP TABLE IF EXISTS immdata.imm_user_active_day;
CREATE TABLE immdata.imm_user_active_day (
  dt_bj       DATE,        -- 北京日
  userid      BIGINT,      -- 归一到 userid（有账号）
  has_cn      TINYINT,     -- 当天是否有 cn 客户端行为
  has_com     TINYINT,     -- 当天是否有 com 客户端行为
  update_time TIMESTAMP
);

-- T2 最终宽表（当前快照，一行一 userid）
DROP TABLE IF EXISTS immdata.imm_user_tag_wide;
CREATE TABLE immdata.imm_user_tag_wide (
  ds                    DATE,          -- 快照日（北京昨日）
  userid                BIGINT,        -- 用户（= imt_userinfo.id）
  -- 一、权益现状
  member_tier           VARCHAR,       -- Pro / Max / Lite（预留）/ NULL（当前无生效订阅或从未付费）
  billing_period        VARCHAR,       -- 月付 / 年付 / 未知（NULL 当前无生效订阅）
  is_trial              VARCHAR,       -- 是 / 否（是否处于试用期；已转正不算）
  auto_renew_on         VARCHAR,       -- 打开 / 已关闭（本版留空 NULL，待 Stripe 同步）
  history_paid_months   DOUBLE,        -- 累计实付月数（含兑换码）
  member_segment        VARCHAR,       -- 新客(<3月) / 老客(>=3月) / NULL 从未付费
  days_since_expiry     BIGINT,        -- 断会员天数（最近一笔真付费单到期日到今天；从未付费 NULL）
  last_expiry_date      DATE,          -- 上次到期日（最近一笔真付费单到期日，北京日）
  active_days_7d        BIGINT,        -- 近7天活跃天数 0-7
  active_days_30d       BIGINT,        -- 近30天活跃天数 0-30
  -- 二、渠道与身份
  current_channel       VARCHAR,       -- 当前生效订阅渠道：Stripe/iOS/Play/兑换码/微信直连/...
  history_channels      VARCHAR,       -- 历史渠道列表（逗号分隔）
  client_type           VARCHAR,       -- cn / com（近30天行为聚合）
  special_member        VARCHAR,       -- 个人版 / 团队版 / 家庭版
  subscription_status   VARCHAR,       -- 生效 / 已过期 / 已退款（已取消待到期末 本版留空）
  -- 三、退款
  refund_cnt            BIGINT,        -- 退款次数（整数）
  last_refund_date      DATE,          -- 最近一次退款日期（北京日）；从未退款 NULL
  update_time           TIMESTAMP
);


-- -----------------------------------------------------------------------------
-- §2 全量回填（首次执行；之后由 TASK 每天维护）
-- -----------------------------------------------------------------------------

-- §2.1 活跃日表全量回填（近 60 天，覆盖 30 天活跃口径留缓冲）
--      北京日 D = (D-1)16:00 ~ D16:00 UTC；userid 双路径归一并去重
--      多账号设备处理（P018-E）：ex_int_arg1 登录路径优先；未登录且 device 挂多账号 → 丢弃（无法唯一确定）
REPLACE INTO immdata.imm_user_active_day (dt_bj, userid, has_cn, has_com, update_time)
ON (dt_bj, userid)
WITH single_acct_map AS (
  SELECT deviceid, MAX(userid) AS userid FROM immdata.imt_deviceinfo
  WHERE deviceid IS NOT NULL AND deviceid <> '' AND userid IS NOT NULL
  GROUP BY deviceid HAVING COUNT(DISTINCT userid) = 1
)
SELECT
  dt_bj,
  userid,
  MAX(CASE WHEN arg10='cn'  THEN 1 ELSE 0 END) AS has_cn,
  MAX(CASE WHEN arg10='com' THEN 1 ELSE 0 END) AS has_com,
  NOW()
FROM (
  SELECT
    CAST(DATEADD(hour, 8, b.created_ts) AS DATE) AS dt_bj,
    COALESCE(b.ex_int_arg1, s.userid) AS userid,
    b.ex_char_arg10 AS arg10
  FROM immdata.user_behaviour b
  LEFT JOIN single_acct_map s ON s.deviceid = b.device_id
  WHERE b.created_ts >= add_hours(date(add_hours(now(), 8)), -8) - INTERVAL '60' DAY
    AND b.created_ts < add_hours(date(add_hours(now(), 8)), -8)
    AND b.event_name IN (
      'translate_page','translate_video_subtitle','selection_translate','translate_input',
      'mouse_hover_translate','translate_image_client','translate_image','use_ai_subtitle',
      'translate_manga','screenshot_area_translate','translate_pdf','translate_pdf_pro','translate_ebook'
    )
    AND COALESCE(b.ex_int_arg1, s.userid) IS NOT NULL
) t
GROUP BY dt_bj, userid;


-- -----------------------------------------------------------------------------
-- §2.2 宽表全量回填
--      宽表不碰 user_behaviour；活跃天数/客户端类型全部来自活跃日表
-- -----------------------------------------------------------------------------
REPLACE INTO immdata.imm_user_tag_wide (
  ds, userid,
  member_tier, billing_period, is_trial, auto_renew_on,
  history_paid_months, member_segment, days_since_expiry, last_expiry_date,
  active_days_7d, active_days_30d,
  current_channel, history_channels, client_type, special_member, subscription_status,
  refund_cnt, last_refund_date, update_time
)
ON (userid)
WITH
params AS (
  -- ds = 北京昨日（★ 不能用 TODAY()，它是 UTC 日期；TASK 在北京 01:00=UTC 前日 17:00 跑，
  --   此时 TODAY() 是 UTC 当天，DATEADD(-1) 会落后「北京昨日」一天，导致 ds 错 + 活跃窗口漏最新一天）
  SELECT DATEADD(DAY, -1, CAST(DATEADD(hour, 8, now()) AS DATE)) AS ds,
         CAST(DATEADD(hour, 8, now()) AS DATE) AS today_bj
),
all_users AS (
  -- 用户全集 = imt_userinfo 主档（过滤软删），覆盖 99.6% 付费用户
  -- （原用 imt_deviceinfo 会漏约 6.3 万付费用户/13%，含 1428 单退款）
  SELECT id AS userid FROM immdata.imt_userinfo WHERE COALESCE(isdeleted,0)=0
),
paid_orders AS (
  SELECT
    userid,
    COALESCE(LOWER(NULLIF(ordertype,'')), 'subscription') AS ot,
    COALESCE(LOWER(NULLIF(membership,'')), '') AS mship,
    COALESCE(LOWER(NULLIF(subscriptiontype,'')), '') AS stype,
    COALESCE(LOWER(NULLIF(dateperiod,'')), '') AS dperiod,
    COALESCE(amountpaid, 0) AS paid_amt,
    subscriptionday,
    createtime,
    orderstatus
  FROM immdata.imt_subscriptiongoodsorder
  WHERE COALESCE(isdeleted,0)=0
    AND orderstatus IN ('finished','refunded')
),
-- 当前订阅 = 最近一笔「真付费」单，且该笔仍在生效期内（到期日 >= 今天北京日）
--   ★ 口径定案（T162）：member_tier/billing_period/current_channel/special_member
--     全部只反映「当前有效档位」；已过期/已退款但没再买的人，cur 为空 → 这些字段全 NULL。
--   （从未真付费、只有试用单、或最近真付费单已到期的用户，cur 均为空）
-- 注：兑换码含 onetime_3/7/14day（淘宝购买付费卡，amountpaid 误标 0 但 snap 里 Amount=15 元），
--     全部算付费，不剔除。
last_paid AS (
  SELECT
    userid, ot, mship, stype, dperiod, paid_amt, subscriptionday, createtime, orderstatus,
    CAST(DATEADD(hour, 8, createtime + INTERVAL COALESCE(subscriptionday,0) DAY) AS DATE) AS expiry_bj,
    ROW_NUMBER() OVER (
      PARTITION BY userid
      ORDER BY createtime DESC
    ) AS rn
  FROM paid_orders
  WHERE orderstatus='finished' AND (paid_amt>0 OR ot='code')
),
cur AS (
  SELECT * FROM last_paid
  WHERE rn = 1
    -- ★ 只有最近一笔真付费单「当前仍在生效期」才算当前订阅；已到期 → 不算（无当前档位）
    AND expiry_bj >= (SELECT today_bj FROM params)
),
channel_map AS (
  SELECT userid, ot,
    CASE
      WHEN ot LIKE 'iospay%'     THEN 'iOS'
      WHEN ot LIKE 'googleplay%' THEN 'Play'
      WHEN ot = 'wechat'         THEN '微信/支付宝直连'
      WHEN ot = 'code'           THEN '兑换码'
      WHEN ot IN ('trial','subscription','normal','upgrade','') THEN 'Stripe'
      ELSE ot
    END AS channel
  FROM paid_orders
),
history_ch AS (
  SELECT userid, LISTAGG(DISTINCT channel, ',') AS channels FROM channel_map GROUP BY userid
),
refund_agg AS (
  SELECT userid, COUNT(*) AS refund_cnt,
         CAST(DATEADD(hour, 8, MAX(createtime)) AS DATE) AS last_refund_date
  FROM paid_orders WHERE orderstatus='refunded' GROUP BY userid
),
-- 最近一笔订单（finished/refunded）的状态，用于订阅状态判断：
--   退款后没再买 → 最近一笔是 refunded → 已退款；退款后再买 → 最近是 finished → 按到期日
last_order_status AS (
  SELECT userid, orderstatus,
         ROW_NUMBER() OVER (PARTITION BY userid ORDER BY createtime DESC) AS rn
  FROM paid_orders
),
last_os AS (SELECT * FROM last_order_status WHERE rn = 1),
paid_hist AS (
  SELECT userid,
         SUM(COALESCE(subscriptionday,0)) / 30.0 AS paid_months,
         -- ★ 到期日 = 「最近一笔真付费单」的到期日（定案：与 cur/渠道/档位同一锚点，
         --   不再用 MAX(最晚到期)，避免「当前渠道取最近单、生效判断却取最晚单」两套锚点打架）
         --   累计月数仍用全部真付费单 SUM；到期日单独用 rn=1 那笔（与 cur 同锚点）
         CAST(DATEADD(hour, 8,
           ARG_MAX(createtime + INTERVAL COALESCE(subscriptionday,0) DAY, createtime)
         ) AS DATE) AS last_expiry_bj
  FROM paid_orders
  WHERE orderstatus='finished' AND (paid_amt>0 OR ot='code')
  GROUP BY userid
),
-- 试用中 = 当前正处在试用期内（★ 试用期只有 3 天，用 snap 的 TrialPeriodDays 判定，
--   不是订单表的 subscriptionday——后者是转正后订阅时长 365 天，不是试用天数）
--   trial 单 createtime + TrialPeriodDays(默认3) 天 >= now() 才算「仍在试用」；已转正付费也不算
trial_users AS (
  SELECT t.userid
  FROM (
    SELECT userid,
           MAX(createtime + INTERVAL CAST(COALESCE(NULLIF(
             regexp_extract(CAST(subscriptiongoodssnap AS STRING), '"TrialPeriodDays":([0-9]+)', 1), ''), '3') AS INT) DAY
           ) AS trial_end
    FROM immdata.imt_subscriptiongoodsorder
    WHERE COALESCE(isdeleted,0)=0
      AND LOWER(COALESCE(ordertype,'')) LIKE '%trial%'
      AND orderstatus='finished'
    GROUP BY userid
  ) t
  WHERE t.trial_end >= now()
    AND NOT EXISTS (
      SELECT 1 FROM immdata.imt_subscriptiongoodsorder x
      WHERE x.userid = t.userid AND COALESCE(x.isdeleted,0)=0
        AND x.orderstatus='finished' AND (COALESCE(x.amountpaid,0)>0 OR LOWER(COALESCE(x.ordertype,''))='code')
    )
),
-- 活跃天数 + 客户端类型（全部来自日表，不碰 user_behaviour）
active AS (
  SELECT
    a.userid,
    SUM(CASE WHEN a.dt_bj >= DATEADD(DAY,-6,  p.ds) AND a.dt_bj <= p.ds THEN 1 ELSE 0 END) AS active_7d,
    SUM(CASE WHEN a.dt_bj >= DATEADD(DAY,-29, p.ds) AND a.dt_bj <= p.ds THEN 1 ELSE 0 END) AS active_30d,
    MAX(CASE WHEN a.dt_bj >= DATEADD(DAY,-29, p.ds) AND a.dt_bj <= p.ds AND a.has_cn=1  THEN 1 ELSE 0 END) AS has_cn_30d,
    MAX(CASE WHEN a.dt_bj >= DATEADD(DAY,-29, p.ds) AND a.dt_bj <= p.ds AND a.has_com=1 THEN 1 ELSE 0 END) AS has_com_30d
  FROM immdata.imm_user_active_day a
  CROSS JOIN params p
  WHERE a.dt_bj >= DATEADD(DAY,-29, p.ds) AND a.dt_bj <= p.ds
  GROUP BY a.userid
)
SELECT
  p.ds, u.userid,
  -- 会员类型
  CASE WHEN c.mship='pro' THEN 'Pro' WHEN c.mship='max' THEN 'Max' WHEN c.mship='lite' THEN 'Lite' ELSE NULL END,
  -- 月/年订
  CASE
    WHEN c.stype LIKE '%yearly%' OR c.stype LIKE '%two_yearly%' OR c.dperiod='yearly' THEN '年付'
    WHEN c.stype LIKE '%monthly%' OR c.dperiod='monthly' THEN '月付'
    WHEN c.userid IS NOT NULL THEN '未知'
    ELSE NULL
  END,
  -- 是否试用（★ 二值化：是=当前试用中(3天内)，否=其余所有人；试用期只有3天）
  CASE
    WHEN t.userid IS NOT NULL THEN '是'
    ELSE '否'
  END,
  -- 续订开关（本版留空）
  NULL,
  -- 历史会员时长 + 新客/老客
  ph.paid_months,
  CASE WHEN ph.paid_months IS NULL THEN NULL WHEN ph.paid_months < 3 THEN '新客' ELSE '老客' END,
  -- 断会员天数 + 上次到期日
  CASE WHEN ph.last_expiry_bj IS NOT NULL AND ph.last_expiry_bj < p.today_bj
       THEN DATEDIFF('day', ph.last_expiry_bj, p.today_bj) END,
  ph.last_expiry_bj,
  -- 7/30 天活跃
  COALESCE(a.active_7d, 0),
  COALESCE(a.active_30d, 0),
  -- 当前渠道（= 最近一笔真付费单的渠道）+ 历史渠道
  --   ★ 修复：去掉 `OR c.ot IS NULL`。c 为 LEFT JOIN（cur），用户无真付费单时 c.ot=NULL，
  --     会误把 770 万从未付费用户标成 Stripe。NULL 应保持 NULL（无渠道）。
  CASE
    WHEN c.ot LIKE 'iospay%'     THEN 'iOS'
    WHEN c.ot LIKE 'googleplay%' THEN 'Play'
    WHEN c.ot = 'wechat'         THEN '微信/支付宝直连'
    WHEN c.ot = 'code'           THEN '兑换码'
    WHEN c.ot IN ('trial','subscription','normal','upgrade','') THEN 'Stripe'
    ELSE c.ot
  END,
  hc.channels,
  -- 客户端类型
  CASE WHEN a.has_cn_30d=1 THEN 'cn' WHEN a.has_com_30d=1 THEN 'com' ELSE NULL END,
  -- 特殊会员
  CASE
    WHEN c.stype IN ('family','onetime_family') OR c.stype LIKE '%family%' THEN '家庭版'
    WHEN c.stype LIKE '%team%' OR c.mship='team' THEN '团队版'
    WHEN c.userid IS NOT NULL THEN '个人版'
    ELSE NULL
  END,
  -- 订阅状态（★ 修复：生效优先——只要 cur 存在（最近真付费单且在生效期）就是「生效」，
  --   即使中间/之后有退款单（退款后又续买生效订阅，当前仍是会员）；
  --   无生效订阅时才看最近一笔是否 refunded → 已退款；否则有过真付费 → 已过期）
  CASE
    WHEN c.userid IS NOT NULL THEN '生效'
    WHEN lo.orderstatus = 'refunded' THEN '已退款'
    WHEN ph.paid_months IS NOT NULL THEN '已过期'
    ELSE NULL
  END,
  -- 退款
  COALESCE(rf.refund_cnt, 0),
  rf.last_refund_date,
  NOW()
FROM all_users u
CROSS JOIN params p
LEFT JOIN cur c ON u.userid = c.userid
LEFT JOIN paid_hist ph ON u.userid = ph.userid
LEFT JOIN history_ch hc ON u.userid = hc.userid
LEFT JOIN active a ON u.userid = a.userid
LEFT JOIN refund_agg rf ON u.userid = rf.userid
LEFT JOIN trial_users t ON u.userid = t.userid
LEFT JOIN last_os lo ON u.userid = lo.userid;


-- -----------------------------------------------------------------------------
-- §3 TASK1：每天算昨天活跃（北京日），REPLACE 增量入活跃日表
--    USING CRON '0 0 17 * * *' 'UTC' = 北京 01:00（在业务库日更之后）
-- -----------------------------------------------------------------------------
CREATE TASK update_imm_user_active_day
WAREHOUSE = 'write'
SCHEDULE = USING CRON '0 0 17 * * *' 'UTC'
AS
BEGIN
  REPLACE INTO immdata.imm_user_active_day (dt_bj, userid, has_cn, has_com, update_time)
  ON (dt_bj, userid)
  WITH single_acct_map AS (
    SELECT deviceid, MAX(userid) AS userid FROM immdata.imt_deviceinfo
    WHERE deviceid IS NOT NULL AND deviceid <> '' AND userid IS NOT NULL
    GROUP BY deviceid HAVING COUNT(DISTINCT userid) = 1
  )
  SELECT
    dt_bj, userid,
    MAX(CASE WHEN arg10='cn'  THEN 1 ELSE 0 END) AS has_cn,
    MAX(CASE WHEN arg10='com' THEN 1 ELSE 0 END) AS has_com,
    NOW()
  FROM (
    SELECT
      CAST(DATEADD(hour, 8, b.created_ts) AS DATE) AS dt_bj,
      COALESCE(b.ex_int_arg1, s.userid) AS userid,
      b.ex_char_arg10 AS arg10
    FROM immdata.user_behaviour b
    LEFT JOIN single_acct_map s ON s.deviceid = b.device_id
    WHERE b.created_ts >= add_hours(date(add_hours(now(), 8)), -32)
      AND b.created_ts < add_hours(date(add_hours(now(), 8)), -8)
      AND b.event_name IN (
        'translate_page','translate_video_subtitle','selection_translate','translate_input',
        'mouse_hover_translate','translate_image_client','translate_image','use_ai_subtitle',
        'translate_manga','screenshot_area_translate','translate_pdf','translate_pdf_pro','translate_ebook'
      )
      AND COALESCE(b.ex_int_arg1, s.userid) IS NOT NULL
  ) t
  GROUP BY dt_bj, userid;
END;


-- -----------------------------------------------------------------------------
-- §4 TASK2：每天全量覆盖宽表（依赖 TASK1；订单表日更见 task_user_payment_summary_daily）
--   AFTER 'update_imm_user_active_day'：TASK1 完成后自动触发（DAG 子任务，无独立 SCHEDULE）
-- -----------------------------------------------------------------------------
CREATE TASK update_imm_user_tag_wide
WAREHOUSE = 'write'
AFTER 'update_imm_user_active_day'
AS
BEGIN
  REPLACE INTO immdata.imm_user_tag_wide (
    ds, userid,
    member_tier, billing_period, is_trial, auto_renew_on,
    history_paid_months, member_segment, days_since_expiry, last_expiry_date,
    active_days_7d, active_days_30d,
    current_channel, history_channels, client_type, special_member, subscription_status,
    refund_cnt, last_refund_date, update_time
  )
  ON (userid)
  WITH
  params AS (
    -- ds = 北京昨日（同 §2.2：TODAY() 是 UTC 日期，会落后北京一天）
    SELECT DATEADD(DAY, -1, CAST(DATEADD(hour, 8, now()) AS DATE)) AS ds,
           CAST(DATEADD(hour, 8, now()) AS DATE) AS today_bj
  ),
  all_users AS (
    SELECT id AS userid FROM immdata.imt_userinfo WHERE COALESCE(isdeleted,0)=0
  ),
  paid_orders AS (
    SELECT
      userid,
      COALESCE(LOWER(NULLIF(ordertype,'')), 'subscription') AS ot,
      COALESCE(LOWER(NULLIF(membership,'')), '') AS mship,
      COALESCE(LOWER(NULLIF(subscriptiontype,'')), '') AS stype,
      COALESCE(LOWER(NULLIF(dateperiod,'')), '') AS dperiod,
      COALESCE(amountpaid, 0) AS paid_amt,
      subscriptionday,
      createtime,
      orderstatus
    FROM immdata.imt_subscriptiongoodsorder
    WHERE COALESCE(isdeleted,0)=0
      AND orderstatus IN ('finished','refunded')
  ),
  last_paid AS (
    SELECT
      userid, ot, mship, stype, dperiod, paid_amt, subscriptionday, createtime, orderstatus,
      CAST(DATEADD(hour, 8, createtime + INTERVAL COALESCE(subscriptionday,0) DAY) AS DATE) AS expiry_bj,
      ROW_NUMBER() OVER (
        PARTITION BY userid
        ORDER BY createtime DESC
      ) AS rn
    FROM paid_orders
    WHERE orderstatus='finished' AND (paid_amt>0 OR ot='code')
  ),
  cur AS (
    SELECT * FROM last_paid
    WHERE rn = 1
      AND expiry_bj >= (SELECT today_bj FROM params)
  ),
  channel_map AS (
    SELECT userid, ot,
      CASE
        WHEN ot LIKE 'iospay%'     THEN 'iOS'
        WHEN ot LIKE 'googleplay%' THEN 'Play'
        WHEN ot = 'wechat'         THEN '微信/支付宝直连'
        WHEN ot = 'code'           THEN '兑换码'
        WHEN ot IN ('trial','subscription','normal','upgrade','') THEN 'Stripe'
        ELSE ot
      END AS channel
    FROM paid_orders
  ),
  history_ch AS (
    SELECT userid, LISTAGG(DISTINCT channel, ',') AS channels FROM channel_map GROUP BY userid
  ),
  refund_agg AS (
    SELECT userid, COUNT(*) AS refund_cnt,
           CAST(DATEADD(hour, 8, MAX(createtime)) AS DATE) AS last_refund_date
    FROM paid_orders WHERE orderstatus='refunded' GROUP BY userid
  ),
  last_order_status AS (
    SELECT userid, orderstatus,
           ROW_NUMBER() OVER (PARTITION BY userid ORDER BY createtime DESC) AS rn
    FROM paid_orders
  ),
  last_os AS (SELECT * FROM last_order_status WHERE rn = 1),
  paid_hist AS (
    SELECT userid,
           SUM(COALESCE(subscriptionday,0)) / 30.0 AS paid_months,
           CAST(DATEADD(hour, 8,
             ARG_MAX(createtime + INTERVAL COALESCE(subscriptionday,0) DAY, createtime)
           ) AS DATE) AS last_expiry_bj
    FROM paid_orders
    WHERE orderstatus='finished' AND (paid_amt>0 OR ot='code')
    GROUP BY userid
  ),
  trial_users AS (
    SELECT t.userid
    FROM (
      SELECT userid,
             MAX(createtime + INTERVAL CAST(COALESCE(NULLIF(
               regexp_extract(CAST(subscriptiongoodssnap AS STRING), '"TrialPeriodDays":([0-9]+)', 1), ''), '3') AS INT) DAY
             ) AS trial_end
      FROM immdata.imt_subscriptiongoodsorder
      WHERE COALESCE(isdeleted,0)=0
        AND LOWER(COALESCE(ordertype,'')) LIKE '%trial%'
        AND orderstatus='finished'
      GROUP BY userid
    ) t
    WHERE t.trial_end >= now()
      AND NOT EXISTS (
        SELECT 1 FROM immdata.imt_subscriptiongoodsorder x
        WHERE x.userid = t.userid AND COALESCE(x.isdeleted,0)=0
          AND x.orderstatus='finished' AND (COALESCE(x.amountpaid,0)>0 OR LOWER(COALESCE(x.ordertype,''))='code')
      )
  ),
  active AS (
    SELECT
      a.userid,
      SUM(CASE WHEN a.dt_bj >= DATEADD(DAY,-6,  p.ds) AND a.dt_bj <= p.ds THEN 1 ELSE 0 END) AS active_7d,
      SUM(CASE WHEN a.dt_bj >= DATEADD(DAY,-29, p.ds) AND a.dt_bj <= p.ds THEN 1 ELSE 0 END) AS active_30d,
      MAX(CASE WHEN a.dt_bj >= DATEADD(DAY,-29, p.ds) AND a.dt_bj <= p.ds AND a.has_cn=1  THEN 1 ELSE 0 END) AS has_cn_30d,
      MAX(CASE WHEN a.dt_bj >= DATEADD(DAY,-29, p.ds) AND a.dt_bj <= p.ds AND a.has_com=1 THEN 1 ELSE 0 END) AS has_com_30d
    FROM immdata.imm_user_active_day a
    CROSS JOIN params p
    WHERE a.dt_bj >= DATEADD(DAY,-29, p.ds) AND a.dt_bj <= p.ds
    GROUP BY a.userid
  )
  SELECT
    p.ds, u.userid,
    CASE WHEN c.mship='pro' THEN 'Pro' WHEN c.mship='max' THEN 'Max' WHEN c.mship='lite' THEN 'Lite' ELSE NULL END,
    CASE
      WHEN c.stype LIKE '%yearly%' OR c.stype LIKE '%two_yearly%' OR c.dperiod='yearly' THEN '年付'
      WHEN c.stype LIKE '%monthly%' OR c.dperiod='monthly' THEN '月付'
      WHEN c.userid IS NOT NULL THEN '未知' ELSE NULL
    END,
    CASE WHEN t.userid IS NOT NULL THEN '是' ELSE '否' END,
    NULL,
    ph.paid_months,
    CASE WHEN ph.paid_months IS NULL THEN NULL WHEN ph.paid_months < 3 THEN '新客' ELSE '老客' END,
    CASE WHEN ph.last_expiry_bj IS NOT NULL AND ph.last_expiry_bj < p.today_bj
         THEN DATEDIFF('day', ph.last_expiry_bj, p.today_bj) END,
    ph.last_expiry_bj,
    COALESCE(a.active_7d, 0), COALESCE(a.active_30d, 0),
    CASE
      WHEN c.ot LIKE 'iospay%'     THEN 'iOS'
      WHEN c.ot LIKE 'googleplay%' THEN 'Play'
      WHEN c.ot = 'wechat'         THEN '微信/支付宝直连'
      WHEN c.ot = 'code'           THEN '兑换码'
      WHEN c.ot IN ('trial','subscription','normal','upgrade','') THEN 'Stripe'
      ELSE c.ot
    END, hc.channels,
    CASE WHEN a.has_cn_30d=1 THEN 'cn' WHEN a.has_com_30d=1 THEN 'com' ELSE NULL END,
    CASE
      WHEN c.stype IN ('family','onetime_family') OR c.stype LIKE '%family%' THEN '家庭版'
      WHEN c.stype LIKE '%team%' OR c.mship='team' THEN '团队版'
      WHEN c.userid IS NOT NULL THEN '个人版' ELSE NULL
    END,
    CASE
      WHEN c.userid IS NOT NULL THEN '生效'
      WHEN lo.orderstatus = 'refunded' THEN '已退款'
      WHEN ph.paid_months IS NOT NULL THEN '已过期'
      ELSE NULL
    END,
    COALESCE(rf.refund_cnt, 0), rf.last_refund_date, NOW()
  FROM all_users u
  CROSS JOIN params p
  LEFT JOIN cur c ON u.userid = c.userid
  LEFT JOIN paid_hist ph ON u.userid = ph.userid
  LEFT JOIN history_ch hc ON u.userid = hc.userid
  LEFT JOIN active a ON u.userid = a.userid
  LEFT JOIN refund_agg rf ON u.userid = rf.userid
  LEFT JOIN trial_users t ON u.userid = t.userid
  LEFT JOIN last_os lo ON u.userid = lo.userid;
END;


-- -----------------------------------------------------------------------------
-- §5 启动 TASK
-- -----------------------------------------------------------------------------
ALTER TASK update_imm_user_active_day RESUME;
ALTER TASK update_imm_user_tag_wide RESUME;


-- -----------------------------------------------------------------------------
-- §6 验收（本仓只读可跑）
-- -----------------------------------------------------------------------------
-- 6.1 宽表行数 ≈ all_users（imt_userinfo 主档）
-- SELECT COUNT(*) FROM immdata.imm_user_tag_wide;
-- SELECT COUNT(id) FROM immdata.imt_userinfo WHERE COALESCE(isdeleted,0)=0;
--
-- 6.2 活跃天数边界 0-7 / 0-30
-- SELECT MAX(active_days_7d), MAX(active_days_30d) FROM immdata.imm_user_tag_wide;
--
-- 6.3 渠道分布（与付费单口径对照）
-- SELECT current_channel, COUNT(*) FROM immdata.imm_user_tag_wide
-- WHERE current_channel IS NOT NULL GROUP BY 1 ORDER BY 2 DESC;
--
-- 6.4 退款总数与订单表直算对照
-- SELECT SUM(refund_cnt) FROM immdata.imm_user_tag_wide;
-- SELECT COUNT(*) FROM immdata.imt_subscriptiongoodsorder WHERE orderstatus='refunded';
