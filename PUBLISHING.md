# Publishing Tae's Enhanced Bruiser2D on GitHub

The source package is ready to upload to a new repository. It is not itself a published GitHub repository. The included workflow uses the actual repository name, so there is no guessed account name or access token embedded in the source.

## Publishing v0.8.0 or a later release

1. If starting from scratch, create a new GitHub repository owned by you. For Tae, use the existing public repository `brzksmly/Bruiser2D-Enhanced-Roster`. Use a public repository if you want anonymous launcher update checks; private repositories cannot be queried anonymously. Review the included assets and licensing first. Do not commit your real installed game folder or account secrets.
2. Extract the source ZIP locally. For an existing repository, update its source with the extracted contents, committing to main (keep the previous tag and history). The repository root is the folder containing this README, `src/`, `tools/` and `.github/`. Use GitHub Desktop, Git, or another Git client to publish the whole root, **including dotfiles and the hidden .github directory**. Do not upload the player ZIP as the source.
3. Push to the `main` branch. Open the repository's **Actions** tab and review **Validate source**. Resolve failures before tagging. Run the visual launcher and gameplay checks on a backed-up Windows installation with the supported game build.
4. After reviewing the files and tests, create and push the exact tag that matches `src/mods/Taes Enhanced Roster/resources/mod-version.txt` (currently `v0.8.0`). The **Build tagged release** workflow runs synthetic Windows and package tests, then creates a draft with the player ZIP and SHA-256 asset. Check the workflow results.
5. Open **Releases**, inspect the draft, update the release notes, and manually **Publish release**. Do not mark a stable release as a prerelease. Only published stable releases with matching assets appear in the launcher's update checker.
6. Download the newly built player ZIP from your published release and install it. Confirm **Check for Updates** in the bottom bar reports **Up to Date** beside the installed version. The local offline build is intentionally unconfigured until built with a repository address. v0.6.0 cannot self-install, and the original v0.6.1 GUI can report Check Failed. Those users should install v0.8.0 manually once. On a backed-up installation of v0.6.2, test the v0.8.0 download, restart, one-time starter setup and preservation of custom boxers/backups.

## Command-line alternative

From the extracted source root in Git Bash or a compatible shell, after creating an empty repository in your GitHub account:

```bash
git init -b main
git add .
git commit -m "Tae's Enhanced Bruiser2D v0.8.0 source"
git remote add origin https://github.com/YOUR_GITHUB_OWNER/YOUR_REPOSITORY.git
git push -u origin main
```

After checking Actions and performing live testing:

```bash
git tag -a v0.8.0 -m "Tae's Enhanced Bruiser2D v0.8.0"
git push origin v0.8.0
```

Replace the uppercase placeholders with your actual owner and repository. Authenticate using your Git client; never commit your credentials. The release workflow uses a job-scoped GitHub-provided token, not a personal access token. It needs permission to create a release; repository or organization settings may restrict this.

## Future releases

- Make your changes in `src/`.
- Update `resources/mod-version.txt`, the README files and changelog to the next numeric version, e.g. `0.6.4`. Do not change a published release's ZIP while keeping the same version if you expect the update checker to notice: it only offers newer versions.
- If distributing a new file, add its path to `tools/release-files.json`; user data and game binaries must never be listed.
- Run local tests and the Windows/live game checks.
- Commit, push, then create the matching new tag. Review the draft ZIP/notes before publishing it.
- Once published as the latest stable release, installed configured launchers will offer it on their next update check.

## Release files

- `Bruiser_Enhanced_Roster_vX.Y.Z.zip`: the player download (extract beside data.win).
- `Bruiser_Enhanced_Roster_vX.Y.Z.zip.sha256`: matching checksum.
- GitHub-generated source archives: for developers, not player installation.

A failed Windows or packaging job blocks draft creation. A successful job does not certify the actual game build. If you manually publish a release, attach both exact named assets produced by `tools/build_release.py` and use a matching vX.Y.Z tag.

## Security and data boundaries

The updater requests public GitHub release metadata, chooses the exact stable tag and named assets, downloads only from HTTPS GitHub asset hosts, verifies SHA-256 and matching GitHub digests when available, checks version, repository, file paths and script syntax, and writes only launcher-owned package files. Backups of existing files and a recovery plan are retained. Player profiles, backup receipts, logs and game data are not update targets. The starter-boxer routine runs after launcher startup, copying only missing profiles with a local one-time marker; neither the active JSONs nor marker is packaged or overwritten by updates. It waits for the dashboard to close normally and requires Bruisers to be closed. Startup automatic installation is opt-in; a failed attempt is not repeated automatically.

The first manual installation of v0.8.0 is recommended for older, unpatched builds. The repaired v0.6.1 GUI can receive update-check results. Validate real Windows migration and a complete newer release update on a disposable installation before claiming live updater compatibility. The checksum uses the same GitHub trust channel, not an independent publisher signature. Keep repository access protected and review every release before publishing.

Before a public upload, choose your source license (if any) and review which original artwork and third-party materials you have permission to distribute. The package intentionally does not choose a license for you.
