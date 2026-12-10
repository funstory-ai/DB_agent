# `immdata.imm_user_tag_wide` — 用户标签宽表（运营查单用户标签）

> 给其它 AI / 下游消费方的字段说明。定稿 SQL：`sql/reports/dashboard_user_tag_wide_20261209_etl.sql`；任务档：`docs/tasks/dashboard_user_tag_wide_20261209.md`（T162）。
> **2026-12-10 补录** INDEX：库内 89 张表，本表与 `imm_user_active_day` / `imm_newuser_activation_by_env_day` 为 INDEX 未收录的三张（T153/T162 建表，用户自跑 ETL，本仓只读未代跑）。

## 基本信息

| 项 | 内容 |
|----|------|
| 类型 | BASE TABLE（FUSE） |
| 全量行数 | 7,868,056（2026-12-10 只读实测） |
| 建表 / 维护 | TASK `update_imm_user_tag_wide`（北京 01:00 全量覆盖，依赖 `update_imm_user_active_day`） |
| 上游 | `imm_user_active_day`、`imt_subscriptiongoodsorder`、`imt_userinfo` |
| DDL | `sql/reports/dashboard_user_tag_wide_20261209_etl.sql` |

<!-- AUTO:SCHEMA:START -->
## 字段结构（自动同步，勿手改本段）

| # | 字段 | 类型 | 可空 | 默认 | 注释 |
|---|------|------|------|------|------|
| 1 | `ds` | `date` | YES |  |  |
| 1 | `userid` | `bigint` | YES |  |  |
| 1 | `member_tier` | `varchar` | YES |  |  |
| 1 | `billing_period` | `varchar` | YES |  |  |
| 1 | `is_trial` | `varchar` | YES |  |  |
| 1 | `auto_renew_on` | `varchar` | YES |  |  |
| 1 | `history_paid_months` | `double` | YES |  |  |
| 1 | `member_segment` | `varchar` | YES |  |  |
| 1 | `days_since_expiry` | `bigint` | YES |  |  |
| 1 | `last_expiry_date` | `date` | YES |  |  |
| 1 | `active_days_7d` | `bigint` | YES |  |  |
| 1 | `active_days_30d` | `bigint` | YES |  |  |
| 1 | `current_channel` | `varchar` | YES |  |  |
| 1 | `history_channels` | `varchar` | YES |  |  |
| 1 | `client_type` | `varchar` | YES |  |  |
| 1 | `special_member` | `varchar` | YES |  |  |
| 1 | `subscription_status` | `varchar` | YES |  |  |
| 1 | `refund_cnt` | `bigint` | YES |  |  |
| 1 | `last_refund_date` | `date` | YES |  |  |
| 1 | `update_time` | `timestamp` | YES |  |  |

<!-- AUTO:SCHEMA:END -->

## 一句话用途

**当前快照宽表，一行一个用户**（`userid` 唯一），15 个运营标签，每天北京 01:00 由 TASK 全量覆盖。查「某个/某类用户现在是什么状态」用这张表。

## 基本信息

- 库表：`immdata.imm_user_tag_wide`
- 主键：`userid`（= `imt_userinfo.id`，全集取未软删账号）
- 更新：每天北京 01:00（TASK `update_imm_user_tag_wide`，依赖活跃日表 TASK 先行）
- `ds`：快照日 = 北京昨日
- 全量行数：约 787 万（用户全集）

## 关键口径（必读，避免误用）

1. **「当前」与「历史」是两套语义**，字段里已经分开：
   - **当前视角**（只在「当前有生效订阅」时才有值，否则 NULL）：`member_tier` / `billing_period` / `current_channel` / `special_member`。
   - **历史/累计视角**（终身累计，与当前是否生效无关）：`history_paid_months` / `member_segment` / `days_since_expiry` / `last_expiry_date` / `history_channels` / `refund_cnt` / `last_refund_date`。
2. **「当前生效订阅」= 最近一笔「真付费」单，且其到期日 >= 今天（北京日）**。
   - 「真付费」= 订单 finished 且（`amountpaid>0` 或 `ordertype='code'` 兑换码）。
   - 兑换码（含 `onetime_3/7/14day` 淘宝付费卡）算付费；试用单（`amountpaid=0` 且非 code）不算。
3. **`subscription_status` 判定优先级**：`生效`（有当前生效订阅）> `已退款`（无生效订阅且最近一笔订单是 refunded）> `已过期`（无生效订阅但曾真付费）> NULL（从未付费）。
4. 试用期只有 3 天，真实天数在订单 snap 的 `TrialPeriodDays`，`is_trial` 以此判定。
5. 时间一律北京日（UTC+8）。`active_days_*` 用近 N 天「有翻译行为」的去重天数。

