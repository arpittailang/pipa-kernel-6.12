import sys, struct

src, new_kernel_path, out = sys.argv[1], sys.argv[2], sys.argv[3]
data = open(src, 'rb').read()
assert data[:8] == b'ANDROID!', 'not a boot image'
kernel_size, ramdisk_size = struct.unpack('<II', data[8:16])
os_version, header_size = struct.unpack('<II', data[16:24])
header_version = struct.unpack('<I', data[40:44])[0]
cmdline = data[44:44 + 1536]
page = 4096
kernel_off = page
ramdisk_off = kernel_off + ((kernel_size + page - 1) // page) * page
ramdisk = data[ramdisk_off:ramdisk_off + ramdisk_size]
tail_off = ramdisk_off + ((ramdisk_size + page - 1) // page) * page
tail = data[tail_off:]
assert header_version in (3, 4), header_version

new_kernel = open(new_kernel_path, 'rb').read()
hdr = bytearray(data[:page])
struct.pack_into('<I', hdr, 8, len(new_kernel))
# keep ramdisk_size, os_version, header_size, header_version, cmdline as-is
img = bytes(hdr)
img += new_kernel + b'\x00' * (-len(new_kernel) % page)
img += ramdisk + b'\x00' * (-len(ramdisk) % page)
img += tail
open(out, 'wb').write(img)
print('wrote', out, len(img), 'bytes; kernel', len(new_kernel), 'ramdisk', len(ramdisk), 'header v', header_version)
