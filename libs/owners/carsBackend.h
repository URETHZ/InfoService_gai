#ifndef CARSBACKEND_H
#define CARSBACKEND_H

#include <memory>
#include <QString>
#include <QStringList>
#include <QVariantMap>
#include "ICrudBackend.h"
#include "tableModel.h"

// Автомобили: отдельный модуль для просмотра и управления всеми ТС.
// В отличие от IOwnerBackend (который работает с авто конкретного владельца),
// этот класс показывает все автомобили и позволяет фильтровать по владельцу.
//
// Наследуется от ICrudBackend (не от IOwnerBackend), т.к. это самостоятельный модуль.
// Таблица: maindatabase."Автомобиль"
// Справочники: maindatabase."Марка", maindatabase."Модель"
class CarsBackend : public ICrudBackend {
    Q_OBJECT
    Q_PROPERTY(QAbstractItemModel *model READ model CONSTANT)
    Q_PROPERTY(QAbstractItemModel *brandsModel READ brandsModel CONSTANT)
    Q_PROPERTY(QAbstractItemModel *modelsModel READ modelsModel CONSTANT)

public:
    explicit CarsBackend(Context ctx);

    QAbstractItemModel *model() const override { return m_model.get(); }
    QAbstractItemModel *brandsModel() const { return m_brands.get(); }
    QAbstractItemModel *modelsModel() const { return m_models.get(); }

    // Загрузка списка автомобилей. Если ownerId > 0 - фильтр по владельцу
    Q_INVOKABLE void loadData(int ownerId = -1) ;
    Q_INVOKABLE void loadData(const QString &sql) override {}
    void setModelData(const QVariantList &rows) override { m_model->setData(rows); }

    // CRUD
    bool addRow(const QVariantMap &values) override;
    bool editRow(int row, const QVariantMap &values) override;
    bool removeRow(int row) override;

    // Загрузка справочников Марка и Модель
    Q_INVOKABLE void loadBrands();
    Q_INVOKABLE void loadModels(int brandId = -1);  // -1 = все модели

signals:
    void brandsLoaded();
    void modelsLoaded();

protected:
    // SQL для списка автомобилей (с JOIN на справочники и владельца)
    static QString carsSelectSql();

private:
    bool run(const QString &sql, const QVariantMap &params);

    // Колбэки должны быть static, т.к. ResultFn = void (*)(...)
    static void loadBrandsCallback(void *user, int, const QVariantList &rows, const char *error);
    static void loadModelsCallback(void *user, int, const QVariantList &rows, const char *error);

    std::unique_ptr<TableModel> m_model;
    std::unique_ptr<TableModel> m_brands;
    std::unique_ptr<TableModel> m_models;
};

#endif // CARSBACKEND_H