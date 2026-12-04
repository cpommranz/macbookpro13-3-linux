# thunderbolt: Alpine Ridge controllers across sleep

**In short:** with the stock driver, both Thunderbolt 3 controllers (all four
USB-C ports) are dead after any suspend until reboot, together with the
dock, its USB devices and monitors. With the patched driver they survive
s2idle with or without a dock, and S3 when nothing is attached. A device that
is attached **during** S3 is lost until it is unplugged, so the sleep-mode
policy uses s2idle whenever something is plugged in (`docs/sleep-mode.md`).

Package `thunderbolt-mbp133-dkms`, patches `dkms/thunderbolt-mbp133/patches/`.

## Symptom

With the stock driver both controllers are lost after every suspend, S3 and
s2idle alike, with or without anything attached. USB-C, USB and the dock's
displays stay dead until reboot:

```
pcieport 0000:04:00.0: Unable to change power state from D0 to D3hot, device inaccessible
thunderbolt 0000:06:00.0: not ready 1023ms after resume; giving up
```

## Cause and fix

- **On Macs the operating system has to power the controllers.** Linux
  identifies itself to the firmware as macOS ("Darwin"), so the firmware
  leaves this to the driver. The stock driver doesn't do it, and the
  controllers switch off during suspend.
  → Patch `0002` powers them like macOS does: in s2idle it leaves them
  alone, in S3 it switches them off and back on, using Apple's ACPI methods.
- **Devices behind the dock resume too early.** → Patch `0001` fixes the
  resume order.
- **The dock's monitors don't come back after s2idle.** → Patch `0003`
  rebuilds the display connections after resume.
- **The dock's USB isn't ready after s2idle**, because a 100 ms wait returned
  almost immediately. → Patch `0004` makes the wait reliable.

## Limitations

- **A Thunderbolt/USB-C device attached during S3 is not supported.** Its
  controller stays dead until the device is unplugged; then the driver
  brings it back by itself at its next retry (at most 10 minutes later). After that, a plain USB-C
  hub only works at USB 2.0 speed until a reboot; a Thunderbolt dock works
  fully. This is why the sleep-mode policy uses s2idle when anything is
  attached.
- Waking from s2idle with a dock takes about 6.5 s, because of Apple's slow
  power-on method for the dock's controller.
- Only the MacBookPro13,3 and 14,3 are covered (same pads, same ACPI
  table "TbtPEG12"). Other Alpine Ridge Macs fall back to
  slower methods, and are untested.

## Technical details

- **Controllers:** PEG1 = upstream port `04:00.0`, NHI `06:00.0`, xHCI
  `07:00.0`; PEG2 = `7a:00.0`, `7c:00.0`, `7d:00.0`; two USB-C ports each.
- **Why they die:** because Linux answers `_OSI("Darwin")`, the firmware's
  `_WAK` only re-initialises the controllers for non-Darwin systems. The
  controllers drop off the bus right after the NHI's `suspend_noirq`, when
  the software connection manager sets `TB_LC_SX_CTRL_SLP` on the host router
  (since Linux 5.2, commit 5480dfc275aa; on PCs these chips are driven by the
  firmware connection manager instead). The PCI core then saves all-ones
  config space for the bridges and marks the hierarchy disconnected.
- **Apple's ACPI methods** (SSDT "TbtPEG12"): `UPSB._PS0` powers the
  controller on and retrains the link (6–7 s cold, up to 35 s when the link
  doesn't come up); `NHI0._PS0` takes about 3 s; `NHI0.SXFP` controls the
  force-power GPIO.
- **Patch `0002`** (downstream only; it relies on PCI, ACPI and PM core
  internals listed at the top of `apple.c`). A small helper device below
  each root port is a PM supplier of the upstream port.
  - s2idle: no LC sleep, force power untouched. For a controller with a
    Thunderbolt device attached, `UPSB._PS0` still runs at resume
    (`apple_pm_s2idle_ps0`).
  - S3: LC sleep plus `SXFP(0)`. The slow `_PS0` methods are skipped when the
    controller is powered and linked. A controller that doesn't answer gets
    10 s with force power off, using the GPIOs directly (DMI-keyed pad map)
    or `_PS0` as a fallback.
  - A config-space copy taken in late suspend replaces saved state that reads
    as all ones.
  - A controller lost in S3 is marked disconnected and its hierarchy is
    removed after resume. It is then power-cycled in the background (30 s,
    doubling up to 10 min) until it answers, and rescanned.
- **`0001`:** adds the Alpine Ridge NHIs to `tb_apple_add_links()`. Without
  it the driver warns "device links to tunneled native ports are missing!".
- **`0003`:** after resume, re-adds the DP IN adapters and the DP OUT
  adapters with HPD and rebuilds the DP tunnels, 1.5 s after resume, so it
  follows the same sequence as a fresh plug.
- **`0004`:** `tb_resume_noirq()` waits with an hrtimer instead of
  `msleep(100)`.
- **Module parameters:**

  | Parameter | Perm | Default | Meaning |
  |---|---|---|---|
  | `apple_pm` | 0444 | `Y` | Master switch for `0002`. |
  | `apple_pm_suspend_off` | 0444 | `2` | Drop force power at suspend: `0` never, `1` always, `2` S3 only. `1` breaks docked s2idle. |
  | `apple_host_lc_sleep` | 0444 | `2` | Set the host router's LC sleep bit at suspend, same values. |
  | `apple_pm_s2idle_ps0` | 0644 | `Y` | Run `UPSB._PS0` after s2idle for a controller with a Thunderbolt device attached. |
  | `dp_resume_scan` | 0644 | `1` | `0` DP only from hotplug events, `1` re-add DP IN and DP OUT with HPD after resume, `2` also DP OUT without HPD. |
  | `dp_resume_delay_ms` | 0644 | `1500` | Delay before the DP re-add after resume. |

  Set the read-only ones on the kernel command line (`thunderbolt.<name>=…`)
  or as `modprobe` options.
