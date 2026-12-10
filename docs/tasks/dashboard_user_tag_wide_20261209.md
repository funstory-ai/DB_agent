# 用户标签宽表（运营可查 15 标签）

- **需求编号**: T162
- **规范大类**: dashboard
- **状态**: ✅ 已验收（用户已执行 ETL 并确认；wf audited）
- **日期**: 2026-12-09
- **定稿 SQL**: `sql/reports/dashboard_user_tag_wide_20261209_etl.sql`

## 初始需求

运营同学要随时看某个用户的标签。现有 `immdata.user_tag_metrics_current`（`task_user_tag_metrics_daily` 全量快照，`REPLACE INTO ... ON (userid)`，`ds=昨天`，依赖 `task_user_payment_summary_daily`）。

新做一张**用户标签宽表**，15 个标签分三组，目的给运营查单用户标签。

三组（15 个）：
- **权益现状（8）**：会员类型（Pro/Max/Lite 只表档位）、月订或年订（月付/年付/未知）、是否试用（是/否）、续订是否打开（打开/已关闭）、历史会员时长（累计实付月数 + 新客/老客档）、断会员多少天（上次到期日到今天，从未付费为空）、7 天活跃天数（0–7）、30 天活跃天数（0–30）。
- **渠道与身份（4）**：支付渠道（Stripe/iOS/Play/兑换码 + 支付宝微信直连/credit 新体系）、客户端类型（cn/com）、是否特殊会员（个人版/团队版/家庭版）、订阅状态（生效/已取消待到期末/已过期/已退款）。
- **退款（3→2）**：~~是否申请过退款~~（用户去掉，只留次数）、退款次数（整数）、最近一次退款日期（日期，从未退款为空）。

## 口径

| 项 | 定义 |
|----|------|
| 时间窗 | 快照表：`ds`=北京昨日（`DATE_ADD(DAY,-1,TODAY())`），全量覆盖当前态 |
| 主体 | `userid`（`imt_deviceinfo.userid` 全集，对齐 `user_tag_metrics_current` 的 `all_users`） |
| 交付形态 | **数据表供调用**（非看板）：`imm_user_tag_wide` 一行一 userid 当前快照，别人来查 |
| 活跃天数 | 按「有翻译行为的日期去重」计，**不按登录**；统一北京日期（`date_add(hour,8,created_ts)`）；来源 `user_behaviour`（埋点大，定时任务预计算） |
| 断会员天数 | 上次到期日到今天；**到期日=最晚到期那笔**（用户定案：有效期内重叠购买也取最晚到期）；从未付费为空 |
| 历史会员时长 | 累计**实付月数**（`subscriptionday/30` 折算，非自然月跨度）；**兑换码全部计入**（含 onetime_3day/7day/14day，淘宝购买付费卡，amountpaid 误标 0 但 snap 里 Amount=15 元） |
| 支付渠道 | 以「当前生效订阅的渠道」为准（最近一笔真付费单）；同时保留历史渠道列表；渠道从 `ordertype` 推导 |
| 多设备/多账号 | **已验证**：deviceid 挂多账号 28.9 万设备、userid 多设备 102.9 万用户；单日活跃里多账号设备 3.7%（其中 25.2% 未登录有歧义）。处理：`ex_int_arg1` 登录优先，未登录+多账号设备丢弃（P018-E） |
| 续订开关 / 订阅状态（待到期末）/ 退款（含争议） | **本版字段留空**（用户确认）。原始订单表无 auto-renew/cancel_at_period_end 字段，Stripe 只覆盖自身渠道且 Databend TASK 无法发 HTTP |
| 退款次数 / 最近退款日期 | 从 `imt_subscriptiongoodsorder.orderstatus='refunded'` 直接算 |

### 关键数据源映射（已实测）

