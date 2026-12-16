#!/system/bin/sh
logcat -d -b all 2>/dev/null | grep -iE 'SDM|HWCSession|IDisplayConfig|QtiComposer|SurfaceFlinger' | tail -45
