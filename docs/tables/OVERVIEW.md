# immdata 库总览（沉浸式翻译插件）

本项目**只使用** `immdata`。其它 schema 默认忽略。

## 分层（按命名习惯，便于选表）

| 层级/前缀 | 含义 | 使用建议 |
|-----------|------|----------|
| `user_behaviour` / `user_access_log` | 行为/访问明细；网站事件见 `user_behaviour` | 必须限时间+事件；优先用已核口径的汇总/DWD |
| `imt_*` | 业务库同步（账号/设备/订单/归因） | 注意 `isdeleted`；ID 字段命名不统一 |
| `dwd_*` | 明细清洗层 | 订单分析优先 `dwd_order_clean` |
| `dws_*` | 汇总层 | 如用户首单 `dws_order_user_firsts` |
| `ads_*` | 应用/报表层 | 现成指标快照 |
| `imm_*` / `user_*_day` | 主题汇总、画像、日指标 | 看表文档粒度与类型 |
| `token_used_aw` / `routing_ledger` | AW 账本（入账）/ 路由逐请求台账（上游原始用量） | **分别 ≈12.5 亿 / ≈1.26 亿行**，必须带时间窗；`routing_ledger` 仅 10-29 起，见 P049 |
| `vw_*` / `imm_view_*` | 视图 | 先确认定义再引用 |
| `tmp_*` / `t_*` / `temp*` / `test*` | 临时/一次性分析 | **默认不当正式口径** |

## 核心实体与常见键

| 概念 | 常见字段 | 注意 |
|------|----------|------|
| 注册用户 | `imt_userinfo.id`，别处常写 `userid` / `user_id` | 另有 `uid`，勿与 `id` 混用未核对 |
| 设备 | 埋点 `device_id`；业务表 `deviceid` | 格式是否一致需抽样 |
| 订单 | `imt_subscriptiongoodsorder.id`；清洗表 `order_id` | 付费用 `dwd_order_clean.is_paid_order` |
| 结账会话 | `checkoutsessionid` / 表内 `id` | `created` 会话≠付费 |
| 上游请求 / 路由尝试 | `routing_ledger.upstreamrequestid`（**网关 UUID**）、`routeattemptid`、`traceid` | 连账本用 `routeattemptid`；**不要用** `token_used_aw.businessid`（imt-api 自生成，与网关 UUID 零交集）。见 P049 |

## 转化类指标口径（P018，已确认）

- **转化主体**：有账号归 **userid**（同一账号多设备只算 1 人）；没有账号用 **device_id**
- 行为次数描述：用户下多设备 **累加**
- 单设备多账户：多为羊毛党；付费分子走订单 userid，behaviour 不进付费分子。同一 `deviceid`、同一 `installtime`、多个 userid 时，去重必须有唯一决胜键；这台是否付过费看任一账号（P018-E）
- **移动端（P037）**：android/ios/ipados 埋点 `device_id` 大部分不在 `imt_deviceinfo`；涉及移动端须说明，勿把设备表当移动端全集

## 查数选表捷径

- **活跃/翻译行为**：`user_behaviour`（必限时、不对时间套函数）；账号并表用 **deviceinfo + `ex_int_arg1` 双路径（P016）**；或日汇总 `user_translate_*`（注意类型）。**★新任务统一 13 翻译事件口径（见 [`../norms/active_metrics.md`](../norms/active_metrics.md)）**；账号级近 N 天活跃天数用 `imm_user_active_day`（13 事件并集，北京日），**勿复用 `user_translate_day`**（8 事件/UTC/单路径）
- **网站 PV / UV、campaign 流量与来源**：先读 [`../norms/web_events.md`](../norms/web_events.md)；从 `user_behaviour` 的网页事件选取，勿用插件设备/账号覆盖全站访客。其它 schema 的派生表仍须范围授权与只读核验
- **按语言拆分**：设备母语用 `imm_device_native_language`（target 优先 + interface fallback；上游 `imm_user_target_lan_stats`）。账号级：userid 下按语言 **SUM(cnt)**，取最大者为母语（P020）
- **付费/会员/试用**：`imt_subscriptiongoodsorder`（`amountpaid` 口径）；**不要用** `dwd_order_clean` / `dws_order_user_firsts`（P012 过程表）
- **账号/设备档案**：`imt_userinfo`、`imt_deviceinfo`（join 前对 userid+deviceid 去重，P015）
- **业务侧归因 / 下单来源**：`imt_subscriptionordersource`、`imt_campaigninfo`（不是全站流量日志；网页 campaign/source/medium 从事件取，见上述网页上下文）
- **团队租户用量看板**：`imt_teamusagedaily` + `imt_teamtenant`（日用量须 `SUM(usage)`，见 task4）
- **Google Workspace 按日看板**：读 `imm_workspace_daily_kpi` / `imm_workspace_daily_dim`（**勿**挂 90d 直查 `user_behaviour`，P022；ETL 见 task5）
- **付费墙按日看板**：读 `imm_paywall_daily_kpi` / `imm_paywall_daily_wide_*`（**勿用** `ads_ab_paywall_*`、~~`imm_paywall_daily_dim`~~；ETL 见 task6）
- **按天累计类看板选型**：先实测直查耗时；慢则日汇总中间表 + 北京日增量 TASK（样板：`imm_user_target_lan_stats` / Workspace 日表，P022）
- **运营查单用户标签**：`imm_user_tag_wide`（一行一 userid、15 标签，当前快照）；新装/激活按环境看真实率：`imm_newuser_activation_by_env_day`（T151/T153，低激活集成环境单列，勿只看全端）
- **供应商网关逐请求对账（UCloud/AstraFlow vs 我方账本）**：必须经 `routing_ledger` 桥接 —— `网关.request_id = RL.upstreamrequestid → RL.routeattemptid = token_used_aw.routeattemptid`；**表名 `routing` 不含 "route" 子串，`LIKE '%route%'` 搜不到**；对比前必须逐条 JOIN 或剔除 `finish_reason=length` 上限幽灵行（P049）。`routing_ledger` 仅覆盖 2026-10-29 起，历史月份不可套用。

## 维护

- 结构同步：`python scripts/sync_table_catalog.py`（仅 immdata）。**2026-11-20 跑过一次**（86 张），**2026-12-10 手工补录 3 张新表达 89 张**（86 BASE + 3 VIEW）：`imm_newuser_activation_by_env_day`（T153）、`imm_user_active_day` / `imm_user_tag_wide`（T162）；未重跑脚本以免丢手工注释。历史上的「80 vs 111」不是权限问题：11-09 库里确实只有 80 张，11-17 新建 6 张 Google Ads 表后变成 86；INDEX 旧版是从 11-09 起没刷新的快照，多留了 46 张已删表、又漏了 20 张现存表。
  - ⚠️ 两个同步坑：① 脚本**只保留 `<!-- AUTO:SCHEMA -->` 段之外**的手工内容，写在自动段内的列注释会被冲掉（故字段速记一律放段外）；② 它按库内 `table_comment` 写注释，`routing_ledger` 等库内注释为空，INDEX 里的说明是手工补的，重跑会丢，需重补。
  - 46 张已下线表的孤儿单表文档已于 2026-11-20 删除（另有 `imm_paywall_daily_dim`，8-27 已废弃）。现在 `docs/tables/immdata/` 与库、INDEX 严格一一对应（86 = 86 = 86）。脚本本身不会自动删孤儿文档，将来若有表下线需手工清理。
- 索引：[`INDEX.md`](INDEX.md)
- 单表：[`immdata/`](immdata/)
