# 表目录 INDEX（仅 immdata）

> 由 `python scripts/sync_table_catalog.py` 自动生成（只同步 `immdata`）。
> 先读 [OVERVIEW.md](OVERVIEW.md)，再打开单表文档；禁止凭印象引用字段。

## 统计

- Schema：immdata
- 表/视图合计：89

> **2026-12-10 手工补录 3 张**：`imm_newuser_activation_by_env_day`（T153）、`imm_user_active_day` / `imm_user_tag_wide`（T162）。均由用户自跑 ETL 建表，本仓只读未代跑；`scripts/sync_table_catalog.py` 上次同步是 11-20（86 张），本次未重跑（重跑会丢手工注释）。当前库内 89 张 = 86 BASE + 3 VIEW，INDEX 与库一致。

## 表清单

### `immdata`（89）

| 表 | 类型 | 约行数 | 注释 | 文档 |
|----|------|--------|------|------|
| `ads_language_daily_overview` | BASE TABLE | 34672 |  | [immdata/ads_language_daily_overview.md](immdata/ads_language_daily_overview.md) |
| `ads_language_install_week_feature_funnel` | BASE TABLE | 116625 |  | [immdata/ads_language_install_week_feature_funnel.md](immdata/ads_language_install_week_feature_funnel.md) |
| `ads_member_valid_daily_snapshot` | BASE TABLE | 52410 |  | [immdata/ads_member_valid_daily_snapshot.md](immdata/ads_member_valid_daily_snapshot.md) |
| `direct_model_mapping` | BASE TABLE | 103 |  | [immdata/direct_model_mapping.md](immdata/direct_model_mapping.md) |
| `dwd_order_clean` | BASE TABLE | 1574390 |  | [immdata/dwd_order_clean.md](immdata/dwd_order_clean.md) |
| `exchangerates` | BASE TABLE | 45 |  | [immdata/exchangerates.md](immdata/exchangerates.md) |
| `google_ads_ad_url_snapshot` | BASE TABLE | 375 |  | [immdata/google_ads_ad_url_snapshot.md](immdata/google_ads_ad_url_snapshot.md) |
| `google_ads_campaign_daily` | BASE TABLE | 5897 |  | [immdata/google_ads_campaign_daily.md](immdata/google_ads_campaign_daily.md) |
| `google_ads_campaign_snapshot` | BASE TABLE | 240 |  | [immdata/google_ads_campaign_snapshot.md](immdata/google_ads_campaign_snapshot.md) |
| `google_ads_conversion_action_snapshot` | BASE TABLE | 264 |  | [immdata/google_ads_conversion_action_snapshot.md](immdata/google_ads_conversion_action_snapshot.md) |
| `google_ads_customer_snapshot` | BASE TABLE | 28 |  | [immdata/google_ads_customer_snapshot.md](immdata/google_ads_customer_snapshot.md) |
| `google_ads_landingpage_daily` | BASE TABLE | 123456 |  | [immdata/google_ads_landingpage_daily.md](immdata/google_ads_landingpage_daily.md) |
| `imm_activate_by_utf8_day_and_geo` | BASE TABLE | 89312675 |  | [immdata/imm_activate_by_utf8_day_and_geo.md](immdata/imm_activate_by_utf8_day_and_geo.md) |
| `imm_ai_subtitle_event` | BASE TABLE | 421 |  | [immdata/imm_ai_subtitle_event.md](immdata/imm_ai_subtitle_event.md) |
| `imm_app_active_new_device_by_os_day` | BASE TABLE | 475 |  | [immdata/imm_app_active_new_device_by_os_day.md](immdata/imm_app_active_new_device_by_os_day.md) |
| `imm_app_event_device_count_by_utf8_day` | BASE TABLE | 165426 |  | [immdata/imm_app_event_device_count_by_utf8_day.md](immdata/imm_app_event_device_count_by_utf8_day.md) |
| `imm_app_new_device_event_by_utf8_week` | BASE TABLE | 7242854 |  | [immdata/imm_app_new_device_event_by_utf8_week.md](immdata/imm_app_new_device_event_by_utf8_week.md) |
| `imm_app_new_event_device_count_by_utf8_day` | BASE TABLE | 1058579 |  | [immdata/imm_app_new_event_device_count_by_utf8_day.md](immdata/imm_app_new_event_device_count_by_utf8_day.md) |
| `imm_app_new_translate_page_device_count_by_utf8_day` | BASE TABLE | 13330 |  | [immdata/imm_app_new_translate_page_device_count_by_utf8_day.md](immdata/imm_app_new_translate_page_device_count_by_utf8_day.md) |
| `imm_app_translate_page_device_count_by_utf8_day` | BASE TABLE | 17675 |  | [immdata/imm_app_translate_page_device_count_by_utf8_day.md](immdata/imm_app_translate_page_device_count_by_utf8_day.md) |
| `imm_babel_doc_record` | BASE TABLE | 883264 |  | [immdata/imm_babel_doc_record.md](immdata/imm_babel_doc_record.md) |
| `imm_babel_doc_record_detail` | BASE TABLE | 2718643 |  | [immdata/imm_babel_doc_record_detail.md](immdata/imm_babel_doc_record_detail.md) |
| `imm_babel_doc_usertasks` | BASE TABLE | 2718483 |  | [immdata/imm_babel_doc_usertasks.md](immdata/imm_babel_doc_usertasks.md) |
| `imm_babeldoc_firstuse_weekly_retention` | BASE TABLE | 59 |  | [immdata/imm_babeldoc_firstuse_weekly_retention.md](immdata/imm_babeldoc_firstuse_weekly_retention.md) |
| `imm_daily_mmr` | BASE TABLE | 689 |  | [immdata/imm_daily_mmr.md](immdata/imm_daily_mmr.md) |
| `imm_daily_mmr_by_language` | BASE TABLE | 39979 |  | [immdata/imm_daily_mmr_by_language.md](immdata/imm_daily_mmr_by_language.md) |
| `imm_device_event_by_utf8_week` | BASE TABLE | 397685380 |  | [immdata/imm_device_event_by_utf8_week.md](immdata/imm_device_event_by_utf8_week.md) |
| `imm_device_event_by_utf8_week_and_geo_re1` | BASE TABLE | 150176384 |  | [immdata/imm_device_event_by_utf8_week_and_geo_re1.md](immdata/imm_device_event_by_utf8_week_and_geo_re1.md) |
| `imm_device_native_language` | BASE TABLE | 78400336 |  | [immdata/imm_device_native_language.md](immdata/imm_device_native_language.md) |
| `imm_device_native_language_without_fb` | BASE TABLE | 39615452 |  | [immdata/imm_device_native_language_without_fb.md](immdata/imm_device_native_language_without_fb.md) |
| `imm_entity_current_profile` | BASE TABLE | 37212598 |  | [immdata/imm_entity_current_profile.md](immdata/imm_entity_current_profile.md) |
| `imm_entity_daily_feature_usage` | BASE TABLE | 142157622 |  | [immdata/imm_entity_daily_feature_usage.md](immdata/imm_entity_daily_feature_usage.md) |
| `imm_entity_daily_funnel` | BASE TABLE | 1030940194 |  | [immdata/imm_entity_daily_funnel.md](immdata/imm_entity_daily_funnel.md) |
| `imm_event_device_count_by_utf8_day` | BASE TABLE | 20311206 |  | [immdata/imm_event_device_count_by_utf8_day.md](immdata/imm_event_device_count_by_utf8_day.md) |
| `imm_event_device_count_by_utf8_day_m` | BASE TABLE | 2701675 |  | [immdata/imm_event_device_count_by_utf8_day_m.md](immdata/imm_event_device_count_by_utf8_day_m.md) |
| `imm_host_type_sha_new` | BASE TABLE | 12243 |  | [immdata/imm_host_type_sha_new.md](immdata/imm_host_type_sha_new.md) |
| `imm_newuser_activation_by_env_day` | BASE TABLE | 2136 | 新装/激活按环境分桶日表（T153，隔离低激活集成环境） | [immdata/imm_newuser_activation_by_env_day.md](immdata/imm_newuser_activation_by_env_day.md) |
| `imm_paywall_daily_kpi` | BASE TABLE | 197 |  | [immdata/imm_paywall_daily_kpi.md](immdata/imm_paywall_daily_kpi.md) |
| `imm_paywall_daily_wide_hit` | BASE TABLE | 122576 |  | [immdata/imm_paywall_daily_wide_hit.md](immdata/imm_paywall_daily_wide_hit.md) |
| `imm_paywall_daily_wide_paywall_rate` | BASE TABLE | 109614 |  | [immdata/imm_paywall_daily_wide_paywall_rate.md](immdata/imm_paywall_daily_wide_paywall_rate.md) |
| `imm_paywall_device_count_by_utf8_day` | BASE TABLE | 4374 |  | [immdata/imm_paywall_device_count_by_utf8_day.md](immdata/imm_paywall_device_count_by_utf8_day.md) |
| `imm_paywall_exp_group_map` | BASE TABLE | 0 |  | [immdata/imm_paywall_exp_group_map.md](immdata/imm_paywall_exp_group_map.md) |
| `imm_paywall_first_device` | BASE TABLE | 508591 |  | [immdata/imm_paywall_first_device.md](immdata/imm_paywall_first_device.md) |
| `imm_regional_activation` | BASE TABLE | 590386129 |  | [immdata/imm_regional_activation.md](immdata/imm_regional_activation.md) |
| `imm_regional_conversion_lang` | BASE TABLE | 69391 |  | [immdata/imm_regional_conversion_lang.md](immdata/imm_regional_conversion_lang.md) |
| `imm_regional_install` | BASE TABLE | 137381 |  | [immdata/imm_regional_install.md](immdata/imm_regional_install.md) |
| `imm_regional_retention_geo` | BASE TABLE | 27161 |  | [immdata/imm_regional_retention_geo.md](immdata/imm_regional_retention_geo.md) |
| `imm_regional_retention_lang` | BASE TABLE | 54096 |  | [immdata/imm_regional_retention_lang.md](immdata/imm_regional_retention_lang.md) |
| `imm_token_used` | BASE TABLE | 9413166 |  | [immdata/imm_token_used.md](immdata/imm_token_used.md) |
| `imm_translate_biz_firstuse_weekly_retention` | BASE TABLE | 1348 |  | [immdata/imm_translate_biz_firstuse_weekly_retention.md](immdata/imm_translate_biz_firstuse_weekly_retention.md) |
| `imm_translate_model_daily_perf` | BASE TABLE | 6784 |  | [immdata/imm_translate_model_daily_perf.md](immdata/imm_translate_model_daily_perf.md) |
| `imm_translate_model_map` | BASE TABLE | 77 |  | [immdata/imm_translate_model_map.md](immdata/imm_translate_model_map.md) |
| `imm_translate_page_device_count_by_utf8_day` | BASE TABLE | 204842 |  | [immdata/imm_translate_page_device_count_by_utf8_day.md](immdata/imm_translate_page_device_count_by_utf8_day.md) |
| `imm_user_active_day` | BASE TABLE | 34271536 | 用户×北京日翻译活跃（13事件并集，T162，供标签宽表近N天活跃天数） | [immdata/imm_user_active_day.md](immdata/imm_user_active_day.md) |
| `imm_user_tag_wide` | BASE TABLE | 7868056 | 用户标签宽表：一行一 userid、15 运营标签（T162） | [immdata/imm_user_tag_wide.md](immdata/imm_user_tag_wide.md) |
| `imm_user_target_lan_stats` | BASE TABLE | 42460697 |  | [immdata/imm_user_target_lan_stats.md](immdata/imm_user_target_lan_stats.md) |
| `imm_view_dau` | VIEW | - |  | [immdata/imm_view_dau.md](immdata/imm_view_dau.md) |
| `imm_workspace_daily_dim` | BASE TABLE | 334 |  | [immdata/imm_workspace_daily_dim.md](immdata/imm_workspace_daily_dim.md) |
| `imm_workspace_daily_kpi` | BASE TABLE | 117 |  | [immdata/imm_workspace_daily_kpi.md](immdata/imm_workspace_daily_kpi.md) |
| `imt_campaigninfo` | BASE TABLE | 31494330 |  | [immdata/imt_campaigninfo.md](immdata/imt_campaigninfo.md) |
| `imt_checkoutsession` | BASE TABLE | 1846883 |  | [immdata/imt_checkoutsession.md](immdata/imt_checkoutsession.md) |
| `imt_device_regional_test` | BASE TABLE | 77437050 |  | [immdata/imt_device_regional_test.md](immdata/imt_device_regional_test.md) |
| `imt_deviceinfo` | BASE TABLE | 8046732 |  | [immdata/imt_deviceinfo.md](immdata/imt_deviceinfo.md) |
| `imt_novicetaskrecord` | BASE TABLE | 2571415 |  | [immdata/imt_novicetaskrecord.md](immdata/imt_novicetaskrecord.md) |
| `imt_oauth_open_user` | BASE TABLE | 5305097 |  | [immdata/imt_oauth_open_user.md](immdata/imt_oauth_open_user.md) |
| `imt_open_id` | BASE TABLE | 5072626 |  | [immdata/imt_open_id.md](immdata/imt_open_id.md) |
| `imt_subscriptiongoodsorder` | BASE TABLE | 933186 |  | [immdata/imt_subscriptiongoodsorder.md](immdata/imt_subscriptiongoodsorder.md) |
| `imt_subscriptionordersource` | BASE TABLE | 1743330 |  | [immdata/imt_subscriptionordersource.md](immdata/imt_subscriptionordersource.md) |
| `imt_teamtenant` | BASE TABLE | 25 |  | [immdata/imt_teamtenant.md](immdata/imt_teamtenant.md) |
| `imt_teamusagedaily` | BASE TABLE | 262025 |  | [immdata/imt_teamusagedaily.md](immdata/imt_teamusagedaily.md) |
| `imt_userinfo` | BASE TABLE | 7727422 |  | [immdata/imt_userinfo.md](immdata/imt_userinfo.md) |
| `mrr_temp` | BASE TABLE | 325031 |  | [immdata/mrr_temp.md](immdata/mrr_temp.md) |
| `routing_ledger` | BASE TABLE | 268028206 | 路由逐请求台账，**网关 request_id ↔ token_used_aw 的唯一桥接表**，仅覆盖 10-29 起；见 P049（手工补注，库内 table_comment 为空） | [immdata/routing_ledger.md](immdata/routing_ledger.md) |
| `tmp_model_price` | BASE TABLE | 16 |  | [immdata/tmp_model_price.md](immdata/tmp_model_price.md) |
| `token_used_aw` | BASE TABLE | 1976147716 |  | [immdata/token_used_aw.md](immdata/token_used_aw.md) |
| `user_access_log` | BASE TABLE | 1820614087 |  | [immdata/user_access_log.md](immdata/user_access_log.md) |
| `user_behaviour` | BASE TABLE | 37069131514 |  | [immdata/user_behaviour.md](immdata/user_behaviour.md) |
| `user_churn_signal_day` | BASE TABLE | 363631185 |  | [immdata/user_churn_signal_day.md](immdata/user_churn_signal_day.md) |
| `user_commercial_intent_day` | BASE TABLE | 33849948 | 用户每日付费意愿指标：定价页访问 / 限额命中后回访 / 支付流程推进深度 | [immdata/user_commercial_intent_day.md](immdata/user_commercial_intent_day.md) |
| `user_domain_tag_day` | BASE TABLE | 84871014 | 用户每日域名标签汇总，来源 translate_page.ex_char_arg9=domain_tag_group，上报率约1.76%，只作正向信号 | [immdata/user_domain_tag_day.md](immdata/user_domain_tag_day.md) |
| `user_page_content_day` | BASE TABLE | 65959058 | 用户每日页面内容复杂度汇总，来源 translate_page_leave，按 userid+session_id 去重取最后一条 | [immdata/user_page_content_day.md](immdata/user_page_content_day.md) |
| `user_payment_summary` | BASE TABLE | 93468 |  | [immdata/user_payment_summary.md](immdata/user_payment_summary.md) |
| `user_tag_metrics_current` | BASE TABLE | 6383226 |  | [immdata/user_tag_metrics_current.md](immdata/user_tag_metrics_current.md) |
| `user_translate_attr_day` | BASE TABLE | 140802192 |  | [immdata/user_translate_attr_day.md](immdata/user_translate_attr_day.md) |
| `user_translate_day` | BASE TABLE | 133474670 |  | [immdata/user_translate_day.md](immdata/user_translate_day.md) |
| `user_translate_hour` | BASE TABLE | 346345655 |  | [immdata/user_translate_hour.md](immdata/user_translate_hour.md) |
| `user_workflow_action_day` | BASE TABLE | 1106428 | 用户每日工作流嵌入指标：导出动作 / 高级设置使用 | [immdata/user_workflow_action_day.md](immdata/user_workflow_action_day.md) |
| `vw_device_user_language_map` | VIEW | - |  | [immdata/vw_device_user_language_map.md](immdata/vw_device_user_language_map.md) |
| `vw_user_native_language` | VIEW | - |  | [immdata/vw_user_native_language.md](immdata/vw_user_native_language.md) |
