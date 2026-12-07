#include "contentBacken.h"

MODULE_EXPORT void *About(Context ctx)
{
    return static_cast<void *>(new ContentBackend(ctx));
}