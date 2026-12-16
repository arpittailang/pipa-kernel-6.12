#!/system/bin/sh
# check undefined dynamic symbols of a binary against merged vendor libs
BIN="$1"
ROOT="${2:-/tmp/merged_v}"
SYSLIB="libEGL.so libGLESv2.so libGLESv3.so libc.so libm.so libdl.so liblog.so libsync.so libbinder.so libutils.so libcutils.so libui.so libbase.so libprocessgroup.so libselinux.so libc++.so libhidlbase.so"
readelf --dyn-syms -W "$BIN" 2>/dev/null | awk '$7=="UND" && $8!="" {print $8}' | sed 's/@.*//' | sort -u > /tmp/und.txt
echo "undefined symbols: $(wc -l < /tmp/und.txt)"
: > /tmp/vendor_exports.txt
for l in $ROOT/lib64/*.so $ROOT/lib/*.so; do
  readelf --dyn-syms -W "$l" 2>/dev/null | awk '$7!="UND" && $8!="" {print $8}' | sed 's/@.*//'
done | sort -u > /tmp/vendor_exports.txt
echo "vendor exported symbols: $(wc -l < /tmp/vendor_exports.txt)"
UNRESOLVED=0
while read s; do
  grep -qx "$s" /tmp/vendor_exports.txt && continue
  skip=no
  for y in $SYSLIB; do [ "$s" = "$y" ] && skip=yes; done
  [ $skip = yes ] && continue
  echo "UNRESOLVED: $s"
  UNRESOLVED=$((UNRESOLVED+1))
done < /tmp/und.txt
echo "unresolved count: $UNRESOLVED"
