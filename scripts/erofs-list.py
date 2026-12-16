import struct, sys, mmap

MAGIC = 0xE0F5E1E2

def lz4_block_decompress(src, expected=None, maxout=None):
    out = bytearray()
    i = 0
    n = len(src)
    while i < n:
        token = src[i]
        i += 1
        lit = token >> 4
        if lit == 15:
            while True:
                b = src[i]; i += 1
                lit += b
                if b != 255:
                    break
        out += src[i:i + lit]
        i += lit
        if i >= n:
            break
        offset = src[i] | (src[i + 1] << 8)
        i += 2
        mlen = token & 15
        if mlen == 15:
            while True:
                b = src[i]; i += 1
                mlen += b
                if b != 255:
                    break
        mlen += 4
        start = len(out) - offset
        for j in range(mlen):
            out.append(out[start + j])
        if maxout is not None and len(out) >= maxout:
            break
    if expected is not None and len(out) != expected:
        raise RuntimeError('lz4: got %d expected %d' % (len(out), expected))
    return bytes(out)

class Erofs:
    def __init__(self, path):
        self.fh = open(path, 'rb')
        self.f = mmap.mmap(self.fh.fileno(), 0, access=mmap.ACCESS_READ)
        d = self.f
        sb = 1024
        assert struct.unpack_from('<I', d, sb)[0] == MAGIC, 'not erofs'
        self.feature_compat = struct.unpack_from('<I', d, sb + 8)[0]
        self.blkszbits = d[sb + 12]
        self.bs = 1 << self.blkszbits
        self.root_nid = struct.unpack_from('<H', d, sb + 14)[0]
        self.inos = struct.unpack_from('<Q', d, sb + 16)[0]
        self.blocks = struct.unpack_from('<I', d, sb + 36)[0]
        self.meta_blkaddr = struct.unpack_from('<I', d, sb + 40)[0]
        self.xattr_blkaddr = struct.unpack_from('<I', d, sb + 44)[0]
        self.feature_incompat = struct.unpack_from('<I', d, sb + 80)[0]

    def inode(self, nid):
        o = self.meta_blkaddr * self.bs + nid * 32
        fmt = struct.unpack_from('<H', self.f, o)[0]
        layout = fmt & 1
        datalayout = (fmt >> 1) & 7
        mode = struct.unpack_from('<H', self.f, o + 4)[0]
        size = struct.unpack_from('<I', self.f, o + 8)[0]
        if layout == 0:
            raw = struct.unpack_from('<I', self.f, o + 16)[0]
            xattr_icount = struct.unpack_from('<H', self.f, o + 2)[0]
            ino = struct.unpack_from('<I', self.f, o + 28)[0]
            hdr = 32
        else:
            size = struct.unpack_from('<Q', self.f, o + 8)[0]
            raw = struct.unpack_from('<I', self.f, o + 20)[0]
            xattr_icount = struct.unpack_from('<H', self.f, o + 2)[0]
            ino = struct.unpack_from('<I', self.f, o + 36)[0]
            hdr = 48
        # xattr area size: icount: 0 = none, else (icount-1)*4+12 shared, (icount&1)*4 + 12 inline
        xs = ((xattr_icount - 1) * 4 + 12) if xattr_icount else 0
        return mode, size, datalayout, raw, hdr + xs

    def read_inode(self, nid, limit=None):
        mode, size, datalayout, raw, hdr = self.inode(nid)
        n = size if limit is None else min(size, limit)
        if datalayout == 2:  # flat_inline: full blocks at raw_blkaddr, tail inline after inode
            tail = size % self.bs
            full = size - tail
            out = bytearray()
            if full:
                out += self.f[raw * self.bs: raw * self.bs + min(full, n)]
            if n > full:
                o = self.meta_blkaddr * self.bs + nid * 32 + hdr
                out += self.f[o:o + (n - full)]
            return bytes(out)
        if datalayout == 0:  # flat_plain
            return self.f[raw * self.bs: raw * self.bs + n]
        if datalayout in (1, 3):  # compressed_full / compressed_compact
            return self.read_compressed(nid, raw, size, hdr)[:n]
        return None  # compressed

    def read_compressed(self, nid, raw, size, hdr):
        bs = self.bs
        nlcn = (size + bs - 1) // bs
        out = bytearray()
        for lcn in range(nlcn):
            if self.datalayout_of(nid) == 3:
                o = self.meta_blkaddr * bs + nid * 32 + hdr + lcn * 8
                advise, clusterofs, blkaddr = struct.unpack_from('<HHI', self.f, o)
            else:
                advise, clusterofs, blkaddr = 0, 0, raw + lcn
            blk = self.f[blkaddr * bs:(blkaddr + 1) * bs]
            dec = lz4_block_decompress(blk, maxout=bs)
            take = min(bs, size - lcn * bs)
            start = clusterofs if clusterofs < bs else 0
            out += dec[start:start + take]
        return bytes(out)

    def datalayout_of(self, nid):
        o = self.meta_blkaddr * self.bs + nid * 32
        fmt = struct.unpack_from('<H', self.f, o)[0]
        return (fmt >> 1) & 7

    def walk(self, nid=None, prefix=''):
        if nid is None:
            nid = self.root_nid
        mode, size, datalayout, raw, hdr = self.inode(nid)
        if mode & 0xF000 != 0x4000:
            yield prefix, nid, mode, size, datalayout
            return
        data = self.read_inode(nid)
        if data is None:
            yield prefix + '/<compressed-dir>', nid, mode, size, datalayout
            return
        yield from self._walk_dirs(data, prefix)

    def _walk_dirs(self, data, prefix):
        per = self.bs // 12
        pos = 0
        while pos < len(data):
            blk = min(self.bs, len(data) - pos)
            first_nameoff = struct.unpack_from('<H', data, pos + 8)[0]
            cnt = first_nameoff // 12
            if cnt == 0 or cnt > per:
                cnt = blk // 12
            entries = []
            for i in range(cnt):
                dnid, nameoff, ftype, _ = struct.unpack_from('<QHBB', data, pos + i * 12)
                entries.append((dnid, nameoff, ftype))
            for i, (dnid, nameoff, ftype) in enumerate(entries):
                end = entries[i + 1][1] if i + 1 < cnt else blk
                if nameoff >= end or nameoff < cnt * 12:
                    continue
                name = data[pos + nameoff: pos + end].decode('latin1')
                if name in ('.', '..'):
                    continue
                path = prefix + '/' + name
                mode, size, datalayout, raw, hdr = self.inode(dnid)
                if mode & 0xF000 == 0x4000:
                    sub = self.read_inode(dnid)
                    if sub is None:
                        yield path + '/<compressed-dir>', dnid, mode, size, datalayout
                    else:
                        yield from self._walk_dirs(sub, path)
                else:
                    yield path, dnid, mode, size, datalayout
            pos += blk

def main():
    img = sys.argv[1]
    action = sys.argv[2] if len(sys.argv) > 2 else 'ls'
    fs = Erofs(img)
    if action == 'ls':
        for path, nid, mode, size, dl in fs.walk():
            t = 'd' if mode & 0xF000 == 0x4000 else 'f'
            print(f'{t} {size:>12d} nid={nid} {path}')
    elif action == 'grep':
        pat = sys.argv[3].encode()
        for path, nid, mode, size, dl in fs.walk():
            if mode & 0xF000 != 0x8000:
                continue
            data = fs.read_inode(nid)
            if data is not None and pat in data:
                print(f'{path} (size {size})')
    elif action == 'extract':
        want = sys.argv[3]
        out = sys.argv[4]
        for path, nid, mode, size, dl in fs.walk():
            if path == want:
                data = fs.read_inode(nid)
                if data is None:
                    print('compressed file, unsupported')
                    return
                with open(out, 'wb') as f:
                    f.write(data)
                print(f'wrote {path} -> {out} ({len(data)} bytes)')
                return
        print('not found')

main()
