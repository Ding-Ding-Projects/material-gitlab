#!/usr/bin/env bash
# Let Workhorse fetch the Go toolchain its go.mod asks for.
#
# Usage: patch-go-toolchain.sh <omnibus-gitlab-dir>
#
# The fork's application tree follows GitLab master (19.8-pre), whose workhorse/go.mod
# says "go 1.27.0". The released omnibus-gitlab that builds it (19.7) pins Workhorse to
# GOTOOLCHAIN=local, and its builder image ships Go 1.26, so the build stops with
#   go: go.mod requires go >= 1.27.0 (running go 1.26.10; GOTOOLCHAIN=local)
# exactly as run 51374580020 did. GOTOOLCHAIN=auto makes the go command download the
# official toolchain named in go.mod (checked against sum.golang.org) for that one build.
# When omnibus ships a builder with Go 1.27, local and auto behave the same.

source "$(dirname "${BASH_SOURCE[0]}")/common.sh"

omnibus_dir="${1:?usage: patch-go-toolchain.sh <omnibus-gitlab-dir>}"
file="$omnibus_dir/config/software/gitlab-rails.rb"
test -f "$file" || die "$file is missing; the omnibus layout has changed and this patch needs revisiting."

python3 - "$file" <<'PY'
import difflib, pathlib, sys
path = pathlib.Path(sys.argv[1])
before = path.read_text(encoding='utf-8')
old = "workhorse_env = { 'GOTOOLCHAIN' => 'local' }"
new = "workhorse_env = { 'GOTOOLCHAIN' => 'auto' }"
count = before.count(old)
if count != 1:
    sys.exit('expected exactly one Workhorse GOTOOLCHAIN anchor, found %d; refusing to patch blind' % count)
after = before.replace(old, new)
path.write_text(after, encoding='utf-8', newline='')
sys.stdout.writelines(difflib.unified_diff(before.splitlines(True), after.splitlines(True), 'a/config/software/gitlab-rails.rb', 'b/config/software/gitlab-rails.rb'))
print('Workhorse may now fetch the Go toolchain its go.mod names')
PY
