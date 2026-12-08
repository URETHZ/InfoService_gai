#ifndef THEFTSBACKEND_H
#define THEFTSBACKEND_H

#include <memory>
#include "ICrudBackend.h"
#include "tableModel.h"

// Раздел «Угоны». Ключ записи - числовой id таблицы maindatabase."Угон".
class TheftsBackend : public ICrudBackend {
    Q_OBJECT
public:
    explicit TheftsBackend(Context ctx);

    QAbstractItemModel *model() const override { return m_model.get(); }
    QString title() const override { return tr("Угоны"); }

    void loadData(const QString &userSql = QString()) override;

    Q_INVOKABLE bool addRow(const QVariantMap &values) override;
    Q_INVOKABLE bool editRow(int row, const QVariantMap &values) override;
    Q_INVOKABLE bool removeRow(int row) override;

    Q_INVOKABLE void loadActive();
    Q_INVOKABLE void loadAll();

    Q_PROPERTY(QAbstractItemModel *carsModel READ carsModel CONSTANT)
    QAbstractItemModel *carsModel() const { return m_cars.get(); }
    Q_INVOKABLE void loadCars();


    Q_PROPERTY(QAbstractItemModel *carsSearchModel READ carsSearchModel CONSTANT)
    QAbstractItemModel *carsSearchModel() const { return m_carsSearch.get(); }
    Q_INVOKABLE void searchCars(const QString &text);

signals:
    void carsLoaded();
    void carsSearchLoaded();
private:
    std::unique_ptr<TableModel> m_carsSearch;
    static void carsSearchCallback(void *user, int, const QVariantList &rows, const char *error);
    void setModelData(const QVariantList &rows) override { m_model->setData(rows); }
    bool run(const QString &sql, const QVariantMap &params);
    QString theftsSelectSql() const;
    std::unique_ptr<TableModel> m_model;
    std::unique_ptr<TableModel> m_cars;
    static void loadCarsCallback(void *user, int, const QVariantList &rows, const char *error);


};

#endif // THEFTSBACKEND_H