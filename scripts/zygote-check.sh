#!/system/bin/sh
logcat -d -b all 2>/dev/null | grep -E ' 1014 ' | tail -30
echo "== fatal:"
logcat -d -b all 2>/dev/null | grep -iE 'JNI|fatal|ashmem' | tail -12
