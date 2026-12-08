//#include "moduleAPI.h"
#include "ICrudBackend.h"
#include <QVariant>
#include "tableModel.h"

MODULE_EXPORT int moduleApiVersion()
{
    return MODULE_API_VERSION;
}

class ReferenceModule : public ICrudBackend {

public:
    ReferenceModule(Context ctx, const QString& tableName)
        : ICrudBackend(ctx), m_tableName(tableName), m_model(std::make_unique<TableModel>()) { }

    QAbstractItemModel* model() const override {
        return m_model.get();
    }

    // Название справочника для заголовка и имени файла при выгрузке: «Категория_ВУ» -> «Категория ВУ»
    QString title() const override {
        QString t = m_tableName;
        t.replace(QLatin1Char('_'), QLatin1Char(' '));
        return t;
    }

    Q_INVOKABLE bool addRow(const QVariantMap &values) override {
        QString insertStr = QString("INSERT INTO maindatabase.%1 (Название) VALUES (:value);").arg(m_tableName);
        QVariantMap params;
        params.insert(":value", values.value("Название"));

        QByteArray sqlUtf8 = insertStr.toUtf8();
        int id = getContext().executeQuery(this, sqlUtf8.constData(), &params, &ICrudBackend::modifyCallback, MAINSCHEMA);
        return (id != -1);
    }

    Q_INVOKABLE bool editRow(int row, const QVariantMap &values) override {
        QString updateStr = QString("UPDATE maindatabase.%1 SET Название = :value WHERE id = :term").arg(m_tableName);
        QVariantMap params;
        params.insert(":value", values.value("Название"));
        params.insert(":term", row);

        QByteArray sqlUtf8 = updateStr.toUtf8();
        int id = getContext().executeQuery(this, sqlUtf8.constData(), &params, &ICrudBackend::modifyCallback, MAINSCHEMA);
        return (id != -1);
    }

    Q_INVOKABLE bool removeRow(int row) override {
        QString deleteStr = QString("DELETE FROM maindatabase.%1 WHERE id = :term").arg(m_tableName);
        QVariantMap params;
        params.insert(":term", row);

        QByteArray sqlUtf8 = deleteStr.toUtf8();
        int id = getContext().executeQuery(this, sqlUtf8.constData(), &params, &ICrudBackend::modifyCallback, MAINSCHEMA);
        return (id != -1);
    }

    Q_INVOKABLE void loadData(const QString &userSql = QString()) override {
        // Пустой запрос - таблица справочника целиком, иначе пользовательский SELECT
        QString sql = userSql.isEmpty()
                          ? QString("SELECT id, Название FROM maindatabase.%1 ORDER BY id").arg(m_tableName)
                          : userSql;
        QVariantMap params;

        QByteArray sqlUtf8 = sql.toUtf8();
        getContext().executeQuery(this, sqlUtf8.constData(), &params, &ReferenceModule::selectCallback, MAINSCHEMA);
    }

    void setModelData(const QVariantList &rows) override {
        m_model->setData(rows);
    }

private:
    QString m_tableName;
    std::unique_ptr<TableModel> m_model;
};

MODULE_EXPORT void* City(Context ctx) {
    return static_cast<void*>(new ReferenceModule(ctx, "Город"));
}

MODULE_EXPORT void* Department(Context ctx) {
    return static_cast<void*>(new ReferenceModule(ctx, "Отдел"));
}

MODULE_EXPORT void* Street(Context ctx) {
    return static_cast<void*>(new ReferenceModule(ctx, "Улица"));
}
MODULE_EXPORT void* Brand(Context ctx) {
    return static_cast<void*>(new ReferenceModule(ctx, "Марка"));
}
MODULE_EXPORT void* Model(Context ctx) {
    return static_cast<void*>(new ReferenceModule(ctx, "Модель"));
}
MODULE_EXPORT void* LicenseCategory(Context ctx) {
    return static_cast<void*>(new ReferenceModule(ctx, "Категория_ВУ"));
}