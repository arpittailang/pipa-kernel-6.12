#!/system/bin/sh
echo "== SF layers summary:"
dumpsys SurfaceFlinger --list 2>/dev/null | head -20
echo "== composition:"
dumpsys SurfaceFlinger 2>/dev/null | grep -iE 'Composition Type|composition|hwc|GPU|client' | head -20
echo "== display vsync:"
dumpsys SurfaceFlinger 2>/dev/null | grep -iE 'Display 0|vsync|present|period' | head -12
echo "== gpu faults:"
logcat -d -b all 2>/dev/null | grep -iE 'kgsl' | tail -12
