#!/bin/bash
# SPDX-License-Identifier: GPL-2.0-only
# DKMS build for brcmfmac-mbp133 (shared logic: mbp133-dkms-build.sh, next to
# this file when installed, in dkms/ in the repository). Usable by hand too:
#   dkms/brcmfmac-mbp133/build.sh <kernel-version> [kernel-build-dir]
MBP_NAME=brcmfmac-mbp133
MBP_EXTRACT=drivers/net/wireless/broadcom/brcm80211
MBP_MODDIR=drivers/net/wireless/broadcom/brcm80211/brcmfmac
# Only brcmfmac.ko: the patch changes no interface used by the vendor modules
# (brcmfmac-wcc/-cyw/-bca), so the in-tree ones stay in use and are not built.
# brcmutil also stays in-tree (symbols from the kernel's Module.symvers).
MBP_TARGETS=brcmfmac.ko

here="$(cd "$(dirname "$0")" && pwd)"
for shared in "$here/mbp133-dkms-build.sh" "$here/../mbp133-dkms-build.sh" ""; do
	[ -r "$shared" ] && break
done
[ -n "$shared" ] || { echo "$MBP_NAME: mbp133-dkms-build.sh not found next to $0 or in its parent" >&2; exit 1; }
# shellcheck source=dkms/mbp133-dkms-build.sh
. "$shared"
mbp_build "$@"
