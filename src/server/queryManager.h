#ifndef QUERYMANAGER_H
#define QUERYMANAGER_H

#include <QHash>
#include <QObject>
#include <QVariant>
#include <qsqlerror.h>
#include <QSqlRecord>
#include "moduleAPI.h"
#include "databaseWorker.h"

class QueryManager : public QObject {
    Q_OBJECT
public:
    static QueryManager& instance();
    int execute(const QString& role, const QString& sql, const QVariantMap& params,
                ResultFn callback, void* user, const QString& ip, int port);

    void closeAsyncConnections();
private:
    QueryManager();
    ~QueryManager();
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
