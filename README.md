# dbt-metric-restatement-guard

**Published numbers should not move silently.**

Once a month is closed and its numbers are in a report, a later run that changes them is a restatement. Sometimes that's correct: late data arrived, or a bug was fixed. Often nobody notices, and the dashboard someone screenshotted last week no longer matches. Standard dbt tests check that data is valid today. They don't check that it's the same as yesterday.

The repo adds that check. Every `dbt build` appends the mart's values to a history table, and a test fails when a closed month's value moved between the two newest runs.

It's a demo on synthetic data: a fake clinic with providers, clients and about 18 months of appointments. It isn't a packaged library, and it hasn't run in production.

## Quickstart (About 10 Minutes)

1. Start a [Snowflake 30-day trial](https://signup.snowflake.com/).
2. In a Snowflake worksheet, run `create database RESTATEMENT_GUARD;`.
3. Install dbt. Either engine works (see [Tested With](#tested-with)).
4. Copy the block in `profiles.example.yml` into `~/.dbt/profiles.yml`, then fill in your account, user and password.
5. From the repo root, run:

```bash
python3 -m venv .venv
dbt deps
bash scripts/demo.sh
```

The last line should read `5 of 5 scenarios behaved as expected`. If your dbt isn't at `~/.local/bin/dbt`, run `DBT=$(which dbt) bash scripts/demo.sh`.

## What the Demo Shows

|Scenario|What changes|Guard|
|---|---|---|
|1. First run|Nothing to compare against|passes|
|2. Same data twice|Nothing|passes|
|3. Open month changed|June 2026, which is still open|passes|
|4. Closed month restated|Late cancellations backfilled into February 2026|**fails**|
|5. Provider-month vanished|One provider's February is dropped|**fails**|

Scenario 4 fails with the rows that moved:

```text
PREVIOUS_VALUE  LATEST_VALUE  PROVIDER_ID  MONTH_START  METRIC_NAME       PCT_CHANGE
30              26            P01          2026-02-01   COMPLETED_VISITS  -13.33
0.0323          0.037         P01          2026-02-01   NO_SHOW_RATE      14.55
3600            3120          P01          2026-02-01   REVENUE_USD       -13.33
24              23            P02          2026-02-01   COMPLETED_VISITS  -4.17
```

## How It Works

1. `fct_provider_month` holds appointments, completed visits, no-show rate and revenue per provider per month.
2. `metric_history` is incremental. Each run appends one row per provider, month and metric, stamped with the run's `invocation_id`.
3. `metric_restatements` compares the two newest runs for closed months only.
4. A row counts as restated when it moved past the tolerance, went from 0 to nonzero, went null or came back from null, or disappeared from either run.
5. `tests_dbt/assert_no_restatements.sql` fails when `metric_restatements` returns any rows. Query that model to see what moved.

The rules are covered by dbt unit tests in `models/monitoring/_monitoring.yml`.

## Variables

Set these in `dbt_project.yml` or with `--vars`.

|Variable|Default|Meaning|
|---|---|---|
|`restatement_tolerance_pct`|`0.5`|Percent a closed month may move before the test fails|
|`open_months`|`2`|The as-of month and the month before it may still change|
|`as_of_month`|`2026-06-01`|Pinned so the demo gives the same result every time|

In real use, `as_of_month` would come from the current date.

## Tested With

- dbt Fusion 2.0.9 on Snowflake
- dbt Core 1.12.7 with dbt-snowflake 1.12.5 on Python 3.13. Under Python 3.15, dbt Core 1.11 failed to import, so use 3.13 or earlier for Core.
- Python 3.15.2 for the seed generator, which uses only the standard library

To run the demo on dbt Core: `DBT=/path/to/core/dbt bash scripts/demo.sh`.

## Piloting It on Your Own Marts

See [docs/how-to-pilot.md](docs/how-to-pilot.md).

## License

See [LICENSE](LICENSE).
