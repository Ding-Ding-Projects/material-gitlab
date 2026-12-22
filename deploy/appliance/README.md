# Material GitLab appliance

A bootable Ubuntu 24.04 disk with this fork's GitLab package already installed. On first boot,
`material-gitlab-firstboot.service` runs `gitlab-ctl reconfigure` with `EXTERNAL_URL` set to the
machine's own address and writes that address to the console login screen.

- `build-image.sh` builds it from an Ubuntu 24.04 cloud image (the release the GitLab package is
  built on) and a GitLab `.deb`, checking the cloud image against Ubuntu's `SHA256SUMS`. It needs `libguestfs-tools`, `qemu-utils` and `zstd`.
- `.github/workflows/appliance-image.yml` runs it after each successful Omnibus package run on
  `main` (with the `.deb` checked against that release's `SHA256SUMS.txt`), when these files
  change, or by hand, and publishes an `appliance-*` release with:
  - `material-gitlab-appliance.qcow2` for virtual machines,
  - `material-gitlab-appliance.img.zst` to decompress and write to a USB stick or disk,
  - `APPLIANCE-SHA256SUMS.txt`. Files over 2 GB are split into `.part-NN` pieces.

Not yet verified: booting the published image on real hardware.
