# LibreOffice 桌面端 UI → Android 构建说明

把 LibreOffice 的**桌面应用本体**（`desktop::Desktop` + StartCenter/框架，而不是 LOK 的移动端 UI）
交叉编译到 Android，用 GTK4 的 Android 后端当 VCL 的窗口/绘制层，最终以普通 APK 运行。

当前状态：

- arm64 真机（OPPO PHZ110 / Android 16）已跑出 **LibreOffice StartCenter**；
- x86_64 目标正在搭建：GTK4 x86_64 已编译并安装到 pixiewood root，LO 侧 configure 尚未跑通。

---

## 0. 一键构建（推荐）

日常只需要一条命令。脚本是增量的：GTK 产物已存在就跳过，`config_host.mk` 的 host 匹配就跳过
`autogen.sh`，`make` 只编变更部分，只有 assemble（生成 assets、链接、Gradle 打包）每次都跑。

```bash
bash /home/huang/vclspike/build_all.sh              # arm64-v8a
bash /home/huang/vclspike/build_all.sh x86_64       # x86_64（默认用 ~/core-x64 源码树）
bash /home/huang/vclspike/build_all.sh --dry-run    # 只打印将要执行的步骤
bash /home/huang/vclspike/build_all.sh --force-gtk      # 强制重编 GTK4
bash /home/huang/vclspike/build_all.sh --force-configure # 强制重跑 configure
```

执行顺序：`GTK4（ci/build-gtk4.sh） → LO 静态库（ci/build-lo-libs.sh） → assemble.sh`。
产物：`android/app/build/outputs/apk/debug/app-debug-<abi>.apk`。
可覆盖的环境变量：`CORE`、`GTK_SRC`、`BUILDER`、`G`、`ANDROID_HOME`、`ANDROID_NDK_HOME`、
`JAVA_HOME`、`API_LEVEL`、`JOBS`。

---

## 1. 目录与依赖

| 用途 | 路径 |
| --- | --- |
| LO 源码（aarch64 在用，构建目录 `workdir/`、`instdir/` 都在这里） | `/home/huang/core` |
| LO 源码（x86_64，`core` 的硬链接副本） | `/home/huang/core-x64` |
| GTK4 Android 安装树（每个 ABI 一个子目录） | `/home/huang/gtk/.pixiewood/root/lib/<abi>` |
| pixiewood（GTK Android 构建工具） | `/home/huang/gtk-android-builder/pixiewood` |
| 宿主工程（`demo.cxx`、链接/打包脚本、Gradle 工程） | `/home/huang/vclspike` |
| Android NDK | `/home/huang/android-ndk-r28c` |
| Android SDK | `/home/huang/Android/sdk` |
| JDK | `/usr/lib/jvm/java-17-openjdk-amd64` |

`<abi>` 取 `arm64-v8a`（aarch64）或 `x86_64`。

build 侧还需要 `gcc-15`/`g++-15`（`CC_FOR_BUILD`/`CXX_FOR_BUILD`），以及 perl、meson、ninja、pkg-config。

---

## 2. 先编 GTK4（pixiewood）

GTK 的 Android 后端（`gdk/android`）负责 Activity 生命周期、surface、输入法和 present，
VCL 的 `vclplug_gtk4` 直接建在它上面，所以 GTK 必须先有目标 ABI 的产物。

### 2.1 manifest 选 ABI

`/home/huang/pixiewood-manifest.xml` 里的 `<architectures>` 决定编哪些 ABI：

```xml
<architectures>
        <arch>aarch64</arch>
        <arch>x86_64</arch>
</architectures>
```

（`aarch64` → `arm64-v8a`，`x86_64` → `x86_64`；删掉不需要的条目可以省一半时间。）

### 2.2 prepare

```bash
cd /home/huang/gtk
/home/huang/gtk-android-builder/pixiewood -C . prepare \
  -a /opt/android-studio \
  -s /home/huang/Android/sdk \
  -t /home/huang/android-ndk-r28c \
  --meson meson \
  /home/huang/pixiewood-manifest.xml
```