## 字段说明

### 一、权益现状

| 字段 | 类型 | 取值 | 说明 |
|------|------|------|------|
| `member_tier` | VARCHAR | `Pro` / `Max` / `Lite`(预留) / NULL | **当前**会员档位。无生效订阅或从未付费 = NULL |
| `billing_period` | VARCHAR | `月付` / `年付` / `未知` / NULL | **当前**付费周期。无生效订阅 = NULL |
| `is_trial` | VARCHAR | `是` / `否` | 是否**当前处于试用期**（3 天窗口内）。已转正 = 否 |
| `auto_renew_on` | VARCHAR | NULL | 续订开关。本版留空，待 Stripe 同步 |
| `history_paid_months` | DOUBLE | 数值 | **累计**实付月数（含兑换码）= Σsubscriptionday/30 |
| `member_segment` | VARCHAR | `新客` / `老客` / NULL | 新客=<3 月累计，老客=≥3 月；从未付费 = NULL |
| `days_since_expiry` | BIGINT | 天数 / NULL | **断会员天数**（最近真付费单到期日到今天）。从未付费 = NULL |
| `last_expiry_date` | DATE | 日期 / NULL | **上次到期日**（最近真付费单，北京日）。从未付费 = NULL |
| `active_days_7d` | BIGINT | 0–7 | 近 7 天活跃天数（有翻译行为去重） |
| `active_days_30d` | BIGINT | 0–30 | 近 30 天活跃天数 |

### 二、渠道与身份

| 字段 | 类型 | 取值 | 说明 |
|------|------|------|------|
| `current_channel` | VARCHAR | `Stripe`/`iOS`/`Play`/`兑换码`/`微信/支付宝直连`/NULL | **当前**生效订阅的支付渠道。无生效订阅 = NULL |
| `history_channels` | VARCHAR | 逗号分隔列表 / NULL | **历史**所有渠道去重列表 |
| `client_type` | VARCHAR | `cn` / `com` / NULL | 近 30 天客户端类型（cn=国内版 / com=国际版） |
| `special_member` | VARCHAR | `个人版` / `团队版` / `家庭版` / NULL | **当前**特殊会员类型。无生效订阅 = NULL |

### 三、订阅状态与退款

| 字段 | 类型 | 取值 | 说明 |
|------|------|------|------|
| `subscription_status` | VARCHAR | `生效` / `已过期` / `已退款` / NULL | 当前订阅状态（优先级见上）。NULL=从未付费 |
| `refund_cnt` | BIGINT | 整数（默认 0） | **历史**退款次数 |
| `last_refund_date` | DATE | 日期 / NULL | **最近一次退款日期**（北京日）。从未退款 = NULL |

### 系统字段

| 字段 | 类型 | 说明 |
|------|------|------|
| `ds` | DATE | 快照日（北京昨日） |
| `userid` | BIGINT | 用户主键（= `imt_userinfo.id`） |
| `update_time` | TIMESTAMP | 写入时间 |

## 常见查询示例

```sql
-- 查某个用户全部标签
SELECT * FROM immdata.imm_user_tag_wide WHERE userid = 4451132;

-- 当前生效的 Pro 会员有多少人
SELECT COUNT(*) FROM immdata.imm_user_tag_wide
WHERE subscription_status = '生效' AND member_tier = 'Pro';

-- 已退款但从未留下真付费单的用户（试用转正后全额退）
SELECT COUNT(*) FROM immdata.imm_user_tag_wide
WHERE subscription_status = '已退款' AND history_paid_months IS NULL;

-- 近 7 天活跃且断会员超过 90 天的用户（可召回人群）
SELECT * FROM immdata.imm_user_tag_wide
WHERE active_days_7d > 0 AND days_since_expiry > 90;
```

## 已知边界（勿当 bug）

- 移动端未登录用户的活跃会漏（device_id 缺口，P037），`active_days_*` 是下界。
- 退款总数与订单表直算差约 114 单：孤儿用户（userid 不在 `imt_userinfo` 或已软删）不在宽表主体里，属主体口径必然结果。
- `auto_renew_on`、订阅状态「已取消待到期末」、退款「争议」三处本版留空，待 Stripe/后端接口补。
- 活跃 = 有翻译行为，非登录行为；13 类翻译事件清单见 ETL SQL。
