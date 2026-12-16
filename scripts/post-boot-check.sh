#!/system/bin/sh
echo "== composer/hwc/drm logs:"
logcat -d -b all 2>/dev/null | grep -iE 'composer|hwc3|drm_hwcomposer|CANNOT LINK' | tail -25
echo "== SF:"
logcat -d -b all 2>/dev/null | grep -iE 'SurfaceFlinger' | tail -15
echo "== services:"
service list 2>/dev/null | grep -iE 'composer|display|graphics'
echo "== screencap:"
timeout 15 screencap -p /data/local/tmp/scr.png; echo "rc=$?"
ls -la /data/local/tmp/scr.png 2>/dev/null
echo "== boot:"
getprop init.svc.surfaceflinger; getprop sys.boot_completed; getprop init.svc.zygote
