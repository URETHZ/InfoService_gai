#include "carsBackend.h"
#include "ownersCommon.h"
#include "moduleAPI.h"
#include "IOwnerBackend.h"

using namespace OwnersSql;

CarsBackend::CarsBackend(Context ctx)
    : ICrudBackend(ctx),
    m_model(std::make_unique<TableModel>()),
    m_brands(std::make_unique<TableModel>()),
    m_models(std::make_unique<TableModel>())
{
    // Используем carsColumns() из IOwnerBackend для единообразия
    m_model->setColumnOrder(IOwnerBackend::carsColumns());
    m_model->setHiddenColumns({
        QStringLiteral("id_Модели"),
        QStringLiteral("id_Владельца"),
        QStringLiteral("id_ФизЛица"),
        QStringLiteral("id_ЮрЛица")
    });

    m_brands->setColumnOrder({ QStringLiteral("id"), QStringLiteral("Название") });
    m_models->setColumnOrder({ QStringLiteral("id"), QStringLiteral("Название"), QStringLiteral("id_Марки") });
}

QString CarsBackend::carsSelectSql()
{
    // Переиспользуем ownerCarsSelect() из IOwnerBackend и добавляем владельца
    return IOwnerBackend::ownerCarsSelect() + QString::fromUtf8(R"sql(
        LEFT JOIN maindatabase."ВладельцыАвто" va ON va."id_Владельца" = a."id_Владельца"
        LEFT JOIN maindatabase."Физическое_лицо" p ON p.id = va."id_ФизЛица"
        LEFT JOIN maindatabase."ВладельцыАвто" vc ON vc."id_Владельца" = a."id_Владельца"
        LEFT JOIN maindatabase."Юридическое_лицо" c ON c.id = vc."id_ЮрЛица"
    )sql");
}

void CarsBackend::loadData(int ownerId)
{
    if (!canSelect()) {
        setError(QStringLiteral("Недостаточно прав для чтения"));
        return;
    }

    QString sql = carsSelectSql();
    QVariantMap params;

    if (ownerId > 0) {
        sql += QStringLiteral(" WHERE a.\"id_Владельца\" = :ownerId");
        params.insert(QStringLiteral(":ownerId"), ownerId);
    }

    sql += QStringLiteral(" ORDER BY a.\"Гос_номер\"");

    const QByteArray utf8 = sql.toUtf8();
    const int id = getContext().executeQuery(this, utf8.constData(), &params,
                                             &ICrudBackend::selectCallback, MAINSCHEMA);
    if (id == -1)
        setError(QStringLiteral("Не удалось отправить запрос"));
}

bool CarsBackend::run(const QString &sql, const QVariantMap &params)
{
    const QByteArray utf8 = sql.toUtf8();
    const int id = getContext().executeQuery(this, utf8.constData(), &params,
                                             &ICrudBackend::modifyCallback, MAINSCHEMA);
    if (id == -1) {
        setError(QStringLiteral("Не удалось отправить запрос"));
        return false;
    }
    return true;
}

