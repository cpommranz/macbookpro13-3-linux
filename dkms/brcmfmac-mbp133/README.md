# brcmfmac-mbp133 (DKMS)

DKMS source of the package `brcmfmac-mbp133-dkms`: a patched `brcmfmac.ko`
that lets the BCM43602 Wi-Fi of the MacBookPro13,3 reconnect after deep
sleep (S3). What it fixes and how: `docs/wifi.md`.

- `patches/`: the patch series, applied in order.
- `build.sh`: builds only `brcmfmac.ko` from the Ubuntu `linux-source`
  package that matches the target kernel (shared logic:
  `../mbp133-dkms-build.sh`).
- `dkms.conf`: includes the guard that skips kernels not matching
  linux-source.

This brcmfmac must stay out of the initramfs; `mbp133-support` takes care of
that (`config/dracut/90-mbp133-omit-brcmfmac.conf`). Install it through the
Debian packages (`README.md`, `docs/packaging.md`). Compile test as a normal
user: `dkms/brcmfmac-mbp133/build.sh "$(uname -r)"`.
