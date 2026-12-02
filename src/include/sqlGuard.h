#ifndef SQLGUARD_H
#define SQLGUARD_H

#include <QString>
#include <QChar>

// Разбор пользовательского SQL перед отправкой в БД.
// Это только первичная проверка: настоящую защиту обеспечивают права роли в БД.
namespace SqlGuard {

enum class QueryType { Unknown, Select, Insert, Update, Delete };

// Индекс первого значащего символа после пробелов и комментариев (-- и /* */).
// -1, если комментарий не закрыт
inline int skipBlanks(const QString &sql, int i)
{
    const int n = sql.size();
    while (i < n) {
        const QChar c = sql.at(i);
        if (c.isSpace()) {
            ++i;
        } else if (c == QLatin1Char('-') && i + 1 < n && sql.at(i + 1) == QLatin1Char('-')) {
            while (i < n && sql.at(i) != QLatin1Char('\n'))
                ++i;
        } else if (c == QLatin1Char('/') && i + 1 < n && sql.at(i + 1) == QLatin1Char('*')) {
            i += 2;
            while (i + 1 < n && !(sql.at(i) == QLatin1Char('*') && sql.at(i + 1) == QLatin1Char('/')))
                ++i;
            if (i + 1 >= n)
                return -1;
            i += 2;
        } else {
            break;
        }
    }
    return i;
}

// Тип запроса по первому ключевому слову. WITH, DROP, ALTER и прочее -> Unknown
inline QueryType detectQueryType(const QString &sql)
{
    int i = skipBlanks(sql, 0);
    if (i < 0)
        return QueryType::Unknown;

    const int n = sql.size();
    QString word;
    while (i < n && sql.at(i).isLetter()) {
        word += sql.at(i).toUpper();
        ++i;
    }
    // слово должно закончиться: SELECT1 или SELECT_X - это уже не SELECT
    if (i < n && (sql.at(i).isLetterOrNumber() || sql.at(i) == QLatin1Char('_')))
        return QueryType::Unknown;

    if (word == QLatin1String("SELECT")) return QueryType::Select;
    if (word == QLatin1String("INSERT")) return QueryType::Insert;
    if (word == QLatin1String("UPDATE")) return QueryType::Update;
    if (word == QLatin1String("DELETE")) return QueryType::Delete;
    return QueryType::Unknown;
}

// true, если после первой ';' (вне кавычек и комментариев) есть ещё что-то кроме пробелов
inline bool hasMultipleStatements(const QString &sql)
{
    const int n = sql.size();
    int i = 0;
    while (i < n) {
        const QChar c = sql.at(i);
        if (c == QLatin1Char('\'') || c == QLatin1Char('"')) {
            ++i;
            while (i < n) {
                if (sql.at(i) == c) {
                    if (i + 1 < n && sql.at(i + 1) == c) { // удвоенная кавычка внутри строки
                        i += 2;
                        continue;
                    }
                    break;
                }
                ++i;
            }
            ++i; // закрывающая кавычка
        } else if (c == QLatin1Char('-') && i + 1 < n && sql.at(i + 1) == QLatin1Char('-')) {
            while (i < n && sql.at(i) != QLatin1Char('\n'))
                ++i;
        } else if (c == QLatin1Char('/') && i + 1 < n && sql.at(i + 1) == QLatin1Char('*')) {
            const int end = skipBlanks(sql, i);
            if (end < 0)
                return true;
            i = end;
        } else if (c == QLatin1Char(';')) {
            int r = skipBlanks(sql, i + 1);
            while (r >= 0 && r < n && sql.at(r) == QLatin1Char(';'))
                r = skipBlanks(sql, r + 1);
            return r < 0 || r < n;
        } else {
            ++i;
        }
    }
    return false;
}

} // namespace SqlGuard

#endif // SQLGUARD_H