| 标签 | 来源表/字段 |
|------|------------|
| 会员类型 | `membership`（pro/max；Lite 待核是否存在） |
| 月/年订 | `subscriptiontype` / `dateperiod`（monthly/yearly/two_yearly/…） |
| 是否试用 | `ordertype` 含 trial / `amountpaid=0` 非兑换码（P013） |
| 支付渠道 | `ordertype`：`iospay*`→iOS、`googleplay*`→Play、`wechat`→微信、`code`→兑换码、`trial`/`subscription`→Stripe；`billingsystem` 全空不可用 |
| 特殊会员 | `membertype`（individual/family/team）+ `subscriptiontype`（family/team_yearly） |
| 退款 | `orderstatus='refunded'`（12,563 行） |
| 活跃天数 | `user_behaviour`（translate 事件，`ex_char_arg10`） |

## 需求覆盖对照

| 条目 | 落点 | 状态 |
|------|------|------|
| 会员类型 | membership→Pro/Max/Lite | 待验证 Lite |
| 月订或年订 | subscriptiontype/dateperiod | 待验证 |
| 是否试用 | ordertype trial / amountpaid=0 | 待验证 |
| 续订是否打开 | 本版留空 | 留空 |
| 历史会员时长 | 累计实付月数(含兑换码)+新客/老客 | 待验证 |
| 断会员多少天 | 上次到期日−今天 | 待验证 |
| 7/30 天活跃天数 | user_behaviour 北京日去重 | 待验证 |
| 支付渠道 | 当前生效订阅渠道+历史渠道 | 待验证 |
| 客户端类型 | cn/com | 待验证 |
| 是否特殊会员 | 个人/团队/家庭 | 待验证 |
| 订阅状态 | 生效/过期/退款（待到期末留空） | 待验证 |
| 退款次数/最近退款日期 | orderstatus=refunded | 待验证 |

## 抽样复核（正式交付）

**全部基于原始数据实测（只读），未建表未代跑写库。交付 SQL 由用户以 account_admin 执行。**

| 验证项 | 实测结果 | 结论 |
|--------|---------|------|
| 会员类型 | `membership` 只有 `pro`/`max`，无 lite | ✅ Lite 未上线，字段预留 |
| 渠道推导 | 全历史付费单：Stripe 366,426 / iOS 33,492 / 兑换码 50,991 / Play 2,852 / 微信 166 / upgrade 5,373（→Stripe） | ✅ `ordertype` 推导规则成立 |
| 退款 | `orderstatus='refunded'` 12,563 单 / 12,105 用户；抽查 7556470（10 次退款）| ✅ 退款次数/日期直算成立 |
| 累计实付月数 | 抽查 115668=5.4 月、4927452=17.33 月、7556470=None（仅试用未真付费）| ✅ `SUM(subscriptionday)/30` 成立 |
| 断会员天数 | 到期日=createtime+subscriptionday 天（subscriptionday 0~730 天）；115668 到期 2026-05-16 → 已过期 | ✅ |
| 活跃天数 | 单日北京 12-09 登录 userid 26.7 万 / 设备 77 万；双路径+13 事件跑通 | ✅ 不能复用 user_translate_day（它 8 事件+UTC+单路径）|
| 客户端 cn/com | `ex_char_arg10` 取值 com 5.45 亿 / cn 619 万 / None 1260 万（近月）| ✅ 近 30 天聚合 |
| 语法 | `LISTAGG(DISTINCT)`、`timestamp+INTERVAL`、`DATEDIFF`、`REPLACE INTO ... ON` 均实测通过 | ✅ |

**抽样结论：通过。** 数字量级合理，无假零/串组。用户 7556470（试用后反复退款 10 次）验证了「试用≠付费」「退款≠付费」两条口径正确分离。

**补充验证（2026-12-09 第二轮）：**

