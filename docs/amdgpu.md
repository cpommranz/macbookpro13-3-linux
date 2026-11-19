# amdgpu: Radeon Pro 450/455 after S3

**In short:** with the stock driver, the Radeon doesn't come back from deep
sleep (S3), and the screen usually freezes. The reason is that the GPU's
memory ends up at a different address after resume than at boot. The patch
moves it back. Nothing needs to be configured; it works once
`amdgpu-mbp133-dkms` is installed and active.

Package `amdgpu-mbp133-dkms`, patch `dkms/amdgpu-mbp133/patches/0001`.

## Symptom

After S3 the Radeon (Polaris11, PCI subsystem vendor 0x106b) is dead until
reboot, and the desktop usually freezes while the driver keeps retrying.
s2idle is not affected.

```
SMU load firmware failed
amdgpu_device_ip_resume failed (-22)
ring sdma0 timeout ... GPU recovery fails (PCI CONFIG reset, VRAM lost)
```

## Cause and fix

The GPU loses power in S3. On resume, amdgpu initialises it again (re-POST)
from the VBIOS image in ACPI VFCT. At cold boot, Apple's EFI initialises it
instead, and the two place VRAM at different addresses. amdgpu (gmc v8) reads
the VRAM address only once, at boot, so after resume the driver and the GPU
disagree about where VRAM is, and loading the SMU firmware fails.

The patch checks after every re-POST whether VRAM moved, and if it did,
programs it back to the boot-time address. On this machine it logs one line
per S3 resume:

```
amdgpu 0000:01:00.0: VRAM moved to 0xf400000000 (MC_VM_FB_LOCATION 0xf47ff400), restoring 0x0
```

## Limitations

- Only the panel-on-Intel setup is tested: firmware variable
  `gpu-power-prefs` set to Intel (see `README.md`), Radeon on for the
  external outputs.
- Other Apple Polaris machines (iMac 2017, MacBookPro14,3) may need the same
  fix, but are untested. gmc v6/v7 have the same gap and are not changed.

## Technical details

| register | after Apple EFI (cold boot) | after VBIOS re-POST (resume) |
|---|---|---|
| `MC_VM_FB_LOCATION` | `0x007f0000` (VRAM at 0) | `0xf47ff400` (VRAM at 0xF4_0000_0000) |
| `HDP_NONSURFACE_BASE` | `0x00000000` | `0xf4000000` |

- On resume, BIOS scratch 7 and CONFIG_MEMSIZE read 0, so amdgpu re-POSTs
  the ASIC by itself.
- Since Linux 4.14 (commits 9081c4cf7d4e and cad81e34a8d2), gmc v8 takes
  `vram_start` from `MC_VM_FB_LOCATION` once at init. It programs
  FB_LOCATION and HDP_NONSURFACE_* only for SR-IOV virtual functions.
- After resume, the GART, the system aperture and all MC addresses assume
  VRAM at 0, while the memory controller decodes it at 0xF4_0000_0000. Access
  through the BAR fails (MM_INDEX/MM_DATA still works). The SMU firmware
  table of contents, written through the BAR, reads back wrong, and the SMU
  fails to load.
- The fix: in `gmc_v8_0_mc_program()`, on bare metal, if the FB base in the
  hardware differs from `adev->gmc.vram_start`, write MC_VM_FB_LOCATION and
  HDP_NONSURFACE_{BASE,INFO,SIZE} as the SR-IOV path does. Cold boot and
  s2idle leave FB_LOCATION at 0x007f0000, so the patch writes nothing there.
  It needs no DMI quirk, and also covers a re-POST after a GPU reset.
- amdgpu's PCI config reset before S3 is harmless with the fix: it leaves the
  ASIC un-POSTed, the same state as after the power loss.
