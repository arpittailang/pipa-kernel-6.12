#!/system/bin/sh
cp /tmp/base/etc/selinux/vendor_sepolicy.cil /tmp/test_vendor.cil
printf '\n(allow hal_graphics_composer_default device_202604 (chr_file (getattr open read write ioctl map lock append watch)))\n' >> /tmp/test_vendor.cil
tail -2 /tmp/test_vendor.cil
/tmp/secilc-test.sh
