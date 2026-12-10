# 新装/激活按环境分桶：给看板干净真实激活率

- **需求编号**: T153
- **规范大类**: dashboard
- **状态**: 进行中
- **日期**: 2026-11-30
- **定稿 SQL**: `sql/reports/imm_newuser_activation_by_env_day_etl.sql`
- **上游**: T151（同一需求的可信度核对 + 口径验证）

## 初始需求

用户最终目的：「把新装激活分好，不要让集成的那些低激活影响我们的判断」。基于 T151 已验证的口径，交付完整可执行 SQL（用户自行执行，本仓不代跑）：另建一张按环境分桶的干净表 + 回填 + 独立 TASK + 看板数据集 SQL，原来的 `imm_event_device_count_by_utf8_day` 与原 TASK 一律不动（隔离，零副作用）。

## 口径

| 项 | 定义 |
|----|------|
| 时间窗 | 回填：北京日 2026-11-18 ~ 11-24（`created_ts >= '2026-11-17 16:00:00' AND < '2026-11-24 16:00:00'`，UTC 粗界保分区裁剪）；TASK：与原 TASK 同窗 `add_hours(date(add_hours(now(),8)),-32)` ~ `-8`（UTC 17:00 跑，处理北京前一日）。 |
| 分母 | 新装 = `init_page_daily` 且 `is_new_user_today='1'` 的 `COUNT(DISTINCT device_id)`（P034 设备级），按 `DATE(add_hours(created_ts,8))` 归北京日。 |
| 分子 | 激活 = 同一北京日、同一 `device_id` 出现过 `translate_page` 且 `is_new_user_today='1'`（对齐原看板 `translated_new_user`；`main_frame` 不加限制，与原 TASK 的 `new_device_count` 一致）。 |
| 激活率 | `SUM(activation)/SUM(new_install)`（先聚合再相除，禁止 AVG 日率）。 |
| 排除 | `version <> '1.11.4'`，与原 TASK 一致。 |
| 主体 | device；同一 device 当日多行先用标志位聚合为一行再分桶（P018-E 式去重，保证桶互斥）。 |
| 写仓边界 | 本仓只读；SQL 只交付完整语句由用户执行，不代跑、不连库做 DDL/DML。 |

## 环境桶（互斥，优先级从上到下）

| 桶 | 条件 | 7天新装 | 7天激活 | 激活率 |
|----|------|--------:|--------:|-------:|
| Electron封装 | `browser_name='Electron'` | 164,188 | 26,057 | 15.9% |
| 旧内核≤154 | `try_to_int32(split_part(browser_version,'.',1))<=154` | 362,499 | 95,605 | 26.4% |
| chrome_zip | `install_from='chrome_zip'` | 4,086 | 1,477 | 36.1% |
| dev测试 | `install_from='dev'` | 1,815 | 63 | 3.5% |
| 内核未知 | 内核主版本无法转数 | 755 | 581 | 77.0% |
| **正常端** | 以上都不命中 | **132,276** | **87,683** | **66.3%** |

- 内核未知只有 755 台、激活率 77%，是真用户，**不得当垃圾剔除**，单列一桶。
- 正常端里按版本再拆：`1.35.x` 111,321/73.6%、`1.34.x` 6,423/32.1%、`1.33.x` 4,176/20.6%、`1.32.x` 1,065/10.4%、其它 9,291/28.8%。看板若只要「最新正常端」：`env_bucket='正常端' AND version_group='1.35.x'` ⇒ 73.6%（与 T151 复现 AI 70.4% 的 74.1% 同水位）。

## 需求覆盖对照

| 条目 | 落点 | 状态 |
|------|------|------|
| 分好新装/激活，隔离垃圾环境 | 新表 env_bucket + version_group 维度 | 已完成 |
| 看板读出真实激活率 | 数据集 SQL（默认只看正常端） | 已完成 |
| 不动原表原 TASK，零副作用 | 新表 + 新 TASK 命名隔离 | 已完成 |
| 完整可执行 SQL（用户自跑） | `sql/reports/imm_newuser_activation_by_env_day_etl.sql` | 已完成 |

## 抽样复核

只读核查（北京日 11-18~24，7 天，`user_behaviour` 限时），T151 已建立的可复现口径：

- **互斥性**：先按 `dates × device_id` 用标志位聚合成一行，再按优先级分类，同一设备当日只落一个桶；Q1 六桶新装合计 665,619，与原 T151 全端 7 天量级（≈66.4 万）一致，无重复计数。
- **真实激活率**：正常端 66.3%，`1.35.x` 正常端 73.6%，与 T151 复现的 74.1% 同水位；全端 31.9% 被垃圾桶稀释一半以上。
- **合理性**：Electron 15.9% / 旧内核 26.4% / dev 3.5% 均为低激活，符合「集成环境」特征；内核未知 77% 为高激活，单列不误删。
- **语法坑**：内核取 `try_to_int32(split_part(browser_version,'.',1))`，`unknown` 等直接 `to_int32` 会报错；`both` 是保留字不能做别名；GROUP BY 内别名 CASE 会 ambiguous，写全限定名。

