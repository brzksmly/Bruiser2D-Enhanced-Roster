#!/usr/bin/env python3
"""Offline package builder tests; no access to game or GitHub."""
import hashlib
import json
import re
import tempfile
import unittest
import zipfile
from pathlib import Path
from build_release import build, CONFIG, PREFIX, ROOT, SRC, VERSION, safe_sources, is_release_path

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

    def test_update_path_policy(self):
        for name in ("../data.win", "backups/receipt.json", "install-state.json", "logs/latest.txt",
                     "CustomBoxers/Keep.json", "resources/../test.ps1", "resources/CON.txt",
                     "resources/test.ps1:stream", "resources/test.ps1.", "resources\\test.ps1",
                     "resources/Examples/../../data.win"):
            with self.subTest(name=name):
                self.assertFalse(is_release_path(name))
        for name in ("README.txt", "Enhanced Roster.bat", "resources/UpdateInstaller.ps1",
                     "resources/Examples/Jake_Paul_Created.json", "CustomBoxers/How to add boxers.txt"):
            self.assertTrue(is_release_path(name))

    def test_new_dependencies_in_release(self):
        manifest = set(safe_sources())
        for name in ("MigrationCore.ps1", "UpdateInstaller.ps1", "UpdateInstallCore.ps1", "Test-MigrationUpdate.ps1"):
            self.assertIn(str(PREFIX / "resources" / name), manifest)

    def test_update_footer_wiring_and_minimum_width(self):
        archive, _ = build(self.out, "ExampleOwner/ExampleRepo", "v"+self.version)
        with zipfile.ZipFile(archive) as z:
            script = z.read(str(PREFIX / "resources/GuiLauncher.ps1")).decode("utf-8-sig")
            core = z.read(str(PREFIX / "resources/UpdateCore.ps1")).decode("utf-8-sig")
            self.assertIn("guiFooterUpdate.Add_Click", script)
            self.assertIn("else{Start-ModUpdateCheck}", script)
            self.assertIn("if($mode -eq 'Manual'){Start-ModUpdateInstall}", script)
            self.assertIn("Start-ModUpdateInstall -Automatic", script)
            self.assertIn("'Up to Date'", core)
            # Fixed left controls and right-anchored contact buttons must not
            # overlap when the 1180px reference client shrinks to 1084px.
            def bounds(control):
                match = re.search(r"Place-ModWidget \$footer \$"+re.escape(control)+r" (\d+) (\d+) (\d+) (\d+) ", script)
                self.assertIsNotNone(match, control)
                return tuple(map(int, match.groups()))
            version_x, version_y, version_w, version_h = bounds("script:guiVersionNote")
            btn_x, btn_y, btn_w, btn_h = bounds("script:guiFooterUpdate")
            title_x, _, title_w, _ = bounds("script:guiFooterTitle")
            social_x, _, _, _ = bounds("xButton")
            self.assertLessEqual(title_x+title_w, min(version_x, btn_x))
            self.assertLessEqual(version_y+version_h, btn_y)
            self.assertLessEqual(btn_y+btn_h, 65)
            self.assertLessEqual(max(version_x+version_w, btn_x+btn_w), social_x-(1180-1084))

    def test_structured_update_worker_packaging(self):
        archive, _ = build(self.out, "ExampleOwner/ExampleRepo", "v"+self.version)
        with zipfile.ZipFile(archive) as z:
            gui = z.read(str(PREFIX / "resources/GuiLauncher.ps1")).decode("utf-8-sig")
            core = z.read(str(PREFIX / "resources/UpdateCore.ps1")).decode("utf-8-sig")
            worker = z.read(str(PREFIX / "resources/UpdateCheck.ps1")).decode("utf-8-sig")
            tests = z.read(str(PREFIX / "resources/Test-UpdateCheck.ps1")).decode("utf-8-sig")
            self.assertIn("Start-ModUpdateCheckWorker", gui)
            self.assertIn("Receive-ModUpdateCheckWorker $script:guiUpdateJob", gui)
            self.assertNotIn("guiUpdateJob.process.ExitCode", gui)
            self.assertIn("Write-ModUpdateResultFile $ResultPath $result", worker)
            self.assertIn("[IO.File]::Move($partial,$Path)", core)
            self.assertIn("Read-ModUpdateResultFile $Job.resultPath", core)
            self.assertIn("Hidden worker result was not returned.", tests)

    def test_stable_archive(self):
        archive, _ = build(self.out)
        a = archive.read_bytes()
        b, _ = build(self.out)
        self.assertEqual(a, b.read_bytes())

if __name__ == "__main__":
    unittest.main(verbosity=2)
