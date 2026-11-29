#ifndef QUERYMANAGER_H
#define QUERYMANAGER_H

#include <QHash>
#include <QObject>
#include <QString>
#include <QVariantList>
#include <QVariantMap>
#include <qsqlerror.h>
#include <QSqlRecord>
#include "moduleAPI.h"
#include "databaseWorker.h"

class QueryManager : public QObject {
    Q_OBJECT
public:
    static QueryManager& instance();

    // Метод, который вызывают и DLL, и Authorization
    int execute(const QString& role, const QString& sql, const QVariantMap& params, ResultFn callback, void* user);

private:
    QueryManager();
    void shutdown();
    QThread* m_dbThread;
    DatabaseWorker* m_dbWorker;

    struct PendingQuery {
        ResultFn callback;
        void* user;
    };
    QHash<int, PendingQuery> m_pending;
    int m_nextRequestId = 1;

private slots:
    void onQueryFinished(int requestId, const QVariantList& data);
    void onQueryError(int requestId, const QString& error);
    void onConnectionSuccess();
    void onConnectionFailed(const QString &error);
};

#endif // QUERYMANAGER_H
