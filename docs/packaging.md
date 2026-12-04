# Building and installing the packages

This page covers building the Debian packages yourself, what happens on
kernel updates, what to do when the fixes are not active, and how to roll
back. The quick start is in `README.md`.

## Requirements

- A MacBookPro13,3 with Ubuntu 26.04 and its `7.0.0-*-generic` kernel.
- The firmware variable `gpu-power-prefs` set to Intel (see `README.md`).
- **The running kernel must match the installed `linux-source-7.0.0`.** The
  drivers are built from that package, and only for the kernel it belongs to.
  Compare `apt policy linux-source-7.0.0` (e.g. `7.0.0-43.43`) with
  `uname -r` (e.g. `7.0.0-43-generic`): the `7.0.0-NN` part must be the same.
  Before installing, run `sudo apt update && sudo apt full-upgrade` and reboot.

## Build

```bash
sudo apt install build-essential dpkg-dev git lintian
git clone https://github.com/cpommranz/macbookpro13-3-linux.git && cd macbookpro13-3-linux
sudo apt build-dep ./                 # debhelper, dh-dkms, linux-source-7.0.0, ...
dpkg-buildpackage -us -uc -b          # .debs in the parent directory
lintian --profile ubuntu ../mbp133-support_*_amd64.changes   # optional
```

The build checks that every driver's patches still apply to the installed
linux-source; if one doesn't, the build fails. To skip that check:
`DEB_BUILD_OPTIONS=nocheck dpkg-buildpackage -us -uc -b -Pnocheck`.

## Install and check

Prebuilt packages are in `ppa:cpommranz/macbookpro13-3-linux` (see
`README.md`). To install packages you built yourself:

```bash
sudo apt install ../mbp133-support_*_all.deb ../mbp133-dkms-common_*_all.deb \
    ../*-mbp133-dkms_*_all.deb
sudo reboot
```

Installing builds the three drivers through DKMS; amdgpu alone takes about
10–15 minutes. After the reboot, `mbp-report` should show the driver fixes as
`ACTIVE`, and `journalctl -b -t mbp133-fixes-check` should say they are
active (about 90 s after boot).

Keep the previous kernel installed (Ubuntu does this by default). If a driver
ever breaks the boot, choose an older kernel under "Advanced options" in GRUB
(hold Shift at power-on), or use recovery mode and remove the package.

## Kernel updates

| What happens | Result |
|---|---|
| Kernel and matching `linux-source-7.0.0` update arrive (normally together) | DKMS rebuilds the drivers for the new kernel; they are used after the reboot. |
| linux-source arrives after the kernel | The drivers are built when it arrives. |
| The drivers can't be built (new HWE kernel series, a patch no longer applies, an older kernel) | Updates still install normally. That kernel runs the stock drivers, suspend stays on s2idle, and the boot check logs a warning. |

An older kernel keeps the drivers it was built with until the next update of
the driver packages, and uses the stock drivers after that.

### Automatic updates from the PPA

Ubuntu's unattended-upgrades only installs from `-security` by default. To
get the PPA and the matching kernel, headers and `linux-source` from
`-updates` automatically, create
`/etc/apt/apt.conf.d/51mbp133-unattended-upgrades`:

```
Unattended-Upgrade::Origins-Pattern {
        "origin=LP-PPA-cpommranz-macbookpro13-3-linux,codename=${distro_codename}";
        "origin=Ubuntu,archive=${distro_codename}-updates";
};
```

`sudo unattended-upgrade --dry-run --debug` shows whether the PPA is picked up.

## When the fixes are not active

The boot check (`journalctl -b -t mbp133-fixes-check`, `systemctl --failed`)
or `mbp-report` says `NOT ACTIVE`. The machine keeps working, but suspends
with s2idle only. In `sudo mbp-report`:

- **Version guard MISMATCH:** `linux-source-7.0.0` doesn't belong to the
  running kernel. Either the matching linux-source update is still to come
  (the drivers are built when it arrives), or the kernel is from a new
  series, or it is older. A new series needs a new release of these packages.
- **DKMS status without `installed` for the running kernel:** the build
  failed. The log is in `/var/lib/dkms/<driver>/<version>/build/make.log`.
  Retry with `sudo dkms autoinstall -k "$(uname -r)"`.
- **`stock` although DKMS says installed:** the initramfs has the stock
  module. Run `sudo update-initramfs -u -k "$(uname -r)"` and reboot.
