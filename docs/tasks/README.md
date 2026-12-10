# 任务留档（docs/tasks）

每次需求**开查即建档、交付通过后更新**。开查前先对大类：[`docs/norms/README.md`](../norms/README.md)。

> **命名与编号规范见下方**——历史文件名保留不改；新需求按新规登记。  
> **2026-12-10 索引精简**：单次需求只留「编号 / 大类 / 状态 / 文档 / 一句话」；详细口径、结论、SQL、抽样证据一律在任务文档里，本表不再堆长段描述（要细节点开文档）。

## 目录约定

| 路径 | 用途 |
|------|------|
| `docs/norms/` | 少数大类流程骨架；**活跃口径见 [`active_metrics.md`](../norms/active_metrics.md)** |
| `docs/tasks/<文件>.md` | 单次需求：口径、产物、规范大类、需求覆盖对照 |
| `docs/tasks/series_*.md` | 系列主档：跨月 SOP / 期次台账 / 避坑清单 |
| `docs/tasks/README.md` | 总索引（本文件） |
| `sql/reports/` | 定稿 SQL |
| `output/` | 仅当前有效业务交付 |

---

## 系列任务（跨月连续）

| 系列 | 主档 | 频次 | 说明 |
|------|------|------|------|
| `SERIES-MR` 核心月报 | [series_core_monthly_report.md](series_core_monthly_report.md) | 每月 | 自 202611 起须进 `immdata` 高维下钻找痛点（S2–S4）；开查当天取 `T###` 回填台账 |
| `SERIES-GCP-BILL` GCP 账单对账 | [series_gcp_bill_reconciliation.md](series_gcp_bill_reconciliation.md) | 每月 | 沿用 T013/T039/T139；9–10 月 $2,563.95 差异追查 ⏸ 暂挂 |
| 新付费墙赠送周漏斗 | [query_gift_weekly_funnel_20261020.md](query_gift_weekly_funnel_20261020.md) | 每周 | canonical `scripts/export_gift_weekly_funnel.py --asof`（须 `WF_TASK=T###`）；T077/084/085/090/099/100/108 同版 |

> 系列规范以**主档为准**，单期文档只记本期差异。

---

## 需求编号与命名（强制）

- 编号 `T###`，**开查前**在下方「进行中」登记即占用；任务文档头部写 `- **需求编号**: T0xx`。
- 新文档文件名：`{大类}_{短主题}_{YYYYMMDD}.md`（禁无大类前缀的 `taskN_*`）；模板 [`_TEMPLATE.md`](_TEMPLATE.md)。
- 定稿 SQL：`sql/reports/{主题}_*.sql`；过程 `*_patch`/`*_fix` 收尾并入后删除。
- 正文须有 **需求覆盖对照** 表；交付前 P019 抽样；`wf audit T###` 是唯一完成权威。

---

## 进行中

