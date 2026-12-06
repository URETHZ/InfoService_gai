#include <QVariant>
#include "ICrudBackend.h"
#include "tableModel.h"

class CompanyModel : public ICRUDBackend  {
public:
    CompanyModel(Context ctx, const QString& tableName)
        : ICRUDBackend(ctx), m_tableName(tableName),
        m_model(std::make_unique<TableModel>()) { }

    Q_INVOKABLE bool addRow(const QVariantMap &values) override {
        QString insertStr = QString("INSERT INTO maindatabase.%1 (Название) VALUES (:value);").arg(m_tableName);
        QVariantMap params;
        params.insert(":value", values.value("Название"));

        QByteArray sqlUtf8 = insertStr.toUtf8();
        int id = getContext().executeQuery(this, sqlUtf8.constData(), &params, &CompanyModel::modifyCallback, MAINSCHEMA);
        return (id != -1);
    }

    Q_INVOKABLE bool editRow(int row, const QVariantMap &values) override {
        QString updateStr = QString("UPDATE maindatabase.%1 SET Название = :value WHERE id = :term").arg(m_tableName);
        QVariantMap params;
        params.insert(":value", values.value("Название"));
        params.insert(":term", row);

        QByteArray sqlUtf8 = updateStr.toUtf8();
        int id = getContext().executeQuery(this, sqlUtf8.constData(), &params, &CompanyModel::modifyCallback, MAINSCHEMA);
        return (id != -1);
    }

    Q_INVOKABLE bool removeRow(int row) override {
        QString deleteStr = QString("DELETE FROM maindatabase.%1 WHERE id = :term").arg(m_tableName);
        QVariantMap params;
        params.insert(":term", row);

        QByteArray sqlUtf8 = deleteStr.toUtf8();
        int id = getContext().executeQuery(this, sqlUtf8.constData(), &params, &CompanyModel::modifyCallback, MAINSCHEMA);
        return (id != -1);
    }
private:
    QString m_tableName;
    std::unique_ptr<TableModel> m_model;
};

MODULE_EXPORT void* Company(Context ctx) {
    return static_cast<void*>(new CompanyModel(ctx, "Юридическое_лицо"));
}