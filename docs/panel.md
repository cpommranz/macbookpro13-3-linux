# Panel dark after booting with a dock attached

**In short:** with a monitor or dock attached at power-on, the internal panel
stayed dark, also after unplugging the dock, until a reboot without it.
`mbp133-support` fixes this; nothing needs to be configured.

## Symptom

Booted with the dock attached, the external monitors work but the panel
stays black. i915 sees the panel but offers no mode for it:

```
$ cat /sys/class/drm/card*-eDP-*/modes        # empty for the Intel eDP
$ sudo cat /sys/kernel/debug/dri/*/eDP-*/i915_dp_max_lane_count
2
```

## Cause

With a monitor attached at power-on, Apple's firmware starts on the Radeon
(it becomes the boot VGA device), but the gmux keeps the panel on the Intel
GPU. Because the firmware never lit the panel through Intel, it doesn't set
`DDI_A_4_LANES` (bit 4 of `DDI_BUF_CTL(A)`). i915 then assumes port A has
only 2 lanes (sharing them with port E) and rejects the panel's 2880x1800
mode as too fast for 2 lanes (`CLOCK_HIGH`). i915 forces the bit only on
Broxton and Gemini Lake.

## Fix

`/usr/lib/modprobe.d/mbp133-i915.conf` runs
`/usr/libexec/mbp133/ddi-a-4-lanes` right before i915 loads. On a
MacBookPro13,3 or 14,3 that booted on the Radeon, it sets the bit, as the
firmware does when it boots on Intel. Port E is not used on these models.
After a normal boot on Intel it does nothing. The kernel log shows it:

```
journalctl -b -k | grep mbp133-ddi-a-4-lanes
```

`/usr/libexec/mbp133/ddi-a-4-lanes --check` (as root) prints what it would
do.

## Limitations

- The password prompt for an encrypted disk appears only on the external
  monitors: the firmware draws it through the Radeon.

- GNOME's primary GPU follows the gmux (`/usr/libexec/mbp133/panel-gpu`),
  so it stays on Intel after such a boot too.
- Needs write access to the GPU's registers from user space before i915
  loads, i.e. no kernel lockdown (these Macs have no Secure Boot).
- Tested on the MacBookPro14,3.
