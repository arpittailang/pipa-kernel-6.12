import struct, sys, hashlib

LP_MAGIC = 0x414C5030

def parse_slot(data, off):
    h = data[off:off + 128]
    if struct.unpack_from('<I', h, 0)[0] != LP_MAGIC:
        return None
    header_size = struct.unpack_from('<I', h, 8)[0]
    tables_size = struct.unpack_from('<I', h, 44)[0]
    tables = data[off + header_size: off + header_size + tables_size]
    return {'off': off, 'header': h, 'header_size': header_size,
            'tables_size': tables_size, 'tables': tables}

def verify(slot):
    h = slot['header']
    hdr_digest = hashlib.sha256(h[:12] + b'\x00' * 32 + h[44:slot['header_size']]).digest()
    ok1 = hdr_digest == h[12:44]
    ok2 = hashlib.sha256(slot['tables']).digest() == h[48:80]
    return ok1, ok2

def rebuild(slot):
    h = bytearray(slot['header'])
    t = slot['tables']
    struct.pack_into('<I', h, 44, len(t))
    h[48:80] = hashlib.sha256(t).digest()
    h[12:44] = b'\x00' * 32
    h[12:44] = hashlib.sha256(bytes(h[:slot['header_size']])).digest()
    slot['header'] = bytes(h)

def main():
    src, pname, newsize, out = sys.argv[1], sys.argv[2], int(sys.argv[3]), sys.argv[4]
    data = bytearray(open(src, 'rb').read())
    # find first metadata magic
    off = data.find(struct.pack('<I', LP_MAGIC))
    if off < 0:
        print('no metadata magic'); return
    slot = parse_slot(data, off)
    print('slot at', hex(off), 'verify', verify(slot))
    h = slot['header']
    tables = bytearray(slot['tables'])
    def desc(i):
        return struct.unpack_from('<III', h, 80 + i * 12)
    p_off, np_, p_sz = desc(0)
    e_off, ne, e_sz = desc(1)
    # find partition
    pidx = None
    for i in range(np_):
        o = p_off + i * p_sz
        name = tables[o:o + 36].split(b'\x00')[0].decode()
        if name == pname:
            pidx = i
            attrs, fe, n, g = struct.unpack_from('<IIII', tables, o + 36)
    if pidx is None:
        print('partition not found'); return
    print('partition', pname, 'first_extent', fe, 'num', n)
    ns, tt, td, ts = struct.unpack_from('<QIQI', tables, e_off + fe * e_sz)
    print('old extent sectors', ns, 'target', td)
    new_sectors = (newsize + 511) // 512
    # collect other extents
    used = []
    for i in range(ne):
        if i == fe:
            continue
        ns2, tt2, td2, ts2 = struct.unpack_from('<QIQI', tables, e_off + i * e_sz)
        if ns2:
            used.append((td2, td2 + ns2))
    used.sort()
    # can we grow in place?
    new_target = td
    end = td + new_sectors
    conflict = any(not (end <= s or td >= e) for s, e in used)
    if conflict:
        maxend = max(e for s, e in used)
        new_target = (maxend + 2047) // 2048 * 2048
        # check overlap in free tail
        conflict2 = any(not (new_target + new_sectors <= s or new_target >= e) for s, e in used)
        if conflict2:
            print('no free space'); return
        print('relocating: in-place would overlap; new target', new_target)
    else:
        print('growing in place at', new_target)
    struct.pack_into('<QIQI', tables, e_off + fe * e_sz, new_sectors, tt, new_target, ts)
    slot['tables'] = bytes(tables)
    rebuild(slot)
    print('verify after rebuild', verify(slot))
    # write all slots that match the old header
    old = data[off:off + 128]
    count = 0
    pos = 0
    while True:
        pos = data.find(struct.pack('<I', LP_MAGIC), pos)
        if pos < 0:
            break
        data[pos:pos + slot['header_size']] = slot['header']
        data[pos + slot['header_size']:pos + slot['header_size'] + slot['tables_size']] = slot['tables']
        count += 1
        pos += 4
    open(out, 'wb').write(bytes(data))
    print('patched', count, 'slots ->', out)
    print('new extent target', new_target, 'sectors', new_sectors, 'bytes', new_sectors * 512)

main()
