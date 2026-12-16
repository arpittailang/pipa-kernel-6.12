#!/system/bin/sh
# ATT42 - transplant mengguizzz's drm_hwcomposer-based composer (HWC3 AIDL)
set -x
BASE=/dev/block/mapper/vendor_b
MERGED=/tmp/merged_v
IMG=/tmp/vendor_att42.img
PART=/dev/block/mapper/vendor_b

umount $MERGED 2>/dev/null
rm -rf /tmp/ovu42 /tmp/ovw42
mkdir -p $MERGED /tmp/ovu42 /tmp/ovw42
mount -t overlay overlay -o lowerdir=/tmp/cv,upperdir=/tmp/ovu42,workdir=/tmp/ovw42 $MERGED || exit 1

cp -p /tmp/tp/composer $MERGED/bin/hw/vendor.qti.hardware.display.composer-service || exit 1
cp -p /tmp/tp/composer.rc $MERGED/etc/init/vendor.qti.hardware.display.composer-service.rc || exit 1
cp -p /tmp/tp/composer.xml $MERGED/etc/vintf/manifest/vendor.qti.hardware.display.composer-service.xml || exit 1
cp -p /tmp/tp/drm_hwcomposer_atom_reporter.so $MERGED/lib64/drm_hwcomposer_atom_reporter.so || exit 1
ls -laZ $MERGED/bin/hw/vendor.qti.hardware.display.composer-service $MERGED/lib64/drm_hwcomposer_atom_reporter.so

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
