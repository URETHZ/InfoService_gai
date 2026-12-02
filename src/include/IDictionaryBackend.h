#ifndef IDICTIONARYBACKEND_H
#define IDICTIONARYBACKEND_H

#include <QObject>
#include <QString>
#include <QHash>
#include <QtQml/qqmlregistration.h>
#include <QAbstractItemModel>
#include "moduleAPI.h"
#include "defenitions.h"
#include "sqlGuard.h"

// контракт для .dll модулей, реализущих работу со справочниками
class IDictionaryBackend : public QObject {
    Q_OBJECT
    Q_PROPERTY(QAbstractItemModel *model READ model CONSTANT)
    Q_PROPERTY(bool canSelect READ canSelect CONSTANT)
    Q_PROPERTY(bool canAdd    READ canAdd    CONSTANT)
    Q_PROPERTY(bool canEdit   READ canEdit   CONSTANT)
    Q_PROPERTY(bool canDelete READ canDelete CONSTANT)
    Q_PROPERTY(QString lastError READ lastError NOTIFY errorOccurred)

public:
    Context& getContext() { return context; }
    IDictionaryBackend(Context ctx) { context=ctx; }
    virtual QAbstractItemModel *model() const = 0;
    bool canSelect() const {
        return (context.userRights & 1 ) != 0;
    }
    bool canAdd() const {
        return (context.userRights & 2 ) != 0;
    }
    bool canEdit() const {
        return (context.userRights & 4 ) != 0;
    }
    bool canDelete() const {
        return (context.userRights & 8 ) != 0;
    }
    // Загружает таблицу. Пустой sql - запрос модуля по умолчанию,
    // иначе выполняется переданный SELECT
    Q_INVOKABLE virtual void loadData(const QString &sql = QString()) = 0;

    // Пользовательский запрос: определяет тип, проверяет права по маске (R=1, W=2, E=4, D=8)
    // и сам обновляет таблицу: SELECT - по своему запросу, остальные - loadData() по умолчанию.
    // Результат (текст ошибки или пусто) приходит через lastError
    Q_INVOKABLE void executeUserQuery(const QString &sql) {
        const QString text = sql.trimmed();
        if (text.isEmpty()) {
            setError(QStringLiteral("Запрос пуст"));
            return;
        }
        if (SqlGuard::hasMultipleStatements(text)) {
            setError(QStringLiteral("Допускается только один запрос за раз"));
            return;
        }

        int neededRight = 0;
        QString typeName;
        const SqlGuard::QueryType type = SqlGuard::detectQueryType(text);
        switch (type) {
        case SqlGuard::QueryType::Select: neededRight = 1; typeName = QStringLiteral("SELECT"); break;
        case SqlGuard::QueryType::Insert: neededRight = 2; typeName = QStringLiteral("INSERT"); break;
        case SqlGuard::QueryType::Update: neededRight = 4; typeName = QStringLiteral("UPDATE"); break;
        case SqlGuard::QueryType::Delete: neededRight = 8; typeName = QStringLiteral("DELETE"); break;
        default:
            setError(QStringLiteral("Допустимы только SELECT, INSERT, UPDATE и DELETE"));
            return;
        }
        if ((context.userRights & neededRight) == 0) {
            setError(QStringLiteral("Недостаточно прав для выполнения ") + typeName);
            return;
        }

        if (type == SqlGuard::QueryType::Select) {
            loadData(text); // таблица покажет результат именно этого запроса
            return;
        }

        QVariantMap params;
        const QByteArray utf8 = text.toUtf8();
        const int id = context.executeQuery(this, utf8.constData(), &params,
                                            &IDictionaryBackend::userModifyCallback, MAINSCHEMA);
        if (id == -1)
            setError(QStringLiteral("Не удалось отправить запрос"));
    }

    Q_INVOKABLE virtual bool addRow(const QVariantMap &values) = 0;
    Q_INVOKABLE virtual bool editRow(int row, const QVariantMap &values) = 0;
    Q_INVOKABLE virtual bool removeRow(int row) = 0;

    QString lastError() const { return m_lastError; }

    void setError(const QString &error) {
        m_lastError = error;
        emit errorOccurred();
    }

    // Успешная операция: сбрасывает прошлую ошибку (в интерфейсе тогда показывается OK)
    void clearError() {
        if (m_lastError.isEmpty())
            return;
        m_lastError.clear();
        emit errorOccurred();
    }

signals:
    void errorOccurred();
private:
    // INSERT/UPDATE/DELETE выполнен: перезагружаем таблицу запросом по умолчанию
    static void userModifyCallback(void *user, int, const QVariantList &, const char *error) {
        IDictionaryBackend *self = static_cast<IDictionaryBackend *>(user);
        if (error)
            self->setError(QString::fromUtf8(error));
        else
            self->loadData(); // при успехе сам сбросит ошибку
    }

    QString m_lastError = "";
    Context context;
};

#endif // IDICTIONARYBACKEND_H
