# 直播助手「按平台」报表 unknown 来源核查

- **需求编号**: T137
- **规范大类**: anomaly
- **状态**: 进行中（待验收）
- **日期**: 2026-11-23
- **定稿 SQL**: `sql/reports/anomaly_live_assistant_platform_unknown_20261123.sql`
- **源码**: `H:/BabelPerception`（SSH clone，main @ 30356a3）

## 初始需求

用户给截图（「上周网页直播翻译小助手：字幕启动量与成功量（按平台）」）：
com 端 unknown 178 启动/70 成功、youtube 145/63、twitch 39/37、tiktok 32/9、kick 8/6，
合计 402/185（46.02%）。问 **unknown 是哪里来的？**
并提供桌面端源码仓库 `git@github.com:funstory-ai/BabelPerception.git` 让 clone 到 H 盘核对。

## 结论（先给答案）

**unknown = 客户端没有上报直播平台，报表侧对空值的兜底显示，不是某个直播平台，也不是客户端上报的字面量。**

- 库内 587 条字幕事件（178+145+39+32+8 启动 402 + 185 成功），`ex_char_arg1` 为 NULL 的正好
  **248 条**（启动 178 + 成功 70），与截图 unknown 两格**逐字一致**；
  `ex_char_arg1 ILIKE '%unknown%'` 与 `event_name ILIKE '%unknown%'` 均 **0 命中**。
- 桌面端源码 `analytics/model.rs` 的 `to_log()` 把平台写成
  `json!({"video_platform": platform})` 放进 `ex_char_arg1`；
  `PLATFORMS` 枚举只有 youtube/twitch/kick/tiktok/facebook/twitter_spaces，**没有 unknown**。
  ⇒ 有平台的行是 `{"video_platform":"youtube"}` 这样的 JSON 串；**没带平台的行该字段直接不写入（NULL）**，
  报表再把 NULL 归到 unknown 桶。
- ⚠️ **不是旧版本专属**：unknown 的 178 次启动中 **145 次是 0.1.9**（与有平台的行同版本），
  另有 0.1.7 31 次、0.1.6 2 次；说明是**同版本内部分事件没带 platform**，
  而非「某个老版本没实现该字段」。为什么同一版本部分事件缺 platform — 本仓碰不到
  `/collect` 服务端与插件侧运行时，属未证实（P043），需客户端确认上报条件。
- 报表窗口是 **UTC 自然日 11-16~11-22**（UTC `created_ts >= '2026-11-16 00:00:00'
  AND < '2026-11-23 00:00:00'`），不是北京日：北京日窗跑出 406/181（多 4 启动、少 4 成功），
  只有 UTC 窗逐格命中截图（P044：解释已交付格子必须用同一次查询同锚点）。

## 口径

| 项 | 定义 |
|----|------|
| 时间窗 | UTC `created_ts >= '2026-11-16 00:00:00' AND created_ts < '2026-11-23 00:00:00'`（截图「上周」＝UTC 日 11-16~11-22，实测逐格复现；原拟北京日窗已按证据修正）。不对 `created_ts` 套函数。 |
| 事件 | `live_assistant_subtitle_start`（启动）/ `live_assistant_subtitle_success`（成功）。 |
| 分母 / 分子 | 成功率 = 成功量 / 启动量，均为**事件行数**（截图口径）；尝试 ID `ex_char_arg9` 去重另作对照（youtube 145 events vs 142 attempts）。 |
| 主体 | 事件行；不按 device / userid 去重。 |
| 平台维度 | `ex_char_arg1` 为 NULL ⇒ unknown；否则 `get(try_cast(ex_char_arg1 AS VARIANT),'video_platform')::STRING`。 |
| 范围边界 | 只读 `immdata`；源码只读本地 clone，不改仓库、不提交。碰不到 `/collect` 服务端，不对「为什么部分事件缺字段」下断言（P043）。 |

## 需求覆盖对照

| 条目 | 落点 | 状态 |
|------|------|------|
| 定位 unknown 来源 | @Q1 平台分组 + @Q2 unknown 字面量 0 命中 + 源码 `to_log()` / `PLATFORMS` | ✅ |
| 复现截图 402/185 与五平台分布 | @Q1 五格逐字命中（含成功率） | ✅ |
| 判定是显式值/兜底/另一数据源 | @Q2 NULL 248 条 + 源码枚举无 unknown ⇒ 空值兜底，同库同源 | ✅ |
| 是否旧版本问题 | @Q3 unknown 中 0.1.9 占 145 条 ⇒ 非旧版本专属 | ✅ |
| P019 抽样 | 原始行抽样 + 事件/尝试对照 | ✅ |

## 抽样复核（正式交付）

P019 **通过**，证据：

