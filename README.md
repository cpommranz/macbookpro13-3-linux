# macbookpro13-3-linux

Driver fixes and configuration for the Apple **MacBookPro13,3** (15", 2016)
and **MacBookPro14,3** (15", 2017), both with Touch Bar and Radeon, on
**Ubuntu 26.04**. Suspend works properly
with them:

- the **Radeon** survives deep sleep (S3);
- **Wi-Fi** (BCM43602) reconnects after S3, and works with kernel 7.0.0-45
  and later;
- the **Thunderbolt 3/USB-C** controllers survive sleep, and a Thunderbolt
  dock with monitors keeps working across s2idle;
- the suspend mode is chosen per suspend: deep (S3, low drain) when
  possible, s2idle when something is attached to USB-C.

Everything ships as Debian packages. Three patched drivers are built locally
by DKMS from Ubuntu's own kernel source, and are rebuilt automatically on
kernel updates.

**Supported hardware: MacBookPro13,3 and MacBookPro14,3** (MacBook Pro
15-inch, 2016 and 2017, model A1707), with Ubuntu 26.04 and its
`7.0.0-*-generic` kernel. Some patches are generic (amdgpu gmc v8,
Thunderbolt 0001/0003/0004, and Wi-Fi 0002). The Thunderbolt power management
(0002) is specific to Apple's Alpine Ridge controllers, with a DMI-keyed GPIO
map (the same on both models). The Wi-Fi S3 patch (0001) is limited to the
MacBookPro13,3 by DMI; the MacBookPro14,3 needs a udev rule instead
(`docs/wifi.md`).

**Not covered here:** the keyboard and trackpad (`applespi`, in mainline
Linux), the Touch Bar (T1/iBridge, out-of-tree `apple-ibridge` drivers) and
audio (Cirrus CS8409, out-of-tree `snd_hda_macbookpro`). Use the community
drivers for those. `mbp-sleeptest` and `mbp-report` look at them after
resume if they are installed, but they don't come from this repository.

## Symptoms this fixes

On a MacBook Pro 15-inch 2016 (MacBookPro13,3, Radeon Pro 450/455/460,
Polaris 11) with Linux, after suspend/resume (S3, deep sleep):

- Black screen or frozen desktop after wake, Radeon dead until reboot:
  ```
  SMU load firmware failed
  amdgpu_device_ip_resume failed (-22)
  ```
- USB-C ports, the Thunderbolt 3 dock and its external monitors dead after
  any sleep (S3 or s2idle), Alpine Ridge controllers gone:
  ```
  pcieport 0000:04:00.0: Unable to change power state from D0 to D3hot, device inaccessible
  thunderbolt 0000:06:00.0: not ready 1023ms after resume; giving up
  ```
- BCM43602 Wi-Fi scans but can't connect after sleep, until a cold boot:
  ```
  CTRL-EVENT-ASSOC-REJECT bssid=00:00:00:00:00:00 status_code=16
  ```
- The dock's monitors stay dark after s2idle.
- After booting with a dock or monitor attached, the internal panel stays
  dark, also after unplugging the dock (`docs/panel.md`).

The 460 variant has the same GPU family but was not tested.

## Before you start

- **Panel on the Intel GPU.** These fixes are tested with the internal
  panel driven by the Intel iGPU and the Radeon kept on for the external
  outputs. That needs the firmware variable `gpu-power-prefs` set to Intel.
  Set it once and reboot. Writing efivars needs bash's builtin `printf`,
  because Ubuntu's `dd`/`tee` can't write them:

  ```bash
  VAR=/sys/firmware/efi/efivars/gpu-power-prefs-fa4ce28d-b62f-4c99-9cc3-6815686e30f9
  [ -e "$VAR" ] && sudo chattr -i "$VAR"
  sudo bash -c 'printf "$1" > "$2"' _ '\007\000\000\000\001\000\000\000' "$VAR"
  od -An -tx1 "$VAR"     # last four bytes: 01 00 00 00 = Intel
  ```

  An NVRAM reset (Cmd+Opt+P+R) or macOS can reset it.

## Install

1. Bring the system up to date and reboot, so the running kernel is the
   newest one:

   ```bash
   sudo apt update && sudo apt full-upgrade && sudo reboot
   ```

   The drivers are built from `linux-source-7.0.0`, and only for the kernel
   that package belongs to. Compare `apt policy linux-source-7.0.0` (e.g.
   `7.0.0-43.43`) with `uname -r` (e.g. `7.0.0-43-generic`): the `7.0.0-NN`
   part must be the same. If they don't, DKMS skips the build and
   `mbp-report` shows **NOT ACTIVE**. Update both packages and reboot into
   the matching kernel.

2. Install from the PPA (recommended) and reboot. Installing builds the
   three drivers through DKMS; amdgpu alone takes about 10–15 minutes, so
   let apt finish:

   ```bash
   sudo add-apt-repository ppa:cpommranz/macbookpro13-3-linux
   sudo apt install mbp133-support
   sudo reboot
   ```

   New versions are uploaded to `ppa:cpommranz/macbookpro13-3-linux-testing`
   first and copied to the PPA above after testing. Use the testing PPA only
   if you want to help test.

   **Or build the packages yourself** (details in `docs/packaging.md`):

   ```bash
   sudo apt install build-essential dpkg-dev git
   git clone https://github.com/cpommranz/macbookpro13-3-linux.git && cd macbookpro13-3-linux
   sudo apt build-dep ./
   dpkg-buildpackage -us -uc -b
   ```

   Then install them and reboot:

   ```bash
   sudo apt install ../mbp133-support_*_all.deb ../mbp133-dkms-common_*_all.deb \
       ../*-mbp133-dkms_*_all.deb
   sudo reboot
   ```

| Package | What it does |
|---|---|
| `mbp133-support` | Intel GPU as GNOME's primary GPU (when the panel is routed to it), suspend mode chosen per suspend, check of the driver fixes after boot, Wi-Fi driver options, keeps the Wi-Fi and Radeon drivers out of the initramfs, panel works after booting with the dock attached (`docs/panel.md`). Tools: `mbp-report`, `mbp-sleeptest`. |
| `amdgpu-mbp133-dkms` | Patched Radeon driver (`docs/amdgpu.md`). |
| `thunderbolt-mbp133-dkms` | Patched Thunderbolt driver (`docs/thunderbolt.md`). |
| `brcmfmac-mbp133-dkms` | Patched Wi-Fi driver (`docs/wifi.md`). |
| `mbp133-dkms-common` | Makes sure a driver that fails to build never breaks updates, and rebuilds the drivers when the kernel source arrives. |

The stock drivers stay installed. The patched ones go to `updates/dkms` and
take precedence.

## Check that it works

    mbp-report                 # run with sudo for a few more checks

Under **Driver fixes**, `status: ACTIVE` with `dkms` for amdgpu, thunderbolt
and brcmfmac means the fixes are in use. The journal says the same after
every boot:

    journalctl -b -t mbp133-fixes-check
    # ok:      MacBook Pro driver fixes active for 7.0.0-43-generic: amdgpu=dkms ...
    # problem: WARNING: MacBook Pro driver fixes NOT active for ...

`sudo mbp-sleeptest -m deep -n 3` runs automated suspend/resume cycles and
checks the Radeon, Thunderbolt, dock, displays and Wi-Fi after each one.

When reporting a problem, attach the output of `sudo mbp-report -o
report.txt`. It contains no passwords, network names or MAC addresses.

## Sleep

Before every suspend (lid close, menu, `systemctl suspend`) the mode is chosen:

- **deep (S3)** when nothing is plugged into USB-C (a charger alone is fine)
  **and** the driver fixes are active. Very low drain.
- **s2idle** otherwise. Higher drain, but nothing plugged in is lost.

S3 with a Thunderbolt/USB-C device attached is not supported by the
hardware/firmware combination (`docs/thunderbolt.md`). The reason for each
choice is in `journalctl -b -t mbp133-sleep-mode`;
`/usr/libexec/mbp133/sleep-mode --check` shows what the next suspend would
use. A device plugged in at the last moment before sleep, e.g. while closing
the lid, can still be lost: unplug it and reboot. Details are in
`docs/sleep-mode.md`.

## Kernel updates

With every Ubuntu kernel update, DKMS rebuilds the three drivers for the new
kernel, as soon as the matching `linux-source-7.0.0` update is installed too
(normally in the same run). The new kernel is used after a reboot.

If the drivers can't be built for a kernel, updates still install normally.
The machine then runs the stock drivers, suspends with s2idle only, and the
boot check logs a warning. That happens when Ubuntu moves the HWE kernel to
a new series, when a patch no longer applies, or on an older kernel picked in
GRUB. Nothing breaks, but sleep uses more battery until the packages are
updated for that kernel. `docs/packaging.md` ("When the fixes are not
active") explains what to check.

## Limitations

- MacBookPro13,3/14,3 and Ubuntu 26.04 only. The patches in
  `dkms/*/patches/` may help on other distributions, but are tested only on
  these machines.
- No S3 with a Thunderbolt/USB-C device attached (s2idle is used instead).
- Only the panel-on-Intel setup ("Radeon on") is supported. Without a loaded
  amdgpu, suspend stays on s2idle.

## Repository layout

- `dkms/`: the three DKMS drivers (patches, build scripts).
- `config/`, `tools/`: udev rule, systemd units, sleep and modprobe
  configuration; `mbp-report`, `mbp-sleeptest` and the sleep-mode helpers.
- `debian/`: packaging. `docs/packaging.md` covers building, installing,
  kernel updates and rollback.
- `docs/`: background for each driver (`amdgpu.md`, `thunderbolt.md`,
  `wifi.md`) and the sleep-mode policy (`sleep-mode.md`).

## License and AI assistance

Licensed under the GNU General Public License, version 2 only (`LICENSE`).
The kernel patches modify GPL-2.0 Linux code and keep the licenses of the
files they touch. Contributions are accepted under the same license.

The initial code, patches and documentation were developed with the help of
an AI coding assistant, and reviewed, tested on the hardware and signed off
by the author.
