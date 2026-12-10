# imm_daily_mmr_by_language 未归因桶下降核查与生成任务盘点

- **需求编号**: T131
- **规范大类**: anomaly
- **状态**: 进行中
- **日期**: 2026-11-20
- **定稿 SQL**: `sql/reports/anomaly_mmr_unattributed_drop_20261120.sql`

## 初始需求

1. 查看 `immdata.imm_daily_mmr_by_language` 的自动任务是怎么生成的（生成逻辑、调度、上游依赖）。
2. 排查「未归因」桶（`native_language` 为空 / `unknown`）下降：11/16 18.5 万占 5.7%，10/05 24.1 万，六周 −23.5%（−5.7 万）；同期总量 −2.7%（−8.9 万），该桶占总跌幅六成多。用户判断「不像业务问题」：其他语言桶未见对应上涨（繁中 +0.3 万、日韩 +0.6 万、其他 +1.2 万），跳降最陡 10/05→10/12（24.1→21.3 万）。

## 口径

| 项 | 定义 |
|----|------|
| 时间窗 | 2026-10-05 ~ 2026-11-16（逐日快照）；重点断点 10/05→10/12，及 10/10→10/11 单日跳降 |
| 主体 | 表内每行 = `stat_dt` × `native_language` 桶；**不**按设备/账号去重 |
| 未归因桶 | `native_language IS NULL OR trim(native_language)='' OR lower(native_language)='unknown'`（实测全表仅 `'unknown'` 一种，无 NULL/空串） |
| 指标 | `daily_mmr`（已乘 1.09211 系数）为主，`raw_mmr` 交叉校验；`order_cnt`/`user_cnt` 判订单数 vs 单均价 |
| 快照语义 | 任务每天 `DELETE ... WHERE stat_dt=TODAY()` + `INSERT TODAY()`；**历史日期格子不会被回刷**，各日是当时运行时的上游快照 |
| 权威来源 | `system.tasks` 中 `task_daily_mmr_by_language` 的 definition（实际执行 SQL） |

## 生成任务（已查实）

| 项 | 内容 |
|----|------|
| 主任务 | `task_daily_mmr_by_language`（id=513，owner=account_admin，Started，建于 2026-07-02 05:01 UTC） |
| 调度 | `CRON 0 0 2 * * * TIMEZONE UTC` = 每天 UTC 02:00（北京 10:00）；最近一次 2026-11-20 02:00:05 成功 |
| 写入方式 | `DELETE FROM ... WHERE stat_dt = TODAY(); INSERT INTO ... SELECT TODAY()` — **只重写当天分区，历史 stat_dt 的格子不再变动**（所以 10/05 与 11/16 是两次独立快照，不是同一批数据被改写） |
| 订单源 | `immdata.imt_subscriptiongoodsorder`：`amountpaid>0 AND orderstatus='finished' AND createtime<TODAY() AND createtime+subscriptionday>=TODAY()`（当日仍有效的付费订单），× `exchangerates` 折 CNY |
| 月化 | 按 subscriptiontype 摊月（yearly/family/max_yearly/onetime* → ÷12；two_yearly ÷24；monthly → 原值），`ELSE NULL` 被剔除；`daily_mmr = SUM(mmr)×1.09211`，`raw_mmr = SUM(mmr)` |
| 母语归因 | `imt_deviceinfo d INNER JOIN imm_device_native_language n ON d.deviceid=n.device_id`（d.userid 非空）→ 按 userid 分组，取 `SUM(n.cnt)` 最大、`MAX(update_time)` 最新的 native_language；订单 LEFT JOIN 该映射，`COALESCE(native_language,'unknown')` ⇒ **unknown = 账号在设备-母语映射里完全匹配不到** |
| 辅助任务 | `task_daily_mmr`（总量表 `imm_daily_mmr`，同样口径不带语言）；`update_imm_device_native_language`（每日 UTC 22:00，从 user_behaviour 的 target/interface language 更新映射）、`_fallback`（23:00，从 regional_test 补）、`_without_fb`（10-20 新建，22:30 UTC，只写另一张表 `_without_fb`，**不参与本任务**） |
| 关键事实 | 母语表 7,840 万行、261 种语言，`native_language` 本身**没有 unknown 值**（NULL 仅 1 行）⇒ unknown 桶纯粹由 JOIN 不匹配产生，不是上游写入的字面量 |

## 结论（逐条回答）

**1）四个数字全部复现。** 10/05 未归因 241,241.05（占总量 7.20%）、11/16 184,674.13（占 5.66%）；六周 −56,567（−23.5%）；总量 3,350,810→3,261,465，−89,345（−2.7%）；未归因占总跌幅 **63.3%**（六成多成立）。系数恒为 1.09211，分语言合计与总量表逐分一致。

