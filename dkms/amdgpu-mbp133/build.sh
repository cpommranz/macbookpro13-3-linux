#!/bin/bash
# SPDX-License-Identifier: GPL-2.0-only
# DKMS build for amdgpu-mbp133 (shared logic: mbp133-dkms-build.sh, next to
# this file when installed, in dkms/ in the repository). Usable by hand too:
#   dkms/amdgpu-mbp133/build.sh <kernel-version> [kernel-build-dir]
MBP_NAME=amdgpu-mbp133
MBP_EXTRACT=drivers/gpu/drm/amd
MBP_MODDIR=drivers/gpu/drm/amd/amdgpu

mbp_post_patch() {
	# Out of tree, amdgpu_trace.h would look for itself relative to the
	# kernel tree's include/trace/; point it at its own directory.
	sed -i 's#^\(\#define TRACE_INCLUDE_PATH\) \.\./\.\./drivers/gpu/drm/amd/amdgpu$#\1 .#' "$1/amdgpu_trace.h"
	MBP_KCFLAGS="-I$1"
}

here="$(cd "$(dirname "$0")" && pwd)"
for shared in "$here/mbp133-dkms-build.sh" "$here/../mbp133-dkms-build.sh" ""; do
	[ -r "$shared" ] && break
done
[ -n "$shared" ] || { echo "$MBP_NAME: mbp133-dkms-build.sh not found next to $0 or in its parent" >&2; exit 1; }
# shellcheck source=dkms/mbp133-dkms-build.sh
. "$shared"
mbp_build "$@"
