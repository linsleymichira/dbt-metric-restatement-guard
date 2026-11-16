{{ config(materialized='incremental') }}
-- Append-only log: every dbt run adds one row per provider, month and metric.
-- Comparing two runs is how a silent restatement becomes visible.
-- UNPIVOT needs one shared type, so every metric becomes number(18, 4) first.
with mart as (
    select
        provider_id,
        month_start,
        cast(appointments as number(18, 4)) as appointments,
        cast(completed_visits as number(18, 4)) as completed_visits,
        cast(no_show_rate as number(18, 4)) as no_show_rate,
        cast(revenue_usd as number(18, 4)) as revenue_usd
    from {{ ref('fct_provider_month') }}
)

select
    '{{ invocation_id }}' as run_id,
    current_timestamp() as run_at,
    provider_id,
    month_start,
    metric_name,
    metric_value
from mart
unpivot (
    metric_value for metric_name in (appointments, completed_visits, no_show_rate, revenue_usd)
)
