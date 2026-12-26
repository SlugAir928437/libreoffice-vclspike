/* Android desktop UI 自定义 shim：补上 Android 目标未编入但会被引用的少数符号 */
#include <stddef.h>

#ifdef __cplusplus
extern "C" {
#endif

/* cppuhelper/source/bootstrap.cxx 引用了 findsofficepath.c 的实现，但
   DISABLE_DYNLOADING 的 Android 构建没有把 StaticLibrary_findsofficepath 编进目标。
   这里只做空实现（不参与 soffice 路径探测）。 */
char* cppuhelper_detail_findSofficePath(void) { return NULL; }

#ifdef __cplusplus
}
#endif