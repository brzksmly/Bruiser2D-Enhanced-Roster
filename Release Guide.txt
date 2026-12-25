BRUISER ENHANCED ROSTER | v0.6.1
Release candidate - unofficial Windows / Steam mod by Tae

Create the boxing roster you want to play. Bruiser Enhanced combines
boxer name updates, a curated collection of real-world fighters, a
full custom boxer creator, optional career opponents and game tools in
one desktop launcher. Build your own original fighters, recreate your
favorites, and bring them into Quick Play without editing JSON by hand.

UPGRADING FROM AN OLDER VERSION
-------------------------------
If you installed v0.6.0 or an earlier release, install v0.6.1 once
manually. The older launcher can only check updates, not install them.
Close Bruisers and ALL mod launchers. Back up your existing mod folders
and important saves separately. Extract the entire v0.6.1 player ZIP
beside data.win, allowing the supplied launcher files to replace the old
ones in mods\Taes Enhanced Roster. There is NO need to delete or rename
mods\TaeRosterMod yourself.

On startup, the new launcher detects the old folder and automatically
copies missing CustomBoxers, backups, logs and original recovery state
into Taes Enhanced Roster. Copies are hash-verified. Only after all
copies pass does it archive the COMPLETE old folder under:
  <game folder>\Taes Enhanced Roster Recovery\migration-...\TaeRosterMod
The old launcher is no longer active, but everything in it remains
recoverable. Active same-name profile/log files are not overwritten;
their older versions remain in the archive and the launcher reports
conflicts. Different copies of the same backup/receipt or install state
require manual review: migration stops without overwriting either.
A running game, linked folder, lack of permissions or old launcher may
also prevent migration. Save/close the game, keep both folders, and retry
or contact support. Never delete your backups or recovery archives.

QUICK START
-----------
1. Close Bruisers and any older mod launcher. If upgrading, follow
   the automatic migration instructions above.
2. In Steam: Library > Bruisers 2D Boxing > Manage > Browse local files.
3. Extract the ENTIRE ZIP into that game folder (beside data.win).
   Keep the supplied mods\Taes Enhanced Roster\resources directory intact.
   Do not delete your existing CustomBoxers, backups, logs or saves.
4. Open mods\Taes Enhanced Roster\Enhanced Roster.bat.
5. Select Roster > Enhanced Roster > Install / Update. Review the
   confirmation and follow the prompts. The launcher checks the game
   version and backs up supported files before changing them.
6. Select Play, or use Custom Roster to create and import your fighters.

Windows PowerShell 5.1 is required. Use the Windows installation of
Bruisers through Steam. No separate Python or .NET download is required
for the launcher on a normal supported Windows installation.
Launching the program alone does not install the roster or apply cheats.

FEATURES
--------
OVERVIEW
  Explains what the mod does and how to use the creator, roster and game
  controls. Original charcoal interface with native Windows controls.

ROSTER
  - 116 existing fighter name labels updated (not 116 added slots).
  - 60 bundled default custom boxer presets, including Muhammad Ali,
    Mike Tyson, Canelo Alvarez, Terence Crawford and Kimbo Slice.
  - Original Quick Play combat ratings are not changed by the base
    naming patch; custom presets have their own individual ratings.
  - Optional Enhanced Career Roster: 89 ranked opponent conversions
    (50 professional, 39 bare-knuckle) for supported standard saves.
    Choose or shuffle top contenders from 30 elite profiles.
  - Compatible external career roster, early amateur opponent refresh
    and eligible original-career restoration.
  - Revert / Uninstall uses the original verified backups and keeps
    your CustomBoxers profiles.

