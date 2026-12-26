/* VCL + GTK4 on Android spike.
 *
 * GTK's Android runtime dlopen()s this library and calls main() on its GTK
 * thread (see gdk/android/gdkandroidruntime.c). We boot VCL there, which with
 * the gtk4 VCL plugin picks Gtk4SalInstance/create_SalInstance from
 * libvclplug_gtk4lo.a, then show a plain VCL window.
 *
 * The LO-side bootstrap (asset manager / data dir / fontconfig / assets tree)
 * uses the same entry point the real LO Android app uses:
 * libreofficekit_initialize() from sal/android/libreofficekit-jni.c.
 */
#include <sal/config.h>

#include <android/log.h>
#include <dlfcn.h>
#include <jni.h>

#include <algorithm>
#include <cctype>
#include <cstdio>
#include <cstring>
#include <cstdlib>
#include <string>
#include <vector>
#include <utility>

#include <osl/process.h>
#include <rtl/string.hxx>
#include <rtl/bootstrap.hxx>

#include <sys/stat.h>
#include <sys/system_properties.h>

#include <vcl/svapp.hxx>
#include <vcl/window.hxx>
#include <vcl/wrkwin.hxx>
#include <vcl/toolkit/button.hxx>
#include <vcl/toolkit/fixed.hxx>
#include <vcl/outdev.hxx>
#include <tools/link.hxx>

#include <gtk/gtk.h>
#include <gio/gio.h>
#include <cairo.h>
#include <cairo-ft.h>
#include <fontconfig/fontconfig.h>

#include <android/asset_manager.h>
#include <android/asset_manager_jni.h>

#include <comphelper/processfactory.hxx>
#include <comphelper/lok.hxx>
#include <i18nlangtag/languagetag.hxx>
#include <comphelper/configuration.hxx>
#include <officecfg/Office/Common.hxx>
#include <officecfg/Setup.hxx>
#include <cppuhelper/bootstrap.hxx>
#include <com/sun/star/uno/XComponentContext.hpp>
#include <com/sun/star/lang/XMultiServiceFactory.hpp>
#include <com/sun/star/frame/Desktop.hpp>
#include <com/sun/star/frame/XDesktop2.hpp>
#include <com/sun/star/frame/XComponentLoader.hpp>
#include <com/sun/star/beans/PropertyValue.hpp>
#include <typelib/typedescription.h>

/* LibreOffice 桌面应用主体（desktop::Desktop::Main） */
#include <app.hxx>

#define LOG(...) __android_log_print(ANDROID_LOG_INFO, "VclSpike", __VA_ARGS__)

extern "C" jboolean libreofficekit_initialize(JNIEnv* env, jstring dataDir, jstring cacheDir,
                                              jstring apkFile, jobject assetManager);
/* sal/android/lo-bootstrap.c：每个 sal 线程启动时都会 lo_get_javavm() 并解引用，
 * 必须把 JavaVM 交进去，否则线程一启动就段错误 */
extern "C" void libreofficekit_set_javavm(JavaVM* pVm);

