
#ifndef MODULEAPI_H
#define MODULEAPI_H
#include <QVariant>

#define MODULE_API_VERSION 1

#ifdef _WIN32
#define MODULE_EXPORT extern "C" __declspec(dllexport)
#else
#define MODULE_EXPORT extern "C"
#endif

using ResultFn = void (*)(void *user, int requestId,
                          const QVariantList &rows, const char *error);

using ExecuteQueryFn = int (*)(void *app, const char *sql,
                               const QVariantMap *params, ResultFn callback, const char* user);

using CancelRequestsFn = void (*)(void *app, void* user);

struct Context {
    int userRights;

    // Для запроса
    int (*executeQuery)(void *app, const char *sql, const QVariantMap *params,
                        ResultFn callback,  const char* user);
    // Для отмены
    void (*cancelRequest)(void *app, void* user);
};



#endif // MODULEAPI_H
