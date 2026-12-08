#ifndef ICRUDBACKEND_H
#define ICRUDBACKEND_H

#include <QObject>
#include <QString>
#include <QUrl>
#include <QDir>
#include <QStandardPaths>
#include <QRegularExpression>
#include <QAbstractItemModel>
#include "IBackend.h"
#include "officeExport.h"

// контракт для .dll модулей, реализущих работу со справочниками
class ICrudBackend : public IBackend {
    Q_OBJECT
    Q_PROPERTY(QString title READ title CONSTANT)
    Q_PROPERTY(QString defaultFileName READ defaultFileName CONSTANT)
    Q_PROPERTY(QString defaultExportDir READ defaultExportDir CONSTANT)
    Q_PROPERTY(QString lastInfo READ lastInfo NOTIFY infoChanged)
public:
    ICrudBackend(Context ctx) : IBackend(ctx) {}

    // Название справочника: заголовок в документе и имя листа при выгрузке.
    // Наследник переопределяет, чтобы дать своё название
    virtual QString title() const { return tr("Справочник"); }
    QString defaultFileName() const { return title(); }
    // Папка «Документы» текущего пользователя
    QString defaultExportDir() const {
        return QStandardPaths::writableLocation(QStandardPaths::DocumentsLocation);
    }
    QString lastInfo() const { return m_lastInfo; }

    // Выгрузка того, что сейчас показано в таблице (как в отчётах). Возвращает true при успехе;
    // результат (путь к файлу или причина отказа) приходит через lastInfo / lastError
    Q_INVOKABLE bool exportToWord(const QString &dir, const QString &fileName) {
        return exportTable(dir, fileName, QStringLiteral(".docx"));
    }
    Q_INVOKABLE bool exportToExcel(const QString &dir, const QString &fileName) {
        return exportTable(dir, fileName, QStringLiteral(".xlsx"));
    }

    Q_INVOKABLE QString toLocalPath(const QUrl &url) const {
        return QDir::toNativeSeparators(url.toLocalFile());
    }
    Q_INVOKABLE QUrl toUrl(const QString &path) const { return QUrl::fromLocalFile(path); }
    Q_INVOKABLE QString nativePath(const QString &path) const {
        return QDir::toNativeSeparators(path);
    }
    // Сбрасывает ошибку и информационное сообщение (в поле ответа снова «OK»)
    Q_INVOKABLE void clearStatus() {
        clearInfo();
        clearError();
    }

    Q_INVOKABLE virtual bool addRow(const QVariantMap &values) = 0;
    Q_INVOKABLE virtual bool editRow(int row, const QVariantMap &values) = 0;
    Q_INVOKABLE virtual bool removeRow(int row) = 0;

    // INSERT/UPDATE/DELETE выполнен: перезагружаем таблицу запросом по умолчанию
    static void userModifyCallback(void *user, int, const QVariantList &, const char *error) {
        ICrudBackend *self = static_cast<ICrudBackend *>(user);
        if (error)
            // error живёт только внутри вызова — копируем сразу
            self->setError(friendlySqlError(QString::fromUtf8(error)));
        else
            self->loadData(); // при успехе сам сбросит ошибку
    }

    // --- Типовые отказы PostgreSQL: текст для человека вместо текста драйвера ---

    // Таблица, которая ссылается на удаляемую запись
    static QString referencingTable(const QString &raw) {
        const auto opt = QRegularExpression::CaseInsensitiveOption;

        // DETAIL: Key (id_Улицы)=(3) is still referenced from table "Адрес".
        static const QRegularExpression detail(
            QStringLiteral("(?:still referenced from table|ссылки в таблице)\\s+\"([^\"]+)\""), opt);
        auto m = detail.match(raw);
        if (m.hasMatch())
            return m.captured(1);

        // ERROR: ... violates foreign key constraint "..." on table "Адрес"
        static const QRegularExpression onTable(QStringLiteral("on table\\s+\"([^\"]+)\""), opt);
        m = onTable.match(raw);
        if (m.hasMatch())
            return m.captured(1);

        // имя ограничения: "Адрес_id_Улицы_fkey"
        static const QRegularExpression fkey(QStringLiteral("\"([^\"]+?)_id_[^\"]*_fkey\""), opt);
        m = fkey.match(raw);
        if (m.hasMatch())
            return m.captured(1);

        return QString();
    }