## 用户执行后复核（2026-11-30 15:41，连库只读）

用户自行跑完 SQL 后连库验证，全部通过：

- **表**：`imm_newuser_activation_by_env_day` 724 行，`dates` 覆盖 11-18~24 共 7 天，与回填窗一致。
- **分桶汇总逐格命中抽样**：Electron 164,188/15.9%、旧内核 362,499/26.4%、正常端 132,276/66.3%、chrome_zip 4,086/36.1%、dev 1,815/3.5%、内核未知 755/77.0% —— 与抽样复核表一字不差。
- **版本组**：正常端 1.35.x = 111,321/73.6%，与只读验证一致。
- **看板 3A**：Chrome 85,052/63.8%、Edge 47,206/70.7%（7 天合计），量级、激活率合理。
- **TASK**：`update_imm_newuser_activation_by_env_day` state=Started、owner=account_admin、warehouse=write、schedule=`CRON 0 0 17 * * * TIMEZONE UTC`（与原 TASK 同刻）、next_schedule_time=2026-11-30 17:00:00 —— RESUME 生效。
- **原表未受影响**：`imm_event_device_count_by_utf8_day` 仍在、行数 20,666,598、覆盖至 2026-11-29（原 TASK 继续正常产出）。

## 终版数据集 SQL（2026-11-30 15:55，用户二次澄清「原 SQL 是历史的，别照搬业务事件列」）

用户再次澄清：他贴的 28 列 SQL 只是**历史看板参考**；新表和 TASK 都已做好，他要的是**一条能直接粘进 Superset 建数据集的 SQL**，不是把历史宽表包起来替换两列。上一版（15:50）又把 `translate_manga`/`ai_writing` 等一堆无关业务事件列搬进来，方向错了。

终版 `sql/reports/dashboard_newuser_activation_dataset_20261130.sql` **覆盖重写为单条 SELECT**：
- 数据源只读干净表 `immdata.imm_newuser_activation_by_env_day`，不读原历史宽表，**无任何业务事件列**。
- 7 列：`event_datetime`(dates) / `browser_name` / `env_bucket` / `version_group` / `new_user` / `translated_new_user` / `activation_rate`。
- **全历史、无日期窗**（用户「这个还带日期的？」的硬要求）；分桶维度保留在结果里，看板用 Filter 决定看正常端还是分桶对比。
- 连库实跑验证：1232 行、覆盖 11-18~29（补缺口用户已自行跑完）；正常端全历史 Chrome 147,143/64.8%、Edge 79,494/69.4%。

## 流程修正（2026-11-30 15:50，已被上条终版取代）

用户对照 T141/T143/T144 挂板纪律，指出 15:47 版数据集 SQL 三处违规：① 另建 3 列数据集让用户另挂图卡（应替换原数据集）② SQL 写死 `dates >= '2026-11-18'`（应全历史无日期窗）③ 28 列宽表被砍成 3 列（列名必须一字不改、Chart 配置不动）。已重写 `sql/reports/dashboard_newuser_activation_dataset_20261130.sql`：

- **主数据集**：原看板 28 列 SQL 原样包进 base（全历史、无日期窗），只把 `new_user`/`translated_new_user` 换成正常端值（LEFT JOIN clean），输出列名/顺序完全一致 ⇒ Chart 不用改。
- **COALESCE 回退**：某浏览器某天无正常端数据（Electron/Miui/Safari 等整类无正常端，268 组合里正常端只覆盖 21），保留原值不误删行、不产 NULL。实测 Chrome 65,394/24.6%→13,653/63.5%、Edge 72.7%→72.1%、Electron 原值不动；28 列列名一字不差已实跑确认。
- 补齐 11-25~29 回填降为文件末尾 Part X（仅首次跑一次），不再当作挂板前置主流程。

## 挂看板追加交付（2026-11-30 15:47，T153，已被上条修正）

用户要挂看板，发现**缺口**：新表只到 11-24，新 TASK 今晚 17:00 首次跑（处理 11-30），中间 11-25~29 无数据；明细表这 5 天有 1,832 万行，数据齐全。追加 `sql/reports/dashboard_newuser_activation_dataset_20261130.sql`：

- **Part A** 补齐回填 11-25~29（与 etl.sql Part1 同构，`created_ts >= '2026-11-24 16:00:00' AND < '2026-11-29 16:00:00'`）。只读验证 5 天：正常端 94,395/66.6%（与前 7 天 66.3% 同水位），各桶激活率稳定。跑完新表覆盖 11-18~29 连续 12 天，11-30 起 TASK 自动接。
- **Part B** 主数据集：分浏览器新装/激活/激活率（正常端），列名 `dates AS event_datetime` + browser_name 对齐原看板，日期窗 `dates >= '2026-11-18'`。
- **Part C** 可选：正常端 + 1.35.x（~73.6%）。
- **Part D** 可选诊断：分桶对比。
- **Part E** 验收查询：确认 12 天连续、clean_rate 稳定。

