# Suspend mode: deep (S3) or s2idle

With the patched drivers, the Radeon and Wi-Fi survive S3 ("deep" sleep),
which uses almost no battery. A Thunderbolt/USB-C device that is attached
**during** S3, however, is lost until reboot. s2idle keeps everything working,
but drains the battery much faster.

So `mbp133-support` picks the mode right before every suspend:

| Situation at suspend time | Mode |
|---|---|
| A dock, hub, display or other device on USB-C/Thunderbolt | s2idle |
| The patched drivers are not active (see below) | s2idle |
| Nothing attached (a USB-C charger alone counts as nothing) | deep |

Devices plugged in after waking from S3 work normally.

"The patched drivers are not active" happens, for example, after booting a
kernel the DKMS modules weren't built for. The stock drivers don't survive S3,
so the machine then always uses s2idle. About 90 s after boot,
`mbp133-fixes-check` logs a warning in that case, and `mbp-report` shows it.
A setup with the Radeon switched off ("Radeon off", amdgpu not loaded) also
always uses s2idle.

## Checking what happens

```bash
/usr/libexec/mbp133/sleep-mode --check          # what the next suspend would use, and why
journalctl -b -t mbp133-sleep-mode              # one line per suspend
journalctl -b -k -g 'PM: suspend entry'         # the mode the kernel actually used
```

Example journal lines:

    suspend mode: deep; no Thunderbolt/USB-C device attached, driver fixes active
    suspend mode: s2idle; USB-C/Thunderbolt in use: thunderbolt=[1-1 WD19TB Thunderbolt Dock] usb=7[…]
    suspend mode: s2idle; driver fixes not active for 7.0.0-44-generic: amdgpu=stock,…

## Turning it off

To always use s2idle:

    sudo systemctl mask mbp133-sleep-mode.service
    sudo rm -f /run/systemd/sleep.conf.d/mbp133-zz-auto.conf

`systemctl unmask mbp133-sleep-mode.service` turns it back on.
`mbp-sleeptest -m deep|s2idle` forces a mode for its own test cycles only.

## Limitations

- A device plugged into USB-C in the last moment before suspend (for example
  while closing the lid) can be missed. The laptop then enters S3 with a
  device attached, and that device stays unusable until reboot (or replug it
  on the other side, if that side was empty).
- Only MacBookPro13,3 and 14,3 are detected; on other machines the service does nothing
  and the packaged s2idle default applies.

## Technical details

- **How the mode is applied:** `mbp133-sleep-mode.service` runs before
  `sleep.target` (so for lid close, GNOME and `systemctl suspend` alike). It
  writes `/run/systemd/sleep.conf.d/mbp133-zz-auto.conf` with
  `MemorySleepMode=s2idle` or `MemorySleepMode=deep s2idle`. systemd-sleep
  reads its configuration once when it starts and is the only program that
  writes `/sys/power/mem_sleep`. Drop-ins are sorted by file name across all
  directories, so:

  | Drop-in | Purpose |
  |---|---|
  | `/usr/lib/systemd/sleep.conf.d/mbp133-sleep.conf` | default: s2idle, used if the service didn't run |
  | `/run/systemd/sleep.conf.d/mbp133-zz-auto.conf` | the choice for this suspend |
  | `/run/systemd/sleep.conf.d/zz-mbp-sleeptest.conf` | `mbp-sleeptest` override, wins |

- **Fail-safe:** the service deletes the previous choice first. If the script
  fails, times out or is missing, the s2idle default applies, never a stale
  `deep`. `deep` is written as `deep s2idle`, so systemd falls back to s2idle
  instead of aborting the suspend.
- **Detection** (sysfs reads only, about 40 ms): Thunderbolt devices other
  than the host routers; USB devices below the PCIe root ports of the two
  Thunderbolt controllers (`00:01.1`, `00:01.2`), which covers USB-C hubs and
  everything inside docks; connected external display connectors (this Mac
  has no video output except USB-C). Chargers can't be detected on this Mac
  and are treated as nothing attached.
- **Driver check:** `/usr/libexec/mbp133/fixes-status` reports amdgpu,
  thunderbolt and brcmfmac as `dkms` only if the loaded module is the DKMS
  build for the running kernel.
- **Files:** `config/mbp133-sleep-mode.service`, `config/mbp133-sleep.conf`,
  `tools/mbp133-sleep-mode` (installed as `/usr/libexec/mbp133/sleep-mode`),
  `tools/mbp133-fixes-status`, `config/mbp133-fixes-check.{service,timer}`.
