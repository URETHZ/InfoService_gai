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
// Таблица: maindatabase."Автомобиль". Первичный ключ - "Гос_номер" (столбца id нет),
// поэтому изменение и удаление идут через editCar()/removeCar() по госномеру,
// а editRow()/removeRow() из ICrudBackend (они принимают int) для авто не применимы.
// Справочники: maindatabase."Марка", maindatabase."Модель"
class CarsBackend : public ICrudBackend {
    Q_OBJECT
    Q_PROPERTY(QAbstractItemModel *model READ model CONSTANT)
    Q_PROPERTY(QAbstractItemModel *brandsModel READ brandsModel CONSTANT)
    Q_PROPERTY(QAbstractItemModel *modelsModel READ modelsModel CONSTANT)

public:
    explicit CarsBackend(Context ctx);

    QString title() const override { return tr("Автомобили"); }

    QAbstractItemModel *model() const override { return m_model.get(); }
    QAbstractItemModel *brandsModel() const { return m_brands.get(); }
    QAbstractItemModel *modelsModel() const { return m_models.get(); }

    // Фильтр по владельцу (Автомобиль.id_Владельца). ownerId <= 0 - все автомобили.
    // Фильтр запоминается: после добавления/изменения/удаления таблица перезагружается с ним же.
    // Сразу загружает список
    Q_INVOKABLE void setOwnerFilter(int ownerId);
    int ownerId() const { return m_ownerId; }

    // Пустой sql - список автомобилей (с учётом фильтра), иначе выполняется переданный SELECT
    Q_INVOKABLE void loadData(const QString &sql = QString()) override;
    void setModelData(const QVariantList &rows) override { m_model->setData(rows); }

    // CRUD. Ключ автомобиля - госномер
    bool addRow(const QVariantMap &values) override;
    Q_INVOKABLE bool editCar(const QString &plate, const QVariantMap &values);
    Q_INVOKABLE bool removeCar(const QString &plate);

    // Контракт ICrudBackend: у автомобиля нет числового id - всегда ошибка
    bool editRow(int row, const QVariantMap &values) override;
    bool removeRow(int row) override;

    // Загрузка справочников Марка и Модель
    Q_INVOKABLE void loadBrands();
    Q_INVOKABLE void loadModels(int brandId = -1);  // -1 = все модели

signals:
    void brandsLoaded();
    void modelsLoaded();

protected:
    // SQL для списка автомобилей (с названиями марки/модели и владельца)
    static QString carsSelectSql();

private:
    bool run(const QString &sql, const QVariantMap &params);

    // Колбэки должны быть static, т.к. ResultFn = void (*)(...)
    static void loadBrandsCallback(void *user, int, const QVariantList &rows, const char *error);
    static void loadModelsCallback(void *user, int, const QVariantList &rows, const char *error);

    std::unique_ptr<TableModel> m_model;
    std::unique_ptr<TableModel> m_brands;
    std::unique_ptr<TableModel> m_models;
    int m_ownerId = -1;
    // --- Подбор и привязка владельца автомобиля ---
    Q_PROPERTY(QAbstractItemModel *ownersModel READ ownersModel CONSTANT)
    Q_PROPERTY(bool ownersBusy READ ownersBusy NOTIFY ownersBusyChanged)

public:
    QAbstractItemModel *ownersModel() const { return m_owners.get(); }
    bool ownersBusy() const { return m_ownersBusy; }

    // legal=true - юрлица, false - физлица; пустой text - первые 50 записей
    Q_INVOKABLE void searchOwners(bool legal, const QString &text);
    // entityId - id записи "Юридическое_лицо" / "Физическое_лицо" (не Владелец.id)
    Q_INVOKABLE bool bindOwner(const QString &plate, bool legal, int entityId);
    Q_INVOKABLE bool clearOwner(const QString &plate);

signals:
    void ownersLoaded();
    void ownersBusyChanged();
    void ownerBound();        // привязка прошла - окно можно закрывать
    void ownerBindFailed();

private:
    static void ownersSearchCallback(void *user, int, const QVariantList &rows, const char *error);
    static void bindOwnerCallback(void *user, int, const QVariantList &rows, const char *error);
    void setOwnersBusy(bool busy);

    std::unique_ptr<TableModel> m_owners;
    bool m_ownersBusy = false;
};

#endif // CARSBACKEND_H
