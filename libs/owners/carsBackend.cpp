#include "carsBackend.h"
#include "ownersCommon.h"
#include "moduleAPI.h"
#include "IOwnerBackend.h"

using namespace OwnersSql;

namespace {

// Пустая строка -> NULL, иначе обрезанный текст
QVariant textOrNull(const QVariantMap &values, const QString &key)
{
    const QString s = values.value(key).toString().trimmed();
    return s.isEmpty() ? nullText() : QVariant(s);
}

// Число с запятой или точкой ("2,0" -> 2.0)
double toDouble(const QVariant &v)
{
    QString s = v.toString().trimmed();
    s.replace(QLatin1Char(','), QLatin1Char('.'));
    return s.toDouble();
}

// Выражение для id модели: по id_Модели либо по паре Марка + Модель (названия из справочников).
// false - ни того, ни другого в values нет
bool modelIdExpr(const QVariantMap &values, SqlParams &p, QString &expr)
{
    const int modelId = values.value(QStringLiteral("id_Модели")).toInt();
    if (modelId > 0) {
        expr = QStringLiteral("CAST(%1 AS integer)").arg(p.add(modelId));
        return true;
    }

    const QString brand = values.value(QStringLiteral("Марка")).toString().trimmed();
    const QString model = values.value(QStringLiteral("Модель")).toString().trimmed();
    if (brand.isEmpty() || model.isEmpty())
        return false;

    const QString brandParam = p.add(brand);
    const QString modelParam = p.add(model);
    expr = QStringLiteral("(SELECT mo.id FROM maindatabase.\"Модель\" mo "
                          "JOIN maindatabase.\"Марка\" br ON br.id = mo.\"id_Марки\" "
                          "WHERE lower(btrim(br.\"Название\")) = lower(btrim(%1)) "
                          "AND lower(btrim(mo.\"Название\")) = lower(btrim(%2)) LIMIT 1)")
               .arg(brandParam, modelParam);
    return true;
}

} // namespace

CarsBackend::CarsBackend(Context ctx)
    : ICrudBackend(ctx),
    m_model(std::make_unique<TableModel>()),
    m_brands(std::make_unique<TableModel>()),
    m_models(std::make_unique<TableModel>())
{
    // Столбцы автомобиля - как в таблице автомобилей владельца, плюс «Владелец»
    QStringList order = IOwnerBackend::carsColumns();
    order << QStringLiteral("Владелец");
    m_model->setColumnOrder(order);
    m_model->setHiddenColumns({ QStringLiteral("id_Владельца") });

    m_brands->setColumnOrder({ QStringLiteral("id"), QStringLiteral("Название") });
    m_models->setColumnOrder({ QStringLiteral("id"), QStringLiteral("Название"), QStringLiteral("id_Марки") });
}

QString CarsBackend::carsSelectSql()
{
    // Владельца берём подзапросом (физлицо через ВладельцыАвто либо юрлицо напрямую):
    // JOIN-ы по обеим таблицам размножали бы строки автомобиля, а у ВладельцыАвто нет id_ЮрЛица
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
       to_char(a."Дата_постановки_на_учет", 'DD.MM.YYYY') AS "Дата постановки на учёт",
       COALESCE(own.name, '') AS "Владелец",
       a."id_Владельца"       AS "id_Владельца"
FROM maindatabase."Автомобиль" a
LEFT JOIN maindatabase."Модель" mo ON mo.id = a."id_Модели"
LEFT JOIN maindatabase."Марка" br  ON br.id = mo."id_Марки"
LEFT JOIN LATERAL (
    SELECT btrim(concat_ws(' ', p."Фамилия", p."Имя", p."Отчество")) AS name
    FROM maindatabase."ВладельцыАвто" va
    JOIN maindatabase."Физическое_лицо" p ON p.id = va."id_ФизЛица"
    WHERE va."id_Владельца" = a."id_Владельца"
    UNION ALL
    SELECT c."Название_организации"
    FROM maindatabase."Юридическое_лицо" c
    WHERE c."id_Владельца" = a."id_Владельца"
    LIMIT 1
) own ON true
)sql");
}

void CarsBackend::setOwnerFilter(int ownerId)
{
    m_ownerId = ownerId > 0 ? ownerId : -1;
    loadData();
}

void CarsBackend::loadData(const QString &sql)
{
    if (!canSelect()) {
        setError(tr("Недостаточно прав для чтения"));
        return;
    }

    QString text = sql.trimmed();
    QVariantMap params;

    if (text.isEmpty()) {
        text = carsSelectSql();
        if (m_ownerId > 0) {
            text += QStringLiteral(" WHERE a.\"id_Владельца\" = :ownerId");
            params.insert(QStringLiteral(":ownerId"), m_ownerId);
        }
        text += QStringLiteral(" ORDER BY a.\"Гос_номер\"");
    }

    const QByteArray utf8 = text.toUtf8();
    const int id = getContext().executeQuery(this, utf8.constData(), &params,
                                             &ICrudBackend::selectCallback, MAINSCHEMA);
    if (id == -1)
        setError(tr("Не удалось отправить запрос"));
}