bool CarsBackend::addRow(const QVariantMap &values)
{
    if (!canAdd()) {
        setError(QStringLiteral("Недостаточно прав для добавления"));
        return false;
    }

    const QString plate = values.value(QStringLiteral("Гос. номер")).toString().trimmed().toUpper();
    if (plate.isEmpty()) {
        setError(QStringLiteral("Не заполнено поле: Гос. номер"));
        return false;
    }

    const int modelId = values.value(QStringLiteral("id_Модели")).toInt();
    if (modelId <= 0) {
        setError(QStringLiteral("Не выбрана модель автомобиля"));
        return false;
    }

    SqlParams p;
    const QString plateParam = p.add(plate);
    const QString modelParam = p.add(modelId);
    const QString typeParam = p.add(values.value(QStringLiteral("Тип ТС")).toString().trimmed());
    const QString colorParam = p.add(values.value(QStringLiteral("Цвет")).toString().trimmed());
    const QString yearParam = p.add(values.value(QStringLiteral("Год выпуска")).toInt());
    const QString wheelParam = p.add(values.value(QStringLiteral("Руль")).toString().trimmed());
    const QString engineVolParam = p.add(values.value(QStringLiteral("Объём двигателя")).toDouble());
    const QString powerParam = p.add(values.value(QStringLiteral("Мощность")).toInt());
    const QString engineNumParam = p.add(values.value(QStringLiteral("Номер двигателя")).toString().trimmed());
    const QString vinParam = p.add(values.value(QStringLiteral("VIN")).toString().trimmed());

    // Дата: если пустая — используем nullText() вместо QVariant(QMetaType::QString)
    QString dateParam;
    QString dateIso;
    if (parseDate(values.value(QStringLiteral("Дата постановки на учёт")), dateIso)) {
        dateParam = QStringLiteral("CAST(%1 AS date)").arg(p.add(dateIso));
    } else {
        dateParam = QStringLiteral("CAST(%1 AS date)").arg(p.add(nullText()));
    }

    const QString sql = QStringLiteral(
                            "INSERT INTO maindatabase.\"Автомобиль\" "
                            "(\"Гос_номер\", \"id_Модели\", \"Тип\", \"Цвет\", \"Год_выпуска\", \"Руль\", "
                            "\"Объем_двигателя\", \"Мощность_двигателя\", \"Номер_двигателя\", \"Номер_кузова\", \"Дата_постановки_на_учет\") "
                            "VALUES (%1, %2, %3, %4, %5, %6, %7, %8, %9, %10, %11)")
                            .arg(plateParam, modelParam, typeParam, colorParam, yearParam, wheelParam,
                                 engineVolParam, powerParam, engineNumParam, vinParam, dateParam);

    return run(sql, p.map);
}

bool CarsBackend::editRow(int row, const QVariantMap &values)
{
    if (!canEdit()) {
        setError(QStringLiteral("Недостаточно прав для изменения"));
        return false;
    }

    QStringList sets;
    SqlParams p;

    if (values.contains(QStringLiteral("Гос. номер"))) {
        const QString plate = values.value(QStringLiteral("Гос. номер")).toString().trimmed().toUpper();
        if (plate.isEmpty()) {
            setError(QStringLiteral("Не заполнено поле: Гос. номер"));
            return false;
        }
        sets << QStringLiteral("\"Гос_номер\" = ") + p.add(plate);
    }

    if (values.contains(QStringLiteral("id_Модели"))) {
        const int modelId = values.value(QStringLiteral("id_Модели")).toInt();
        if (modelId <= 0) {
            setError(QStringLiteral("Не выбрана модель автомобиля"));
            return false;
        }
        sets << QStringLiteral("\"id_Модели\" = ") + p.add(modelId);
    }

    if (values.contains(QStringLiteral("Тип ТС")))
        sets << QStringLiteral("\"Тип\" = ") + p.add(values.value(QStringLiteral("Тип ТС")).toString().trimmed());

    if (values.contains(QStringLiteral("Цвет")))
        sets << QStringLiteral("\"Цвет\" = ") + p.add(values.value(QStringLiteral("Цвет")).toString().trimmed());

    if (values.contains(QStringLiteral("Год выпуска")))
        sets << QStringLiteral("\"Год_выпуска\" = ") + p.add(values.value(QStringLiteral("Год выпуска")).toInt());

    if (values.contains(QStringLiteral("Руль")))
        sets << QStringLiteral("\"Руль\" = ") + p.add(values.value(QStringLiteral("Руль")).toString().trimmed());

    if (values.contains(QStringLiteral("Объём двигателя")))
        sets << QStringLiteral("\"Объем_двигателя\" = ") + p.add(values.value(QStringLiteral("Объём двигателя")).toDouble());

    if (values.contains(QStringLiteral("Мощность")))
        sets << QStringLiteral("\"Мощность_двигателя\" = ") + p.add(values.value(QStringLiteral("Мощность")).toInt());

    if (values.contains(QStringLiteral("Номер двигателя")))
        sets << QStringLiteral("\"Номер_двигателя\" = ") + p.add(values.value(QStringLiteral("Номер двигателя")).toString().trimmed());

    if (values.contains(QStringLiteral("VIN")))
        sets << QStringLiteral("\"Номер_кузова\" = ") + p.add(values.value(QStringLiteral("VIN")).toString().trimmed());

    if (values.contains(QStringLiteral("Дата постановки на учёт"))) {
        QString dateIso;
        if (parseDate(values.value(QStringLiteral("Дата постановки на учёт")), dateIso)) {
            sets << QStringLiteral("\"Дата_постановки_на_учет\" = CAST(") + p.add(dateIso) + QStringLiteral(" AS date)");
        }
    }

    if (sets.isEmpty()) {
        setError(QStringLiteral("Нет изменений для сохранения"));
        return false;
    }

    const QString idParam = p.add(row);
    const QString sql = QStringLiteral("UPDATE maindatabase.\"Автомобиль\" SET %1 WHERE id = %2")
                            .arg(sets.join(QStringLiteral(", ")), idParam);

    return run(sql, p.map);
}

