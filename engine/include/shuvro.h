// SPDX-License-Identifier: MPL-2.0
#ifndef SHUVRO_H
#define SHUVRO_H

// Every call takes and returns UTF-8 JSON; see engine/src/ffi.rs. An engine may
// be used by one thread at a time.
typedef struct ShuvroEngine ShuvroEngine;

ShuvroEngine *_Nullable shuvro_new(const char *_Nullable folder);
char *_Nullable shuvro_call(ShuvroEngine *_Nonnull engine, const char *_Nonnull request);
void shuvro_release(char *_Nullable reply);
void shuvro_free(ShuvroEngine *_Nullable engine);

#endif