CUSTOM ROSTER - CREATE YOUR OWN BOXERS
  This is not just a roster mod. Create a fighter from scratch in the
  GUI or the Legacy CMD creator:
  - Name, six skills (Speed, Power, Agility, Stamina, Heart, Grit)
    on the supported 0-25 scale; boxing IQ, fighting style and early KO.
  - Skin tone, hair, face details, height, body build and flag.
  - Shorts, gloves, wraps, boots, laces, waistband and pattern colors.
  - Personality: charisma, temper, composure, ego and professionalism.
  - Edit or duplicate a folder fighter. Duplicates start with a fresh
    record; edits keep the original name and are backed up.
  - Preview and save a name-based JSON directly into CustomBoxers.

  GUI: select Custom Roster > New Boxer. Adjust the settings, then
  choose Save & Import (saves the profile to the folder).
  CMD: select Legacy CMD Launcher > option 9. Use the numbered menu
  to create, edit or duplicate a boxer, preview attributes and save.
  Enter keeps the current input. Q cancels a field section. The creator
  returns to the launcher after saving; choose a load action.

  In either mode, saving a profile does NOT yet change the running
  game's roster. Choose Load Folder, or Load & Play, then find the
  fighters in Quick Play > Custom. Load & Play requests a normal game
  close, verifies the saved roster and restarts the game via Steam.
  Saving the JSON is safe while the game is running; importing normally
  requires it to be closed. Save your game and return to its main menu
  before approving a close.

  Try the optional example profiles in:
    mods\Taes Enhanced Roster\resources\Examples
  Kimbo Slice (Created) and Jake Paul (Created) demonstrate what the
  creator can produce. Copy the JSONs into CustomBoxers if desired.
  Their names differ from the existing roster and they are NOT installed
  automatically. Stats and appearance are fan-made interpretations.

  Import rules: duplicate names are skipped or conflicts are rejected;
  protected base names and untracked saved fighters are preserved.
  Removing an eligible managed profile can offer a removal confirmation.
  The folder loader has a conservative 200-fighter safety cap, not a
  confirmed game engine limit. Native Edit Roster and career creation
  do not automatically receive new folder profiles.

GAME & TOOLS
  Start or safely close the game, repair exported roster name labels,
  access session activity and open this guide. The launcher does not
  force-kill Bruisers. Legacy CMD Launcher remains available.

LAUNCHER UPDATES
  Select Check for Updates beside the version in the bottom bar,
  from any tab. Up to Date means no newer stable release was found.
  A manual check that finds a newer complete release offers installation
  immediately; confirm to download, verify, install and restart.
  If you decline or must close Bruisers first, select Install Update in
  the bottom bar later. Save and close Bruisers and finish any other launcher
  action or unsaved boxer creation first. The launcher closes itself,
  downloads the ZIP and matching checksum from the configured public
  repository, verifies them and checks package paths, version and
  PowerShell syntax. Previous launcher files are backed up before the
  new ones are installed. The launcher then restarts.
  GitHub-configured builds check the latest stable release on startup;
  change Check on startup in Game & Tools to opt out. If GitHub is
  unreachable or a release is incomplete, the footer reports that
  instead of claiming Up to Date.
  For automatic future installations, enable "Automatically install
  newer releases on startup when safe". This is OFF by default; it needs
  automatic checking enabled and the game closed. An unsuccessful auto
  attempt is not repeatedly installed; use Install Update to retry.
  The updater never force-closes the game, changes data.win, rewrites
  active boxer JSON, game saves, backups, receipts or logs. Same-version,
  prerelease, mismatched, incomplete or unsafe packages are refused.
  View GitHub Release remains available for manual installation.
  Offline or unconfigured builds retain all existing launcher features.
  SHA-256 verifies matching bytes, not an independent publisher signature:
  only configure a repository you trust.

CHEATS - OPTIONAL, SINGLE-PLAYER
  Close Bruisers before applying or restoring a cheat.
  - Career Money: raise a selected career balance to at least
    $100,000,000. This is a repeatable bonus, not a live money freeze.
  - Skill Points: raise available career training points to at least 100.
  - Free Punches / Stamina (Experimental): changes the inspected game's
    player punch-stamina multiplier. Other stamina drains may continue.
    This is not confirmed unlimited stamina.

  The money and skill-point cheats keep a recovery receipt and backup.
  Restore is allowed only if the matching career and applied value have
  not changed. If you played and spent or earned money/points, use Keep
  Current Progress to clear the receipt without overwriting progression.
  Disable Free Punches before installing, reverting, syncing or hot
  reloading a roster. The combat patch requires an exact supported game
  build, plus space for a full data.win copy and a backup.

