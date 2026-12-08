#include "reportBackend.h"
#include <QCoreApplication>

// Версию API экспортирует только один файл модуля
MODULE_EXPORT int moduleApiVersion()
{
    return MODULE_API_VERSION;
}

MODULE_EXPORT void *AccidentsReport(Context ctx)
{
    return static_cast<void *>(new ReportBackend(ctx, {
        QCoreApplication::translate("Reports", "ДТП"),
        QString::fromUtf8(R"sql(
SELECT d.id AS "№",
       to_char(d."Дата_и_время_ДТП", 'DD.MM.YYYY HH24:MI') AS "Дата и время",
       g."Название" AS "Город",
       u."Название" AS "Улица",
       d."Номер_ближайшего_дома" AS "Дом",
       d."Тип_ДТП" AS "Тип ДТП",
       d."Степень_тяжести" AS "Тяжесть",
       CASE WHEN d."Виновник_скрылся" THEN 'да' ELSE 'нет' END AS "Виновник скрылся",
       i."Фамилия" AS "Инспектор",
       (SELECT COUNT(*) FROM maindatabase."Участники_ДТП" p WHERE p."id_ДТП" = d.id) AS "Участников",
       d."Описание" AS "Описание"
FROM maindatabase."ДТП" d
LEFT JOIN maindatabase."Город" g ON g.id = d."id_Города"
LEFT JOIN maindatabase."Улица" u ON u.id = d."id_Улицы"
LEFT JOIN maindatabase."Инспектор" i ON i.id = d."id_Инспектора"
ORDER BY d."Дата_и_время_ДТП" DESC
)sql"),
        QCoreApplication::translate("Reports", "ДТП"),
        {
            QStringLiteral("№"),
            QStringLiteral("Дата и время"),
            QStringLiteral("Город"),
            QStringLiteral("Улица"),
            QStringLiteral("Дом"),
            QStringLiteral("Тип ДТП"),
            QStringLiteral("Тяжесть"),
            QStringLiteral("Виновник скрылся"),
            QStringLiteral("Инспектор"),
            QStringLiteral("Участников"),
            QStringLiteral("Описание")
        }
    }));
}
