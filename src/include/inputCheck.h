#ifndef INPUTCHECK_H
#define INPUTCHECK_H

#include <QCoreApplication>
#include <QDate>
#include <QRegularExpression>
#include <QString>
#include <QStringList>
#include <QVariant>

// Проверка значений, введённых пользователем, ДО отправки запроса в БД.
// Правила повторяют ограничения таблиц (CHECK и длины varchar), поэтому пользователь видит
// понятное сообщение, а не текст ошибки PostgreSQL.
//
// Все функции возвращают true, если значение допустимо. При false в error лежит готовый
// к показу текст. Значение value при необходимости приводится к виду, который ждёт БД
// (обрезаются пробелы, регистр, телефон без пробелов и скобок).
namespace InputCheck {

#define IC_TR(text) QCoreApplication::translate("InputCheck", text)

// Допустимые значения справочников (как в CHECK-ограничениях БД)
inline const QStringList &licenseCategories()
{
    static const QStringList list = {
        QStringLiteral("A"),  QStringLiteral("B"),  QStringLiteral("C"),  QStringLiteral("D"),
        QStringLiteral("E"),  QStringLiteral("BE"), QStringLiteral("CE"), QStringLiteral("DE"),
        QStringLiteral("M"),  QStringLiteral("Tm"), QStringLiteral("Tb")
    };
    return list;
}

inline const QStringList &companyAbbreviations()
{
    static const QStringList list = {
        QStringLiteral("ООО"), QStringLiteral("АО"),  QStringLiteral("ПАО"),
        QStringLiteral("ИП"),  QStringLiteral("ЗАО"), QStringLiteral("ОАО")
    };
    return list;
}

// Название столбца для сообщения: «Серия_паспорта» -> «Серия паспорта»
inline QString label(const QString &column)
{
    QString s = column;
    s.replace(QLatin1Char('_'), QLatin1Char(' '));
    return s;
}

inline bool hasControlChars(const QString &s)
{
    for (const QChar c : s)
        if (c.category() == QChar::Other_Control)
            return true;
    return false;
}

// Обычный текст: не длиннее maxLen, без управляющих символов. Пустое значение здесь допустимо -
// обязательность проверяет вызывающий код
inline bool text(const QString &field, QString &value, int maxLen, QString &error)
{
    value = value.trimmed();
    if (hasControlChars(value)) {
        error = IC_TR("Поле «%1» содержит недопустимые символы").arg(label(field));
        return false;
    }
    if (value.size() > maxLen) {
        error = IC_TR("Поле «%1» слишком длинное: не более %2 символов").arg(label(field)).arg(maxLen);
        return false;
    }
    return true;
}

// Фамилия, имя, отчество: буквы, пробел, дефис, апостроф и точка; начинается с буквы
inline bool personName(const QString &field, QString &value, int maxLen, QString &error)
{
    if (!text(field, value, maxLen, error))
        return false;
    if (value.isEmpty())
        return true;
    static const QRegularExpression rx(QStringLiteral("^\\p{L}[\\p{L} '\\-.]*$"),
                                       QRegularExpression::UseUnicodePropertiesOption);
    if (!rx.match(value).hasMatch()) {
        error = IC_TR("Поле «%1»: допустимы только буквы, пробел, дефис и апостроф").arg(label(field));
        return false;
    }
    return true;
}

// Совпадение с регулярным выражением (value уже обрезан)
inline bool matches(const QString &value, const QString &pattern)
{
    return QRegularExpression(pattern, QRegularExpression::UseUnicodePropertiesOption)
        .match(value).hasMatch();
}

// Телефон: +79991234567 или 89991234567; пробелы, скобки и дефисы убираются
inline bool phone(QString &value, QString &error)
{
    value = value.trimmed();
    value.remove(QRegularExpression(QStringLiteral("[\\s()\\-]")));
    if (!matches(value, QStringLiteral("^\\+?[0-9]{10,15}$"))) {
        error = IC_TR("Телефон: от 10 до 15 цифр, можно с «+» в начале (например, +79991234567)");
        return false;
    }
    return true;
}

// Номер дома: цифры и не более одной русской буквы (25, 25А), не длиннее 10 символов
inline bool house(QString &value, QString &error)
{
    value = value.trimmed();
    if (value.size() > 10 || !matches(value, QStringLiteral("^[0-9]+[а-яА-Я]?$"))) {
        error = IC_TR("Номер дома: цифры и не более одной русской буквы (например, 25А)");
        return false;
    }
    return true;
}

// Дата не раньше 1900 года и не позже сегодняшней (iso - "yyyy-MM-dd")
inline bool pastDate(const QString &field, const QString &iso, QString &error)
{
    const QDate d = QDate::fromString(iso, Qt::ISODate);
    if (!d.isValid()) {
        error = IC_TR("Неверная дата в поле «%1» (нужно ДД.ММ.ГГГГ)").arg(label(field));
        return false;
    }
    if (d.year() < 1900) {
        error = IC_TR("Поле «%1»: год не может быть раньше 1900").arg(label(field));
        return false;
    }
    if (d > QDate::currentDate()) {
        error = IC_TR("Поле «%1»: дата не может быть в будущем").arg(label(field));
        return false;
    }
    return true;
}

// Число с точкой или запятой, не более двух знаков после запятой: 1500, 1500.5, 1500,50.
// Диапазон [min, max] проверяется здесь же (max - предел столбца numeric)
inline bool money(const QString &field, const QVariant &raw, double min, double max,
                  double &result, QString &error)
{
    QString s = raw.toString().trimmed();
    s.remove(QLatin1Char(' '));
    s.replace(QLatin1Char(','), QLatin1Char('.'));
    if (!matches(s, QStringLiteral("^[0-9]+(\\.[0-9]{1,2})?$"))) {
        error = IC_TR("Поле «%1»: введите неотрицательное число (не более двух знаков после запятой)")
                    .arg(label(field));
        return false;
    }
    result = s.toDouble();
    if (result < min || result > max) {
        error = IC_TR("Поле «%1»: значение должно быть от %2 до %3")
                    .arg(label(field)).arg(min, 0, 'f', 2).arg(max, 0, 'f', 2);
        return false;
    }
    return true;
}

// Правила для столбцов физических и юридических лиц: ключ - имя столбца в БД.
// Возвращает false с текстом ошибки, если значение недопустимо. Пустое значение
// сюда не передаётся - необязательные пустые поля вызывающий код пропускает сам
inline bool column(const QString &name, QString &value, QString &error)
{
    // ФИО
    if (name == QStringLiteral("Фамилия") || name == QStringLiteral("Имя")
        || name == QStringLiteral("Отчество") || name == QStringLiteral("Фамилия_руководителя")
        || name == QStringLiteral("Имя_руководителя") || name == QStringLiteral("Отчество_руководителя"))
        return personName(name, value, 50, error);

    if (name == QStringLiteral("Название_организации") || name == QStringLiteral("Кем_выдан"))
        return text(name, value, 200, error);

    if (name == QStringLiteral("Серия_паспорта")) {
        value = value.trimmed();
        if (!matches(value, QStringLiteral("^[0-9]{4}$"))) {
            error = IC_TR("Серия паспорта: ровно 4 цифры");
            return false;
        }
        return true;
    }
    if (name == QStringLiteral("Номер_паспорта")) {
        value = value.trimmed();
        if (!matches(value, QStringLiteral("^[0-9]{6}$"))) {
            error = IC_TR("Номер паспорта: ровно 6 цифр");
            return false;
        }
        return true;
    }
    if (name == QStringLiteral("Код_ОК_028_2012")) {
        value = value.trimmed();
        if (!matches(value, QStringLiteral("^[0-9]{8,10}$"))) {
            error = IC_TR("Код ОК 028-2012: от 8 до 10 цифр");
            return false;
        }
        return true;
    }
    if (name == QStringLiteral("Аббревиатура")) {
        value = value.trimmed().toUpper();
        if (!companyAbbreviations().contains(value)) {
            error = IC_TR("Аббревиатура: допустимо %1").arg(companyAbbreviations().join(QStringLiteral(", ")));
            return false;
        }
        return true;
    }
    if (name == QStringLiteral("Телефон"))
        return phone(value, error);
    if (name == QStringLiteral("Номер_дома"))
        return house(value, error);

    return text(name, value, 200, error);
}

// Номер водительского удостоверения: 2 цифры, 2 русские буквы, 6 цифр (54АА123456)
inline bool licenseNumber(QString &value, QString &error)
{
    value = value.trimmed().toUpper();
    value.remove(QLatin1Char(' '));
    if (!matches(value, QStringLiteral("^[0-9]{2}[А-Я]{2}[0-9]{6}$"))) {
        error = IC_TR("Номер ВУ: 2 цифры, 2 русские буквы и 6 цифр (например, 54АА123456)");
        return false;
    }
    return true;
}

// Госномер: А123ВС154 (русские буквы)
inline bool plate(QString &value, QString &error)
{
    value = value.trimmed().toUpper();
    if (!matches(value, QStringLiteral("^[А-Я][0-9]{3}[А-Я]{2}[0-9]{2,3}$"))) {
        error = IC_TR("Госномер должен быть вида А123ВС154 (буквы кириллицей)");
        return false;
    }
    return true;
}

} // namespace InputCheck

#endif // INPUTCHECK_H