namespace
{
/* UNO 运行时数据的落地路径（assets 不能直接被 cppuhelper 当文件读） */
std::string g_aTypesRdb;
std::string g_aServicesRdb;
/* 生成的 uno ini（unorc）的 file:// URL，desktop::Desktop 也用它做 bootstrap */
std::string g_aUnorcUrl;
/* 应用私有 files 目录，用作 LibreOffice 用户配置根 */
std::string g_aDataDir;
/* 应用私有 cache 目录：把 Android content:// 文档暂存成真实文件用 */
std::string g_aCacheDir;
/* 启动时由 VIEW intent 带来的文档（file:// URL）；Desktop::Main 前转成命令行参数 */
std::string g_aPendingDoc;
/* 应用内“选择打开方式”选中的模块（writer / calc / impress，空=自动识别） */
std::string g_aPendingOpenMode;
/* ??? BCP47 UI ?????? LOK ???????? */
std::string g_aUiLocale;
/* 已经进入 Desktop::Main：此后再收到 open 信号就直接用 UNO 加载 */
bool g_bDesktopActive = false;
/* ToplevelActivity 完成登记并触发 GApplication::activate 后置真 */
bool g_bActivityReady = false;


/* ---- 多语言支持：从 Android 当前应用 Locale 推导 LibreOffice UI 语言 ---- */
std::string normalizeUiLocale(std::string aTag)
{
    for (char& c : aTag)
    {
        if (c == '_')
            c = '-';
        c = char(std::tolower(static_cast<unsigned char>(c)));
    }
    if (aTag.rfind("zh", 0) == 0)
    {
        if (aTag.find("-tw") != std::string::npos || aTag.find("-hk") != std::string::npos
            || aTag.find("-mo") != std::string::npos || aTag.find("hant") != std::string::npos)
            return "zh-TW";
        return "zh-CN";
    }
    if (aTag.rfind("en", 0) == 0)
        return "en-US";
    for (const char* pCode : { "ja", "ko", "de", "fr", "es", "it", "ru" })
    {
        const size_t nLen = strlen(pCode);
        if (aTag == pCode || (aTag.rfind(pCode, 0) == 0 && aTag.size() > nLen && aTag[nLen] == '-'))
            return pCode;
    }
    if (aTag == "pt" || aTag.rfind("pt-", 0) == 0)
        return aTag == "pt-br" ? "pt-BR" : "pt";
    if (!aTag.empty())
        return aTag;
    return "en-US";
}

std::string queryAndroidLocaleTag(JNIEnv* pEnv, jobject aApp)
{
    if (!pEnv)
        return {};
    if (pEnv->ExceptionCheck())
        pEnv->ExceptionClear();

    jobject aLocale = nullptr;
    if (aApp)
    {
        jclass aContext = pEnv->FindClass("android/content/Context");
        jmethodID aGetResources = aContext ? pEnv->GetMethodID(
            aContext, "getResources", "()Landroid/content/res/Resources;") : nullptr;
        jobject aResources = aGetResources ? pEnv->CallObjectMethod(aApp, aGetResources) : nullptr;
        if (!pEnv->ExceptionCheck() && aResources)
        {
            jclass aResCls = pEnv->FindClass("android/content/res/Resources");
            jmethodID aGetConfig = aResCls ? pEnv->GetMethodID(
                aResCls, "getConfiguration", "()Landroid/content/res/Configuration;") : nullptr;
            jobject aConfig = aGetConfig ? pEnv->CallObjectMethod(aResources, aGetConfig) : nullptr;
            if (!pEnv->ExceptionCheck() && aConfig)
            {
                jclass aCfgCls = pEnv->FindClass("android/content/res/Configuration");
                jmethodID aGetLocales = aCfgCls ? pEnv->GetMethodID(
                    aCfgCls, "getLocales", "()Landroid/os/LocaleList;") : nullptr;
                jobject aList = aGetLocales ? pEnv->CallObjectMethod(aConfig, aGetLocales) : nullptr;
                if (!pEnv->ExceptionCheck() && aList)
                {
                    jclass aListCls = pEnv->FindClass("android/os/LocaleList");
                    jmethodID aGet = aListCls ? pEnv->GetMethodID(aListCls, "get", "(I)Ljava/util/Locale;") : nullptr;
                    if (aGet)
                        aLocale = pEnv->CallObjectMethod(aList, aGet, 0);
                    if (pEnv->ExceptionCheck())
                    {
                        pEnv->ExceptionClear();
                        aLocale = nullptr;
                    }
                }
            }
        }
        if (pEnv->ExceptionCheck())
            pEnv->ExceptionClear();
    }
    if (!aLocale)
    {
        jclass aLocaleCls = pEnv->FindClass("java/util/Locale");
        jmethodID aGetDefault = aLocaleCls ? pEnv->GetStaticMethodID(
            aLocaleCls, "getDefault", "()Ljava/util/Locale;") : nullptr;
        if (aGetDefault)
            aLocale = pEnv->CallStaticObjectMethod(aLocaleCls, aGetDefault);
        if (pEnv->ExceptionCheck())
        {
            pEnv->ExceptionClear();
            aLocale = nullptr;
        }
    }
    std::string aResult;
    if (aLocale)
    {
        jclass aLocaleCls = pEnv->FindClass("java/util/Locale");
        jmethodID aToTag = aLocaleCls ? pEnv->GetMethodID(
            aLocaleCls, "toLanguageTag", "()Ljava/lang/String;") : nullptr;
        jstring aJTag = aToTag ? reinterpret_cast<jstring>(pEnv->CallObjectMethod(aLocale, aToTag)) : nullptr;
        if (!pEnv->ExceptionCheck() && aJTag)
        {
            const char* pUtf = pEnv->GetStringUTFChars(aJTag, nullptr);
            if (pUtf)
            {
                aResult = pUtf;
                pEnv->ReleaseStringUTFChars(aJTag, pUtf);
            }
        }
        if (pEnv->ExceptionCheck())
            pEnv->ExceptionClear();
    }
    return aResult;
}

void applyUiLocaleFromAndroid(JNIEnv* pEnv, jobject aApp)
{
    std::string aTag = queryAndroidLocaleTag(pEnv, aApp);
    /* 调试/测试覆盖：adb shell setprop debug.vclspike.lang ja */
    char aProp[PROP_VALUE_MAX] = {};
    if (__system_property_get("debug.vclspike.lang", aProp) > 0 && aProp[0])
        aTag = aProp;

    const std::string aLocale = normalizeUiLocale(aTag);
    g_aUiLocale = aLocale;
    std::string aPosix = aLocale;
    for (char& c : aPosix)
        if (c == '-')
            c = '_';
    aPosix += ".UTF-8";

    /* LocaleBackend 优先读取 LC_ALL；清掉它，避免继承到 C locale。
     * 只设置 LANG/LC_MESSAGES，避免影响 LC_NUMERIC 等文档格式行为。 */
    unsetenv("LC_ALL");
    setenv("LANG", aPosix.c_str(), 1);
    setenv("LC_MESSAGES", aPosix.c_str(), 1);
    LOG("ui locale: android=%s -> %s (LANG=%s)", aTag.c_str(), aLocale.c_str(), aPosix.c_str());
}

/* Android 设备的 fontconfig 配置不像桌面发行版那样把 sans-serif 映射到
 * 明确的字体；默认语言为英文时 FcFontMatch("sans-serif") 可能落到扫描到的
 * 首个字体（小米设备上是 MiClock Tibetan Thin，空格宽度为 0，界面文字挤在一起）。
 * 在 VCL/GTK 初始化字体前注入强绑定规则，把常见无衬线 UI 字体名映射到系统
 * 自带的 MiSans VF（含完整拉丁与中日韩字形）。 */
void configureAndroidFontConfig()
{
    static const char aFontconfigRules[] =
        "  <dir>/system/fonts</dir>\n"
        "  <dir>/product/fonts</dir>\n"
        "  <match target=\"pattern\">\n"
        "    <test qual=\"any\" name=\"family\"><string>sans-serif</string></test>\n"
        "    <edit name=\"family\" mode=\"assign_replace\" binding=\"strong\"><string>MiSans VF</string></edit>\n"
        "  </match>\n"
        "  <match target=\"pattern\">\n"
        "    <test qual=\"any\" name=\"family\"><string>sans</string></test>\n"
        "    <edit name=\"family\" mode=\"assign_replace\" binding=\"strong\"><string>MiSans VF</string></edit>\n"
        "  </match>\n"
        "  <match target=\"pattern\">\n"
        "    <test qual=\"any\" name=\"family\"><string>system-ui</string></test>\n"
        "    <edit name=\"family\" mode=\"assign_replace\" binding=\"strong\"><string>MiSans VF</string></edit>\n"
        "  </match>\n"
        "  <match target=\"pattern\">\n"
        "    <test qual=\"any\" name=\"family\"><string>Liberation Sans</string></test>\n"
        "    <edit name=\"family\" mode=\"assign_replace\" binding=\"strong\"><string>MiSans VF</string></edit>\n"
        "  </match>\n"
        "  <match target=\"pattern\">\n"
        "    <test qual=\"any\" name=\"family\"><string>SansSerif</string></test>\n"
        "    <edit name=\"family\" mode=\"assign_replace\" binding=\"strong\"><string>MiSans VF</string></edit>\n"
        "  </match>\n"
        "  <match target=\"pattern\">\n"
        "    <test qual=\"any\" name=\"family\"><string>Arial</string></test>\n"
        "    <edit name=\"family\" mode=\"assign_replace\" binding=\"strong\"><string>MiSans VF</string></edit>\n"
        "  </match>\n"
        "  <match target=\"pattern\">\n"
        "    <test qual=\"any\" name=\"family\"><string>Helvetica</string></test>\n"
        "    <edit name=\"family\" mode=\"assign_replace\" binding=\"strong\"><string>MiSans VF</string></edit>\n"
        "  </match>\n"
        "  <match target=\"pattern\">\n"
        "    <test qual=\"any\" name=\"family\"><string>Roboto</string></test>\n"
        "    <edit name=\"family\" mode=\"assign_replace\" binding=\"strong\"><string>MiSans VF</string></edit>\n"
        "  </match>\n"
        "  <match target=\"pattern\">\n"
        "    <test qual=\"any\" name=\"family\"><string>Noto Sans</string></test>\n"
        "    <edit name=\"family\" mode=\"assign_replace\" binding=\"strong\"><string>MiSans VF</string></edit>\n"
        "  </match>\n"
        "  <match target=\"pattern\">\n"
        "    <test qual=\"any\" name=\"family\"><string>Droid Sans</string></test>\n"
        "    <edit name=\"family\" mode=\"assign_replace\" binding=\"strong\"><string>MiSans VF</string></edit>\n"
        "  </match>\n"
        "  <match target=\"pattern\">\n"
        "    <test qual=\"any\" name=\"family\"><string>DejaVu Sans</string></test>\n"
        "    <edit name=\"family\" mode=\"assign_replace\" binding=\"strong\"><string>MiSans VF</string></edit>\n"
        "  </match>\n"
        "  <match target=\"pattern\">\n"
        "    <test qual=\"any\" name=\"family\"><string>Segoe UI</string></test>\n"
        "    <edit name=\"family\" mode=\"assign_replace\" binding=\"strong\"><string>MiSans VF</string></edit>\n"
        "  </match>\n"
        "  <match target=\"pattern\">\n"
        "    <test qual=\"any\" name=\"family\"><string>Cantarell</string></test>\n"
        "    <edit name=\"family\" mode=\"assign_replace\" binding=\"strong\"><string>MiSans VF</string></edit>\n"
        "  </match>\n";
    std::string aCachePath = g_aCacheDir.empty() ? std::string("/tmp") : g_aCacheDir;
    aCachePath += "/fontconfig";
    mkdir(aCachePath.c_str(), 0700);
    std::string aXml = "<?xml version=\"1.0\"?>\n"
        "<!DOCTYPE fontconfig SYSTEM \"urn:fontconfig:fonts.dtd\">\n"
        "<fontconfig>\n"
        "  <cachedir>" + aCachePath + "</cachedir>\n";
    aXml += aFontconfigRules;
    aXml += "</fontconfig>\n";
    FcConfig* pConfig = FcConfigCreate();
    FcBool bOk = pConfig
        ? FcConfigParseAndLoadFromMemory(pConfig, reinterpret_cast<const FcChar8*>(aXml.c_str()), FcTrue)
        : FcFalse;
    if (pConfig)
    {
        if (bOk)
            bOk = FcConfigSetCurrent(pConfig);
        FcConfigDestroy(pConfig);
    }
    LOG("fontconfig defaults injected: %d", int(bOk));
}

std::string extractAsset(JNIEnv* pEnv, jobject aAssets, const char* pName, const std::string& rDest)
{
    AAssetManager* pMgr = AAssetManager_fromJava(pEnv, aAssets);
    if (!pMgr)
    {
        LOG("no AssetManager");
        return {};
    }
    AAsset* pAsset = AAssetManager_open(pMgr, pName, AASSET_MODE_BUFFER);
    if (!pAsset)
    {
        LOG("asset missing: %s", pName);
        return {};
    }
    const void* pData = AAsset_getBuffer(pAsset);
    const off_t nLen = AAsset_getLength(pAsset);
    bool bOk = false;
    if (pData && nLen > 0)
    {
        FILE* pFile = fopen(rDest.c_str(), "wb");
        if (pFile)
        {
            bOk = fwrite(pData, 1, size_t(nLen), pFile) == size_t(nLen);
            fclose(pFile);
        }
    }
    AAsset_close(pAsset);
    LOG("extract %s -> %s (%ld bytes) %s", pName, rDest.c_str(), long(nLen),
        bOk ? "ok" : "FAILED");
    return bOk ? rDest : std::string();
}

/* 递归解压 assets 下的一个目录（.ui 布局文件等），返回写入的文件数 */
/* 按清单（assets/share/config.list）把 share/config 下的文件逐个解压：
 * Android 的 AAssetDir 只列举文件、不列举子目录，无法靠目录递归 */
int extractFromList(AAssetManager* pMgr, const char* pListAsset, const std::string& rCacheDir)
{
    AAsset* pList = AAssetManager_open(pMgr, pListAsset, AASSET_MODE_BUFFER);
    if (!pList)
    {
        LOG("asset list missing: %s", pListAsset);
        return 0;
    }
    const char* pData = static_cast<const char*>(AAsset_getBuffer(pList));
    const off_t nLen = AAsset_getLength(pList);
    std::string aList(pData ? pData : "", pData ? size_t(nLen) : 0);
    AAsset_close(pList);

    int nFiles = 0;
    size_t nPos = 0;
    while (nPos < aList.size())
    {
        const size_t nEol = aList.find('\n', nPos);
        std::string aRel = aList.substr(nPos, nEol == std::string::npos ? std::string::npos : nEol - nPos);
        nPos = (nEol == std::string::npos) ? aList.size() : nEol + 1;
        while (!aRel.empty() && (aRel.back() == '\r' || aRel.back() == ' '))
            aRel.pop_back();
        if (aRel.empty())
            continue;

        const std::string aDest = rCacheDir + "/" + aRel;
        /* 建父目录 */
        for (size_t i = 1; i < aDest.size(); ++i)
        {
            if (aDest[i] == '/')
            {
                const std::string aDir = aDest.substr(0, i);
                ::mkdir(aDir.c_str(), 0755);
            }
        }
        AAsset* pAsset = AAssetManager_open(pMgr, aRel.c_str(), AASSET_MODE_BUFFER);
        if (!pAsset)
            continue;
        const void* pBuf = AAsset_getBuffer(pAsset);
        const off_t nSize = AAsset_getLength(pAsset);
        if (pBuf && nSize > 0)
        {
            FILE* pFile = fopen(aDest.c_str(), "wb");
            if (pFile)
            {
                if (fwrite(pBuf, 1, size_t(nSize), pFile) == size_t(nSize))
                    ++nFiles;
                fclose(pFile);
            }
        }
        AAsset_close(pAsset);
    }
    return nFiles;
}

/* 建立 UNO 进程上下文：桌面 UI（SfxApplication/framework）必须有它 */
bool initUno()
{
    if (g_aTypesRdb.empty() || g_aServicesRdb.empty())
    {
        LOG("uno data missing, skip bootstrap");
        return false;
    }
    setenv("UNO_TYPES", ("file://" + g_aTypesRdb).c_str(), 1);
    setenv("UNO_SERVICES", ("file://" + g_aServicesRdb).c_str(), 1);

    /* cppuhelper 会先找 uno ini（unorc），找不到就报 "Cannot open uno ini"。
     * 这里在 rdb 同目录生成一份最小的 unorc，再按 ini 路径 bootstrap。 */
    const std::string::size_type nSlash = g_aTypesRdb.find_last_of('/');
    const std::string aDir = nSlash == std::string::npos ? std::string(".") : g_aTypesRdb.substr(0, nSlash);
    const std::string aUnorc = aDir + "/unorc";
    FILE* pIni = fopen(aUnorc.c_str(), "wb");
    if (!pIni)
    {
        LOG("cannot write %s", aUnorc.c_str());
        return false;
    }
    fprintf(pIni,
            "[Bootstrap]\n"
            "BRAND_BASE_DIR=%s\n"
            "URE_INTERNAL_LIB_DIR=%s\n"
            "URE_INTERNAL_JAVA_DIR=%s/classes\n"
            "URE_INTERNAL_JAVA_CLASSPATH=\n"
            "UNO_TYPES=%s\n"
            "UNO_SERVICES=%s\n",
            aDir.c_str(), aDir.c_str(), aDir.c_str(), g_aTypesRdb.c_str(),
            g_aServicesRdb.c_str());
    fclose(pIni);
    LOG("wrote %s", aUnorc.c_str());
    g_aUnorcUrl = "file://" + aUnorc;

    /* 桌面应用还会通过 $BRAND_BASE_DIR/etc/bootstraprc 读 UserInstallation，
     * 没有它 userinstall::finalize() 会以 ERROR_OTHER 失败并弹错退出 */
    {
        const std::string aEtc = aDir + "/etc";
        ::mkdir(aEtc.c_str(), 0755);
        const std::string aBootstraprc = aEtc + "/bootstraprc";
        FILE* pBoot = fopen(aBootstraprc.c_str(), "wb");
        if (pBoot)
        {
            fprintf(pBoot,
                    "[Bootstrap]\n"
                    "UserInstallation=file://%s/lo\n",
                    g_aDataDir.c_str());
            fclose(pBoot);
            LOG("wrote %s (UserInstallation=file://%s/lo)", aBootstraprc.c_str(),
                g_aDataDir.c_str());
        }
        else
            LOG("cannot write %s", aBootstraprc.c_str());
        ::mkdir(g_aDataDir.c_str(), 0755);
    }

    /* desktop::Desktop::InitApplicationServiceManager 在 Android 上写死了
     * file:///assets/program/unorc；把真实路径通过环境变量告诉它 */
    setenv("LIBO_UNO_INI", g_aUnorcUrl.c_str(), 1);

    try
    {
        const OUString aIniUrl = OUString::Concat("file://") + OUString::fromUtf8(aUnorc.c_str());
        css::uno::Reference<css::uno::XComponentContext> xContext
            = cppu::defaultBootstrap_InitialComponentContext(aIniUrl);
        if (!xContext.is())
        {
            LOG("uno bootstrap returned empty context");
            return false;
        }
        css::uno::Reference<css::lang::XMultiServiceFactory> xFactory(
            xContext->getServiceManager(), css::uno::UNO_QUERY);
        comphelper::setProcessServiceFactory(xFactory);
        LOG("uno bootstrap ok");
        LOG("UNO_TYPES=%s", getenv("UNO_TYPES") ? getenv("UNO_TYPES") : "(unset)");
        /* 诊断：确认运行期 typelib 里能找到 UCB 的接口类型 */
        for (const char* pName : { "com.sun.star.ucb.XUniversalContentBroker",
                                   "com.sun.star.ucb.XContentProvider",
                                   "com.sun.star.ucb.XSimpleFileAccess",
                                   "com.sun.star.lang.XMultiServiceFactory",
                                   "com.sun.star.chart2.XChartDocument",
                                   "com.sun.star.frame.XComponentLoader",
                                   "com.sun.star.text.XText",
                                   "com.sun.star.ucb.XCommandProcessor" })
        {
            typelib_TypeDescription* pTD = nullptr;
            typelib_typedescription_getByName(&pTD, OUString::fromUtf8(pName).pData);
            LOG("type %s -> %s", pName, pTD ? "ok" : "MISSING");
            if (pTD)
                typelib_typedescription_release(pTD);
        }
        return true;
    }
    catch (const css::uno::Exception& rEx)
    {
        LOG("uno bootstrap failed: %s",
            OUStringToOString(rEx.Message, RTL_TEXTENCODING_UTF8).getStr());
        return false;
    }
}

/* 首次打开文档时 LO 会依次弹 What's New / Welcome 对话框和 Tip of the Day。
 * GTK4 后端下 WelcomeDialog 的 tabcontrol 没建出来，SfxTabDialogController
 * 在 m_xTabCtrl->get_n_pages() 处空指针崩溃；Android 版不需要这些首次运行提示，
 * 直接在用户配置里关闭。 */
void disableFirstRunPrompts()
{
    try
    {
        std::shared_ptr<comphelper::ConfigurationChanges> xChanges(
            comphelper::ConfigurationChanges::create());
        officecfg::Setup::Product::WhatsNew::set(false, xChanges);
        officecfg::Setup::Product::WhatsNewDialog::set(false, xChanges);
        officecfg::Office::Common::Misc::ShowTipOfTheDay::set(false, xChanges);
        xChanges->commit();
        LOG("disabled first-run WhatsNew/Welcome/TipOfTheDay prompts");
    }
    catch (const css::uno::Exception& rEx)
    {
        LOG("disableFirstRunPrompts failed: %s",
            OUStringToOString(rEx.Message, RTL_TEXTENCODING_UTF8).getStr());
    }
}

void initLOAndroid()
{
    /* 本库是被 GTK 的 Android runtime 用 g_module_open() 加载的，不会走 JNI_OnLoad，
     * 而 Android 也不实现 JNI_GetCreatedJavaVMs()。GTK 导出了 gdk_android_display_get_env()，
     * 借它拿到当前 GTK 线程的 JNIEnv，再反取 JavaVM。 */
    using GetEnvFn = JNIEnv* (*)(void);
    using SetVmFn = void (*)(JavaVM*);

    void* pGtk = dlopen("libgtk-4.so", RTLD_NOW | RTLD_GLOBAL);
    GetEnvFn pGetEnv = pGtk ? reinterpret_cast<GetEnvFn>(dlsym(pGtk, "gdk_android_display_get_env"))
                            : nullptr;
    JNIEnv* pEnv = pGetEnv ? pGetEnv() : nullptr;
    if (!pEnv)
    {
        LOG("no JNIEnv from GDK");
        return;
    }

    JavaVM* pVM = nullptr;
    pEnv->GetJavaVM(&pVM);
    libreofficekit_set_javavm(pVM);
    LOG("javavm set %p", (void*)pVM);

    jclass aActivityThread = pEnv->FindClass("android/app/ActivityThread");
    jmethodID aCurrentApplication = pEnv->GetStaticMethodID(
        aActivityThread, "currentApplication", "()Landroid/app/Application;");
    jobject aApp = pEnv->CallStaticObjectMethod(aActivityThread, aCurrentApplication);
    if (!aApp)
    {
        pEnv->ExceptionClear();
        LOG("currentApplication() failed");
        return;
    }

    /* 必须在 libreofficekit_initialize / Desktop::prepareLocale() 之前设置：
     * LibreOffice 的 LocaleBackend 从 LANG/LC_MESSAGES 获取系统 UI 语言。 */
    applyUiLocaleFromAndroid(pEnv, aApp);

    jclass aContext = pEnv->FindClass("android/content/Context");
    jmethodID aGetFilesDir = pEnv->GetMethodID(aContext, "getFilesDir", "()Ljava/io/File;");
    jmethodID aGetCacheDir = pEnv->GetMethodID(aContext, "getCacheDir", "()Ljava/io/File;");
    jmethodID aGetAssets
        = pEnv->GetMethodID(aContext, "getAssets", "()Landroid/content/res/AssetManager;");
    jclass aFile = pEnv->FindClass("java/io/File");
    jmethodID aGetAbsolutePath = pEnv->GetMethodID(aFile, "getAbsolutePath", "()Ljava/lang/String;");
    jclass aContextWrapper = pEnv->FindClass("android/content/ContextWrapper");
    jmethodID aGetAppInfo = pEnv->GetMethodID(aContextWrapper, "getApplicationInfo",
                                              "()Landroid/content/pm/ApplicationInfo;");
    jclass aAppInfo = pEnv->FindClass("android/content/pm/ApplicationInfo");
    jfieldID aSourceDir = pEnv->GetFieldID(aAppInfo, "sourceDir", "Ljava/lang/String;");

    jobject aFilesDir = pEnv->CallObjectMethod(aApp, aGetFilesDir);
    jobject aCacheDir = pEnv->CallObjectMethod(aApp, aGetCacheDir);
    jobject aAssets = pEnv->CallObjectMethod(aApp, aGetAssets);
    jobject aInfo = pEnv->CallObjectMethod(aApp, aGetAppInfo);
    jstring aDataDir = (jstring)pEnv->CallObjectMethod(aFilesDir, aGetAbsolutePath);
    jstring aCacheDirPath = (jstring)pEnv->CallObjectMethod(aCacheDir, aGetAbsolutePath);
    jstring aApkPath = (jstring)pEnv->GetObjectField(aInfo, aSourceDir);

    if (!pEnv->ExceptionCheck() && aDataDir && aCacheDirPath && aApkPath && aAssets)
    {
        /* 给 VCL 的绘制管线留一个可写目录，用于把后台 cairo surface 落盘排查 */
        const char* pCache = pEnv->GetStringUTFChars(aCacheDirPath, nullptr);
        if (pCache)
        {
            std::string aCache(pCache);
            g_aCacheDir = aCache;
            configureAndroidFontConfig();
            setenv("VCLSPIKE_CACHE_DIR", aCache.c_str(), 1);
            std::string aDump = aCache + "/vcl_paint.png";
            setenv("VCLSPIKE_DUMP", aDump.c_str(), 1);
            LOG("dump path %s", aDump.c_str());

            /* LibreOffice 用户配置根（等价的 $SYSUSERCONFIG） */
            {
                const char* pData = pEnv->GetStringUTFChars(aDataDir, nullptr);
                if (pData)
                {
                    g_aDataDir = pData;
                    pEnv->ReleaseStringUTFChars(aDataDir, pData);
                }
            }

            /* UNO 运行时数据必须落到真实文件路径上，cppuhelper 才能打开 */
            g_aTypesRdb = extractAsset(pEnv, aAssets, "share/registry/types.rdb",
                                       aCache + "/types.rdb");
            g_aServicesRdb = extractAsset(pEnv, aAssets, "share/registry/services.rdb",
                                          aCache + "/services.rdb");

            /* 必须在 libreofficekit_initialize 之前设置：LO 的 JNI 初始化会立刻
             * 触碰 typelib，一旦那时 UNO_TYPES 还没生效，运行期就只看得到内建类型 */
            if (!g_aTypesRdb.empty())
                setenv("UNO_TYPES", ("file://" + g_aTypesRdb).c_str(), 1);
            if (!g_aServicesRdb.empty())
                setenv("UNO_SERVICES", ("file://" + g_aServicesRdb).c_str(), 1);

            /* 配置数据（officecfg schema）：configmgr 会按 BRAND_BASE_DIR/share/registry 查找 */
            {
                const std::string aShare = aCache + "/share";
                const std::string aReg = aShare + "/registry";
                const std::string aRes = aReg + "/res";
                ::mkdir(aShare.c_str(), 0755);
                ::mkdir(aReg.c_str(), 0755);
                ::mkdir(aRes.c_str(), 0755);
                /* VCL/weld 的 .ui 布局与按模块拆分的 registry/*.xcd：按清单逐个解压 */
                AAssetManager* pMgr = AAssetManager_fromJava(pEnv, aAssets);
                if (pMgr)
                {
                    const int nReg = extractFromList(pMgr, "share/registry.list", aCache);
                    LOG("extract share/registry -> %d files", nReg);
                    if (access((aReg + "/main.xcd").c_str(), F_OK) != 0)
                        extractAsset(pEnv, aAssets, "share/registry/main.xcd", aReg + "/main.xcd");
                    if (access((aRes + "/registry_en-US.xcd").c_str(), F_OK) != 0)
                        extractAsset(pEnv, aAssets, "share/registry/res/registry_en-US.xcd",
                                     aRes + "/registry_en-US.xcd");
                    const int nUi = extractFromList(pMgr, "share/config.list", aCache);
                    LOG("extract share/config -> %d files", nUi);
                    const int nShell = extractFromList(pMgr, "program/shell.list", aCache);
                    LOG("extract program/shell -> %d files", nShell);
                    /* gettext 消息目录：ResMgr 在 Android 上查找
                     * lo_get_app_data_dir()/program/resource/<locale>/LC_MESSAGES/<domain>.mo，
                     * 即应用私有 files 目录，而不是 cache 目录。 */
                    const int nRes = extractFromList(pMgr, "program/resource.list", g_aDataDir);
                    LOG("extract program/resource -> %d files", nRes);
                }
            }
            pEnv->ReleaseStringUTFChars(aCacheDirPath, pCache);
        }

        jboolean bOk = libreofficekit_initialize(pEnv, aDataDir, aCacheDirPath, aApkPath, aAssets);
        LOG("libreofficekit_initialize -> %d", int(bOk));
        if (bOk && !g_aUiLocale.empty())
        {
            LanguageTag aUiTag(OUString::fromUtf8(g_aUiLocale));
            comphelper::LibreOfficeKit::setLanguageTag(aUiTag);
            comphelper::LibreOfficeKit::setLocale(aUiTag);
            LOG("lok locale set: %s", g_aUiLocale.c_str());
        }
    }
    else
    {
        pEnv->ExceptionClear();
        LOG("failed to collect android paths");
    }
}
}

