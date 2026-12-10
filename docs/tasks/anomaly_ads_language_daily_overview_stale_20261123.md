# 异常：分语言数据概览看板停更（2026-11-23）

- **需求编号**: T132
- **规范大类**: anomaly
- **状态**: ✅ 已完成（只读诊断；修复需 Databend Cloud 运维/工单）
- **日期**: 2026-11-23
- **定稿 SQL**: 无 / 仅只读诊断

## 初始需求

用户反馈「之前做的这个分语言的看板数据不更新了，看下自动任务和数据，哪里有问题导致的」；截图为 Superset Dashboard「IMM-数据概览（分语言）」，卡片日期停在 2026-11-20，有效会员表格停在 2026-11-22。

## 口径

| 项 | 定义 |
|----|------|
| 时间窗 | 数据新鲜度以 2026-11-23 为基线；表水位看近 14 天 `MAX(dt)` / `MAX(update_time)`；任务历史看 `system.task_history` 近 14 天 |
| 对象 | 看板数据源 `immdata.ads_language_daily_overview`；上游 `imm_entity_daily_funnel`；写入任务 `task_run_daily_etl` |
| 判定 | 「数据层」= 表水位落后；「挂板层」= 表新但 Dataset/Chart 写死日期。按 `docs/norms/dashboard.md` 停更二分法排查 |
| 主体 | 只做只读诊断，不代跑写操作 |

## 需求覆盖对照

| 条目 | 落点 | 状态 |
|------|------|------|
| 表水位是否落后 / 从哪天开始 | `ads_language_daily_overview` 的 `MAX(dt)`、`MAX(update_time)`、逐日覆盖 | 进行中 |
| 自动任务近期运行状态 | `system.task_history` / `system.tasks`：`task_run_daily_etl` 等 | 进行中 |
| 根因（数据层 vs 挂板层） | 表水位 + 上游表 + 任务失败原因交叉 | 进行中 |
| 给修复建议（本仓只读不代跑） | 对照历史 T032 / T086 同链路故障 | ✅ |

## 证据链（2026-11-23 11:2x 只读实查）

### 1) 数据层：水位停在 11-20，与截图一致

| 项 | 实测值 |
|----|--------|
| `ads_language_daily_overview` | `MAX(dt)=2026-11-20`，`MIN(dt)=2026-03-04`，35,337 行 |
| 最新一批 `update_time` | `2026-11-20 20:49:37.619309`；11-07～11-20 共 14 天全是这次回刷写入 |
| 上游 `imm_entity_daily_funnel` | `MAX(dt)=2026-11-20`（同源同停，非单表问题） |
| 截图卡片日期 | 2026-11-20 —— 与表水位**完全对齐**，说明卡片读的就是这张表，不是 Superset 写死日期 |
| 对照：有效会员表 | `ads_member_valid_daily_snapshot.MAX(stat_date)=2026-11-22`，由独立任务 `task_member_valid_daily_snapshot`（Started，最后提交 11-22 16:01 BJ）写入；截图表格到 11-22 属正常，与 6 张卡片不同源 |

近期实际成功刷新日（按 `DATE(update_time)` 分组）：11-01、11-03、11-04、11-09、11-10、11-14、11-15、**11-20**；11-21/11-22/11-23 均无写入。

### 2) 自动任务：`task_run_daily_etl` 连续 FAILED

任务登记：`Started`，`CRON 0 10 20 * * * TIMEZONE UTC`（北京次日 04:10），definition=`CALL PROCEDURE run_daily_etl()`；下次运行 11-23 20:10 UTC（`next_schedule_time` 正常，任务没被挂起）。

| scheduled_time (UTC) | state | 失败点 | 耗时 |
|----------------------|-------|--------|------|
| 2026-11-22 20:10 | **FAILED** | SQL:20 `CREATE TEMP TABLE tmp_ub_d1` | 11 分钟 |
| 2026-11-21 20:10 | **FAILED** | SQL:20 `CREATE TEMP TABLE tmp_ub_d1` | 28 秒 |
| 2026-11-20 20:10 | SUCCEEDED | 产出 dt=11-20，回刷 14 天 | 42 分钟 |
| 2026-11-19 20:10 | **FAILED** | SQL:275 `CREATE TEMP TABLE tmp_entity_lang_pref` | 37 分钟 |
| 2026-11-18 20:10 | **FAILED** | SQL:37 `CREATE TEMP TABLE tmp_ub_d7` | 27 分钟 |
| 2026-11-17 20:10 | **FAILED** | SQL:20 `CREATE TEMP TABLE tmp_ub_d1` | 16 分钟 |
| 2026-11-16 20:10 | **FAILED** | SQL:20 `CREATE TEMP TABLE tmp_ub_d1` | 5 分钟 |

