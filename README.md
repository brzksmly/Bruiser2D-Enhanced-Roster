# Tae's Enhanced Bruiser2D

**v1.0.2 · Bruisers 2D Boxing · Windows / Steam**

An unofficial fan-made enhancement by Tae. Create a personalized boxing roster, add custom fighters, and manage optional career improvements through one integrated launcher.

## Features

- 116 existing fighter name-label updates, without changing the base Quick Play combat ratings.
- 60 included fighter presets, featuring Muhammad Ali, Mike Tyson, Kimbo Slice, Canelo Alvarez, and more.
- The game's vanilla boxer creator and text-based Legacy CMD creator; adjust skills, appearance, gear, personality and fighting style, then save/import.
- Boxer+ Maker: build fighters with 563 faces, 69 hairstyles, 14 kinds of facial hair, tattoos, trunk designs and skills, with a live preview. Seven fighters are included, Santa and The Grinch among them.
- Over 31 million face, hair and skin combinations, before you even pick tattoos or gear.
- Quick Play shows a white + after the name of every Boxer+.
- Custom Looks shows those fighters in fights and on career screens. It is added to your own `data.win` and removable. Needs the Enhanced Roster.
- An editable starter profile, Kimbo. On first eligible startup, he is copied into CustomBoxers without overwriting existing fighters. Use Save & Start to import them; deleted starters are not recreated.
- Enhanced Career Roster with 89 ranked opponent conversions and optional elite profiles, including eligible first-week saves before the first fight.
- Import Look to Career in Boxers+: give your career boxer the look of any boxer you created.
- Optional single-player cheats: career money, skill points, maximum skill limits, calming the mob, age pause for you and/or other fighters, healing, career backup and a rematch of your last fight.
- One Play / Exit Game button, windowed, fullscreen or borderless start, and a desktop shortcut.
- Original backups, guarded restoration, session logs and a unified launcher.
- Verified GitHub updates, opt-in automatic installation, and one-time automatic legacy-folder migration.

## Install the player release

Download the named **Bruiser_Enhanced_Roster_vX.Y.Z.zip** release asset from this repository's **Releases** page. Do not use GitHub's automatic "Source code (zip)" download as the player installer. A published release includes the matching SHA-256 checksum.

1. Close Bruisers and the launcher.
2. In Steam, select **Bruisers 2D Boxing → Manage → Browse local files**.
3. If you already have v0.6.2 or later, open the launcher and select **Check for Updates** instead. If you have v0.6.1 or earlier, install this ZIP by hand. Back up both mod folders and important saves separately; leave the old `mods\TaeRosterMod` where it is. The new launcher will migrate missing data and archive the complete original folder after verification.
4. Extract the player ZIP into the game installation beside `data.win`.
5. Open `mods\Taes Enhanced Roster\Enhanced Roster.bat`.
6. Choose **Roster / Settings → Enhanced Roster → Install / Update**. Follow the prompts. For your own boxers, use the **Boxers** tab; saving a profile does not automatically change the active roster.

The full player README is inside the ZIP, and the launcher opens the Release Guide for you.

## Career compatibility

Choose Roster → Enhanced Career Roster (bundled profiles) or Custom Career Roster (a compatible **full** external roster export, not an individual fighter JSON). Select the existing eligible save and review the preview. It works on careers in their first week, before the first fight. Calendar, opponent, player and other progress remain unchanged when converting an advanced pre-fight day. The original save is backed up before applying. Careers with fight history or later weeks remain protected.

## Launcher updates

The launcher checks GitHub's latest published stable release in a separate background process. The bottom bar shows the installed version and a **Check for Updates** button on every tab. A successful check with no newer stable release displays **Up to Date**. An incomplete release or failed network check displays a different status. The startup check can be turned off on the Roster / Settings tab; manual checks remain available. The launcher continues working offline.

A newer release is offered only when it has both the named player ZIP and its checksum. A manual check that finds a newer complete release offers installation immediately. Confirm to download and verify the release, install only launcher-owned files, retain previous files for rollback and restart the dashboard. If you decline or must close the game first, select **Install Update** in the bottom bar or on the Roster / Settings tab later. Enable **Install updates on startup when safe** to opt in to future automatic installs. The game must be closed; pending actions and unsaved boxer edits are never discarded. Failed automatic attempts do not retry endlessly. **View on GitHub** remains available for manual downloads.

The legacy-folder migration copies and verifies missing data before archiving the entire old folder under `Taes Enhanced Roster Recovery` beside the game's mods folder. Conflicting same-name player files remain recoverable in that archive; conflicting backup records require review rather than automatic overwrite. See the player README for recovery information.

To verify an asset before installing in Windows PowerShell:

```powershell
(Get-FileHash -LiteralPath ".\Bruiser_Enhanced_Roster_v1.0.2.zip" -Algorithm SHA256).Hash
Get-Content -LiteralPath ".\Bruiser_Enhanced_Roster_v1.0.2.zip.sha256"
```

Compare the 64-character SHA-256 value (case does not matter), using the actual downloaded version's filename. The checksum detects unexpected changes or download corruption; it is not an independent signature. Only download releases from Tae's verified, owner-controlled repository.

## Compatibility and support

Windows with Windows PowerShell 5.1 (already part of Windows 10 and 11) and the Steam version of the game. Patches check the game build first and stop if it is not supported. Keep your own copies of important saves.

Found a bug? Open an [issue](https://github.com/brzksmly/Bruiser2D-Enhanced-Roster/issues).

Created by **Tae** · [X @Tashawn](https://x.com/Tashawn)

This is an unofficial fan-made modification; it is not affiliated with, endorsed by, or sponsored by the Bruisers development team. The player ZIP does not include game binaries or saves. You must own your own copy of the game. Fighter presets are fan-made interpretations; third-party names and marks remain the property of their owners.

## License

Closed source. From v1.0.0 on, this repository holds the releases, not the source code. Copyright (c) 2026-2027 Tae. All rights reserved. See [LICENSE.txt](LICENSE.txt).