| 编号 | 大类 | 文档 | 状态 / 一句话 |
|------|------|------|--------------|
| T018 | query | [query_paywall_ab_20260821.md](query_paywall_ab_20260821.md) | 付费墙 AB |
| T028 | anomaly | [anomaly_new_install_surge_ios_20260901.md](anomaly_new_install_surge_ios_20260901.md) | 新装突增 |
| T040 | query | [query_ja_paid_free_engine_rank_20260916.md](query_ja_paid_free_engine_rank_20260916.md) | 日语付费/免费用户翻译引擎用量排序 |
| T046 | query | [query_old_paywall_new_user_hit_rate_20260930.md](query_old_paywall_new_user_hit_rate_20260930.md) | 旧版硬墙·新用户7d触墙率 |
| T061 | query | [query_paywall_ab_ver_excl_old_hit_20261010.md](query_paywall_ab_ver_excl_old_hit_20261010.md) | 旧墙≥1.32.6+剔老号+触墙 |
| T079 | query | [query_sales_discount_20261021.md](query_sales_discount_20261021.md) | 2026 实付低于标价的销售活动 |
| T080 | dashboard | [dashboard_translate_model_latency_error_20261021.md](dashboard_translate_model_latency_error_20261021.md) | 各真实模型翻译时长+报错率看板 |
| T081 | query | [query_ucloud_model_detail_202607_20261022.md](query_ucloud_model_detail_202607_20261022.md) | UCloud 各模型明细 |
| T087 | query | [query_sales_discount_2025_20261026.md](query_sales_discount_2025_20261026.md) | 2025 打折销售活动清单 |
| T091 | query | [query_mrr_growth_decisions_20261028.md](query_mrr_growth_decisions_20261028.md) | 全量证据梳理：MRR 增长方案与五个最紧迫决策 |
| T095 | dashboard | [dashboard_ingest_ledger_20261029.md](dashboard_ingest_ledger_20261029.md) | 新账本 |
| T096 | query | [query_user_token_yupimelody_20261030.md](query_user_token_yupimelody_20261030.md) | 单用户额度消耗分析 |
| T097 | query | [query_user_token_yupimelody_feature_20261030.md](query_user_token_yupimelody_feature_20261030.md) | 同用户功能维度消耗 + 前窗/后窗对比 |
| T098 | query | [query_user_token_yupimelody_behavior_20261030.md](query_user_token_yupimelody_behavior_20261030.md) | 同用户行为/自动化嫌疑（无同请求狂打） |
| T119 | query | [query_google_ads_csv_validation_20261116.md](query_google_ads_csv_validation_20261116.md) | Google Ads 接入 |
| T124 | query | [query_stripe_direct_read_feasibility_20261117.md](query_stripe_direct_read_feasibility_20261117.md) | Stripe 直读可行性调研 |
| T144 | dashboard | [dashboard_add_mmr_to_member_overview_20261125.md](dashboard_add_mmr_to_member_overview_20261125.md) | 分语言概览看板有效会员表加 MMR（已核现有 MMR 准确） |

## 搁置

| 编号 | 大类 | 文档 | 原因 / 一句话 |
|------|------|------|--------------|
| T017 | audit | [audit_ucloud_gpt54_june2026.md](audit_ucloud_gpt54_june2026.md) | 6 月 gpt-5.4 对账根因 |
| T018续 | query | [query_paywall_ab_dogpay_cluster_20260930.md](query_paywall_ab_dogpay_cluster_20260930.md) | 旧付费墙7d异动/DogPay簇 |
| T041 | query | [query_colleague_thai_funnel_reconcile_20260921.md](query_colleague_thai_funnel_reconcile_20260921.md) | 同事泰语漏斗对照 |
| T042 | audit | [audit_funstory_august2026.md](audit_funstory_august2026.md) | UCloud 8 月 |
| T044 | query | [query_meeting_translate_by_domain_20260928.md](query_meeting_translate_by_domain_20260928.md) | 会议翻译分 Zoom/Teams/Meet |
| T057 | query | [query_paywall_ab_ver_excl_old_hit_20260930.md](query_paywall_ab_ver_excl_old_hit_20260930.md) | 老墙限版本+剔老号+触墙 |
| T059 | audit | [audit_funstory_august2026_dig_20261008.md](audit_funstory_august2026_dig_20261008.md) | 8 月 dig |
| T060 | query | [query_login_ai_quota_gift_ge1332_20261009.md](query_login_ai_quota_gift_ge1332_20261009.md) | 新付费墙≥1.33.2 asof=10-09 |
| T062 | query | [query_login_ai_quota_gift_exhausted_pay_20261010.md](query_login_ai_quota_gift_exhausted_pay_20261010.md) | 新墙去付费→付费+P042 |
| T063 | query | [query_school_campaign_convert_20261010.md](query_school_campaign_convert_20261010.md) | 校园两链 |
| T064 | query | [query_login_ai_quota_gift_ge1332_20261012.md](query_login_ai_quota_gift_ge1332_20261012.md) | 新墙旧版仅j·扩量前 |
| T065 | query | [query_login_ai_quota_gift_50pct_from1010_20261012.md](query_login_ai_quota_gift_50pct_from1010_20261012.md) | 新墙50% |
| T071 | query | [query_ucloud_token_cost_1m_20261015.md](query_ucloud_token_cost_1m_20261015.md) | UCloud 近 30 天估成本 $2,820 |
| T073 | query | [query_gpt_token_monthly_ucloud_20261015.md](query_gpt_token_monthly_ucloud_20261015.md) | GPT 含/不含 UCloud |
| T077 | query | [query_gift_weekly_funnel_20261020.md](query_gift_weekly_funnel_20261020.md) | 新墙周漏斗剔老号 |
| T139 | audit | [audit_gcp_bill_20260910_20261124.md](audit_gcp_bill_20260910_20261124.md) | GCP 9–10 月账单 vs 库内 Google/Vertex 用 |

