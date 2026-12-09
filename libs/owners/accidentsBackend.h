#ifndef ACCIDENTSBACKEND_H
#define ACCIDENTSBACKEND_H

#include <memory>
#include <QStringList>
#include "ICrudBackend.h"
#include "tableModel.h"

// Раздел «ДТП»: просмотр происшествий и добавление нового вместе с участниками.
// Таблицы: maindatabase."ДТП" (ключ - числовой id) и maindatabase."Участники_ДТП".
// Изменение и удаление в разделе не предусмотрены.
class AccidentsBackend : public ICrudBackend {
    Q_OBJECT

    // Допустимые значения - как в CHECK-ограничениях таблицы "ДТП"
    Q_PROPERTY(QStringList accidentTypes READ accidentTypes CONSTANT)
    Q_PROPERTY(QStringList severities READ severities CONSTANT)

    Q_PROPERTY(QAbstractItemModel *participantsModel READ participantsModel CONSTANT)
    Q_PROPERTY(QAbstractItemModel *carsSearchModel READ carsSearchModel CONSTANT)
    Q_PROPERTY(QAbstractItemModel *citiesModel READ citiesModel CONSTANT)
    Q_PROPERTY(QAbstractItemModel *streetsModel READ streetsModel CONSTANT)
    Q_PROPERTY(QAbstractItemModel *inspectorsModel READ inspectorsModel CONSTANT)

public:
    explicit AccidentsBackend(Context ctx);

    QAbstractItemModel *model() const override { return m_model.get(); }
    QString title() const override { return tr("ДТП"); }

    QStringList accidentTypes() const;
    QStringList severities() const;

    QAbstractItemModel *participantsModel() const { return m_participants.get(); }
    QAbstractItemModel *carsSearchModel() const { return m_carsSearch.get(); }
    QAbstractItemModel *citiesModel() const { return m_cities.get(); }
    QAbstractItemModel *streetsModel() const { return m_streets.get(); }
    QAbstractItemModel *inspectorsModel() const { return m_inspectors.get(); }

    // Пустой sql - список ДТП, иначе выполняется переданный SELECT
    void loadData(const QString &userSql = QString()) override;

    // values: "Дата и время" (ДД.ММ.ГГГГ ЧЧ:ММ), "Тип ДТП", "Степень тяжести",
    // "id_Города", "id_Улицы", "id_Инспектора" (пусто - не указано), "Дом",
    // "Виновник скрылся" (Да/Нет), "Описание", "Участники" (список госномеров)
    Q_INVOKABLE bool addRow(const QVariantMap &values) override;
    Q_INVOKABLE bool editRow(int row, const QVariantMap &values) override;
    Q_INVOKABLE bool removeRow(int row) override;

    // Участники выбранного ДТП (результат - в participantsModel)
    Q_INVOKABLE void loadParticipants(int accidentId);
    Q_INVOKABLE void clearParticipants();

    // Поиск автомобиля для списка участников (госномер / марка / модель)
    Q_INVOKABLE void searchCars(const QString &text);

    // Справочники для полей формы: города, улицы, инспекторы
    Q_INVOKABLE void loadLookups();

signals:
    void participantsLoaded();
    void carsSearchLoaded();
    void citiesLoaded();
    void streetsLoaded();
    void inspectorsLoaded();

private:
    void setModelData(const QVariantList &rows) override { m_model->setData(rows); }
    bool run(const QString &sql, const QVariantMap &params);
    void runLookup(const char *sql, ResultFn callback);
    static QString accidentsSelectSql();

    static void participantsCallback(void *user, int, const QVariantList &rows, const char *error);
    static void carsSearchCallback(void *user, int, const QVariantList &rows, const char *error);
    static void citiesCallback(void *user, int, const QVariantList &rows, const char *error);
    static void streetsCallback(void *user, int, const QVariantList &rows, const char *error);
    static void inspectorsCallback(void *user, int, const QVariantList &rows, const char *error);

    std::unique_ptr<TableModel> m_model;
    std::unique_ptr<TableModel> m_participants;
    std::unique_ptr<TableModel> m_carsSearch;
    std::unique_ptr<TableModel> m_cities;
    std::unique_ptr<TableModel> m_streets;
    std::unique_ptr<TableModel> m_inspectors;
};

#endif // ACCIDENTSBACKEND_H
