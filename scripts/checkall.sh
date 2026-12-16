#!/system/bin/sh
for b in /tmp/merged_v/lib64/libsdmcore.so /tmp/merged_v/bin/hw/vendor.qti.hardware.display.allocator-service /tmp/merged_v/bin/hw/vendor.display.color@1.0-service /tmp/merged_v/bin/hw/vendor.xiaomi.hardware.displayfeature@1.0-service; do
  echo "== $b"
  /tmp/symcheck.sh $b > /tmp/sc.out 2>&1
  grep 'unresolved count' /tmp/sc.out
  grep 'UNRESOLVED: _ZN' /tmp/sc.out | head -5
done
echo ALLDONE
