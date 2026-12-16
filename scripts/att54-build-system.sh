#!/system/bin/sh
# ATT54 - drop the sys.use_memfd workaround now that the Rust ashmem exists
set -x
REF=/tmp/sb
MERGED=/tmp/merged_s
IMG=/tmp/system_att54.img
PART=/dev/block/mapper/system_b

umount $MERGED 2>/dev/null
rm -rf /tmp/ovus /tmp/ovws
mkdir -p $MERGED /tmp/ovus /tmp/ovws
mount -t overlay overlay -o lowerdir=$REF,upperdir=/tmp/ovus,workdir=/tmp/ovws $MERGED || exit 1

RC=$MERGED/system/etc/init/hw/init.rc
echo "before:"; tail -4 $RC
awk '{ lines[NR] = $0 }
END {
  n = NR
  if (lines[n] ~ /setprop sys.use_memfd true/ && lines[n-1] ~ /on early-init/ && lines[n-2] == "")
    n -= 3
  for (i = 1; i <= n; i++) print lines[i]
}' $RC > /tmp/init_att54.rc || exit 1
cat /tmp/init_att54.rc > $RC
echo "after:"; tail -4 $RC
grep -c 'sys.use_memfd' $RC

rm -f $IMG
mkfs.erofs -z lz4hc,level=12 $IMG $MERGED || exit 1
umount $MERGED
S=$(stat -c %s $IMG)
T=$(blockdev --getsize64 $PART)
echo "image=$S partition=$T"
if [ $S -gt $T ]; then echo TOO_BIG; exit 1; fi
sha256sum $IMG
echo READY
