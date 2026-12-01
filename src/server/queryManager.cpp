#include <QThread>
#include <QCoreApplication>
#include "queryManager.h"
#include "databaseWorker.h"
#include "defenitions.h"

QHash<QString, QPair<QString, QString>> credentials {
    { SYSTEMSHEMA,      { "gai_app_role",      "h4fr1sdpcg4s33" } },
    { MAINSCHEMA,  { "main_schema_user",     "sadeccsm2dc4f" } }
};
QString getLoginByRole(QString role, bool login) {
    if(login)
    {
        return credentials.value(role).first;
    }
    return credentials.value(role).second;
}

QueryManager& QueryManager::instance()
{
    static QueryManager inst;
    return inst;
}

int QueryManager::execute(const QString& role, const QString& sql, const QVariantMap& params,
                          ResultFn callback, void* user, const QString& ip, int port) {
    int reqId = m_nextRequestId++;
    m_pending.insert(reqId, {callback, user});

    QString DBLogin = getLoginByRole(role, 1),
        DBPassword = getLoginByRole(role, 0);


    QMetaObject::invokeMethod(m_dbWorker, "executeQuery", Qt::QueuedConnection,
                              Q_ARG(int, reqId),
                              Q_ARG(QString, DBLogin),
                              Q_ARG(QString, DBPassword),
                              Q_ARG(QString, sql),
                              Q_ARG(QVariantMap, params),
                              Q_ARG(QString, ip),
                              Q_ARG(int, port)
                              );

    return reqId;
}

void QueryManager::onQueryFinished(int requestId, const QVariantList& data) {
    if (m_pending.contains(requestId)) {
        PendingQuery q = m_pending.take(requestId);
        q.callback(q.user, requestId, data, nullptr);
    }
}
void QueryManager::onQueryError(int requestId, const QString& error) {
    if (m_pending.contains(requestId)) {
        PendingQuery q = m_pending.take(requestId);
        q.callback(q.user, requestId, {} , error.toUtf8());
    }
}
void QueryManager::onConnectionSuccess(){

}
void QueryManager::onConnectionFailed(const QString &error){

}


QueryManager::QueryManager() {
    m_dbThread = new QThread(this);
    m_dbWorker = new DatabaseWorker();
    m_dbWorker->moveToThread(m_dbThread);

    connect(m_dbWorker, &DatabaseWorker::queryFinished, this, &QueryManager::onQueryFinished);
    connect(m_dbWorker, &DatabaseWorker::queryError, this, &QueryManager::onQueryError);
    connect(m_dbWorker, &DatabaseWorker::connectionSuccess, this, &QueryManager::onConnectionSuccess);
    connect(m_dbWorker, &DatabaseWorker::connectionFailed, this, &QueryManager::onConnectionFailed);

    m_dbThread->start();
    // Сносим все соединения если уже вышли из программы
    connect(qApp, &QCoreApplication::aboutToQuit, this, &QueryManager::shutdown);
}
QueryManager::~QueryManager() {
    shutdown();
    delete m_dbWorker;
}

void QueryManager::closeAsyncConnections(){
    if (m_dbThread && m_dbThread->isRunning()) {
        QMetaObject::invokeMethod(m_dbWorker, "closeAllConnections", Qt::BlockingQueuedConnection);
    }
}

void QueryManager::shutdown() {
    // Защита от повторного вызова (например, из aboutToQuit и из деструктора)
    static bool isShutdown = false;
    if (isShutdown) return;
    isShutdown = true;

    if (m_dbThread && m_dbThread->isRunning()) {
        // 1. Закрываем соединения внутри потока воркера
        // Используем BlockingQueuedConnection, чтобы дождаться закрытия
        QMetaObject::invokeMethod(m_dbWorker, "closeAllConnections", Qt::BlockingQueuedConnection);

        // 2. Останавливаем поток
        m_dbThread->quit();

        // 3. Ждем завершения
        if (!m_dbThread->wait(5000)) {
            qWarning() << "КРИТИЧЕСКАЯ ОШИБКА: Поток БД не завершился за 5 секунд!";
            m_dbThread->terminate(); // Крайняя мера
            m_dbThread->wait();      // Ждем, пока terminate сработает
        }
    }
}