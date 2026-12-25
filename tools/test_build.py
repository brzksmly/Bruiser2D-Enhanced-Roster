#!/usr/bin/env python3
"""Offline package builder tests; no access to game or GitHub."""
import hashlib
import json
import tempfile
import unittest
import zipfile
from pathlib import Path
from build_release import build, CONFIG, PREFIX, ROOT, SRC, VERSION, safe_sources

class ReleaseBuildTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.out = Path(self.temp.name)
        self.version = (SRC / VERSION).read_text(encoding="utf-8-sig").strip()

    def test_offline_build(self):
        archive, checksum = build(self.out)
        with zipfile.ZipFile(archive) as z:
            self.assertIsNone(z.testzip())
            self.assertEqual(z.namelist(), safe_sources())
            self.assertEqual(json.loads(z.read(CONFIG).decode("utf-8-sig"))["repository"], "")
            self.assertIn(str(PREFIX / "README.txt"), z.namelist())
            self.assertIn(str(PREFIX / "Enhanced Roster.bat"), z.namelist())
            self.assertTrue(all(n.startswith(str(PREFIX)+"/") for n in z.namelist()))
            self.assertEqual([n for n in z.namelist() if "/CustomBoxers/" in n], [str(PREFIX / "CustomBoxers/How to add boxers.txt")])
        self.assertEqual(checksum.read_text().split()[0], hashlib.sha256(archive.read_bytes()).hexdigest())

    def test_github_config(self):
        archive, checksum = build(self.out, "ExampleOwner/ExampleRepo", "v"+self.version)
        with zipfile.ZipFile(archive) as z:
            self.assertEqual(json.loads(z.read(CONFIG).decode("utf-8-sig"))["repository"], "ExampleOwner/ExampleRepo")
        self.assertEqual(json.loads((SRC / CONFIG).read_text(encoding="utf-8-sig"))["repository"], "")

    def test_wrong_tag(self):
        with self.assertRaises(ValueError):
            build(self.out, "ExampleOwner/ExampleRepo", "v999.0.0")

    def test_invalid_repo(self):
        for repo in ("https://github.com/owner/repo", "owner/../repo", "owner/..", "owner/repo?x=1"):
            with self.subTest(repo=repo), self.assertRaises(ValueError):
                build(self.out, repo)

    def test_stable_archive(self):
        archive, _ = build(self.out)
        a = archive.read_bytes()
        b, _ = build(self.out)
        self.assertEqual(a, b.read_bytes())

if __name__ == "__main__":
    unittest.main(verbosity=2)
