#!/bin/sh
# Updates the initramfs after DKMS has changed scsi_mod: initramfs.sh <kernel>
set -e
# The scripts of the kernel package create or delete the initramfs themselves.
[ "$DPKG_MAINTSCRIPT_PACKAGE" != "linux-image-$1" ] || exit 0
# A kernel that is not set up yet has no initramfs.
[ -e "/boot/initrd.img-$1" ] || exit 0
# update-initramfs needs the new index, DKMS only updates it after this script.
depmod "$1"
update-initramfs -u -k "$1"
