from hashlib import sha256
from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parent.parent
# The Cashel Studio Source License 1.0, the same file Cashel Studio's own source carries.
LICENCE = "e7bcbc7b75cfcd5699afb96e116732129de7847a554914672ac17a481ed878bb"


class Licence(unittest.TestCase):
    def test_the_licence_is_the_approved_text(self):
        text = (ROOT / "LICENSE").read_bytes().replace(b"\r\n", b"\n")
        self.assertEqual(sha256(text).hexdigest(), LICENCE)

    def test_people_are_pointed_at_the_terms(self):
        for page in ("README.md", "CONTRIBUTING.md"):
            text = (ROOT / page).read_text(encoding="utf-8")
            self.assertIn("](LICENSE)", text, page)
            self.assertIn("](NOTICE)", text, page)

    def test_cashels_own_plugins_are_covered(self):
        notice = " ".join((ROOT / "NOTICE").read_text(encoding="utf-8").split())
        self.assertIn("the plugins in a first-party folder", notice)
        self.assertIn("LICENSE replaces any line in this repository that calls one of these plugins proprietary", notice)


if __name__ == "__main__":
    unittest.main()
