-- One row per appointment, typed, with the month it belongs to.
select
    appointment_id,
    provider_id,
    client_id,
    cast(scheduled_at as timestamp_ntz) as scheduled_at,
    cast(date_trunc('month', cast(scheduled_at as timestamp_ntz)) as date) as month_start,
    status,
    price_usd
from {{ ref('appointments') }}
