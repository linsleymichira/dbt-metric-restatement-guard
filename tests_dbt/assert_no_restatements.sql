-- Fails when any closed-month metric moved between the two newest runs.
select * from {{ ref('metric_restatements') }}
