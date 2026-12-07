#ifndef CONTENTBACKEN_H
#define CONTENTBACKEN_H

#include "moduleAPI.h"

class ContentBackend : public QObject {
    Q_OBJECT

public:
    explicit ContentBackend(Context ctx) : m_ctx(ctx) {}


private:
    Context m_ctx;
};

#endif // CONTENTBACKEN_H
