#!/system/bin/sh
# ATT44 - add mengguizzz's composer3 V5 NDK lib to /vendor/lib64
set -x
MERGED=/tmp/merged_v
IMG=/tmp/vendor_att44.img
PART=/dev/block/mapper/vendor_b

umount $MERGED 2>/dev/null
rm -rf /tmp/ovu44 /tmp/ovw44
mkdir -p $MERGED /tmp/ovu44 /tmp/ovw44 /tmp/cv
mount -t erofs -o ro /dev/block/mapper/vendor_b /tmp/cv || exit 1
mount -t overlay overlay -o lowerdir=/tmp/cv,upperdir=/tmp/ovu44,workdir=/tmp/ovw44 $MERGED || exit 1

cp -p /tmp/mgw/lib64/hwc3/android.hardware.graphics.composer3-V5-ndk.so $MERGED/lib64/ || exit 1
chmod 644 $MERGED/lib64/android.hardware.graphics.composer3-V5-ndk.so
ls -laZ $MERGED/lib64/android.hardware.graphics.composer3-V5-ndk.so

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
