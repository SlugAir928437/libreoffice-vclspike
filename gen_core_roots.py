#!/usr/bin/env python3
# 根据所有已链接 .so 的缺失符号清单，为 libvclspike.so 生成额外的 -u 入口：
# 这些符号本来就在 libvclspike.so 使用的公共静态归档 / libc++_static.a 里，
# 只是之前因为 --gc-sections 未被引用而被裁掉；把模块需要的符号作为根保留下来。
# 用法: gen_core_roots.py
import os
import subprocess
import sys

ROOT = os.path.dirname(os.path.abspath(__file__))
ARCH = os.environ.get('ARCH', 'arm64-v8a')
CORE = os.environ.get('CORE', '/home/huang/core')
NDK = os.environ.get('NDK', '/home/huang/android-ndk-r28c')
PROG = os.path.join(CORE, 'instdir/program')
OUTDIR = os.path.join(ROOT, 'build-' + ARCH)
NM = os.path.join(NDK, 'toolchains/llvm/prebuilt/linux-x86_64/bin/llvm-nm')

if ARCH == 'arm64-v8a':
    NDK_TRIPLE = 'aarch64-linux-android'
elif ARCH == 'x86_64':
    NDK_TRIPLE = 'x86_64-linux-android'
else:
    sys.exit('unsupported ARCH=' + ARCH)

MISSING = os.path.join(OUTDIR, 'missing-%s.txt' % ARCH)
ROOTS_OUT = os.path.join(OUTDIR, 'core-extra-roots.txt')
UNRESOLVED_OUT = os.path.join(OUTDIR, 'unresolved-core-roots.txt')

MODULE_ARCHIVES = {
    'libswlo.a', 'libswdlo.a', 'libsw_writerfilterlo.a', 'libmswordlo.a',
    'libsclo.a', 'libscdlo.a', 'libscfiltlo.a', 'libscuilo.a',
    'libsdlo.a', 'libsddlo.a', 'libsduilo.a', 'libslideshowlo.a',
}

missing = set(x.strip() for x in open(MISSING) if x.strip())
found = set()
# 保留之前几轮已经加入的根符号：每轮 missing 只包含当前仍未解析的符号
if os.path.exists(ROOTS_OUT):
    for line in open(ROOTS_OUT):
        line = line.strip()
        if line.startswith('-Wl,-u,'):
            found.add(line[len('-Wl,-u,'):])

def scan_archive(path):
    if not os.path.exists(path) or os.path.getsize(path) == 0:
        return
    out = subprocess.run([NM, '--defined-only', '--extern-only', path],
                         capture_output=True, text=True).stdout
    for line in out.splitlines():
        p = line.split()
        if len(p) >= 2 and p[-1] in missing:
            found.add(p[-1])

def scan_archives(archive_list):
    for a in archive_list:
        if not os.path.exists(a) or os.path.getsize(a) == 0:
            continue
        out = subprocess.run([NM, '--defined-only', '--extern-only', a],
                             capture_output=True, text=True).stdout
        for line in out.splitlines():
            p = line.split()
            if len(p) >= 2 and p[-1] in missing:
                found.add(p[-1])

prog_archives = []
if os.path.isdir(PROG):
    for f in sorted(os.listdir(PROG)):
        if not f.endswith('.a') or f in MODULE_ARCHIVES:
            continue
        prog_archives.append(os.path.join(PROG, f))

static_dir = os.path.join(CORE, 'workdir/LinkTarget/StaticLibrary')
static_archives = []
if os.path.isdir(static_dir):
    for f in sorted(os.listdir(static_dir)):
        if f.endswith('.a') and f not in MODULE_ARCHIVES:
            static_archives.append(os.path.join(static_dir, f))

# 与 link.sh 一致：核心库也会链接这些外部静态库（orcus/icu/boost/...）
ext_archives = []
for dirpath, dirnames, filenames in os.walk(os.path.join(CORE, 'workdir/UnpackedTarball')):
    if '/host' in dirpath or '/build-side' in dirpath or '/fontconfig/' in dirpath or '/freetype/' in dirpath:
        continue
    for f in filenames:
        if f.endswith('.a'):
            ext_archives.append(os.path.join(dirpath, f))

scan_archives(prog_archives + static_archives + sorted(ext_archives))

# 模块用到的 libc++ 符号若核心库也没引用过，就从 NDK 的 libc++_static.a 里拉进来
libcxx = os.path.join(NDK, 'toolchains/llvm/prebuilt/linux-x86_64/sysroot/usr/lib',
                      NDK_TRIPLE, 'libc++_static.a')
if os.path.exists(libcxx):
    scan_archive(libcxx)

remaining = sorted(missing - found)
with open(ROOTS_OUT, 'w') as f:
    for s in sorted(found):
        f.write('-Wl,-u,%s\n' % s)
with open(UNRESOLVED_OUT, 'w') as f:
    for s in remaining:
        f.write(s + '\n')

print('core roots: missing=%d found=%d roots=%s remaining=%d -> %s' % (
    len(missing), len(found), ROOTS_OUT, len(remaining), UNRESOLVED_OUT))
for s in remaining[:30]:
    print('  unresolved:', s)