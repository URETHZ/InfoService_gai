#ifndef IDICTIONARYBACKEND_H
#define IDICTIONARYBACKEND_H

#include <QObject>
#include <QString>
#include <QHash>
#include <QtQml/qqmlregistration.h>
#include <QAbstractItemModel>
#include "IBackend.h"

// контракт для .dll модулей, реализущих работу со справочниками
class IDictionaryBackend : public IBackend {
    Q_OBJECT
    Q_PROPERTY(QAbstractItemModel *model READ model CONSTANT)
    Q_PROPERTY(bool canSelect READ canSelect CONSTANT)
    Q_PROPERTY(bool canAdd    READ canAdd    CONSTANT)
    Q_PROPERTY(bool canEdit   READ canEdit   CONSTANT)
    Q_PROPERTY(bool canDelete READ canDelete CONSTANT)
    Q_PROPERTY(QString lastError READ lastError NOTIFY errorOccurred)

public:
    IDictionaryBackend(Context ctx) : IBackend(ctx) {}

    Q_INVOKABLE virtual bool addRow(const QVariantMap &values) = 0;
    Q_INVOKABLE virtual bool editRow(int row, const QVariantMap &values) = 0;
    Q_INVOKABLE virtual bool removeRow(int row) = 0;

private:
    // INSERT/UPDATE/DELETE выполнен: перезагружаем таблицу запросом по умолчанию
    static void userModifyCallback(void *user, int, const QVariantList &, const char *error) {
        IDictionaryBackend *self = static_cast<IDictionaryBackend *>(user);
        if (error)
            self->setError(QString::fromUtf8(error));
        else
            self->loadData(); // при успехе сам сбросит ошибку
    }
};

#endif // IDICTIONARYBACKEND_H
