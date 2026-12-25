# Publishing Taes Enhanced Roster on GitHub

The source package is ready to upload to a new repository. It is not itself a published GitHub repository. The included workflow uses the actual repository name, so there is no guessed account name or access token embedded in the source.

## First release (v0.6.0)

1. Create a new GitHub repository owned by you, for example `taes-enhanced-roster`. Use a public repository if you want anonymous launcher update checks; private repositories cannot be queried anonymously. Review the included assets and licensing first. Do not commit your real installed game folder or account secrets.
2. Extract the source ZIP locally. The repository root is the folder containing this README, `src/`, `tools/` and `.github/`. Use GitHub Desktop, Git, or another Git client to publish the whole root, **including dotfiles and the hidden .github directory**. Do not upload the player ZIP as the source.
3. Push to the `main` branch. Open the repository's **Actions** tab and review **Validate source**. Resolve failures before tagging. Run the visual launcher and gameplay checks on a backed-up Windows installation with the supported game build.
4. After reviewing the files and tests, create and push the exact tag that matches `src/mods/Taes Enhanced Roster/resources/mod-version.txt` (currently `v0.6.0`). The **Build tagged release** workflow runs synthetic Windows and package tests, then creates a draft with the player ZIP and SHA-256 asset. Check the workflow results.
5. Open **Releases**, inspect the draft, update the release notes, and manually **Publish release**. Do not mark a stable release as a prerelease. Only published stable releases with matching assets appear in the launcher's update checker.
6. Download the newly built player ZIP from your published release and install it. Confirm **Game & Tools → Check for Updates** reports the installed stable version. The local offline ZIP is intentionally unconfigured until built with a repository address.

## Command-line alternative

From the extracted source root in Git Bash or a compatible shell, after creating an empty repository in your GitHub account:

```bash
git init -b main
git add .
git commit -m "Taes Enhanced Roster v0.6.0 source"
git remote add origin https://github.com/YOUR_GITHUB_OWNER/YOUR_REPOSITORY.git
git push -u origin main
```

After checking Actions and performing live testing:

```bash
git tag -a v0.6.0 -m "Taes Enhanced Roster v0.6.0"
git push origin v0.6.0
```

Replace the uppercase placeholders with your actual owner and repository. Authenticate using your Git client; never commit your credentials. The release workflow uses a job-scoped GitHub-provided token, not a personal access token. It needs permission to create a release; repository or organization settings may restrict this.

## Future releases

- Make your changes in `src/`.
- Update `resources/mod-version.txt`, the README files and changelog to the next numeric version, e.g. `0.6.1`. Do not change a published release's ZIP while keeping the same version if you expect the update checker to notice: it only offers newer versions.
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

The updater only sends a public release metadata request to GitHub for the configured repository, accepts stable versions, constructs a release URL from the validated owner/repository and tag, and opens that URL only on user action. It does not send saves, logs, boxer profiles, installation paths or credentials. It never runs a remote script or updates game data. Network failures and rate limiting are nonfatal.

This release has update discovery, not unattended installation. Verify live behavior first before building a self-installing updater with authenticated distribution, staging, game/launcher shutdown, validated paths, preservation of user data, and rollback. Do not use the source ZIP as an installer.

Before a public upload, choose your source license (if any) and review which original artwork and third-party materials you have permission to distribute. The package intentionally does not choose a license for you.