bool CarsBackend::run(const QString &sql, const QVariantMap &params)
{
    const QByteArray utf8 = sql.toUtf8();
    const int id = getContext().executeQuery(this, utf8.constData(), &params,
                                             &ICrudBackend::modifyCallback, MAINSCHEMA);
    if (id == -1) {
        setError(tr("Не удалось отправить запрос"));
        return false;
    }
    return true;
}

bool CarsBackend::addRow(const QVariantMap &values)
{
    if (!canAdd()) {
        setError(tr("Недостаточно прав для добавления"));
        return false;
    }

    const QString plate = values.value(QStringLiteral("Гос. номер")).toString().trimmed().toUpper();
    if (plate.isEmpty()) {
        setError(tr("Не заполнено поле: Гос. номер"));
        return false;
    }

    SqlParams p;
    QString modelExpr;
    if (!modelIdExpr(values, p, modelExpr)) {
        setError(tr("Не выбрана модель автомобиля"));
        return false;
    }

    const int year = values.value(QStringLiteral("Год выпуска")).toInt();
    if (year <= 0) {
        setError(tr("Не заполнено поле: Год выпуска"));
        return false;
    }

    QString dateExpr;
    const QVariant dateValue = values.value(QStringLiteral("Дата постановки на учёт"));
    QString dateIso;
    if (hasValue(dateValue)) {
        if (!parseDate(dateValue, dateIso)) {
            setError(tr("Неверная дата постановки на учёт (нужно ДД.ММ.ГГГГ)"));
            return false;
        }
        dateExpr = QStringLiteral("CAST(%1 AS date)").arg(p.add(dateIso));
    } else {
        dateExpr = QStringLiteral("CAST(%1 AS date)").arg(p.add(nullText()));
    }

    QStringList cols = {
        QStringLiteral("\"Гос_номер\""), QStringLiteral("\"id_Модели\""), QStringLiteral("\"Тип\""),
        QStringLiteral("\"Цвет\""), QStringLiteral("\"Год_выпуска\""), QStringLiteral("\"Руль\""),
        QStringLiteral("\"Объем_двигателя\""), QStringLiteral("\"Мощность_двигателя\""),
        QStringLiteral("\"Номер_двигателя\""), QStringLiteral("\"Номер_кузова\""),
        QStringLiteral("\"Дата_постановки_на_учет\"")
    };
    QStringList vals = {
        p.add(plate), modelExpr, p.add(textOrNull(values, QStringLiteral("Тип ТС"))),
        p.add(textOrNull(values, QStringLiteral("Цвет"))), p.add(year),
        p.add(textOrNull(values, QStringLiteral("Руль"))),
        p.add(toDouble(values.value(QStringLiteral("Объём двигателя")))),
        p.add(values.value(QStringLiteral("Мощность")).toInt()),
        p.add(textOrNull(values, QStringLiteral("Номер двигателя"))),
        p.add(textOrNull(values, QStringLiteral("VIN"))),
        dateExpr
    };

    // Открыта страница автомобилей конкретного владельца - новый автомобиль записывается на него
    if (m_ownerId > 0) {
        cols << QStringLiteral("\"id_Владельца\"");
        vals << QStringLiteral("CAST(%1 AS integer)").arg(p.add(m_ownerId));
    }

    const QString sql = QStringLiteral("INSERT INTO maindatabase.\"Автомобиль\" (%1) VALUES (%2)")
                            .arg(cols.join(QStringLiteral(", ")), vals.join(QStringLiteral(", ")));
    return run(sql, p.map);
}

