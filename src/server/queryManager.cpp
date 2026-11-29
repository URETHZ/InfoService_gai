#include <QThread>
#include <QCoreApplication>
#include "queryManager.h"

QHash<QString, QPair<QString, QString>> credentials {
    { "auth_role",      { "gai_app_role",      "h4fr1sdpcg4s33" } },
    { "main_app_role",  { "main_schema_user",         "ahahahahahahah" } }
};

int QueryManager::execute(const QString& role, const QString& sql, const QVariantMap& params, ResultFn callback, void* user) {
    int reqId = m_nextRequestId++;

    // 1. Запоминаем коллбэк
    m_pending.insert(reqId, {callback, user});
    // 2. Отправляем в ФОНОВЫЙ поток через invokeMethod (как в Authorization)
    // Передаем роль, чтобы DatabaseWorker знал, какое соединение брать!
    QMetaObject::invokeMethod(m_dbWorker, "executeSelect", Qt::QueuedConnection,
                              Q_ARG(int, reqId),
                              Q_ARG(QString, credentials.value(role).first),
                              Q_ARG(QString, sql),
                              Q_ARG(QVariantMap, params)
                              );

    return reqId;
}

// Когда воркер закончил — вызываем коллбэк В ГЛАВНОМ ПОТОКЕ
void QueryManager::onQueryFinished(int requestId, const QVariantList& data) {
    if (m_pending.contains(requestId)) {
        PendingQuery q = m_pending.take(requestId);
        q.callback(q.user, requestId, data, nullptr);
    }
}

QueryManager::QueryManager() {
    m_dbThread = new QThread(this);
    m_dbWorker = new DatabaseWorker();
    m_dbWorker->moveToThread(m_dbThread);

    connect(m_dbWorker, &DatabaseWorker::queryFinished, this, &QueryManager::onQueryFinished);
    connect(m_dbWorker, &DatabaseWorker::queryError, this, &QueryManager::onQueryError);
    connect(m_dbWorker, &DatabaseWorker::connectionSuccess, this, &QueryManager::onConnectionSuccess);
    connect(m_dbWorker, &DatabaseWorker::connectionFailed, this, &QueryManager::onConnectionFailed);
    // Безопасное удаление воркера при завершении потока
    connect(m_dbThread, &QThread::finished, m_dbWorker, &QObject::deleteLater);
    // Сносим все соединения если уже вышли из программы
    connect(qApp, &QCoreApplication::aboutToQuit, this, &QueryManager::shutdown);
}

void QueryManager::shutdown() {
    if (!m_dbThread->isRunning())
        return;

    m_dbThread->quit();
    if (!m_dbThread->wait(6000))
        qWarning() << "DB thread did not stop in time";
}