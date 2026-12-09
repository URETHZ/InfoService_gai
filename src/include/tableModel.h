#ifndef TABLEMODEL_H
#define TABLEMODEL_H

#include <QAbstractTableModel>
#include <QVariantList>
#include <QVariantMap>
#include <QStringList>
#include <QDate>
#include <QDateTime>
#include <QMetaType>
#include <algorithm>

class TableModel : public QAbstractTableModel {
    Q_OBJECT
    // Текущая сортировка (по клику на заголовок): имя столбца и направление
    Q_PROPERTY(QString sortKey READ sortKey NOTIFY sortChanged)
    Q_PROPERTY(bool sortAscending READ sortAscending NOTIFY sortChanged)
public:
    explicit TableModel(QObject *parent = nullptr) : QAbstractTableModel(parent) {}

    // ОБЯЗАТЕЛЬНЫЕ МЕТОДЫ
    int rowCount(const QModelIndex &parent = QModelIndex()) const override {
        if (parent.isValid()) return 0;
        return m_data.size();
    }

    int columnCount(const QModelIndex &parent = QModelIndex()) const override {
        if (parent.isValid()) return 0;
        return m_visible.size();   // скрытые столбцы таблицей не показываются
    }

    // Заменяем метод roleNames()
    QHash<int, QByteArray> roleNames() const override {
        QHash<int, QByteArray> roles;

        // ОБЯЗАТЕЛЬНО: добавляем базовую роль DisplayRole
        roles[Qt::DisplayRole] = "display";

        // Кастомные роли для каждой колонки
        for (int i = 0; i < m_headers.size(); ++i) {
            roles[Qt::UserRole + i] = m_headers[i].toUtf8();
        }
        return roles;
    }

    // data(): DisplayRole берёт столбец из index (только видимые), пользовательские роли
    // (UserRole + n) дают доступ к любому столбцу по имени, в том числе скрытому
    QVariant data(const QModelIndex &index, int role = Qt::DisplayRole) const override {
        if (!index.isValid() || index.row() >= m_data.size()) return QVariant();

        QString header;
        if (role == Qt::DisplayRole) {
            if (index.column() < 0 || index.column() >= m_visible.size()) return QVariant();
            header = m_visible.at(index.column());
        } else if (role >= Qt::UserRole) {
            const int col = role - Qt::UserRole;
            if (col < 0 || col >= m_headers.size()) return QVariant();
            header = m_headers.at(col);
        } else {
            return QVariant();
        }
        return m_data.at(index.row()).toMap().value(header);
    }

    // Заголовки для отображения в шапке таблицы (только видимые столбцы)
    QVariant headerData(int section, Qt::Orientation orientation, int role = Qt::DisplayRole) const override {
        if (role == Qt::DisplayRole && orientation == Qt::Horizontal
            && section >= 0 && section < m_visible.size()) {
            return m_visible.at(section);
        }
        return QVariant();
    }

    // Значение ячейки по имени столбца - работает и для скрытых столбцов (например, id внешних ключей)
    Q_INVOKABLE QVariant value(int row, const QString &column) const {
        if (row < 0 || row >= m_data.size()) return QVariant();
        return m_data.at(row).toMap().value(column);
    }

    void setData(const QVariantList &newData) {
        beginResetModel(); // Говорим QML: "Сейчас всё изменится, подожди"

        m_data = newData;
        m_headers.clear();

        // Если данные пришли, берем имена колонок из первого словаря (ключа)
        if (!m_data.isEmpty()) {
            const QStringList keys = m_data.first().toMap().keys(); // QVariantMap: по алфавиту
            // Заданный порядок столбцов: сначала они, остальные следом
            for (const QString &name : m_order)
                if (keys.contains(name))
                    m_headers.append(name);
            for (const QString &name : keys)
                if (!m_headers.contains(name))
                    m_headers.append(name);
        }

        m_visible.clear();
        for (const QString &name : std::as_const(m_headers))
            if (!m_hidden.contains(name))
                m_visible.append(name);

        // Сортировка сохраняется при перезагрузке данных; если столбца больше нет - сбрасывается
        if (!m_sortKey.isEmpty() && !m_headers.contains(m_sortKey)) {
            m_sortKey.clear();
            emit sortChanged();
        }
        applySort();

        endResetModel();   // Говорим QML: "Я закончил, перерисуй таблицу"
    }