EXPERIMENTAL HOT RELOAD
  Import new boxers or remove eligible managed boxers WITHOUT restarting
  the game. Experimental: a compatible installed enhanced roster, exactly
  one running game instance and one compatible populated settings file
  are required. Disable Free Punches / Stamina before using this feature.
  Normal Load Folder / Load & Play remains the recommended method.

  1. Add: save a new compatible boxer JSON to CustomBoxers. Remove:
     move the JSON of an existing tracked boxer out of CustomBoxers.
     Hot reload does not edit the stats or appearance of existing slots.
  2. Start Bruisers in windowed mode. Keep the game and launcher visible
     side by side. Open Custom Roster > Hot Reload (Experimental), or
     Legacy CMD Launcher > option 7.
  3. Select Add or Remove. Select the desired fighter(s): one number,
     comma-separated numbers, or A for all eligible fighters when offered.
     Review the preview and confirm. Try one fighter on your first test.
  4. In Bruisers start a disposable Quick Play exhibition with BOTH
     fighters selected from the REGULAR, non-Custom roster. Never test
     in Career or a match you wish to keep. You may pause while preparing.
     Return to the launcher and confirm the disposable fight is ready.
  5. You have 8 seconds to switch to Bruisers and RESUME the fight.
     The Pause menu MUST be CLOSED during staging. Watch the launcher
     until it displays "Open Pause Now". Only THEN open Pause in the
     game. Leave the Pause menu open, return to the launcher, and
     confirm that you opened Pause AFTER staging. Do not change settings.
  6. When the After Pause checkpoint passes, exit the disposable match
     normally using the game's menu. Return to the main menu (do not
     restart), enter Quick Play > Custom and verify that ALL selected
     boxers appeared or disappeared. Confirm the result in the launcher.

  Protected/default and untracked fighters cannot be removed live.
  If a checkpoint fails or the change is not visible, do not keep
  repeating the live action. Save, return to the main menu, and use
  Load & Play (or close the game, Load Folder, then Play). The launcher
  retains recovery backups and does not automatically retry live writes.
  Game updates, cached settings and timing can affect compatibility.

UPDATING AND RECOVERY
---------------------
- Close the older launcher and the game before extracting an update.
- Follow the folder migration at the top of this guide for older builds.
- For v0.6.1 and later, use the built-in installer for future updates.
  Manual extraction remains available; keep all fighter JSONs and backups.
- Update recovery archives are outside the active mod folder, in
  <game folder>\Taes Enhanced Roster Recovery\update-...\previous-files.
  A failed installation normally restores the previous launcher. A power
  interruption or failed rollback leaves update-transaction.json in the
  mod folder and update-plan.json in the recovery folder. Do not remove
  the marker to bypass the guard. Keep the archive, close game/launcher,
  and contact support with the plan/log for a verified restore. The
  previous-files directory contains original launcher files; player data
  was not an update target. Never delete game or player data to recover.
- If a Steam update changes the game build, the mod may refuse an
  unsupported patch. Do not force the patch or delete backups.
- For a regular restore, use Roster > Revert / Uninstall. If Free Punches
  is enabled, disable it first.
- Career restoration requires a verified eligible original backup; it
  refuses played/changed saves when restoring would discard progression.
- Steam Cloud can overwrite local settings or saves. Review its prompts
  and keep independent copies of important career saves.
- Keep at least enough free disk space for an extra copy of data.win
  and the backup when applying game-data changes.

TROUBLESHOOTING
---------------
- Missing files? Re-extract the full ZIP, not only its BAT.
- GUI fails to start? Run resources\Launch Enhanced Roster GUI -
  Troubleshoot.bat within Taes Enhanced Roster. Review logs\GUI-startup.log
  and the latest Launcher_*.log file (or startup log in TEMP).
- A boxer does not appear? Check that its JSON is in CustomBoxers and
  choose Load Folder or Load & Play. Check Quick Play > Custom.
- A save or patch is refused? Read Session Activity before retrying.
  Do not run multiple setup actions at once or interrupt file writes.
- For an error report, include the mod version, game version/build if
  known, the action, and the relevant log excerpt. Remove personal
  paths or details you do not want to share.

Detailed workflow: mods\Taes Enhanced Roster\resources\Advanced Guide.txt
Release notes: mods\Taes Enhanced Roster\resources\Changelog.txt
Windows checks: resources\Test-Release.ps1 (synthetic fixtures only).
The static package audit verifies profile schemas, package contents,
known patch-byte targets and release consistency. The Windows test suite
and live gameplay still require a compatible Windows PC and Bruisers.
This build is a release candidate, not a guarantee against all bugs.

CREDITS / SUPPORT
-----------------
Created by Tae
X:       https://x.com/Tashawn
Reddit:  https://www.reddit.com/user/Tashawn/

Unofficial fan-made modification. Not affiliated with, endorsed by, or
sponsored by the Bruisers development team. No original game binary,
game save, or live user roster is included. Requires your own copy of
Bruisers 2D Boxing. Game and third-party marks belong to their owners.
