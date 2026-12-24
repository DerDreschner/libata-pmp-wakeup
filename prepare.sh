#!/bin/sh
# Builds Debian's scsi_mod with scsi-starved-list.patch: prepare.sh <kernel> <headers>
#
# Exit code 77 makes DKMS skip the kernel, which then uses the original scsi_mod.
# Any other exit code would stop the kernel update before it creates the
# initramfs. After a skip, "dkms autoinstall -k <kernel>" tries again.
trap '[ $? -eq 0 ] || exit 77' EXIT
set -ex
# Source, kernel and headers have to come from the same build.
versions=$(dpkg-query -W -f '${Version}\n' linux-source-6.12 \
	"linux-image-$1" "linux-headers-$1" "linux-headers-${1%-amd64}-common")
[ "$(echo "$versions" | sort -u | wc -l)" -eq 1 ]
tar -xJf /usr/src/linux-source-6.12.tar.xz --strip-components=2 --wildcards \
	'*/drivers/scsi/Makefile' '*/drivers/scsi/scsi*' \
	'*/drivers/scsi/hosts.c' '*/drivers/scsi/constants.c' \
	'*/drivers/scsi/sense_codes.h'
patch --force --fuzz=0 -p1 < scsi-starved-list.patch
make -j"$(nproc)" -C "$2" M="$PWD/scsi" scsi_mod.ko
