#!/bin/bash
# 为 GTK4 桌面 UI 配置并构建 LibreOffice 的 Android 静态库（CI 与本地通用）。
#
# 需要的环境变量：
#   CORE     LO 源码树（构建目录 workdir/instdir 也在这里）
#   G        pixiewood 的 GTK4 安装树（含 lib/<abi>/pkgconfig）
#   ABI      arm64-v8a / x86_64
#   HOST     交叉编译三元组前缀：aarch64-linux-android / x86_64-linux-android
#   ANDROID_HOME / ANDROID_NDK_HOME / JAVA_HOME
# 可选：
#   API_LEVEL        默认 30
#   PARALLELISM      默认 nproc
#   ENABLE_CCACHE    非空时加 --enable-ccache
set -e
: "${CORE:?}" "${G:?}" "${ABI:?}" "${HOST:?}"
: "${ANDROID_HOME:?}" "${ANDROID_NDK_HOME:?}"
API_LEVEL=${API_LEVEL:-30}
PARALLELISM=${PARALLELISM:-$(nproc)}

export PKG_CONFIG_PATH=$G/lib/$ABI/pkgconfig
export PKG_CONFIG_LIBDIR=$PKG_CONFIG_PATH
cd "$CORE"

if [ -n "$SKIP_CONFIGURE" ]; then
    # 不动 autogen.input：它的 mtime 比 config_host.mk 新时，make 会强制重跑 configure。
    # 如果之前被改新了，这里把时间戳对齐回 config_host.mk。
    echo "SKIP_CONFIGURE: 复用已有的 config_host.mk"
    if [ -f autogen.input ] && [ autogen.input -nt config_host.mk ]; then
        touch -r config_host.mk autogen.input
    fi
else
    {
        cat <<EOF
--with-distro=LibreOfficeAndroid
--host=$HOST
--with-android-sdk=$ANDROID_HOME
--with-android-ndk=$ANDROID_NDK_HOME
--with-android-api-level=$API_LEVEL
--with-jdk-home=$JAVA_HOME
--enable-gtk4
--with-build-platform-configure-options=--without-system-libxml
EOF
        [ -n "$ENABLE_CCACHE" ] && echo "--enable-ccache"
    } > autogen.input
    cat autogen.input
    ./autogen.sh
fi

# 确保多语言构建配置（WITH_LANG / gettext 工具）已同步，configure 后也要补一次
I18N_ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
python3 "$I18N_ROOT/setup_i18n_config.py" "$CORE" ${VCLSPIKE_LANGS:-zh-CN zh-TW ja ko de fr es pt-BR ru it}

# 桌面 UI 需要的库：VCL/GTK4 插件、sfx/fwk 框架、UCB 文件 provider、静态组件表依赖
TARGETS="
    Library_configmgr
    Library_utl
    Library_vcl
    Library_svgio
    Library_sofficeapp
    Library_sfx
    Library_fwk
    Library_unoxml
    Library_unordf
    Library_fsstorage
    Library_ucbhelper
    Library_ucb1
    Library_ucpfile1
    Library_ucppkg1
    Library_ucphier1
    Library_ucpexpand1
    Library_cached1
    Library_srtrs1
    Library_chart2
    Library_chart2api
    Library_dba
    Library_dbtools
    Library_deploymentmisc
    Library_java_uno
    Library_localedata_en
    Library_localedata_es
    Library_localedata_euro
    Library_localedata_others
    StaticLibrary_zxing
    StaticLibrary_md4c
    Library_sw
    Library_swd
    Library_sw_writerfilter
    Library_msword
    Library_msfilter
    Library_textconversiondlgs
    Library_oox
    Library_package2
    Library_xstor
    Library_animcore
    Library_storagefd
    Library_textfd
    Library_filterconfig
    Library_for
    Library_forui
    Library_canvastools
    Library_canvasfactory
    Library_simplecanvas
    Library_vclcanvas
    Library_cppcanvas
    Library_icg
    Library_xsec_xmlsec
    Library_xmlsecurity
    Library_sc
    Library_scd
    Library_scfilt
    Library_scui
    Library_sd
    Library_sdd
    Library_sdui
    Library_slideshow
"

make -j"$PARALLELISM" cross-toolset
for t in $TARGETS; do
    echo "=== $t ==="
    make -j"$PARALLELISM" "$t"
done
echo "LO libs OK"