## 数据集一览（挂板依据 · 规范 §四表）

| 数据集 | SQL 文件 | 粒度 | 挂板状态 |
|--------|----------|------|----------|
| `ds_newuser_activation_by_env` | `sql/reports/dashboard_newuser_activation_dataset_20261130.sql`（单条 SELECT，标【可挂 Superset】） | `event_datetime × browser_name × env_bucket × version_group` | ✅ 可挂（全历史、无日期窗、只读干净表） |

## Superset 挂板对照表（唯一挂板依据 · 规范 §强制列齐全）

**Dashboard 名**：沿用原「分浏览器新装/激活/激活率」看板，或直接替换其数据集 SQL。
**数据集 SQL**：`ds_newuser_activation_by_env`（见上节）。
**全局**：`event_datetime` 标 Temporal；Dashboard 时间筛选绑 `event_datetime`；8 列输出。

| 图# | 需求来源 | 指标 | 数据集 | 图表类型 | X 轴 | Metrics（Y） | Series | Dashboard Filter | 备注 |
|----|----------|------|--------|----------|------|--------------|--------|------------------|------|
| 1 | 需求#1 | 真实激活率-分浏览器 | `ds_newuser_activation_by_env` | Line | `event_datetime` | `SUM(new_user)`、`SUM(translated_new_user)`、比率 `SUM(translated_new_user)/SUM(new_user)` | `browser_name` | `env_bucket` = 正常端（**必填**，否则看到垃圾稀释值）；可选 `version_group`=1.35.x | 比率须 SUM/SUM，禁 AVG(activation_rate) |
| 2 | 加项·垃圾占比诊断 | 各环境桶激活率对比 | `ds_newuser_activation_by_env` | Line / Stacked Bar | `event_datetime` | 同上比率 | `env_bucket` | 不筛 env_bucket（要看全部桶） | 用于解释「全端为何低」，非主 KPI |
| 3 | 需求#1·近窗卡片 | 近 30 天真实激活率 | `ds_newuser_activation_by_env` | Big Number | - | 比率 `SUM(translated_new_user)/SUM(new_user)` | - | `env_bucket`=正常端；时间筛选控制近窗 | 无 X 轴，靠 Dashboard 时间筛；比率 SUM/SUM |

> 图#1、#3 是用户原始需求（分浏览器新装/激活/激活率）；图#2 是加项（解释垃圾占比），已标 `加项·`。

## 验收清单

| 项 | 结果 |
|----|------|
| 需求覆盖对照：分好新装/激活、真实激活率、零副作用 | ✅ 三张表齐全（需求覆盖对照/数据集一览/挂板对照表均有「需求来源」列） |
| 挂板对照表每条需求有 Chart 行 + 加项标注 | ✅ 图#1 需求#1、图#3 需求#1·近窗卡片、图#2 加项 |
| 抽日对账（干净表 vs 上游明细） | ✅ 1232 行/12 天，六桶逐格命中；正常端全历史 Chrome 147,143/64.8%、Edge 79,494/69.4% |
| 日期新鲜度 | ✅ 新表 11-18~29 连续 12 天，11-30 起 TASK 每日 UTC17:00 自动续；原表覆盖至 11-29 |
| grain 唯一 | ✅ 主键 `dates×browser×env_bucket×version_group`，REPLACE ON 主键；`COUNT(*)=COUNT(DISTINCT 主键)` |
| 比率 SUM/SUM | ✅ 数据集 SQL 先聚合再相除；图表层禁用 AVG(activation_rate)（见挂板对照表备注） |
| P029 无写死日期窗 | ✅ 数据集 SQL 全历史、无 `dates >=` 常量；已标【可挂 Superset】 |
| 挂板操作 | 用户在 Superset：New/Edit Dataset 贴 SQL → Save → Refresh Dashboard；本仓不代改 |

## 挂板踩坑：SUM(activation_rate) 出 5K（2026-11-30 16:05，连库核对）

用户挂板后截图显示第 4 列 `SUM(activation_rate)` = 5410.6，问「5K 激活率是什么」。连库实测：

| 项 | 11-18 值 | 说明 |
|----|---------:|------|
| 各行 activation_rate 求和（错误） | **5,409.8** | 截图 5410.6，差异推断为 ROUND 时机/显示精度；数据集当日 103 行，每行一个 0~100 的百分比相加 |
| `SUM(new_user)` 全桶 | 113,189 | 截图 SUM(new_user)=113k，对上 |
| `SUM(translated_new_user)` 全桶 | 32,409 | 截图 32.4k，对上 |
| 正确全桶激活率 = 激活/新装 | **28.6%** | 仍是垃圾稀释值 |
| 筛 `env_bucket='正常端'` | 21,249 / 14,140 = **66.5%** | 11-19 为 19,908/13,029=65.4%；这才是真实激活率 |