**2）用户对"不是重新归因"的直觉方向对，但理由和落点都偏了。** 全桶 delta 显示：同期 **zh-CN 也跌 5.26 万**（2,149,698→2,097,102），与 unknown 的 5.66 万几乎等量；其他桶合计只涨约 1.9 万（繁中 +0.27 万、日 +0.30 万、韩 +0.26 万、法/德/意/泰等小额）。所以真相不是"unknown 流向少数几个语言"，而是 **总量在跌，且跌幅集中在最大的两个桶（zh-CN 与 unknown），其余桶的增长只是抵消了一部分**。用户举证的"其他桶没涨"成立，但不能由此推出"口径/上游数据变了"——它同样符合"存量订阅在净流失"。

**3）归因口径变化不是主因（时间旅行实测）。** 把 10/05 当天有效的 54,434 单，分别用 10/05 与 11/16 两个时点的母语映射重跑同一套 JOIN：unknown 从 **2,945 → 2,839**，仅 106 单（约 27%）。也就是说，即便把上游映射的变化全部算上，也只能解释 unknown 跌幅的一小部分；**主因是这批账号的有效付费订单本身在到期/流失**（unknown 订单 2,927→2,536，用户 2,708→2,501），不是被重新贴了语言标签。

**4）"跳降最陡 10/05→10/12"其实另有真凶：10/10 订单表缺一次同步快照提交（提交节拍断一拍，非数据丢失）。** 逐日数据里 10/10→10/11 是**全桶同步挖坑**（总量 3,338,641→3,285,766，−5.3 万；订单 53,878→53,300，−578 单；繁中 −2.37 万、unknown −1.66 万），10/12 又几乎完全回填（+46,979 / +575 单）。无语言维度的总量表 `imm_daily_mmr` 出现同样形态，证明这发生在订单集而非归因层。`fuse_snapshot` 显示订单表 **10/09 19:01 之后直接跳到 10/11 19:01，缺 10/10 的快照**；时间旅行重算两时点有效订单集 53,847 → 54,434。这是**上游日更水位/同步缺日造成的单日凹陷，不是业务问题、也不是归因口径变更**。用户感知的 10/05→10/12 陡降，端点 10/12 恰在回填后，反而掩盖了中间这天的机械性坑。

**"10/10 没同步"的精确含义（11-20 复核重跑 `fuse_snapshot`，时间戳 UTC）：** 不是那天的订单数据丢了，而是订单表每天北京时间凌晨 03:01（UTC 19:01）的日更提交，唯独 10/10 这一次**没有留下快照**：

| 快照时刻（UTC） | 表总行数 |
|---|---|
| 10/06 19:00:55 / 19:00:58 | 880,731（当天两次） |
| 10/07 19:01:00 | 881,834 |
| 10/08 19:00:58 | 883,011 |
| 10/09 19:01:01 | 884,147 |
| **10/10 —— 无快照** | — |
| 10/11 19:01:03 | 886,609（一次补 +2,462，≈ 两天的量） |
| 10/12 19:01:03 | 887,822 |

行数看 10/11 那次直接 +2,462（≈ 平日日增的两倍），说明 10/10 的数据大概率**在 10/11 那次提交里补上了，没有永久丢失**，只是提交节拍断了一拍。后果是：MMR 任务在 UTC 02:00 跑、读的是"当时表的最新快照"，10/11 02:00 那次任务往前够到的就是 10/09 的水位（少一天新订单），10/12 02:00 任务则读到了补齐后的水位 ⇒ 单日凹陷 + 次日回填。

⚠️ 局限：快照缺失是实测；"日更同步任务"的具体调度名/失败原因在库内查不到（属对方同步链路），"日更 03:01" 是从快照时刻规律的推断（P043）。能证实的只是"10/10 无快照、10/11 补回两天量、MMR 同步凹陷回填"。

### unknown 桶成因拆解（11-20 追加，定稿 SQL Q_A/Q_B/Q_F）

问题：这批 unknown 账号是"设备语言没采到（可补）"还是"根本没有设备记录（结构性缺口）"？按任务原文 `user_lang = imt_deviceinfo d INNER JOIN imm_device_native_language n ON d.deviceid=n.device_id WHERE d.userid IS NOT NULL`，复刻 11/16 01:59 UTC 时点，对每个 unknown 订单的 userid 查设备表与映射表：

