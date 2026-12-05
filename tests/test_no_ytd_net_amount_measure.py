"""konsolidat#302: the Measure ytd_net_amount is now cumulative_balance.

The dbt column gold_ytd_trial_balance.ytd_net_amount keeps its name (it is a
true within-year YTD). The workbook generator and the shipped workbook must not
name the old Measure in a K.EPM formula. scripts/build_consolidation_report.py
is not checked: konsolidat#415 deletes it.
"""
import os
import unittest
import zipfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))


class TestRenamedMeasure(unittest.TestCase):
    def test_workbook_generator_reads_the_renamed_measure(self):
        rel = "scripts/build_pnl_excel.py"
        with open(os.path.join(ROOT, rel), encoding="utf-8") as fh:
            self.assertNotIn("ytd_net_amount", fh.read(), rel)

    def test_shipped_pnl_workbook_has_no_old_measure_name(self):
        with zipfile.ZipFile(os.path.join(ROOT, "excel", "Open_EPM_PnL.xlsx")) as z:
            xml = [z.read(n) for n in z.namelist() if n.endswith(".xml")]
        self.assertEqual(sum(x.count(b"ytd_net_amount") for x in xml), 0)
        self.assertGreater(sum(x.count(b"cumulative_balance") for x in xml), 0)


if __name__ == "__main__":
    unittest.main()
