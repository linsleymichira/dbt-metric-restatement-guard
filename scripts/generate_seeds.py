"""Generate a synthetic clinic as dbt seed CSVs.

Four versions drive the demo scenarios:

- v1:       the baseline, January 2025 through June 2026.
- v1-open:  v1 with some June 2026 visits canceled. June is an open month,
            so the restatement test should not fire.
- v2:       v1 with late cancellations backfilled into February 2026, a
            closed month. The restatement test should fire.
- v2-drop:  v1 with one provider's February 2026 appointments removed,
            so a provider-month disappears from the mart.

Usage: python scripts/generate_seeds.py --version v1 --out seeds/
"""

import argparse
import csv
import random
from datetime import date, datetime, timedelta
from pathlib import Path

VERSIONS = ("v1", "v1-open", "v2", "v2-drop")
MONTHS = [(2025, m) for m in range(1, 13)] + [(2026, m) for m in range(1, 7)]
SPECIALTIES = ("primary care", "nutrition", "behavioral health", "physical therapy")
PRICES = {
    "primary care": 150,
    "nutrition": 120,
    "behavioral health": 175,
    "physical therapy": 110,
}
STATUS_WEIGHTS = (("completed", 0.80), ("no_show", 0.10), ("canceled", 0.10))
COLUMNS = {
    "providers": ["provider_id", "provider_name", "specialty"],
    "clients": ["client_id", "signup_date"],
    "appointments": [
        "appointment_id",
        "provider_id",
        "client_id",
        "scheduled_at",
        "status",
        "price_usd",
    ],
}


def _baseline(seed):
    rng = random.Random(seed)
    providers = [
        {
            "provider_id": f"P{i:02d}",
            "provider_name": f"Provider {i:02d}",
            "specialty": SPECIALTIES[i % len(SPECIALTIES)],
        }
        for i in range(1, 13)
    ]
    clients = [
        {
            "client_id": f"C{i:04d}",
            "signup_date": (
                date(2024, 6, 1) + timedelta(days=rng.randrange(0, 700))
            ).isoformat(),
        }
        for i in range(1, 801)
    ]
    statuses = [s for s, _ in STATUS_WEIGHTS]
    weights = [w for _, w in STATUS_WEIGHTS]
    appointments = []
    for year, month in MONTHS:
        for p in providers:
            for _ in range(rng.randint(25, 40)):
                start = datetime(year, month, rng.randint(1, 28), rng.randint(8, 17))
                appointments.append(
                    {
                        "appointment_id": f"A{len(appointments) + 1:06d}",
                        "provider_id": p["provider_id"],
                        "client_id": rng.choice(clients)["client_id"],
                        "scheduled_at": start.isoformat(sep=" "),
                        "status": rng.choices(statuses, weights)[0],
                        "price_usd": PRICES[p["specialty"]],
                    }
                )
    return {"providers": providers, "clients": clients, "appointments": appointments}


def _cancel_share(appointments, month, share, rng):
    """Return copies with `share` of a month's completed visits canceled."""
    out = []
    for a in appointments:
        a = dict(a)
        is_target = a["scheduled_at"].startswith(month) and a["status"] == "completed"
        if is_target and rng.random() < share:
            a["status"] = "canceled"
        out.append(a)
    return out


def generate(version, seed=42):
    """Build all three tables for one seed version."""
    if version not in VERSIONS:
        raise ValueError(f"version must be one of {VERSIONS}, got {version!r}")
    tables = _baseline(seed)
    appts = tables["appointments"]
    if version == "v1-open":
        appts = _cancel_share(appts, "2026-06", 0.05, random.Random(seed + 2))
    elif version == "v2":
        appts = _cancel_share(appts, "2026-02", 0.08, random.Random(seed + 1))
    elif version == "v2-drop":
        appts = [
            a
            for a in appts
            if not (
                a["provider_id"] == "P03" and a["scheduled_at"].startswith("2026-02")
            )
        ]
    return {**tables, "appointments": appts}


def write_seeds(tables, out_dir):
    """Write each table to <out_dir>/<name>.csv."""
    out_dir = Path(out_dir)
    out_dir.mkdir(parents=True, exist_ok=True)
    for name, rows in tables.items():
        with open(out_dir / f"{name}.csv", "w", newline="") as handle:
            writer = csv.DictWriter(handle, fieldnames=COLUMNS[name])
            writer.writeheader()
            writer.writerows(rows)


def main():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--version", choices=VERSIONS, required=True)
    parser.add_argument("--out", default="seeds")
    args = parser.parse_args()
    tables = generate(args.version)
    write_seeds(tables, args.out)
    print(f"{args.version}: {len(tables['appointments'])} appointments -> {args.out}")


if __name__ == "__main__":
    main()
