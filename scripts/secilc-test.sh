#!/system/bin/sh
# baseline test of the CIL set init compiles, using the device's own secilc
SB=/tmp/sb/system
export LD_LIBRARY_PATH=$SB/lib64
CIL="$SB/etc/selinux/plat_sepolicy.cil $SB/etc/selinux/plat_sepolicy_genfs_202504.cil $SB/etc/selinux/plat_sepolicy_genfs_202604.cil $SB/etc/selinux/plat_sepolicy_genfs_202704.cil /tmp/base/etc/selinux/plat_pub_versioned.cil /tmp/ob/etc/selinux/odm_sepolicy.cil"
$SB/bin/secilc -m -N -o /tmp/out.policy $CIL /tmp/test_vendor.cil 2>&1 | head -20
echo "secilc rc=$?"
ls -la /tmp/out.policy 2>/dev/null
rm -f /tmp/out.policy
