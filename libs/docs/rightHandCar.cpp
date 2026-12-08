#include "reportBackend.h"
#include <QCoreApplication>

MODULE_EXPORT void *CarsRightHandDrive(Context ctx)
{
    return static_cast<void *>(new ReportBackend(ctx, {
        QCoreApplication::translate("Reports", "Автомобили с правым рулём"),
        QString::fromUtf8(R"sql(
SELECT a."Гос_номер" AS "Гос. номер",
       br."Название" AS "Марка",
       mo."Название" AS "Модель",
       a."Цвет" AS "Цвет",
       a."Год_выпуска" AS "Год выпуска",
       a."Мощность_двигателя" AS "Мощность, л.с.",
       a."Объем_двигателя" AS "Объём, л",
       to_char(a."Дата_постановки_на_учет", 'DD.MM.YYYY') AS "Дата постановки на учёт"
FROM maindatabase."Автомобиль" a
LEFT JOIN maindatabase."Модель" mo ON mo.id = a."id_Модели"
LEFT JOIN maindatabase."Марка" br ON br.id = mo."id_Марки"
WHERE a."Руль" = 'правый'
ORDER BY a."Гос_номер"
)sql"),
        QCoreApplication::translate("Reports", "Автомобили с правым рулём"),
        {
            QStringLiteral("Гос. номер"),
            QStringLiteral("Марка"),
            QStringLiteral("Модель"),
            QStringLiteral("Цвет"),
            QStringLiteral("Год выпуска"),
            QStringLiteral("Мощность, л.с."),
            QStringLiteral("Объём, л"),
            QStringLiteral("Дата постановки на учёт")
        }
    }));
}
