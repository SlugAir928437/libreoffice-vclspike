#!/usr/bin/env python3
# 生成 Android 静态链接用的 component map：
#  - uri 形式的组件：库里查 *_component_getFactory
#  - constructor 形式的实现：按符号名定位到具体库
# 用法: gen_maps.py <rdb> [<rdb> ...]
import glob
import os
import re
import subprocess
import sys
import xml.etree.ElementTree as ET

NS = '{http://openoffice.org/2010/uno-components}'
PROG = os.environ.get('LO_PROG', '/home/huang/core/instdir/program')
NDK = os.environ.get('NDK', '/home/huang/android-ndk-r28c')
NM = os.path.join(NDK, 'toolchains/llvm/prebuilt/linux-x86_64/bin/llvm-nm')
OUT = os.path.join(os.environ.get('VCLSPIKE_DIR', '/home/huang/vclspike'), 'component_maps.cxx')

sym_to_lib = {}
lib_syms = {}


def load_lib(path):
    lib = os.path.basename(path)
    if lib in lib_syms:
        return lib_syms[lib]
    out = subprocess.run([NM, '--defined-only', path], capture_output=True, text=True).stdout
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
missing = []

for rdb in sys.argv[1:]:
    root = ET.parse(rdb).getroot()
    for comp in root.findall(NS + 'component'):
        uri = comp.get('uri')
        if uri:
            lib = os.path.basename(uri)
            syms = lib_syms.get(lib)
            if syms is None:
                missing.append(('lib', lib))
                continue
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
            if lib:
                ctors.append((c, lib))
            else:
                missing.append(('ctor', c))

factories.sort()
ctors.sort()

print('factories=%d ctors=%d missing=%d' % (len(factories), len(ctors), len(missing)))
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
    f.write('        { 0, 0 }\n    };\n    return map;\n}\n}\n')

print('wrote', OUT)
