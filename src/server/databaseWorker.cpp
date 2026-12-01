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
void DatabaseWorker::executeQuery(int requestId, const QString &role, const QString &password, const QString &sql
                                  , const QVariantMap &params, const QString &ip, int port) {
    if (!DatabaseWorker::initConnection(role, password, ip, port)) {
        emit DatabaseWorker::queryError(requestId, "Не удается установить cоединение.");
        return;
    }
    QSqlDatabase db = DataBaseController::instance().getConnectionByName(role);
    QSqlQuery query(db);
    query.prepare(sql);

    // Привязываем параметры
    for (auto it = params.constBegin(); it != params.constEnd(); ++it) {
        query.bindValue(it.key(), it.value());
    }

    if (!query.exec()) {
        emit DatabaseWorker::queryError(requestId, query.lastError().text());
        return;
    }

    // Собираем результат в список словарей для передачи в GUI
    QVariantList result;
    while (query.next()) {
        QVariantMap row;
        for (int i = 0; i < query.record().count(); ++i) {
            row[query.record().fieldName(i)] = query.value(i);
        }
        result.append(row);
    }

    emit DatabaseWorker::queryFinished(requestId, result);
}

void DatabaseWorker::closeConnection(const QString &role) {
    DataBaseController::instance().closeConnectionByName(role);
}
DatabaseWorker::~DatabaseWorker() {
    DataBaseController::instance().closeConnectionByName("gai_app_role");
}