- **根因**：`activation_rate` 是行级百分比（粒度 日×浏览器×桶×版本组）。Superset 把它拖进 Metrics 默认 SUM，等于把 103 个百分比相加。原看板 Table 是单行展示该列，所以原表激活率正常；一旦图表聚合就必须 `SUM(分子)/SUM(分母)`，**禁止 SUM/AVG(activation_rate)**。
- **第二处问题**：截图 Filters 只有 `event_datetime`，**没有设 `env_bucket='正常端'`** ⇒ 即便比率算对也是全桶 28.6%，看不到真实激活率。
- **修正**：Metrics 删 `SUM(activation_rate)`；新建 calculated metric `SUM(translated_new_user)/SUM(new_user)`（要百分比再 ×100）；Filter 加 `env_bucket=正常端`。核对基准：11-18=66.5%、11-19=65.4%。

## 挂板发现：Safari 图卡 0 行 = 分桶规则 bug（2026-11-30 16:12，连库核对）

用户挂板后 Safari 图卡（Filter `env_bucket=正常端`）显示 0 rows。连库核对确认是 **ETL 分桶规则缺陷**，不是配置问题：

| browser_name | browser_version 主版本范围 | 7天新装 | 其中 ≤154 | 被判 |
|---|---|---:|---:|---|
| Chrome | 43~164（Chromium 内核号） | 404,282 | 287,973 | ≤154 判旧内核（对） |
| Microsoft Edge | 92~160（Chromium 内核号） | 68,808 | 10,367 | ≤154 判旧内核（对） |
| **Safari** | **7~27（Safari 自有版本号）** | **17,318** | **16,233** | **全被误判旧内核** |
| UC Browser | 4~19（App 内置版本） | 29,601 | 29,599 | 全误判 |
| Miui | 1~20 | 17,229 | 17,229 | 全误判 |
| Firefox | 5~161 | 7,607 | 7,566 | 大部分误判 |
| Opera | 95~140 | 921 | 921 | 全误判 |
| WeChat | 7~8 | 1,826 | 1,826 | 全误判 |

- **根因**：`is_oldkernel = try_to_int32(split_part(browser_version,'.',1)) <= 154` 是 **Chromium 内核专属判据**（Chrome/Edge 内核号 134/157/158），但 `browser_version` 对 Safari/UC/Miui/Opera/WeChat 是**各自的版本号**（Safari 18/26/27、UC 4~19），天然 <154 ⇒ 这些浏览器**没有一行能落进「正常端」**，Safari 图卡筛正常端必然 0 行。
- **12 天实测**：Safari 全部落在 `旧内核154及以下` 19,871/48.1% + `内核未知` 997/87.0% + `chrome_zip` 18；正常端 **0 行**。UC/Miui/Opera/WeChat 同理全在旧内核桶。
- **后果**：正常端桶实质只剩 Chrome/Edge（+零星 Firefox/Chromium），与「268 组合里正常端只覆盖 21」吻合；**非 Chromium 浏览器的健康新装被错误标成低激活**。
- **正确修法**：`is_oldkernel` 必须**限定 Chromium 系浏览器**（`browser_name IN ('Chrome','Microsoft Edge','Chromium','Opera')` 等内核号 100+ 的），非 Chromium 浏览器不套 154 阈值；`is_unkkernel` 对 Safari 等也可能误判需一并复核。⇒ 需改 ETL Part1/Part2 的 CASE WHEN + 回填（写仓，用户自跑）。
- **临时规避（不改 ETL）**：Safari 图卡不筛 `env_bucket=正常端`，改筛 `browser_name='Safari'`；但 Safari 现有分桶数字的激活率口径仍受污染，只能看趋势不能当真实值。

## 修复 SQL 交付（2026-11-30 16:20，T153，用户要求按规范一次性跑完）

用户质问「是否真的遵守规范」——按 dashboard.md 补齐强制项：
- **写仓前只读复检（强制）已做**：表 1232 行/12 天连续、grain 唯一（1232=1232）、update_time 2 个批次、抽日 11-18=113,189/28.6% 与 11-29=66,390/36.6%、TASK Started + definition 含写入（但判定是旧口径）。
- **单文件一次跑完**：`sql/reports/imm_newuser_activation_by_env_day_fix_20261130.sql`，§0 SUSPEND → §1 TRUNCATE → §2 全量回填 11-18~29 → §3 CREATE OR REPLACE TASK + RESUME → §4 验收 SELECT。TRUNCATE+INSERT 幂等（非 DELETE+INSERT）；TASK 6 段 cron；§3 definition 同步修复口径。
- **修复内容**：`is_oldkernel` / `is_unkkernel` 加限定 `browser_name IN ('Chrome','Microsoft Edge','Chromium')`；Opera 虽 Chromium 系但实测 921 台/87% 是真用户，不纳入 154 判定；非 Chromium 浏览器不再套内核阈值。
- **§2 SELECT 体只读实跑验证**：分桶与预期逐格一致——旧内核 441,259/17.5%、正常端 376,919/62.0%、Electron 269,815/16.5%、chrome_zip 7,533/34.9%、dev 3,389/2.8%、内核未知 17/88.2%；Safari 正常端 20,658/50.2%（不再是 0）；grain 行数 1,225、12 天连续。
- **验收基准写在 §4 末尾**（行数 1,225，勿用 1,098,932 那个 new_install 合计）；用户跑完按 A~F 逐条核对。
- 本仓只读，未连库执行任何 DDL/DML；修复 SQL 由用户执行。

