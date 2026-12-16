#!/system/bin/sh
# ATT34 - swap the QTI composer binary in vendor_b with the stock pipa one
# (the stock composer registers vendor.display.config IDisplayConfig itself;
#  the C2 composer crashes on a null IDisplayConfig client before registering).
set -x
PART=/dev/block/mapper/vendor_b
REF=/tmp/cv
MERGED=/tmp/merged_v
IMG=/tmp/vendor_att34.img

umount $MERGED 2>/dev/null
rm -rf /tmp/ovu2 /tmp/ovw2
mkdir -p $MERGED /tmp/ovu2 /tmp/ovw2
mount -t overlay overlay -o lowerdir=$REF,upperdir=/tmp/ovu2,workdir=/tmp/ovw2 $MERGED || exit 1

# the single change: replace the composer binary
cp -p /tmp/stock_composer $MERGED/bin/hw/vendor.qti.hardware.display.composer-service || exit 1
ls -laZ $MERGED/bin/hw/vendor.qti.hardware.display.composer-service

rm -f $IMG
mkfs.erofs -z lz4hc,level=12 $IMG $MERGED || exit 1
umount $MERGED
SIZE=$(stat -c %s $IMG)
TARGET=$(blockdev --getsize64 $PART)
echo "image=$SIZE partition=$TARGET"
if [ "$SIZE" -gt "$TARGET" ]; then echo IMAGE_TOO_BIG; exit 1; fi

mkdir -p /tmp/v34
mount -t erofs -o ro,loop $IMG /tmp/v34 || exit 1
ls -laZ /tmp/v34/bin/hw/vendor.qti.hardware.display.composer-service
find $REF -exec ls -Zd {} + 2>/dev/null | sed "s|$REF||" | sort > /tmp/labels_ref.txt
find /tmp/v34 -exec ls -Zd {} + 2>/dev/null | sed "s|/tmp/v34||" | sort > /tmp/labels_new.txt
diff /tmp/labels_ref.txt /tmp/labels_new.txt && echo LABELS_MATCH
echo "entries ref=$(wc -l < /tmp/labels_ref.txt) new=$(wc -l < /tmp/labels_new.txt)"
umount /tmp/v34
sha256sum $IMG
echo READY_TO_FLASH