## 已完成（按编号）

| 编号 | 大类 | 开查 | 文档 | 一句话 |
|------|------|------|------|--------|
| T001 | query | 08-14 | [query_trial_unpaid_30d_translate_20260814.md](query_trial_unpaid_30d_translate_20260814.md) | 近 30 天试用未付费 × 翻译 |
| T002 | query | 08-14 | [query_churn30d_vs_trial_unpaid_20260814.md](query_churn30d_vs_trial_unpaid_20260814.md) | 近 30 天到期流失 vs 试用未付费 |
| T003 | query | 08-14 | [query_platform_native_deviceinfo_userid_20260814.md](query_platform_native_deviceinfo_userid_20260814.md) | 平台/母语/deviceinfo/账号字段探查 |
| T004 | dashboard | 08-14～27 | [dashboard_team_usage_superset_20260814.md](dashboard_team_usage_superset_20260814.md) | 团队用量 Superset |
| T005 | dashboard | 08-14～17 | [dashboard_google_workspace_20260814.md](dashboard_google_workspace_20260814.md) | Workspace 按日看板 |
| T006 | dashboard | 08-17～21 | [dashboard_paywall_roi_20260817.md](dashboard_paywall_roi_20260817.md) | 付费墙监测看板 |
| T007 | query | 08-14 | [query_trial14d_ex_int_arg1_match_20260814.md](query_trial14d_ex_int_arg1_match_20260814.md) | 近两周试用 × ex_int_arg1 匹配 |
| T008 | query | 08-17 | [query_month_end_active_members_20260817.md](query_month_end_active_members_20260817.md) | 月末有效会员 Excel |
| T009 | dashboard | 08-18 | [dashboard_mobile_os_name_unify_20260818.md](dashboard_mobile_os_name_unify_20260818.md) | 移动端 os_name 大小写统一 |
| T010 | audit | 08-17 | [audit_datapack_202607.md](audit_datapack_202607.md) | 推文 datapack 202607 加工审核 |
| T011 | query | 08-21 | [query_error_modal_primary_click_action_20260821.md](query_error_modal_primary_click_action_20260821.md) | error_modal 是否有 action 字段 |
| T012 | anomaly | 08-24 | [anomaly_webapp_document_dau_aug2026.md](anomaly_webapp_document_dau_aug2026.md) | WebApp document DAU 口径迁移 |
| T013 | audit | 08-24 | [audit_gcp_bill_202607.md](audit_gcp_bill_202607.md) | GCP 7 月账单 vs AW |
| T014 | anomaly | 08-25 | [anomaly_team_gd_yinghui_token_20260824.md](anomaly_team_gd_yinghui_token_20260824.md) | 广东英辉异常 token + 看板翻倍 |
| T015 | query | 08-25 | [query_deepseek_chenghuili_20260822_24.md](query_deepseek_chenghuili_20260822_24.md) | chenghuili DeepSeek 明细 |
| T016 | anomaly | 08-25～26 | [anomaly_same_token_highfreq_202605_aug2026.md](anomaly_same_token_highfreq_202605_aug2026.md) | 同 token 高频 5～8 月 |
| T019 | audit | 08-27 | [audit_funstory_july2026.md](audit_funstory_july2026.md) | Funstory 7 月 UCloud vs AW |
| T020 | query | 08-27 | [query_free_translate_error_tracking_20260827.md](query_free_translate_error_tracking_20260827.md) | 免费翻译错误 vs track 埋点 |
| T021 | anomaly | 08-31 | [anomaly_order_before_install_20260831.md](anomaly_order_before_install_20260831.md) | ≥30d前付费29人：非刷新 |
| T022 | anomaly | 08-31 | [anomaly_new_user_cvr_renew_mix_20260831.md](anomaly_new_user_cvr_renew_mix_20260831.md) | iOS 付费皆 renew |
| T023 | anomaly | 08-31 | [anomaly_userinfo_createtime_check_20260831.md](anomaly_userinfo_createtime_check_20260831.md) | userinfo.createtime 可信 |
| T024 | query | 08-31 | [query_new_install_user_filter_20260831.md](query_new_install_user_filter_20260831.md) | 账号级新装三过滤 → **P033 |
| T025 | dashboard | 08-31～09-03 | [dashboard_translate_weekly_retention_20260831.md](dashboard_translate_weekly_retention_20260831.md) | 分业务周留存+BabelDoc |
| T026 | query | 09-01 | [query_active_member_vs_lang_gap_20260901.md](query_active_member_vs_lang_gap_20260901.md) | 有效会员总数 vs 按语言 |
| T027 | audit | 09-01 | [audit_datapack_retention_baseline_20260901.md](audit_datapack_retention_baseline_20260901.md) | datapack 留存/ARPU 改表 |
| T029 | query | 09-03 | [query_translate_page_ruleA_active_retention_20260903.md](query_translate_page_ruleA_active_retention_20260903.md) | 月留/30d/MAU 剔 Rule A，对齐 T028 |
| T030 | query | 09-03 | [query_install_activation_weekly_from_csv_20260903.md](query_install_activation_weekly_from_csv_20260903.md) | 日新装/激活 CSV 按周汇总 |
| T031 | query | 09-07 | [query_monthly_report_202608.md](query_monthly_report_202608.md) | 2026-08 核心月报文稿 |
| T032 | anomaly | 09-07 | [anomaly_ads_language_daily_overview_task_20260907.md](anomaly_ads_language_daily_overview_task_20260907.md) | overview 缺 09-06：daily_etl 因 insta |
| T033 | query | 09-10 | [query_zh_hant_high_freq_user_20260910.md](query_zh_hant_high_freq_user_20260910.md) | 繁中高频三 cohort + 7 日月费到期 |
| T034 | query | 09-10 | [query_zh_hant_gemma_events_20260910.md](query_zh_hant_gemma_events_20260910.md) | 近30d繁中 gemma TP：可识别为0 |
| T035 | query | 09-10 | [query_thailand_user_profile_20260910.md](query_thailand_user_profile_20260910.md) | 近30d泰语设备5507 |
| T036 | query | 09-10 | [query_thailand_user_pay_member_20260910.md](query_thailand_user_pay_member_20260910.md) | 泰语账号6251 |
| T037 | query | 09-14 | [query_usage_limit_hard_banner_20260914.md](query_usage_limit_hard_banner_20260914.md) | 新版硬墙：简中/非简中点击+现金/试用 |
| T038 | query | 09-14～16 | [query_colleague_paywall_uv_reconcile_20260914.md](query_colleague_paywall_uv_reconcile_20260914.md) | 同事非简中~6k触墙 vs T037：口径差非算错 |
| T039 | audit | 09-16 | [audit_gcp_bill_202608.md](audit_gcp_bill_202608.md) | GCP 8 月账单 vs AW |
| T043 | query | 09-24 | [query_max_users_lang_1y_20260924.md](query_max_users_lang_1y_20260924.md) | 近1年曾MAX 5261 |
| T045 | query | 09-29～30 | [query_login_ai_quota_gift_funnel_20260929.md](query_login_ai_quota_gift_funnel_20260929.md) | 登录赠送墙 |
| T047 | query | 09-30 | [query_paywall_ab_paid_flip_after_0907_20260930.md](query_paywall_ab_paid_flip_after_0907_20260930.md) | 9/7后A付费率翻转 |
| T048 | query | 09-30 | [query_paywall_ab_ver_excl_old_20260930.md](query_paywall_ab_ver_excl_old_20260930.md) | AB限版本P040+剔老号重跑 |
| T049 | query | 09-30 | [query_paywall_ab_week0921_a_high_20260930.md](query_paywall_ab_week0921_a_high_20260930.md) | 09/21A相对高=它组掉+噪声 |
| T050 | query | 09-30 | [query_paywall_ab_bcd_drop_maturity_20260930.md](query_paywall_ab_bcd_drop_maturity_20260930.md) | BCD「大跌」不成立 |
| T051 | query | 09-30 | [query_paywall_ab_b_missing_tag_skew_20260930.md](query_paywall_ab_b_missing_tag_skew_20260930.md) | B少18单=同臂噪声+1.33.1 |
| T052 | query | 09-30 | [query_paywall_ab_cd_drop_decomp_20260930.md](query_paywall_ab_cd_drop_decomp_20260930.md) | D费率未降 |
| T054 | query | 09-30 | [query_paywall_ab_raw_口径_qa_20260930.md](query_paywall_ab_raw_口径_qa_20260930.md) | 7d异动：09/21截断口径 |
| T055 | query | 09-30 | [query_paywall_ab_dogpay_cluster_20260930.md](query_paywall_ab_dogpay_cluster_20260930.md) | 09/07付费暴增=DogPay/USDT/g53簇 |
| T056 | query | 09-30 | [query_login_ai_quota_gift_ge1332_20260930.md](query_login_ai_quota_gift_ge1332_20260930.md) | 新付费墙≥1.33.2双口径 |
| T058 | query | 10-08 | [query_monthly_report_202609.md](query_monthly_report_202609.md) | 2026-09 核心月报 |
| T066 | query | 10-13 | [query_stale_mid_tables_inventory_20261013.md](query_stale_mid_tables_inventory_20261013.md) | 疑似废弃表盘点+清理验收 |
| T067 | query | 10-13 | [query_gift_token_model_daily_20261013.md](query_gift_token_model_daily_20261013.md) | 赠 token 误发全员 |
| T068 | query | 10-13 | [query_pro_model_blended_token_price_20261013.md](query_pro_model_blended_token_price_20261013.md) | Pro 档模型近月混算百万 token 成本单价 ~$0.33 |
| T069 | query | 10-14 | [query_gift_old_user_misgrant_20261014.md](query_gift_old_user_misgrant_20261014.md) | 5 万 token 错发老用户 |
| T070 | query | 10-14 | [query_gift_narrow_login_exhaust_pay_20261014.md](query_gift_narrow_login_exhaust_pay_20261014.md) | 扩量后窄链 |
| T072 | anomaly | 10-15 | [anomaly_order_sync_gap_20261014.md](anomaly_order_sync_gap_20261014.md) | 10-14 收入偏低 |
| T074 | query | 10-19 | （原文档缺失，索引历史断链） | karehaizai token；多笔网页请求，非单笔扣光 |
| T075 | query | 10-19 | （原文档缺失，索引历史断链） | userid 6665970 token 为 0；免费引擎 6 次翻译 |
| T078 | anomaly | 10-20 | [anomaly_lang_activation_two_sql_20261020.md](anomaly_lang_activation_two_sql_20261020.md) | 两套「分语言激活」不是同一批人 |
| T082 | query | 10-23 | [query_total_paid_users_20261023.md](query_total_paid_users_20261023.md) | 累计总付费用户 153,644 |
| T083 | query | 10-23 | [query_zhcn_share_20261023.md](query_zhcn_share_20261023.md) | 简中(zh-CN)占比：DAU 85.9% / 网页翻译量 87.5 |
| T084 | query | 10-23 | [query_gift_weekly_funnel_refresh_20261023.md](query_gift_weekly_funnel_refresh_20261023.md) | 新付费墙周漏斗剔老号刷新到 asof 10-23 00:58 |
| T085 | query | 10-26 | [query_gift_weekly_funnel_refresh_20261026.md](query_gift_weekly_funnel_refresh_20261026.md) | 新付费墙周漏斗剔老号刷新到 asof 10-26 01:04 |
| T086 | anomaly | 10-26 | [anomaly_ads_language_daily_overview_etl_failed_20261026.md](anomaly_ads_language_daily_overview_etl_failed_20261026.md) | overview 日更 10-24/25 连续 FAILED：OSS |
| T088 | query | 10-27 | [query_trial_conversion_30d_20261027.md](query_trial_conversion_30d_20261027.md) | 近一个月首次试用→累计付费转化率 12.41% |
| T089 | query | 10-28 | [query_promo_3cohorts_20261028.md](query_promo_3cohorts_20261028.md) | 促销三类：高频免费(前1%)/月费/年费到期(≤11-13) |
| T090 | query | 10-28 | [query_gift_weekly_funnel_refresh_20261028.md](query_gift_weekly_funnel_refresh_20261028.md) | 新付费墙周漏斗剔老号刷新到 asof 10-28 01:04 |
| T092 | query | 10-28 | [query_max_trial_abuse_20261028.md](query_max_trial_abuse_20261028.md) | Max 试用薅羊毛：账号口径突发 118 人/纯羊毛 48 人 |
| T093 | query | 10-29 | [query_max_upgrade_20261029.md](query_max_upgrade_20261029.md) | Max 会员「存量升级补差价」取证→P047：升级占比下限 28.1 |
| T094 | query | 10-29 | [query_user_token_kjzkg84ctb_20261029.md](query_user_token_kjzkg84ctb_20261029.md) | 单用户月度 token 消耗 |
| T097 | query | 同用户「功能」维度日消耗 + 前窗/后窗对比（镜像 T067）：10/20 起 Pro→流量包计费切换，日消耗形态与之前一致，非功能暴增 | （文档缺失） |  |
| T099 | query | 10-30 | [query_gift_weekly_funnel_refresh_20261030.md](query_gift_weekly_funnel_refresh_20261030.md) | 新付费墙周漏斗剔老号刷新到 asof 10-30 01:04 |
| T100 | query | 11-02 | [query_gift_weekly_funnel_refresh_20261102.md](query_gift_weekly_funnel_refresh_20261102.md) | 新付费墙周漏斗剔老号刷新到 asof 11-02 01:04 |
| T101 | anomaly | 11-04 | [anomaly_monthly_retention_install_day_drift_20261103.md](anomaly_monthly_retention_install_day_drift_20261103.md) | 月留存 9 月桶"变少"真因 = **两次用了不同 SQL**：10 |
| T102 | anomaly | 11-03 | [anomaly_user_token_maxime_epub_20261103.md](anomaly_user_token_maxime_epub_20261103.md) | 单用户功能使用/EPUB 消费异常核查 |
| T103 | query | 11-05 | [query_monthly_report_202610.md](query_monthly_report_202610.md) | 2026-10 核心月报 |
| T104 | query | 11-09 | [query_user_token_qq4776466_20261109.md](query_user_token_qq4776466_20261109.md) | 单用户额度消耗分析 |
| T105 | query | 11-09 | [query_ucloud_luna_monthly_ratio_loss_20261109.md](query_ucloud_luna_monthly_ratio_loss_20261109.md) | luna 逐月输入输出比与账单多计损失：我方 out/in 8月 0 |
| T106 | query | 11-09 | [query_luna_ratio_by_provider_20261109.md](query_luna_ratio_by_provider_20261109.md) | 澄清 T105 真实意图：**按供应商拆** luna 逐月量与输入 |
| T107 | query | 11-10 | [query_t107_sg_my_revenue.md](query_t107_sg_my_revenue.md) | 新加坡/马来西亚近 12 个月收入趋势 |
| T108 | query | 11-11 | [query_gift_weekly_funnel_refresh_20261111.md](query_gift_weekly_funnel_refresh_20261111.md) | 新付费墙周漏斗剔老号刷新到 asof 11-11 01:02 |
| T109 | query | 11-11 | [query_user_token_70764498_20261111.md](query_user_token_70764498_20261111.md) | 单用户额度使用核查 70764498@qq.com |
| T110 | audit | 11-12 | [audit_funstory_ucloud_bill_sep_oct_2026.md](audit_funstory_ucloud_bill_sep_oct_2026.md) | Funstory UCloud 2026 年 9 / 10 月账单  |
| T111 | query | 11-12 | [query_tab2_mobile_metrics_20261112.md](query_tab2_mobile_metrics_20261112.md) | Tab2 浏览页移动端 7 指标 + 登录引导漏斗 |
| T112 | query | 11-12 | [query_sg_my_daily_revenue_yoy_20261112.md](query_sg_my_daily_revenue_yoy_20261112.md) | SG/MY 按天收入 |
| T113 | query | 11-13 | [query_tab2_retention_sanity_20261113.md](query_tab2_retention_sanity_20261113.md) | T111 反直觉留存结论复核 |
| T114 | query | 11-13 | [query_mi_browser_identifiability_20261113.md](query_mi_browser_identifiability_20261113.md) | 小米浏览器用户可识别性 |
| T115 | audit | 11-13 | [audit_ucloud_luna_ratio_20261113.md](audit_ucloud_luna_ratio_20261113.md) | UCloud luna 8/9/10 月异常占比与倍率一致性核对** |
| T116 | query | 11-13 | [query_mi_browser_platform_breakdown_20261113.md](query_mi_browser_platform_breakdown_20261113.md) | T114 追问：小米浏览器不只有手机端 |
| T117 | query | 11-13 | [query_mobile_top_pages_feasibility_20261113.md](query_mobile_top_pages_feasibility_20261113.md) | 移动端访问 TOP 网页（域名级） |
| T118 | query | 11-16 | [query_same_lang_toast_metrics_20261116.md](query_same_lang_toast_metrics_20261116.md) | 同语种提示 Toast（"This page may have no |
| T120 | query | 11-16 | [query_runtime_pressure_toast_metrics_20261116.md](query_runtime_pressure_toast_metrics_20261116.md) | 「当前页面任务较多，译文显示可能会稍慢」Toast（对齐 T118  |
| T121 | query | 11-16 | [query_article_terminology_prep_toast_metrics_20261116.md](query_article_terminology_prep_toast_metrics_20261116.md) | 术语智能提取告知 Toast「术语提取中...」（对齐 T118/T |
| T122 | query | 11-16 | [query_live_assistant_desktop_ingest_check_20261116.md](query_live_assistant_desktop_ingest_check_20261116.md) | 直播助手桌面端埋点是否已接入 Databend |
| T123 | query | 11-16 | [query_zhtw_official_page_pv_uv_20261116.md](query_zhtw_official_page_pv_uv_20261116.md) | 上月繁体官网（`/zh-TW/`）点击量与点击人数 |
| T126 | query | 11-18 | [query_stripe_behavior_business_analysis_20261118.md](query_stripe_behavior_business_analysis_20261118.md) | Stripe × 行为数据商业分析试水 |
| T127 | query | 11-18 | [query_stripe_churn_behavior_20261118.md](query_stripe_churn_behavior_20261118.md) | Stripe 主动取消流失 × 流失前行为 |
| T128 | query | 11-18 | [query_stripe_churn_behavior_control_20261118.md](query_stripe_churn_behavior_control_20261118.md) | 主动取消 vs 对照组 行为对比（同锚点日配对2410对） |
| T129 | query | 11-10 | [query_web_events_context_20261110.md](query_web_events_context_20261110.md) | 网页 PV/UV、campaign、UTM/referrer 与 W |
| T130 | query | 11-13 | [query_campaign_web_paid_funnel_20261113.md](query_campaign_web_paid_funnel_20261113.md) | 四个官网 campaign 10/28–11/12 北京时间：31, |
| T131 | anomaly | 11-20 | [anomaly_mmr_unattributed_drop_20261120.md](anomaly_mmr_unattributed_drop_20261120.md) | 未归因语言桶 MMR 下降核查 + 生成任务盘点 |
| T132 | anomaly | 11-23 | [anomaly_ads_language_daily_overview_stale_20261123.md](anomaly_ads_language_daily_overview_stale_20261123.md) | 分语言看板停更 |
| T133 | query | 11-23 | [query_double11_revenue_zhhant_20261123.md](query_double11_revenue_zhhant_20261123.md) | 双十一营收（北京日 11/2–11/15）+ 繁中两口径 |
| T134 | anomaly | 11-23 | [anomaly_revenue_dashboard_sql_weekly_20261123.md](anomaly_revenue_dashboard_sql_weekly_20261123.md) | 收入看板「9号那周100多万」诊断 |
| T136 | query | 11-23 | [query_promo_3cohorts_6lang_20261123.md](query_promo_3cohorts_6lang_20261123.md) | 六国促销三类用户 |
| T137 | anomaly | 11-23 | [anomaly_live_assistant_platform_unknown_20261123.md](anomaly_live_assistant_platform_unknown_20261123.md) | 直播助手按平台报表 unknown 来源 |
| T138 | anomaly | 11-23 | [anomaly_video_translate_device_surge_20261123.md](anomaly_video_translate_device_surge_20261123.md) | 视频翻译用设备数上周暴增 |
| T145 | anomaly |  | [anomaly_ex_int_arg1_mmr_fallback_20261125.md](anomaly_ex_int_arg1_mmr_fallback_20261125.md) | ex_int_arg1 作 MMR 二级 fallback：覆盖率  |
| T146 | query |  | [query_family_expired_convert_20261125.md](query_family_expired_convert_20261125.md) | 到期家庭用户转付费：家庭覆盖已完全结束 191 人 |
| T147 | query |  | [query_family_members_representation_20261125.md](query_family_members_representation_20261125.md) | 家庭套餐成员在库内体现：库里只有 1 个购买账号，无成员表/无共享订 |
| T150 | audit |  | [audit_live_assistant_dashboard_v6_20261127.md](audit_live_assistant_dashboard_v6_20261127.md) | 直播助手桌面端 HTML 看板 v6 数据源核对：~90 格逐格命中 |
| T151 | dashboard |  | [dashboard_exclude_integrated_newuser_20261130.md](dashboard_exclude_integrated_newuser_20261130.md) | 分浏览器新装/激活看板"拆细看真实激活率"：日表只有五维无 vers |
| T152 | query |  | [query_web64679_token_deduction_20261130.md](query_web64679_token_deduction_20261130.md) | Web #64679 额度扣减流水 |
| T154 | audit | 12-03 | [audit_japan_experience_invite_list_20261203.md](audit_japan_experience_invite_list_20261203.md) | 日区体验官直邀名单（202611 native_ja 剔在期会员）捞 |
| T155 | anomaly |  | [anomaly_team_usage_1130_spike_20261204.md](anomaly_team_usage_1130_spike_20261204.md) | 团队版用量看板 11-30「炸了」定性为原数据问题 |
| T156 | anomaly |  | [anomaly_team_usage_recent_low_20261207.md](anomaly_team_usage_recent_low_20261207.md) | 团队版用量 12-05/12-06 偏低 = 真实低用量，非数据 b |
| T157 | dashboard |  | [dashboard_fullfunction_translate_metrics_20261208.md](dashboard_fullfunction_translate_metrics_20261208.md) | 全功能翻译日活/周活/留存观察指标 |
| T158 | anomaly |  | [anomaly_zhtw_install_activation_drop_20261208.md](anomaly_zhtw_install_activation_drop_20261208.md) | 繁体区 TW 新装/激活下降归因 |
| T159 | query |  | [query_zhant_reconcile_20261209.md](query_zhant_reconcile_20261209.md) | 繁体中文下降：第三方结论口径复核**。对方月度（8 月 88,669 |
| T160 | query |  | [query_tw_nov_activation_decomp_20261209.md](query_tw_nov_activation_decomp_20261209.md) | TW 11 月激活下降分解（不设版本阈值） |
| T161 | query |  | [query_tw_activation_summary_20261209.md](query_tw_activation_summary_20261209.md) | TW 11 月激活下降三段汇总 |
| T162 | dashboard |  | [dashboard_user_tag_wide_20261209.md](dashboard_user_tag_wide_20261209.md) | 用户标签宽表 |
| T163 | query |  | [query_model_token_cost_90d_20261210.md](query_model_token_cost_90d_20261210.md) | 最近 90 天各模型/供应商 token 消耗估算成本 + 两套单价 |
| T164 | query |  | [query_model_cost_billprice_20261210.md](query_model_cost_billprice_20261210.md) | 最近90天真实模型/供应商×模型 token成本（账单反推价） |
| T165 | query |  | [query_zhtw_cumulative_install_activation_register_20261210.md](query_zhtw_cumulative_install_activation_register_20261210.md) | 繁中(zh-TW)历史累计新装/激活/注册量 |
| T166 | audit |  | [audit_zhTW_paid_free_mau_20261210.md](audit_zhTW_paid_free_mau_20261210.md) | 繁中盘子核对+新增三格子 |

---

**下一可用编号：`T168`**（T167 = 本次文档体系更新）。编号占用以 wf 状态机与本文为准；进行中/搁置任务复用时取新号并互相链接。

## 完成后必做

1. 更新本索引：从「进行中」移到「已完成 / 搁置」；一句话摘要 ≤34 字，细节留在任务文档
2. 任务文档：需求覆盖对照逐项 ✅；定稿 SQL 只列最终文件
3. 过程 `*_patch` / `*_fix` 并入后删除；清零 `sql/adhoc/`、过期 `output/`、`_tmp_*.py`
4. 库内临时表本仓不 DROP；分析不引用 `tmp_*`（P010）
5. 跑 `python scripts/wf_audit.py` 自检

## 互相映证

新任务开查前：扫本索引与 `sql/reports/` 是否已有相近口径；抽样/复核对照历史 SQL 过滤条件。
活跃类任务先看 [`../norms/active_metrics.md`](../norms/active_metrics.md)：新口径 13 翻译事件，老报表数字不回填。
