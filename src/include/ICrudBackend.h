#ifndef ICRUDBACKEND_H
#define ICRUDBACKEND_H

#include "IBackend.h"

// Контракт для .dll модулей с редактируемой таблицей: к чтению и пользовательским
// запросам из IBackend добавляются добавление, изменение и удаление записи.
// Свойства для QML (model, права, lastError) и executeUserQuery берутся из IBackend
class ICrudBackend : public IBackend {
    Q_OBJECT

public:
    explicit ICrudBackend(Context ctx) : IBackend(ctx) {}

    Q_INVOKABLE virtual bool addRow(const QVariantMap &values) = 0;
    Q_INVOKABLE virtual bool editRow(int id, const QVariantMap &values) = 0;
    Q_INVOKABLE virtual bool removeRow(int id) = 0;
};

#endif // ICRUDBACKEND_H
