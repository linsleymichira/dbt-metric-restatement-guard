#!/usr/bin/env bash
# Runs the five restatement scenarios and checks each outcome.
# Exits non-zero if any scenario behaves differently from what it should.
set -uo pipefail
cd "$(dirname "$0")/.."

DBT="${DBT:-$HOME/.local/bin/dbt}"
PY="${PY:-.venv/bin/python}"
LOG_DIR="logs/demo"
mkdir -p "$LOG_DIR"
passed=0

load() {
    # Regenerate the seed CSVs for one version and load them.
    "$PY" scripts/generate_seeds.py --version "$1" --out seeds/ >/dev/null
    "$DBT" seed --full-refresh >"$LOG_DIR/seed-$1.log" 2>&1
}

build() {
    # Build everything except the guard, then run the guard on its own,
    # so the exit code below is the guard's alone.
    "$DBT" build --exclude assert_no_restatements "$@" >"$LOG_DIR/build.log" 2>&1 \
        || { echo "build failed, see $LOG_DIR/build.log"; exit 2; }
    "$DBT" test --select assert_no_restatements --store-failures >"$LOG_DIR/guard.log" 2>&1
    local code=$?
    # dbt exits 0 when the selected test does not exist, so a missing guard
    # would read as a pass. Stop unless the log shows the guard actually ran.
    # Match a result line: the "does not match any enabled nodes" warning
    # also names the test. Fusion prints "Passed test  schema.name",
    # dbt Core prints "1 of 1 PASS name" or "1 of 1 FAIL 12 name".
    local fusion="(Passed|Failed) +test +([A-Za-z0-9_]+\.)?assert_no_restatements"
    local core="[0-9]+ of [0-9]+ (PASS|FAIL|ERROR)( [0-9]+)? +assert_no_restatements"
    grep -Eq "$fusion|$core" "$LOG_DIR/guard.log" \
        || { echo "guard did not run, see $LOG_DIR/guard.log"; exit 3; }
    return "$code"
}

check() {
    # $1 scenario name, $2 expected guard result (pass or fail), $3 actual exit code
    local got="pass"
    [ "$3" -ne 0 ] && got="fail"
    if [ "$got" = "$2" ]; then
        echo "ok    $1 (guard: $got)"
        passed=$((passed + 1))
    else
        echo "WRONG $1 (guard: $got, expected $2)"
    fi
}

# 1. Fresh history, first run: nothing to compare, so the guard passes.
load v1
build --full-refresh; check "1 first run" pass $?

# 2. Same data again: nothing moved.
load v1
build; check "2 same data twice" pass $?

# 3. Only June 2026 changed, and June is still open.
load v1-open
build; check "3 open month changed" pass $?

# 4. February 2026 restated: the guard fails and shows what moved.
load v2
build; code=$?; check "4 closed month restated" fail $code
"$DBT" show --select metric_restatements --limit 5 >"$LOG_DIR/show-v2.log" 2>&1
if [ "$code" -ne 0 ] && ! grep -qi "previous_value" "$LOG_DIR/show-v2.log"; then
    echo "WRONG 4 output is missing previous_value"
    passed=$((passed - 1))
fi

# 5. Reset to v1, then drop one provider's February: a provider-month vanishes.
load v1
build >/dev/null
load v2-drop
build; check "5 provider-month vanished" fail $?

echo "$passed of 5 scenarios behaved as expected"
# Leave the seeds at the baseline for whoever runs the project next.
"$PY" scripts/generate_seeds.py --version v1 --out seeds/ >/dev/null
[ "$passed" -eq 5 ]
