"""Test regression decisions with fixed samples, independent of CPU speed."""

import io
import unittest
from unittest.mock import patch

from compare_parser import measure, report


class ParserComparisonTest(unittest.TestCase):
    def compare(self, *times):
        before = [{"mixed": 100}] * 3
        after = [{"mixed": value} for value in times]
        with patch.dict("os.environ", GITHUB_STEP_SUMMARY=""):
            with patch("sys.stdout", new_callable=io.StringIO) as log:
                report("base", before, after)
                return log.getvalue()

    def test_one_outlier_does_not_warn(self):
        self.assertNotIn("::warning::", self.compare(100, 400, 101))

    def test_median_slowdown_warns_without_blocking(self):
        self.assertIn("::warning::", self.compare(130, 125, 132))

    def test_repeated_slowdown_fails(self):
        with self.assertRaisesRegex(SystemExit, "mixed"):
            self.compare(126, 128, 130)

    def test_changed_token_with_same_count_fails_even_if_faster(self):
        results = [
            '{"mixed":{"us":100,"tokens":[[["SDK","Kit"]]]}}',
            '{"mixed":{"us":20,"tokens":[[["SDK"]]]}}',
        ]
        with patch("subprocess.check_output", side_effect=results):
            with self.assertRaisesRegex(SystemExit, "outputs differ"):
                measure("base", "candidate")
