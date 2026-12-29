TAE'S ENHANCED BRUISER2D | v0.8.0
Release candidate - unofficial Windows / Steam mod by Tae

Create the boxing roster you want to play. Tae's Enhanced Bruiser2D combines
boxer name updates, a curated collection of real-world fighters, a
full custom boxer creator, optional career opponents and game tools in
one desktop launcher. Build your own original fighters, recreate your
favorites, and bring them into Quick Play without editing JSON by hand.

UPGRADING FROM AN OLDER VERSION
-------------------------------
If you are running v0.6.2, select Check for Updates. Once v0.8.0 is
published, the launcher can offer the verified update. If you installed
v0.6.0 or earlier, or v0.6.1 with the original update-check bug, install
v0.8.0 manually once. Repaired v0.6.1 builds can also offer updates.
Close Bruisers and ALL mod launchers. Back up your existing mod folders
and important saves separately. Extract the entire v0.8.0 player ZIP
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
6. Select Play, or use Create Boxer to create and import your fighters.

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
  - First-week pre-fight compatibility: eligible existing saves at
    internal days 1-6 are now supported in addition to fresh saves.
    Calendar, current opponent, player, money and other progress are kept.
  - Compatible external career roster, early amateur opponent refresh
    and eligible original-career restoration.
  - Revert / Uninstall uses the original verified backups and keeps
    your CustomBoxers profiles.

CREATE BOXER - MAKE YOUR OWN BOXERS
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

  GUI: select Create Boxer > New Boxer. Adjust the settings, then
  choose Save & Import (saves the profile to the folder).
  CMD: select Legacy CMD Launcher > option 9. Use the numbered menu
  to create, edit or duplicate a boxer, preview attributes and save.
  Enter keeps the current input. Q cancels a field section. The creator
  returns to the launcher after saving; choose a load action.

  In either mode, saving a profile does NOT yet change the running
  game's roster. Choose Update Folder, or Update & Start, then find the
  fighters in Quick Play > Custom. Update & Start requests a normal game
  close, verifies the saved roster and restarts the game via Steam.
  Saving the JSON is safe while the game is running; importing normally
  requires it to be closed. Save your game and return to its main menu
  before approving a close.

  INCLUDED CREATED BOXERS
  Kimbo Slice (Created) and Jake Paul (Created) are editable starter
  profiles, separate from the 60 default presets. The launcher copies
  them into CustomBoxers once after migration, on its first eligible
  startup. Open Create Boxer to edit or duplicate them just like any
  fighter. Use Update Folder / Update & Start to import into Quick Play.
  Existing same-name fighters and occupied filenames are never replaced.
  The 200-profile safety cap still applies. If you remove a starter after
  setup, later launches and updates do not recreate it. You can manually
  restore either original profile from resources\Examples. If startup
  reports a folder or permission problem, fix it and reopen the launcher;
  it will retry safely. Stats and appearance are fan-made interpretations.

  Import rules: duplicate names are skipped or conflicts are rejected;
  the built-in roster of 60 is always preserved.
  Update Folder and Update & Start make Custom match the CustomBoxers
  folder. Every other saved boxer without a file in the folder is
  deleted, including boxers made or imported in the game. You see the
  full list and confirm once; choosing No keeps them all. The saved
  list is backed up first. Careers are not changed. Want to keep a
  boxer? Put its JSON in CustomBoxers before you update.
  The folder loader has a conservative 200-fighter safety cap, not a
  confirmed game engine limit. Native Edit Roster and career creation
  do not automatically receive new folder profiles.

CAREER MODE - ELIGIBLE EXISTING SAVES
  Save and close Bruisers. Open Roster > Enhanced Career Roster for
  the bundled roster or Custom Career Roster for a compatible full
  exported roster (at least 60 recognized real-boxer identities and 10
  eligible elite profiles). Select your career slot, preview the changes,
  and choose Install Career Roster. A verified original backup is made.
  Starting a fresh Random Roster career is still recommended.
  v0.6.3 also accepts supported first-week saves (week/year 0, internal
  days 1-6) with no fights, no active bout or tournament, complete
  starting skills and consistent fighter records/references. For these
  advanced days the current opponent and calendar stay unchanged.
  Careers beyond the first-week pre-fight stage remain protected;
  the converter will not erase history or bypass its safety checks.
  If the real roster is already present, verification may finish without
  reinstalling. A single created-boxer JSON is not a full career export.

