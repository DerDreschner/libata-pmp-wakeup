#!/bin/sh
# Builds Debian's libata with pmp-wakeup.patch: prepare.sh <kernel> <headers>
#
# Exit code 77 makes DKMS skip the kernel, which then uses the original libata.
# Any other exit code would stop the kernel update before it creates the
# initramfs. After a skip, "dkms autoinstall -k <kernel>" tries again.
trap '[ $? -eq 0 ] || exit 77' EXIT
set -ex
# Source, kernel and headers have to come from the same build.
versions=$(dpkg-query -W -f '${Version}\n' linux-source-6.12 \
	"linux-image-$1" "linux-headers-$1" "linux-headers-${1%-amd64}-common")
[ "$(echo "$versions" | sort -u | wc -l)" -eq 1 ]
tar -xJf /usr/src/linux-source-6.12.tar.xz --strip-components=2 --wildcards \
	'*/drivers/ata/Makefile' '*/drivers/ata/libata*' \
	'*/drivers/scsi/scsi_transport_api.h'
patch --force --fuzz=0 -p1 < pmp-wakeup.patch
make -j"$(nproc)" -C "$2" M="$PWD/ata" libata.ko
