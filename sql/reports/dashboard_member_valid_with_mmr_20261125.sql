-- T144 可挂板 Dataset SQL：有效会员数 + 人民币 MMR
-- 原看板 SQL 原样包进 member；只加 LEFT JOIN raw_mmr（已按 exchangerates 折 CNY，不含 1.09211 港币系数）
-- event_datetime、六个英文名、全历史均不动；MMR 缺桶留空不填 0；Chart 里 MMR(CNY) 勿再 SUM。
WITH member AS (
    select stat_date as event_datetime, native_language,
    sum(if(subscriptiontype IN ('monthly','onetime_dogpay_monthly'),valid_member_cnt,0)) monthly_cnt,
    sum(if(subscriptiontype IN ('yearly','onetime_dogpay_yearly','onetime_yearly'),valid_member_cnt,0)) yearly_cnt,
    sum(if(subscriptiontype IN ('max_monthly','onetime_dogpay_max_monthly'),valid_member_cnt,0)) max_monthly_cnt,
    sum(if(subscriptiontype IN ('max_yearly','onetime_dogpay_max_yearly','onetime_max_yearly'),valid_member_cnt,0)) max_yearly_cnt,
    sum(if(subscriptiontype IN ('onetime_family','family'),valid_member_cnt,0)) family_cnt,
    sum(if(subscriptiontype = 'two_yearly',valid_member_cnt,0)) two_yearly_cnt
    from ads_member_valid_daily_snapshot
    group by event_datetime, native_language
),
mmr AS (
    select stat_dt, native_language,
           cast(sum(raw_mmr) as decimal(18,2)) as mmr_cny
    from imm_daily_mmr_by_language
    group by stat_dt, native_language
)
select m.event_datetime, m.native_language,
       m.monthly_cnt, m.yearly_cnt, m.max_monthly_cnt,
       m.max_yearly_cnt, m.family_cnt, m.two_yearly_cnt,
       mmr.mmr_cny as "MMR(CNY)"
from member m
left join mmr on m.event_datetime = mmr.stat_dt and m.native_language = mmr.native_language