CUSTOM ROSTER++ - HOLIDAY PACK
  Santa: red hat, long white beard and hair, white eyebrows and a
  bigger belly. The Grinch: green skin, a shaggy tuft and extra fur.
  Their looks move with them in fights and show on career screens,
  weigh-ins, press conferences, the health bar, cutman, Arcade and
  winner screens. Any boxer with Santa or
  Grinch in the name gets the look. Everyone else, all stats, your
  roster and your careers stay the same.
  1. The Roster check line tells you if Enhanced Roster is installed. If
     it is not, open Roster > Enhanced Roster > Install / Update first.
  2. Close Bruisers and select Install Pack. The pack is added to the
     game's own data.win. Santa Claus and The Grinch are added to your
     saved custom boxers if you do not have them.
  3. Select Play or start from Steam, then open Quick Play > Custom.
  The same button changes to Update Pack when an update is ready, and to
  Remove Pack when the pack is installed. Updating keeps your roster,
  careers and boxers.
  Remove Pack takes out the holiday looks, Santa Claus and The Grinch.
  Your roster, careers and every other boxer stay.
  Remove Pack also asks if a career that uses Santa or The Grinch
  should get its own name and look back.

  Import Look to Career gives your career boxer the look of any boxer
  in CustomBoxers. Make the boxer in Create Boxer, close Bruisers, pick
  the career and the boxer, then select Use This Look. Only the look
  changes. Undo Last Change brings the old look back.
  Advanced customizations need the Holiday Pack. Santa and The Grinch
  also rename your career boxer to match, because their looks follow
  the name.

  Coming soon: custom boxers and public figures, each with a look made
  just for them.
  If Steam updates or verifies the game, the pack is removed. Open this
  launcher once before you play: it resets the green skin, which the
  normal game cannot show and would stop on.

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
  change Check on startup in Game & Updates to opt out. If GitHub is
  unreachable or a release is incomplete, the footer reports that
  instead of claiming Up to Date. v0.6.2 fixes GUI result delivery
  after a successful GitHub check and logs detailed background errors.
  For automatic future installations, enable "Automatically install
  newer releases on startup when safe". This is OFF by default; it needs
  automatic checking enabled and the game closed. An unsuccessful auto
  attempt is not repeatedly installed; use Install Update to retry.
  The updater never force-closes the game, changes data.win, rewrites
  active boxer JSON, game saves, backups, receipts or logs. The separate
  one-time starter setup adds only missing profiles after launcher restart. Same-version,
  prerelease, mismatched, incomplete or unsafe packages are refused.
  View GitHub Release remains available for manual installation.
  Offline or unconfigured builds retain all existing launcher features.
  SHA-256 verifies matching bytes, not an independent publisher signature:
  only configure a repository you trust.

STARTING THE GAME
-----------------
  Press Play. While Bruisers runs, the same button says Exit Game; save
  first. Restart is on Game & Updates, with a checkbox for borderless
  fullscreen or windowed. Create Desktop Shortcut on that page lets you
  open the mod without looking for its folder. Close the launcher with
  the X at the top.

