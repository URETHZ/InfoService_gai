#include "reportBackend.h"
#include <QCoreApplication>

MODULE_EXPORT void *CarsMileage50to200k(Context ctx)
{
    return static_cast<void *>(new ReportBackend(ctx, {
        QCoreApplication::translate("Reports", "Автомобили с пробегом 50-200 тыс. км"),
        QString::fromUtf8(R"sql(
SELECT a."Гос_номер" AS "Гос. номер",
       br."Название" AS "Марка",
       mo."Название" AS "Модель",
       a."Год_выпуска" AS "Год выпуска",
       lt."Пробег" AS "Пробег, км",
       to_char(lt."Дата_ТО", 'DD.MM.YYYY') AS "Дата последнего ТО"
FROM maindatabase."Автомобиль" a
LEFT JOIN maindatabase."Модель" mo ON mo.id = a."id_Модели"
LEFT JOIN maindatabase."Марка" br ON br.id = mo."id_Марки"
JOIN LATERAL (SELECT t."Пробег", t."Дата_ТО"
              FROM maindatabase."ТехОсмотр" t
              WHERE t."id_Автомобиля" = a."Гос_номер"
              ORDER BY t."Дата_ТО" DESC LIMIT 1) lt ON TRUE
WHERE lt."Пробег" BETWEEN 50000 AND 200000
ORDER BY lt."Пробег"
)sql"),
        QCoreApplication::translate("Reports", "Автомобили с пробегом 50-200 тыс км"),
        {
            QStringLiteral("Гос. номер"),
            QStringLiteral("Марка"),
            QStringLiteral("Модель"),
            QStringLiteral("Год выпуска"),
            QStringLiteral("Пробег, км"),
            QStringLiteral("Дата последнего ТО")
        }
    }));
}
