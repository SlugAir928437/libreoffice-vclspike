#!/bin/bash
# 为当前 libvclspike.so 里所有设备上无法解析的 C 符号生成空实现（当前主要是 PDFium 等）。
# 这些路径在窗口 demo 里不会被调用，只为让 Android 动态链接器能 dlopen 成功。
# C++ 符号不能这样打桩：它们应当来自公共/外部静态归档，由 gen_core_roots.py
# 通过 -u 根保留在 libvclspike.so 中。
# 已有的桩会保留（新一轮的 unresolved 列表只含当前仍缺的符号）。
# 用法: ARCH=arm64-v8a|x86_64 bash gen_stubs.sh
set -e
ARCH=${ARCH:-arm64-v8a}
ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
OUTDIR=$ROOT/build-$ARCH
UNRESOLVED=$OUTDIR/unresolved-core-roots.txt
if [ -f "$UNRESOLVED" ]; then
    MISSING=$UNRESOLVED
else
    MISSING=$OUTDIR/missing-$ARCH.txt
fi
OUT=$ROOT/stubs-$ARCH.c
TMP=$OUT.syms
{
    if [ -f "$OUT" ]; then
        sed -n 's/^void \([A-Za-z_][A-Za-z0-9_]*\)(void) {}$/\1/p' "$OUT"
    fi
    while read -r s; do
        case "$s" in
            '') continue ;;
            lo_get_native_assetmgr) continue ;;  # demo.cxx 里自己实现
            cppuhelper_detail_findSofficePath) continue ;;  # shims.c 里实现
            _Z*) continue ;;  # C++ 符号必须由真实归档提供
        esac
        # 只处理合法 C 标识符
        echo "$s" | grep -qE '^[A-Za-z_][A-Za-z0-9_]*$' || continue
        echo "$s"
    done < "$MISSING"
} | sort -u > "$TMP"
{
    echo '/* 自动生成：无法解析符号的空实现，避免 Android 链接器 dlopen 失败 */'
    echo '#ifdef __cplusplus'
    echo 'extern "C" {'
    echo '#endif'
    while read -r s; do
        echo "void $s(void) {}"
    done < "$TMP"
    echo '#ifdef __cplusplus'
    echo '}'
    echo '#endif'
} > "$OUT"
rm -f "$TMP"
echo "stubs($ARCH): $(grep -c '^void ' "$OUT")"