#include "reportBackend.h"
#include <QCoreApplication>

MODULE_EXPORT void *OverdueInspection(Context ctx)
{
    return static_cast<void *>(new ReportBackend(ctx, {
        QCoreApplication::translate("Reports", "Просроченный техосмотр"),
        QString::fromUtf8(R"sql(
SELECT a."Гос_номер" AS "Гос. номер",
       br."Название" AS "Марка",
       mo."Название" AS "Модель",
       to_char(lt.last_to, 'DD.MM.YYYY') AS "Последнее ТО",
       CURRENT_DATE - lt.last_to AS "Дней с последнего ТО"
FROM maindatabase."Автомобиль" a
LEFT JOIN maindatabase."Модель" mo ON mo.id = a."id_Модели"
LEFT JOIN maindatabase."Марка" br ON br.id = mo."id_Марки"
JOIN (SELECT "id_Автомобиля", MAX("Дата_ТО") AS last_to
      FROM maindatabase."ТехОсмотр"
      GROUP BY "id_Автомобиля") lt ON lt."id_Автомобиля" = a."Гос_номер"
WHERE lt.last_to + INTERVAL '1 year' < CURRENT_DATE
ORDER BY lt.last_to
)sql"),
        QCoreApplication::translate("Reports", "Просроченный техосмотр"),
        {
            QStringLiteral("Гос. номер"),
            QStringLiteral("Марка"),
            QStringLiteral("Модель"),
            QStringLiteral("Последнее ТО"),
            QStringLiteral("Дней с последнего ТО")
        }
    }));
}
