{{ config(materialized='view') }}
-- Closed-month values that changed between the two newest runs.
-- An empty result means every published number held still.
with runs as (
    select
        run_id,
        max(run_at) as run_at
    from {{ ref('metric_history') }}
    group by run_id
),

ranked as (
    select
        run_id,
        row_number() over (order by run_at desc) as run_rank
    from runs
),

latest as (
    select h.*
    from {{ ref('metric_history') }} as h
    inner join ranked as r on h.run_id = r.run_id and r.run_rank = 1
),

previous as (
    select h.*
    from {{ ref('metric_history') }} as h
    inner join ranked as r on h.run_id = r.run_id and r.run_rank = 2
),

compared as (
    select
        p.metric_value as previous_value,
        l.metric_value as latest_value,
        coalesce(l.provider_id, p.provider_id) as provider_id,
        coalesce(l.month_start, p.month_start) as month_start,
        coalesce(l.metric_name, p.metric_name) as metric_name,
        l.provider_id is null as missing_from_latest,
        p.provider_id is null as missing_from_previous,
        round(
            (l.metric_value - p.metric_value)
            / nullif(abs(p.metric_value), 0)
            * 100,
            2
        ) as pct_change
    from latest as l
    full outer join previous as p
        on
            l.provider_id = p.provider_id
            and l.month_start = p.month_start
            and l.metric_name = p.metric_name
)

select *
from compared
-- Only closed months count: the as-of month and the months just
-- before it may still change.
where
    month_start
    < dateadd(
        month, -({{ var('open_months') }} - 1), '{{ var("as_of_month") }}'::date
    )
    -- With a single run there is nothing to compare against.
    and exists (
        select 1 from ranked
        where ranked.run_rank = 2
    )
    and (
        abs(pct_change) > {{ var('restatement_tolerance_pct') }}
        or missing_from_latest
        or missing_from_previous
        or (latest_value is null and previous_value is not null)
        or (latest_value is not null and previous_value is null)
        or (previous_value = 0 and latest_value <> 0)
    )
