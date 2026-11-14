"""Tests for the synthetic clinic seed generator.

Each seed version exists to drive one demo scenario, so these tests pin
exactly which month each version is allowed to change.
"""

import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "scripts"))

from generate_seeds import generate, write_seeds  # noqa: E402


def _by_id(version):
    return {a["appointment_id"]: a for a in generate(version)["appointments"]}


def _changed_months(version):
    v1, other = _by_id("v1"), _by_id(version)
    changed = [k for k in v1 if v1[k] != other.get(k)]
    return changed, {v1[k]["scheduled_at"][:7] for k in changed}


def test_v1_shape():
    t = generate("v1")
    assert len(t["providers"]) == 12
    statuses = {a["status"] for a in t["appointments"]}
    assert statuses == {"completed", "no_show", "canceled"}
    months = {a["scheduled_at"][:7] for a in t["appointments"]}
    assert min(months) == "2025-01" and max(months) == "2026-06"


def test_deterministic():
    assert generate("v1") == generate("v1")


def test_v2_only_restates_one_closed_month():
    v1, v2 = _by_id("v1"), _by_id("v2")
    changed, months = _changed_months("v2")
    assert changed
    assert months == {"2026-02"}
    assert all(v2[k]["status"] == "canceled" for k in changed)
    assert all(v1[k]["status"] == "completed" for k in changed)


def test_v1_open_only_changes_the_as_of_month():
    changed, months = _changed_months("v1-open")
    assert changed
    assert months == {"2026-06"}


def test_v2_drop_removes_one_provider_month():
    v1, drop = _by_id("v1"), _by_id("v2-drop")
    missing = [k for k in v1 if k not in drop]
    assert missing
    pairs = {(v1[k]["provider_id"], v1[k]["scheduled_at"][:7]) for k in missing}
    assert len(pairs) == 1 and next(iter(pairs))[1] == "2026-02"


def test_unknown_version_rejected():
    try:
        generate("v9")
    except ValueError:
        return
    raise AssertionError("expected ValueError")


def test_write_seeds_writes_three_csvs(tmp_path):
    write_seeds(generate("v1"), tmp_path)
    names = sorted(p.name for p in tmp_path.glob("*.csv"))
    assert names == ["appointments.csv", "clients.csv", "providers.csv"]
    header = (tmp_path / "appointments.csv").read_text().splitlines()[0]
    assert header == (
        "appointment_id,provider_id,client_id,scheduled_at,status,price_usd"
    )
