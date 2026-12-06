#ifndef ICRUDBACKEND_H
#define ICRUDBACKEND_H

#include <QObject>
#include <QString>
#include <QHash>
#include <QtQml/qqmlregistration.h>
#include <QAbstractItemModel>
#include "IBackend.h"

// контракт для .dll модулей, реализущих работу со справочниками
class ICRUDBackend : public IBackend {
    Q_OBJECT
public:
    ICRUDBackend(Context ctx) : IBackend(ctx) {}

    Q_INVOKABLE virtual bool addRow(const QVariantMap &values) = 0;
    Q_INVOKABLE virtual bool editRow(int row, const QVariantMap &values) = 0;
    Q_INVOKABLE virtual bool removeRow(int row) = 0;

private:
    // INSERT/UPDATE/DELETE выполнен: перезагружаем таблицу запросом по умолчанию
    static void userModifyCallback(void *user, int, const QVariantList &, const char *error) {
        ICRUDBackend *self = static_cast<ICRUDBackend *>(user);
        if (error)
            self->setError(QString::fromUtf8(error));
        else
            self->loadData(); // при успехе сам сбросит ошибку
    }
};

#endif // ICRUDBACKEND_H
