#!/usr/bin/env bash
# Make the frontend-islands node_modules cleanup in gitlab-rails.rb unconditional.
#
# Usage: patch-frontend-islands-cleanup.sh <omnibus-gitlab-dir>
#
# Upstream deletes ee/frontend_islands/node_modules only when the build is flagged EE.
# This fork is an EE-layout tree packaged under the CE project, so the islands workspace
# is built during asset compilation (yarn installs every linux-x64 optional binary, the
# musl variants included) and then shipped inside the package. The omnibus health check
# then finds .node files linked against libc.musl-x86_64.so.1 and fails the whole build
# after two hours of real compilation. That is exactly how run 34239883194 ended.
#
# Removing the guard costs nothing on a tree without ee/: `delete` tolerates a missing
# path, and the find is wrapped in a directory test.

source "$(dirname "${BASH_SOURCE[0]}")/common.sh"

omnibus_dir="${1:?usage: patch-frontend-islands-cleanup.sh <omnibus-gitlab-dir>}"
file="$omnibus_dir/config/software/gitlab-rails.rb"
test -f "$file" || die "$file is missing; the omnibus layout has changed and this patch needs revisiting."

python3 - "$file" <<'PY'
import difflib, pathlib, sys
path = pathlib.Path(sys.argv[1])
before = path.read_text(encoding='utf-8')
old_delete = '  delete "#{install_dir}/embedded/service/gitlab-rails/ee/frontend_islands/node_modules" if EE\n'
if before.count(old_delete) != 1:
    sys.exit('expected exactly one delete anchor guarded by "if EE", found %d; refusing to patch blind' % before.count(old_delete))
# The find that clears apps/*/node_modules has changed wording between omnibus releases
# (19.7 wraps it in a directory test of its own), so any frontend_islands line that ends in
# "if EE" loses only that guard; the command itself stays exactly as upstream wrote it.
lines = before.splitlines(True)
guarded = [i for i, l in enumerate(lines) if ('frontend_islands' in l or 'fe_islands' in l) and l.rstrip('\n').endswith(' if EE')]
finds = [i for i in guarded if 'find ' in lines[i] or 'fe_islands_apps_dir' in lines[i]]
if len(finds) != 1:
    sys.exit('expected exactly one find anchor guarded by "if EE", found %d; refusing to patch blind' % len(finds))
for i in guarded:
    lines[i] = lines[i].rstrip('\n')[:-len(' if EE')] + '\n'
after = ''.join(lines)
path.write_text(after, encoding='utf-8', newline='')
sys.stdout.writelines(difflib.unified_diff(before.splitlines(True), after.splitlines(True), 'a/config/software/gitlab-rails.rb', 'b/config/software/gitlab-rails.rb'))
print('frontend-islands node_modules cleanup is now unconditional')
PY

# Nothing may still remove that directory conditionally.
if grep -nE '(frontend_islands|fe_islands).*if EE' "$file"; then
  die "a conditional frontend_islands cleanup survived the patch"
fi