注意：pixiewood 用 `Getopt::Long` 的 `require_order`，**选项必须写在 manifest 位置参数之前**，
否则 `-s/--sdk` 会被忽略并报 `Android SDK directory not specified`。

prepare 会：生成 `.pixiewood/toolchain.cross`、给 glib 打 `hack` 补丁、写 `subprojects/*.wrap`，
并按 ABI 建 `.pixiewood/bin-<arch>` 的 meson 构建目录。

### 2.3 编译 + 安装

```bash
ninja -C /home/huang/gtk/.pixiewood/bin-x86_64        # 或 bin-aarch64

# 只装运行期文件（lib/*.so、share/*）：
meson install -C /home/huang/gtk/.pixiewood/bin-x86_64 \
      --destdir /home/huang/gtk/.pixiewood/root --tags runtime
# 还需要头文件和 pkg-config 给 LO configure 用，去掉 --tags 全量安装：
meson install -C /home/huang/gtk/.pixiewood/bin-x86_64 \
      --destdir /home/huang/gtk/.pixiewood/root
```

装完后应有：
`root/lib/<abi>/libgtk-4.so`、`root/lib/<abi>/pkgconfig/gtk4.pc`、`root/include/gtk-4.0/...`。

### 2.4 修 pkg-config 前缀

pixiewood 生成的 `.pc` 里 `prefix=/`，直接 `pkg-config` 会得到 `/include/...` 这种绝对路径。
把前缀改成安装树根（可重复执行）：

```bash
# arm64：/home/huang/fix_pc_prefix.sh
# x86_64：/home/huang/fix_pc_prefix_x64.sh
sed -i "s|^prefix=.*|prefix=/home/huang/gtk/.pixiewood/root/|" \
      /home/huang/gtk/.pixiewood/root/lib/<abi>/pkgconfig/*.pc
```

不要用 `PKG_CONFIG_SYSROOT_DIR` 代替——它会污染 LO 的 **BUILD 侧** configure，
导致找不到 build 机的 python 头文件。

---

## 3. 交叉编译 LibreOffice

### 3.1 x86_64 需要一棵独立源码树

LO 的 `workdir/`、`instdir/` 固定在源码树里，两个 ABI 不能共用。用硬链接复制（省磁盘、几秒钟）：

```bash
bash /home/huang/vclspike/setup_core_x64.sh
```

它会 `cp -al /home/huang/core /home/huang/core-x64`，再删掉副本里的
`workdir*/`、`instdir*/`、`config_host.mk`、`configure`、`Makefile` 等生成物。
**不要删 `config_host.mk.in`**：那是仓库里的模板（含 `@SRC_ROOT@`），删了 configure 会报
`cannot find input file: 'config_host.mk.in'`。

### 3.2 configure

```bash
# aarch64
bash /home/huang/lo_configure.sh
# x86_64
bash /home/huang/lo_configure_x64.sh
```

两者唯一的区别是 `autogen.input`（其余完全一致）：

```text
--with-distro=LibreOfficeAndroid
--host=aarch64-linux-android       # x86_64 用 x86_64-linux-android
--with-android-sdk=/home/huang/Android/sdk
--with-android-ndk=/home/huang/android-ndk-r28c
--with-android-api-level=30
--with-jdk-home=/usr/lib/jvm/java-17-openjdk-amd64
--enable-gtk4
--with-build-platform-configure-options=--without-system-libxml
CC_FOR_BUILD=gcc-15
CXX_FOR_BUILD=g++-15
```

并且 configure 时 `PKG_CONFIG_PATH`/`PKG_CONFIG_LIBDIR` 指向 `root/lib/<abi>/pkgconfig`
（脚本里已设置）。

### 3.3 编库

按 gbuild 目标编，单目标名是 `Library_<libname>`：

```bash
bash /home/huang/lo_build_target.sh     Library_vcl Library_sofficeapp ...
bash /home/huang/lo_build_target_x64.sh Library_vcl Library_sofficeapp ...
```

