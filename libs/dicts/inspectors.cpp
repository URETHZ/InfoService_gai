#include "ICrudBackend.h"
#include "inputCheck.h"
#include <QCoreApplication>
#include <QVariant>
#include <QStringList>
#include <memory>
#include "tableModel.h"

namespace {

const char *kTable = R"(maindatabase."Инспектор")";

// Допустимые значения enum_звание
const QStringList kRanks = {
    QStringLiteral("лейтенант"),
    QStringLiteral("старший лейтенант"),
    QStringLiteral("капитан"),
    QStringLiteral("майор"),
    QStringLiteral("подполковник"),
    QStringLiteral("полковник")
};

bool hasValue(const QVariant &v)
{
    return v.isValid() && !v.isNull() && !v.toString().trimmed().isEmpty();
}

QVariant nullText() { return QVariant(QMetaType(QMetaType::QString)); }

} // namespace

// Справочник «Инспекторы»: id, Фамилия, Имя, Отчество (NULL допустим), Звание (enum)
class InspectorModule : public ICrudBackend {
public:
    explicit InspectorModule(Context ctx)
        : ICrudBackend(ctx), m_model(std::make_unique<TableModel>())
    {
        m_model->setColumnOrder({
            QStringLiteral("id"),
            QStringLiteral("Фамилия"),
            QStringLiteral("Имя"),
            QStringLiteral("Отчество"),
            QStringLiteral("Звание")
        });
    }

    QAbstractItemModel *model() const override { return m_model.get(); }
    QString title() const override { return QCoreApplication::translate("InspectorModule", "Инспекторы"); }
    void setModelData(const QVariantList &rows) override { m_model->setData(rows); }

    // Пустой запрос - таблица целиком, иначе пользовательский SELECT
    Q_INVOKABLE void loadData(const QString &userSql = QString()) override
    {
        if (!canSelect()) {
            setError(QCoreApplication::translate("InspectorModule", "Недостаточно прав для чтения"));
            return;
        }
        const QString sql = userSql.trimmed().isEmpty()
                                ? QString::fromUtf8(R"sql(
SELECT id, "Фамилия", "Имя", "Отчество", "Звание"::text AS "Звание"
FROM maindatabase."Инспектор"
ORDER BY id
)sql")
                                : userSql;

        QVariantMap params;
        const QByteArray utf8 = sql.toUtf8();
        const int id = getContext().executeQuery(this, utf8.constData(), &params,
                                                 &ICrudBackend::selectCallback, MAINSCHEMA);
        if (id == -1)
            setError(QCoreApplication::translate("InspectorModule", "Не удалось отправить запрос"));
    }

    Q_INVOKABLE bool addRow(const QVariantMap &values) override
    {
        if (!canAdd()) {
            setError(QCoreApplication::translate("InspectorModule", "Недостаточно прав для добавления"));
            return false;
        }
        QVariantMap params;
        if (!collect(values, params, true))
            return false;

        const QString sql = QStringLiteral(
                                "INSERT INTO %1 (\"Фамилия\", \"Имя\", \"Отчество\", \"Звание\") "
                                "VALUES (:last, :first, :middle, CAST(:rank AS maindatabase.\"enum_звание\"))")
                                .arg(QString::fromUtf8(kTable));
        return run(sql, params);
    }

    // row - значение столбца id
    Q_INVOKABLE bool editRow(int row, const QVariantMap &values) override
    {
        if (!canEdit()) {
            setError(QCoreApplication::translate("InspectorModule", "Недостаточно прав для изменения"));
            return false;
        }
        QVariantMap params;
        if (!collect(values, params, true))
            return false;
        params.insert(QStringLiteral(":id"), row);

        const QString sql = QStringLiteral(
                                "UPDATE %1 SET \"Фамилия\" = :last, \"Имя\" = :first, \"Отчество\" = :middle, "
                                "\"Звание\" = CAST(:rank AS maindatabase.\"enum_звание\") WHERE id = :id")
                                .arg(QString::fromUtf8(kTable));
        return run(sql, params);
    }

    // Если на инспектора ссылаются ТехОсмотр или ДТП, БД отклонит удаление -
    // текст ошибки попадёт в поле ответа
    Q_INVOKABLE bool removeRow(int row) override
    {
        if (!canDelete()) {
            setError(QCoreApplication::translate("InspectorModule", "Недостаточно прав для удаления"));
            return false;
        }
        QVariantMap params;
        params.insert(QStringLiteral(":id"), row);
        const QString sql = QStringLiteral("DELETE FROM %1 WHERE id = :id")
                                .arg(QString::fromUtf8(kTable));
        return run(sql, params);
    }

private:
    // Проверка и подготовка параметров :last, :first, :middle, :rank
    bool collect(const QVariantMap &values, QVariantMap &params, bool)
    {
        QString last  = values.value(QStringLiteral("Фамилия")).toString().trimmed();
        QString first = values.value(QStringLiteral("Имя")).toString().trimmed();
        const QString rank  = values.value(QStringLiteral("Звание")).toString().trimmed().toLower();

        if (last.isEmpty())  { setError(QCoreApplication::translate("InspectorModule", "Не заполнено поле: Фамилия")); return false; }
        if (first.isEmpty()) { setError(QCoreApplication::translate("InspectorModule", "Не заполнено поле: Имя"));     return false; }
        if (rank.isEmpty())  { setError(QCoreApplication::translate("InspectorModule", "Не заполнено поле: Звание"));  return false; }
        if (!kRanks.contains(rank)) {
            setError(QCoreApplication::translate("InspectorModule", "Неизвестное звание. Допустимо: %1").arg(kRanks.join(QStringLiteral(", "))));
            return false;
        }

        // Формат ФИО: буквы, пробел, дефис, апостроф; не длиннее 50 символов (varchar(50))
        QString error;
        QString middle = values.value(QStringLiteral("Отчество")).toString().trimmed();
        if (!InputCheck::personName(QStringLiteral("Фамилия"), last, 50, error)
            || !InputCheck::personName(QStringLiteral("Имя"), first, 50, error)
            || !InputCheck::personName(QStringLiteral("Отчество"), middle, 50, error)) {
            setError(error);
            return false;
        }

        params.insert(QStringLiteral(":last"), last);
        params.insert(QStringLiteral(":first"), first);
        params.insert(QStringLiteral(":middle"), middle.isEmpty() ? nullText() : QVariant(middle));
        params.insert(QStringLiteral(":rank"), rank);
        return true;
    }

    // INSERT/UPDATE/DELETE; после успеха modifyCallback перезагружает таблицу
    bool run(const QString &sql, const QVariantMap &params)
    {
        const QByteArray utf8 = sql.toUtf8();
        const int id = getContext().executeQuery(this, utf8.constData(), &params,
                                                 &ICrudBackend::modifyCallback, MAINSCHEMA);
        if (id == -1) {
            setError(QCoreApplication::translate("InspectorModule", "Не удалось отправить запрос"));
            return false;
        }
        return true;
    }

    std::unique_ptr<TableModel> m_model;
};

// Фабрика для меню: systemval.menu.func_name = 'Inspector'
MODULE_EXPORT void *Inspector(Context ctx)
{
    return static_cast<void *>(new InspectorModule(ctx));
}