namespace
{
/* GTK android 后端在 ToplevelActivity 起来之后，会在 GTK 线程上调用
 * _set_latest_activity(this) 再调用 GdkContext.activate()，后者执行
 * g_application_activate(g_application_get_default())。如果 main() 里过早
 * 创建窗口，present() 时 gdk_android_get_activity() 拿到的还是 RuntimeApplication，
 * 会对它取 ToplevelActivity.nativeIdentifier 字段而触发 JNI abort。
 * 因此按 GTK 的标准模型，把窗口创建放到 activate 回调里。 */
VclPtr<WorkWindow> g_pWin;
VclPtr<FixedText> g_pLabel;
VclPtr<PushButton> g_pButton;
int g_nClicks = 0;

void onClick(void* /*pInstance*/, Button* /*pButton*/)
{
    ++g_nClicks;
    OUString aText = "clicked " + OUString::number(g_nClicks) + " times";
    g_pLabel->SetText(aText);
    LOG("button clicked %d", g_nClicks);
}

void onActivate(GtkApplication* /*pApp*/, gpointer /*pData*/)
{
    LOG("activate -> creating window");
    if (g_pWin)
        return;

    /* 用系统属性切换场景，免重新编译就能二分：none / text / button / both */
    char aScene[PROP_VALUE_MAX] = {};
    __system_property_get("debug.vclspike.scene", aScene);
    OString aSceneStr(aScene);
    LOG("scene='%s'", aSceneStr.getStr());
    bool bText = aSceneStr.isEmpty() || aSceneStr == "text" || aSceneStr == "both";
    bool bButton = aSceneStr.isEmpty() || aSceneStr == "button" || aSceneStr == "both";

    g_pWin = VclPtr<WorkWindow>::Create(nullptr, WB_APP | WB_STDWORK);
    g_pWin->SetText(u"VCL on Android via GTK4"_ustr);

    /* Android spike: 先看 GDK 报的显示器几何/缩放，再决定窗口逻辑尺寸。
     * GTK4 的逻辑像素 = 物理 / scale，VCL 应该按逻辑尺寸布局。 */
    Size aScreen(800, 600);
    {
        GdkDisplay* pDisplay = gdk_display_get_default();
        GListModel* pMonitors = pDisplay ? gdk_display_get_monitors(pDisplay) : nullptr;
        const guint nItems = pMonitors ? g_list_model_get_n_items(pMonitors) : 0;
        LOG("gdk monitors=%u display=%p", nItems, (void*)pDisplay);
        for (guint i = 0; i < nItems; ++i)
        {
            GdkMonitor* pMon = static_cast<GdkMonitor*>(g_list_model_get_item(pMonitors, i));
            GdkRectangle aRect = {};
            gdk_monitor_get_geometry(pMon, &aRect);
            LOG("  monitor %u: geometry=%dx%d+%d+%d scale=%.2f", i, aRect.width, aRect.height,
                aRect.x, aRect.y, double(gdk_monitor_get_scale(pMon)));
            if (i == 0 && aRect.width > 0 && aRect.height > 0)
                aScreen = Size(aRect.width, aRect.height);
            g_object_unref(pMon);
        }
    }
    {
        const AbsoluteScreenPixelSize aDesktop = g_pWin->GetDesktopRectPixel().GetSize();
        LOG("vcl desktop=%dx%d", int(aDesktop.Width()), int(aDesktop.Height()));
    }
    LOG("window size=%dx%d", int(aScreen.Width()), int(aScreen.Height()));
    g_pWin->SetSizePixel(aScreen);
    g_pWin->SetBackground(Wallpaper(Color(0xF0, 0xF0, 0xF0)));

    /* 用系统属性换字体，方便排查某些字体（例如可变字体）渲染失败 */
    char aFontFamily[PROP_VALUE_MAX] = {};
    __system_property_get("debug.vclspike.font", aFontFamily);
    if (aFontFamily[0])
    {
        OUString aFamily = OUString::createFromAscii(aFontFamily);
        vcl::Font aFont(aFamily, Size(0, 14));
        g_pWin->SetFont(aFont);
        LOG("forced font family='%s'",
            OUStringToOString(aFamily, RTL_TEXTENCODING_UTF8).getStr());
    }

    if (bText)
    {
        g_pLabel = VclPtr<FixedText>::Create(g_pWin, 0);
        g_pLabel->SetText(u"VCL widgets rendered through the GTK4 backend"_ustr);
        g_pLabel->SetPosSizePixel(Point(24, 24), Size(std::max<tools::Long>(120, aScreen.Width() - 48), 28));
        g_pLabel->Show();

        /* Android 上没有 LO 的 fontconfig 配置，字体度量可能是坏的；
         * 文字绘制会把 cairo surface 打成 NO_MEMORY，先把度量打出来 */
        const vcl::Font& rFont = g_pLabel->GetFont();
        LOG("label font: family=%s h=%d charset=%d",
            OUStringToOString(rFont.GetFamilyName(), RTL_TEXTENCODING_UTF8).getStr(),
            int(rFont.GetFontHeight()), int(rFont.GetCharSet()));
        LOG("label text height=%d width=%d", int(g_pLabel->GetTextHeight()),
            int(g_pLabel->GetTextWidth(g_pLabel->GetText())));
    }

    if (bButton)
    {
        g_pButton = VclPtr<PushButton>::Create(g_pWin, WB_TABSTOP);
        g_pButton->SetText(u"Click me"_ustr);
        g_pButton->SetPosSizePixel(Point(24, 68), Size(220, 44));
        g_pButton->SetClickHdl(LINK_NONMEMBER(nullptr, onClick));
        g_pButton->Show();
    }

    g_pWin->Show();
    LOG("window shown");

    /* Android spike: 窗口刚显示时 GTK 会先按默认尺寸 snapshot 一帧（空帧），
     * 之后 size-allocate 到全屏的那一帧不再被 present，屏幕会停在空白上。
     * 延时主动重绘一次，保证内容上屏。 */
    g_timeout_add(400, [](gpointer) -> gboolean {
        if (g_pWin)
        {
            LOG("delayed invalidate");
            g_pWin->Invalidate();
        }
        return G_SOURCE_REMOVE;
    }, nullptr);

    /* 诊断用：确认 GLib 的 timeout 源在这个运行时里是否会被派发 */
    LOG("ctx: default=%p thread_default=%p", (void*)g_main_context_default(),
        (void*)g_main_context_get_thread_default());
    static int nTicks = 0;
    g_timeout_add(1000, [](gpointer) -> gboolean {
        ++nTicks;
        LOG("tick %d", nTicks);
        return G_SOURCE_CONTINUE;
    }, nullptr);
}

/* 把 Android 文件选择器 / VIEW intent 送来的 GFile 变成 LibreOffice 能读的本地文件。
 * content:// URI 由 GTK 的 GdkAndroidContentFile 支持 GIO 读取，这里拷到应用 cache
 * 的 open/ 目录，返回 file:// URL；普通本地文件直接返回原 URI。 */
std::string stageDocumentFile(GFile* pFile)
{
    if (!pFile)
        return {};
    char* pUri = g_file_get_uri(pFile);
    if (!pUri)
        return {};
    std::string aResult;
    if (g_str_has_prefix(pUri, "file://"))
    {
        aResult = pUri;
        LOG("stage: local file %s", pUri);
        g_free(pUri);
        return aResult;
    }

    LOG("stage: importing %s", pUri);
    GError* pError = nullptr;
    std::string aName = "document";
    GFileInfo* pInfo = g_file_query_info(pFile, G_FILE_ATTRIBUTE_STANDARD_DISPLAY_NAME,
                                         G_FILE_QUERY_INFO_NONE, nullptr, &pError);
    if (pInfo)
    {
        if (const char* pDisplayName = g_file_info_get_display_name(pInfo))
            aName = pDisplayName;
        g_object_unref(pInfo);
    }
    else if (pError)
    {
        LOG("stage: query_info failed: %s", pError->message);
        g_clear_error(&pError);
    }
    for (char& c : aName)
        if (c == '/' || c == '\\')
            c = '_';

    std::string aDir = g_aCacheDir.empty() ? std::string("/tmp") : g_aCacheDir;
    aDir += "/open";
    g_mkdir_with_parents(aDir.c_str(), 0700);
    static int nSeq = 0;
    std::string aPath = aDir + "/" + std::to_string(++nSeq) + "-" + aName;

    GFile* pDest = g_file_new_for_path(aPath.c_str());
    GFileInputStream* pInput = g_file_read(pFile, nullptr, &pError);
    GFileOutputStream* pOutput = nullptr;
    if (pInput)
        pOutput = g_file_replace(pDest, nullptr, FALSE, G_FILE_CREATE_NONE, nullptr, &pError);
    gssize nCopied = -1;
    if (pOutput)
    {
        nCopied = g_output_stream_splice(
                                         G_OUTPUT_STREAM(pOutput), G_INPUT_STREAM(pInput),
                                         static_cast<GOutputStreamSpliceFlags>(
                                             G_OUTPUT_STREAM_SPLICE_CLOSE_SOURCE
                                             | G_OUTPUT_STREAM_SPLICE_CLOSE_TARGET),
                                         nullptr, &pError);
    }
    else if (pInput)
    {
        g_object_unref(pInput);
    }
    if (pError)
    {
        LOG("stage: copy failed: %s", pError->message);
        g_clear_error(&pError);
    }
    if (pOutput)
        g_object_unref(pOutput);
    g_object_unref(pDest);

    if (nCopied >= 0)
    {
        char* pOutUri = g_filename_to_uri(aPath.c_str(), nullptr, nullptr);
        if (pOutUri)
        {
            aResult = pOutUri;
            g_free(pOutUri);
            LOG("stage: %s -> %s (%lld bytes)", pUri, aPath.c_str(), (long long)nCopied);
        }
    }
    g_free(pUri);
    return aResult;
}

std::string parseOpenWithMode(const gchar* pHint)
{
    if (!pHint)
        return {};
    const char* p = std::strstr(pHint, "openwith=");
    if (!p)
        return {};
    p += std::strlen("openwith=");
    const char* pEnd = std::strchr(p, '|');
    std::string aMode(p, pEnd ? static_cast<size_t>(pEnd - p) : std::strlen(p));
    for (char& c : aMode)
        c = static_cast<char>(g_ascii_tolower(c));
    if (aMode == "writer" || aMode == "calc" || aMode == "impress")
        return aMode;
    return {};
}

void openDocumentInRunningDesktop(const std::string& rUrl, const std::string& rMode = {})
{
    try
    {
        css::uno::Reference<css::frame::XDesktop2> xDesktop = css::frame::Desktop::create(
            comphelper::getProcessComponentContext());
        css::uno::Reference<css::frame::XComponentLoader> xLoader(xDesktop, css::uno::UNO_QUERY);
        if (!xLoader.is())
        {
            LOG("running desktop has no XComponentLoader");
            return;
        }

        auto endsWithIgnoreCase = [&](const char* pSuffix) {
            const size_t nSuffix = std::strlen(pSuffix);
            if (rUrl.size() < nSuffix)
                return false;
            return g_ascii_strcasecmp(rUrl.c_str() + rUrl.size() - nSuffix, pSuffix) == 0;
        };

        auto pickWriterFilter = [&]() -> const char* {
            if (endsWithIgnoreCase(".docx")) return "MS Word 2007 XML";
            if (endsWithIgnoreCase(".doc")) return "MS Word 97";
            if (endsWithIgnoreCase(".odt")) return "writer8";
            return "writer8";
        };
        auto pickCalcFilter = [&]() -> const char* {
            if (endsWithIgnoreCase(".xlsx")) return "Calc MS Excel 2007 XML";
            if (endsWithIgnoreCase(".xls")) return "MS Excel 97";
            if (endsWithIgnoreCase(".ods")) return "calc8";
            return "calc8";
        };
        auto pickImpressFilter = [&]() -> const char* {
            if (endsWithIgnoreCase(".pptx")) return "Impress MS PowerPoint 2007 XML";
            if (endsWithIgnoreCase(".ppsx")) return "Impress MS PowerPoint 2007 XML AutoPlay";
            if (endsWithIgnoreCase(".potx")) return "Impress MS PowerPoint 2007 XML Template";
            if (endsWithIgnoreCase(".ppt")) return "MS PowerPoint 97";
            if (endsWithIgnoreCase(".odp")) return "impress8";
            return "impress8";
        };
        auto pickAutoFilter = [&]() -> const char* {
            if (endsWithIgnoreCase(".pptx")) return "Impress MS PowerPoint 2007 XML";
            if (endsWithIgnoreCase(".ppsx")) return "Impress MS PowerPoint 2007 XML AutoPlay";
            if (endsWithIgnoreCase(".potx")) return "Impress MS PowerPoint 2007 XML Template";
            if (endsWithIgnoreCase(".ppt")) return "MS PowerPoint 97";
            if (endsWithIgnoreCase(".odp")) return "impress8";
            if (endsWithIgnoreCase(".docx")) return "MS Word 2007 XML";
            if (endsWithIgnoreCase(".doc")) return "MS Word 97";
            if (endsWithIgnoreCase(".odt")) return "writer8";
            if (endsWithIgnoreCase(".xlsx")) return "Calc MS Excel 2007 XML";
            if (endsWithIgnoreCase(".xls")) return "MS Excel 97";
            if (endsWithIgnoreCase(".ods")) return "calc8";
            return nullptr;
        };

        const char* pFilterName = nullptr;
        if (rMode == "writer")
            pFilterName = pickWriterFilter();
        else if (rMode == "calc")
            pFilterName = pickCalcFilter();
        else if (rMode == "impress")
            pFilterName = pickImpressFilter();
        else
            pFilterName = pickAutoFilter();

        css::uno::Sequence<css::beans::PropertyValue> aLoadArgs;
        if (pFilterName)
        {
            css::beans::PropertyValue aFilterArg;
            aFilterArg.Name = "FilterName";
            aFilterArg.Value <<= OUString::fromUtf8(pFilterName);
            aLoadArgs = css::uno::Sequence<css::beans::PropertyValue>(&aFilterArg, 1);
            LOG("loading into running desktop: %s (mode=%s filter=%s)",
                rUrl.c_str(), rMode.empty() ? "auto" : rMode.c_str(), pFilterName);
        }
        else
            LOG("loading into running desktop: %s (no explicit filter)", rUrl.c_str());

        auto xLoaded = xLoader->loadComponentFromURL(
            OUString::fromUtf8(rUrl.c_str()), u"_blank"_ustr, 0, aLoadArgs);
        LOG("document open result: %s", xLoaded.is() ? "ok" : "NULL");
    }
    catch (const css::uno::Exception& rEx)
    {
        LOG("loadComponentFromURL failed: %s",
            OUStringToOString(rEx.Message, RTL_TEXTENCODING_UTF8).getStr());
    }
}

/* GtkApplication::open：ToplevelActivity 收到 VIEW intent（或文件管理器“打开方式”）时触发 */
void onOpen(GApplication* /*pApp*/, GFile** ppFiles, gint nFiles, const gchar* pHint,
            gpointer /*pData*/)
{
    g_bActivityReady = true;
    const std::string aMode = parseOpenWithMode(pHint);
    LOG("open signal: %d file(s), mode=%s", int(nFiles), aMode.empty() ? "auto" : aMode.c_str());
    if (g_bDesktopActive)
    {
        for (gint i = 0; i < nFiles; ++i)
        {
            const std::string aUrl = stageDocumentFile(ppFiles[i]);
            if (!aUrl.empty())
                openDocumentInRunningDesktop(aUrl, aMode);
        }
        return;
    }
    if (g_aPendingDoc.empty())
    {
        for (gint i = 0; i < nFiles; ++i)
        {
            const std::string aUrl = stageDocumentFile(ppFiles[i]);
            if (!aUrl.empty())
            {
                g_aPendingDoc = aUrl;
                g_aPendingOpenMode = aMode;
                break;
            }
        }
    }
}

}

