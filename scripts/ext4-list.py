import struct, sys, mmap

SB_MAGIC = 0xEF53

class Ext4:
    def __init__(self, path):
        self.fh = open(path, 'rb')
        self.f = mmap.mmap(self.fh.fileno(), 0, access=mmap.ACCESS_READ)
        d = self.f
        sb = 1024
        assert struct.unpack_from('<H', d, sb + 0x38)[0] == SB_MAGIC, 'not ext4'
        self.inodes_count = struct.unpack_from('<I', d, sb + 0x00)[0]
        self.blocks_count = struct.unpack_from('<I', d, sb + 0x04)[0]
        self.first_data_block = struct.unpack_from('<I', d, sb + 0x14)[0]
        self.log_block = struct.unpack_from('<I', d, sb + 0x18)[0]
        self.bs = 1024 << self.log_block
        self.inode_size = struct.unpack_from('<H', d, sb + 0x58)[0]
        self.inodes_per_group = struct.unpack_from('<I', d, sb + 0x28)[0]
        self.desc_size = struct.unpack_from('<H', d, sb + 0xFE)[0] if self.bs >= 2048 or True else 32
        incompat = struct.unpack_from('<I', d, sb + 0x60)[0]
        self.is64 = bool(incompat & 0x80)
        gdt = (self.first_data_block + 1) * self.bs
        self.groups = []
        g = 0
        while g * self.inodes_per_group < self.inodes_count:
            o = gdt + g * self.desc_size
            itab = struct.unpack_from('<I', d, o + 8)[0]
            if self.desc_size >= 64:
                itab |= struct.unpack_from('<I', d, o + 0x28)[0] << 32
            self.groups.append(itab)
            g += 1

    def inode(self, ino):
        g = (ino - 1) // self.inodes_per_group
        idx = (ino - 1) % self.inodes_per_group
        o = self.groups[g] * self.bs + idx * self.inode_size
        d = self.f
        mode = struct.unpack_from('<H', d, o)[0]
        size = struct.unpack_from('<I', d, o + 4)[0]
        flags = struct.unpack_from('<I', d, o + 0x20)[0]
        size_hi = struct.unpack_from('<I', d, o + 0x6C)[0]
        size |= size_hi << 32
        iblock = d[o + 40:o + 100]
        return mode, size, flags, iblock

    def blocks_of(self, ino):
        mode, size, flags, iblock = self.inode(ino)
        blks = []
        if flags & 0x80000:  # extents
            self._extent_node(iblock, blks, depth_hint=0)
        else:
            for i in range(12):
                b = struct.unpack_from('<I', iblock, i * 4)[0]
                if b:
                    blks.append(b)
            ind = struct.unpack_from('<I', iblock, 48)[0]
            if ind:
                ent = self.f[ind * self.bs:(ind + 1) * self.bs]
                for i in range(self.bs // 4):
                    b = struct.unpack_from('<I', ent, i * 4)[0]
                    if b:
                        blks.append(b)
        return blks, size

    def _extent_node(self, node, out, depth_hint):
        magic, entries, maxe, depth = struct.unpack_from('<HHHH', node, 0)
        assert magic == 0xF30A, 'bad extent magic %x' % magic
        for i in range(entries):
            o = 12 + i * 12
            if depth == 0:
                ee_block, ee_len, ee_start_hi, ee_start_lo = struct.unpack_from('<IHHI', node, o)
                start = (ee_start_hi << 32) | ee_start_lo
                if ee_len > 32768:
                    ee_len -= 32768
                for b in range(start, start + ee_len):
                    out.append(b)
            else:
                ei_block, ei_leaf_lo, ei_leaf_hi = struct.unpack_from('<IIH', node, o)
                child = self.f[ei_leaf_lo * self.bs:(ei_leaf_lo + 1) * self.bs]
                self._extent_node(child, out, depth_hint + 1)

    def read_file(self, ino, limit=None):
        blks, size = self.blocks_of(ino)
        if limit:
            size = min(size, limit)
        out = bytearray()
        for b in blks:
            if len(out) >= size:
                break
            take = min(self.bs, size - len(out))
            out += self.f[b * self.bs:b * self.bs + take]
        return bytes(out)

    def walk(self, ino=2, prefix=''):
        mode, size, flags, iblock = self.inode(ino)
        if mode & 0xF000 != 0x4000:
            yield prefix, ino, mode, size
            return
        blks, size = self.blocks_of(ino)
        for b in blks:
            base = b * self.bs
            pos = 0
            while pos < self.bs:
                entry_ino, rec_len = struct.unpack_from('<IH', self.f, base + pos)
                name_len = self.f[base + pos + 6]
                ftype = self.f[base + pos + 7]
                name = self.f[base + pos + 8:base + pos + 8 + name_len].decode('latin1')
                if entry_ino and name not in ('.', '..'):
                    path = prefix + '/' + name
                    yield from self.walk(entry_ino, path)
                pos += rec_len
                if rec_len == 0:
                    break

def main():
    img = sys.argv[1]
    action = sys.argv[2]
    fs = Ext4(img)
    if action == 'ls':
        for path, ino, mode, size in fs.walk():
            t = 'd' if mode & 0xF000 == 0x4000 else 'f'
            print(f'{t} {size:>12d} {path}')
    elif action == 'grep':
        pat = sys.argv[3].encode()
        for path, ino, mode, size in fs.walk():
            if mode & 0xF000 != 0x8000:
                continue
            data = fs.read_file(ino)
            if pat in data:
                print(f'{path} (size {size})')

main()
