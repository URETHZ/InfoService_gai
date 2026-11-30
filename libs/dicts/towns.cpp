//#include "moduleAPI.h"
#include "IDictionaryBackend.h"
#include "tableModel_Dictionary.h"
#include <QVariant>

MODULE_EXPORT int moduleApiVersion()
{
    return MODULE_API_VERSION;    // значение зашивается при компиляции модуля
}

class CityModule : public IDictionaryBackend {

public:
    CityModule(Context ctx) : IDictionaryBackend(ctx) ,
        m_model(std::make_unique<TableModel_Dictionary>()) { }

    QAbstractItemModel* model() const override {
        return m_model.get();
    }
    Q_INVOKABLE bool addRow(const QVariantMap &values) override {
        const QString insertStr = "INSERT INTO maindatabase.Город (Название) VALUES (:value);";
        QVariantMap params;
        QString val = values.value("Название").toString();
        params.insert(":value", val);

        QByteArray sqlUtf8 = insertStr.toUtf8();

        int id = getContext().executeQuery(this, sqlUtf8.constData(), &params, &CityModule::modifyCallback, MAINSCHEMA);
        return (id != -1);
    }
    Q_INVOKABLE bool editRow(int row, const QVariantMap &values) override {
        const QString updateStr = "UPDATE maindatabase.Город SET Название = :value WHERE id = :term";
        QVariantMap params;
        QString val = values.value("Название").toString();
        params.insert(":value", val);
        params.insert(":term", row);

        QByteArray sqlUtf8 = updateStr.toUtf8();

        int id = getContext().executeQuery(this, sqlUtf8.constData(), &params, &CityModule::modifyCallback, MAINSCHEMA);
        return (id != -1);
    }
    Q_INVOKABLE bool removeRow(int row) override {
        const QString deleteStr = "DELETE FROM maindatabase.Город WHERE id = :term";
        QVariantMap params;
        params.insert(":term", row);

        QByteArray sqlUtf8 = deleteStr.toUtf8();

        int id = getContext().executeQuery(this, sqlUtf8.constData(), &params, &CityModule::modifyCallback, MAINSCHEMA);
        return (id != -1);
    }

    static void selectCallback(void* user, int requestId, const QVariantList &rows, const char* error) {
        CityModule* self = static_cast<CityModule*>(user);
        if (!error) {
            self->setModelData(rows); // Обновляем таблицу
        } else {
            self->setError(error);
        }
    }

    static void modifyCallback(void* user, int requestId, const QVariantList &rows, const char* error) {
        CityModule* self = static_cast<CityModule*>(user);
        if (!error) {
            // Если запрос успешен — перезапрашиваем актуальные данные из БД!
            self->loadData();
        } else {
            self->setError(error);
        }
    }

    Q_INVOKABLE void loadData() override {
        QString sql = "SELECT Название FROM maindatabase.Город ORDER BY id";
        QVariantMap params;

        QByteArray sqlUtf8 = sql.toUtf8();

        getContext().executeQuery(this, sqlUtf8.constData(), &params, &CityModule::selectCallback, MAINSCHEMA);
    }
    void setModelData(const QVariantList &rows) {
        m_model->setData(rows);
    }
private:
    std::unique_ptr<TableModel_Dictionary> m_model;
};

MODULE_EXPORT void* City(Context ctx){
    return static_cast<void*>(new CityModule(ctx));
}

