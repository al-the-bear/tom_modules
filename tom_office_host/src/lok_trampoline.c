// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

// The C part of tom_office_host, built by hook/build.dart.
//
// 1. tom_lok_init_2: the headers' lok_init_2 is a static inline function,
//    which FFI cannot bind; this exports it (on Windows after adding
//    LibreOffice's program folder to the DLL search path).
// 2. tom_lok_callback: the callback registered with LibreOfficeKit. It runs
//    on LibreOffice's threads, and LibreOfficeKit frees the payload when it
//    returns, so it copies the payload (strdup) and hands the copy to the
//    Dart listener (a NativeCallable.listener, which returns at once). Dart
//    frees the copy with tom_lok_free.
// 3. The password answer. LibreOfficeKit asks for a password with a
//    DOCUMENT_PASSWORD(_TO_MODIFY) callback while documentLoadWithOptions
//    blocks the helper's thread, so a Dart listener cannot answer in time:
//    the trampoline answers from LibreOffice's thread with the answer the
//    helper armed before the load. It answers once per arming (a wrong
//    password is then answered NULL, which ends the load instead of asking
//    for ever), and records which kinds were asked for. The password never
//    reaches the Dart listener.

// strdup is POSIX: glibc declares it under -std=c11 only with this.
#if !defined(_MSC_VER) && !defined(_POSIX_C_SOURCE)
#define _POSIX_C_SOURCE 200809L
#endif

// LibreOfficeKitInit.h's Windows branch uses assert without including it.
#include <assert.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>

#define LOK_USE_UNSTABLE_API
#include "LibreOfficeKitInit.h"

// From LibreOfficeKitEnums.h, whose inline helpers are C++ only.
#define TOM_LOK_CALLBACK_DOCUMENT_PASSWORD 20
#define TOM_LOK_CALLBACK_DOCUMENT_PASSWORD_TO_MODIFY 21

typedef void (*TomLokListener)(int32_t type, char *payload, int64_t length,
                               intptr_t tag);

// The atomics: C11's <stdatomic.h> with clang and gcc. With MSVC the file
// is compiled as C++ (hook/build.dart), because LibreOfficeKitInit.h's
// Windows branch is C++ (reinterpret_cast); the Interlocked functions (full
// barriers) stand in for the atomics, and the exports keep C names.
#if defined(_MSC_VER)
#include <windows.h>
#ifdef __cplusplus
#define TOM_LOK_EXPORT extern "C" __declspec(dllexport)
#else
#define TOM_LOK_EXPORT __declspec(dllexport)
#endif
#define strdup _strdup
typedef volatile LONG tom_atomic_int;
typedef PVOID volatile tom_atomic_ptr;
#define tom_store_int(a, v) InterlockedExchange((a), (v))
#define tom_load_int(a) InterlockedCompareExchange((a), 0, 0)
#define tom_exchange_int(a, v) InterlockedExchange((a), (v))
#define tom_or_int(a, v) InterlockedOr((a), (v))
#define tom_store_ptr(a, v) InterlockedExchangePointer((a), (PVOID)(v))
#define tom_load_ptr(a) InterlockedCompareExchangePointer((a), NULL, NULL)
#else
#include <stdatomic.h>
#define TOM_LOK_EXPORT __attribute__((visibility("default")))
typedef atomic_int tom_atomic_int;
typedef _Atomic(void *) tom_atomic_ptr;
#define tom_store_int(a, v) atomic_store((a), (v))
#define tom_load_int(a) atomic_load(a)
#define tom_exchange_int(a, v) atomic_exchange((a), (v))
#define tom_or_int(a, v) atomic_fetch_or((a), (v))
#define tom_store_ptr(a, v) atomic_store((a), (void *)(v))
#define tom_load_ptr(a) atomic_load(a)
#endif

static tom_atomic_ptr g_listener = NULL;
static LibreOfficeKit *g_password_kit = NULL;
static char *g_password = NULL;
static tom_atomic_int g_password_armed = 0;
static tom_atomic_int g_password_asked = 0;

TOM_LOK_EXPORT LibreOfficeKit *tom_lok_init_2(const char *install_path,
                                              const char *user_profile_url) {
#if defined(_MSC_VER)
  // The libraries mergedlo.dll needs lie in LibreOffice's program folder,
  // which Windows does not search for a process started elsewhere: add it
  // to the DLL search path first (soffice.exe has it as its own folder).
  if (install_path != NULL) {
    wchar_t *folder = lok_string_to_wide_string(install_path);
    if (folder != NULL) {
      SetDllDirectoryW(folder);
      free(folder);
    }
  }
#endif
  return lok_init_2(install_path, user_profile_url);
}

TOM_LOK_EXPORT void tom_lok_set_listener(TomLokListener listener) {
  tom_store_ptr(&g_listener, listener);
}

// Arms the answer for the next password request ([password] NULL: cancel)
// and clears what was asked for.
TOM_LOK_EXPORT void tom_lok_set_password_answer(LibreOfficeKit *kit,
                                                const char *password) {
  free(g_password);
  g_password = password ? strdup(password) : NULL;
  g_password_kit = kit;
  tom_store_int(&g_password_asked, 0);
  tom_store_int(&g_password_armed, 1);
}

// Which password kinds LibreOfficeKit asked for since the last arming:
// bit 0 the password to open, bit 1 the password to modify; bit 2 when it
// asked again after the armed answer was used (a wrong password).
TOM_LOK_EXPORT int tom_lok_password_asked(void) {
  return tom_load_int(&g_password_asked);
}

TOM_LOK_EXPORT void tom_lok_callback(int type, const char *payload,
                                     void *data) {
  if ((type == TOM_LOK_CALLBACK_DOCUMENT_PASSWORD ||
       type == TOM_LOK_CALLBACK_DOCUMENT_PASSWORD_TO_MODIFY) &&
      g_password_kit != NULL && payload != NULL) {
    int kind = type == TOM_LOK_CALLBACK_DOCUMENT_PASSWORD ? 1 : 2;
    int armed = tom_exchange_int(&g_password_armed, 0);
    tom_or_int(&g_password_asked, armed ? kind : (kind | 4));
    g_password_kit->pClass->setDocumentPassword(g_password_kit, payload,
                                                armed ? g_password : NULL);
  }
  TomLokListener listener = (TomLokListener)tom_load_ptr(&g_listener);
  if (listener == NULL) return;
  size_t length = payload ? strlen(payload) : 0;
  char *copy = payload ? strdup(payload) : NULL;
  listener(type, copy, (int64_t)length, (intptr_t)data);
}

TOM_LOK_EXPORT LibreOfficeKitCallback tom_lok_callback_pointer(void) {
  return tom_lok_callback;
}

TOM_LOK_EXPORT void tom_lok_free(void *pointer) { free(pointer); }
