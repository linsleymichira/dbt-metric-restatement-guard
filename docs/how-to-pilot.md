# How to Pilot Restatement Monitoring

A short plan for trying this check on your own dbt marts before buying or building anything bigger.

## 1. Know What You're Looking For

The drift that hurts most in an established mart is a **restatement**: a number for a period that's already closed changes on a later run, and nobody is told. Row counts, freshness and schema all look fine, so standard tests and most monitors stay quiet. The person who notices is usually a customer whose new export doesn't match last week's.

## 2. Start Where the Customer Looks

Pick 3 to 5 numbers that customers or leaders see, then move to internal marts. Good first candidates:

1. **Rates whose inputs change status after the fact,** such as utilization or no-show rates, where a visit marked later as canceled moves a closed month. That's expected change, and it's the best test of whether the pilot can tell expected change from drift.
2. **Counts by status,** when statuses can be edited after the period ends.
3. **Money by month,** where refunds and late payments land after the close.

## 3. Choose the Lightest Tool That Fits

|Option|Cost|Setup|What it catches|
|---|---|---|---|
|dbt-native history plus test (this repo)|warehouse compute only|one incremental model and one test per mart|closed-period values that moved, exactly|
|Open-source dbt observability packages|free, plus warehouse compute|a dbt package, its own schema and run hooks|freshness, volume and anomaly monitors, test history|
|Paid data observability tools|quoted per table or by credits|vendor connection and alert tuning|broad anomaly coverage, lineage, incident triage|

For a pilot on a handful of metrics, start dbt-native. Packages and paid tools add tables, hooks and alert tuning, which is worth it only once the pilot shows the need is broader than restatements.

## 4. Separate Expected Change From Drift

- **Closing window.** The current period and the one before stay open, and only older periods are guarded. In this repo, that's `open_months`.
- **Late-arriving data.** A tolerance absorbs small trickle-in, and anything bigger gets a look. In this repo, that's `restatement_tolerance_pct`.
- **Approved restatements.** When a fix should change history, log it with the metric, periods, reason and approver, so the flag gets explained instead of silenced. The repo doesn't include that log yet. It's the first thing to add for real use.

## 5. Measure the Pilot After 30 Days

- **Restatements caught,** by metric and period.
- **Share explained,** meaning tied to late data, a status change or an approved fix. Aim to explain every flag within a day.
- **Unexplained restatements that reached a customer.** Aim for zero.
- **False alarms,** to tune the tolerance and closing window.
- **Added run time and warehouse cost,** so the check stays lighter than the problem.

If two closes go by with every restatement explained before anyone outside the team notices, widen the pilot to internal marts.