| 成因 | 用户数 | 订单数 | daily_mmr（CNY） | 占 unknown 金额 | 性质 |
|------|-------|-------|------------------|----------------|------|
| B 无设备记录（设备表按 userid 查无 deviceid） | 2,178 | 2,204 | 160,941.67 | **87.1%** | 结构性缺口，补不了 |
| C 有设备但语言表无映射（deviceid 存在、无 native_language 行） | 323 | 332 | 23,732.46 | **12.9%** | 可补（上游采集问题） |
| **合计** | 2,501 | 2,536 | 184,674.13 | 100% | = 表内 11/16 unknown 值，一分不差 ✅ |

- A 订单 userid 为空 = 0；D 有设备有映射仍 unknown = 0（任务 COALESCE 语义下这两类实测不存在）。
- 字段类型已核：order.userid / device.userid 均 BIGINT，device.deviceid / lang.device_id 均 VARCHAR，JOIN 无隐式类型坑。P019 抽样：抽 7 个 userid 直接回查设备表，能在设备表查到记录的 4 个（4506900/4882947/1478922/79295）在明细里全为 C 类，查不到记录的 3 个（4261206/4554843/4619832）全为 B 类，分类判定与原始表一致。✅
- **"可补"的边界**：母语映射任务 `update_imm_device_native_language` 每天 REPLACE，只从 `user_behaviour` 上一个北京日有行为的设备取 `target_language`/`interface_language`，语言为空则不写。C 类设备有设备记录却没进映射表，说明这些设备在上游行为数据里没有可识别的语言信号——要补的前提是它们后续产生带语言的行为，**不是重跑一次映射就能补出历史语言**（具体单个设备为何未采集未逐个查，属推断）。

### 母语表更新机制（11-20 追加，from `system.tasks` definition 原文 + 调度）

用户问："设备表（`imt_deviceinfo`）更新上来后，母语表（`imm_device_native_language`）会不会自动补信息？" —— **不会。两者是独立链路，设备表更新不触发母语表补录。**

| 任务 | 调度（UTC） | 状态 | 驱动源（FROM 里的主表） | 设备表 `imt_deviceinfo` 的角色 |
|------|------------|------|------------------------|------------------------------|
| `update_imm_device_native_language`（主表） | 每天 22:00（北京次日06:00） | Started，7/10 建 | `user_behaviour` 上一个北京日有行为的设备（`SELECT DISTINCT device_id ... created_ts>=昨日00:00 AND <今日00:00`）；语言取 `imm_user_target_lan_stats.target_language` 或 `user_behaviour.interface_language`，两者皆空则 `WHERE` 剔除 | 仅第 3 个 `LEFT JOIN ... di ON x1.device_id=di.deviceid` 被动读取，用来补 `userid`/配合补 `install_day`；**不是驱动源、不是触发器** |
| `update_imm_device_native_language_fallback` | 每天 23:00（北京次日07:00） | Started，7/10 建 | `imt_device_regional_test`（created_ts 在 [北京日前32h, 前8h)，且母语表尚无该 device_id） | 不读设备表 |
| `update_imm_device_native_language_without_fb` | 每天 22:30（北京次日06:30） | Started，10/20 建 | `user_behaviour` 中 `event_name='translate_page'` 的昨日设备 | 不读设备表；**只写另一张表 `_without_fb`，不参与主表** |

关键结论：
1. "每天更新"属实——主任务每天 UTC 22:00 自动跑（REPLACE INTO ... ON device_id）。但**每天跑 ≠ 设备表上来就补语言**：补录候选集完全由"昨日有行为的设备"决定，与设备表的新增/更新无关。
2. `imt_deviceinfo` 在这条链路里只是字段供给方（补 userid、install_day），它的同步节奏不影响母语表多一行或少一行。设备表今天新同步一批 deviceid，若这批设备昨日没有产生带语言的 user_behaviour 行为，母语表不会为它们建行。
3. `REPLACE` 只影响当次 SELECT 出的 device_id；昨日没行为的老设备不会被删（母语表是累积的），但也不会被主动扫描去补语言。
4. 这解释了 C 类（有设备无语言映射）的成因：设备存在于设备表，但没有产生带语言的昨日行为（或语言字段为空被 WHERE 过滤），所以"每天更新"的任务也补不到它。机制层面由 definition 原文证实；单个设备具体行为明细未逐个查。

### C 类成因深挖（11-20 追加，用户质疑"付费用户不该没翻译行为"）

用户质疑：按任务逻辑有设备的应该被补回，除非没翻译行为；但付费用户没翻译行为更难理解。实测（11/16 时点，C 类 323 用户 / 406 设备）——**用户的质疑成立，这批不是"没翻译"，而是设备 ID 两套体系对不上导致补不回来**：