> `system.task_history` 对该任务仅保留近 7 次（全局未过滤视图只有 100 行/近 48 分钟的高频任务），再早的失败明细库内查不到。

### 3) 根因：OSS `query-storage-aqua` 403 AccessDenied（与 T086 同类复发）

6 次失败报错**完全一致**，均为 `code 3002` → `PermissionDenied (persistent) at read`：

```
uri: https://query-storage-aqua.cn-beijing.oss.aliyuncs.com/tneqaz1f8/.../_b/*.parquet
status 403
OssError { code: "AccessDenied",
  message: "You have no right to access this object because of bucket acl.",
  host_id: "query-storage-aqua.cn-beijing.oss.aliyuncs.com" }
```

- 触发点全是 `CREATE TEMP TABLE`：临时表块必须落到实例平台代管的查询/中间存储桶 `query-storage-aqua`（不在用户阿里云账号下，见 T086 定论），该桶对部分对象返回 bucket ACL 403。
- 不是 T032 的 `install_day` 非法日期（本次报错无 `to_date out of range`），不是 SQL 逻辑变坏；11-20 能成功说明是**间歇性/部分对象**的 ACL 故障，不是全桶永久拒绝。
- 其它日常任务正常：`user_behaviour_task_new` 近 3 天 48 次全 SUCCEEDED；`task_daily_mmr` / `task_daily_mmr_by_language` / `task_member_valid_daily_snapshot` 等 `state=Started` 且 `next_schedule_time` 均指向 11-23，`imm_daily_mmr_by_language.MAX(stat_dt)=2026-11-23`。故障面限于 `run_daily_etl` 产出的 `ads_language_daily_overview` + `imm_entity_daily_funnel`。
- 另有已知无关故障：`user_access_log_task` 每分钟 FAILED（UDF 证书 `UnrecognisedName`），自 T086 结案遗留，不影响本看板。

### 4) 修复路径（本仓只读，给有写仓权限/运维执行）

1. **根治**：按 T086「桶归属判定」，在 Databend Cloud 实例 `tneqaz1f8` 的存储设置 / 工单修复 `query-storage-aqua` 的 bucket policy 与实例存储身份权限（用户侧无该桶入口）。
2. **验证**：桶权限恢复后观察下一次 `task_run_daily_etl` 是否 SUCCEEDED。
3. **补数**：该过程自带 **14 天回刷窗口**（11-20 那次把 11-07～11-20 全量重写），因此权限恢复后**只需一次成功运行**即可补齐 11-21～11-23；无需单独补数脚本，也不要重跑已成功的 11-20。
4. **绕过（若工单周期长）**：`sql/reports/anomaly_t086_bypass_run_daily_etl_scratch_tables_20261026.sql`（TEMP→真表，写仓执行）。实测当前过程仍是 `CREATE TEMP TABLE tmp_ub_d1`（失败 SQL:20 原文可证），说明该绕过版**未部署/已回滚**，语义仍适用；用前须由写仓同学核对版本差异。
5. **看板侧**：无需改 Dataset/Chart —— 卡片日期 11-20 与表水位一致，不是 P029 写死日期问题。权限恢复、表刷到 11-23 后看板自然恢复。
6. **防复发**：对 `system.task_history` 中 `state='FAILED'` 且报错含 `AccessDenied`/`query-storage-aqua` 加告警，避免再次连续多日无人知。

## 抽样复核（正式交付）

- **P019 通过（数据层）**：`dt='2026-11-20'` 抽样 `zh-CN` DAU=613,316、新装=57,072、新激活=18,866、订单=308；全语言当日 DAU=708,771、安装=102,552、激活=32,077、订单=467，与 11-14～11-20 同量级（DAU 53.2万～76.1万），不是假零/串组。
- **P019 通过（归因）**：截图卡片日期、6 个指标字段（`dau`/`new_install`/`new_activation`/`activation_rate`/`pay_today_order_cnt`/`pay_today_amount`）与表字段一一对应；卡片停在 11-20 与 `MAX(dt)=11-20` 完全一致，排除挂板层写死日期。
- **P019 通过（对照）**：有效会员表 `MAX(stat_date)=11-22` 与其独立任务水位一致，说明不是整个看板数据源都挂，只有 ETL 产出表停更。
- 未做写操作；未采信无法证实的 Superset 后端配置（本仓无 Superset 连接，P043）。

## 追问复核（11-23 11:3x）：是不是上周清账号权限导致的？