    // Сортировка по видимому столбцу: повторный клик меняет направление
    Q_INVOKABLE void sortByColumn(int column) {
        if (column < 0 || column >= m_visible.size()) return;
        const QString name = m_visible.at(column);
        beginResetModel();
        if (m_sortKey == name) {
            m_sortAsc = !m_sortAsc;
        } else {
            m_sortKey = name;
            m_sortAsc = true;
        }
        applySort();
        endResetModel();
        emit sortChanged();
    }

    QString sortKey() const { return m_sortKey; }
    bool sortAscending() const { return m_sortAsc; }

    // Порядок столбцов (QVariantMap его не хранит). Действует со следующего setData();
    // пустой список - столбцы по алфавиту
    void setColumnOrder(const QStringList &order) { m_order = order; }

    // Скрытые столбцы: данные остаются в модели (value(), роли), но в таблице не видны.
    // Действует со следующего setData()
    void setHiddenColumns(const QStringList &hidden) { m_hidden = hidden; }

signals:
    void sortChanged();

private:
    // Числа - как числа, даты ДД.ММ.ГГГГ - как даты, остальное - строки без учёта регистра.
    // Пустые значения всегда идут первыми при сортировке по возрастанию
    static int compareValues(const QVariant &a, const QVariant &b) {
        const bool an = !a.isValid() || a.isNull() || a.toString().isEmpty();
        const bool bn = !b.isValid() || b.isNull() || b.toString().isEmpty();
        if (an || bn) return an == bn ? 0 : (an ? -1 : 1);

        auto isNum = [](const QVariant &v) {
            switch (v.metaType().id()) {
            case QMetaType::Int: case QMetaType::UInt: case QMetaType::LongLong:
            case QMetaType::ULongLong: case QMetaType::Double: case QMetaType::Float:
                return true;
            default: return false;
            }
        };
        bool okA = false, okB = false;
        double da = 0, db = 0;
        if (isNum(a) && isNum(b)) { da = a.toDouble(); db = b.toDouble(); okA = okB = true; }
        else {
            const QString sa = a.toString().trimmed(), sb = b.toString().trimmed();
            // дата со временем (столбец «Дата и время» в разделе ДТП)
            const QDateTime ta = QDateTime::fromString(sa, QStringLiteral("dd.MM.yyyy HH:mm"));
            const QDateTime tb = QDateTime::fromString(sb, QStringLiteral("dd.MM.yyyy HH:mm"));
            if (ta.isValid() && tb.isValid()) return ta < tb ? -1 : (ta > tb ? 1 : 0);
            const QDate qa = QDate::fromString(sa, QStringLiteral("dd.MM.yyyy"));
            const QDate qb = QDate::fromString(sb, QStringLiteral("dd.MM.yyyy"));
            if (qa.isValid() && qb.isValid()) return qa < qb ? -1 : (qa > qb ? 1 : 0);
            da = QString(sa).replace(QLatin1Char(','), QLatin1Char('.')).toDouble(&okA);
            db = QString(sb).replace(QLatin1Char(','), QLatin1Char('.')).toDouble(&okB);
        }
        if (okA && okB) return da < db ? -1 : (da > db ? 1 : 0);
        return a.toString().compare(b.toString(), Qt::CaseInsensitive);
    }

    void applySort() {
        if (m_sortKey.isEmpty() || m_data.isEmpty()) return;
        const QString key = m_sortKey;
        const bool asc = m_sortAsc;
        std::stable_sort(m_data.begin(), m_data.end(), [&](const QVariant &x, const QVariant &y) {
            const int c = compareValues(x.toMap().value(key), y.toMap().value(key));
            return asc ? c < 0 : c > 0;
        });
    }

    QString m_sortKey;
    bool m_sortAsc = true;
    QStringList m_order;
    QStringList m_hidden;    // имена скрытых столбцов
    QStringList m_visible;   // m_headers без скрытых - то, что видит таблица
    QVariantList m_data;     // Сами данные
    QStringList m_headers;   // Названия колонок
};

#endif // TABLEMODEL_H
