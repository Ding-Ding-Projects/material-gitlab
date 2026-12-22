# Closeout prompt

Copy the block below into the next agent session to continue this work.

```text
Continue the Material Design 3 redesign of Ding-Ding-Projects/material-gitlab on main.

Read skills/material-gitlab-operations/SKILL.md first: it has the build, test, release and
recovery routes. Run node scripts/verify-public-vocabulary.mjs before every commit; this
repository is public, so use plain literal names in every file.

State on 2026-12-22:
- Material GitLab Host (tools/material-gitlab-deployer) and GitLab Instant
  (tools/material-gitlab-instant) use Material 3 styles with motion, Material Symbols icons,
  and a Classic look switch that swaps to plain standard controls with no animation.
- Host has: Docker or appliance choice in setup, a shared FAQ page, a 3-hourly clean-up
  reminder, Update coming soon (live Windows build progress), a right-click tab menu with
  shortcuts, action sounds, personal vocabulary with drop-to-apply, and a quick address field.
- Both installers put their command on the user PATH (material-gitlab-host, gitlab-instant)
  and a local build-installer.bat run ends with a published GitHub release.
- The site (site/) renders the shared FAQ from site/data/faq.json and the clean-up reminder.
- The appliance image (deploy/appliance, appliance-image.yml) builds on Ubuntu 24.04 and has
  not been boot-tested yet.
- Not yet done: boot-test the appliance image; give GitLab Instant the Host's sounds,
  vocabulary drop, Update coming soon and self-update; the remaining feature list items such as
  a Base64 toolkit, offline documentation browser, data folder choice and rich text editing.

Keep every existing feature when redesigning. Push small commits to main and keep the
Windows release, Pages and package workflows green.
```
