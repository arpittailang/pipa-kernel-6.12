#!/system/bin/sh
dmesg | grep -iE 'SDM|HWCSession|composer|drm|dri' | tail -30
