#include "reportBackend.h"
#include <QCoreApplication>

MODULE_EXPORT void *StolenCars(Context ctx)
{
    return static_cast<void *>(new ReportBackend(ctx, {
        QCoreApplication::translate("Reports", "Угнанные автомобили"),
        QString::fromUtf8(R"sql(
SELECT a."Гос_номер" AS "Гос. номер",
       br."Название" AS "Марка",
       mo."Название" AS "Модель",
       a."Цвет" AS "Цвет",
       to_char(s."Дата_угона", 'DD.MM.YYYY') AS "Дата угона",
       CASE WHEN s."Метка_розыска" THEN 'да' ELSE 'нет' END AS "В розыске"
FROM maindatabase."Угон" s
JOIN maindatabase."Автомобиль" a ON a."Гос_номер" = s."id_Автомобиля"
LEFT JOIN maindatabase."Модель" mo ON mo.id = a."id_Модели"
LEFT JOIN maindatabase."Марка" br ON br.id = mo."id_Марки"
ORDER BY s."Дата_угона" DESC
)sql"),
        QCoreApplication::translate("Reports", "Угнанные автомобили"),
        {
            QStringLiteral("Гос. номер"),
            QStringLiteral("Марка"),
            QStringLiteral("Модель"),
            QStringLiteral("Цвет"),
            QStringLiteral("Дата угона"),
            QStringLiteral("В розыске")
        }
    }));
}
