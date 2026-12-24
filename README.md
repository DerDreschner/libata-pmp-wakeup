# libata-pmp-wakeup

Speeds up drives that share one SATA port through a port multiplier. This DKMS package builds the `scsi_mod` driver of Debian 13 (kernel 6.12, amd64) with a small patch.

## What it fixes

Many SATA controllers can only work with one drive behind a port multiplier at a time. While it's busy, the kernel refuses commands for the others and only tries them again after 4 to 8 ms, even if the port is free earlier. A refused command also blocks the whole port, including the drive that is working.

The kernel has a list of drives that wait for their turn, but doesn't put a refused drive on it. The patch does that, and starts the drives on the list as soon as the port is free.

Measured with two Micron 5400 SSDs (RAID1) behind an ASMedia ASM1092R, kernel 6.12.122:

| | Debian's driver | With the patch |
|---|---|---|
| 500 small synced writes | 4.5 to 4.6 s | **0.90 and 0.99 s** |
| Small reads, 8 at a time per drive | 19,695/s | **33,047 and 30,871/s** |
| Small reads, 1 at a time per drive | 14,242/s | 13,417 and 12,795/s |
| Big reads | 243 MB/s | 272 and 258 MB/s |

The reads with Debian's driver were measured on an idle system, all others on a running server.

