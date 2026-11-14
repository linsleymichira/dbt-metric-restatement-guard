-- The metrics a customer would see: one row per provider per month.
-- Canceled visits never happened, so they leave the no-show denominator.
select
    provider_id,
    month_start,
    count(*) as appointments,
    count_if(status = 'completed') as completed_visits,
    count_if(status = 'no_show') as no_shows,
    round(
        count_if(status = 'no_show')
        / nullif(count(*) - count_if(status = 'canceled'), 0),
        4
    ) as no_show_rate,
    sum(iff(status = 'completed', price_usd, 0)) as revenue_usd
from {{ ref('stg_appointments') }}
group by provider_id, month_start
