#!/usr/bin/env python3
"""让拆分出的模块 .so 共享 libvclspike.so 中的 C++ RTTI 定义。

模块库由静态归档链接而成，每个用到异常/类型信息的归档成员都会带一份 weak 的
_ZTI*（以及 _ZTS*）定义。动态链接器解析模块自己的重定位时会优先使用模块自身
的定义，导致跨 DSO 的 catch 因 typeinfo 地址不同而失败并 terminate。
这里把“核心库也导出了的同名 _ZTI* / _ZTS* 符号”在模块 .dynsym 中改成未定义，
这样模块的重定位会解析到先加载的 libvclspike.so 里的唯一一份定义。
"""
import struct
import sys

ELF_HDR_FMT = '<16sHHIQQQIHHHHHH'

def parse_dynsyms(path):
    data = bytearray(open(path, 'rb').read())
    hdr = struct.unpack_from(ELF_HDR_FMT, data, 0)
    e_shoff = hdr[6]
    e_shentsize, e_shnum, e_shstrndx = hdr[11], hdr[12], hdr[13]
    secs = []
    for i in range(e_shnum):
        off = e_shoff + i * e_shentsize
        sh = struct.unpack_from('<IIQQQQIIQQ', data, off)
        secs.append(sh)
    def sec_name(sh):
        s = secs[e_shstrndx]
        base = s[4]
        end = data.find(b'\0', base + sh[0])
        return data[base + sh[0]:end].decode('latin1')
    names = [sec_name(sh) for sh in secs]
    dynsym_idx = names.index('.dynsym') if '.dynsym' in names else -1
    if dynsym_idx < 0:
        return data, None, [], []
    sh = secs[dynsym_idx]
    dynstr = secs[sh[6]]
    syms = []
    n = sh[5] // sh[9]
    for i in range(n):
        off = sh[4] + i * sh[9]
        st_name, st_info, st_other, st_shndx, st_value, st_size = struct.unpack_from('<IBBHQQ', data, off)
        if st_name:
            end = data.find(b'\0', dynstr[4] + st_name)
            name = data[dynstr[4] + st_name:end].decode('latin1')
        else:
            name = ''
        syms.append((off, name, st_info, st_other, st_shndx, st_value, st_size))
    return data, sh, syms, data

def core_exported_typeinfos(core_path):
    _, _, syms, _ = parse_dynsyms(core_path)
    s = set()
    for off, name, st_info, st_other, st_shndx, st_value, st_size in syms:
        if st_shndx != 0 and (name.startswith('_ZTI') or name.startswith('_ZTS')) and (st_info & 0xf) != 0:
            s.add(name)
    return s

def patch_module(path, core_syms):
    data = bytearray(open(path, 'rb').read())
    hdr = struct.unpack_from(ELF_HDR_FMT, data, 0)
    e_shoff = hdr[6]
    e_shentsize, e_shnum, e_shstrndx = hdr[11], hdr[12], hdr[13]
    secs = [struct.unpack_from('<IIQQQQIIQQ', data, e_shoff + i * e_shentsize) for i in range(e_shnum)]
    def sec_name(sh):
        base = secs[e_shstrndx][4]
        end = data.find(b'\0', base + sh[0])
        return data[base + sh[0]:end].decode('latin1')
    names = [sec_name(sh) for sh in secs]
    if '.dynsym' not in names:
        return 0
    sh = secs[names.index('.dynsym')]
    dynstr = secs[sh[6]]
    patched = 0
    n = sh[5] // sh[9]
    for i in range(n):
        off = sh[4] + i * sh[9]
        st_name, st_info, st_other, st_shndx, st_value, st_size = struct.unpack_from('<IBBHQQ', data, off)
        if not st_name or st_shndx == 0:
            continue
        end = data.find(b'\0', dynstr[4] + st_name)
        name = data[dynstr[4] + st_name:end].decode('latin1')
        if name in core_syms and (name.startswith('_ZTI') or name.startswith('_ZTS')):
            # 改成未定义 weak 符号：保留名字，清掉节索引/地址/大小
            struct.pack_into('<H', data, off + 6, 0)          # st_shndx = SHN_UNDEF
            struct.pack_into('<Q', data, off + 8, 0)          # st_value
            struct.pack_into('<Q', data, off + 16, 0)         # st_size
            # 绑定设为 WEAK，可见性 DEFAULT
            bind = (st_info >> 4) & 0xf
            if bind != 2:
                data[off + 4] = (st_info & 0x0f) | (2 << 4)
            data[off + 5] = 0
            patched += 1
    open(path, 'wb').write(data)
    return patched

if __name__ == '__main__':
    core = sys.argv[1]
    core_syms = core_exported_typeinfos(core)
    for mod in sys.argv[2:]:
        n = patch_module(mod, core_syms)
        print(f'{mod}: unified {n} RTTI symbols')