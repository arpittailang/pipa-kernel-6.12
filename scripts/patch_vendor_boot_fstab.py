#!/usr/bin/env python3
"""Remove fstab entries from a vendor_boot DT and repack vendor_boot.img.

The device's super has no vendor_dlkm logical partition, but mengguizzz's
vendor_boot DT fstab marks /vendor_dlkm as a required first-stage mount, which
makes init reboot to recovery ~3 s into boot.  This removes the named node(s)
from /firmware/android/fstab in the vendor_boot DTB and keeps every other
header field and byte intact.

Usage: patch_vendor_boot_fstab.py <vendor_boot.img> <out.img> [node ...]
Default node: vendor_dlkm
"""
import struct
import sys


def align(x, a):
    return (x + a - 1) & ~(a - 1)


def parse_fdt(data):
    (magic, total, off_struct, off_strings, off_rsvmap, ver, last_comp,
     boot_cpuid, size_strings, size_struct) = struct.unpack('>10I', data[:40])
    if magic != 0xd00dfeed:
        raise SystemExit('not a flattened device tree')
    strings = data[off_strings:off_strings + size_strings]
    rsvmap = data[off_rsvmap:off_struct]
    pos = off_struct
    root = {'name': '', 'props': [], 'children': []}
    stack = [root]
    while pos < off_struct + size_struct:
        tok, = struct.unpack('>I', data[pos:pos + 4])
        pos += 4
        if tok == 1:
            end = data.index(b'\0', pos)
            name = data[pos:end].decode('ascii', 'replace')
            pos = align(end + 1, 4)
            node = {'name': name, 'props': [], 'children': []}
            stack[-1]['children'].append(node)
            stack.append(node)
        elif tok == 2:
            stack.pop()
        elif tok == 3:
            ln, nameoff = struct.unpack('>II', data[pos:pos + 8])
            pos += 8
            val = data[pos:pos + ln]
            pos = align(pos + ln, 4)
            stack[-1]['props'].append((nameoff, val))
        elif tok == 4:
            pass
        elif tok == 9:
            break
    return {'ver': ver, 'last_comp': last_comp, 'boot_cpuid': boot_cpuid,
            'rsvmap': rsvmap, 'strings': strings, 'root': root['children'][0]}


def serialize_fdt(fdt):
    out = bytearray()

    def emit(node):
        out.extend(struct.pack('>I', 1))
        nb = node['name'].encode() + b'\0'
        out.extend(nb)
        out.extend(b'\0' * (align(len(nb), 4) - len(nb)))
        for nameoff, val in node['props']:
            out.extend(struct.pack('>III', 3, len(val), nameoff))
            out.extend(val)
            out.extend(b'\0' * (align(len(val), 4) - len(val)))
        for child in node['children']:
            emit(child)
        out.extend(struct.pack('>I', 2))

    emit(fdt['root'])
    out.extend(struct.pack('>I', 9))
    structlen = len(out)
    strings = fdt['strings']
    rsvmap = fdt['rsvmap']
    off_rsv = align(40, 8)
    off_struct = off_rsv + len(rsvmap)
    off_strings = off_struct + structlen
    total = align(off_strings + len(strings), 4)
    hdr = struct.pack('>10I', 0xd00dfeed, total, off_struct, off_strings,
                      off_rsv, fdt['ver'], fdt['last_comp'], fdt['boot_cpuid'],
                      len(strings), structlen)
    blob = bytearray(hdr)
    blob.extend(b'\0' * (off_rsv - len(blob)))
    blob.extend(rsvmap)
    blob.extend(out)
    blob.extend(strings)
    blob.extend(b'\0' * (total - len(blob)))
    return bytes(blob)


def child(node, name):
    for c in node['children']:
        if c['name'] == name:
            return c
    return None


def main():
    src, dst = sys.argv[1], sys.argv[2]
    drop = sys.argv[3:] or ['vendor_dlkm']
    img = open(src, 'rb').read()
    if img[:8] != b'VNDRBOOT':
        raise SystemExit('not a vendor_boot image')
    (magic, hdr_ver, page, kernel_addr, ramdisk_addr,
     vramdisk_size) = struct.unpack('<8sIIIII', img[:28])
    cmdline = img[28:28 + 2048]
    tags_addr, = struct.unpack('<I', img[2076:2080])
    name = img[2080:2096]
    header_size, dtb_size = struct.unpack('<II', img[2096:2104])
    dtb_addr, = struct.unpack('<Q', img[2104:2112])
    dtb_off = align(header_size, page) + align(vramdisk_size, page)
    fdt = parse_fdt(img[dtb_off:dtb_off + dtb_size])
    fstab = child(child(child(fdt['root'], 'firmware'), 'android'), 'fstab')
    if fstab is None:
        raise SystemExit('no /firmware/android/fstab node')
    for entry in drop:
        node = child(fstab, entry)
        if node is None:
            print(f'warning: {entry} not present')
            continue
        fstab['children'].remove(node)
        print(f'removed fstab entry {entry}')
    newdtb = serialize_fdt(fdt)
    hdr = bytearray()
    hdr.extend(struct.pack('<8sIIIII', magic, hdr_ver, page, kernel_addr,
                           ramdisk_addr, vramdisk_size))
    hdr.extend(cmdline)
    hdr.extend(struct.pack('<I', tags_addr))
    hdr.extend(name)
    hdr.extend(struct.pack('<II', header_size, len(newdtb)))
    hdr.extend(struct.pack('<Q', dtb_addr))
    hdr.extend(b'\0' * (align(header_size, page) - len(hdr)))
    hdr.extend(b'\0' * align(vramdisk_size, page))
    hdr.extend(newdtb)
    hdr.extend(b'\0' * (align(len(hdr), page) - len(hdr)))
    with open(dst, 'wb') as f:
        f.write(hdr)
    print(f'wrote {dst}: dtb {dtb_size} -> {len(newdtb)} bytes, image {len(hdr)} bytes')


if __name__ == '__main__':
    main()
