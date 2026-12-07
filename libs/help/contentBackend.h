#ifndef CONTENTBACKEND_H
#define CONTENTBACKEND_H

#include <QObject>
#include <QString>
#include <QVariantList>
#include "moduleAPI.h"

// Раздел «Справка -> Содержание» (HELP.dll).
// chapters - список глав: [{ title: "...", text: "..." }, ...]; text - в формате Qt RichText.
// Тексты зашиты в content.cpp: справке не нужны ни БД, ни права на запись.
class ContentBackend : public QObject {
    Q_OBJECT
    Q_PROPERTY(QVariantList chapters READ chapters CONSTANT)
public:
    explicit ContentBackend(Context ctx);

    QVariantList chapters() const { return m_chapters; }

    // Текст главы по номеру; пустая строка, если номер вне диапазона
    Q_INVOKABLE QString chapterText(int index) const;

private:
    Context m_ctx;
    QVariantList m_chapters;
};

#endif // CONTENTBACKEND_H