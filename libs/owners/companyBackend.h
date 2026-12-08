#ifndef COMPANYBACKEND_H
#define COMPANYBACKEND_H

#include <memory>
#include "IOwnerBackend.h"
#include "tableModel.h"

// Юридические лица: список с CRUD (company.cpp) и автомобили организации (companyCars.cpp).
//
// Главная таблица: id, Название_организации, Аббревиатура, Код_ОК_028_2012, Телефон, Город, Улица,
// Номер_дома, Фамилия_руководителя, Имя_руководителя, Отчество_руководителя.
// Скрытые столбцы модели: id_Города, id_Улицы, id_Владельца (model.value(row, "id_Города")).
//
// Ключи values для addRow/editRow - имена столбцов таблицы (Название_организации, Аббревиатура,
// Код_ОК_028_2012, Телефон, Номер_дома, Фамилия_руководителя, Имя_руководителя,
// Отчество_руководителя), а город и улица задаются так:
//   - id_Города / id_Улицы - id из справочника (приоритетнее);
//   - либо Город / Улица - название, id ищется в справочнике по названию.
// Пустые Телефон и Отчество_руководителя сохраняются как NULL.
// row в editRow/removeRow - значение столбца id (Юридическое_лицо.id).
class CompanyBackend : public IOwnerBackend {
    Q_OBJECT
public:
    explicit CompanyBackend(Context ctx);

    QAbstractItemModel *model() const override { return m_model.get(); }

    bool addRow(const QVariantMap &values) override;
    bool editRow(int row, const QVariantMap &values) override;
    bool removeRow(int row) override;

    // Пустой sql - список юридических лиц по умолчанию, иначе пользовательский SELECT
    void loadData(const QString &userSql = QString()) override;
    void setModelData(const QVariantList &rows) override { m_model->setData(rows); }

protected:
    // Автомобили организации: Автомобиль.id_Владельца = Юридическое_лицо.id_Владельца
    QString carsSql() const override;

private:
    bool run(const QString &sql, const QVariantMap &params);

    std::unique_ptr<TableModel> m_model;


};

#endif // COMPANYBACKEND_H