1. **逐格复现**：UTC 窗 @Q1 得到 unknown 178/70、youtube 145/63、twitch 39/37、tiktok 32/9、
   kick 8/6，合计 402/185，与截图完全一致；尝试用北京日窗则 406/181 不匹配 ⇒ 锚点已校准。
2. **假值排除**：@Q2 全窗 587 条中 `ex_char_arg1`/`event_name` 含 `unknown` 均 0 命中，
   NULL 正好 248 = 178+70 ⇒ unknown 只能来自空值兜底，不是上报字面量。
3. **源码交叉验证**：`model.rs` 的 `PLATFORMS` 无 unknown；`to_log()` 仅在 `platform.is_some()`
   时写 `ex_char_arg1`，与「NULL＝未上报」自洽；`validate()` 对 plugin 事件要求
   `platform.is_some()`，但库内老数据是既有事实，不能用当前代码反推历史必然有值。
4. **原始行抽样**：6 条 NULL 行 `ex_char_arg9`/`trigger` 等结构与有平台行一致，仅 `ex_char_arg1` 缺失；
   有平台行抽样为 `{"video_platform":"twitch"}` / `youtube` 原样 JSON 串。
5. **口径边界**：报表是事件数口径（youtube 145 events vs 142 attempts），未误用尝试去重替换格子。
   异常列：无。抽样结果未另存文件。

## 源码核对明细

| 源码位置 | 内容 | 作用 |
|---|---|---|
| `crates/babel-live-desktop-core/src/analytics/model.rs:83-90` | `PLATFORMS = youtube/twitch/kick/tiktok/facebook/twitter_spaces` | 合法平台枚举，无 unknown |
| 同文件 `:297-306` | `json!({"video_platform": platform}).to_string()` → `ex_char_arg1`；`if let Some(value)` 才插入 | 平台落库位置；None 时不写该字段（NULL） |
| 同文件 `:137/145` | `ERROR_CODES` / `CLOSE_REASONS` 含 `unknown` | 是错误码/关闭原因枚举，与平台维度无关，别混 |
| 同文件 `:249` | `self.platform.is_some() != live` ⇒ Invalid | 当前版本直播事件要求带平台；旧数据不受此约束 |

## 建议动作

1. 若要消灭 unknown：让客户端/插件侧保证**每条直播字幕事件**都带 platform（当前 0.1.9 仍有 145 条缺），
   并确认「平台识别失败时」上报什么（现枚举无 unknown，可新增一个显式值如 `unrecognized`，
   避免与报表兜底同名混淆）。
2. 报表侧可在 SQL 里把 NULL 明确标为 `not_reported`，与真正的识别失败分开；
   本次仅核查口径，未改报表（P025）。

## 启动后各平台终态分布（11-23 14:54 追问，Q6~Q8）

用户追问「取消状态等等各状态，字幕启动以后不同平台的成功状态分布」。
本节为 T137 下钻，**未另起 T###、未改截图已交付的格子（P044）**。
口径：以 `start` 的 `ex_char_arg9` 尝试为主体，**每 attempt 归一态**（成功>失败>中断>关闭>无终态）；
`retry` 作为叠加标记不算终态（源码 retry 与 start 共享 attempt ID）。可复现 SQL 见 @Q6~@Q8。

### 平台 × 终态矩阵（互斥归类，分母=有 start 的 attempt）

| 平台 | 启动 attempts | 成功 | 失败 | 关闭(取消类) | 成功率 | 失败率 | 关闭率 | 带 retry |
|---|---|---|---|---|---|---|---|---|
| unknown | 178 | 69 | 81 | 28 | 38.8% | 45.5% | 15.7% | 72 |
| youtube | 142 | 62 | 75 | 5 | 43.7% | 52.8% | 3.5% | 58 |
| twitch | 39 | 37 | 0 | 2 | 94.9% | 0% | 5.1% | 2 |
| tiktok | 32 | 9 | 20 | 3 | 28.1% | 62.5% | 9.4% | 18 |
| kick | 8 | 6 | 1 | 1 | 75.0% | 12.5% | 12.5% | 2 |
| **合计** | **399** | **183** | **177** | **39** | **45.9%** | **44.4%** | **9.8%** | **152** |

- ⚠️ 分母 399 attempts ≠ 截图 402 事件（3 个 attempt 有 2 条 `start`）；格子口径不同，勿混（P044）。
- **中断 `interrupted` 无独立格**：21 条全部伴随 `success`（源码 `mod.rs` 的 interrupted 若已有 failed 则 Invalid），
  归到成功；所以「成功」里含成功后中断的会话。
- **无终态 0**：每个 start attempt 都有 success/failed/close 之一，T122 时代的「无终态尝试」在本窗已闭合。

### 关闭（取消类）原因（@Q7，共 187 条 close 事件）

