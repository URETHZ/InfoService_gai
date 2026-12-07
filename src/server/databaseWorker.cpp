#include <QObject>
#include <QString>
#include <QVariantList>
#include <QVariantMap>
#include <qsqlerror.h>
#include <QSqlRecord>
#include "databaseController.h"
#include "databaseWorker.h"
#include <QDebug>

bool DatabaseWorker::initConnection(const QString &role, const QString &password, const QString &ip, int port) {
    bool tryConn = DataBaseController::instance().setNamedConnection(role, password, ip, port);
    if (tryConn) {
        emit DatabaseWorker::connectionSuccess();
        return true;
    } else {
        emit DatabaseWorker::connectionFailed("Не удалось подключиться к серверу БД.");
        return false;
    }
}
// databaseWorker.cpp
void DatabaseWorker::executeQuery(int requestId, const QString &role, const QString &password,
                                  const QString &sql, const QVariantMap &params,
                                  const QString &ip, int port)
{
    if (!initConnection(role, password, ip, port)) {
        emit queryError(requestId, QStringLiteral("Не удается установить cоединение."));
        return;
    }

    QSqlQuery query;
    QSqlError err;
    bool ok = runQuery(role, sql, params, query, err);

    // 26000 / обрывы соединения: PGconn рассогласован, лечим пересозданием и повтором
    if (!ok && isConnectionBroken(err)) {
        DataBaseController::instance().closeConnectionByName(role);
        if (initConnection(role, password, ip, port))
            ok = runQuery(role, sql, params, query, err);
    }

    if (!ok) {
        emit queryError(requestId, err.text());
        return;
    }

    QVariantList result;
    while (query.next()) {
        QVariantMap row;
        const QSqlRecord rec = query.record();
        for (int i = 0; i < rec.count(); ++i)
            row[rec.fieldName(i)] = query.value(i);
        result.append(row);
    }
    emit queryFinished(requestId, result);
}

// Один проход prepare+bind+exec с честной проверкой каждой ступени
bool DatabaseWorker::runQuery(const QString &role, const QString &sql,
                              const QVariantMap &params, QSqlQuery &query, QSqlError &err)
{
    QSqlDatabase db = DataBaseController::instance().getConnectionByName(role);
    if (!db.isOpen()) {
        err = QSqlError(QStringLiteral("Соединение закрыто"), QString(),
                        QSqlError::ConnectionError);
        return false;
    }
    query = QSqlQuery(db);
    if (!query.prepare(sql)) {          // <-- раньше результат терялся
        err = query.lastError();
        return false;
    }
    for (auto it = params.constBegin(); it != params.constEnd(); ++it)
        query.bindValue(it.key(), it.value());
    if (!query.exec()) {
        err = query.lastError();
        return false;
    }
    return true;
}

// Коды, после которых соединение нельзя использовать дальше
bool DatabaseWorker::isConnectionBroken(const QSqlError &err) const
{
    const QString code = err.nativeErrorCode();   // у QPSQL это SQLSTATE
    return code == QLatin1String("26000")   // рассинхрон подготовленных операторов
           || code == QLatin1String("08000")   // обрыв соединения
           || code == QLatin1String("08003")   // соединение не открыто
           || code == QLatin1String("08006")   // сбой соединения
           || code == QLatin1String("57P01")   // admin shutdown
           || code == QLatin1String("57P02");  // crash shutdown
}

void DatabaseWorker::closeConnection(const QString &role) {
    DataBaseController::instance().closeConnectionByName(role);
}
DatabaseWorker::~DatabaseWorker() {
}