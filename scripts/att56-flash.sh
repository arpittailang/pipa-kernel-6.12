#!/system/bin/sh
# ATT56 - grow vendor_b to 623222784 via LP metadata, then write the ATT55 vendor image
exec > /tmp/att56.out 2>&1
chmod 666 /tmp/att56.out
SUPER=/dev/block/by-name/super
IMG=/tmp/vendor_att55.img
HEAD=/tmp/super_head_att56.img
echo "start $(date)"
echo "== safety: current metadata slots"
for k in 3 19 35 51; do
  dd if=$SUPER of=/tmp/meta_now.img bs=4096 skip=$k count=16 2>/dev/null
  sha256sum /tmp/meta_now.img
done
rm -f /tmp/meta_now.img
echo "== write vendor image at sector 14405632 (4096-blk 1800704)"
dd if=$IMG of=$SUPER bs=4096 seek=1800704 conv=notrunc
echo "dd rc=$?"
sync
echo "== readback"
N=$(stat -c %s $IMG)
dd if=$SUPER bs=4096 skip=1800704 count=$((N/4096)) 2>/dev/null | sha256sum
sha256sum $IMG
echo "== write metadata slots"
for k in 3 19 35 51; do
  dd if=$HEAD of=$SUPER bs=4096 skip=$k seek=$k count=16 conv=notrunc
  echo "slot $k rc=$?"
done
sync
echo "== metadata readback"
for k in 3 19 35 51; do
  dd if=$SUPER of=/tmp/meta_rb.img bs=4096 skip=$k count=16 2>/dev/null
  sha256sum /tmp/meta_rb.img
done
rm -f /tmp/meta_rb.img
sync
echo done
