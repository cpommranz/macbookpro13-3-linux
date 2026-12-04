# brcmfmac: BCM43602 Wi-Fi after S3

**In short:** with the stock driver, Wi-Fi still sees networks after deep
sleep (S3) but can't connect to any of them until a cold boot. Apple's
firmware sets one chip register at power-on that is lost in S3. The patch sets
it again every time the driver starts the chip. Nothing needs to be
configured.

Package `brcmfmac-mbp133-dkms`, patch `dkms/brcmfmac-mbp133/patches/0001`.

## Symptom

After S3 the Wi-Fi scans, but every connection attempt fails right away.
Reloading the driver doesn't help; only a cold boot does. s2idle is not
affected.

```
CTRL-EVENT-ASSOC-REJECT bssid=00:00:00:00:00:00 status_code=16
```

## Cause and fix

The chip loses power in S3, and the driver starts it again exactly as at
cold boot. The difference is one register: at power-on, Apple's EFI sets
ChipCommon `chipcontrol` to 0x01400090, and after S3 it reads 0. It most
likely configures the pins of the external antenna amplifier: without it the
chip still receives (scanning works), but connecting fails.

The patch sets these bits again after every chip reset. This is a no-op at
cold boot. It only applies to this chip with Apple's subsystem ID on a
MacBookPro13,3.

## Limitations

- Only the MacBookPro13,3 is matched. Other models with this chip
  (MacBookPro13,2, 14,2, 14,3) may need the same, but their wiring may
  differ, so they are not included without data.
- Only `brcmfmac.ko` is replaced; it must stay out of the initramfs (the
  package takes care of that, see below).

## Technical details

- Chip: BCM43602, PCI 14e4:43ba, subsystem 106b:015a, firmware 7.35.177.61.
- Status 16 comes from brcmfmac itself: the firmware's join
  (`BRCMF_E_SET_SSID`) fails. The access point never rejects anything.
- `chipcontrol` survives brcmfmac's watchdog reset, which is why cold boots
  work. On the related BCM4331, bits 4 and 7 are EXTPA_EN and
  EXTPA_ON_GPIO2_5 ("Ext PA lines must be enabled for tx", bcma). Bits 22
  and 24 are undocumented.
- The other always-on state the EFI sets (GPIO, PMU chip control, regulator
  control, resource masks) was bisected across S3 cycles. Restoring
  chipcontrol alone is enough, and everything except chipcontrol fails.
- The fix ORs 0x01400090 into chipcontrol on every probe, after the watchdog
  reset, so no bit set by anyone else is cleared. It only applies to a 43602
  with an Apple subsystem vendor on DMI `MacBookPro13,3`.
- The vendor modules (`brcmfmac-wcc` etc.) and `brcmutil` stay the in-tree
  ones. The DKMS brcmfmac must not end up in the initramfs without
  `brcmfmac-wcc`, otherwise firmware setup fails, so `mbp133-support` ships
  `config/dracut/90-mbp133-omit-brcmfmac.conf`.

## MacBookPro14,3: Wi-Fi gone after every suspend

On the MacBookPro14,3 the Wi-Fi disappears after every suspend (s2idle and
S3) until a reboot:

```
brcmfmac 0000:03:00.0: Unable to change power state from D3hot to D0, device inaccessible
brcmfmac: brcmf_pcie_probe: failed 14e4:43ba
```

When Linux puts the Wi-Fi's root port (ACPI `RP01`) into D3, Apple's
`RP01._PS3` runs. On the 14,3, for an OS other than macOS, it puts the link
into L2/3 and holds the chip in reset. `_PS0` only releases the reset, so the
link never comes back. On the 13,3 the same method does nothing in this case.

`mbp133-support` ships `config/72-mbp143-wifi-nod3cold.rules`. It sets
`d3cold_allowed=0` on this Wi-Fi (subsystem 106b:0173), so the PCI core keeps
the root port in D0 and `_PS0`/`_PS3` never run. The chip itself still goes
to D3hot.

The brcmfmac patch above is not needed on the 14,3 when the Wi-Fi firmware
from [mbp143-wifi](https://github.com/dnlbtz/mbp143-wifi) is used: it sets the
same chipcontrol bits.

## Other Wi-Fi issues

This project focuses on fixes for sleep-related issues. General Wi-Fi
problems on this model (weak signal, only 2.4 GHz working, ...) are discussed
elsewhere.

`mbp133-support` also sets `options brcmfmac feature_disable=0x82000`, which
users reported to make the connection more stable on this card.