目前链路里**已被证明必需**的库（缺了就会在启动/建窗时报 undefined 或
`component context fails to supply service ...`）：

```
configmgr utl vcl sofficeapp sfx fwk svt svx(部分) unoxml unordf fsstorage
ucbhelper ucb1 ucpfile1 ucppkg1 ucphier1 ucpexpand1 cached1 srtrs1
chart2 chart2api dba dbtools deploymentmisc java_uno
localedata_en localedata_es localedata_euro localedata_others
StaticLibrary_zxing
```

缺服务/缺符号的处理方式：看日志里的 `undefined hidden symbol` 或
`component context fails to supply service com.sun.source.*` → 用
`grep -rn <service> <module>/` 或 `.component` 文件定位模块 →
`ls <module>/Library_*.mk` 找目标名 → 编它 → 重新 assemble。

---

## 4. 组装 `.so` 与 APK

```bash
# arm64
ARCH=arm64-v8a bash /home/huang/vclspike/assemble.sh
# x86_64（默认 CORE=/home/huang/core-x64）
ARCH=x86_64    bash /home/huang/vclspike/assemble.sh
```

`assemble.sh` 依次做六件事：

1. 把 `$CORE/workdir/XcdTarget/main.xcd` 拷进 assets，并用 `inject_locales.py`
   往 **data 段**（`oor:component-data` 下的 `Office` 节点）注入 `en-US`——
   `--with-lang` 为空时没有 langpack xcd，`InstalledLocales` 为空会让
   `desktop::langselect::prepareLocale()` 以 `BE_LANGUAGE_MISSING` 中止。
   注入位置错了会报 `bad member <node>`。
2. `gen_uiconfig.sh`：按 LO 安装布局把各模块 `uiconfig/*.ui` 摊成 `share/config/soffice.cfg/...`，
   再生成 `share/config.list`（`AAssetDir` 不枚举子目录，运行期按清单逐条解压）。
3. 生成 `types.rdb`：把 `udkapi/com` 与 `offapi/com` 两棵 idl 树用符号链接拼到一起，
   再 `unoidl-write` 一次生成。只用 `unoidl-write udkapi.rdb offapi.rdb out.rdb`
   会只保留最后一个 registry 的内容。
4. `merge_rdb.py`：把 `$CORE/workdir/ComponentTarget/**/*.component` 合并进 ure 的
   `services.rdb`（会检查组件对应的 `lib*.a` 是否真在 `instdir/program` 里存在）。
5. `gen_maps.py`：扫描 `instdir/program/lib*.a` 的符号，生成静态组件表 `component_maps.cxx`
   （`lo_get_factory_map` / `lo_get_constructor_map` 的实现来源）。
6. `link.sh`（clang++ 交叉链接）→ `find_missing_syms.sh` + `gen_stubs.sh` 打桩 → 再 `link.sh`
   → 拷 `so` 到 `android/app/src/main/jniLibs/<abi>/` → `build_apk.sh`。

三个脚本都用 `ARCH` 环境变量区分 ABI，产物按 ABI 分开：

| 脚本 | 产物 |
| --- | --- |
| `link.sh` | `build-<abi>/libvclspike.so` |
| `find_missing_syms.sh` | `/tmp/missing-<abi>.txt` |
| `gen_stubs.sh` | `stubs-<abi>.c` |

Gradle 侧通过 `VCLSPIKE_ABI`（默认 `arm64-v8a`）决定 `abiFilters` 和打进 APK 的 jniLibs：

```kotlin
val targetAbi = System.getenv("VCLSPIKE_ABI") ?: "arm64-v8a"
ndk { abiFilters += targetAbi }
```

输出：`/home/huang/vclspike/android/app/build/outputs/apk/debug/app-debug.apk`。

> 注意：`assemble.sh` 里的 `link.sh` 失败只打日志不中断（先无桩链接是为了收集缺失符号），
> 所以**判断是否真的编成功**要看 `grep ' error: '` 或核对 `.so` 时间戳，
> `rebuild.sh` 就是干这个的。

---

## 5. 上机运行

