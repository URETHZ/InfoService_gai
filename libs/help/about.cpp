#include "aboutBackend.h"

// Фабрика для меню: systemval.menu.func_name = 'About'
MODULE_EXPORT void *About(Context ctx)
{
    return static_cast<void *>(new AboutBackend(ctx));
}