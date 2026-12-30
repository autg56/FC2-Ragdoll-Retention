"""Source-only checks. Run from the repository root without game files."""

import hashlib
import re
import unittest
from unittest.mock import patch

from tools import build


class BuildTests(unittest.TestCase):
    def setUp(self):
        self.source = build.SOURCE.read_text(encoding="utf-8")

    def test_source_has_only_unresolved_checks(self):
        markers = build.MARKER.findall(self.source)
        self.assertEqual(len(markers), 26)
        self.assertEqual(len({int(site, 16) for site, _, _ in markers}), 26)
        for line in self.source.splitlines():
            if re.search(r'^(?:probe|watch)\("|==bytes\("', line):
                self.assertRegex(line, build.MARKER)
            self.assertNotRegex(line, r'"[a-fA-F0-9]{16,}"')

    def test_unrecognized_image_is_rejected(self):
        with self.assertRaisesRegex(ValueError, "Unsupported"):
            build.render(self.source, b"unsupported image")

    def test_synthetic_section_and_crlf(self):
        data = bytes(0x400) + bytes(range(256))
        source = "{{sig:0x100a:2:X}}\n" * 26
        with patch.object(build, "ENGINE_SHA256", hashlib.sha256(data).hexdigest()):
            self.assertTrue(build.render(source, data).startswith(b"0A0B\r\n" * 26))
            for broken in (source[:-3], source.replace("100a", "2000"), source + "{{sig:bad}}"):
                with self.assertRaises(ValueError):
                    build.render(broken, data)


if __name__ == "__main__":
    unittest.main()
