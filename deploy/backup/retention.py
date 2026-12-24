#!/usr/bin/env python3
"""GFS retention for Abashyaka backup sets (Phase 9B.4, founder decision D5).

Policy defaults (production): keep daily sets for 30 days, the first set of
each ISO week for 12 weeks, and the first set of each month for 12 months.
The newest set is ALWAYS kept, regardless of age classification, so cleanup
can never delete the last verified recoverable backup.

Operates on directory names shaped like the backup engine's output:
YYYYMMDDTHHMMSSZ (UTC). Dry-run by default; pass --apply to delete.
Used for local sets now; the same classifier drives remote pruning at 9B.8
(see offsite_upload.py --prune-gfs).
"""
import argparse
import os
import shutil
import sys
from datetime import datetime, timedelta, timezone

TS_FORMAT = "%Y%m%dT%H%M%SZ"


def parse_ts(name):
    try:
        return datetime.strptime(name, TS_FORMAT).replace(tzinfo=timezone.utc)
    except ValueError:
        return None


def classify(names, now, daily_days=30, weekly_weeks=12, monthly_months=12):
    """Return (keep, delete) name sets for the given backup timestamps."""
    parsed = {}
    for n in names:
        ts = parse_ts(n)
        if ts is not None:
            parsed[n] = ts
    if not parsed:
        return set(), set()
    keep = set()
    newest = max(parsed, key=lambda n: parsed[n])
    keep.add(newest)  # invariant: never delete the last recoverable set

    daily_cutoff = now - timedelta(days=daily_days)
    weekly_cutoff = now - timedelta(weeks=weekly_weeks)
    monthly_cutoff = now - timedelta(days=monthly_months * 31)

    # Monthly: first (earliest) set of each month within the window.
    by_month = {}
    for n, ts in parsed.items():
        by_month.setdefault(ts.strftime("%Y-%m"), []).append((ts, n))
    for month, items in by_month.items():
        ts, n = min(items)
        if ts >= monthly_cutoff:
            keep.add(n)

    # Weekly: first set of each ISO week within the window.
    by_week = {}
    for n, ts in parsed.items():
        iso = ts.isocalendar()
        by_week.setdefault((iso[0], iso[1]), []).append((ts, n))
    for week, items in by_week.items():
        ts, n = min(items)
        if ts >= weekly_cutoff:
            keep.add(n)

    # Daily: every set inside the daily window.
    for n, ts in parsed.items():
        if ts >= daily_cutoff:
            keep.add(n)

    return keep, set(parsed) - keep


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("root", help="backup root directory")
    ap.add_argument("--apply", action="store_true", help="delete classified sets (default: dry-run)")
    ap.add_argument("--daily-days", type=int, default=30)
    ap.add_argument("--weekly-weeks", type=int, default=12)
    ap.add_argument("--monthly-months", type=int, default=12)
    args = ap.parse_args(argv)

    if not os.path.isdir(args.root):
        print(f"retention: root not found: {args.root}", file=sys.stderr)
        return 2
    names = [n for n in os.listdir(args.root)
             if os.path.isdir(os.path.join(args.root, n)) and not n.startswith(".")]
    now = datetime.now(timezone.utc)
    keep, delete = classify(names, now, args.daily_days, args.weekly_weeks, args.monthly_months)
    print(f"sets={len(names)} keep={len(keep)} delete={len(delete)} apply={args.apply}")
    for n in sorted(delete):
        print(f"DELETE {n}")
        if args.apply:
            shutil.rmtree(os.path.join(args.root, n))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
