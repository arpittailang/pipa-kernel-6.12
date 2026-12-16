import mmap, struct, sys, os

SPARSE_MAGIC = 0xED26FF3A
LP_MAGIC = 0x414C5030

class SparseReader:
    def __init__(self, f, size):
        self.f = f
        self.size = size
        hdr = f[:28]
        magic, major, minor, fhs, chs, blk, tblks, tchunks, csum = struct.unpack('<IHHHHIIII', hdr)
        assert magic == SPARSE_MAGIC
        self.blk = blk
        self.chunks = []
        pos = fhs
        for _ in range(tchunks):
            ctype, _, csz, tsz = struct.unpack('<HHII', f[pos:pos+12])
            payload = pos + chs
            if ctype == 0xCAC1:
                self.chunks.append(('raw', csz, payload))
            elif ctype == 0xCAC2:
                self.chunks.append(('fill', csz, f[payload:payload+4]))
            elif ctype == 0xCAC3:
                self.chunks.append(('zero', csz, None))
            elif ctype == 0xCAC4:
                pass
            else:
                raise RuntimeError('bad chunk type %x' % ctype)
            pos += tsz
    def read_at(self, off, ln):
        out = bytearray()
        blk = self.blk
        while ln > 0:
            b = off // blk
            within = off % blk
            # find chunk covering block b
            start = 0
            for kind, csz, payload in self.chunks:
                if b < start + csz:
                    idx = b - start
                    if kind == 'raw':
                        fo = payload + idx * blk + within
                        take = min(ln, blk - within)
                        out += self.f[fo:fo+take]
                    elif kind == 'fill':
                        take = min(ln, blk - within)
                        pat = payload * ((take + 3) // 4 + 1)
                        out += pat[within:within+take]
                    else:
                        take = min(ln, blk - within)
                        out += b'\0' * take
                    off += take; ln -= take
                    break
                start += csz
            else:
                raise RuntimeError('block %d beyond chunks' % b)
        return bytes(out)

class RawReader:
    def __init__(self, f, size):
        self.f = f
    def read_at(self, off, ln):
        return self.f[off:off+ln]

def main():
    src = sys.argv[1]
    action = sys.argv[2] if len(sys.argv) > 2 else 'list'
    with open(src, 'rb') as fh:
        size = os.path.getsize(src)
        f = mmap.mmap(fh.fileno(), 0, access=mmap.ACCESS_READ)
        magic = struct.unpack('<I', f[:4])[0]
        rd = SparseReader(f, size) if magic == SPARSE_MAGIC else RawReader(f, size)
        head = rd.read_at(0, 8 * 1024 * 1024)
        meta_pos = head.find(struct.pack('<I', LP_MAGIC))
        if meta_pos < 0:
            print('no LP metadata found'); return
        m, major, minor, header_size = struct.unpack_from('<IHHI', rd.read_at(meta_pos, 12), 0)
        tables_size = struct.unpack('<I', rd.read_at(meta_pos + 44, 4))[0]
        print(f'metadata v{major}.{minor} header_size={header_size} tables_size={tables_size}')
        desc = meta_pos + 80
        tables_base = meta_pos + header_size
        d = rd.read_at(desc, 48)
        def table(i):
            off, num, esz = struct.unpack_from('<III', d, i * 12)
            return tables_base + off, num, esz
        p_off, np, p_sz = table(0)
        e_off, ne, e_sz = table(1)
        g_off, ng, g_sz = table(2)
        b_off, nb, b_sz = table(3)
        print(f'partitions={np} extents={ne} groups={ng} block_devices={nb}')
        ptab = rd.read_at(p_off, np * p_sz)
        etab = rd.read_at(e_off, ne * e_sz)
        gtab = rd.read_at(g_off, ng * g_sz)
        btab = rd.read_at(b_off, nb * b_sz)
        groups = []
        for i in range(ng):
            o = i * g_sz
            name = gtab[o:o+36].split(b'\0')[0].decode()
            flags, maxsize = struct.unpack_from('<IQ', gtab, o + 36)
            groups.append((name, flags, maxsize))
        for i in range(nb):
            o = i * b_sz
            fls, align, aoff, bsize = struct.unpack_from('<QIIQ', btab, o)
            name = btab[o+24:o+60].split(b'\0')[0].decode()
            print(f'BLOCKDEV {name} first_logical_sector={fls} size={bsize}')
        parts = []
        for i in range(np):
            o = i * p_sz
            name = ptab[o:o+36].split(b'\0')[0].decode()
            attrs, fe, n, g = struct.unpack_from('<IIII', ptab, o + 36)
            total = 0
            exts = []
            for j in range(n):
                eo = (fe + j) * e_sz
                ns, tt, td, tsrc = struct.unpack_from('<QIQI', etab, eo)
                exts.append((ns, tt, td, tsrc))
                total += ns * 512
            gname = groups[g][0] if g < len(groups) else str(g)
            parts.append((name, gname, total, exts))
            print(f'PART {name:22s} group={gname:24s} size={total:>12d} extents={n}')
        if action == 'list':
            return
        want = action
        out = sys.argv[3]
        for name, gname, total, exts in parts:
            if name == want:
                with open(out, 'wb') as of:
                    for ns, tt, td, tsrc in exts:
                        ln = ns * 512
                        if tt == 1:
                            of.write(b'\0' * ln)
                        else:
                            off = td * 512
                            while ln > 0:
                                take = min(ln, 4 * 1024 * 1024)
                                of.write(rd.read_at(off, take))
                                off += take; ln -= take
                print(f'extracted {name} -> {out} ({total} bytes)')
                return
        print(f'partition {want} not found')

main()
