#!/system/bin/sh
# ATT48 - NOP the bl getsockoptTest call in BpfHandler::init
set -x
REF=/tmp/sb
MERGED=/tmp/merged_s
IMG=/tmp/system_att48.img
PART=/dev/block/mapper/system_b

umount $MERGED 2>/dev/null
rm -rf /tmp/ovus /tmp/ovws
mkdir -p $MERGED /tmp/ovus /tmp/ovws
mount -t overlay overlay -o lowerdir=$REF,upperdir=/tmp/ovus,workdir=/tmp/ovws $MERGED || exit 1

cp /tmp/tp2/libnetd_updatablx_nop.so $MERGED/system/lib64/libnetd_updatablx.so || exit 1
chmod 644 $MERGED/system/lib64/libnetd_updatablx.so
chown root:root $MERGED/system/lib64/libnetd_updatablx.so
dd if=$MERGED/system/lib64/libnetd_updatablx.so bs=1 skip=$((0x7ea0)) count=8 2>/dev/null | od -A x -t x4
sha256sum $MERGED/system/lib64/libnetd_updatablx.so

rm -f $IMG
mkfs.erofs -z lz4hc,level=12 $IMG $MERGED || exit 1
umount $MERGED
S=$(stat -c %s $IMG)
T=$(blockdev --getsize64 $PART)
echo "image=$S partition=$T"
if [ $S -gt $T ]; then echo TOO_BIG; exit 1; fi
sha256sum $IMG
echo READY
