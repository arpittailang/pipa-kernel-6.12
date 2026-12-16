#!/system/bin/sh
echo "== composer procs:"
ps -A 2>/dev/null | grep -i composer
echo "== hwservicemanager registrations:"
logcat -d -b all 2>/dev/null | grep -i 'Registration' | tail -10
logcat -d -b all 2>/dev/null | grep -iE 'hwservicemanager|hwservice' | grep -iE 'composer|display' | tail -10
echo "== composer binary logs:"
logcat -d -b all 2>/dev/null | grep -E 'SDM|vendor.qti.hard' | tail -25
echo "== all services matching hal:"
service list 2>/dev/null | grep -iE 'hardware|hal|display|gpu' | head -20
