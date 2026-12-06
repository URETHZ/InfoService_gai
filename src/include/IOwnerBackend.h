#ifndef IOWNERBACKEND_H
#define IOWNERBACKEND_H

#include <memory>
#include <QString>
#include <QStringList>
#include <QVariantMap>
#include "ICrudBackend.h"
#include "tableModel.h"

// Контракт для .dll модулей, работающих с владельцами ТС (физические и юридические лица).
// К CRUD из ICrudBackend добавляется «таблица автомобилей владельца»:
//   - loadCars(ownerId) загружает машины выбранного лица в carsModel
//     (ownerId - id строки из главной таблицы: Физическое_лицо.id или Юридическое_лицо.id);
//   - загрузка асинхронная: когда данные пришли, приходит сигнал carsLoaded(),
//     при ошибке - carsErrorChanged() и текст в carsError.
// Как именно найти машины (напрямую или через промежуточную таблицу), решает наследник
// в carsSql(): запрос должен принимать параметр :id и строиться на ownerCarsSelect().
//
// Главная таблица владельцев содержит названия из справочников (Город, Улица) вместо внешних
// ключей, а сами ключи (id_Города, id_Улицы, id_Владельца) лежат в скрытых столбцах модели:
// их можно получить из QML через model.value(row, "id_Города").
class IOwnerBackend : public ICrudBackend {
    Q_OBJECT
    Q_PROPERTY(QAbstractItemModel *carsModel READ carsModel CONSTANT)
    Q_PROPERTY(QString carsError READ carsError NOTIFY carsErrorChanged)
    Q_PROPERTY(int carsOwnerId READ carsOwnerId NOTIFY carsLoaded)
public:
    explicit IOwnerBackend(Context ctx)
        : ICrudBackend(ctx), m_cars(std::make_unique<TableModel>()) {
        m_cars->setColumnOrder(carsColumns());
    }

    QAbstractItemModel *carsModel() const { return m_cars.get(); }
    QString carsError() const { return m_carsError; }
    int carsOwnerId() const { return m_carsOwnerId; }

    // Автомобили лица с указанным id. Результат - в carsModel
    Q_INVOKABLE void loadCars(int ownerId) {
        if (!canSelect()) {
            setCarsError(QStringLiteral("Недостаточно прав для чтения"));
            return;
        }
        m_carsOwnerId = ownerId;
        QVariantMap params;
        params.insert(QStringLiteral(":id"), ownerId);
        const QByteArray sql = carsSql().toUtf8();
        const int req = getContext().executeQuery(this, sql.constData(), &params,
                                                  &IOwnerBackend::carsCallback, MAINSCHEMA);
        if (req == -1)
            setCarsError(QStringLiteral("Не удалось отправить запрос"));
    }

    // Очищает таблицу автомобилей (например, при закрытии карточки)
    Q_INVOKABLE void clearCars() {
        m_carsOwnerId = -1;
        m_cars->setData(QVariantList());
        setCarsError(QString());
    }

    // Порядок столбцов таблицы автомобилей (QVariantMap порядок не хранит)
    static QStringList carsColumns() {
        return {
            QStringLiteral("Гос. номер"),
            QStringLiteral("Марка"),
            QStringLiteral("Модель"),
            QStringLiteral("Тип ТС"),
            QStringLiteral("Цвет"),
            QStringLiteral("Год выпуска"),
            QStringLiteral("Руль"),
            QStringLiteral("Объём двигателя"),
            QStringLiteral("Мощность"),
            QStringLiteral("Номер двигателя"),
            QStringLiteral("VIN"),
            QStringLiteral("Дата постановки на учёт")
        };
    }

    // Общая часть запроса автомобилей: столбцы (имена - как в carsColumns()) и справочники
    // Марка/Модель. Наследник дописывает к ней WHERE с параметром :id
    static QString ownerCarsSelect() {
        return QString::fromUtf8(R"sql(
SELECT a."Гос_номер"          AS "Гос. номер",
       br."Название"          AS "Марка",
       mo."Название"          AS "Модель",
       a."Тип"                AS "Тип ТС",
       a."Цвет"               AS "Цвет",
       a."Год_выпуска"        AS "Год выпуска",
       a."Руль"               AS "Руль",
       a."Объем_двигателя"    AS "Объём двигателя",
       a."Мощность_двигателя" AS "Мощность",
       a."Номер_двигателя"    AS "Номер двигателя",
       a."Номер_кузова"       AS "VIN",
       to_char(a."Дата_постановки_на_учет", 'DD.MM.YYYY') AS "Дата постановки на учёт"
FROM maindatabase."Автомобиль" a
LEFT JOIN maindatabase."Модель" mo ON mo.id = a."id_Модели"
LEFT JOIN maindatabase."Марка" br  ON br.id = mo."id_Марки"
)sql");
    }

signals:
    void carsLoaded();
    void carsErrorChanged();

protected:
    // Полный запрос автомобилей владельца с параметром :id (id строки главной таблицы)
    virtual QString carsSql() const = 0;

    void setCarsError(const QString &error) {
        if (m_carsError == error)
            return;
        m_carsError = error;
        emit carsErrorChanged();
    }

private:
    static void carsCallback(void *user, int, const QVariantList &rows, const char *error) {
        IOwnerBackend *self = static_cast<IOwnerBackend *>(user);
        if (error) {
            self->setCarsError(QString::fromUtf8(error));
            return;
        }
        self->m_cars->setData(rows);
        self->setCarsError(QString());
        emit self->carsLoaded();
    }

    std::unique_ptr<TableModel> m_cars;
    QString m_carsError;
    int m_carsOwnerId = -1;
};

#endif // IOWNERBACKEND_H