```bash
ADB=%ANDROID_SDK%/platform-tools/adb.exe
adb install -r android/app/build/outputs/apk/debug/app-debug.apk
adb logcat -c
adb shell am force-stop org.gtk.vclspike
adb shell am start -n org.gtk.vclspike/org.gtk.android.ToplevelActivity
adb logcat -s "VclSpike:*" "GTK Runtime:*"
```

- 场景开关：默认进入 LibreOffice 桌面模式（StartCenter / 打开文档）；设置 `adb shell setprop debug.vclspike.scene demo` 才回退早期 demo 窗口。
- 打开文档：StartCenter 的 Open File 走系统文档选择器（GTK `GtkFileChooserNative`），选中的
  `content://` 文档会先由 GIO 拷到 `cache/open/` 再交给 Writer/Calc/Impress；也支持文件管理器“打开方式”/VIEW intent：
  `adb shell am start -a android.intent.action.VIEW -t application/vnd.openxmlformats-officedocument.wordprocessingml.document -d content://...`。
  已编入 Writer（ODT/DOCX/DOC/RTF/TXT）、Calc（ODS/XLSX/XLS/CSV）、Impress/Draw（ODP/ODG/PPTX/PPT）。
- 多窗口：GTK Android 后端是“一个 GdkToplevel 对应一个 ToplevelActivity”，`ToplevelActivity` 必须保持默认
  `launchMode="standard"`（不要设 `singleTask`），否则从 StartCenter 新开的 Writer/Calc/Impress 窗口会被路由成
  原 Activity 的 `onNewIntent`，新窗口永远拿不到 Activity、界面看起来“没反应”；已隐藏/销毁窗口的迟到绑定会直接
  `finish()`，避免留下空白 Activity。
- `assets/share/glib-2.0/schemas/gschemas.compiled` 必须存在：GTK 控件 realize 时读 GSettings，
  缺了会 `No GSettings schemas are installed on the system` 直接 abort。
  改了 assets 后要 `adb shell pm clear org.gtk.vclspike`（`SystemFilesystem` 只在指纹变化时重铺）。

---

## 6. 关键运行时适配（都带注释，改前先读）

| 位置 | 作用 |
| --- | --- |
| `vcl/unx/gtk3/fpicker/SalGtkFilePicker.cxx` | ANDROID 下 `execute()` 改用 `GtkFileChooserNative`（系统文档选择器），并把返回的 `content://` GFile 用 GIO 拷进 `VCLSPIKE_CACHE_DIR/open/` 后以 `file://` URL 返回给 LO |
| `vclspike/demo.cxx` | 宿主 `main()`：`libreofficekit_set_javavm`（sal 线程要用）、解压 rdb/xcd/ui 到 cache、写 `unorc`+`etc/bootstraprc`、`UNO_TYPES`/`UNO_SERVICES`、`defaultBootstrap_InitialComponentContext`、进 `Desktop::Main()` 前**先泵 GTK 主循环**直到 Activity 注册并触发 `activate`；`G_APPLICATION_HANDLES_OPEN` 时把 VIEW intent 文档暂存后塞进 `osl_setCommandArgs`（运行中则用 UNO `loadComponentFromURL`） |
| `cppuhelper/source/paths.cxx` | `getUnoIniUri()` 的 ANDROID 分支支持 `LIBO_UNO_INI` 覆盖写死的 `file:///assets/program/unorc` |
| `desktop/source/app/appinit.cxx` | `InitApplicationServiceManager()` 用 `LIBO_UNO_INI`；`configureUcb()` 包 try/catch 打 logcat |
| `desktop/source/app/app.cxx` | `LOS_LOG` 打点（Main/userinstall/Desktop::create 等），`HandleBootstrapErrors` 打错误码 |
| `vcl/unx/gtk3/gtkframe.cxx` | `window_resize()` 的 ANDROID clamp：把窗口 size request 夹进 surface 范围（桌面 UI 默认 625×430 > 手机逻辑宽度）；`GetWorkArea()` 没有 monitor 时退化用窗口区域 |
| `unotools/source/i18n/localedatawrapper.cxx` | `getAllCalendars()` 空序列保护 |
| `framework/source/accelerators/presethandler.cxx` | 共享 UI 存储失败时打 logcat（定位 `STR_CORRUPT_UICFG_SHARE`） |
| `comphelper/source/misc/configuration.cxx` | `ReadWriteAccess::create` 失败打 logcat |