/* 独立的 cairo+freetype 自检：不经过 VCL，直接在一张 image surface 上画字，
 * 用来判断"是 cairo/FT 这个组合坏了"还是"VCL 的用法有问题" */
void cairoSelfTest()
{
    cairo_surface_t* pSurface = cairo_image_surface_create(CAIRO_FORMAT_ARGB32, 240, 60);
    cairo_t* cr = cairo_create(pSurface);
    cairo_set_source_rgb(cr, 1, 1, 1);
    cairo_paint(cr);
    cairo_set_source_rgb(cr, 0, 0, 0);
    cairo_select_font_face(cr, "sans", CAIRO_FONT_SLANT_NORMAL, CAIRO_FONT_WEIGHT_NORMAL);
    cairo_set_font_size(cr, 20);
    cairo_move_to(cr, 10, 35);
    cairo_show_text(cr, "Hello cairo");
    LOG("cairo self-test: cr=%s surface=%s",
        cairo_status_to_string(cairo_status(cr)),
        cairo_status_to_string(cairo_surface_status(pSurface)));

    const char* pDump = getenv("VCLSPIKE_DUMP");
    if (pDump && *pDump)
    {
        std::string aPath(pDump);
        const std::string aSuffix("vcl_paint.png");
        aPath.replace(aPath.size() - aSuffix.size(), aSuffix.size(), "cairo_test.png");
        cairo_surface_flush(pSurface);
        LOG("cairo self-test png: status=%d path=%s",
            int(cairo_surface_write_to_png(pSurface, aPath.c_str())), aPath.c_str());
    }

    cairo_destroy(cr);
    cairo_surface_destroy(pSurface);
}

