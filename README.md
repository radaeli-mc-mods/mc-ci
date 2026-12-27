# mc-ci

Reusable GitHub Actions pipelines for Minecraft mods in `radaeli-mc-mods`. This repository is under development: use `@main` only in designated canaries until the release flow has been exercised end to end. Do not use the `@v1` templates until a tested `v1` tag exists.

## Pipeline

- Pull requests run the configured checks and a build for each target; jars are retained for seven days. The `result` job aggregates the checks.
- A push to the default branch creates an annotated `v<mod_version>` tag only when `mod_version` changed from the previous commit and the tag does not already exist. A newly created branch does not create a tag. A GitHub App token causes the tag push to trigger the release workflow.
- A matching tag runs the build and waits for approval of the `curseforge` environment before uploading to CurseForge. Mods that [enable Modrinth](#publish-to-modrinth-optional) also wait for a separate approval of the `modrinth` environment. Jars are retained for 90 days; this pipeline does not create GitHub Releases.
- A dependency download that fails with HTTP 429, a server error or a timeout is tried up to seven times, waiting about a minute in total. Other build failures are not retried.

The reusable workflows and composites currently refer to `main` internally. Before cutting `v1.0.0` and `v1`, update those internal references to `v1`, validate the resulting commit using an appropriate canary, and then tag it. Keep major tags current only after verification. A moving major is a trust boundary: protect its tag and review changes to this repository.

## Add a target to an existing version

1. Update the mod's `.github/workflows/release.yml` with the `workflow_dispatch` and `with` blocks from [the release template](templates/release.yml). Keep the reusable workflow ref already used by the mod, provided it includes support for these inputs.
2. In the mod's `curseforge` environment, and in `modrinth` if it is enabled, add a **Branch** deployment rule for the exact default branch. Keep the `v*` tag rule and required reviewers.
3. Merge the loader support and its new target in `.github/mod-pipeline.json` into the default branch. Keep `mod_version` equal to the existing version. The version's tag must already exist in the branch history.
4. In **Actions → Release → Run workflow**, select the default branch, enter the target ID and version, and approve the deployment to each platform. For a mod whose default branch is `main`, the equivalent command is `gh workflow run release.yml --ref main -f target=fabric-1.21.1 -f release-version=0.1.0`.

The manual run uses the selected commit to build and upload only the requested target's primary JAR and any configured attachments. The template skips repository-wide checks on manual runs. Verify that the selected target is missing from every configured platform before dispatching. If only one upload fails, use **Re-run failed jobs**: each platform has its own job, so successful uploads are not repeated. Existing tag-triggered callers can continue releasing the full matrix with their current configuration.

## Prerequisites

- Public mod repositories; install a GitHub App with repository Contents read/write, set organization variable `RELEASE_APP_ID` and organization secret `RELEASE_APP_PRIVATE_KEY`, and make both available to the selected repositories.
- Make the organization secret `CURSEFORGE_TOKEN` available to the selected repositories. Only the protected publish job consumes it. Repositories outside the organization need their own repository secret with the same name.
- To publish any mod to Modrinth, also create the organization secret `MODRINTH_TOKEN` and make it available to those repositories. Use a Modrinth [personal access token](https://modrinth.com/settings/pats) with the `VERSION_CREATE` scope ("Create versions"), from an account that can upload versions to the projects. Modrinth tokens expire: note the date and replace the secret before then.
- Configure a `curseforge` environment in every caller repository with a required reviewer, self-review allowed if desired, and custom deployment policy allowing tags matching `v*`. Environment approvals apply to jobs. Depending on scheduling, matrix jobs may require separate reviews; verify the actual review experience for the canary.
- After the canary PR confirms the exact aggregate check context, run `bash scripts/configure-rulesets.sh OWNER/REPO APP_ID "CHECK_CONTEXT"` to preview repository rulesets; append `--extra-status "CHECK_CONTEXT"` for each additional required job and `--apply` to create them. The branch ruleset requires PRs and that check and blocks force pushes. Two tag rulesets restrict `v*` creation to the App and organization admins, and updates/deletions to organization admins. Rulesets are applied per repository to avoid affecting repos that have not been onboarded. The script refuses to replace existing named rulesets; inspect partial results if an API call fails. Test these policies before relying on them.

## Onboarding

The script defaults to a dry run; it reads the repository metadata and reviewer identity. In the mod checkout run `bash /path/to/mc-ci/scripts/onboard-repo.sh OWNER/REPO REVIEWER --apply --ref main` for a canary. It creates the `curseforge` and `modrinth` environments and copies templates only when the destination files and environments do not already exist. The `modrinth` environment stays unused until the mod enables Modrinth. It does not apply rulesets, delete old workflows, commit changes, or publish; apply rulesets separately after validating the canary status context. Environment creation and policy creation are separate API operations: if interrupted, inspect the environment before retrying. The `--ref v1` option is for after the first validated release.

Edit `.github/mod-pipeline.json`: supply the display name, installed Java versions, checks, CurseForge project ID, release type, and one target per artifact. Each target needs an ID, a single Gradle task, file globs, loaders, game versions, Java version, and mc-publish dependency strings. To publish to Modrinth too, collect the information in [Publish to Modrinth](#publish-to-modrinth-optional). The target Java version must occur in the top-level Java list. The build must yield exactly one primary jar per target; `-javadoc` jars are additional files, while `-sources`, `-dev`, `-dev-shadow`, and `-slim` jars are excluded. Each configured glob must match. Scope globs narrowly if several primary jars are produced.

The version is read from exactly one `mod_version` entry in root `gradle.properties`. `auto` marks versions containing `alpha` as alpha, versions containing `beta` as beta, and all other versions as release; for example, `0.6.0.beta-1` is beta. Fixed `alpha`, `beta`, and `release` values are also supported. Changelog headings may be `## [1.2.3]` or `## 1.2.3`, optionally followed by a date. Missing notes fall back to a compare link when possible. Remove old `auto-tag.yml`, `pr-checks.yml`, and `release-on-tag.yml` in the onboarding PR to avoid duplicate workflows. Tagging now follows `mod_version`, rather than Conventional Commits.

Local, untracked jar dependencies do not exist on GitHub runners. Resolve or commit those dependencies before onboarding affected projects, including sophisticated-backpack-is-addon, minecolonies-butler, sable-horses, hqspeaker-sable-compat and flight-safety-instruments. RoadWeaver and tectonic use hardcoded build versions and are outside this rollout. Known CurseForge IDs from the plan: Copycat Replace `1662789`, Fly by Instruments `1766429`, Hotbar Locker `1702281`, Sophisticated Backpacks Digital Storage `1742266`; verify these against the owning projects before use.

## Publish to Modrinth (optional)

Modrinth is off by default. A mod without a `modrinth` block in `.github/mod-pipeline.json` publishes only to CurseForge and needs no changes.

### Information to collect

Ask the mod's owner for these before enabling it. Do not guess them or copy them from another mod.

| Question | Where it goes |
| --- | --- |
| Should this mod be published to Modrinth? If not, stop here. | Omit the `modrinth` block. |
| Does the Modrinth project already exist? The pipeline uploads versions; it does not create projects. | Create it on Modrinth first. |
| What is the project ID? It is the 8-character ID, not the slug in the URL. Use **Copy ID** in the menu of the project page. | `modrinth.projectId` |
| Where does the mod need to be installed? See the values below. | `modrinth.environment` |
| For each dependency, what is its Modrinth slug, or is it not on Modrinth? | `targets[].dependencies` |
| Does the repository have a `modrinth` environment with a required reviewer? | See step 1 below. |
| Does `MODRINTH_TOKEN` exist, can this repository read it, and does its account have upload permission on the project? | Organization secret. Never put the token in chat, in a file or in a commit. |

### Configuration

1. Create the `modrinth` environment in the mod's repository. New repositories get it from `onboard-repo.sh`. For an existing one, run this from `mc-ci`; it is a dry run until you add `--apply`:

   ```bash
   bash scripts/create-environment.sh OWNER/REPO REVIEWER modrinth
   ```

2. Add the block to `.github/mod-pipeline.json`:

   ```json
   "modrinth": {"projectId": "AABBCCDD", "environment": "client_and_server"}
   ```

3. Pass the token in the mod's `.github/workflows/release.yml`, under `secrets`, as in [the release template](templates/release.yml):

   ```yaml
   MODRINTH_TOKEN: '${{ secrets.MODRINTH_TOKEN }}'
   ```

4. Review the dependencies, as described below.

`environment` uses Modrinth's own names:

| Value | Meaning |
| --- | --- |
| `client_and_server` | Required on both the client and the server. |
| `client_only` | Client only; works with vanilla servers. |
| `client_only_server_optional` | Required on the client, optional on the server. |
| `singleplayer_only` | Works only in singleplayer. |
| `server_only` | Server only; works with vanilla clients. |
| `server_only_client_optional` | Required on the server, optional on the client. |
| `dedicated_server_only` | Works only on a dedicated server. |
| `client_or_server` | Can be installed on either side. |
| `client_or_server_prefers_both` | Can be installed on either side, but works best on both. |

It is required because mc-publish otherwise reports Forge and NeoForge mods as `client_and_server`.

### Dependencies

Both platforms read the same dependency list. By default the ID before the parentheses is used as the slug on both:

| Case | Entry |
| --- | --- |
| Same slug on both platforms | `"fabric-api(required)"` |
| Different IDs | `"r-ui-lib(required){curseforge:1731287}{modrinth:MODRINTH_SLUG}"` |
| Not on Modrinth | `"some-mod(required)#(ignore:modrinth)"` |

Check every slug at `https://modrinth.com/mod/SLUG`. mc-publish drops a dependency it cannot find on Modrinth without a warning, and a slug that belongs to a different project would link the wrong mod.

### Behavior

- The files, version, changelog and release type are the same on both platforms.
- CurseForge jobs run in the `curseforge` environment and Modrinth jobs in `modrinth`. Each one waits for its own approval, so you can publish to one platform and reject the other.
- If `modrinth` is configured but the token is missing, or the `modrinth` environment does not exist or has no required reviewer, the release stops before anything is uploaded. GitHub would otherwise create a missing environment without protection.
- Enabling Modrinth affects the next release. It does not upload versions that are already on CurseForge.

mc-publish is a community action. Modrinth has no official GitHub Action; its official tool is [Minotaur](https://github.com/modrinth/minotaur), a Gradle plugin that would have to be added to each mod's build.

## Validation before rollout

Run the repository self-test. With single-loader and multi-loader canaries on `@main`, verify PRs (including a fork), status-check names and artifacts; pushes with and without version bumps; App-created tags triggering release; manually mismatched tags failing; and approval followed by an alpha upload to CurseForge, and to Modrinth when configured, with correct files, versions, loaders and dependencies. Validate tag protection and repeated or partially failed publishing separately; retrying a partially completed upload may create duplicates. Only then release this CI repository and onboard the remaining mods.

Local script checks: `bash tests/scripts-test.sh` and `python3 -m unittest discover -s tests -p 'test_*.py'`. `self-test.yml` also runs actionlint and zizmor.
