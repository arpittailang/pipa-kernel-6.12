#!/system/bin/sh
echo "== services:"
service list 2>/dev/null | grep -iE 'display|composer|graphics'
echo "== props:"
getprop | grep -iE 'surfaceflinger|composer|boot_completed|zygote'
echo "== dumpsys SF (head):"
timeout 20 dumpsys SurfaceFlinger --display-id 2>/dev/null | head -5
timeout 20 dumpsys SurfaceFlinger 2>/dev/null | grep -iE 'Display|refresh|mode|ERROR' | head -15
echo "== screencap test:"
timeout 20 screencap -p /data/local/tmp/scr.png; echo "screencap rc=$?"
ls -la /data/local/tmp/scr.png 2>/dev/null