| 验证项 | 实测结果 | 结论 |
|--------|---------|------|
| 到期日口径 | `MAX(到期日)` vs `最后下单到期日` 有 2488 用户不同 | ✅ 用户定案取**最晚到期**（`MAX`），即使有效期内重叠购买 |
| 重复购买真相 | 有效付费单 51.8 万 / 15.8 万用户（≈2.9 单/人）；Top 用户 237 单 = 224 笔 `package_mathpix` 额度包 + 仅 4 笔真订阅 | ✅ 会员订阅不允许多买（只升级），大量重复是 `package_*` 额度包 |
| onetime 卡口径（纠错） | `onetime_3day/7day/14day` 是**淘宝购买付费卡**（38,523 单/29,142 人），订单表 `amountpaid` 被**误标 0**，但 `subscriptiongoodssnap` 里 `GoodsName="3天会员(淘宝，使用中)"`、`Amount=15.0` 元 | ✅ 回退「剔除免费卡」的错误修正；兑换码全部算付费（`paid_amt>0 OR ot='code'`）|
| 多设备/多账号 | deviceid 挂多账号 28.9 万设备；单日活跃多账号设备 3.7%（其中 25.2% 未登录有歧义，占活跃约 1%）| ✅ 处理：`ex_int_arg1` 优先，未登录+多账号设备丢弃（`single_acct_map` HAVING=1）|

**验收（2026-12-09 第三轮，用户建表后实测）：**

发现并修复 **2 个 bug**（均因 `cur` LEFT JOIN 为 NULL 时被误判为有效值）：

| Bug | 现象 | 根因 | 修复 |
|-----|------|------|------|
| current_channel 误标 Stripe | 7,814,432 用户被标 Stripe（预期约 11 万）| `c.ot IS NULL THEN 'Stripe'`：用户无真付费单时 `cur` LEFT JOIN 为 NULL，`c.ot IS NULL` 成立 → 误映射成 Stripe | 去掉 `OR c.ot IS NULL`，NULL 落 `ELSE c.ot` 保持 NULL |
| subscription_status 无「已退款」| 1.2 万退款用户全被标成 已过期/生效/None，无一人「已退款」| `c.orderstatus='refunded'`：`cur` 只取 `orderstatus='finished'`，`c.orderstatus` 永远='finished'，退款分支永不触发 | 新增 `last_order_status` CTE（用户最近一笔 finished/refunded 单），`last_os.orderstatus='refunded'` 判定已退款 |

**修复后分布（端到端验证通过）：**

| 字段 | 修复后 | 说明 |
|------|--------|------|
| current_channel | Stripe 111,808 / 兑换码 33,339 / iOS 11,626 / Play 1,320 / 微信 124 / NULL 7,702,624 | 有渠道用户 158,217 = is_trial='否' 数，完全对齐 |
| subscription_status | 生效 55,106 / 已过期 100,881 / 已退款 10,317 / NULL 7,694,537 | 已退款从 0 修正为约 1 万人 |

**退款数差异说明（非 bug）**：宽表 `SUM(refund_cnt)=12,449` vs 订单表直算 12,563，差 114 单。这 114 单是**孤儿用户**（98 单 userid 不在 `imt_userinfo`、16 单账号已软删），因宽表主体是 `imt_userinfo` 未软删全集，这些用户不在宽表里，退款自然不计入。属主体口径必然结果，可接受。

**验收（2026-12-09 第四轮，随机抽 20 用户逐字段核对原始表）：**

抽样 20 用户（分层：付费 6 + 退款 5 + 试用 5 + 普通 4），逐字段从 `imt_subscriptiongoodsorder` 原始表独立重算。**数值字段全部正确**（paid_months、last_expiry、refund_cnt、last_refund_date、活跃天数、client_type、渠道推导、档位）。

发现并修复 **第 3 个 bug（is_trial 口径错误）**：

| Bug | 现象 | 根因 | 修复 |
|-----|------|------|------|
| is_trial 误标 29 万「试用中」 | 293,822 用户标「是」，实际仅约 1,229 人当前在试用期 | **试用期只有 3 天**（用户指出），而订单表 `subscriptionday=365` 是「转正后订阅时长」非试用天数；原 SQL 用「有 trial 单且从未付费」判试用，把 29 万「试用 3 天后已过期未转正」的用户误标成试用中 | 用 snap 的 `TrialPeriodDays`（实测 371,371 单=3 天、仅 4 单非 3 天）判试用期：`createtime + TrialPeriodDays >= now()` 才算「试用中」；同时 `is_trial` 二值化（是/否，用户定案） |

