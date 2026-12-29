# Tae's Enhanced Bruiser2D

**v0.8.0 · Bruisers 2D Boxing · Windows / Steam**

An unofficial fan-made enhancement by Tae. Create a personalized boxing roster, add custom fighters, and manage optional career improvements through one integrated launcher.

## Features

- 116 existing fighter name-label updates, without changing the base Quick Play combat ratings.
- 60 included fighter presets, featuring Muhammad Ali, Mike Tyson, Kimbo Slice, Canelo Alvarez, and more.
- Native custom boxer creator and text-based Legacy CMD creator; adjust skills, appearance, gear, personality and fighting style, then save/import.
- Optional Holiday Pack in Custom Roster++: Santa and The Grinch looks in fights and on career screens, added to your own `data.win` and removable. Needs the Enhanced Roster.
- Two editable starter profiles: Jake Paul (Created) and Kimbo Slice (Created). On first eligible startup, missing profiles are copied into CustomBoxers without overwriting existing fighters. Use Update Folder / Update & Start to import them; deleted starters are not recreated.
- Enhanced Career Roster with 89 ranked opponent conversions and optional elite profiles, including eligible first-week saves before the first fight.
- Import Look to Career in Custom Roster++: give your career boxer the look of any boxer you created.
- Optional single-player cheats: career money, skill points, maximum skill limits, calming the mob, age pause for you and/or other fighters, healing, career backup and a rematch of your last fight.
- Experimental hot reload for eligible new or removed folder boxers (follow the exact in-game pause procedure).
- One Play / Exit Game button, borderless fullscreen or windowed start, and a desktop shortcut.
- Original backups, guarded restoration, session logs and a unified launcher.
- Verified GitHub updates, opt-in automatic installation, and one-time automatic legacy-folder migration.

## Install the player release

Download the named **Bruiser_Enhanced_Roster_vX.Y.Z.zip** release asset from this repository's **Releases** page. Do not use GitHub's automatic "Source code (zip)" download as the player installer. A published release includes the matching SHA-256 checksum.

1. Close Bruisers and the launcher.
2. In Steam, select **Bruisers 2D Boxing → Manage → Browse local files**.
3. If using v0.6.2, use Check for Updates once v0.8.0 is published. Manually install v0.8.0 if using v0.6.0 or earlier, or if your original v0.6.1 launcher shows Check Failed. A repaired v0.6.1 launcher can offer the new version directly. Back up both mod folders and important saves separately; leave the old `mods\TaeRosterMod` where it is. The new launcher will migrate missing data and archive the complete original folder after verification.
4. Extract the player ZIP into the game installation beside `data.win`.
5. Open `mods\Taes Enhanced Roster\Enhanced Roster.bat`.
6. Choose **Roster → Enhanced Roster → Install / Update**. Follow the prompts. For your own boxers, use **Create Boxer**; saving a profile does not automatically change the active roster.

The full [player README](src/mods/Taes%20Enhanced%20Roster/README.txt) explains each feature, including precisely when to resume and open the Pause menu for hot reload. Normal folder import is recommended over the experimental method.

## Career compatibility

Choose Roster → Enhanced Career Roster (bundled profiles) or Custom Career Roster (a compatible **full** external roster export, not an individual fighter JSON). Select the existing eligible save and review the preview. v0.6.3 supports first-week internal days 1–6 before the first fight, with no active bout or tournament, completed starting skills and verified fighter records/references. Calendar, opponent, player and other progress remain unchanged when converting an advanced pre-fight day. The original save is backed up before applying. Careers with fight history or later weeks remain protected.

## Launcher updates

After a maintainer builds a release for this public GitHub repository and users install that ZIP, the launcher checks GitHub's latest published stable release in a separate background process. The bottom bar shows the installed version and a **Check for Updates** button on every tab. A successful check with no newer stable release displays **Up to Date**. An incomplete release or failed network check displays a different status. v0.6.2 fixes the GUI background result handoff and reports detailed errors in Session Activity. The startup check can be turned off in Game & Tools; manual checks remain available. The launcher continues working offline.

