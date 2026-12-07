#ifndef DATABASEWORKER_H
#define DATABASEWORKER_H

#include <QObject>
#include <QVariant>
#include <qsqlerror.h>
#include <QSqlRecord>
#include "databaseController.h"

class DatabaseWorker : public QObject {
    Q_OBJECT
public:
    explicit DatabaseWorker(QObject *parent = nullptr) : QObject(parent) {}
    ~DatabaseWorker();
public slots:
    void executeQuery(int requestId, const QString &role, const QString &password, const QString &sql,
                      const QVariantMap &params, const QString &ip, int port);

    void closeConnection(const QString &role);
    void closeAllConnections() {
        DataBaseController::instance().closeThreadConnections();
    }
signals:
    void connectionSuccess();
    void connectionFailed(const QString &error);
    void queryFinished(int requestId, const QVariantList &data);
    void queryError(int requestId, const QString &error);
private:
    bool initConnection(const QString &role, const QString &password, const QString &ip, int port);
    bool runQuery(const QString &role, const QString &sql, const QVariantMap &params,
                  QSqlQuery &query, QSqlError &err);
    bool isConnectionBroken(const QSqlError &err) const;

};
#endif // DATABASEWORKER_H