### 用户跑完后连库复核（2026-11-30 16:22）：验收 A~F 逐格命中，全通过
- **A 结构**：1,225 行 / 12 天（11-18~29）/ grain 唯一（1225=1225、dup=0）。
- **B 分桶**：旧内核 441,259/17.5%、正常端 376,919/62.0%、Electron 269,815/16.5%、chrome_zip 7,533/34.9%、dev 3,389/2.8%、内核未知 17/88.2% —— 与 §2 预跑逐格一致。
- **C Safari（决定性）**：正常端 20,658/10,376/**50.2%**（修复前 0 行），另 dev 167、旧内核 42、chrome_zip 19。
- **D 正常端分浏览器**：Chrome 147,143/64.8%、Edge 79,494/69.4%、UC 48,872/47.2%、Miui 26,660/55.2%、Safari 20,658/50.2%、ImtiOS_oversea 14,926/76.8%、ImtFxAndroid_google 12,421/69.1%、Firefox 8,727/40.5%、ImtiOS_mainland 3,690/99.5%、ImtFxAndroid_official 3,398/74.1%。注：ImtiOS_mainland 3,690 台当天激活 3,672（99.5%）属异常高，未深究，仅提示。
- **E TASK**：state=Started、owner=account_admin、warehouse=write、schedule=`CRON 0 0 17 * * * TIMEZONE UTC`、next=2026-11-30 17:00:00。
- **F definition**：含 `IN ('Chrome', 'Microsoft Edge', 'Chromium')` 限定，长度 2572。
- **G 全量合计**：1,098,932 新装 / 357,989 激活 / 32.6%；update_time 单批次（2026-11-30 08:21:31）——证明 TRUNCATE 后一次性灌入，无叠加。
- 结论：修复生效，Safari 正常端不再为 0，看板筛 `env_bucket='正常端'` 即可读真实激活率；本仓仅只读复核，未写库。

### 挂板答疑：Electron 图卡筛正常端 = 0 行（设计使然，非 bug）
- 用户把 Electron 图卡 Filter 设 `env_bucket='正常端'` + `browser_name='Electron'` ⇒ 0 行。
- 连库确认：Electron 全部 269,815 台只落在「Electron封装」一个桶，正常端 0 行。这是分桶规则设计——Electron 封装环境本身就是 AI 第①类垃圾新装（固化 1.18.7 + 内核 21.3.3、每次开容器新 device_id、激活率 16.5%），单独成桶、永不进正常端。与 Safari 误判 bug 性质不同，不需修 ETL。
- 正常端覆盖 33 个浏览器：Chrome/Electron 之外的 Edge/UC/Miui/Safari/ImtiOS_oversea/ImtFxAndroid_google/Firefox/Opera 等均有正常端行；只有 Electron 为 0。
- **处理**：要「真实激活率」看板就删掉 Electron 图卡（它本就不属于真实用户）；要解释垃圾占比就把 Filter 改成 `env_bucket='Electron封装'`、16.5% 只能标「集成环境激活率」，不可当真实激活率对外报。
- 警示：截图里 Metrics 第三个是「激活率」——若拖的是 `activation_rate` 列仍会 SUM 出 5K 坑，必须改用计算指标 `SUM(translated_new_user)/SUM(new_user)`。

### 用户对比新旧看板：「清洗后 Safari 激活率反而降了」核查（2026-11-30 16:30）
- **现象**：原看板 Safari 11-19~29 激活率 65~86%（11-29=84.2%），新看板同日 46~59%（11-29=58.8%）。Chrome/Edge 反而升高（Chrome 36.8%→66.9%、Edge 59.9%→68.9%）。
- **根因1（决定性）：两个看板的"激活率"不是同一个指标**。
  - 原看板 = `SUM(IF(event_name='translate_page', new_device_count,0)) / SUM(IF(event_name='init_page_daily', new_device_count,0))`——分子分母是**两拨独立设备**：分子是当天"首次翻译"的设备（不要求是当天新装），分母是当天"首次 init"的设备。两集合不要求同一 device_id，**故可 >100%**：原表 11-29 `ImtiOS_oversea 101.4%`、`ImtFxAndroid_google 127.5%`、`ImtiOS_mainland 103.2%` 即为铁证——激活比新装还多，业务上不构成激活率。
  - 新看板 = 同一 device_id 当天新装 + 当天翻译才计激活（LEFT JOIN 同 device_id），是真·同日激活率。
- **根因2：新表漏剔 `official_userscript`（AI 第⑤类集成）**。原表 TASK RuleA 剔 `install_from='official_userscript' AND (iOS Safari OR macOS Maxthon)`；新表 ETL 只剔 Electron/旧内核/chrome_zip/dev，**未剔 userscript**。11-29 Safari：明细全量新装 1,489，剔 userscript 后 1,121（≈原表 1,127），新表正常端 1,474（≈全量）⇒ 多算 368 台低激活 userscript，压低新板 Safari。
- **真值**：剔 userscript 后 Safari 同设备激活 = 825/1,121 = **73.6%**。即 84% 虚高、58.8% 偏低、73.6% 才是剔除集成后的真实激活率。
- **逐日对比**（原板→新板正常端）：11-19 83.1%→49.7%、11-23 69.5%→46.4%、11-29 84.2%→58.8%。
- **待用户定**：是否把 `official_userscript`（iOS Safari / macOS Maxthon）加进新表剔除规则并重灌 11-18~29（写仓，用户自跑）。修后 Safari 应回升到约 73%，口径与原表 RuleA 对齐。

### userscript 修复 SQL 交付（2026-11-30 16:37，用户要求继续出修复）
- `sql/reports/imm_newuser_activation_by_env_day_fix_userscript_20261130.sql`：单文件 §0 SUSPEND → §1 TRUNCATE → §2 回填 → §3 CREATE OR REPLACE TASK + RESUME → §4 验收。
- **写仓前只读复检（强制）已做**：表 1,225 行/12 天、单批次 update_time、分桶现状、TASK Started+cron 同刻；userscript 按 init 事件标记 7,071 vs 按设备-天标记 7,389（差 318）⇒ **必须用设备-天判定**（对齐原表 RuleA）。
- **修复**：新增 `us_day` CTE（设备-天 + `install_from='official_userscript'` + iOS Safari / macOS Maxthon），`env_bucket` 新增最高优先级「userscript集成」桶，§3 definition 同步。
- **§2 SELECT 体只读实跑，验收基准逐格命中**：① 结构 1,316 行/12 天/合计 1,098,932 新装 357,989 激活；② 分桶正常端 369,534/63.1%、旧内核 441,255/17.5%、Electron 269,815/16.5%、chrome_zip 7,533/34.9%、userscript 7,389/7.8%、dev 3,389/2.8%、内核未知 17/88.2%；③ Safari 正常端 14,257/10,137/**71.1%**（修前 58.8%）、userscript 6,401/3.7%；④ 11-29 正常端 26,494/64.1%、Safari 11-29 正常端 1,111/843/75.9%。
- 本仓只读，未连库执行任何 DDL/DML；补丁由用户自己跑。跑完按 §4 A~F 核对。

### 用户跑完 userscript 修复后连库复核（2026-11-30 16:52）：§4 A~F 全通过
- **A 结构**：1,316 行 / 12 天（11-18~29）/ 合计 1,098,932 新装 357,989 激活 / 单批次 update_time=11-30 08:50:27（TRUNCATE 后一次灌入，无叠加）；grain 唯一 1316=1316、dup=0。
- **B 分桶**：正常端 369,534/63.1%、旧内核 441,255/17.5%、Electron 269,815/16.5%、chrome_zip 7,533/34.9%、userscript集成 7,389/7.8%、dev 3,389/2.8%、内核未知 17/88.2% —— 与 §2 预跑逐格一致。
- **C Safari（决定性）**：正常端 14,257/10,137/**71.1%**（修复前 58.8%）、userscript集成 6,401/3.7%、dev 167、旧内核 42、chrome_zip 19。
- **D/D2 11-29**：正常端 26,494/64.1%、userscript 418/11.5%；其中 Chrome 9,892/66.9%、Edge 5,520/68.9%、Safari 1,111/843/**75.9%**。
- **E TASK**：Started / account_admin / write / `CRON 0 0 17 * * * TIMEZONE UTC` / next 11-30 17:00。
- **F definition**：含 official_userscript、userscript集成桶、Chromium 限定、macOS Maxthon，长度 3188。
- 结论：补漏生效，Safari 从 58.8% 回到真实 71.1%，userscript 独立成桶不再污染正常端；看板筛 `env_bucket='正常端'` 即可读真实激活率，图卡不用改。本仓仅只读复核，未写库。

### 数据集加 dau 日活列（2026-11-30 16:55，用户要求）
- `sql/reports/dashboard_newuser_activation_dataset_20261130.sql` 加一列 `dau`，只加这一列、其它列不动。
- **口径**：dau = 原表 `imm_event_device_count_by_utf8_day` 的 `translate_page` `device_count`（当天翻译去重设备），**全量口径**（含老用户/集成，不随 env_bucket/version_group 变），LEFT JOIN 按 dates×browser，用 `MAX(dau)` 聚合避免同日同浏览器 5 个版本组行 ×5 重复。
- **看板警示**：① 汇总 dau 必须 `MAX(dau)`，禁 `SUM(dau)`；② 筛 `env_bucket='正常端'` 时 dau 仍是全量日活（日活无法按新装环境桶拆，老设备无新装环境判定），两种口径不要混读。已写进 SQL 注释。
- **实跑验证**：8 列 / 1,316 行；11-29 Safari 正常端 5 个版本组行 dau 同值 25,192（不重复）；dau=0 的 30 行全是 Maxthon/SearchCraft userscript 集成（原表 RuleA 已剔，日活本来 0，填 0 正确）。

### dau 被 SUM ×5 事故修复（2026-11-30 17:10，用户截图「日活明显不对」）
- **现象**：用户看板 Chrome 11-29 日活显示 1.48M，真值 295,238。
- **根因**：上版靠 `MAX(dau)` + 注释警告用户手动配 MAX，但 Superset 图表层默认对数值列做 SUM。11-29 Chrome 正常端有 5 个版本组行各 295,238，SUM=1,476,190≈1.48M；不筛桶时 16 行 SUM=4,723,808。靠人工配聚合不可靠。
- **根治**：数据集 SQL 改为两层 CTE（`base` 算指标 → `picked` 用 `ROW_NUMBER() OVER (PARTITION BY event_datetime,browser_name ORDER BY 正常端优先,1.35.x优先,version_group)`），最终 `CASE WHEN rn=1 THEN dau_all ELSE 0 END AS dau`——每个「日×浏览器」只在一行承载全量日活，其余置 0。
- **效果**：图卡 SUM(dau) 与 MAX(dau) 结果一致且等于真值。实跑验证：11-29 Chrome 正常端 295,238、11-28 323,810、11-19 463,485，均与源表对照逐格一致；筛/不筛桶都正确；行数 1,316 不变、8 列不变。
- **纪律**：全量口径指标硬铺到多维细粒度表必然被 SUM 重复，交付时必须在 SQL 层去重，不能只靠注释让用户手动配 MAX。

### 历史数据能否回填的核查（2026-11-30 17:16，用户问「18号前的数据呢」）
- **覆盖现状**：新表只有 11-18~29（12 天）；原表 `imm_event_device_count_by_utf8_day` 有 802 天（2024-09-18~2026-11-29）。
- **结论：不能把回填窗口直接改早就扩历史**。分桶规则两个阈值都有时间性：
  - 内核≤154：11-18 Chrome 新装内核 78% ≤154、最高 160；10-01 内核 100% ≤154、最高 157；09-15 内核 100% ≤154、最高 155。固化 154 阈值回填会把 9~10 月正常用户全判「旧内核垃圾」，正常端变 0。
  - 版本 1.35.x：11-18 是主力（24,527）；10-15 主力是 1.33.x（26,032）、1.35.x 不存在；09-15 主力 1.33.x（22,144）。版本组维度也随时间漂移。
- **可选路径（待用户拍板）**：① 保持 11-18 起，看板明确标注起始日（最安全）；② 动态阈值重算历史——内核阈值按当天新装内核水位滚动（如当日 >=158 占比<1% 时判该阈值不适用），版本组按当期主力版本重标，需要新口径+重新抽样验证；③ 用原表全历史做「全端激活率」趋势（含垃圾，仅趋势参考，不声称真实激活率）。
- 本轮只做只读核查，未写库、未改 SQL。

### 内核阈值时间衰减：集成是否已漏进正常端（2026-11-30 17:21，用户追问）
- **用户问**：集成产品内核升级超过 154 后是否会被算进正常端？**答：是，而且已经漏了。**
- **实测（11-18~29，Chrome/Edge/Chromium）**：内核>154 判正常端的批次里，存在明显集成特征的低激活批次——
  - `155/dev` 1,214 台激活 1.9%、`156/dev` 1,981 台 3.2%、`156/chrome_zip` 1,557 台 27%、`158/chrome_zip` 2,849 台 36.4%；
  - `158/chrome_store + 1.23.9` 1,342 台激活 **0.5%**、`155/chrome_store + 1.29.1` 629 台 0.3%、`156/chrome_store + 1.34.4` 2,518 台 18%、`157/chrome_store + 1.34.4` 2,264 台 20%；
  - 说明集成方已在把内核升到 155~158、甚至顶着 chrome_store 渠道标签，绕过内核≤154 这道筛子。
- **另一头**：内核≤154 桶里混有正常用户（`144` 24,114 台激活 45.1%、`154` 14,910 台 39.7%），绝对阈值既漏垃圾又误杀正常。
- **结论**：固定内核号判集成是**一次性快照**，会随时间两头失效。要长期准，得靠①版本/渠道/内核组合判异（ch_zip/dev/超旧版本/低激活批次），或②定期重标定内核阈值与版本清单。本轮只核查，未改口径。

### 耐时间衰减方案验证（2026-11-30 17:29，用户要求"字段不改/看板不重配"）
- **约束**：只改 ETL 分桶判定，输出表字段/桶名/粒度不变 ⇒ 数据集 SQL 与图卡零改动。
- **实测动态阈值（quantile_disc 可用，注意聚合函数形式）**：
  - 内核动态 P90-N：11-18 P90=157、09-15 P90=152 确实随时间滚动；但 N=5 只救回误杀 17,898 台(38.3%)、**抓不到任何内核升级漏网集成**（那些在155~158，高于 P90-N）。⇒ 内核动态阈值单向有效，不够。
  - **版本动态水位有效**：按天取商店渠道插件版本 `vmaj*100+vmin` 的 P90（1.35→135，随版本发布自动滚动），版本落后 P90-4 判旧。抓到固定154漏网的 22,404 台（激活率25.2%）——就是内核升到158但版本固化1.23/1.29的集成。
  - **组合判据**（内核≤154 OR 版本<当期P90-4）12天结果：正常端 353,326/64.8%、Chrome 68.1%/Edge 72.0%，与现行63.1%同水位、分浏览器合理；`us+Electron+旧内核+zip+dev` 各桶仍在。
- **重要边界**：此方案**不能同时解决历史回填**。09-15/10-01 正常 Chrome 内核最高才155/157，内核≤154 占100%，任何含"内核≤154判旧"的口径都会把当时正常用户全判垃圾（正常端0%）。扩历史必须单独用动态内核水位（且要接受旧数据无"干净版"），与本次"防未来衰减"是两件事。
- **状态**：本轮只验证口径，未写库、未改 SQL、未动看板；等用户确认是否按组合判据出写仓补丁。

### 抗衰减补丁交付（2026-11-30 17:40，用户确认「历史算了，只出防衰减」）
- 定稿：`sql/reports/imm_newuser_activation_by_env_day_fix_decay_20261130.sql`，单文件 §0 SUSPEND → §1 TRUNCATE → §2 全量回填11-18~29 → §3 CREATE OR REPLACE TASK+RESUME → §4 验收 A/A2/B~G。
- **只改 is_oldkernel 判定**：旧内核桶 = 内核≤154 OR 版本码 < 当天商店渠道版本码 P90-4；新增 ver_wl CTE 按天算水位、day_new 加 vcode/inst 字段。输出表字段/桶名/粒度一个不动 ⇒ 数据集 SQL 与图卡零改动。
- **写仓前复检**：表 1316行/12天/grain dup=0/单批次、TASK Started+definition 含旧口径≤154且无 quantile_disc。
- **验收基准（§2 SELECT 体只读实跑逐格命中）**：n_rows=1228、总新装1,098,932/激活357,989；分桶 旧内核463,598/17.8%、正常端352,862/**64.7%**、Electron269,815/16.5%、userscript7,389/7.8%、zip5,076/34.9%、dev175/4.6%、内核未知17/88.2%；正常端 Chrome68.1%/Edge72.0%/Safari71.2%；11-29 正常端25,518/65.4%。
- 用户执行后须连库把 §4 A~G 真跑一遍核对（不靠反馈）。本仓只读未代跑。

### 抗衰减补丁执行后连库复核（2026-12-07）
- 用户跑完补丁后连库真跑 §4 A~G，**56 项逐格命中、0 失败**：A 窗口(11-18~29)1228行/12天/1,098,932新装/357,989激活/单批次；A2 grain dup=0；B 七桶 ni/rate 全中（正常端352,862/64.7%、旧内核463,598/17.8%）；C Safari 正常端14,299/10,177/71.2%、userscript 6,401/3.7%；D Chrome68.1%/Edge72.0%/UC47.2%/Miui55.2%/Safari71.2%；E 11-29 五桶全中；F TASK Started/account_admin/write/CRON 0 0 17 UTC/next 12-07 17:00；G definition 含 vcode、quantile_disc、v90-4、official_userscript、chrome_zip。
- **TASK 持续运行确认**：全表已覆盖到 12-06（1,833行/18天/7批次），11-30 起每天自动续数；新增日的正常端激活率 62.1%~67.1% 稳定，无衰减突跳。
- **发现缺口**：11-30 整日缺失（新表 11-29 直接跳到 12-01），明细表北京日 11-30 有 99,454 行 init 新装、数据齐全。根因：补丁 §2 只回填到 11-29，§3 重建 TASK 首次处理 12-01，11-30 卡在调度缝里。
- **补数 SQL**：`sql/reports/imm_newuser_activation_by_env_day_fill_1130_20261207.sql`，单日 REPLACE INTO 幂等补 11-30（口径与抗衰减补丁 §2 完全相同），不碰其它日期、不动 TASK。§1 SELECT 体只读实跑 26 项逐格命中：100行/87,517新装/30,575激活/34.9%；正常端28,196/**68.7%**、旧内核37,790/19.5%、Electron20,874/17.3%、userscript422/9.5%；正常端 Chrome 75.1%/Edge 73.6%/Safari 66.9%。用户尚未执行补数；本仓只读未代跑。

## 交付说明（SQL 文件索引）

- `sql/reports/imm_newuser_activation_by_env_day_etl.sql`：Part 0 新表 DDL / Part 1 回填 11-18~24 / Part 2 新 TASK + RESUME（用户已跑，11-25~29 缺口由数据集文件原 Part X 补齐）。
- `sql/reports/dashboard_newuser_activation_dataset_20261130.sql`：终版单条 SELECT，挂板用（全历史、7 列、无业务事件列）。
- 全程本仓只写 SQL 文件，未连库执行任何 DDL/DML；挂板由用户自行在 Superset 操作。
