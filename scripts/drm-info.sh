#!/system/bin/sh
echo "== /sys/class/drm:"
ls /sys/class/drm/ 2>/dev/null
echo "== card drivers:"
for c in /sys/class/drm/card*/device/driver; do
  echo "$c -> $(readlink $c)"
done 2>/dev/null
echo "== /dev/dri:"
ls -laZ /dev/dri/ 2>/dev/null
echo "== avc composer denials:"
logcat -d -b all 2>/dev/null | grep -E 'avc.*composer' | head -8
echo done