**关键数据事实（新增，写入 pitfalls）**：
- **试用期 = 3 天**，真实值在 `subscriptiongoodssnap` JSON 的 `TrialPeriodDays` 字段（实测 371,371 单=3，仅 1 单=1、1 单=7、4 单空）。snap 里 `GoodsName="年费7折（试用3天）(使用中)"`、`EnableTrial=true` 直接印证。
- **`subscriptionday` 在 trial 单上不可信**：记录的是「试用转正后的订阅时长」（365 天=年付），不是试用天数。凡涉及试用期判断，必须用 snap 的 `TrialPeriodDays`，不能用 `subscriptionday`。

**修复后 is_trial 分布**：是（试用中）1,228 / 否 7,859,613（二值化，合计全量 7,860,841）。之前「is_trial=是 且 已退款」的 7,015 人冲突随之消失（试用中仅 1,228 人，且已排除付费/退款用户）。

**验收（2026-12-10 第五轮，检查次日自动更新）：**

发现并修复 **第 4 个 bug（ds 口径错误，活跃窗口漏最新一天）**：

| Bug | 现象 | 根因 | 修复 |
|-----|------|------|------|
| ds 用 `TODAY()`（UTC 日期）| 宽表 `ds=2026-12-08`，但「北京昨日」应是 12-09；且 `active_7d/30d` 窗口锚点 `p.ds` 跟着落后一天，漏掉最新一天活跃 | `TODAY()` 返回 UTC 日期；TASK 在北京 01:00=UTC 前日 17:00 跑，此时 `TODAY()` 是 UTC 当天，`DATEADD(-1)` 落后「北京昨日」一天 | `ds` 改为 `DATEADD(DAY,-1, CAST(DATEADD(hour,8,now()) AS DATE))`（与 `today_bj` 同口径）|

**影响实测**：12-09 活跃日表已写入 61.3 万行，但宽表 `active_30d` 窗口错位成 [11-09,12-08]，导致「仅 12-09 活跃、之前 30 天不活跃」的 16,113 人被误标 `active_days_7d=0 / 30d=0`。修复后窗口回到 [11-10,12-09]，这 2.1 万人正确计入活跃。

**TASK1（活跃日表）逻辑无误**：`dt_bj` 已正确写到 12-09，只有 TASK2 的 `ds` 用了 `TODAY()` 错。

## 交付说明（给执行人）

- 交付 SQL：`sql/reports/dashboard_user_tag_wide_20261209_etl.sql`（整段执行）
- 执行账号：**account_admin**（否则 TASK owner 不对）
- 执行顺序：§0 删旧 TASK → §1 建表 → §2 回填（首次）→ §3/§4 建 TASK → §5 RESUME
- 调度：TASK1 北京 01:00 算昨日活跃；TASK2 北京 01:30 全量覆盖宽表（AFTER TASK1）
- 留空字段：`auto_renew_on`（续订开关）、订阅状态「已取消待到期末」、退款「争议」——待 Stripe/后端接口补
- 本仓 `scripts/wf.py` 不代跑写库，交付以本 SQL + 任务档为准

**验收（2026-12-10 第六轮，字段「当前 vs 历史」口径统一）：**

用户以 4451132 为例质疑：`member_tier=Pro` 却同时 `subscription_status=已退款`、`days_since_expiry=435`、`新客`，字段组合自相矛盾。

**根因**：`member_tier/billing_period/current_channel/special_member` 都从 `cur`（最近一笔 finished 真付费单）取值，但 `cur` **不判断这笔单是否已到期**。4451132 的时间线：2025-09 买 2 张 3 天兑换码卡（pro）→ 2026-11-11 iOS 试用 → 2026-11-14 年付当天退款。`cur` 落到 2025-09-27 的 3 天卡（退款单不参与 cur），于是显示 Pro，却早已过期。

