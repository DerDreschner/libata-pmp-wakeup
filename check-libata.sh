#!/bin/sh
# Stops the installation if version 1.2 is still installed: check-libata.sh <kernel>
# DKMS would leave its libata in place, and never remove it afterwards.
if ls "/lib/modules/$1/updates/dkms/libata.ko"* > /dev/null 2>&1; then
	echo "First run: dkms remove libata-pmp-wakeup/1.2 --all" >&2
	exit 1
fi