A newer release is offered only when it has both the named player ZIP and its checksum. A manual check that finds a newer complete release offers installation immediately. Confirm to download and verify the release, install only launcher-owned files, retain previous files for rollback and restart the dashboard. If you decline or must close the game first, select **Install Update** in the bottom bar or Game & Tools later. Enable **Automatically install newer releases on startup when safe** to opt in to future automatic installs. The game must be closed; pending actions and unsaved boxer edits are never discarded. Failed automatic attempts do not retry endlessly. **View GitHub Release** remains available for manual downloads.

The legacy-folder migration copies and verifies missing data before archiving the entire old folder under `Taes Enhanced Roster Recovery` beside the game's mods folder. Conflicting same-name player files remain recoverable in that archive; conflicting backup records require review rather than automatic overwrite. See the player README for recovery information.

To verify an asset before installing in Windows PowerShell:

```powershell
(Get-FileHash -LiteralPath ".\Bruiser_Enhanced_Roster_v0.8.0.zip" -Algorithm SHA256).Hash
Get-Content -LiteralPath ".\Bruiser_Enhanced_Roster_v0.8.0.zip.sha256"
```

Compare the 64-character SHA-256 value (case does not matter), using the actual downloaded version's filename. The checksum detects unexpected changes or download corruption; it is not an independent signature. Only download releases from Tae's verified, owner-controlled repository.

## Source / developer setup

The source is written for **Windows PowerShell 5.1** (WinForms UI and CMD workflow) with JSON profiles and a C# patch helper.

```text
src/
  mods/
    Taes Enhanced Roster/
      Enhanced Roster.bat
      README.txt
      CustomBoxers/
      resources/          PowerShell, C#, JSON, tests, icons and guides
tools/
  build_release.py       Allowlisted, reproducible player ZIP + SHA-256
  release-files.json    Explicit distribution file manifest
  test_build.py         Offline packaging tests
.github/workflows/
  checks.yml            Source and synthetic Windows validation
  release.yml           Tagged release packaging and draft creation
```

- Build or test packaging locally with Python 3.10 or newer. Python is **not** required to run the installed mod.
- In Windows PowerShell 5.1, run the synthetic test runner without a game installation:

```powershell
powershell.exe -NoProfile -STA -ExecutionPolicy Bypass -File "src\mods\Taes Enhanced Roster\resources\Test-Release.ps1"
```

- Build a player ZIP locally (without a configured update repository):

```bash
python tools/test_build.py
python tools/build_release.py
```

- For a public GitHub repository you own, use the real owner/repository name:

```bash
python tools/build_release.py --repository YOUR_GITHUB_OWNER/YOUR_REPOSITORY
```

The output is placed in `dist/`. The GitHub Actions workflow automatically supplies the repository name. The source configuration is intentionally blank so an unpublished build does not contact a guessed repository.

See [Publishing and maintenance](PUBLISHING.md) for the first GitHub upload and every subsequent release.

## Compatibility and support

Windows PowerShell 5.1 is required, and game-data patches check the supported game build. Offline package/data checks and synthetic Windows tests do not prove live game compatibility. The new v0.6.3 career and starter workflows should be verified with the included Windows test runner and a backed-up game installation before publishing. Hot Reload remains experimental. Keep independent copies of important saves, and use normal folder imports when reliability matters.

Created by **Tae** · [X @Tashawn](https://x.com/Tashawn)

This is an unofficial fan-made modification; it is not affiliated with, endorsed by, or sponsored by the Bruisers development team. The source and player ZIP do not include game binaries, live user saves, or personal mod backups. You must own your own copy of the game. Fighter presets are fan-made interpretations; third-party names and marks remain the property of their owners. No open-source license is asserted by this package; the maintainer should decide licensing and confirm rights to any bundled assets before making the repository public.
