#!/usr/bin/env python3
# 生成 Android 静态链接用的 component map：
#  - uri 形式的组件：库里查 *_component_getFactory
#  - constructor 形式的实现：按符号名定位到具体库
# Writer/Calc/Impress 等大模块不静态链进 libvclspike.so：
#  - 组件表里跳过这些库的构造器（避免 libvclspike.so 出现未定义引用）
#  - 另生成 archive -> 动态库 的映射，由 cppuhelper 在首次查组件时 dlopen
#  - 另生成 module_symbols.txt 列出各动态库需要 -u 保留下来的构造器入口
# 用法: gen_maps.py <rdb> [<rdb> ...]
import glob
import os
import subprocess
import sys
import xml.etree.ElementTree as ET

NS = '{http://openoffice.org/2010/uno-components}'
PROG = os.environ.get('LO_PROG', '/home/huang/core/instdir/program')
NDK = os.environ.get('NDK', '/home/huang/android-ndk-r28c')
NM = os.path.join(NDK, 'toolchains/llvm/prebuilt/linux-x86_64/bin/llvm-nm')
VCLSPIKE_DIR = os.environ.get('VCLSPIKE_DIR', '/home/huang/vclspike')
OUT = os.path.join(VCLSPIKE_DIR, 'component_maps.cxx')
ROOTS_OUT = os.path.join(VCLSPIKE_DIR, 'module_symbols.txt')

# 不静态链进 libvclspike.so 的大模块：静态归档 -> 运行时动态库
DYNAMIC_MODULES = {
    'libswlo.a': 'libswlo.so',
    'libswdlo.a': 'libswlo.so',
    'libsw_writerfilterlo.a': 'libswlo.so',
    'libmswordlo.a': 'libswlo.so',
    'libsclo.a': 'libsclo.so',
    'libscdlo.a': 'libsclo.so',
    'libscfiltlo.a': 'libsclo.so',
    'libscuilo.a': 'libsclo.so',
    'libsdlo.a': 'libsdlo.so',
    'libsddlo.a': 'libsdlo.so',
    'libsduilo.a': 'libsdlo.so',
    'libslideshowlo.a': 'libsdlo.so',
}

sym_to_lib = {}
lib_syms = {}


def load_lib(path):
    lib = os.path.basename(path)
    if lib in lib_syms:
        return lib_syms[lib]
    out = subprocess.run([NM, '--extern-only', '--defined-only', path],
                         capture_output=True, text=True).stdout
    syms = set()
    for line in out.splitlines():
        parts = line.split()
        if len(parts) >= 2:
            syms.add(parts[-1])
    lib_syms[lib] = syms
    for s in syms:
        sym_to_lib.setdefault(s, lib)
    return syms


for p in sorted(glob.glob(os.path.join(PROG, 'lib*.a'))):
    load_lib(p)

factories = []   # (lib, func)
ctors = []       # (symbol, lib)
dyn_roots = []   # (dso, constructor symbol)
missing = []

for rdb in sys.argv[1:]:
    root = ET.parse(rdb).getroot()
    for comp in root.findall(NS + 'component'):
        uri = comp.get('uri')
        dyn_dso = None
        if uri:
            lib = os.path.basename(uri)
            syms = lib_syms.get(lib)
            if syms is None:
                missing.append(('lib', lib))
                continue
            dyn_dso = DYNAMIC_MODULES.get(lib)
            if dyn_dso is None:
                cands = [s for s in syms if s.endswith('_component_getFactory')]
                if cands:
                    factories.append((lib, cands[0]))
                else:
                    missing.append(('factory', lib))
        for impl in comp.findall(NS + 'implementation'):
            c = impl.get('constructor')
            if not c:
                continue
            lib = sym_to_lib.get(c)
            if not lib or c not in lib_syms.get(lib, ()):
                missing.append(('ctor', c))
                continue
            if dyn_dso is not None:
                dyn_roots.append((dyn_dso, c))
            else:
                ctors.append((c, lib))

factories.sort()
ctors.sort()
dyn_roots = sorted(set(dyn_roots))

print('factories=%d ctors=%d dynamic_roots=%d missing=%d' % (
    len(factories), len(ctors), len(dyn_roots), len(missing)))
for m in missing[:15]:
    print('  missing', m)

with open(OUT, 'w') as f:
    f.write('#include <osl/detail/component-mapping.h>\n\n')
    f.write('extern "C" {\n')
    for lib, func in factories:
        f.write('void* %s(const char*, void*, void*);\n' % func)
    for sym, lib in ctors:
        f.write('void %s(void);\n' % sym)
    f.write('\nconst lib_to_factory_mapping* lo_get_factory_map(void)\n{\n')
    f.write('    static lib_to_factory_mapping map[] = {\n')
    for lib, func in factories:
        f.write('        { "%s", %s },\n' % (lib, func))
    f.write('        { 0, 0 }\n    };\n    return map;\n}\n')
    f.write('\nconst lib_to_constructor_mapping* lo_get_constructor_map(void)\n{\n')
    f.write('    static lib_to_constructor_mapping map[] = {\n')
    for sym, lib in ctors:
        f.write('        { "%s", %s },\n' % (sym, sym))
    f.write('        { 0, 0 }\n    };\n    return map;\n}\n')
    f.write('\n#if defined(__ANDROID__)\n')
    f.write('const lib_to_dynamic_lib_mapping* lo_get_dynamic_lib_map(void)\n{\n')
    f.write('    static lib_to_dynamic_lib_mapping map[] = {\n')
    for archive, dso in sorted(DYNAMIC_MODULES.items()):
        f.write('        { "%s", "%s" },\n' % (archive, dso))
    f.write('        { 0, 0 }\n    };\n    return map;\n}\n')
    f.write('#endif\n}\n')

with open(ROOTS_OUT, 'w') as f:
    for dso, sym in dyn_roots:
        f.write('%s %s\n' % (dso, sym))

print('wrote', OUT, 'and', ROOTS_OUT)