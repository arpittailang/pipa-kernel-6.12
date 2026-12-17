import struct, sys

src, out = sys.argv[1], sys.argv[2]
d = open(src, 'rb').read()
k = struct.unpack('<I', d[8:12])[0]
open(out, 'wb').write(d[4096:4096 + k])
print('kernel bytes:', k)
