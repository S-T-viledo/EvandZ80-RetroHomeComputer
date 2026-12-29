"""Run all emulator hardware tests with clean output."""
import sys
import unittest
from pathlib import Path

# Ensure the project root is importable.
sys.path.insert(0, str(Path(__file__).resolve().parents[2]))

out = Path(__file__).resolve().parents[2] / "tmp_emu_results.txt"
with out.open("w", encoding="utf-8") as fh:
    loader = unittest.defaultTestLoader
    suite = loader.loadTestsFromNames([
        "emulator.tests.test_gal_decode",
        "emulator.tests.test_boot",
        "emulator.tests.test_devices",
    ])
    runner = unittest.TextTestRunner(stream=fh, verbosity=2)
    result = runner.run(suite)

print("RESULTS_WRITTEN", out)
sys.exit(0 if result.wasSuccessful() else 1)


