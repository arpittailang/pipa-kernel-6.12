#!/system/bin/sh
echo "== touch:"
dumpsys input 2>/dev/null | grep -iE 'touch|Device [0-9]+:' | head -10
getevent -lp 2>/dev/null | grep -iE 'name|ABS_MT' | head -8
echo "== wifi:"
cmd wifi status 2>/dev/null | head -6
ip link 2>/dev/null | grep -E 'wlan|state'
echo "== battery/charging:"
dumpsys battery 2>/dev/null | head -12
echo "== audio:"
dumpsys audio 2>/dev/null | grep -iE 'devices:|state' | head -8
echo "== suspend state:"
cat /sys/power/state 2>/dev/null
cat /sys/power/mem_sleep 2>/dev/null
