"""Run the Bridge for Photoshop's script tests, which are written for Node.

Photoshop's scripts are JavaScript, so their tests are too
(photoshop_bridge.test.js, against the stand-in Photoshop in
photoshop_standin.js). This runs them with the other checks.
"""
from pathlib import Path
import shutil
import subprocess
import unittest

HERE = Path(__file__).resolve().parent


@unittest.skipUnless(shutil.which("node"), "the Photoshop bridge's tests need Node.js")
class PhotoshopBridge(unittest.TestCase):
    def test_scripts_pass_against_the_stand_in_photoshop(self):
        run = subprocess.run(["node", "--test", str(HERE / "photoshop_bridge.test.js")],
                             cwd=HERE.parent, capture_output=True, text=True, timeout=300, check=False)
        self.assertEqual(run.returncode, 0, run.stdout[-6000:] + run.stderr[-2000:])


if __name__ == "__main__":
    unittest.main()
