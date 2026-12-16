#!/system/bin/sh
# ATT45 - system_b: keep zygote alive when netd crashes + force libcutils memfd
set -x
REF=/tmp/sb
MERGED=/tmp/merged_s
IMG=/tmp/system_att45.img
PART=/dev/block/mapper/system_b

umount $MERGED 2>/dev/null
rm -rf /tmp/ovus /tmp/ovws
mkdir -p $MERGED /tmp/ovus /tmp/ovws
mount -t overlay overlay -o lowerdir=$REF,upperdir=/tmp/ovus,workdir=/tmp/ovws $MERGED || exit 1

# 1) netd must not take zygote down with it
sed -i 's/^\(    onrestart restart zygote\)/#\1/' $MERGED/system/etc/init/netd.rc
sed -i 's/^\(    onrestart restart zygote_secondary\)/#\1/' $MERGED/system/etc/init/netd.rc
grep -n 'zygote' $MERGED/system/etc/init/netd.rc

# 2) libcutils: use memfd instead of /dev/ashmem
RC=$MERGED/system/etc/init/hw/init.rc
printf '\non early-init\n    setprop sys.use_memfd true\n' >> $RC
tail -4 $RC

echo "== policy set_prop for use_memfd_prop:"
grep 'use_memfd_prop' $MERGED/system/etc/selinux/plat_sepolicy.cil | head -5

rm -f $IMG
mkfs.erofs -z lz4hc,level=12 $IMG $MERGED || exit 1
umount $MERGED
S=$(stat -c %s $IMG)
T=$(blockdev --getsize64 $PART)
echo "image=$S partition=$T"
if [ $S -gt $T ]; then echo TOO_BIG; exit 1; fi
sha256sum $IMG
echo READY
