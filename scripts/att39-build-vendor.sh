#!/system/bin/sh
# ATT39 - DRM access for the composer, fixed naming:
#  - allow hal_graphics_composer_default -> device_202604 chr_file
#  - /dev/dri/card0 -> card1 symlink (DPU is minor 1)
set -x
BASE=/tmp/base
MERGED=/tmp/merged_v
IMG=/tmp/vendor_att39.img
PART=/dev/block/mapper/vendor_b

umount $MERGED 2>/dev/null
rm -rf /tmp/ovu9 /tmp/ovw9
mkdir -p $MERGED /tmp/ovu9 /tmp/ovw9
mount -t overlay overlay -o lowerdir=$BASE,upperdir=/tmp/ovu9,workdir=/tmp/ovw9 $MERGED || exit 1

printf '\n(allow hal_graphics_composer_default device_202604 (chr_file (getattr open read write ioctl map poll lock)))\n' >> $MERGED/etc/selinux/vendor_sepolicy.cil
tail -2 $MERGED/etc/selinux/vendor_sepolicy.cil

printf 'on early-init\n    mkdir /dev/dri 0775 root graphics\n    symlink /dev/dri/card1 /dev/dri/card0\n' > $MERGED/etc/init/zz-att39-drm.rc
chmod 644 $MERGED/etc/init/zz-att39-drm.rc
cat $MERGED/etc/init/zz-att39-drm.rc

chcon u:object_r:vendor_file:s0 $MERGED
rm -f $IMG
mkfs.erofs -z lz4hc,level=12 $IMG $MERGED || exit 1
umount $MERGED
S=$(stat -c %s $IMG)
T=$(blockdev --getsize64 $PART)
echo "image=$S partition=$T"
if [ $S -gt $T ]; then echo TOO_BIG; exit 1; fi
sha256sum $IMG
echo READY
