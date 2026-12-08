#include "libsLoader.h"
#include "authorization.h"
#include "queryManager.h"
#include "moduleAPI.h"
#include "appSettings.h"
#include <QDir>
#include <QJSEngine>

namespace {
    int executeQueryImpl(void *app, const char *sql, const QVariantMap *params, ResultFn callback, const char* user) {
        return QueryManager::instance().execute(
            user,
            QString::fromUtf8(sql),
            *params,
            callback,
            app,
            AppSettings::instance().serverIp(),
            AppSettings::instance().serverPort()
            );
    }

    void cancelRequestsImpl(void *app, void *user) {
        // Отмена
    }
}



LibsLoader& LibsLoader::instance() {
    static LibsLoader loader;
    return loader;
}

LibsLoader*  LibsLoader::create(QQmlEngine *, QJSEngine *) {
    QJSEngine::setObjectOwnership(&instance(), QJSEngine::CppOwnership);
    return &instance();
}
bool LibsLoader::isLoaded(QString dllName) {
    return LibsLoader::loaded.value(dllName, 0);
}
bool LibsLoader::loadModule(QString dllName) {
    if(!LibsLoader::isLoaded(dllName)) {
        QString path = libsPath + "\\" + dllName;
        QLibrary *lib = new QLibrary(path, this);
        if (!lib->load()) {
            m_error = "Модуль " +dllName+ " не найден";
            delete lib;
            return false;
        }
        loaded.insert(dllName, lib);
    }
    return true;
}

// Выполняем из обработчика метод создания объекта - результат передаем в контекст окна
QObject* LibsLoader::runModuleFunction(QString dllName, QString funcName, int menu_id) {
    QLibrary *lib = loaded.value(dllName);
    typedef void* (*CreateFunc)(Context);
    CreateFunc createModule = (CreateFunc)lib->resolve(funcName.toUtf8());
    if (createModule) {
        // Получаем права,выданные на данный модуль
        int rights = (menu_id >= 0) ? Authorization::instance().getRightsToModule(menu_id) : 0xFF;

        Context ctx = { rights, executeQueryImpl, cancelRequestsImpl };
        // Получаем void* и приводим его к нашему интерфейсу
        void* rawPtr = createModule(ctx);

        return static_cast<QObject*>(rawPtr);
    }
    m_error = "Функция не найдена";
    return nullptr;
}