#!/bin/bash
# 构建界面翻译：gettext .mo 消息目录 + 本地化 registry/fcfg_langpack xcd。
# 用法: CORE=/home/huang/core bash build_i18n.sh
set -euo pipefail
ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
CORE=${CORE:-/home/huang/core}
LANGS=${VCLSPIKE_LANGS:-zh-CN zh-TW ja ko de fr es pt-BR ru it}
JOBS=${JOBS:-$(nproc)}

missing=0
for lang in $LANGS; do
    if [ ! -d "$CORE/translations/source/$lang" ]; then
        echo "missing translation source: $CORE/translations/source/$lang" >&2
        missing=1
    fi
done
if [ "$missing" = 1 ]; then
    CORE="$CORE" VCLSPIKE_LANGS="$LANGS" bash "$ROOT/fetch_translations.sh"
fi

python3 "$ROOT/setup_i18n_config.py" "$CORE" $LANGS
cd "$CORE"
make -j"$JOBS" AllLangMoTarget

targets=()
for lang in $LANGS; do
    targets+=(
        "$CORE/workdir/XcdTarget/registry_${lang}.xcd"
        "$CORE/workdir/XcdTarget/fcfg_langpack_${lang}.xcd"
        "$CORE/workdir/XcdTarget/Langpack-${lang}.xcd"
    )
done
make -f Makefile.gbuild -j"$JOBS" "${targets[@]}"

for lang in $LANGS; do
    loc=$("$CORE/solenv/bin/localestr" "$lang")
    test -d "$CORE/instdir/program/resource/$loc" || { echo "missing resource dir for $lang"; exit 1; }
    test -f "$CORE/workdir/XcdTarget/registry_${lang}.xcd" || { echo "missing registry_${lang}.xcd"; exit 1; }
    test -f "$CORE/workdir/XcdTarget/fcfg_langpack_${lang}.xcd" || { echo "missing fcfg_langpack_${lang}.xcd"; exit 1; }
done
echo "i18n build OK: $LANGS"
