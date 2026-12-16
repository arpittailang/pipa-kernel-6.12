#!/system/bin/sh
echo "== power:"
dumpsys power 2>/dev/null | grep -iE 'mWakefulness|Display Power|mScreenBrightness|mHoldingDisplay' | head -8
echo "== display:"
dumpsys display 2>/dev/null | grep -iE 'mDisplayState|DisplayDeviceInfo|state ' | head -8
echo "== hwc/drm logs:"
logcat -d -b all 2>/dev/null | grep -iE 'drm_hwcomposer|hwc |HWC' | tail -20
echo "== composer proc:"
pidof vendor.qti.hardware.display.composer-service
echo "== keyguard:"
dumpsys window 2>/dev/null | grep -iE 'mCurrentFocus|mFocusedApp|KeyguardShowing|mDreamingLockscreen' | head -6
echo "== bootanim:"
getprop init.svc.bootanim
getprop service.bootanim.exit
