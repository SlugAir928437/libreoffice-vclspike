#!/bin/bash
# 将编译好的多语言资源同步到 Android assets，并更新解压清单。
# 由 assemble.sh 与 rebuild_and_pack.sh 调用。
set -euo pipefail
ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
CORE=${CORE:-/home/huang/core}
LANGS=${VCLSPIKE_LANGS:-zh-CN zh-TW ja ko de fr es pt-BR ru it}
ASSETS=${ASSETS:-$ROOT/android/app/src/main/assets}

CORE="$CORE" LANGS="$LANGS" bash "$ROOT/build_i18n.sh"

mkdir -p "$ASSETS/share/registry/res" "$ASSETS/program/resource"
rm -rf "$ASSETS/program/resource"
mkdir -p "$ASSETS/program/resource"
for lang in en-US $LANGS; do
    if [ "$lang" != "en-US" ]; then
        loc=$("$CORE/solenv/bin/localestr" "$lang")
        mkdir -p "$ASSETS/program/resource/$loc"
        cp -a "$CORE/instdir/program/resource/$loc/." "$ASSETS/program/resource/$loc/"
    fi
    cp -f "$CORE/workdir/XcdTarget/registry_${lang}.xcd" "$ASSETS/share/registry/res/"
    cp -f "$CORE/workdir/XcdTarget/fcfg_langpack_${lang}.xcd" "$ASSETS/share/registry/res/"
    cp -f "$CORE/workdir/XcdTarget/Langpack-${lang}.xcd" "$ASSETS/share/registry/"
done
(cd "$ASSETS" && find program/resource -type f | sort) > "$ASSETS/program/resource.list"

# 确保 main.xcd 存在并注入所有已安装语言（en-US 为基础语言）
mkdir -p "$ASSETS/share/registry"
cp -f "$CORE/workdir/XcdTarget/main.xcd" "$ASSETS/share/registry/main.xcd"
python3 "$ROOT/inject_locales.py" "$ASSETS/share/registry/main.xcd" en-US $LANGS

# registry 清单会被运行时按条解压，必须包含新加入的本地化 xcd
(cd "$ASSETS" && find share/registry -type f | sort) > "$ASSETS/share/registry.list"
echo "i18n assets staged: $(wc -l < "$ASSETS/program/resource.list") resource files, langs=$LANGS"
