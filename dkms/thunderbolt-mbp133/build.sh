#!/bin/bash
# SPDX-License-Identifier: GPL-2.0-only
# DKMS build for thunderbolt-mbp133 (shared logic: mbp133-dkms-build.sh, next
# to this file when installed, in dkms/ in the repository). Usable by hand too:
#   dkms/thunderbolt-mbp133/build.sh <kernel-version> [kernel-build-dir]
MBP_NAME=thunderbolt-mbp133
MBP_EXTRACT=drivers/thunderbolt
MBP_MODDIR=drivers/thunderbolt
# thunderbolt.ko is the only module in drivers/thunderbolt (MBP_TARGETS default).

here="$(cd "$(dirname "$0")" && pwd)"
for shared in "$here/mbp133-dkms-build.sh" "$here/../mbp133-dkms-build.sh" ""; do
	[ -r "$shared" ] && break
done
[ -n "$shared" ] || { echo "$MBP_NAME: mbp133-dkms-build.sh not found next to $0 or in its parent" >&2; exit 1; }
# shellcheck source=dkms/mbp133-dkms-build.sh
. "$shared"
mbp_build "$@"
