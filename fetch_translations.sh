#!/bin/bash
# 从 LibreOffice translations 仓库按需拉取界面翻译源码到 $CORE/translations/source/<lang>。
# 首次需要网络；已缓存过则完全离线可用。
set -euo pipefail
ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
CORE=${CORE:-/home/huang/core}
LANGS=${VCLSPIKE_LANGS:-zh-CN zh-TW ja ko de fr es pt-BR ru it}
CACHE=${TRANSLATIONS_CACHE:-/home/huang/lo_translations}
REPO=${TRANSLATIONS_REPO:-https://github.com/LibreOffice/translations.git}
COMMIT=${TRANSLATIONS_COMMIT:-4d0093b10f1d5f55560222eb3bce5c38842f1711}

need=0
for lang in $LANGS; do
    [ -d "$CORE/translations/source/$lang" ] || need=1
done
[ "$need" = 1 ] || exit 0

if [ ! -d "$CACHE/.git" ]; then
    mkdir -p "$CACHE"
    cd "$CACHE"
    git init -q
    git remote add origin "$REPO" 2>/dev/null || true
    git fetch --depth 1 --filter=blob:none "$REPO" "$COMMIT"
fi
cd "$CACHE"
paths=""
for lang in $LANGS; do
    paths="$paths source/$lang"
done
# shellcheck disable=SC2086
git sparse-checkout set $paths
git checkout -q FETCH_HEAD

mkdir -p "$CORE/translations/source"
for lang in $LANGS; do
    dst="$CORE/translations/source/$lang"
    if [ ! -d "$dst" ]; then
        cp -a "$CACHE/source/$lang" "$dst"
        rm -rf "$dst/helpcontent2"
    fi
done
echo "translations ready: $LANGS"
