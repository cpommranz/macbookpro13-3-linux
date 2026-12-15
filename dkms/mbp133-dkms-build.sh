# SPDX-License-Identifier: GPL-2.0-only
# shellcheck shell=bash
# mbp133-dkms-build.sh: shared DKMS build logic for dkms/*-mbp133/.
#
# Sourced by each driver's build.sh (which DKMS runs as
# MAKE[0]="./build.sh ${kernelver} ${kernel_source_dir}"); the driver's build.sh
# sets the parameters and calls  mbp_build "$@":
#
#   MBP_NAME      DKMS package name, for messages
#   MBP_EXTRACT   directory to extract from the linux-source tarball
#   MBP_MODDIR    directory that is built out of tree (M=)
#   MBP_TARGETS   make targets; default "modules" (every module of MBP_MODDIR).
#                 Use e.g. "brcmfmac.ko" to build only the module DKMS installs.
#   MBP_KCFLAGS   extra KCFLAGS (may be set by mbp_post_patch)
#   mbp_post_patch MODDIR   optional function, run after the patches
#
# Steps: take MBP_EXTRACT from the Ubuntu linux-source package that matches the
# target kernel exactly, apply patches/*.patch in order, build. If linux-source
# does not match the kernel, fail (the packaged dkms.conf already skips such
# kernels; this is the second line of defence), so the stock driver stays in use.
#
# Parallelism: DKMS does not pass its -j to a MAKE command that isn't "make";
# use MBP_JOBS, or -j in MAKEFLAGS, otherwise one job per CPU (DKMS's default).
#
# The packaging (debian/scripts/dkms-prepare) copies this file next to build.sh
# in /usr/src/<name>-<version>/; in the repository build.sh finds it in dkms/.

mbp_build() {
	set -euo pipefail
	local kver="$1"
	local ksrc="${2:-/lib/modules/$kver/build}"
	local here series abi pkg tarball srcver moddir p
	here="$(cd "$(dirname "$0")" && pwd)"
	series="${kver%%-*}"                    # e.g. 7.0.0
	abi="$(echo "$kver" | cut -d- -f1-2)"   # e.g. 7.0.0-43
	pkg="linux-source-$series"
	tarball="/usr/src/$pkg/$pkg.tar.bz2"
	srcver="$(dpkg-query -W -f='${Version}' "$pkg" 2>/dev/null || true)"

	[ -r "$tarball" ] || { echo "$MBP_NAME: $tarball missing, install $pkg" >&2; return 1; }
	case "$srcver" in
	"$abi".*) ;;
	*) echo "$MBP_NAME: $pkg is '$srcver' but kernel is $kver; not building a mismatched driver" >&2; return 1 ;;
	esac

	rm -rf "$here/build"
	mkdir -p "$here/build"
	echo "$MBP_NAME: extracting $MBP_EXTRACT from $pkg $srcver"
	tar -xjf "$tarball" -C "$here/build" --strip-components=1 "$pkg/$MBP_EXTRACT"
	for p in "$here"/patches/*.patch; do
		[ -e "$p" ] || continue
		# A patch that upstream has picked up (it reverses cleanly and does
		# not apply forward) is skipped; anything else must apply.
		if ! patch -p1 -d "$here/build" --forward --batch --dry-run < "$p" >/dev/null 2>&1 &&
		   patch -p1 -d "$here/build" -R --batch --dry-run < "$p" >/dev/null 2>&1; then
			echo "$MBP_NAME: skipping ${p##*/}: already in $pkg $srcver"
			continue
		fi
		echo "$MBP_NAME: applying ${p##*/}"
		patch -p1 -d "$here/build" --forward --batch < "$p"
	done
	moddir="$here/build/$MBP_MODDIR"
	if declare -F mbp_post_patch >/dev/null; then
		mbp_post_patch "$moddir"
	fi

	local -a jobs=() targets
	# -j already in MAKEFLAGS (as "-jN", "jN" or "--jobs"): leave it to make
	if ! [[ " ${MAKEFLAGS:-} " =~ [[:space:]]-?j[0-9]*[[:space:]]|--jobs ]]; then
		jobs=(-j"${MBP_JOBS:-$(nproc)}")
	fi
	read -r -a targets <<< "${MBP_TARGETS:-modules}"
	make -C "$ksrc" M="$moddir" ${MBP_KCFLAGS:+KCFLAGS="$MBP_KCFLAGS"} "${jobs[@]}" "${targets[@]}"
}