| 平台 | page_navigation | tab_closed | quick_menu | other |
|---|---|---|---|---|
| unknown | 41 | 23 | 14 | 6 |
| youtube | 33 | 2 | 11 | 4 |
| twitch | 14 | 3 | 10 | 7 |
| tiktok | 11 | 0 | 0 | 1 |
| kick | 4 | 3 | 0 | 0 |

⚠️ **没有「手动取消」枚举**：设计稿的 `manual_close` 事件仍 0 条；close 的 reason 全是
`page_navigation`（页面跳转）/ `tab_closed`（标签关闭）/ `quick_menu`（快捷菜单）/ `other`，
源码 `CLOSE_REASONS` 虽有 `live_ended`/`unknown`，本窗 0 命中。⇒ 「取消」只能读成「关闭会话」，
不能读成「用户主动取消」（P043：具体触发条件本仓碰不到插件侧代码）。

### 失败原因（@Q8，共 177 条）

| 平台 | session_start_failed | host_connect/desktop_unavailable | source_resolve/source_unavailable | readiness_timeout |
|---|---|---|---|---|
| unknown | 71 | 4 | 1 | 5 |
| youtube | 69 | 4 | 3 | 0 |
| tiktok | 20 | 0 | 0 | 0 |
| kick | 1 | 0 | 0 | 0 |
| twitch | 0 | 0 | 0 | 0 |

主力失败都是 `session_start × session_start_failed`（unknown 87.7%、youtube 92.0%、tiktok 100%），
twitch 0 失败与它 94.9% 成功率高一致。⚠️ twitch 样本仅 39 次，方向性参考。

### P019 抽样

① 逐 attempt 互斥归类加总 178+142+39+32+8=399，与 attempt 总数自洽（start 事件 402 差 3 为重复 start）；
② 组合串核对：success+close 并存 77 例，按优先级归入成功，与「成功后关页面」语义一致；
③ `interrupted` 全部带 success 才出现，与源码互斥规则一致；
④ close reason 五平台加总 187 = 库内 close 事件数，失败原因加总 177 = 互斥归类失败数。异常列：无。

## 计算机制复核：为什么各状态能合上（11-23 14:59 追问，Q9~Q11）

用户问「一次启动必定会有一次结果吗？数字怎么算的能合上」。本节为 T137 追问，
**未另起 T###、未改截图格子**。可复现 SQL 见 @Q9~@Q11。

### 关联键与算法
- 唯一关联键 = `ex_char_arg9`（attempt ID，源码 `AnalyticsEvent.attempt_id`）。
  `start` / `success` / `failed` / `close` / `interrupted` / `retry` 同类事件都带同一个 attempt ID
  （源码 `to_log()` 把它写进 `ex_char_arg9`；`dedup_keys()` 也用它做去重）。
- 算法：按 attempt 分组 → 用 `max(CASE WHEN event_name=X THEN 1 ELSE 0 END)` 得到「该 attempt 有没有 X 事件」
  → 互斥归类（成功>失败>中断>关闭），`retry` 只作叠加标记。
- ⚠️ **不是「一条 start 直接 join 一条结果」**：一个 attempt 可能有多条结果事件，
  所以用标志位而非行数，避免重复计数。

### 「一次启动必定有一次结果」——实测确认（本窗成立）
- @Q9：399 个有 start 的 attempt，**结果事件种类数最少 1、最多 2，没有 0**；
  分平台看无一个 attempt 缺结果（result_kinds 只出现 1 或 2）。
- @Q10：**孤儿结果为 0**——所有 `success/failed/close/interrupted` 的 attempt 都能在窗内找到对应 start
  （`NOT IN starts` 返回空）。双向闭合，所以分子分母能对齐。
- @Q11 时间顺序：所有结果事件 `created_ts >= start`（before_start=0）；
  平均滞后 success 38.7s、failed 15.3s（102 条同秒）、close 370.5s、interrupted 1105.3s。
- ⚠️ 这是**本窗实测事实，不是埋点协议保证**：源码 `validate()` 并不强制每个 start 必有终态
  （T122 曾见 38% 无终态尝试）；本窗闭合可能与版本/采样有关，换窗或全量前须重验（P043）。

### 为什么「能合上」但仍不等于截图格子
- 399 attempt ≠ 402 start 事件（3 个 attempt 有两条 start）；
  183 成功 attempt ≠ 185 success 事件（youtube 有 1 个 attempt 两条 success）。
- 一个 attempt 有 2 种结果只有两种组合：`success+close` **146** 例（成功后关页面）、
  `success+interrupted` **25** 例；**没有 failed+close 等失败叠加**。
  ⇒ 互斥归类把 146+25 归到「成功」，故成功 attempt（183）比 success 事件（185）少。