/* 独立自检 #2：走和 VCL 相同的 cairo_ft_font_face_create_for_pattern 路径 */
void cairoPatternSelfTest()
{
    cairo_surface_t* pSurface = cairo_image_surface_create(CAIRO_FORMAT_ARGB32, 240, 60);
    cairo_t* cr = cairo_create(pSurface);

    FcPattern* pPattern = FcNameParse(reinterpret_cast<const FcChar8*>("sans"));
    FcConfigSubstitute(nullptr, pPattern, FcMatchPattern);
    FcDefaultSubstitute(pPattern);

    cairo_font_face_t* pFace = cairo_ft_font_face_create_for_pattern(pPattern);
    LOG("pattern self-test: face=%s",
        cairo_status_to_string(cairo_font_face_status(pFace)));

    cairo_set_font_face(cr, pFace);
    cairo_set_font_size(cr, 20);
    LOG("pattern self-test: after set face cr=%s", cairo_status_to_string(cairo_status(cr)));

    cairo_move_to(cr, 10, 35);
    cairo_show_text(cr, "Hello pattern");
    LOG("pattern self-test: after show cr=%s scaledfont=%s",
        cairo_status_to_string(cairo_status(cr)),
        cairo_status_to_string(cairo_scaled_font_status(cairo_get_scaled_font(cr))));

    cairo_font_face_destroy(pFace);
    FcPatternDestroy(pPattern);
    cairo_destroy(cr);
    cairo_surface_destroy(pSurface);
}

