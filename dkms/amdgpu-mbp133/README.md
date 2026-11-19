# amdgpu-mbp133 (DKMS)

DKMS source of the package `amdgpu-mbp133-dkms`: a patched `amdgpu.ko` that
lets the Radeon of the MacBookPro13,3 survive deep sleep (S3).
What it fixes and how: `docs/amdgpu.md`.

- `patches/`: the patch series, applied in order.
- `build.sh`: builds the module from the Ubuntu `linux-source` package that
  matches the target kernel (shared logic: `../mbp133-dkms-build.sh`).
- `dkms.conf`: includes the guard that skips kernels not matching
  linux-source.

Install it through the Debian packages (`README.md`, `docs/packaging.md`).
Compile test as a normal user: `dkms/amdgpu-mbp133/build.sh "$(uname -r)"`.
