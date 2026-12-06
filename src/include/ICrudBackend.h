#ifndef ICRUDBACKEND_H
#define ICRUDBACKEND_H

#include <QObject>
#include <QString>
#include "IBackend.h"

// контракт для .dll модулей, реализущих работу со справочниками
class ICrudBackend : public IBackend {
Q_OBJECT
public:
    ICrudBackend(Context ctx) : IBackend(ctx) {}

    Q_INVOKABLE virtual bool addRow(const QVariantMap &values) = 0;
    Q_INVOKABLE virtual bool editRow(int row, const QVariantMap &values) = 0;
    Q_INVOKABLE virtual bool removeRow(int row) = 0;

    // INSERT/UPDATE/DELETE выполнен: перезагружаем таблицу запросом по умолчанию
    static void userModifyCallback(void *user, int, const QVariantList &, const char *error) {
        ICrudBackend *self = static_cast<ICrudBackend *>(user);
        if (error)
            self->setError(QString::fromUtf8(error));
        else
            self->loadData(); // при успехе сам сбросит ошибку
    }
    static void selectCallback(void* user, int requestId, const QVariantList &rows, const char* error) {
        ICrudBackend* self = static_cast<ICrudBackend*>(user);
        if (!error) {
            self->setModelData(rows);
            self->clearError();
        } else {
            self->setError(error);
        }
    }

    static void modifyCallback(void* user, int requestId, const QVariantList &rows, const char* error) {
        ICrudBackend* self = static_cast<ICrudBackend*>(user);
        if (!error) {
            self->loadData();
        } else {
            self->setError(error);
        }
    }
    void virtual setModelData(const QVariantList &rows) = 0;
};
#endif // ICRUDBACKEND_H