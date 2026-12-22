#!/bin/sh
# First boot of the Material GitLab appliance image: configure GitLab for this machine's
# address, then show where to open it on the console login screen. Runs once; the marker
# file stops it from running again.
set -eu
MARKER=/var/lib/material-gitlab/firstboot.done
[ -f "$MARKER" ] && exit 0
mkdir -p /var/lib/material-gitlab

# Wait up to two minutes for a network address.
i=0
ADDRESS=''
while [ "$i" -lt 60 ]; do
  ADDRESS=$(hostname -I 2>/dev/null | awk '{print $1}')
  [ -n "$ADDRESS" ] && break
  i=$((i + 1))
  sleep 2
done
[ -n "$ADDRESS" ] || ADDRESS=127.0.0.1

EXTERNAL_URL="http://$ADDRESS" gitlab-ctl reconfigure

cat > /etc/issue <<ISSUE
Material GitLab appliance

  Open GitLab:  http://$ADDRESS
  First sign-in: user root, password in /etc/gitlab/initial_root_password
                 (removed automatically 24 hours after the first reconfigure)
  Owner:        root is the first account and owns this GitLab (administrator).

ISSUE
touch "$MARKER"
