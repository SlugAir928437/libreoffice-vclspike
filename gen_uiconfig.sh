#!/bin/bash
# 按 LibreOffice 安装布局把各模块的 uiconfig 树铺到 assets：
#   <mod>/uiconfig/{ui,menubar,toolbar,statusbar,popupmenu}/...  ->  soffice.cfg/<cfg>/...
#   <mod>/uiconfig/<child>/...                                   ->  soffice.cfg/modules/<child>/...
set -e
ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
CORE=${CORE:-/home/huang/core}
OUT=$ROOT/android/app/src/main/assets/share/config/soffice.cfg
rm -rf "$OUT"
mkdir -p "$OUT"

# 单 cfg 名模块：<mod>/uiconfig 下直接是 ui/ 等子目录
declare -A SINGLE=(
    [cui]=cui
    [dbaccess]=dbaccess
    [desktop]=desktop
    [editeng]=editeng
    [filter]=filter
    [formula]=formula
    [fpicker]=fps
    [sfx2]=sfx
    [svtools]=svt
    [svx]=svx
    [uui]=uui
    [vcl]=vcl
    [writerperfect]=writerperfect
    [xmlsecurity]=xmlsec
)
# 多 cfg 名模块：<mod>/uiconfig/<child> 对应 modules/<child>
MULTI="basctl chart2 extensions reportdesign sc sd starmath sw"

for mod in "${!SINGLE[@]}"; do
    src="$CORE/$mod/uiconfig"
    [ -d "$src" ] || continue
    mkdir -p "$OUT/${SINGLE[$mod]}"
    cp -r "$src"/. "$OUT/${SINGLE[$mod]}/"
done

for mod in $MULTI; do
    src="$CORE/$mod/uiconfig"
    [ -d "$src" ] || continue
    for child in "$src"/*; do
        [ -d "$child" ] || continue
        name="$(basename "$child")"
        mkdir -p "$OUT/modules/$name"
        cp -r "$child"/. "$OUT/modules/$name/"
    done
done

echo "uiconfig: $(find "$OUT" -type f | wc -l) 个文件，$(du -sh "$OUT" | cut -f1)"
