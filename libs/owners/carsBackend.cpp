#include "carsBackend.h"
#include "ownersCommon.h"
#include "inputCheck.h"
#include "moduleAPI.h"
#include "IOwnerBackend.h"
#include <QDate>
#include <QRegularExpression>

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

// --- Годовой налог (транспортный) ---
// Ставки в рублях за л.с., базовая прогрессивная шкала.
// Регионы устанавливают свои значения — при необходимости поправь здесь.
struct TaxBand { double upTo; double rate; };
const TaxBand kTaxBands[] = {
    { 100.0, 12.0 },   // до 100 л.с. включительно
    { 150.0, 35.0 },
    { 200.0, 45.0 },
    { 250.0, 65.0 },
    { 1e9,   75.0 }    // свыше 250 л.с.
};

// Расчёт налога по мощности, округление до копеек
double transportTax(double power)
{
    for (const TaxBand &b : kTaxBands)
        if (power <= b.upTo)
            return qRound(power * b.rate * 100.0) / 100.0;
    return 0.0;
}

// Значение налога: из формы, если заполнено, иначе расчёт по мощности.
// false - введённое значение некорректно (текст ошибки уже в error)
bool taxValue(const QVariantMap &values, double power, QVariant &tax, QString &error)
{
    const QVariant input = values.value(QStringLiteral("Годовой налог"));
    if (!hasValue(input)) {
        tax = transportTax(power);
        return true;
    }
    const double t = toDouble(input);
    if (t < 0.0) {
        error = QObject::tr("Годовой налог не может быть отрицательным");
        return false;
    }
    if (t > 99999999.99) {
        error = QObject::tr("Годовой налог слишком большой (не более 99 999 999,99)");
        return false;
    }
    tax = qRound(t * 100.0) / 100.0;
    return true;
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
    m_models(std::make_unique<TableModel>()), m_owners(std::make_unique<TableModel>())
{
    // Столбцы автомобиля - как в таблице автомобилей владельца, плюс «Владелец» и налог
    QStringList order = IOwnerBackend::carsColumns();
    order << QStringLiteral("Годовой налог") << QStringLiteral("Владелец");
    m_model->setColumnOrder(order);
    m_model->setHiddenColumns({ QStringLiteral("id_Владельца") });
    m_brands->setColumnOrder({ QStringLiteral("id"), QStringLiteral("Название") });
    m_models->setColumnOrder({ QStringLiteral("id"), QStringLiteral("Название"), QStringLiteral("id_Марки") });
    m_owners->setColumnOrder({ QStringLiteral("id"), QStringLiteral("Владелец"),
                              QStringLiteral("Город"), QStringLiteral("Подробности"),
                              QStringLiteral("Автомобилей"), QStringLiteral("id_Владельца") });
    m_owners->setHiddenColumns({ QStringLiteral("id"), QStringLiteral("id_Владельца") });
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
       a."Годовой_налог"      AS "Годовой налог",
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

    // Госномер: chk_авто_госномер, varchar(9)
    const QString plate = values.value(QStringLiteral("Гос. номер")).toString().trimmed().toUpper();
    if (plate.isEmpty()) {
        setError(tr("Не заполнено поле: Гос. номер"));
        return false;
    }
    static const QRegularExpression plateRe(QStringLiteral("^[А-Я][0-9]{3}[А-Я]{2}[0-9]{2,3}$"));
    if (!plateRe.match(plate).hasMatch()) {
        setError(tr("Госномер должен быть вида А123ВС154 (буквы кириллицей)"));
        return false;
    }

    SqlParams p;
    QString modelExpr;
    if (!modelIdExpr(values, p, modelExpr)) {
        setError(tr("Не выбрана модель автомобиля"));
        return false;
    }

    // Поля NOT NULL в БД: пустое значение недопустимо
    const QString type   = values.value(QStringLiteral("Тип ТС")).toString().trimmed();
    const QString color  = values.value(QStringLiteral("Цвет")).toString().trimmed();
    const QString wheel  = values.value(QStringLiteral("Руль")).toString().trimmed();
    const QString engine = values.value(QStringLiteral("Номер двигателя")).toString().trimmed();
    const QString vin    = values.value(QStringLiteral("VIN")).toString().trimmed().toUpper();

    if (type.isEmpty())   { setError(tr("Не заполнено поле: Тип ТС")); return false; }
    if (color.isEmpty())  { setError(tr("Не заполнено поле: Цвет")); return false; }
    if (wheel.isEmpty())  { setError(tr("Не заполнено поле: Руль")); return false; }
    if (engine.isEmpty()) { setError(tr("Не заполнено поле: Номер двигателя")); return false; }
    if (vin.isEmpty())    { setError(tr("Не заполнено поле: VIN")); return false; }

    // chk_авто_vin: 16-17 символов, латиница без I, O, Q
    static const QRegularExpression vinRe(QStringLiteral("^[A-HJ-NPR-Z0-9]{16,17}$"));
    if (!vinRe.match(vin).hasMatch()) {
        setError(tr("VIN: 16–17 символов, латиница и цифры, без букв I, O, Q"));
        return false;
    }

    // Длины столбцов: Цвет varchar(30), Номер_двигателя varchar(20)
    {
        QString c = color, e = engine, lengthError;
        if (!InputCheck::text(QStringLiteral("Цвет"), c, 30, lengthError)
            || !InputCheck::text(QStringLiteral("Номер двигателя"), e, 20, lengthError)) {
            setError(lengthError);
            return false;
        }
    }

    // chk_авто_год: 1900..текущий год
    const int year = values.value(QStringLiteral("Год выпуска")).toInt();
    const int currentYear = QDate::currentDate().year();
    if (year < 1900 || year > currentYear) {
        setError(tr("Год выпуска должен быть в диапазоне 1900–%1").arg(currentYear));
        return false;
    }

    // chk_авто_объем: numeric(3,1), 0 < объём < 20
    const double volume = toDouble(values.value(QStringLiteral("Объём двигателя")));
    if (volume <= 0.0 || volume >= 20.0) {
        setError(tr("Объём двигателя должен быть больше 0 и меньше 20 л"));
        return false;
    }

    // Мощность: numeric(5,2) - максимум 999.99, chk_авто_мощность: 0 < hp < 2000
    const double power = toDouble(values.value(QStringLiteral("Мощность")));
    if (power <= 0.0 || power > 999.99) {
        setError(tr("Мощность должна быть от 0.01 до 999.99 л.с."));
        return false;
    }

    // Годовой налог: NOT NULL. Пусто в форме - считаем по мощности
    QVariant tax;
    QString taxError;
    if (!taxValue(values, power, tax, taxError)) {
        setError(taxError);
        return false;
    }

    // chk_авто_дата_учета: не позже сегодня
    QString dateIso;
    const QVariant dateValue = values.value(QStringLiteral("Дата постановки на учёт"));
    if (!hasValue(dateValue) || !parseDate(dateValue, dateIso)) {
        setError(tr("Неверная дата постановки на учёт (нужно ДД.ММ.ГГГГ)"));
        return false;
    }
    if (QDate::fromString(dateIso, Qt::ISODate) > QDate::currentDate()) {
        setError(tr("Дата постановки на учёт не может быть в будущем"));
        return false;
    }
    const QString dateExpr = QStringLiteral("CAST(%1 AS date)").arg(p.add(dateIso));

    QStringList cols = {
        QStringLiteral("\"Гос_номер\""), QStringLiteral("\"id_Модели\""), QStringLiteral("\"Тип\""),
        QStringLiteral("\"Цвет\""), QStringLiteral("\"Год_выпуска\""), QStringLiteral("\"Руль\""),
        QStringLiteral("\"Объем_двигателя\""), QStringLiteral("\"Мощность_двигателя\""),
        QStringLiteral("\"Годовой_налог\""),
        QStringLiteral("\"Номер_двигателя\""), QStringLiteral("\"Номер_кузова\""),
        QStringLiteral("\"Дата_постановки_на_учет\"")
    };
    QStringList vals = {
        p.add(plate), modelExpr, p.add(type),
        p.add(color), p.add(year), p.add(wheel),
        p.add(volume), p.add(power),
        p.add(tax),
        p.add(engine), p.add(vin),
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
        static const QRegularExpression plateRe(QStringLiteral("^[А-Я][0-9]{3}[А-Я]{2}[0-9]{2,3}$"));
        if (!plateRe.match(newPlate).hasMatch()) {
            setError(tr("Госномер должен быть вида А123ВС154 (буквы кириллицей)"));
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

    // Поля NOT NULL: пустое значение из формы - ошибка, а не NULL
    const auto requiredText = [&](const QString &key, const QString &column) -> bool {
        if (!values.contains(key))
            return true;
        const QString s = values.value(key).toString().trimmed();
        if (s.isEmpty()) {
            setError(tr("Не заполнено поле: %1").arg(key));
            return false;
        }
        const int maxLen = key == QStringLiteral("Цвет") ? 30
                         : key == QStringLiteral("Номер двигателя") ? 20 : 50;
        QString checked = s, lengthError;
        if (!InputCheck::text(key, checked, maxLen, lengthError)) {
            setError(lengthError);
            return false;
        }
        sets << QStringLiteral("\"%1\" = ").arg(column) + p.add(checked);
        return true;
    };
    if (!requiredText(QStringLiteral("Тип ТС"), QStringLiteral("Тип"))) return false;
    if (!requiredText(QStringLiteral("Цвет"), QStringLiteral("Цвет"))) return false;
    if (!requiredText(QStringLiteral("Руль"), QStringLiteral("Руль"))) return false;
    if (!requiredText(QStringLiteral("Номер двигателя"), QStringLiteral("Номер_двигателя"))) return false;

    if (values.contains(QStringLiteral("VIN"))) {
        const QString vin = values.value(QStringLiteral("VIN")).toString().trimmed().toUpper();
        static const QRegularExpression vinRe(QStringLiteral("^[A-HJ-NPR-Z0-9]{16,17}$"));
        if (!vinRe.match(vin).hasMatch()) {
            setError(tr("VIN: 16–17 символов, латиница и цифры, без букв I, O, Q"));
            return false;
        }
        sets << QStringLiteral("\"Номер_кузова\" = ") + p.add(vin);
    }

    if (values.contains(QStringLiteral("Год выпуска"))) {
        const int year = values.value(QStringLiteral("Год выпуска")).toInt();
        const int currentYear = QDate::currentDate().year();
        if (year < 1900 || year > currentYear) {
            setError(tr("Год выпуска должен быть в диапазоне 1900–%1").arg(currentYear));
            return false;
        }
        sets << QStringLiteral("\"Год_выпуска\" = ") + p.add(year);
    }

    if (values.contains(QStringLiteral("Объём двигателя"))) {
        const double volume = toDouble(values.value(QStringLiteral("Объём двигателя")));
        if (volume <= 0.0 || volume >= 20.0) {
            setError(tr("Объём двигателя должен быть больше 0 и меньше 20 л"));
            return false;
        }
        sets << QStringLiteral("\"Объем_двигателя\" = ") + p.add(volume);
    }

    // Мощность и налог связаны: меняем мощность - пересчитываем налог,
    // если он не пришёл из формы явно
    double power = -1.0;
    if (values.contains(QStringLiteral("Мощность"))) {
        power = toDouble(values.value(QStringLiteral("Мощность")));
        if (power <= 0.0 || power > 999.99) {
            setError(tr("Мощность должна быть от 0.01 до 999.99 л.с."));
            return false;
        }
        sets << QStringLiteral("\"Мощность_двигателя\" = ") + p.add(power);
    }

    if (values.contains(QStringLiteral("Годовой налог"))
        && hasValue(values.value(QStringLiteral("Годовой налог")))) {
        const double t = toDouble(values.value(QStringLiteral("Годовой налог")));
        if (t < 0.0) {
            setError(tr("Годовой налог не может быть отрицательным"));
            return false;
        }
        if (t > 99999999.99) {
            setError(tr("Годовой налог слишком большой (не более 99 999 999,99)"));
            return false;
        }
        sets << QStringLiteral("\"Годовой_налог\" = ") + p.add(qRound(t * 100.0) / 100.0);
    } else if (power > 0.0) {
        sets << QStringLiteral("\"Годовой_налог\" = ") + p.add(transportTax(power));
    }

    if (values.contains(QStringLiteral("Дата постановки на учёт"))) {
        const QVariant dateValue = values.value(QStringLiteral("Дата постановки на учёт"));
        QString dateIso;
        if (hasValue(dateValue)) {
            if (!parseDate(dateValue, dateIso)) {
                setError(tr("Неверная дата постановки на учёт (нужно ДД.ММ.ГГГГ)"));
                return false;
            }
            if (QDate::fromString(dateIso, Qt::ISODate) > QDate::currentDate()) {
                setError(tr("Дата постановки на учёт не может быть в будущем"));
                return false;
            }
            sets << QStringLiteral("\"Дата_постановки_на_учет\" = CAST(") + p.add(dateIso)
                        + QStringLiteral(" AS date)");
        } else {
            setError(tr("Не заполнено поле: Дата постановки на учёт"));
            return false;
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
// ---------- Подбор владельца ----------

void CarsBackend::setOwnersBusy(bool busy)
{
    if (m_ownersBusy == busy)
        return;
    m_ownersBusy = busy;
    emit ownersBusyChanged();
}

void CarsBackend::searchOwners(bool legal, const QString &text)
{
    if (!canSelect()) {
        setError(tr("Недостаточно прав для чтения"));
        return;
    }

    const QString needle = text.trimmed();
    QVariantMap params;
    QString sql;

    if (legal) {
        sql = QString::fromUtf8(R"sql(
SELECT c.id                        AS "id",
       c."Название_организации"    AS "Владелец",
       COALESCE(ct."Название", '') AS "Город",
       btrim(concat_ws(' · ', NULLIF(btrim(c."Аббревиатура"), ''),
                              NULLIF(btrim(c."Телефон"), ''))) AS "Подробности",
       (SELECT count(*) FROM maindatabase."Автомобиль" a
         WHERE a."id_Владельца" = c."id_Владельца")            AS "Автомобилей",
       c."id_Владельца"            AS "id_Владельца"
FROM maindatabase."Юридическое_лицо" c
LEFT JOIN maindatabase."Город" ct ON ct.id = c."id_Города"
)sql");
        if (!needle.isEmpty()) {
            sql += QStringLiteral(" WHERE c.\"Название_организации\" ILIKE :q"
                                  " OR COALESCE(c.\"Аббревиатура\", '') ILIKE :q");
            params.insert(QStringLiteral(":q"), QStringLiteral("%%1%").arg(needle));
        }
        sql += QStringLiteral(" ORDER BY c.\"Название_организации\" LIMIT 50");
    } else {
        // Запись-владелец физлица берётся через ВладельцыАвто - как в attachCar()
        sql = QString::fromUtf8(R"sql(
SELECT p.id AS "id",
       btrim(concat_ws(' ', p."Фамилия", p."Имя", p."Отчество")) AS "Владелец",
       COALESCE(ct."Название", '') AS "Город",
       btrim(concat_ws(', ', NULLIF(st."Название", ''),
                             NULLIF(btrim(p."Номер_дома"), ''))) AS "Подробности",
       (SELECT count(*) FROM maindatabase."Автомобиль" a
         WHERE a."id_Владельца" = own.oid)                       AS "Автомобилей",
       own.oid AS "id_Владельца"
FROM maindatabase."Физическое_лицо" p
LEFT JOIN maindatabase."Город" ct ON ct.id = p."id_Города"
LEFT JOIN maindatabase."Улица" st ON st.id = p."id_Улицы"
LEFT JOIN LATERAL (
    SELECT va."id_Владельца" AS oid
    FROM maindatabase."ВладельцыАвто" va
    WHERE va."id_ФизЛица" = p.id
    ORDER BY va."id_Владельца"
    LIMIT 1
) own ON true
)sql");
        if (!needle.isEmpty()) {
            sql += QStringLiteral(" WHERE btrim(concat_ws(' ', p.\"Фамилия\", p.\"Имя\", p.\"Отчество\")) ILIKE :q");
            params.insert(QStringLiteral(":q"), QStringLiteral("%%1%").arg(needle));
        }
        sql += QStringLiteral(" ORDER BY p.\"Фамилия\", p.\"Имя\", p.\"Отчество\" LIMIT 50");
    }

    setOwnersBusy(true);
    const QByteArray utf8 = sql.toUtf8();
    const int id = getContext().executeQuery(this, utf8.constData(), &params,
                                             &CarsBackend::ownersSearchCallback, MAINSCHEMA);
    if (id == -1) {
        setOwnersBusy(false);
        setError(tr("Не удалось отправить запрос"));
    }
}

void CarsBackend::ownersSearchCallback(void *user, int, const QVariantList &rows, const char *error)
{
    CarsBackend *self = static_cast<CarsBackend *>(user);
    self->setOwnersBusy(false);
    if (error) {
        self->setError(QString::fromUtf8(error));
        return;
    }
    self->m_owners->setData(rows);
    emit self->ownersLoaded();
}

bool CarsBackend::bindOwner(const QString &plate, bool legal, int entityId)
{
    if (!canEdit()) {
        setError(tr("Недостаточно прав для изменения"));
        return false;
    }
    const QString number = plate.trimmed().toUpper();
    if (number.isEmpty()) {
        setError(tr("Не указан госномер автомобиля"));
        return false;
    }
    if (entityId <= 0) {
        setError(tr("Не выбран владелец"));
        return false;
    }

    SqlParams p;
    const QString entity = p.add(entityId);
    const QString car = p.add(number);

    // RETURNING: пусто - машина не найдена либо у лица нет записи владельца
    const QString sql = legal
                            ? QStringLiteral(
                                  "UPDATE maindatabase.\"Автомобиль\" a SET \"id_Владельца\" = c.\"id_Владельца\" "
                                  "FROM maindatabase.\"Юридическое_лицо\" c "
                                  "WHERE c.id = %1 AND a.\"Гос_номер\" = %2 "
                                  "RETURNING a.\"Гос_номер\"").arg(entity, car)
                            : QStringLiteral(
                                  "UPDATE maindatabase.\"Автомобиль\" a SET \"id_Владельца\" = "
                                  "(SELECT va.\"id_Владельца\" FROM maindatabase.\"ВладельцыАвто\" va "
                                  " WHERE va.\"id_ФизЛица\" = %1 ORDER BY va.\"id_Владельца\" LIMIT 1) "
                                  "WHERE a.\"Гос_номер\" = %2 "
                                  "AND EXISTS (SELECT 1 FROM maindatabase.\"ВладельцыАвто\" va "
                                  "            WHERE va.\"id_ФизЛица\" = %1) "
                                  "RETURNING a.\"Гос_номер\"").arg(entity, car);

    const QByteArray utf8 = sql.toUtf8();
    const int id = getContext().executeQuery(this, utf8.constData(), &p.map,
                                             &CarsBackend::bindOwnerCallback, MAINSCHEMA);
    if (id == -1) {
        setError(tr("Не удалось отправить запрос"));
        return false;
    }
    return true;
}

bool CarsBackend::clearOwner(const QString &plate)
{
    if (!canEdit()) {
        setError(tr("Недостаточно прав для изменения"));
        return false;
    }
    const QString number = plate.trimmed().toUpper();
    if (number.isEmpty()) {
        setError(tr("Не указан госномер автомобиля"));
        return false;
    }
    SqlParams p;
    const QString car = p.add(number);
    const QString sql = QStringLiteral(
                            "UPDATE maindatabase.\"Автомобиль\" SET \"id_Владельца\" = NULL "
                            "WHERE \"Гос_номер\" = %1 RETURNING \"Гос_номер\"").arg(car);

    const QByteArray utf8 = sql.toUtf8();
    const int id = getContext().executeQuery(this, utf8.constData(), &p.map,
                                             &CarsBackend::bindOwnerCallback, MAINSCHEMA);
    if (id == -1) {
        setError(tr("Не удалось отправить запрос"));
        return false;
    }
    return true;
}

void CarsBackend::bindOwnerCallback(void *user, int, const QVariantList &rows, const char *error)
{
    CarsBackend *self = static_cast<CarsBackend *>(user);
    if (error) {
        self->setError(QString::fromUtf8(error));
        emit self->ownerBindFailed();
        return;
    }
    if (rows.isEmpty()) {
        self->setError(tr("Владелец не изменён: автомобиль не найден или у выбранного лица нет записи владельца"));
        emit self->ownerBindFailed();
        return;
    }
    self->clearError();
    self->loadData();          // столбец «Владелец» в таблице обновится
    emit self->ownerBound();
}

// Фабрика для меню: systemval.menu.func_name = 'Cars'
MODULE_EXPORT void *Cars(Context ctx)
{
    return static_cast<void *>(new CarsBackend(ctx));
}