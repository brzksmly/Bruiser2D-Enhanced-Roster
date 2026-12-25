BRUISER ENHANCED ROSTER | v0.6.0
Release candidate - unofficial Windows / Steam mod by Tae

Create the boxing roster you want to play. Bruiser Enhanced combines
boxer name updates, a curated collection of real-world fighters, a
full custom boxer creator, optional career opponents and game tools in
one desktop launcher. Build your own original fighters, recreate your
favorites, and bring them into Quick Play without editing JSON by hand.

UPGRADING FROM AN OLDER VERSION
-------------------------------
IMPORTANT: the mod folder is now named Taes Enhanced Roster.
Before extracting this release, close the game and launcher, then
make a separate backup of your entire existing mods\TaeRosterMod
folder outside the game directory. Rename the ORIGINAL folder to
Taes Enhanced Roster. Extract the ZIP into the game directory and
allow the supplied files to replace the old launcher/resources only.
This preserves CustomBoxers, original game backups, ownership data,
logs, and recovery receipts. Do not delete any of them.

If both old and new folders already exist, do not merge or delete
them blindly. Back up both outside the game folder; move the new
folder aside, rename the old folder and re-extract this release.
Keep any new or edited boxer JSONs from the other folder separately;
copy them only after reviewing name conflicts. The launcher refuses
to proceed when an older TaeRosterMod folder still exists alongside
the new installation, to avoid splitting backups or profiles.

QUICK START
-----------
1. Close Bruisers and any older mod launcher. If upgrading, follow
   the folder migration instructions above FIRST.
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
  In Game & Tools > Launcher Updates, select Check for Updates.
  GitHub-configured builds automatically check the latest published
  stable release on startup; uncheck Check on startup to opt out.
  If a new complete release is available, View GitHub Release opens
  its official download page. Download the player ZIP and its SHA-256
  checksum, then follow the normal upgrade instructions with the game
  and launcher closed. This version does not install updates silently
  or execute downloaded files. Offline or unconfigured builds retain
  all existing launcher features.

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
- Extract into the game folder over the renamed mod without deleting
  fighter JSONs, backups or logs. Only recognized old setup files are
  archived by the launcher.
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