| 证据 | 实测结果 |
|------|---------|
| C 类设备在设备表的 `interfacelang` | **397/406 台有值**（zh-CN/en/zh-TW/ja...），语言信息其实在设备表里，但母语任务**完全不读这个字段**，只从行为表事件取 |
| C 类设备 × 行为表 `device_id` 直接 JOIN（近30天） | 406 台里仅 3 台命中，且这 3 台（16位ID、APP 端）`interface_language`/`target_language` 全空，事件都是 `webview_visit`/`app_active`/`billing_subscribe_success` 等**无翻译行为** |
| C 类用户购买时间 | 2026-10/11 新付费 147 单（11月 66 单）⇒ 不可能是"流失老用户没行为" |
| 行为表 `device_id` 反查设备表 | 200 个翻译设备样本 90 个（45%）能命中 ⇒ 两套 ID **部分同源**，不是完全无关 |
| 登录路径 `ex_int_arg1` | 321 用户里仅 24 个有行为记录（5548 事件、2598 带语言）⇒ 多数付费用户行为是未登录态 |
| **决定性证据**：同用户多设备 ID | 用户 169237：行为里 `46f974fb-...`（UUID，371事件/0语言）+ `1a466abc...`（64位哈希，16事件/16语言）；用户 6258233：`8bd6030890af014b`（16位，188/0）+ `266ab3d9...`（64位，641/641）。**有翻译语言的是一套 ID（64位哈希/插件设备），设备表登记的 `deviceid` 是另一套（UUID/16位 APP 会话设备），两者对不上** |

**根因**：`imt_deviceinfo.deviceid` 混入了多套设备标识体系（64位插件哈希 / 32位 / UUID / 16位 APP 会话 ID）。MMR 任务和母语更新任务都按 `deviceid = device_id` 精确 JOIN，而 C 类账号在设备表里登记的是"无翻译行为的那套 ID"（APP/会话级），其翻译行为挂在另一套插件 ID 上 ⇒ 母语表永远匹配不到 ⇒ 落成 unknown。

**与 B 类的区别**：B 类（87%，无设备记录）是账号从没在设备上绑定，结构性缺口；C 类（13%）是**设备 ID 映射错配**——用户有翻译行为、有付费、设备表有语言字段（`interfacelang`），只是三者的 ID 键对不上。C 类并非"采集遗漏后补一补就行"，而是需要改归因链路：要么母语表直接用设备表 `interfacelang` 兜底，要么建立"APP会话ID ↔ 插件ID"的映射，否则单靠现在每天 REPLACE 的任务永远补不回。⚠️ 以上"ID 套系错配"结论由同用户多 ID 的语言/事件对照实测支撑；"设备表 interfacelang 可作兜底源"是方案建议，未验证其与用户实际母语的吻合度。
- 结论：unknown 桶主体（87%）是**结构性缺口**（订单账号从未在设备上绑定/上报，无法归因到任何语言），只有约 13% 属于上游语言采集遗漏、理论可补。

**5）最终判断。** "口径或上游数据变了"——只在一处成立（10/10 订单表同步缺日导致 10/11 单日凹陷）；**六周的持续下降主体是存量订阅的自然到期净流失**，其中 zh-CN 与 unknown 两个大桶承担了主要跌幅，属于真实的 MRR 结构变化，而非数据/归因故障。建议：给 `imt_subscriptiongoodsorder` 的日加一条同步缺失告警（10/10 无快照这类），避免下次再把单日水位坑读成业务信号。

## 需求覆盖对照

| 条目 | 落点 | 状态 |
|------|------|------|
| 生成任务 / 调度 / 上游依赖 | 上表 + `system.tasks` definition | ✅ |
| 复现用户四个数字 | Q3 / Q9 | ✅ |
| 判断"重新归因" vs "上游变了" vs "真实流失" | Q4 / Q8 / Q6-Q7 三路证据 | ✅ |
| 抽样复核（P019） | 见下 | ✅ |

## 抽样复核（P019）

- 系数：`daily_mmr / raw_mmr` 在 10/05 = 1.092110000001、11/16 = 1.092109999996，绝对误差 <1e-6。✅
- 对账：10/05 / 11/16 分语言 `sum(daily_mmr)` 与总量表 `imm_daily_mmr` 差 1e-6（decimal 舍入），`sum(order_cnt)` 完全一致（53,884 / 53,231）。✅
- 桶定义：全表 `native_language IS NULL OR trim()=''` 计数 0，unknown 是唯一形态，用户"为空或 unknown"表述在本表等价。✅
- 时间旅行重跑 11/16 时点 unknown 订单 2,554（表内 2,536，差 18 单来自汇率 JOIN / mmr NOT NULL 过滤与快照锚点），量级吻合。✅
