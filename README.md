# libata-pmp-wakeup

Speeds up drives that share one SATA port through a port multiplier. This DKMS package builds the `libata` driver of Debian 13 (kernel 6.12, amd64) with a small patch.

## What it fixes

Many SATA controllers can only work with one drive behind a port multiplier at a time. While it's busy, the kernel refuses commands for the others and only tries them again after 4 to 8 ms, even if the port is free earlier. A refused command also blocks the whole port, including the drive that is working.

With the patch, a refused command only blocks its own drive, and the refused commands start as soon as the port is free.

Measured with two Micron 5400 SSDs (RAID1) behind an ASMedia ASM1092R, kernel 6.12.122:

| | Debian's driver | With the patch |
|---|---|---|
| 500 small synced writes | 4.5 to 4.6 s | **0.94 s** |
| Small reads, 8 at a time per drive | 19,695/s | **41,769/s** |
| Small reads, 1 at a time per drive | 14,242/s | 13,707/s |
| Big reads | 243 MB/s | 273 MB/s |

The reads with Debian's driver were measured on an idle system, all others on a running server.

## Before you install it

- **You don't need it if your controller has FIS-based switching.** AHCI controllers then write `FBS is enabled` to the kernel log (`dmesg`).
- **If the driver fails, the system may not start**, because the package replaces the driver of all SATA drives. To repair it, you need a screen and keyboard or a remote console.
- **Secure Boot has to be off** (`mokutil --sb-state`). Otherwise, the kernel rejects the driver, unless the DKMS key is enrolled. That hasn't been tested.
- **Small reads can get much slower while another drive behind the same port is busy with big reads or writes.** In a simulation with big writes, the patch lowered them from 1,889 to 83 per second and raised the writes from 142 to 294 MB/s. Next to big reads, less read-ahead helps: on a server with btrfs, 512 KB instead of 4096 KB raised the small reads from about 62 to 366 per second.
- **Only tested with AHCI controllers.** The patch also affects `sata_sil24`, `sata_mv` and some PATA drivers, because they use `libata`.
- **With three or more busy drives**, one can wait longer than the others.

The patch isn't part of the kernel. An earlier version was [sent to the kernel developers](https://lore.kernel.org/linux-ide/20261220124831.736359-1-kernel-2026@dreschner.net/) as a request for comments. Don't use the patch from that mail: it has a memory error if a drive is removed while it's in use. This package has the fix.

## Install

Run all commands as root.

1. Install all updates and reboot, because the running kernel has to be the newest one from Debian.
2. Check with `ls -lh /boot` and `df -h /boot` that there's space for two more files as big as `initrd.img`.
3. Install the packages:

```
apt install --no-install-recommends dkms linux-headers-amd64 linux-source-6.12
```

4. Install the driver, in the folder of this repository. This also keeps a copy of the current initramfs:

```
mkdir /usr/src/libata-pmp-wakeup-1.2 &&
cp dkms.conf initramfs.sh pmp-wakeup.patch prepare.sh /usr/src/libata-pmp-wakeup-1.2/ &&
cp /boot/initrd.img-$(uname -r) /boot/original-$(uname -r).img &&
dkms install libata-pmp-wakeup/1.2 &&
lsinitramfs /boot/initrd.img-$(uname -r) | grep libata
```

5. If the last line contains `updates/dkms/libata.ko`, reboot. Otherwise, don't reboot: remove the package as described below, fix the cause and repeat step 4.

## Check after the reboot and after every kernel update

New 6.12 kernels get the patched driver automatically. If it can't be built, the update still finishes, but with Debian's driver. This shows which one is active:

```
cat /sys/module/libata/taint
```

- **Contains `O`:** the patched driver.
- **Empty:** Debian's driver. Remove the package, install it again and reboot.

## If the system doesn't start

These steps haven't been needed or tried yet.

1. In the GRUB menu, start a driver that worked:
   - **After a kernel update:** choose the older kernel under "Advanced options".
   - **After the first install:** press `e`. In the line that starts with `initrd`, replace `initrd.img-` with `original-` and add `.img` at the end, then press Ctrl+X. This only works with the kernel that was running during the install.
2. Remove the package. Otherwise, the next start uses the broken driver again.

## Remove

```
dkms remove libata-pmp-wakeup/1.2 --all
rm -r /usr/src/libata-pmp-wakeup-1.2
for i in /boot/initrd.img-*; do echo "$i"; lsinitramfs "$i" | grep libata; done
```

If every kernel shows `kernel/drivers/ata/libata.ko`, reboot. If one still shows `updates/dkms`, its initramfs wasn't updated, for example because `/boot` is full. Free some space and run `update-initramfs -u -k all`.

After the reboot, you can delete `/boot/original-*.img`.

## License

Copyright 2026 David Dreschner

GPL-2.0-or-later, the license of the kernel file that the patch changes (`libata-scsi.c`). The text is in [`LICENSE`](LICENSE).
