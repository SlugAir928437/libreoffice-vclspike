#!/bin/bash
# 同步桌面 UI 所需的图标主题与品牌资源到 Android assets（幂等、可增量）。
set -euo pipefail
ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
CORE=${CORE:-/home/huang/core}
ASSETS=${ASSETS:-$ROOT/android/app/src/main/assets}

echo "[ui] building icon theme archive"
make -C "$CORE" -j"$(nproc)" CustomTarget_postprocess/images >/tmp/vclspike_images_build.log 2>&1 \
    || { tail -30 /tmp/vclspike_images_build.log; exit 1; }

mkdir -p "$ASSETS/share/config" "$ASSETS/share/registry" "$ASSETS/program/shell"

# Colibre 图标主题（StartCenter/工具栏/菜单图标）
cp -f "$CORE/workdir/CustomTarget/postprocess/images/images_colibre.zip" "$ASSETS/share/config/"

# StartCenter 品牌图、欢迎页插图与捐赠图标：$BRAND_BASE_DIR/program/shell
for f in logo-sc.svg logo-sc_inverted.svg about.svg donate1.png donate2.png; do
    cp -f "$CORE/icon-themes/colibre/brand/shell/$f" "$ASSETS/program/shell/"
done

# 模块配置：缺少 writer.xcd 时 SvtModuleOptions 认为 Writer 未安装，StartCenter 中 Writer 置灰
for x in base calc writer cjk ctl ctlseqcheck draw graphicfilter impress lingucomponent main math xsltfilter pdfimport ogltrans; do
    [ -f "$CORE/workdir/XcdTarget/$x.xcd" ] && cp -f "$CORE/workdir/XcdTarget/$x.xcd" "$ASSETS/share/registry/"
done

(cd "$ASSETS" && find share/config -type f | sort) > "$ASSETS/share/config.list"
(cd "$ASSETS" && find program/shell -type f | sort) > "$ASSETS/program/shell.list"
echo "[ui] config.list=$(wc -l < "$ASSETS/share/config.list"), shell.list=$(wc -l < "$ASSETS/program/shell.list")"
