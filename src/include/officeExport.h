#ifndef OFFICEEXPORT_H
#define OFFICEEXPORT_H

// Выгрузка таблицы в .docx и .xlsx без сторонних библиотек.
// Оба формата - zip-архивы с XML, поэтому здесь есть минимальный zip-писатель
// (записи без сжатия - это допустимый zip, Word и Excel такие открывают).

#include <QByteArray>
#include <QCoreApplication>
#include <QDataStream>
#include <QDate>
#include <QDateTime>
#include <QFile>
#include <QList>
#include <QMetaType>
#include <QString>
#include <QStringList>
#include <QVariant>
#include <QVariantList>

namespace OfficeExport {

struct ZipEntry {
    QString name;
    QByteArray data;
};

inline quint32 crc32(const QByteArray &data)
{
    static quint32 table[256];
    static bool ready = false;
    if (!ready) {
        for (quint32 i = 0; i < 256; ++i) {
            quint32 c = i;
            for (int k = 0; k < 8; ++k)
                c = (c & 1) ? (0xEDB88320u ^ (c >> 1)) : (c >> 1);
            table[i] = c;
        }
        ready = true;
    }
    quint32 crc = 0xFFFFFFFFu;
    for (char ch : data)
        crc = table[(crc ^ static_cast<quint8>(ch)) & 0xFF] ^ (crc >> 8);
    return crc ^ 0xFFFFFFFFu;
}

inline QByteArray buildZip(const QList<ZipEntry> &entries)
{
    const QDateTime now = QDateTime::currentDateTime();
    const quint16 dosTime = quint16((now.time().hour() << 11) | (now.time().minute() << 5)
                                    | (now.time().second() / 2));
    const quint16 dosDate = quint16(((now.date().year() - 1980) << 9) | (now.date().month() << 5)
                                    | now.date().day());

    QByteArray out;
    QByteArray central;
    QDataStream o(&out, QIODevice::WriteOnly);
    QDataStream c(&central, QIODevice::WriteOnly);
    o.setByteOrder(QDataStream::LittleEndian);
    c.setByteOrder(QDataStream::LittleEndian);

    for (const ZipEntry &e : entries) {
        const QByteArray name = e.name.toUtf8();
        const quint32 crc = crc32(e.data);
        const quint32 size = quint32(e.data.size());
        const quint32 offset = quint32(out.size());

        o << quint32(0x04034b50) << quint16(20) << quint16(0x0800) << quint16(0)
          << dosTime << dosDate << crc << size << size
          << quint16(name.size()) << quint16(0);
        o.writeRawData(name.constData(), name.size());
        o.writeRawData(e.data.constData(), e.data.size());

        c << quint32(0x02014b50) << quint16(20) << quint16(20) << quint16(0x0800) << quint16(0)
          << dosTime << dosDate << crc << size << size
          << quint16(name.size()) << quint16(0) << quint16(0)
          << quint16(0) << quint16(0) << quint32(0) << offset;
        c.writeRawData(name.constData(), name.size());
    }

    const quint32 centralOffset = quint32(out.size());
    out.append(central);
    QByteArray tail;
    QDataStream end(&tail, QIODevice::WriteOnly);
    end.setByteOrder(QDataStream::LittleEndian);
    end << quint32(0x06054b50) << quint16(0) << quint16(0)
        << quint16(entries.size()) << quint16(entries.size())
        << quint32(central.size()) << centralOffset << quint16(0);
    out.append(tail);
    return out;
}

// Экранирование для XML. Управляющие символы, недопустимые в XML, отбрасываются
inline QString xmlEscape(const QString &text)
{
    QString r;
    r.reserve(text.size());
    for (const QChar ch : text) {
        const ushort u = ch.unicode();
        if (u < 0x20 && u != 0x09 && u != 0x0A && u != 0x0D)
            continue;
        switch (u) {
        case '&':  r += QStringLiteral("&amp;"); break;
        case '<':  r += QStringLiteral("&lt;"); break;
        case '>':  r += QStringLiteral("&gt;"); break;
        case '"':  r += QStringLiteral("&quot;"); break;
        default:   r += ch;
        }
    }
    return r;
}

inline QString cellText(const QVariant &v)
{
    if (!v.isValid() || v.isNull())
        return QString();
    if (v.typeId() == QMetaType::QDate)
        return v.toDate().toString(QStringLiteral("dd.MM.yyyy"));
    if (v.typeId() == QMetaType::QDateTime)
        return v.toDateTime().toString(QStringLiteral("dd.MM.yyyy HH:mm"));
    if (v.typeId() == QMetaType::Bool)
        return v.toBool() ? QCoreApplication::translate("OfficeExport", "да") : QCoreApplication::translate("OfficeExport", "нет");
    return v.toString();
}

inline bool isNumber(const QVariant &v)
{
    switch (v.typeId()) {
    case QMetaType::Int: case QMetaType::UInt: case QMetaType::LongLong:
    case QMetaType::ULongLong: case QMetaType::Double: case QMetaType::Float:
        return true;
    default:
        return false;
    }
}

inline QByteArray xmlBytes(const QString &body)
{
    return (QStringLiteral("<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?>\n")
            + body).toUtf8();
}

// Возвращает текст ошибки или пустую строку
inline QString saveBytes(const QString &path, const QByteArray &bytes)
{
    QFile file(path);
    if (!file.open(QIODevice::WriteOnly | QIODevice::Truncate))
        return QCoreApplication::translate("OfficeExport", "Не удалось создать файл: %1").arg(file.errorString());
    if (file.write(bytes) != bytes.size())
        return QCoreApplication::translate("OfficeExport", "Не удалось записать файл: %1").arg(file.errorString());
    return QString();
}

// ---------------- Word ----------------
inline QString writeDocx(const QString &path, const QString &title,
                         const QStringList &headers, const QList<QVariantList> &rows)
{
    const int cols = qMax(1, int(headers.size()));
    const int gridWidth = 15398 / cols; // альбомная A4 с полями 1,27 см

    auto cell = [&](const QString &text, bool header) {
        QString s = QStringLiteral("<w:tc><w:tcPr><w:tcW w:w=\"%1\" w:type=\"dxa\"/>").arg(gridWidth);
        if (header)
            s += QStringLiteral("<w:shd w:val=\"clear\" w:color=\"auto\" w:fill=\"D9D9D9\"/>");
        s += QStringLiteral("</w:tcPr><w:p><w:r>");
        s += QStringLiteral("<w:rPr>") + (header ? QStringLiteral("<w:b/>") : QString())
             + QStringLiteral("<w:sz w:val=\"18\"/></w:rPr>");
        s += QStringLiteral("<w:t xml:space=\"preserve\">") + xmlEscape(text) + QStringLiteral("</w:t>");
        s += QStringLiteral("</w:r></w:p></w:tc>");
        return s;
    };

    QString body;
    body += QStringLiteral("<w:p><w:r><w:rPr><w:b/><w:sz w:val=\"32\"/></w:rPr><w:t>")
            + xmlEscape(title) + QStringLiteral("</w:t></w:r></w:p>");
    body += QStringLiteral("<w:p><w:r><w:rPr><w:color w:val=\"666666\"/><w:sz w:val=\"20\"/></w:rPr><w:t>")
            + xmlEscape(QCoreApplication::translate("OfficeExport", "Сформировано: %1")
                        .arg(QDateTime::currentDateTime().toString(QStringLiteral("dd.MM.yyyy HH:mm"))))
            + QStringLiteral("</w:t></w:r></w:p>");

    body += QStringLiteral("<w:tbl><w:tblPr><w:tblW w:w=\"5000\" w:type=\"pct\"/><w:tblBorders>");
    for (const char *side : {"top", "left", "bottom", "right", "insideH", "insideV"})
        body += QStringLiteral("<w:%1 w:val=\"single\" w:sz=\"4\" w:space=\"0\" w:color=\"808080\"/>")
                    .arg(QLatin1String(side));
    body += QStringLiteral("</w:tblBorders></w:tblPr><w:tblGrid>");
    for (int i = 0; i < cols; ++i)
        body += QStringLiteral("<w:gridCol w:w=\"%1\"/>").arg(gridWidth);
    body += QStringLiteral("</w:tblGrid>");

    body += QStringLiteral("<w:tr><w:trPr><w:tblHeader/></w:trPr>");
    for (const QString &h : headers)
        body += cell(h, true);
    body += QStringLiteral("</w:tr>");
    for (const QVariantList &row : rows) {
        body += QStringLiteral("<w:tr>");
        for (int i = 0; i < headers.size(); ++i)
            body += cell(i < row.size() ? cellText(row.at(i)) : QString(), false);
        body += QStringLiteral("</w:tr>");
    }
    body += QStringLiteral("</w:tbl>");
    body += QStringLiteral("<w:p/><w:sectPr><w:pgSz w:w=\"16838\" w:h=\"11906\" w:orient=\"landscape\"/>"
                           "<w:pgMar w:top=\"720\" w:right=\"720\" w:bottom=\"720\" w:left=\"720\" "
                           "w:header=\"708\" w:footer=\"708\" w:gutter=\"0\"/></w:sectPr>");

    QList<ZipEntry> files;
    files.append(ZipEntry{QStringLiteral("[Content_Types].xml"), xmlBytes(QStringLiteral(
        "<Types xmlns=\"http://schemas.openxmlformats.org/package/2006/content-types\">"
        "<Default Extension=\"rels\" ContentType=\"application/vnd.openxmlformats-package.relationships+xml\"/>"
        "<Default Extension=\"xml\" ContentType=\"application/xml\"/>"
        "<Override PartName=\"/word/document.xml\" "
        "ContentType=\"application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml\"/>"
        "</Types>"))});
    files.append(ZipEntry{QStringLiteral("_rels/.rels"), xmlBytes(QStringLiteral(
        "<Relationships xmlns=\"http://schemas.openxmlformats.org/package/2006/relationships\">"
        "<Relationship Id=\"rId1\" "
        "Type=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument\" "
        "Target=\"word/document.xml\"/></Relationships>"))});
    files.append(ZipEntry{QStringLiteral("word/document.xml"), xmlBytes(
        QStringLiteral("<w:document xmlns:w=\"http://schemas.openxmlformats.org/wordprocessingml/2006/main\">"
                       "<w:body>") + body + QStringLiteral("</w:body></w:document>"))});

    return saveBytes(path, buildZip(files));
}

// ---------------- Excel ----------------
inline QString columnName(int index) // 0 -> A, 26 -> AA
{
    QString name;
    for (int n = index; n >= 0; n = n / 26 - 1)
        name.prepend(QChar('A' + n % 26));
    return name;
}

inline QString sheetTitle(QString title)
{
    for (const QChar bad : QStringLiteral("[]:*?/\\"))
        title.remove(bad);
    title = title.trimmed().left(31);
    return title.isEmpty() ? QCoreApplication::translate("OfficeExport", "Отчёт") : title;
}

inline QString writeXlsx(const QString &path, const QString &title,
                         const QStringList &headers, const QList<QVariantList> &rows)
{
    QList<int> widths;
    for (const QString &h : headers)
        widths.append(h.size());

    QString data;
    data += QStringLiteral("<row r=\"1\">");
    for (int c = 0; c < headers.size(); ++c)
        data += QStringLiteral("<c r=\"%1%2\" t=\"inlineStr\" s=\"1\"><is><t>%3</t></is></c>")
                    .arg(columnName(c)).arg(1).arg(xmlEscape(headers.at(c)));
    data += QStringLiteral("</row>");

    for (int r = 0; r < rows.size(); ++r) {
        const QVariantList &row = rows.at(r);
        data += QStringLiteral("<row r=\"%1\">").arg(r + 2);
        for (int c = 0; c < headers.size() && c < row.size(); ++c) {
            const QVariant &v = row.at(c);
            if (!v.isValid() || v.isNull())
                continue;
            const QString ref = columnName(c) + QString::number(r + 2);
            if (isNumber(v)) {
                data += QStringLiteral("<c r=\"%1\"><v>%2</v></c>").arg(ref, v.toString());
                widths[c] = qMax(widths[c], int(v.toString().size()));
            } else {
                const QString text = cellText(v);
                data += QStringLiteral("<c r=\"%1\" t=\"inlineStr\"><is><t xml:space=\"preserve\">%2</t></is></c>")
                            .arg(ref, xmlEscape(text));
                widths[c] = qMax(widths[c], int(text.size()));
            }
        }
        data += QStringLiteral("</row>");
    }

    QString cols = QStringLiteral("<cols>");
    for (int c = 0; c < widths.size(); ++c)
        cols += QStringLiteral("<col min=\"%1\" max=\"%1\" width=\"%2\" customWidth=\"1\"/>")
                    .arg(c + 1).arg(qBound(8, widths.at(c) + 3, 60));
    cols += QStringLiteral("</cols>");

    QList<ZipEntry> files;
    files.append(ZipEntry{QStringLiteral("[Content_Types].xml"), xmlBytes(QStringLiteral(
        "<Types xmlns=\"http://schemas.openxmlformats.org/package/2006/content-types\">"
        "<Default Extension=\"rels\" ContentType=\"application/vnd.openxmlformats-package.relationships+xml\"/>"
        "<Default Extension=\"xml\" ContentType=\"application/xml\"/>"
        "<Override PartName=\"/xl/workbook.xml\" "
        "ContentType=\"application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml\"/>"
        "<Override PartName=\"/xl/worksheets/sheet1.xml\" "
        "ContentType=\"application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml\"/>"
        "<Override PartName=\"/xl/styles.xml\" "
        "ContentType=\"application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml\"/>"
        "</Types>"))});
    files.append(ZipEntry{QStringLiteral("_rels/.rels"), xmlBytes(QStringLiteral(
        "<Relationships xmlns=\"http://schemas.openxmlformats.org/package/2006/relationships\">"
        "<Relationship Id=\"rId1\" "
        "Type=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument\" "
        "Target=\"xl/workbook.xml\"/></Relationships>"))});
    files.append(ZipEntry{QStringLiteral("xl/workbook.xml"), xmlBytes(
        QStringLiteral("<workbook xmlns=\"http://schemas.openxmlformats.org/spreadsheetml/2006/main\" "
                       "xmlns:r=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships\">"
                       "<sheets><sheet name=\"") + xmlEscape(sheetTitle(title))
        + QStringLiteral("\" sheetId=\"1\" r:id=\"rId1\"/></sheets></workbook>"))});
    files.append(ZipEntry{QStringLiteral("xl/_rels/workbook.xml.rels"), xmlBytes(QStringLiteral(
        "<Relationships xmlns=\"http://schemas.openxmlformats.org/package/2006/relationships\">"
        "<Relationship Id=\"rId1\" "
        "Type=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet\" "
        "Target=\"worksheets/sheet1.xml\"/>"
        "<Relationship Id=\"rId2\" "
        "Type=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles\" "
        "Target=\"styles.xml\"/></Relationships>"))});
    files.append(ZipEntry{QStringLiteral("xl/styles.xml"), xmlBytes(QStringLiteral(
        "<styleSheet xmlns=\"http://schemas.openxmlformats.org/spreadsheetml/2006/main\">"
        "<fonts count=\"2\"><font><sz val=\"11\"/><name val=\"Calibri\"/></font>"
        "<font><b/><sz val=\"11\"/><name val=\"Calibri\"/></font></fonts>"
        "<fills count=\"2\"><fill><patternFill patternType=\"none\"/></fill>"
        "<fill><patternFill patternType=\"gray125\"/></fill></fills>"
        "<borders count=\"1\"><border><left/><right/><top/><bottom/><diagonal/></border></borders>"
        "<cellStyleXfs count=\"1\"><xf numFmtId=\"0\" fontId=\"0\" fillId=\"0\" borderId=\"0\"/></cellStyleXfs>"
        "<cellXfs count=\"2\"><xf numFmtId=\"0\" fontId=\"0\" fillId=\"0\" borderId=\"0\" xfId=\"0\"/>"
        "<xf numFmtId=\"0\" fontId=\"1\" fillId=\"0\" borderId=\"0\" xfId=\"0\" applyFont=\"1\"/></cellXfs>"
        "</styleSheet>"))});
    files.append(ZipEntry{QStringLiteral("xl/worksheets/sheet1.xml"), xmlBytes(
        QStringLiteral("<worksheet xmlns=\"http://schemas.openxmlformats.org/spreadsheetml/2006/main\">"
                       "<sheetViews><sheetView workbookViewId=\"0\"><pane ySplit=\"1\" topLeftCell=\"A2\" "
                       "activePane=\"bottomLeft\" state=\"frozen\"/></sheetView></sheetViews>")
        + cols + QStringLiteral("<sheetData>") + data + QStringLiteral("</sheetData></worksheet>"))});

    return saveBytes(path, buildZip(files));
}

} // namespace OfficeExport

#endif // OFFICEEXPORT_H