[Version 1.2](https://github.com/DerDreschner/libata-pmp-wakeup/tree/v1.2) patches `libata` instead. With 8 small reads at a time per drive, it's faster (41,798 instead of 32,752 per second), but the longest read took 16.2 instead of 1.9 ms. That was measured with kernel 7.4-rc2 and earlier drafts of both patches.

## Before you install it

- **You don't need it if your controller has FIS-based switching.** AHCI controllers then write `FBS is enabled` to the kernel log (`dmesg`).
- **If the driver fails, the system may not start**, because the package replaces a driver that all SATA drives need. To repair it, you need a screen and keyboard or a remote console.
- **Secure Boot has to be off** (`mokutil --sb-state`). Otherwise, the kernel rejects the driver and the system may not start, unless the DKMS key is enrolled. That hasn't been tested.
- **Small reads can get much slower while another drive behind the same port is busy with big reads or writes.** Next to big reads on the other drive, it was 66 per second with the patch and 1,802 without it (kernel 7.4-rc2). Less read-ahead helps: on a server with btrfs and version 1.2, 512 instead of 4096 in `/sys/fs/btrfs/<UUID>/bdi/read_ahead_kb` raised the small reads from about 62 to 366 per second.
- **Only tested with AHCI controllers.** The patch also affects all other drivers that use `scsi_mod` and refuse commands the same way.
- **Set the queue depth, or the drives can freeze.** That's a bug in the kernel, see below.

The patch isn't part of the kernel, and no kernel developer has checked it. A cleaned-up version of the approach of 1.2 was [sent to the kernel developers](https://lore.kernel.org/r/20261224094406.3659364-1-kernel-2026@dreschner.net), so an official fix may work differently from this version.

## Set the queue depth

Drives behind a port multiplier can freeze for several seconds. In the worst case of a simulation, they were still stuck after 200 s. There's no error message. This is a bug in the part of the kernel that hands out the 32 command slots of the port (`blk-mq`). It also happens with Debian's driver, and this package can't fix it. A [fix for the kernel](https://lore.kernel.org/r/20261224094135.3646592-1-kernel-2026@dreschner.net) was sent to its developers on 24 December 2026. A drive that got more than its share of the slots can block itself and the others.

With two drives, a queue depth of 16 prevents that. In a simulation that provoked the freeze, it happened in 0 of 120 attempts, and the speed stayed the same. 16 is only right for two drives. With more, use 32 divided by the number of drives (not tested).

As root, create `/etc/udev/rules.d/99-pmp-queue-depth.rules`. Replace `Micron_5400` with the start of your model (`cat /sys/block/sd*/device/model`) and keep the `*`. Different models need one line each:

```
ACTION=="add|change", SUBSYSTEM=="block", KERNEL=="sd[a-z]", ATTRS{model}=="Micron_5400*", ATTR{device/queue_depth}="16"
```

Then apply it. The drives behind the port multiplier must show `16`:

```
udevadm control --reload
udevadm trigger --settle --subsystem-match=block
grep . /sys/block/sd*/device/queue_depth
```

## Install

Run all commands as root.

1. Install all updates and reboot, because the running kernel has to be the newest one from Debian.
2. Check with `ls -lh /boot` and `df -h /boot` that there's space for two more files as big as `initrd.img`.
3. Install the packages and download this repository:

```
apt install --no-install-recommends ca-certificates dkms git linux-headers-amd64 linux-source-6.12
git clone https://github.com/DerDreschner/libata-pmp-wakeup && cd libata-pmp-wakeup
```

   If you already have the folder, run `git pull` in it instead of the last line.

4. Install the driver, in the folder of this repository. This also keeps a copy of the current initramfs. If version 1.2 is installed, use the commands under "Update from 1.2" instead:

```
mkdir /usr/src/libata-pmp-wakeup-1.3 &&
cp check-libata.sh dkms.conf initramfs.sh prepare.sh scsi-starved-list.patch /usr/src/libata-pmp-wakeup-1.3/ &&
cp /boot/initrd.img-$(uname -r) /boot/original-$(uname -r).img &&
dkms install libata-pmp-wakeup/1.3 &&
lsinitramfs /boot/initrd.img-$(uname -r) | grep -E "/(libata|scsi_mod).ko"
```

5. If the output contains `updates/dkms/scsi_mod.ko` and `kernel/drivers/ata/libata.ko`, reboot. Otherwise, don't reboot: remove the package as described below, fix the cause and repeat step 4.

### Update from 1.2

Version 1.3 can't be installed next to 1.2, so these commands remove 1.2 once 1.3 is built. Run them in the folder of this repository:

```
mkdir /usr/src/libata-pmp-wakeup-1.3 &&
cp check-libata.sh dkms.conf initramfs.sh prepare.sh scsi-starved-list.patch /usr/src/libata-pmp-wakeup-1.3/ &&
cp /boot/initrd.img-$(uname -r) /boot/original-$(uname -r).img &&
dkms build libata-pmp-wakeup/1.3 &&
dkms remove libata-pmp-wakeup/1.2 --all &&
dkms install libata-pmp-wakeup/1.3 &&
lsinitramfs /boot/initrd.img-$(uname -r) | grep -E "/(libata|scsi_mod).ko"
```

Then continue with step 5. If you have to repeat this and 1.2 is already removed, use the commands of step 4.

## Check after the install and after every kernel update

Reboot first. New 6.12 kernels get the patched driver automatically. If it can't be built, the update still finishes, but with Debian's driver. This shows which one is active:

```
cat /sys/module/scsi_mod/taint
```

- **Contains `O`:** the patched driver.
- **Empty:** Debian's driver. Remove the package, install it again and reboot.

## If the system doesn't start

These steps haven't been needed or tried yet.

1. In the GRUB menu, start a driver that worked:
   - **After a kernel update:** choose the older kernel under "Advanced options".
   - **After the install or the update from 1.2:** press `e`. In the line that starts with `initrd`, replace `initrd.img-` with `original-` and add `.img` at the end, then press Ctrl+X. This only works with the kernel that was running during the install.
2. Remove the package. Otherwise, the next start uses the broken driver again.

## Remove

```
dkms remove libata-pmp-wakeup/1.3 --all
rm -r /usr/src/libata-pmp-wakeup-1.3
for i in /boot/initrd.img-*; do echo "$i"; lsinitramfs "$i" | grep scsi_mod; done
```

If every kernel shows `kernel/drivers/scsi/scsi_mod.ko`, reboot. If one still shows `updates/dkms`, its initramfs wasn't updated, for example because `/boot` is full. Free some space and run `update-initramfs -u -k all`.

After the reboot, you can delete `/boot/original-*.img`.

## License

Copyright 2026 David Dreschner

GPL-2.0-only, the license of the kernel file that the patch changes (`scsi_lib.c`). The text is in [`LICENSE`](LICENSE).
