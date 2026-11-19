# thunderbolt-mbp133 (DKMS)

DKMS source of the package `thunderbolt-mbp133-dkms`: a patched
`thunderbolt.ko` that keeps the two Thunderbolt 3 controllers of the
MacBookPro13,3 working across sleep. What it fixes and how, its limitations
and its module parameters: `docs/thunderbolt.md`.

- `patches/`: the patch series, applied in order.
- `build.sh`: builds the module from the Ubuntu `linux-source` package that
  matches the target kernel (shared logic: `../mbp133-dkms-build.sh`).
- `dkms.conf`: includes the guard that skips kernels not matching
  linux-source.

Install it through the Debian packages (`README.md`, `docs/packaging.md`).
Compile test as a normal user: `dkms/thunderbolt-mbp133/build.sh "$(uname -r)"`.