    static QString friendlySqlError(const QString &raw) {
        const QString low = raw.toLower();
        const auto has = [&low](const char *s) { return low.contains(QLatin1String(s)); };

        // 23503 — foreign_key_violation
        if (raw.contains(QLatin1String("23503")) || has("foreign key")
            || low.contains(QStringLiteral("внешнего ключа"))) {
            const QString table = referencingTable(raw);
            const bool onDelete = has("update or delete on table")
                                  || low.contains(QStringLiteral("update или delete"));
            if (onDelete)
                return table.isEmpty()
                           ? QObject::tr("Запись нельзя удалить: на неё ссылаются другие записи.\n"
                                         "Сначала удалите или переназначьте связанные записи.")
                           : QObject::tr("Запись нельзя удалить: на неё ссылаются записи таблицы «%1».\n"
                                         "Сначала удалите или переназначьте связанные записи.").arg(table);
            return table.isEmpty()
                       ? QObject::tr("Указана ссылка на несуществующую запись. Выберите значение из справочника.")
                       : QObject::tr("В таблице «%1» нет записи с таким идентификатором.").arg(table);
        }

        // 23505 — unique_violation
        if (raw.contains(QLatin1String("23505")) || has("duplicate key")
            || low.contains(QStringLiteral("повторяющееся значение")))
            return QObject::tr("Такая запись уже существует: значение должно быть уникальным.");

        // 23502 — not_null_violation
        if (raw.contains(QLatin1String("23502")) || has("null value in column"))
            return QObject::tr("Не заполнено обязательное поле.");

        // 22001 — string_data_right_truncation
        if (raw.contains(QLatin1String("22001")) || has("value too long"))
            return QObject::tr("Слишком длинное значение для этого поля.");

        return raw; // всё остальное — как есть, для поля ответа
    }
    static void selectCallback(void* user, int requestId, const QVariantList &rows, const char* error) {
        ICrudBackend* self = static_cast<ICrudBackend*>(user);
        if (!error) {
            self->setModelData(rows);
            self->clearStatus();
        } else {
            self->setError(error);
        }
    }

    static void modifyCallback(void* user, int requestId, const QVariantList &rows, const char* error) {
        ICrudBackend* self = static_cast<ICrudBackend*>(user);
        if (!error) {
            self->loadData();
        } else {
            self->setError(error);
        }
    }
    void virtual setModelData(const QVariantList &rows) = 0;

signals:
    void infoChanged(); // изменилось информационное сообщение

private:
    void clearInfo() {
        if (m_lastInfo.isEmpty())
            return;
        m_lastInfo.clear();
        emit infoChanged();
    }
    // Одновременно показывается что-то одно: ошибка или сообщение
    void setInfo(const QString &info) {
        clearError();
        if (m_lastInfo == info)
            return;
        m_lastInfo = info;
        emit infoChanged();
    }
    bool failExport(const QString &error) {
        clearInfo();
        setError(error);
        return false;
    }

    bool exportTable(const QString &dir, const QString &fileName, const QString &ext) {
        if (!canSelect())
            return failExport(tr("Недостаточно прав для выгрузки"));
        QAbstractItemModel *m = model();
        if (!m || m->columnCount() == 0 || m->rowCount() == 0)
            return failExport(tr("Нет данных для выгрузки"));

        QString name = fileName.trimmed();
        if (name.endsWith(ext, Qt::CaseInsensitive))
            name.chop(ext.size());
        if (name.isEmpty())
            return failExport(tr("Укажите имя файла"));
        static const QRegularExpression forbiddenCharsRegex(QStringLiteral("[\\\\/:*?\"<>|]"));
        if (name.contains(forbiddenCharsRegex))
            return failExport(tr("В имени файла нельзя использовать символы \\ / : * ? \" < > |"));
        if (dir.trimmed().isEmpty())
            return failExport(tr("Выберите папку для сохранения"));
        QDir target(dir);
        if (!target.exists() && !target.mkpath(QStringLiteral(".")))
            return failExport(tr("Не удалось создать папку: %1").arg(QDir::toNativeSeparators(dir)));

        QStringList headers;
        for (int c = 0; c < m->columnCount(); ++c)
            headers << m->headerData(c, Qt::Horizontal, Qt::DisplayRole).toString();
        QList<QVariantList> rows;
        for (int r = 0; r < m->rowCount(); ++r) {
            QVariantList row;
            for (int c = 0; c < m->columnCount(); ++c)
                row << m->data(m->index(r, c), Qt::DisplayRole);
            rows.append(row);
        }

        const QString path = target.filePath(name + ext);
        const QString error = ext == QStringLiteral(".docx")
                                  ? OfficeExport::writeDocx(path, title(), headers, rows)
                                  : OfficeExport::writeXlsx(path, title(), headers, rows);
        if (!error.isEmpty())
            return failExport(error);
        setInfo(tr("Сохранено: %1").arg(QDir::toNativeSeparators(path)));
        return true;
    }

    QString m_lastInfo;
};
#endif // ICRUDBACKEND_H