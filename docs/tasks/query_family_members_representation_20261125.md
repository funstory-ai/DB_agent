# 查询：家庭套餐成员在库内的体现与计费口径核查

- **需求编号**: T147
- **规范大类**: `query`
- **状态**: ✅ 已完成并已验收（wf audited，2026-11-25；用户 2026-11-27「已验收」）
- **日期**: 2026-11-25
- **定稿 SQL**: 无 / 仅对话汇总（只读核查）

## 初始需求

用户疑问（T146 追问）：家庭套餐一个人买、家里 3 个人用——这 3 个人在数据库里怎么体现？都是会员？都购买过？还是订单里识别不出来？家庭套餐的钱怎么算（按 1 人还是 3 人计）？

## 口径

| 项 | 定义 |
|----|------|
| 时间窗 | 全历史（家庭版 2025-05 上线至今），asof `2026-11-25`；exploratory 核查，不设短窗 |
| 主体 | 订单行 `userid`（购买者）；不假设存在家庭成员账号 |
| 核查项 | ①家庭订单行是否含成员/席位信息（snap、ext、remark、membertype）；②是否存在家庭↔成员关联表；③用户表/设备表是否有家庭字段；④有效会员快照如何计家庭席位；⑤插件端家庭相关埋点 |
| 只读 | 仅 SELECT immdata + 读 extension 源码；不写库 |

## 需求覆盖对照

| 条目 | 落点 | 状态 |
|------|------|------|
| 家庭订单行结构/是否含成员 | 订单 snap/ext/remark 实查 | ✅ 无成员字段 |
| 有无家庭成员关联表 | 86 表 + information_schema 全列扫描 | ✅ 无 |
| 计费口径（1 份 vs 3 份） | 有效会员快照定义 + 订单金额 | ✅ 按 1 个购买账号 |
| 插件端家庭逻辑 | F:\extension 源码 | ✅ 只当套餐类型展示 |
| 抽样复核 | 本文「抽样复核」 | ✅ |

## 结论（可验证事实，P043：源码/业务库碰不到，机制部分标猜测）

**直接回答：这个库里看不出「家庭里的 3 个人」，只记录了一个购买账号。**

1. **订单 = 一笔、一个 userid**：家庭单 662 笔 / 521 个购买者，`subscriptionid` 529 个且**无一被多 userid 共享**（购买邮箱 521 个 = 购买者 521 人）。订单行 `membertype='family'`、`membership='pro'`、`subscriptionday=365`。
2. **「3人」只是商品名字符串**：`GoodsName` 六种取值里五种带「3人」（`【Pro-家庭套餐】2025-09-11（3人）` / `家庭套餐(订阅类型)-3人` / `家庭套餐(一次性)-3人`），这**不是数据字段**。snap 的 `ExtendData` 只有 `groups` 取值（`default` / 折扣组 / `onetime`），无成员 id / 席位列表；`ext1/2/3`、`remark` 全空。
3. **没有任何家庭成员关联表**：immdata 86 张表里，含 fam/group/member/invite/seat 的列只有 `imt_teamtenant.memberlimit`/`seatversion`（团队租户，不是家庭）、`ads_member_valid_daily_snapshot.valid_member_cnt`、AB 的 `exp_group`/`ab_group`。`imt_userinfo`（15 列）无家庭字段；`imt_checkoutsession`、`imt_subscriptionordersource`、`user_access_log` 也无成员/邀请字段。7 天 `user_behaviour` 事件名无 family/invite 类（只有 membership prompt / member_info_show）。
4. **钱按 1 个账号算，不是 3 份**：家庭单 `amount≈1188`（标准标价，3人套餐的**总价**），`amountpaid` 是分（CNY 118800 = ¥1188；TWD 529800 等本地币种，折 CNY 走 `exchangerates`）。MRR 口径把 family 按 ÷12 摊月，代表**一个**订阅；有效会员快照任务 `task_member_valid_daily_snapshot` 从「每个 userid 最近一笔 `amountpaid>0` 订单」取一行 `COUNT(*)`，家庭单计 **1 个有效会员**，不乘 3。11-24 快照 family 分语言 96/29/3/2/1/1 = 132 个「购买账号」，不是家庭成员数。
5. **插件端也只当套餐类型**：`pages/general.tsx` `isFamilyPlan = ['family','onetime_family'].includes(curPlan)` 只用于展示文案；`settings-v2/account-data.ts` 把 `memberType==='family'` 标一个 note。没有成员邀请/席位管理的客户端逻辑。

**不能回答的部分（P043）**：谁是那 2 个共享成员、成员资格如何绑定（邀请码 / 手机号 / 邮箱 / 席位表），只能存在我们碰不到的业务 MySQL / 后台系统里；本仓只读 Databend 副本无法证实其存在形式。因此「3 个人都是会员吗、都购买过吗」——在**本库**的答案是：都没有，只有 1 个购买账号算会员和收入，另外 2 人在本库**无任何记录**。若要在 immdata 分析家庭共享，需要业务侧先同步一张「家庭-成员」关系表，当前不可行。

## 抽样复核（P019，已执行）

1. 家庭订单 662 笔 / 521 购买者 / 529 subscriptionid，共享 subscriptionid 的多 userid 组数 = 0 ⇒ 一单一账号，无共享订阅标识。✅
2. 订单样本逐行核 snap：`GoodsName` 六种取值均带「3人」字样或为家庭套餐名，`ExtendData` 仅 `groups`，`ext1/2/3`/`remark` 全空 ⇒ 席位信息只存在商品描述文本。✅
3. 全 86 表 `information_schema.columns` 扫描 fam/group/member/invite/seat/tenant 关键字命中 23 列，逐一排除（团队租户 / 有效会员数 / AB 分桶 / 字体名），无家庭关系列；`imt_userinfo` 15 列无家庭字段。✅
4. `task_member_valid_daily_snapshot` definition 实读：`latest_paid_order` 按 userid 取最近一笔后 `COUNT(*)`，家庭单计 1 人；11-24 快照 family 六行合计 132，与「付费家庭账号」而非「3倍席位」量级一致。✅
5. 金额抽样 12 笔：`amount` 1188~1253（总标价）、`amountpaid` 本地币种分，CNY 单 118800 分 = ¥1188 ⇒ 一笔订单一份家庭套餐总价，非按人头 ×3。✅
