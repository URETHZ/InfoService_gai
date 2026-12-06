#include "personBackend.h"
#include "ownersCommon.h"

using namespace OwnersSql;

// Автомобили физического лица. В отличие от юрлица, лицо связано с владельцем через
// промежуточную таблицу: ВладельцыАвто (id_ФизЛица -> id_Владельца) -> Автомобиль.id_Владельца
QString PersonBackend::carsSql() const
{
    return ownerCarsSelect() + QString::fromUtf8(R"sql(
WHERE a."id_Владельца" IN (SELECT va."id_Владельца"
                           FROM maindatabase."ВладельцыАвто" va
                           WHERE va."id_ФизЛица" = :id)
ORDER BY a."Гос_номер"
)sql");
}

// UPDATE ... RETURNING: если строк не вернулось, машина не найдена (или не у этого лица)
bool PersonBackend::runCar(const QString &sql, const QVariantMap &params, int personId)
{
    const QByteArray utf8 = sql.toUtf8();
    m_carsPerson = personId;
    const int id = getContext().executeQuery(this, utf8.constData(), &params,
                                             &PersonBackend::carModifyCallback, MAINSCHEMA);
    if (id == -1) {
        setCarsError(QStringLiteral("Не удалось отправить запрос"));
        return false;
    }
    return true;
}

void PersonBackend::carModifyCallback(void *user, int, const QVariantList &rows, const char *error)
{
    PersonBackend *self = static_cast<PersonBackend *>(user);
    if (error) {
        self->setCarsError(QString::fromUtf8(error));
        return;
    }
    if (rows.isEmpty()) {
        self->setCarsError(QStringLiteral("Автомобиль не найден: проверьте госномер и владельца"));
        return;
    }
    self->setCarsError(QString());
    if (self->m_carsPerson >= 0)
        self->loadCars(self->m_carsPerson);   // обновляем carsModel
}

bool PersonBackend::attachCar(int personId, const QString &plate)
{
    if (!canEdit()) {
        setCarsError(QStringLiteral("Недостаточно прав для изменения"));
        return false;
    }
    const QString number = plate.trimmed().toUpper();
    if (number.isEmpty()) {
        setCarsError(QStringLiteral("Укажите госномер автомобиля"));
        return false;
    }

    SqlParams p;
    const QString person = p.add(personId);
    const QString car = p.add(number);
    // FROM ВладельцыАвто: если у лица нет записи-владельца, ни одна строка не изменится
    const QString sql = QStringLiteral(
        "UPDATE maindatabase.\"Автомобиль\" a SET \"id_Владельца\" = va.\"id_Владельца\" "
        "FROM maindatabase.\"ВладельцыАвто\" va "
        "WHERE va.\"id_ФизЛица\" = %1 AND a.\"Гос_номер\" = %2 "
        "RETURNING a.\"Гос_номер\"").arg(person, car);
    return runCar(sql, p.map, personId);
}

bool PersonBackend::detachCar(int personId, const QString &plate)
{
    if (!canEdit()) {
        setCarsError(QStringLiteral("Недостаточно прав для изменения"));
        return false;
    }
    const QString number = plate.trimmed().toUpper();
    if (number.isEmpty()) {
        setCarsError(QStringLiteral("Укажите госномер автомобиля"));
        return false;
    }

    SqlParams p;
    const QString person = p.add(personId);
    const QString car = p.add(number);
    // снимаем только если машина действительно записана на это лицо
    const QString sql = QStringLiteral(
        "UPDATE maindatabase.\"Автомобиль\" a SET \"id_Владельца\" = NULL "
        "FROM maindatabase.\"ВладельцыАвто\" va "
        "WHERE va.\"id_ФизЛица\" = %1 AND a.\"id_Владельца\" = va.\"id_Владельца\" "
        "AND a.\"Гос_номер\" = %2 "
        "RETURNING a.\"Гос_номер\"").arg(person, car);
    return runCar(sql, p.map, personId);
}
