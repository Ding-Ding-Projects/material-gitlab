---
name: material-gitlab-operations
description: How to build, test, package, release, verify and recover every part of material-gitlab (the GitLab overlay, Material GitLab Host, GitLab Instant, the Pages site, the .deb, the appliance image). Use before changing or releasing any of them, so the routes below are reused instead of rediscovered.
---

# material-gitlab operations

All paths are relative to the repository root. Run commands from the folder named in each block.

## 1. Surfaces and where they live

| Surface | Folder | Release workflow | Release tag |
| --- | --- | --- | --- |
| GitLab feature layer (Material Design 3) | `app/assets/javascripts/material_system`, `app/assets/stylesheets/md3` | `omnibus-package.yml` | `omnibus-*` |
| Material GitLab Host (Electron) | `tools/material-gitlab-deployer` | `windows-release.yml` | `windows-*` |
| GitLab Instant (Electron) | `tools/material-gitlab-instant` | `windows-release.yml` | `windows-*` |
| Pages site | `site` | `pages.yml` | none (Pages deploy) |
| Appliance image | `deploy/appliance` | `appliance-image.yml` | `appliance-*` |

## 2. Build and test locally

Host:

```bash
cd tools/material-gitlab-deployer && npm ci && npm test
```

Instant:

```bash
cd tools/material-gitlab-instant && npm ci && npm run build && npm test
```

Site:

```bash
cd site && npm ci && npm test && npx vite build
```

Feature layer stylesheet compile check:

```bash
npx sass --no-source-map app/assets/stylesheets/md3/index.scss /tmp/md3.css
```

Public wording check, required before every commit (this repository is public):

```bash
node scripts/verify-public-vocabulary.mjs
```

It lists file and line only, never the matched words. Any new location in a file you touched must be fixed before committing; older locations are tracked separately.

## 3. Package (Windows)

Each app folder has `build.bat /s` (build) and `build-installer.bat /s` (unsigned Squirrel `Setup.exe`, `RELEASES`, full `.nupkg`, and `Portable.exe`). CI runs exactly these in `windows-release.yml` on every push to `main`.

## 4. Releases are published by GitHub Actions only

- Every push to `main` starts `windows-release.yml`. Newer pushes cancel older runs in progress, so only the last of a burst publishes. Wait for the run to finish before claiming a release.
- `omnibus-package.yml` builds the `.deb` (about 2 h 20 min). A successful run triggers `appliance-image.yml`.
- `pages.yml` rebuilds the site and writes release cards from `site/scripts/fetch-releases.mjs`.

Check runs:

```bash
gh api "repos/Ding-Ding-Projects/material-gitlab/actions/runs?per_page=8" --jq '.workflow_runs[] | "\(.name) | \(.head_sha[0:7]) | \(.status) | \(.conclusion)"'
```

Read a release back:

```bash
gh api repos/Ding-Ding-Projects/material-gitlab/releases/latest --jq '.tag_name, [.assets[].name]'
```

## 5. Shared sources (change in one place)

- FAQ: `site/data/faq.json`. The site renders it; both apps get a generated `faq.js` from their `scripts/copy-assets.mjs`.
- PATH helper: `tools/material-gitlab-deployer/src/core/pathLauncher.ts` and its copy in `tools/material-gitlab-instant/src/main/pathLauncher.ts`. A Host test fails if they differ.

## 6. Evidence

Screenshots go under `site/evidence/` with the capture date in the file name. Describe what each screen shows in its alt text.

## 7. Recovery

- A cancelled Windows run is normal after a newer push; the newest run publishes.
- An appliance build that fails on guest networking: the build uses `virt-customize --no-network` and downloads `.deb` dependencies in an `ubuntu:24.04` container first. Keep the base image on Ubuntu 24.04; the GitLab package needs glibc 2.38.
- A red site test: run `cd site && npm test` and read the first failing assertion; `scripts/site-contract-gate.mjs` runs after the unit tests.
