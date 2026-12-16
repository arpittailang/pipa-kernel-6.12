#!/system/bin/sh
zcat /proc/config.gz 2>/dev/null | grep -E 'BPF|CGROUP' | head -30
echo "== rust/ashmem:"
zcat /proc/config.gz 2>/dev/null | grep -iE 'RUST|ASHMEM|SHMEM'