bool CarsBackend::editCar(const QString &plate, const QVariantMap &values)
{
    if (!canEdit()) {
        setError(tr("Недостаточно прав для изменения"));
        return false;
    }

    const QString oldPlate = plate.trimmed();
    if (oldPlate.isEmpty()) {
        setError(tr("Не указан госномер изменяемого автомобиля"));
        return false;
    }

    QStringList sets;
    SqlParams p;

    if (values.contains(QStringLiteral("Гос. номер"))) {
        const QString newPlate = values.value(QStringLiteral("Гос. номер")).toString().trimmed().toUpper();
        if (newPlate.isEmpty()) {
            setError(tr("Не заполнено поле: Гос. номер"));
            return false;
        }
        sets << QStringLiteral("\"Гос_номер\" = ") + p.add(newPlate);
    }

    if (values.contains(QStringLiteral("id_Модели")) || values.contains(QStringLiteral("Марка"))
        || values.contains(QStringLiteral("Модель"))) {
        QString modelExpr;
        if (!modelIdExpr(values, p, modelExpr)) {
            setError(tr("Не выбрана модель автомобиля"));
            return false;
        }
        sets << QStringLiteral("\"id_Модели\" = ") + modelExpr;
    }

    if (values.contains(QStringLiteral("Тип ТС")))
        sets << QStringLiteral("\"Тип\" = ") + p.add(textOrNull(values, QStringLiteral("Тип ТС")));

    if (values.contains(QStringLiteral("Цвет")))
        sets << QStringLiteral("\"Цвет\" = ") + p.add(textOrNull(values, QStringLiteral("Цвет")));

    if (values.contains(QStringLiteral("Год выпуска"))) {
        const int year = values.value(QStringLiteral("Год выпуска")).toInt();
        if (year <= 0) {
            setError(tr("Не заполнено поле: Год выпуска"));
            return false;
        }
        sets << QStringLiteral("\"Год_выпуска\" = ") + p.add(year);
    }

    if (values.contains(QStringLiteral("Руль")))
        sets << QStringLiteral("\"Руль\" = ") + p.add(textOrNull(values, QStringLiteral("Руль")));

    if (values.contains(QStringLiteral("Объём двигателя")))
        sets << QStringLiteral("\"Объем_двигателя\" = ")
                    + p.add(toDouble(values.value(QStringLiteral("Объём двигателя"))));

    if (values.contains(QStringLiteral("Мощность")))
        sets << QStringLiteral("\"Мощность_двигателя\" = ")
                    + p.add(values.value(QStringLiteral("Мощность")).toInt());

    if (values.contains(QStringLiteral("Номер двигателя")))
        sets << QStringLiteral("\"Номер_двигателя\" = ")
                    + p.add(textOrNull(values, QStringLiteral("Номер двигателя")));

    if (values.contains(QStringLiteral("VIN")))
        sets << QStringLiteral("\"Номер_кузова\" = ") + p.add(textOrNull(values, QStringLiteral("VIN")));

    if (values.contains(QStringLiteral("Дата постановки на учёт"))) {
        const QVariant dateValue = values.value(QStringLiteral("Дата постановки на учёт"));
        QString dateIso;
        if (hasValue(dateValue)) {
            if (!parseDate(dateValue, dateIso)) {
                setError(tr("Неверная дата постановки на учёт (нужно ДД.ММ.ГГГГ)"));
                return false;
            }
            sets << QStringLiteral("\"Дата_постановки_на_учет\" = CAST(") + p.add(dateIso)
                        + QStringLiteral(" AS date)");
        } else {
            sets << QStringLiteral("\"Дата_постановки_на_учет\" = CAST(") + p.add(nullText())
                        + QStringLiteral(" AS date)");
        }
    }

    if (sets.isEmpty()) {
        setError(tr("Нет изменений для сохранения"));
        return false;
    }

    const QString plateParam = p.add(oldPlate);
    const QString sql = QStringLiteral("UPDATE maindatabase.\"Автомобиль\" SET %1 WHERE \"Гос_номер\" = %2")
                            .arg(sets.join(QStringLiteral(", ")), plateParam);

    return run(sql, p.map);
}

bool CarsBackend::removeCar(const QString &plate)
{
    if (!canDelete()) {
        setError(tr("Недостаточно прав для удаления"));
        return false;
    }

    const QString number = plate.trimmed();
    if (number.isEmpty()) {
        setError(tr("Не указан госномер удаляемого автомобиля"));
        return false;
    }

    SqlParams p;
    const QString plateParam = p.add(number);
    const QString sql = QStringLiteral("DELETE FROM maindatabase.\"Автомобиль\" WHERE \"Гос_номер\" = %1")
                            .arg(plateParam);

    return run(sql, p.map);
}

bool CarsBackend::editRow(int, const QVariantMap &)
{
    setError(tr("Автомобиль определяется госномером: используйте editCar()"));
    return false;
}

bool CarsBackend::removeRow(int)
{
    setError(tr("Автомобиль определяется госномером: используйте removeCar()"));
    return false;
}

void CarsBackend::loadBrands()
{
    if (!canSelect()) {
        setError(tr("Недостаточно прав для чтения"));
        return;
    }

    QVariantMap params;
    const QByteArray sql = QByteArrayLiteral("SELECT id, \"Название\" FROM maindatabase.\"Марка\" ORDER BY \"Название\"");
    const int id = getContext().executeQuery(this, sql.constData(), &params,
                                             &CarsBackend::loadBrandsCallback, MAINSCHEMA);
    if (id == -1)
        setError(tr("Не удалось отправить запрос"));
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
        setError(tr("Недостаточно прав для чтения"));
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
        setError(tr("Не удалось отправить запрос"));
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
