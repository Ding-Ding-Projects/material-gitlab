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

echo "Material GitLab first boot: address $ADDRESS, configuring GitLab (this takes several minutes)"
# external_url lives in gitlab.rb; reconfigure does not read an EXTERNAL_URL variable.
sed -i "s|^external_url .*|external_url 'http://$ADDRESS'|" /etc/gitlab/gitlab.rb
grep -q '^external_url ' /etc/gitlab/gitlab.rb || echo "external_url 'http://$ADDRESS'" >> /etc/gitlab/gitlab.rb
gitlab-ctl reconfigure
echo "Material GitLab first boot: done, open http://$ADDRESS"

cat > /etc/issue <<ISSUE
Material GitLab appliance

  Open GitLab:  http://$ADDRESS
  First sign-in: user root, password in /etc/gitlab/initial_root_password
                 (removed automatically 24 hours after the first reconfigure)
  Owner:        root is the first account and owns this GitLab (administrator).

ISSUE
touch "$MARKER"
