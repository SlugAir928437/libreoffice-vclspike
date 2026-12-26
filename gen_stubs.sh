#!/bin/bash
# 为当前 libvclspike.so 里所有设备上无法解析的 C 符号生成空实现（当前主要是 PDFium 与 sfx2 组件工厂）。
# 这些路径在窗口 demo 里不会被调用，只为让 Android 动态链接器能 dlopen 成功。
# 用法: ARCH=arm64-v8a|x86_64 bash gen_stubs.sh
set -e
ARCH=${ARCH:-arm64-v8a}
ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
MISSING=/tmp/missing-$ARCH.txt
OUT=$ROOT/stubs-$ARCH.c
{
    echo '/* 自动生成：无法解析符号的空实现，避免 Android 链接器 dlopen 失败 */'
    echo '#ifdef __cplusplus'
    echo 'extern "C" {'
    echo '#endif'
    while read -r s; do
        case "$s" in
            '') continue ;;
            lo_get_native_assetmgr) continue ;;  # demo.cxx 里自己实现
        esac
        # 只处理合法 C 标识符
        echo "$s" | grep -qE '^[A-Za-z_][A-Za-z0-9_]*$' || continue
        echo "void $s(void) {}"
    done < "$MISSING"
    echo '#ifdef __cplusplus'
    echo '}'
    echo '#endif'
} > "$OUT"
echo "stubs($ARCH): $(grep -c '^void ' "$OUT")"
