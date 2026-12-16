#!/system/bin/sh
# ATT43 - same composer transplant as ATT42, with correct exec mode
set -x
MERGED=/tmp/merged_v
IMG=/tmp/vendor_att43.img
PART=/dev/block/mapper/vendor_b

umount $MERGED 2>/dev/null
rm -rf /tmp/ovu43 /tmp/ovw43
mkdir -p $MERGED /tmp/ovu43 /tmp/ovw43
mount -t erofs -o ro /dev/block/mapper/vendor_b /tmp/cv 2>/dev/null
mount -t overlay overlay -o lowerdir=/tmp/cv,upperdir=/tmp/ovu43,workdir=/tmp/ovw43 $MERGED || exit 1

cp /tmp/tp/composer $MERGED/bin/hw/vendor.qti.hardware.display.composer-service || exit 1
chmod 755 $MERGED/bin/hw/vendor.qti.hardware.display.composer-service
chown root:shell $MERGED/bin/hw/vendor.qti.hardware.display.composer-service
cp /tmp/tp/composer.rc $MERGED/etc/init/vendor.qti.hardware.display.composer-service.rc || exit 1
chmod 644 $MERGED/etc/init/vendor.qti.hardware.display.composer-service.rc
cp /tmp/tp/composer.xml $MERGED/etc/vintf/manifest/vendor.qti.hardware.display.composer-service.xml || exit 1
chmod 644 $MERGED/etc/vintf/manifest/vendor.qti.hardware.display.composer-service.xml
cp /tmp/tp/drm_hwcomposer_atom_reporter.so $MERGED/lib64/drm_hwcomposer_atom_reporter.so || exit 1
chmod 644 $MERGED/lib64/drm_hwcomposer_atom_reporter.so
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
