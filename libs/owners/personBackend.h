#ifndef PERSONBACKEND_H
#define PERSONBACKEND_H

#include <memory>
#include "IOwnerBackend.h"
#include "tableModel.h"

// Физические лица: список с CRUD (persons.cpp), автомобили лица через промежуточную таблицу
// ВладельцыАвто (personCars.cpp) и водительские удостоверения (personLicense.cpp).
//
// Главная таблица: id, Фамилия, Имя, Отчество, Серия_паспорта, Номер_паспорта, Кем_выдан,
// Дата_выдачи (паспорта, ДД.ММ.ГГГГ), Телефон, Город, Улица, Номер_дома.
// Скрытые столбцы модели: id_Города, id_Улицы, id_Владельца (model.value(row, "id_Города")).
//
// Ключи values для addRow/editRow - имена столбцов таблицы; город и улица - как у юрлиц:
// id_Города / id_Улицы (приоритетнее) либо Город / Улица по названию.
// Пустые Отчество и Телефон сохраняются как NULL. Дата - Date, ГГГГ-ММ-ДД или ДД.ММ.ГГГГ.
// row в editRow/removeRow - значение столбца id (Физическое_лицо.id).
//
// Жизненный цикл связи лица с владельцем (ВладельцыАвто):
//   addRow    - создаёт Владелец, Физическое_лицо и запись ВладельцыАвто одним запросом;
//   removeRow - удаляет лицо вместе с его ВУ, записью ВладельцыАвто и Владельцем.
//               Пока на лицо записаны автомобили, БД отклонит удаление - сначала detachCar().
class PersonBackend : public IOwnerBackend {
    Q_OBJECT
    // карточка ВУ: таблица удостоверений выбранного лица и справочник категорий
    Q_PROPERTY(QAbstractItemModel *licenseModel READ licenseModel CONSTANT)
    Q_PROPERTY(QAbstractItemModel *categoriesModel READ categoriesModel CONSTANT)
    Q_PROPERTY(QString licenseError READ licenseError NOTIFY licenseErrorChanged)
public:
    explicit PersonBackend(Context ctx);

    QAbstractItemModel *model() const override { return m_model.get(); }
    QAbstractItemModel *licenseModel() const { return m_licenses.get(); }
    QAbstractItemModel *categoriesModel() const { return m_categories.get(); }
    QString licenseError() const { return m_licenseError; }

    bool addRow(const QVariantMap &values) override;
    bool editRow(int row, const QVariantMap &values) override;
    bool removeRow(int row) override;

    // Пустой sql - список физических лиц по умолчанию, иначе пользовательский SELECT
    void loadData(const QString &userSql = QString()) override;
    void setModelData(const QVariantList &rows) override { m_model->setData(rows); }

    // --- автомобили лица (таблица ВладельцыАвто) ---
    // Список автомобилей - loadCars(personId) из IOwnerBackend.
    // Записать автомобиль на лицо (в том числе переоформить с другого владельца)
    Q_INVOKABLE bool attachCar(int personId, const QString &plate);
    // Снять автомобиль с лица (Автомобиль.id_Владельца = NULL)
    Q_INVOKABLE bool detachCar(int personId, const QString &plate);

    // --- водительские удостоверения (карточка поверх интерфейса) ---
    // Загружает ВУ лица: id, Номер_ВУ, Дата_выдачи, Категории ("B, C") -> licenseModel.
    // Готовность - сигнал licensesLoaded(), ошибки - licenseError
    Q_INVOKABLE void loadLicenses(int personId);
    // Справочник категорий (id, Название) -> categoriesModel
    Q_INVOKABLE void loadCategories();
    Q_INVOKABLE void clearLicenses();
    // values: Номер_ВУ, Дата_выдачи, Категории (список названий: ["B", "C"] или строка "B, C").
    // Нужна хотя бы одна категория. После успеха licenseModel перезагружается сам
    Q_INVOKABLE bool addLicense(int personId, const QVariantMap &values);
    // licenseId - значение id из licenseModel. Номер_ВУ и Дата_выдачи обязательны;
    // Категории - если ключ передан, набор категорий заменяется на указанный
    Q_INVOKABLE bool editLicense(int licenseId, const QVariantMap &values);
    Q_INVOKABLE bool removeLicense(int licenseId);
    // Добавляет к ВУ одну категорию (по названию из справочника); если она уже открыта - ничего не меняется
    Q_INVOKABLE bool addLicenseCategory(int licenseId, const QString &category);

signals:
    void licensesLoaded();
    void licenseErrorChanged();

protected:
    // Автомобили лица: через ВладельцыАвто (Физическое_лицо -> Владелец -> Автомобиль)
    QString carsSql() const override;

private:
    bool run(const QString &sql, const QVariantMap &params);
    bool runLicense(const QString &sql, const QVariantMap &params);
    bool runCar(const QString &sql, const QVariantMap &params, int personId);
    void setLicenseError(const QString &error);

    static void licenseSelectCallback(void *user, int, const QVariantList &rows, const char *error);
    static void licenseModifyCallback(void *user, int, const QVariantList &rows, const char *error);
    static void categoriesCallback(void *user, int, const QVariantList &rows, const char *error);
    static void carModifyCallback(void *user, int, const QVariantList &rows, const char *error);

    std::unique_ptr<TableModel> m_model;
    std::unique_ptr<TableModel> m_licenses;
    std::unique_ptr<TableModel> m_categories;
    QString m_licenseError;
    bool m_categoriesLoaded = false;
    int m_licensePerson = -1;   // лицо, чьи ВУ сейчас в licenseModel
    int m_carsPerson = -1;      // лицо, чьи машины перегружаем после attach/detach
};

#endif // PERSONBACKEND_H