bool CarsBackend::removeRow(int row)
{
    if (!canDelete()) {
        setError(QStringLiteral("Недостаточно прав для удаления"));
        return false;
    }

    SqlParams p;
    const QString idParam = p.add(row);
    const QString sql = QStringLiteral("DELETE FROM maindatabase.\"Автомобиль\" WHERE id = %1").arg(idParam);

    return run(sql, p.map);
}

void CarsBackend::loadBrands()
{
    if (!canSelect()) {
        setError(QStringLiteral("Недостаточно прав для чтения"));
        return;
    }

    QVariantMap params;
    const QByteArray sql = QByteArrayLiteral("SELECT id, \"Название\" FROM maindatabase.\"Марка\" ORDER BY \"Название\"");
    const int id = getContext().executeQuery(this, sql.constData(), &params,
                                             &CarsBackend::loadBrandsCallback, MAINSCHEMA);
    if (id == -1)
        setError(QStringLiteral("Не удалось отправить запрос"));
}

void CarsBackend::loadBrandsCallback(void *user, int, const QVariantList &rows, const char *error)
{
    CarsBackend *self = static_cast<CarsBackend *>(user);
    if (error) {
        self->setError(QString::fromUtf8(error));
        return;
    }
    self->m_brands->setData(rows);
    emit self->brandsLoaded();
}

void CarsBackend::loadModels(int brandId)
{
    if (!canSelect()) {
        setError(QStringLiteral("Недостаточно прав для чтения"));
        return;
    }

    QVariantMap params;
    QString sql = QStringLiteral("SELECT id, \"Название\", \"id_Марки\" FROM maindatabase.\"Модель\"");

    if (brandId > 0) {
        sql += QStringLiteral(" WHERE \"id_Марки\" = :brandId");
        params.insert(QStringLiteral(":brandId"), brandId);
    }

    sql += QStringLiteral(" ORDER BY \"Название\"");

    const QByteArray utf8 = sql.toUtf8();
    const int id = getContext().executeQuery(this, utf8.constData(), &params,
                                             &CarsBackend::loadModelsCallback, MAINSCHEMA);
    if (id == -1)
        setError(QStringLiteral("Не удалось отправить запрос"));
}

void CarsBackend::loadModelsCallback(void *user, int, const QVariantList &rows, const char *error)
{
    CarsBackend *self = static_cast<CarsBackend *>(user);
    if (error) {
        self->setError(QString::fromUtf8(error));
        return;
    }
    self->m_models->setData(rows);
    emit self->modelsLoaded();
}


// Фабрика для меню: systemval.menu.func_name = 'Cars'
MODULE_EXPORT void *Cars(Context ctx)
{
    return static_cast<void *>(new CarsBackend(ctx));
}