**结论：不是 `system.users` 的 SQL 账号/GRANT 清理导致；是平台侧存储桶 ACL，与 T086 同一根因。**

| 验证项 | 实测证据 | 判定 |
|--------|----------|------|
| 任务执行身份 | `task_run_daily_etl.owner = account_admin`（**角色**，非某个具体用户）；`SHOW GRANTS FOR ROLE account_admin` 仍有 `GRANT ALL ON *.*`；任务 `Started`、definition=`CALL PROCEDURE run_daily_etl()`、`next_schedule_time=2026-11-23 20:10` 正常 | 执行身份未被撤权 |
| 被清账号范围 | `system.users` 从 11-20 记录的 **28 → 21**（少 7 个，含 jinmei@/yuanjinqinci@/lacklock@gmail.com 等非组织成员或 Gmail 号）；现存 3 个平台 serviceaccount 全在，且均与任务 owner 无关 | 清理的是个人账号，非 ETL 执行身份 |
| 报错层级 | 6 次失败全部是 OSS 对象读 `status 403 / OssError AccessDenied ... because of bucket acl`，发生在 `CREATE TEMP TABLE` 读 `_b/*.parquet` 中间块；**没有任何一条 SQL 层 "Permission denied on table/database"** | 存储层，非 SQL 授权层 |
| 时间对齐 | ETL 自 **11-16 20:10 UTC** 起失败（11-14/15 成功）；账号最后一次变更 `update_on=2026-11-20 01:55`（mira 新建，只读号） | 失败早于 11-20；无账号改动与失败起点对应 |
| 平台归属 | `query-storage-aqua` 不在用户阿里云账号下，实例 `tneqaz1f8` 平台代管（T086 定论）；用户侧无入口 | 平台侧修复 |

- 与 T086（10-24/25 那次）**完全同一个**：同一桶 `query-storage-aqua`、同一 `AccessDenied ... bucket acl`、同一失败点 `CREATE TEMP TABLE`。区别仅在这次反复更久（11-16 起 7 天，中间 11-20 成功一次 ⇒ 间歇性/部分对象，非全桶永久拒绝）。
- **P043 保留条件**：若用户"清权限"清的不是 SQL 用户而是在 **Databend Cloud 控制台改了实例存储身份 / RAM 授权 / 存储连接**，那会直接改变平台代管桶的访问凭证，与此 403 相关。需用户确认清理发生的具体位置（库内 `system.users` / 控制台成员 / 云 RAM 与实例存储设置）才能最终排除。当前证据只支持"库内账号清理与此无关"。

## 再追问复核（11-23 11:3x）：之前炸的是哪个看板？是不是应该一起炸？

**之前炸的就是同一张看板，不是别的**：T032（09-06）、T086（10-24/25）两次历史故障，用户当时反馈"看板停在 6-23"的也是这张「IMM-数据概览（分语言）」——数据源同为 `ads_language_daily_overview`，写入方同为 `task_run_daily_etl`。所以严格说**不是两个看板先后炸，是同一张看板的第三次发作**（T086 已于 10-29 修复补数，本次 11-16 起复发）。

**"要炸都炸"在数据层成立**：`run_daily_etl()` 一次产出 6 张表，本次几乎全停在同一水位：

| 产出表 | 当前水位 | 说明 |
|--------|----------|------|
| `ads_language_daily_overview` | `MAX(dt)=11-20`，`update_time=11-20 20:49` | 6 张卡片的数据源 |
| `ads_language_install_week_feature_funnel` | `update_time=11-20 20:50` | 停 |
| `imm_entity_current_profile` | `update_time=11-20 20:47` | 停 |
| `imm_entity_daily_feature_usage` | `MAX(dt)=11-20` | 停 |
| `imm_entity_daily_funnel` | `MAX(dt)=11-20` | 停 |
| `imm_device_native_language` | `update_time=11-22 22:07` | **唯一还新**，因另有独立任务 `update_imm_device_native_language` 链（22:00/22:30/23:00 UTC）在跑，不单靠本 ETL；是维度表，不是看板指标源 |

⇒ 过程一失败，**它写的表确实一起停**；只有被其它独立任务兜底的母语维表例外。

**看板层不是"全炸"的原因**：其它看板（有效会员、MMR 分语言、付费墙、workspace 等）读的是**别的任务**产出的表，那些任务都 Started 且正常（`ads_member_valid_daily_snapshot`→11-22、`imm_daily_mmr_by_language`→11-23、`imm_paywall_daily_kpi` 等 `next_schedule_time` 均指向 11-23）。故障边界＝"这一个过程 + 它写的 6 张表 + 读这 6 张表的看板"，不是整个 Superset。
