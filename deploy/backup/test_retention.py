"""Synthetic tests for retention.classify (Phase 9B.4 Stage 5).

Run: python3 -m unittest deploy.backup.test_retention  (from repo root)
or:  python3 deploy/backup/test_retention.py
"""
import os
import sys
import unittest
from datetime import datetime, timedelta, timezone

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from retention import classify, TS_FORMAT  # noqa: E402


def name(dt):
    return dt.strftime(TS_FORMAT)


class TestRetention(unittest.TestCase):
    def setUp(self):
        self.now = datetime(2026, 12, 12, 12, 0, tzinfo=timezone.utc)

    def test_newest_always_kept_even_if_ancient(self):
        old = name(self.now - timedelta(days=4000))
        keep, delete = classify([old], self.now)
        self.assertEqual(keep, {old})
        self.assertEqual(delete, set())

    def test_daily_window(self):
        recent = name(self.now - timedelta(days=29))
        keep, _ = classify([recent, name(self.now)], self.now)
        self.assertIn(recent, keep)
        # Beyond the daily window, only first-of-week/month survive:
        # two sets 45d ago (same week+month): earliest kept, later deleted.
        base = self.now - timedelta(days=45)
        first, later = name(base), name(base + timedelta(hours=5))
        keep, delete = classify([first, later, name(self.now)], self.now)
        self.assertIn(first, keep)
        self.assertIn(later, delete)

    def test_weekly_first_of_week_kept(self):
        # Two sets in the same recent ISO week: earliest kept (also daily-kept anyway);
        # construct beyond daily window: 40d and 41d ago might share a week.
        base = self.now - timedelta(days=40)
        a, b = name(base), name(base + timedelta(hours=5))
        keep, _ = classify([a, b, name(self.now)], self.now)
        self.assertIn(a, keep)

    def test_monthly_first_kept_beyond_daily(self):
        # ~60 days ago, two sets in same month: earliest kept via monthly rule.
        m = (self.now - timedelta(days=65)).replace(day=5, hour=1, minute=0, second=0)
        a, b = name(m), name(m + timedelta(days=3))
        keep, delete = classify([a, b, name(self.now)], self.now)
        self.assertIn(a, keep)

    def test_unparseable_names_ignored(self):
        keep, delete = classify(["not-a-backup", name(self.now)], self.now)
        self.assertEqual(delete, set())
        self.assertEqual(keep, {name(self.now)})

    def test_empty(self):
        self.assertEqual(classify([], self.now), (set(), set()))


if __name__ == "__main__":
    unittest.main()