- **`stale`:** the module was rebuilt since boot. Reboot.
- **`orphan`:** the loaded module no longer exists on disk (from an old
  initramfs). Update the initramfs as above and reboot.

## Rollback

- **One machine:** downgrade all packages of the source together
  (`sudo apt install mbp133-support=1.0 amdgpu-mbp133-dkms=1.0 …`; the
  versions must be the same), as long as the old version is still available,
  e.g. in `/var/cache/apt/archives`. Or remove one driver package, e.g.
  `sudo apt remove amdgpu-mbp133-dkms` (this also removes `mbp133-support`).
  The module is removed and the initramfs updated, so the next boot uses the
  stock driver.
- **No desktop:** in GRUB, "Advanced options" → an older kernel, or recovery
  mode → root shell, then remove the package as above.

## Versioning

- Debian version (`debian/changelog`): `1.0`, `1.1`, …, the same for all
  packages, raised for every release.
- DKMS version: `PACKAGE_VERSION` in `dkms/<driver>/dkms.conf`. Bump it when
  that driver's patches change.

## Technical details

- **Packages:** one source package builds `mbp133-support` (configuration,
  sleep mode, boot check, tools), `mbp133-dkms-common` (DKMS policy and
  helpers in `/usr/libexec/mbp133/`) and one `<driver>-mbp133-dkms` per
  driver, which installs `dkms/<driver>/` plus the shared
  `dkms/mbp133-dkms-build.sh` to `/usr/src/<driver>-<version>/`.
  `debian/scripts/dkms-prepare` stages any `*-dkms` package listed in
  `debian/control`. To add a driver, create `dkms/<name>-mbp133/` in the same
  layout, copy a stanza in `debian/control` and add it to the `Depends` of
  `mbp133-support`.
- **Version guard:** each `dkms.conf` sets `BUILD_EXCLUSIVE_KERNEL` from the
  installed linux-source, e.g. `^7\.0\.0-43-generic$`. DKMS skips any other
  kernel (exit status 77), which apt and the kernel hooks don't treat as an
  error. `build.sh` checks the same.
- **Build errors don't fail apt:** `mbp133-dkms-common` ships
  `/etc/dkms/no-autoinstall-errors`. This applies to every DKMS module on the
  machine. To make apt fail loudly instead, remove it from
  `debian/mbp133-dkms-common.install`.
- **Late linux-source:** a dpkg trigger on `/usr/src/linux-source-7.0.0`
  runs `dkms-rebuild`. A working build for the same kernel is only replaced
  after the new source has built successfully.
- **Initramfs:** thunderbolt is in the initramfs. The packages update the
  initramfs of every kernel the module is, or was, installed for. dracut
  would include every loaded DKMS module; two are kept out:
  - brcmfmac (`config/dracut/90-mbp133-omit-brcmfmac.conf`), because the
    DKMS brcmfmac would be included without `brcmfmac-wcc`;
  - amdgpu (`config/dracut/90-mbp133-omit-amdgpu.conf`), because it loaded
    during the LUKS password prompt: Plymouth tried the Radeon's panel-less
    eDP, the screen went black for a moment and keystrokes were lost.
- **Headers:** the DKMS packages depend on
  `linux-headers-generic-hwe-26.04 | linux-headers-generic`; without headers
  DKMS builds nothing.
- **New kernel series:** to follow one, change `KSERIES` in `debian/rules`
  and `linux-source-7.0.0` in `debian/control`, rebase the patches, release.
- **Compile test** of one driver as a normal user:
  `dkms/<driver>/build.sh "$(uname -r)"` (output in `dkms/<driver>/build/`).
- **Manual DKMS install** (no rebuild trigger, initramfs handling, sleep-mode
  policy or boot check; the guard still applies):

  ```bash
  d=amdgpu-mbp133; v=1.0                      # or thunderbolt-mbp133, brcmfmac-mbp133
  sudo cp -r dkms/$d /usr/src/$d-$v
  sudo cp dkms/mbp133-dkms-build.sh /usr/src/$d-$v/
  sudo dkms install $d/$v
  sudo update-initramfs -u -k "$(uname -r)"
  ```

  For amdgpu and brcmfmac, install the matching
  `config/dracut/90-mbp133-omit-*.conf` to `/etc/dracut.conf.d/` first.
