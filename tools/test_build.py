#!/usr/bin/env python3
"""Offline package builder tests; no access to game or GitHub."""
import hashlib
import json
import math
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
                     "CustomBoxers/Keep.json", "starter-boxers-v1.flag", "resources/../test.ps1", "resources/CON.txt",
                     "resources/test.ps1:stream", "resources/test.ps1.", "resources\\test.ps1",
                     "resources/Examples/../../data.win"):
            with self.subTest(name=name):
                self.assertFalse(is_release_path(name))
        for name in ("README.txt", "Enhanced Roster.bat", "resources/UpdateInstaller.ps1",
                     "resources/Examples/Jake_Paul_Created.json", "CustomBoxers/How to add boxers.txt"):
            self.assertTrue(is_release_path(name))

    def test_new_dependencies_in_release(self):
        manifest = set(safe_sources())
        for name in ("MigrationCore.ps1", "UpdateInstaller.ps1", "UpdateInstallCore.ps1", "Test-MigrationUpdate.ps1", "StarterBoxers.ps1", "Test-StarterBoxers.ps1", "Test-CareerCompatibility.ps1", "GameBackup.ps1", "HolidayCore.ps1", "HolidayTab.ps1", "HolidayPatch.cs", "HolidayPack.txt", "Test-HolidayPack.ps1", "CareerTools.ps1", "CheatsTab.ps1", "Test-CareerTools.ps1", "LauncherAsk.ps1"):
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
            self.assertIn("https://www.paypal.com/donate/?hosted_button_id=PP5MB3JT6SMF4", script)
            self.assertLessEqual(title_x+title_w, min(version_x, btn_x))
            self.assertLessEqual(version_y+version_h, btn_y)
            self.assertLessEqual(btn_y+btn_h, 65)
            self.assertLessEqual(max(version_x+version_w, btn_x+btn_w), social_x-(1180-1084))

    def test_no_popup_windows(self):
        # Allowed: no launcher window exists yet or any more, or the standalone creator window.
        allowed = {"GuiBootstrap.ps1", "UpdateInstaller.ps1", "BoxerCreator.ps1"}
        for path in (SRC / PREFIX / "resources").glob("*.ps*1"):
            if path.name in allowed or path.name.startswith("Test-"):
                continue
            text = path.read_text(encoding="utf-8-sig")
            self.assertNotIn("MessageBox]::Show", text, path.name)
            for line in text.splitlines():
                if ".ShowDialog(" in line:
                    self.assertTrue("$form.ShowDialog()" in line or "$d.ShowDialog" in line or "$dlg.ShowDialog" in line or "$dialog.ShowDialog" in line, path.name + ": " + line.strip())

    def test_navigation_fits_smallest_window(self):
        script = (SRC / PREFIX / "resources/GuiLauncher.ps1").read_text(encoding="utf-8-sig")
        nav = [(label, int(x), int(w)) for label, x, w in re.findall(r"label='([^']+)';x=(\d+);w=(\d+)\}", script)]
        self.assertEqual([n[0] for n in nav], ["Overview", "Roster", "Custom Roster++", "Create Boxer", "Game & Updates", "Cheats"])
        for a, b in zip(nav, nav[1:]):
            self.assertLessEqual(a[1]+a[2], b[1])
        cmd = int(re.search(r"Place-ModWidget \$form \$cmd (\d+) ", script).group(1))
        self.assertLessEqual(nav[-1][1]+nav[-1][2], cmd-(1180-1084))
        rows = [(int(y), int(h), n) for y, h, n in re.findall(r"Add-ModOverviewRow \$overview (\d+) (\d+) '([^']+)'", script)]
        self.assertEqual([r[2] for r in rows], ["Enhanced Roster", "Career Mode", "Custom Roster++", "Create Boxer", "Folder Import", "Game & Updates", "Cheats"])
        for a, b in zip(rows, rows[1:]):
            self.assertEqual(a[0]+a[1]+6, b[0])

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

    def test_json_profiles_and_counts(self):
        resources = SRC / PREFIX / "resources"
        def read(name):
            return json.loads((resources / name).read_text(encoding="utf-8-sig"),
                              parse_constant=lambda value: self.fail("Invalid JSON constant: "+value))
        for f in resources.rglob("*.json"):
            with self.subTest(file=f.name):
                read(f.relative_to(resources))
        template = read("creator-template.json")
        base = read("Tae_Real_Boxers_60.json")
        self.assertEqual(len(base), 60)
        self.assertEqual(len({row["nameID"].casefold() for row in base}), 60)
        self.assertEqual(len(read("roster-names.json")), 116)
        self.assertEqual(len(read("career-roster-default.json")["customFighters"]), 89)
        self.assertEqual(len(read("elite-fighters.json")["elite"]), 30)
        examples = [read("Examples/Jake_Paul_Created.json"), read("Examples/Kimbo_Slice_Created.json"),
                    read("Examples/Santa_Claus.json"), read("Examples/The_Grinch.json")]
        self.assertEqual([r["nameID"] for r in examples], ["Jake Paul (Created)", "Kimbo Slice (Created)", "Santa Claus", "The Grinch"])
        self.assertFalse({r["nameID"].casefold() for r in examples} & {r["nameID"].casefold() for r in base})
        for r in examples:
            self.assertEqual([r[k] for k in ("wins", "losses", "draws", "fightsCount")], [0]*4)
            self.assertNotIn("customID", r)
        # Use the same declared integer bounds as the native loader. Numeric
        # strings, booleans, fractional integer values and malformed arrays fail.
        loader = (resources / "BoxerFolder.ps1").read_text(encoding="utf-8-sig")
        integer_table = loader.split("$integerLimits=@{", 1)[1].split("}", 1)[0]
        limits = [(key, int(lo), int(hi)) for key,lo,hi in re.findall(r"(\w+)=@\((-?\d+),(-?\d+)\)", integer_table)]
        self.assertGreaterEqual(len(limits), 40)
        def number(n, lo, hi, integer=False):
            self.assertIn(type(n), (int, float))
            self.assertTrue(math.isfinite(n) and lo <= n <= hi)
            if integer:
                self.assertEqual(n, math.floor(n))
        required = set(template)-{"hotHeadedScore","customID"}
        for row in [template, *base, *examples]:
            with self.subTest(profile=row["nameID"]):
                self.assertTrue(required <= set(row) <= required|{"hotHeadedScore","customID"})
                self.assertTrue(row["nameID"].strip() and len(row["nameID"]) <= 80)
                for key,lo,hi in limits:
                    number(row[key],lo,hi,True)
                for key,lo,hi in [("boxingIQ",0,25),("height",-0.04,0.15),("weight",200,200),("purse",0,1e9)]:
                    number(row[key],lo,hi)
                if "hotHeadedScore" in row:
                    number(row["hotHeadedScore"],0,100)
                self.assertEqual(len(row["skill"]),6)
                for v in row["skill"]:
                    number(v,0,25)
                self.assertEqual(len(row["belt"]),4)
                for v in row["belt"]:
                    number(v,-1,3,True)
                self.assertEqual(len(row["vitals"]),7)
                for pair in row["vitals"]:
                    self.assertEqual(len(pair),2)
                    for v in pair:
                        number(v,0,100)
                self.assertEqual(len(row["contraband"]),4)
                for v in [*row["contraband"],row["earlyKO"],row["onPeds"]]:
                    self.assertIs(type(v),bool)

    def test_all_release_resources_and_script_dependencies(self):
        manifest = set(safe_sources())
        root = SRC / PREFIX
        actual = {f.relative_to(SRC).as_posix() for f in root.rglob("*") if f.is_file()}
        self.assertEqual(actual, manifest)
        for f in (root / "resources").glob("*.ps*"):
            script = f.read_text(encoding="utf-8-sig")
            for dependency in re.findall(r"Join-Path \$PSScriptRoot '([^']+\.(?:ps1|psm1|json|txt|cs|bat|ico|png))'", script, re.I):
                dependency = dependency.replace("\\","/")
                with self.subTest(script=f.name,dependency=dependency):
                    self.assertIn((PREFIX / "resources" / dependency).as_posix(), manifest)
        for name in manifest:
            if Path(name).suffix.lower() in {".ps1",".psm1",".json",".txt",".bat",".cs"}:
                data=(SRC / name).read_text(encoding="utf-8-sig")
                self.assertIsNone(re.search(r"[\x00-\x08\x0b\x0c\x0e-\x1f]", data), name)
    
    def test_starter_and_career_release_wiring(self):
        resources = SRC / PREFIX / "resources"
        read = lambda name: (resources / name).read_text(encoding="utf-8-sig")
        starter = read("StarterBoxers.ps1")
        gui = read("GuiLauncher.ps1")
        cmd = read("Launcher.ps1")
        career = read("CareerMod.ps1")
        self.assertLess(gui.index("Assert-ModFolderMigration $script:guiRoot"), gui.index("Initialize-ModStarterBoxersForGame $script:guiRoot"))
        self.assertIn("Initialize-ModStarterBoxersForGame $localRoot", cmd)
        self.assertIn("Copy-ModVerifiedFile $entry.source $entry.destination $entry.hash", starter)
        self.assertNotIn("Copy-ModVerifiedFile $entry.source $entry.destination $entry.hash -Replace", starter)
        self.assertIn("starter-boxers-v1.flag", starter)
        self.assertIn("$save.activeDay -in @(1,2,3,4,5,6)", career)
        self.assertIn("Assert-AdvancedCareerReferences $prop.Value $changes", career)
        self.assertIn("(!$introStart -and !$normalStart -and !$advancedPreFightStart)", career)
        self.assertIn("Test-StarterBoxers.ps1", read("Test-Release.ps1"))
        self.assertIn("Test-CareerCompatibility.ps1", read("Test-Release.ps1"))
        for name in ["StarterBoxers.ps1","Examples/Jake_Paul_Created.json","Examples/Kimbo_Slice_Created.json"]:
            self.assertIn("'resources/"+name+"'", read("UpdateInstallCore.ps1"))
        readme = (SRC / PREFIX / "README.txt").read_bytes()
        self.assertEqual(readme,(resources / "Release Guide.txt").read_bytes())
        self.assertIn("v"+self.version, readme.decode("utf-8-sig").splitlines()[0])
        self.assertIn("v"+self.version,(ROOT / "README.md").read_text().splitlines()[2])
        self.assertIn("v"+self.version,read("Changelog.txt").splitlines()[2])
        for name in ["Advanced Guide.txt","Release Checks.txt"]:
            self.assertIn("v"+self.version,read(name).splitlines()[0])
        # The game's own menu must show this version too.
        self.assertIn("Test-MenuVersion.ps1", read("Test-Release.ps1"))
        self.assertIn("    Sync-ModMenuVersion $GameRoot\n", read("GameControl.ps1").replace("\r\n","\n"))
        self.assertIn("**/starter-boxers-v1.flag",(ROOT / ".gitignore").read_text())

    def test_stable_archive(self):
        archive, _ = build(self.out)
        a = archive.read_bytes()
        b, _ = build(self.out)
        self.assertEqual(a, b.read_bytes())

if __name__ == "__main__":
    unittest.main(verbosity=2)
