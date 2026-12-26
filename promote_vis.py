#!/usr/bin/env python3
"""Promote hidden/internal ELF symbol visibility to default in static archives.

LibreOffice's Android build uses --disable-dynamic-loading, so SAL_DLLPUBLIC
(and the compiler default) is visibility("hidden").  That is fine for one
monolithic shared library, but when Writer/Calc/Impress are linked as separate
shared libraries, cross-library symbols must be visible in the dynamic symbol
table.  This tool rewrites only the st_other visibility bits in the .symtab of
ELF relocatable members (sizes/offsets are untouched), leaving LO's object
files and archives otherwise unchanged.  Results are cached in <outdir>.

Usage: promote_vis.py <outdir> <archive>...
"""
import os
import struct
import sys

ELF_MAGIC = b'\x7fELF'
AR_MAGIC = b'!<arch>\n'
THIN_MAGIC = b'!<thin>\n'
SHT_SYMTAB = 2
STB_GLOBAL, STB_WEAK, STB_GNU_UNIQUE = 1, 2, 10
STV_INTERNAL, STV_HIDDEN = 1, 2


def promote_elf(data, base, length):
    if length < 64 or data[base:base + 4] != ELF_MAGIC:
        return 0
    if data[base + 4] != 2 or data[base + 5] != 1:  # ELF64 little-endian
        return 0
    e_type = struct.unpack_from('<H', data, base + 16)[0]
    if e_type != 1:  # ET_REL
        return 0
    e_shoff = struct.unpack_from('<Q', data, base + 40)[0]
    e_shentsize = struct.unpack_from('<H', data, base + 58)[0]
    e_shnum = struct.unpack_from('<H', data, base + 60)[0]
    if not e_shoff or not e_shnum or e_shentsize < 64:
        return 0
    if e_shoff + e_shnum * e_shentsize > length:
        return 0
    changed = 0
    for i in range(e_shnum):
        sh = base + e_shoff + i * e_shentsize
        if struct.unpack_from('<I', data, sh + 4)[0] != SHT_SYMTAB:
            continue
        sh_offset = struct.unpack_from('<Q', data, sh + 24)[0]
        sh_size = struct.unpack_from('<Q', data, sh + 32)[0]
        sh_entsize = struct.unpack_from('<Q', data, sh + 56)[0] or 24
        if sh_entsize < 24 or sh_offset + sh_size > length:
            continue
        for off in range(base + sh_offset, base + sh_offset + sh_size, sh_entsize):
            bind_vis = data[off + 4]
            other = data[off + 5]
            bind = bind_vis >> 4
            vis = other & 3
            if bind in (STB_GLOBAL, STB_WEAK, STB_GNU_UNIQUE) and vis in (STV_INTERNAL, STV_HIDDEN):
                data[off + 5] = other & ~3
                changed += 1
    return changed


def patch_archive(src, dst):
    with open(src, 'rb') as f:
        data = bytearray(f.read())
    if data[:8] == THIN_MAGIC:
        raise RuntimeError('thin archive not supported: ' + src)
    if data[:8] != AR_MAGIC:
        raise RuntimeError('not an ar archive: ' + src)
    pos = 8
    changed = 0
    members = 0
    n = len(data)
    while pos + 60 <= n:
        hdr = data[pos:pos + 60]
        if hdr[58:60] != b'`\n':
            raise RuntimeError('bad ar header at %d in %s' % (pos, src))
        name = hdr[0:16].decode('latin1').rstrip()
        try:
            size = int(hdr[48:58].decode('ascii').strip() or '0')
        except ValueError:
            raise RuntimeError('bad ar member size in %s' % src)
        data_start = pos + 60
        name_len = 0
        if name.startswith('#1/'):
            name_len = int(name[3:])
        if data_start + size > n:
            raise RuntimeError('truncated ar archive: %s' % src)
        elf_base = data_start + name_len
        elf_len = size - name_len
        if name not in ('/', '//', '/SYM64/') and elf_len > 4:
            if data[elf_base:elf_base + 4] == ELF_MAGIC:
                members += 1
                changed += promote_elf(data, elf_base, elf_len)
        pos = data_start + size + (size & 1)
    tmp = dst + '.tmp'
    with open(tmp, 'wb') as f:
        f.write(data)
    os.replace(tmp, dst)
    return changed, members


def main():
    if len(sys.argv) < 3:
        sys.stderr.write('usage: promote_vis.py <outdir> <archive>...\n')
        return 2
    outdir = sys.argv[1]
    os.makedirs(outdir, exist_ok=True)
    patched = skipped = 0
    total_changed = total_members = 0
    for src in sys.argv[2:]:
        if not os.path.exists(src):
            continue
        dst = os.path.join(outdir, os.path.basename(src))
        st = os.stat(src)
        try:
            dst_st = os.stat(dst)
            if dst_st.st_mtime_ns >= st.st_mtime_ns and dst_st.st_size == st.st_size:
                skipped += 1
                continue
        except FileNotFoundError:
            pass
        changed, members = patch_archive(src, dst)
        # keep dst older/equal? set mtime from src so rebuild detection works
        os.utime(dst, ns=(st.st_atime_ns, st.st_mtime_ns))
        patched += 1
        total_changed += changed
        total_members += members
    print('promote_vis: patched=%d skipped=%d objects=%d symbols=%d -> %s' % (
        patched, skipped, total_members, total_changed, outdir))
    return 0


if __name__ == '__main__':
    sys.exit(main())