CHEATS - OPTIONAL, SINGLE-PLAYER
  Cheats can make Career too easy and less rewarding. Use them at your
  own risk. The first time, hold Hold 5s to Enable for five seconds.
  You only do this once. Close Bruisers before making changes.
  - Career Money: add $1K, $5K, $10K, $25K or $50K, as often as
    you like, or lose it all.
  - Career Training: add 1, 2, 3, 5 or 10 skill points, as often as
    you like, or clear the unspent ones. Trained skills are kept.
  - Attribute Potential: a career can have a hidden limit on how high
    each skill goes, from 15 to 24. Unlock Maximum raises all six limits
    to 24. It adds no skill, so you still train or spend points.
    Limits your trainer has not told you yet show as "?". Undo works
    until a skill passes its old limit.
  - Undo Last Change: goes back one step. Available only while there is
    a change to undo and you have not earned or spent anything since.
  - Career Age: pause your age, the other fighters' ages, or both. This
    affects every career on this PC. While your age is paused, age does
    not wear down health or skills. Your boxer must be 17 or older,
    because the game only lets you turn pro at 17. Paused opponents
    rarely retire, so fewer new fighters join.
  - Heal My Boxer: clears heart damage and scar tissue.
  - Calm the Mob: puts you on good terms with the mob and clears a last
    warning, with Undo. It does not lock their mood. It is off when the
    career has not dealt with the mob or that story is over.
  - Career Backup: keeps a copy of the selected career. Restore brings
    it back and replaces the current progress.
  - Rematch Last Fight: takes your career back to just before your last
    fight. Start Bruisers with Play in this launcher. It saves the moment
    before every fight, and each new fight replaces the last one. You can
    close the launcher after the game starts: a small helper without a
    window keeps saving, and stops when the game closes. If your last
    fight was missed, Rematch is not available.
    Everything after that moment is undone, including the result. Undo
    brings back the career you had before the rematch.
  A recovery copy is kept before every career change, in
  mods\Taes Enhanced Roster\backups\cheats.
  Free Punches / Stamina was removed in v0.7.0. If it was on, the
  launcher turns it off by itself.

EXPERIMENTAL HOT RELOAD
  Import new boxers or remove eligible managed boxers WITHOUT restarting
  the game. Experimental: a compatible installed enhanced roster, exactly
  one running game instance and one compatible populated settings file
  are required.
  Normal Update Folder / Update & Start remains the recommended method.

  1. Add: save a new compatible boxer JSON to CustomBoxers. Remove:
     move the JSON of an existing tracked boxer out of CustomBoxers.
     Hot reload does not edit the stats or appearance of existing slots.
  2. Start Bruisers in windowed mode. Keep the game and launcher visible
     side by side. Open Create Boxer > Hot Reload (Experimental), or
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
  Update & Start (or close the game, Update Folder, then Play). The launcher
  retains recovery backups and does not automatically retry live writes.
  Game updates, cached settings and timing can affect compatibility.

UPDATING AND RECOVERY
---------------------
- One clean copy of the original game file is kept beside data.win in
  your Bruisers folder as data.win.original-backup (about 525 MB). It
  is made before the first change, is never edited, and is checked
  before every install, removal and restore. A backup made in the mod
  folder by v0.6.4 or earlier is moved there automatically.
- Close the older launcher and the game before extracting an update.
- Follow the folder migration at the top of this guide for older builds.
- For v0.6.2 and later (or repaired v0.6.1), use the built-in installer
  for future updates.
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
- For a regular restore, use Roster > Revert / Uninstall. Paused ages
  are turned off with it.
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
  choose Update Folder or Update & Start. Check Quick Play > Custom.
- A save or patch is refused? Read Session Activity before retrying.
  Do not run multiple setup actions at once or interrupt file writes.
- For an error report, include the mod version, game version/build if
  known, the action, and the relevant log excerpt. Remove personal
  paths or details you do not want to share.

Detailed workflow: mods\Taes Enhanced Roster\resources\Advanced Guide.txt
Release notes: mods\Taes Enhanced Roster\resources\Changelog.txt
Windows checks: resources\Test-Release.ps1 (synthetic fixtures only).
The static package audit verifies profile schemas, package contents
and release consistency. Existing patch definitions are unchanged. The Windows test suite
and live gameplay still require a compatible Windows PC and Bruisers.
This build is a release candidate, not a guarantee against all bugs.

CREDITS / SUPPORT
-----------------
Created by Tae
X:       https://x.com/Tashawn

Unofficial fan-made modification. Not affiliated with, endorsed by, or
sponsored by the Bruisers development team. No original game binary,
game save, or live user roster is included. Requires your own copy of
Bruisers 2D Boxing. Game and third-party marks belong to their owners.
