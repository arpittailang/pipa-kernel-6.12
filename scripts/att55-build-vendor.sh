#!/system/bin/sh
# ATT55 - add ath11k QCA6390 firmware + regulatory.db, drop the redundant card0 symlink rc
set -x
MERGED=/tmp/merged_v
IMG=/tmp/vendor_att55.img
PART=/dev/block/mapper/vendor_b

umount $MERGED 2>/dev/null
rm -rf /tmp/ovu55 /tmp/ovw55
mkdir -p $MERGED /tmp/ovu55 /tmp/ovw55 /tmp/cv
mount -t erofs -o ro /dev/block/mapper/vendor_b /tmp/cv || exit 1
mount -t overlay overlay -o lowerdir=/tmp/cv,upperdir=/tmp/ovu55,workdir=/tmp/ovw55 $MERGED || exit 1

mkdir -p $MERGED/firmware/ath11k/QCA6390/hw2.0
cp /tmp/fw/ath11k/QCA6390/hw2.0/amss.bin /tmp/fw/ath11k/QCA6390/hw2.0/m3.bin /tmp/fw/ath11k/QCA6390/hw2.0/board-2.bin $MERGED/firmware/ath11k/QCA6390/hw2.0/ || exit 1
cp /tmp/fw/regulatory.db /tmp/fw/regulatory.db.p7s $MERGED/firmware/ || exit 1
chmod 644 $MERGED/firmware/ath11k/QCA6390/hw2.0/* $MERGED/firmware/regulatory.db $MERGED/firmware/regulatory.db.p7s
chcon u:object_r:vendor_file:s0 $MERGED/firmware/ath11k/QCA6390/hw2.0/* $MERGED/firmware/regulatory.db $MERGED/firmware/regulatory.db.p7s
rm -f $MERGED/etc/init/zz-att40-drm.rc
ls -laZ $MERGED/firmware/ath11k/QCA6390/hw2.0/
ls $MERGED/etc/init/ | grep zz-att40 && echo STILL_THERE || echo RC_REMOVED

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