调用链（`demo.cxx` 的 `main()`）：

```text
initLOAndroid()                     JNI 拿 files/cache/assets/apk；解压 rdb/xcd/config；
                                    libreofficekit_set_javavm(vm)；libreofficekit_initialize()
rtl::Bootstrap::set(BRAND_BASE_DIR, UserInstallation)
initUno()                           写 unorc + etc/bootstraprc；bootstrap 出组件上下文
new desktop::Desktop(); InitVCL()
gtk_application_new/register/set_default + 泵主循环（等 ToplevelActivity 的 activate）
pDesktop->Main()                    Desktop::Main → Application::Execute → StartCenter
```

---

## 7. CI（GitHub Actions）

`.github/workflows/android-desktop-ui.yml`（在 LO 的 fork 仓库里）手动触发，单 ABI 跑一次，
流程就是本 README 的 2→4 步：

1. checkout LO fork + `libreoffice-vclspike`（宿主工程）；
2. clone GTK 源码（`SlugAir928437/gtk4android`，pin `GTK4_COMMIT`）与
   `sp1ritCS/gtk-android-builder`（pin `BUILDER_COMMIT`）；
3. `ci/build-gtk4.sh`：pixiewood prepare → ninja → meson install → 修 `.pc` 前缀；
4. `ci/build-lo-libs.sh`：写 `autogen.input`（`--enable-gtk4`）→ `autogen.sh` →
   `make cross-toolset` → 逐个 `make Library_*`；
5. `assemble.sh`（`ARCH`/`CORE`/`G`/`NDK` 由 workflow 注入）→ 上传 APK artifact。

两个脚本都用环境变量取路径，本地也能直接跑：

```bash
GTK_SRC=~/gtk BUILDER=~/gtk-android-builder ARCH=aarch64 ABI=arm64-v8a \
ANDROID_HOME=~/Android/sdk ANDROID_NDK_HOME=~/android-ndk-r28c \
  bash ci/build-gtk4.sh

CORE=~/core G=~/gtk/.pixiewood/root ABI=x86_64 HOST=x86_64-linux-android \
ANDROID_HOME=~/Android/sdk ANDROID_NDK_HOME=~/android-ndk-r28c JAVA_HOME=/usr/lib/jvm/java-17-openjdk-amd64 \
  bash ci/build-lo-libs.sh
```

注意：`assemble.sh`/`link.sh`/`find_missing_syms.sh`/`gen_stubs.sh`/`gen_maps.py`/
`gen_uiconfig.sh`/`build_apk.sh` 都已改成「脚本自身目录 + `CORE`/`G`/`NDK` 环境变量」，
不再写死 `/home/huang/...`，CI 与本地共用同一套脚本。

## 8. 已知问题 / 下一步

1. **x86_64 LO 还没配好**：`core-x64` 的 configure 上次因误删 `config_host.mk.in` 失败，
   文件已恢复，重跑 `bash /home/huang/vclspike/x64_configure.sh` 即可继续。
2. **MuMu 模拟器不能用**：x86_64 + houdini 翻译层下，`libgtk-4.so` 在
   `gdk_android_get_env()`（`__thread JNIEnv*`）就 SIGSEGV，发生在进 `main()` 之前。
   要么用 x86_64 原生构建（本 README 的路线），要么用 arm64 真机。
3. **窄屏布局**：StartCenter 是桌面尺寸（默认 625×430），手机逻辑宽度只有 360，
   `window_resize` 的 clamp 已加但还没上机验证；进一步可能需要给窄屏做侧栏折叠/滚动。
4. 诊断日志（`LODESKTOP`、`bt#`、类型探测、`LO_LEAN_EXCEPTION`）等链路稳定后应清理。