/* 独立自检 #3：看 fontconfig 对几个常见 family 到底匹配到哪个文件 */
void fcMatchSelfTest()
{
    const char* aFamilies[] = { "sans-serif", "sans", "MiSans", "Noto Sans", "Droid Sans",
                                "DejaVu Sans", "Roboto" };
    for (const char* pFamily : aFamilies)
    {
        FcPattern* pPattern = FcNameParse(reinterpret_cast<const FcChar8*>(pFamily));
        FcConfigSubstitute(nullptr, pPattern, FcMatchPattern);
        FcDefaultSubstitute(pPattern);
        FcResult eResult = FcResultNoMatch;
        FcPattern* pMatch = FcFontMatch(nullptr, pPattern, &eResult);
        FcChar8* pFile = nullptr;
        FcChar8* pMatchedFamily = nullptr;
        if (pMatch)
        {
            FcPatternGetString(pMatch, FC_FILE, 0, &pFile);
            FcPatternGetString(pMatch, FC_FAMILY, 0, &pMatchedFamily);
        }
        LOG("fc match '%s' -> res=%d family=%s file=%s", pFamily, int(eResult),
            pMatchedFamily ? reinterpret_cast<const char*>(pMatchedFamily) : "(none)",
            pFile ? reinterpret_cast<const char*>(pFile) : "(none)");
        if (pMatch)
            FcPatternDestroy(pMatch);
        FcPatternDestroy(pPattern);
    }
}

