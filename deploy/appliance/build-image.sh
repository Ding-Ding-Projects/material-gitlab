#!/usr/bin/env bash
# Builds the Material GitLab appliance image: a Debian 12 cloud image with this fork's
# GitLab package installed and a first-boot service that configures it for the machine's
# address. Inputs are verified against their published checksums before use.
#
# Usage: build-image.sh <gitlab .deb> <output directory>
# Needs: libguestfs-tools, qemu-utils, zstd, curl, and a readable /boot/vmlinuz.
set -euo pipefail

DEB="$1"
OUT="$2"
HERE="$(cd "$(dirname "$0")" && pwd)"
WORK="$(mktemp -d)"
trap 'rm -rf -- "$WORK"' EXIT
mkdir -p "$OUT"

BASE_URL='https://cloud.debian.org/images/cloud/bookworm/latest'
BASE='debian-12-genericcloud-amd64.qcow2'
curl -fsSLo "$WORK/$BASE" "$BASE_URL/$BASE"
curl -fsSLo "$WORK/SHA512SUMS" "$BASE_URL/SHA512SUMS"
(cd "$WORK" && grep " $BASE\$" SHA512SUMS | sha512sum -c -)

# The image's resolver points at a local stub that does not exist while it is being built,
# so the build uses QEMU's user-network resolver (10.0.2.3) and puts the original back after.

# Grow the disk so the package (about 3 GB unpacked) and repositories fit.
qemu-img create -f qcow2 "$WORK/appliance.qcow2" 32G
virt-resize --expand /dev/sda1 "$WORK/$BASE" "$WORK/appliance.qcow2"

cp "$DEB" "$WORK/gitlab.deb"
export LIBGUESTFS_BACKEND=direct
virt-customize -a "$WORK/appliance.qcow2" --network \
  --hostname material-gitlab \
  --run-command 'cp -P /etc/resolv.conf /etc/resolv.conf.image && rm -f /etc/resolv.conf && echo nameserver 10.0.2.3 > /etc/resolv.conf' \
  --run-command 'apt-get update' \
  --install 'curl,openssh-server,ca-certificates,tzdata,perl' \
  --copy-in "$WORK/gitlab.deb:/root" \
  --run-command 'DEBIAN_FRONTEND=noninteractive apt-get install -y /root/gitlab.deb && rm -f /root/gitlab.deb && apt-get clean' \
  --upload "$HERE/material-gitlab-firstboot.sh:/usr/local/sbin/material-gitlab-firstboot" \
  --chmod '0755:/usr/local/sbin/material-gitlab-firstboot' \
  --upload "$HERE/material-gitlab-firstboot.service:/etc/systemd/system/material-gitlab-firstboot.service" \
  --run-command 'systemctl enable material-gitlab-firstboot.service' \
  --run-command 'rm -f /etc/resolv.conf && mv -f /etc/resolv.conf.image /etc/resolv.conf' \
  --run-command 'fstrim -av || true'

# Two outputs: a compressed qcow2 for virtual machines and a zstd raw disk for USB sticks.
qemu-img convert -c -O qcow2 "$WORK/appliance.qcow2" "$OUT/material-gitlab-appliance.qcow2"
qemu-img convert -O raw "$WORK/appliance.qcow2" "$WORK/appliance.img"
zstd -T0 -10 --rm -o "$OUT/material-gitlab-appliance.img.zst" "$WORK/appliance.img"

# GitHub release assets are limited to 2 GiB each, so larger files are split into parts
# that join back with: cat name.part-* > name
for file in "$OUT"/material-gitlab-appliance.*; do
  if [ "$(stat -c %s "$file")" -gt 2000000000 ]; then
    split -b 1900M -d -a 2 "$file" "$file.part-"
    rm -f "$file"
  fi
done
(cd "$OUT" && sha256sum material-gitlab-appliance.* > APPLIANCE-SHA256SUMS.txt)
ls -l "$OUT"
