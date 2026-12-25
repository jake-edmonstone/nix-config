"""Timing-independent checks for the PTY benchmark harness."""
import random
import unittest

import run


class LaunchOrderTests(unittest.TestCase):
    def test_balanced_per_case(self):
        for rounds in (1, 2, 5, 12):
            for seed in range(10):
                modes = ["baseline", "nvim"]
                orders = list(run.launch_orders(modes, rounds, random.Random(seed), warmup=True))
                self.assertEqual([measured for measured, _ in orders], [False] + [True] * rounds)
                measured = [order for keep, order in orders if keep]
                for first, second in zip(measured[::2], measured[1::2]):
                    self.assertEqual(first, second[::-1])
                self.assertEqual(orders, list(run.launch_orders(modes, rounds, random.Random(seed), True)))

    def test_no_warmup_single_mode(self):
        self.assertEqual(list(run.launch_orders(["nvim"], 2, random.Random(0))),
                         [(True, ["nvim"]), (True, ["nvim"])])


class PairTests(unittest.TestCase):
    def test_missing_trials_and_repeated_events(self):
        def row(number, mode, *values):
            return dict(round=number, mode=mode, metrics={"ms": values, "ready.files": [1]})

        rows = [
            row(1, "baseline", 10), row(1, "nvim", 9, 11, 99),
            row(2, "nvim", 3), row(3, "baseline", 50),
            row(4, "nvim", 1), row(4, "baseline", 5),
            {"mode": "nvim", "metrics": {"ms": [0]}},
        ]
        self.assertEqual(run.paired_deltas(rows, "baseline"), {"ms": [1, -4]})