extern "C" int main(int /*argc*/, char** /*argv*/)
{
    LOG("main() entered");

    /* 打开 SAL_WARN，便于看到 VCL 内部（例如文字渲染）的告警细节 */
    setenv("SAL_LOG", "+WARN", 1);
    /* 诊断期：让 VCL 的信号处理器透传，崩溃时由系统生成 tombstone，便于定位真实栈 */
    setenv("LO_LEAN_EXCEPTION", "1", 1);

    /* 诊断开关：debug.vclspike.toytext=1 时让 VCL 用 cairo toy API 选字体 */
    {
        char aToy[PROP_VALUE_MAX] = {};
        __system_property_get("debug.vclspike.toytext", aToy);
        if (aToy[0] == '1')
        {
            setenv("VCLSPIKE_TOYTEXT", "1", 1);
            LOG("toy text enabled");
        }
    }

    initLOAndroid();
    cairoSelfTest();
    cairoPatternSelfTest();
    fcMatchSelfTest();

    /* LO 的 Android 入口会把 BRAND_BASE_DIR 指到 APK 内的 assets，那里没有
     * etc/bootstraprc、也无法被 configmgr 当文件读；这里改回我们解压出来的
     * cache 目录，并用应用私有目录作为用户配置根。 */
    {
        const std::string::size_type nSlash = g_aTypesRdb.find_last_of('/');
        const std::string aCacheDir
            = nSlash == std::string::npos ? std::string(".") : g_aTypesRdb.substr(0, nSlash);
        const OUString aBrandUrl = OUString::Concat("file://") + OUString::fromUtf8(aCacheDir.c_str());
        const OUString aUserUrl
            = OUString::Concat("file://") + OUString::fromUtf8(g_aDataDir.c_str()) + "/lo";
        rtl::Bootstrap::set(u"BRAND_BASE_DIR"_ustr, aBrandUrl);
        rtl::Bootstrap::set(u"UserInstallation"_ustr, aUserUrl);
        LOG("bootstrap paths: BRAND_BASE_DIR=%s UserInstallation=%s",
            aCacheDir.c_str(), g_aDataDir.empty() ? "(none)" : g_aDataDir.c_str());
    }

    /* 桌面 UI 需要真正的 UNO 进程上下文（配置/服务工厂都依赖它），
     * 之前的"无 UNO 降级"分支已经撤掉，这里必须先 bootstrap */
    if (!initUno())
        LOG("initUno() failed (continuing)");
    else
        disableFirstRunPrompts();

    /* 默认进入 LibreOffice 桌面应用入口（StartCenter / 打开文档）。
     * 只有显式设置 debug.vclspike.scene=demo 时才显示早期 demo 窗口。 */
    {
        char aScene[PROP_VALUE_MAX] = {};
        __system_property_get("debug.vclspike.scene", aScene);
        if (strcmp(aScene, "demo") != 0)
        {
            LOG("desktop mode: constructing Desktop");
            desktop::Desktop* pDesktop = new desktop::Desktop();
            Application::SetAppName(u"soffice"_ustr);

            if (!InitVCL())
            {
                LOG("InitVCL() failed");
                return 1;
            }
            LOG("desktop mode: InitVCL ok");

            /* 诊断：量一下 GDK/VCL 各自的坐标系，确认 DPI/缩放是否一致 */
            {
                GdkMonitor* pMonitor = nullptr;
                if (GdkDisplay* pDisplay = gdk_display_get_default())
                {
                    GListModel* pMonitors = gdk_display_get_monitors(pDisplay);
                    if (pMonitors && g_list_model_get_n_items(pMonitors) > 0)
                        pMonitor = GDK_MONITOR(g_list_model_get_item(pMonitors, 0));
                }
                if (pMonitor)
                {
                    GdkRectangle aGeo{};
                    gdk_monitor_get_geometry(pMonitor, &aGeo);
                    LOG("gdk monitor %dx%d+%d+%d scale=%d", aGeo.width, aGeo.height,
                        aGeo.x, aGeo.y, gdk_monitor_get_scale_factor(pMonitor));
                    g_object_unref(pMonitor);
                }
                if (OutputDevice* pDev = Application::GetDefaultDevice())
                    LOG("vcl default device dpi scale=%f", double(pDev->GetDPIScaleFactor()));
            }

            /* 诊断：5 秒后打印 GTK 顶层窗口的实际尺寸，用于对比 VCL 期望尺寸 */
            g_timeout_add(
                5000,
                +[](gpointer) -> gboolean {
                    GList* pWins = gtk_window_list_toplevels();
                    for (GList* p = pWins; p; p = p->next)
                    {
                        if (!GTK_IS_WINDOW(p->data))
                            continue;
                        int nDefW = 0;
                        int nDefH = 0;
                        gtk_window_get_default_size(GTK_WINDOW(p->data), &nDefW, &nDefH);
                        LOG("gtk toplevel %s %dx%d default=%dx%d",
                            G_OBJECT_TYPE_NAME(p->data),
                            gtk_widget_get_width(GTK_WIDGET(p->data)),
                            gtk_widget_get_height(GTK_WIDGET(p->data)), nDefW, nDefH);
                    }
                    g_list_free(pWins);
                    return G_SOURCE_REMOVE;
                },
                nullptr);

            /* GtkSalFrame 需要已注册的 GApplication 才能建 GTK 窗口。
             * HANDLES_OPEN：ToplevelActivity 收到 VIEW intent 时会走 GdkContext.open ->
             * g_application_open -> "open" 信号，把文档交给 LibreOffice 打开。 */
            GtkApplication* pLoApp = gtk_application_new(
                "org.gtk.vclspike.lo", G_APPLICATION_HANDLES_OPEN);
            g_signal_connect(pLoApp, "open", G_CALLBACK(onOpen), nullptr);
            GError* pLoError = nullptr;
            if (!g_application_register(G_APPLICATION(pLoApp), nullptr, &pLoError))
            {
                LOG("desktop g_application_register failed: %s",
                    pLoError ? pLoError->message : "?");
                g_clear_error(&pLoError);
            }

            /* GTK 的 Android 后端要求 GTK 线程（也就是当前线程）先跑起 GLib 主循环：
             * 1) RuntimeApplication.startRuntime() 要等到 eventloop 真正运行才返回，
             *    否则 Application.onCreate 不结束、ToplevelActivity 根本不会被创建；
             * 2) ToplevelActivity.onCreate() 用 GlibContext.blockForMain() 把自己登记成
             *    “最新 activity”，并调用 GdkContext.activate()（= 激活默认 GApplication）。
             * 以前桌面模式直接进 Desktop::Main()，StartCenter 建窗时主循环还没跑过，
             * gdk_toplevel_present() 把 RuntimeApplication 对象当成 activity 去读
             * nativeIdentifier 字段，CheckJNI 直接 SIGABRT。
             * 这里先设置默认 GApplication 并挂 "activate"，然后泵主上下文直到
             * activate 到达，保证 Activity 已登记、present 能接管该 Activity。 */
            g_application_set_default(G_APPLICATION(pLoApp));
            g_signal_connect(pLoApp, "activate",
                             G_CALLBACK(+[](GtkApplication*, gpointer) {
                                 g_bActivityReady = true;
                                 LOG("desktop mode: activity registered (activate)");
                             }),
                             nullptr);

            const gint64 nDeadline = g_get_monotonic_time() + 10 * G_TIME_SPAN_SECOND;
            int nDispatches = 0;
            while (!g_bActivityReady && g_get_monotonic_time() < nDeadline)
            {
                if (g_main_context_iteration(g_main_context_default(), FALSE))
                    ++nDispatches;
                else
                    g_usleep(5 * 1000);
            }
            LOG("desktop mode: main context pumped (%d dispatches), activity ready=%d",
                nDispatches, g_bActivityReady ? 1 : 0);

            /* VIEW intent 带来的文档：Desktop 的 CommandLineArgs 在 Desktop 构造/InitVCL
             * 期间就已解析完，进入 Main 后再改 osl 命令行不会再生效。等 Desktop::Main
             * 的事件循环跑起来后，用正在运行的 Desktop 服务 loadComponentFromURL 打开。 */
            if (!g_aPendingDoc.empty())
            {
                const std::string aPending = g_aPendingDoc;
                const std::string aPendingMode = g_aPendingOpenMode;
                g_aPendingDoc.clear();
                g_aPendingOpenMode.clear();
                LOG("desktop mode: scheduling document open = %s (mode=%s)", aPending.c_str(),
                    aPendingMode.empty() ? "auto" : aPendingMode.c_str());
                using PendingOpen = std::pair<std::string, std::string>;
                g_timeout_add(
                    600,
                    +[](gpointer pData) -> gboolean {
                        PendingOpen* pPending = static_cast<PendingOpen*>(pData);
                        const std::string aUrl = pPending->first;
                        const std::string aMode = pPending->second;
                        delete pPending;
                        LOG("desktop mode: deferred open firing");
                        openDocumentInRunningDesktop(aUrl, aMode);
                        return G_SOURCE_REMOVE;
                    },
                    new PendingOpen(aPending, aPendingMode));
            }

            LOG("desktop mode: entering Desktop::Main()");
            g_bDesktopActive = true;
            int nRet = 0;
            try
            {
                nRet = pDesktop->Main();
            }
            catch (const css::uno::Exception& rEx)
            {
                LOG("Desktop::Main threw: %s",
                    OUStringToOString(rEx.Message, RTL_TEXTENCODING_UTF8).getStr());
            }
            g_bDesktopActive = false;
            LOG("desktop mode: Desktop::Main returned %d", nRet);

            g_object_unref(pLoApp);
            DeInitVCL();
            return nRet;
        }
    }

    if (!InitVCL())
    {
        LOG("InitVCL() failed");
        return 1;
    }
    LOG("InitVCL() ok");

    /* 注册成默认 GApplication，等待 GDK 的 activate 触发 */
    GtkApplication* pApp = gtk_application_new("org.gtk.vclspike", G_APPLICATION_FLAGS_NONE);
    g_signal_connect(pApp, "activate", G_CALLBACK(onActivate), nullptr);
    GError* pError = nullptr;
    if (!g_application_register(G_APPLICATION(pApp), nullptr, &pError))
    {
        LOG("g_application_register failed: %s", pError ? pError->message : "?");
        g_clear_error(&pError);
    }
    LOG("waiting for activate, entering Execute()");

    Application::Execute();

    LOG("Execute() returned");
    g_pWin.disposeAndClear();
    g_object_unref(pApp);

    DeInitVCL();
    LOG("main() done");
    return 0;
}
