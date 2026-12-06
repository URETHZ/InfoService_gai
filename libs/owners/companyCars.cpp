#include "companyBackend.h"

// Автомобили юридического лица. Организация связана с машинами напрямую:
// Юридическое_лицо.id_Владельца = Автомобиль.id_Владельца (в отличие от физлица,
// у которого есть промежуточная таблица ВладельцыАвто).
QString CompanyBackend::carsSql() const
{
    return ownerCarsSelect() + QString::fromUtf8(R"sql(
WHERE a."id_Владельца" = (SELECT c."id_Владельца"
                          FROM maindatabase."Юридическое_лицо" c
                          WHERE c.id = :id)
ORDER BY a."Гос_номер"
)sql");
}