**用户定案（两问确认）**：
1. `member_tier` 改为**当前有效档位**，不补历史档位列（历史档位信息舍弃，表更简洁）。
2. 到期锚点统一到「**最近一笔真付费单**」的到期日，`subscription_status` 与 member_tier/渠道完全对齐（原「最晚到期 MAX」与新 cur 是两套锚点会打架）。

**改动**（§2.2 回填 + §4 TASK2 同步）：
| 位置 | 改前 | 改后 |
|------|------|------|
| `cur` CTE | `WHERE rn=1`（不判到期） | 新增 `expiry_bj` 列，`WHERE rn=1 AND expiry_bj >= today_bj`（只留「当前生效」的真付费单）|
| `paid_hist.last_expiry_bj` | `MAX(createtime + subscriptionday)`（最晚到期） | `ARG_MAX(createtime + subscriptionday, createtime)`（最近一笔真付费单的到期日，与 cur 同锚点）|
| `subscription_status`「生效」分支 | `ph.last_expiry_bj >= today_bj` | `c.userid IS NOT NULL`（cur 存在即生效）|
| `subscription_status`「已过期」分支 | `ph.last_expiry_bj < today_bj` | `ph.paid_months IS NOT NULL`（有过真付费但当前无生效且非退款）|

**函数验证**：Databend 无 `MAX_BY`（报错 no function matches），改用 `ARG_MAX(x, key)` 实测可用。

**4451132 新口径端到端验证**（只读模拟跑，通过）：
`member_tier=NULL`、`billing_period=NULL`、`current_channel=NULL`、`subscription_status=已退款`、`days_since_expiry=435`、`paid_months=0.2`、`last_expiry_date=2025-10-01`（北京日对齐）。

**影响范围**：`member_tier/billing_period/current_channel/special_member` 现只统计「当前生效订阅」人群，人数大幅下降；「曾付费但已过期」的老会员这些字段变 NULL（`history_paid_months/member_segment/days_since_expiry/history_channels/refund_*` 等历史语义字段不受影响）。

**验收（2026-12-10 第七轮，重跑后复验 + 发现「退款后复购」边界 bug）：**

用户重跑后复验。4451132 已正确（member_tier=NULL、current_channel=NULL、subscription_status=已退款、days_since_expiry=435）。

整体分布符合预期：member_tier = Pro 51,091 / Max 3,025 / NULL 7,813,940；subscription_status = 生效 54,081 / 已过期 102,023 / 已退款 10,333 / NULL 7,701,619；current_channel 非空仅 54,116（= 生效人数，与 member_tier 对齐）。

**交叉一致性终检发现 1 个新 bug（35 人矛盾）**：`member_tier 非空` 但 `subscription_status='已退款'`，共 35 人。

**根因**：`subscription_status` 的「已退款」分支 `lo.orderstatus='refunded'`（最近一笔订单）**优先级高于「生效」**，未判断退款之后/之前是否仍有生效订阅。这 35 人是「退款后（或退款前）还有一笔未到期的真付费订阅」——如 3138248：2026-01-14 买 Max 年付（到期 2027-01-14，生效中），2026-05-14 又买 Max 但当天退款；当前应「生效 Max」，却因最近订单是退款单被误标「已退款」。

**修复**：`subscription_status` 分支顺序调整——「生效」（cur 存在）优先级提到最高，覆盖退款；无生效订阅时才判「已退款」→「已过期」。

```sql
CASE
  WHEN c.userid IS NOT NULL THEN '生效'      -- 最高优先：退款后仍有生效订阅
  WHEN lo.orderstatus='refunded' THEN '已退款'
  WHEN ph.paid_months IS NOT NULL THEN '已过期'
  ELSE NULL
END
```

**修复后**：3138248 → member_tier=Max、subscription_status=生效、到期 2027-01-14，自洽；35 人矛盾清零（生效 54,116 与 member_tier 非空 54,116 完全一致）。
