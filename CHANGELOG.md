# 变更日志

> 本仓为沉浸式翻译插件的**只读查数仓库**（范围 `immdata`）。本文件记录阶段性发版内容，便于 clone 后了解每批新增了什么能力。

## v2026.12.10 — 活跃口径统一 13 翻译事件 + 文档体系精简 + 近三周查数成果

### ★核心口径变更：活跃统一 13 翻译事件
新任务凡涉及活跃（DAU / WAU / MAU / 留存 / 活跃天数）统一以 **13 个翻译事件并集**为基础（T025 的 14 业务事件剔侧栏 `translateTextInSidePanel`），跨事件 `COUNT(DISTINCT device_id)` 不相加。**老报表数字保留老口径，不回填 / 不重算 / 不替换**。
- 权威规范：`docs/norms/active_metrics.md` + `.cursor/rules/activity-caliber.mdc` + `AGENTS.md` 硬约束 + `translate_biz.md` / `norms/README.md` 互链。
- 实测覆盖差异：`user_behaviour` 与日表只有原生活跃事件名（PDF / 电子书靠 `translate_page` 的 `page_type`），仅周表 `imm_device_event_by_utf8_week` 有 3 个合成名。样板 T157 `sql/reports/dashboard_fullfunction_translate_metrics_20261208.sql`。

### 新增避坑
- **P058**：`NOT IN` 子查询含 NULL 导致主查询恒空（T157 全功能日活曾恒 0）；须 `IS NOT NULL`，且上线前实跑原版 SQL。
- **P059**：13 事件新口径 vs 老报表老口径隔离，不回填、不重算。
- P051–P057（成员 / 试用 / 订阅「当前生效」锚点等）已入手册。

### 新表补录（库内 89 = 86 BASE + 3 VIEW）
`imm_newuser_activation_by_env_day`（T153）、`imm_user_active_day` / `imm_user_tag_wide`（T162）；INDEX / OVERVIEW / 单表文档同步（未重跑同步脚本，保留手工注释）。

### 文档体系
- `docs/tasks/README.md` 278→228 行：157 任务压缩为「编号 / 大类 / 状态 / 文档 / 一句话」，修 T074 / T075 断链、T097 错位、T017 占位。下一可用编号 **T168**。

### 近三周查数 / 看板成果（11-20 ~ 12-10）
- 看板：B 站同语言字幕剔除（T140–143）、分语言看板 MMR 人民币（T144）、全功能翻译指标 13 事件（T157）、新用户激活分环境（T153）、用户标签宽表（T162）。
- 查询：双 11 繁体收入、家庭套餐到期转化、模型 token / 账单价 90 天、繁中累计安装激活注册、繁体激活归因拆解、web64679 token 扣减。
- 核查：繁中付费 / 免费 MAU、直播助手平台、每日替换重复、MMR 未归因下跌、团队用量 1130 / 近期、视频翻译设备激增、GCP 账单、日本体验邀请名单。

### 工程
全程只读（未写库 / 未执行任何 DDL / DML）；T167 走完 `wf` 门禁至 audited，`wf_audit.py` EXIT=0（仅历史质量债）。

## v2026.11.18 — Stripe 直读能力 + 近 7 天查数成果

### 新增：Stripe 只读直读（外部数据源）
不落库、不建同步任务；只读 Key 经 API 拉取 → 缓存 `output/` → 内存 join `immdata` → 出结论。Key 只放本地 `.env`（已 gitignore），文档/脚本/Git 均无真实 Key 值。

- **引导文档**：`docs/stripe/README.md`（连接/权限矩阵/关联键/坑/脚本清单）、`docs/stripe/resources.md`（14 个资源实测字段，3 个 403）。
- **客户端**：`scripts/stripe_client.py`（唯一网络出口，严格 GET/list + 429 退避）。
- **分析任务**（均走 wf 门禁、只读）：
  - T124 直读可行性调研（账号版本、权限矩阵、关联键实测）。
  - T126 Stripe × 行为 商业分析（近 30 天实付/退款争议/结构/价值分层，含对账样本）。
  - T127 主动取消流失 × 流失前行为（comment 多语种归类、核心组对照、时间趋势假象更正）。
  - T128 流失组 vs 对照组同锚点日配对（活跃度/定价页/错误弹窗行为差异）。
- **入口挂载**：`AGENTS.md`、`docs/onboarding.md`、`.cursor/rules/stripe-readonly.mdc`、`docs/tables/README.md`；两张僵尸表文档标注「库里已不存在」。
- **关联键**：`imt_subscriptiongoodsorder.invoiceid/subscriptionid/priceid`（`in_`/`sub_`/`price_`）+ `imt_userinfo.email`；退款/争议链路 `invoice → payment_intent → charge → refund/dispute`（不依赖无权限的 checkout session）。

### 新增：Google Ads 数据接入（T119）
- 一步直写脚本（API → `immdata.google_ads_*`，6 张 ODS 表）、`sql/schema/` 下 DDL。
- CSV 校验、渠道转化基线、飞书繁体网页翻译日表取数 SQL 与交接指引（`docs/guides/`）。
- 依赖：`google-ads`、`google-auth-oauthlib`；凭证 `config/google-ads.yaml` 已加入 gitignore。

### 其它查数成果（11-11 ~ 11-18）
- T125 推文 datapack Q2→Q3 迁移（格式基准固化，迁移脚本禁重跑）。
- MI browser 可识别性/平台分布、SG/MY 收入同比、Tab2 移动端与留存核对、繁体官网 PV/UV、直播助手桌面端接入核查、同语种/运行时压力 Toast、UCloud luna 比率与账单、移动端 top pages、赠礼周漏斗刷新等任务留档与定稿 SQL。

### 安全 / 工程
- `.gitignore` 新增 `config/*client_secret*.json`、`config/*service-account*.json`、`config/google-ads.yaml`、`.vendor/`。
- `.env.example` 新增 `STRIPE_API_KEY` 占位（仅类型说明，无真实值）。
- 全仓扫描确认无真实 Key 值；修正 onboarding 历史坏链。
