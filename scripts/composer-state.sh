#!/system/bin/sh
echo "== composer proc uptime:"
P=$(pidof vendor.qti.hardware.display.composer-service)
echo "pid=$P"
cat /proc/$P/stat 2>/dev/null | awk '{print "starttime", $22}'
cat /proc/uptime
echo "== composer service state:"
getprop init.svc.vendor.qti.hardware.display.composer
echo "== composer crash/restart lines:"
logcat -d -b all 2>/dev/null | grep -iE 'vendor.qti.hardware.display.composer' | tail -15
echo "== hwc-ish logs:"
logcat -d -b all 2>/dev/null | grep -iE 'drm_hwcomposer|drmhwc|hwc-drm|hwcomposer' | tail -20
