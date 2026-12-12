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
// 3. tom_lok_invoke: every LibreOfficeKit call of the helper goes through
//    it. On macOS and Linux it calls the function at once. On Windows the
//    helper runs LibreOffice in unipoll mode on a thread of its own
//    (tom_lok_init_loop), whose runLoop polls a queue of calls: LibreOffice's
//    windows belong to the thread that runs its main loop, and a call from
//    another thread that touches one (Calc's and Impress's loads do)
//    deadlocks with it.
// 4. The password answer. LibreOfficeKit asks for a password with a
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

// ---------------------------------------------------------------------------
// Calls on LibreOffice's thread

// A LibreOfficeKit function called with ten 64-bit integer arguments: the
// functions the helper calls this way take integers and pointers only, at
// most eight of them (all in registers on x64 and arm64, so the declared
// types do not matter), and a callee ignores the ones it does not take.
// paintPartTile (ten arguments: Apple's arm64 packs stack arguments by their
// size) and paintWindowDPI (a double) have typed wrappers.
typedef int64_t (*TomLokFn)(int64_t, int64_t, int64_t, int64_t, int64_t,
                            int64_t, int64_t, int64_t, int64_t, int64_t);
typedef void (*TomLokPaintDpiFn)(LibreOfficeKitDocument *, unsigned,
                                 unsigned char *, int, int, int, int, double);
typedef void (*TomLokPaintPartTileFn)(LibreOfficeKitDocument *,
                                      unsigned char *, int, int, int, int,
                                      int, int, int, int);

typedef struct TomLokJob {
  void *fn;
  int64_t a[10];
  double scale;
  int kind; // 0 generic, 1 paintWindowDPI, 2 paintPartTile
  int64_t result;
  volatile int done;
  struct TomLokJob *next;
} TomLokJob;

static int64_t tom_lok_run_job(TomLokJob *job) {
  if (job->kind == 1) {
    ((TomLokPaintDpiFn)job->fn)(
        (LibreOfficeKitDocument *)job->a[0], (unsigned)job->a[1],
        (unsigned char *)job->a[2], (int)job->a[3], (int)job->a[4],
        (int)job->a[5], (int)job->a[6], job->scale);
    return 0;
  }
  if (job->kind == 2) {
    ((TomLokPaintPartTileFn)job->fn)(
        (LibreOfficeKitDocument *)job->a[0], (unsigned char *)job->a[1],
        (int)job->a[2], (int)job->a[3], (int)job->a[4], (int)job->a[5],
        (int)job->a[6], (int)job->a[7], (int)job->a[8], (int)job->a[9]);
    return 0;
  }
  return ((TomLokFn)job->fn)(job->a[0], job->a[1], job->a[2], job->a[3],
                             job->a[4], job->a[5], job->a[6], job->a[7],
                             job->a[8], job->a[9]);
}

#if defined(_WIN32)

static CRITICAL_SECTION g_loop_cs;
static CONDITION_VARIABLE g_loop_jobs;
static CONDITION_VARIABLE g_loop_done;
static TomLokJob *g_loop_queue = NULL;
static volatile int g_loop_on = 0;
static volatile int g_loop_state = 0; // 0 starting, 1 ready, -1 failed
static DWORD g_loop_thread = 0;
static LibreOfficeKit *g_loop_kit = NULL;
static char *g_loop_install = NULL;
static char *g_loop_profile = NULL;

static void tom_lok_loop_signal(int state) {
  EnterCriticalSection(&g_loop_cs);
  g_loop_state = state;
  WakeAllConditionVariable(&g_loop_done);
  LeaveCriticalSection(&g_loop_cs);
}

// LibreOffice's main loop asks for events: run the queued calls, or wait for
// one at most timeoutUs (negative: until woken).
static int tom_lok_poll(void *data, int timeoutUs) {
  (void)data;
  if (g_loop_state == 0) tom_lok_loop_signal(1);
  EnterCriticalSection(&g_loop_cs);
  if (g_loop_queue == NULL && timeoutUs != 0) {
    SleepConditionVariableCS(&g_loop_jobs, &g_loop_cs,
                             timeoutUs < 0 ? INFINITE
                                           : (DWORD)(timeoutUs / 1000));
  }
  TomLokJob *jobs = g_loop_queue;
  g_loop_queue = NULL;
  LeaveCriticalSection(&g_loop_cs);
  // Oldest first (the queue is a stack).
  TomLokJob *ordered = NULL;
  while (jobs != NULL) {
    TomLokJob *next = jobs->next;
    jobs->next = ordered;
    ordered = jobs;
    jobs = next;
  }
  while (ordered != NULL) {
    TomLokJob *next = ordered->next;
    int64_t result = tom_lok_run_job(ordered);
    EnterCriticalSection(&g_loop_cs);
    ordered->result = result;
    ordered->done = 1;
    WakeAllConditionVariable(&g_loop_done);
    LeaveCriticalSection(&g_loop_cs);
    ordered = next;
  }
  return 0;
}

static void tom_lok_wake(void *data) {
  (void)data;
  EnterCriticalSection(&g_loop_cs);
  WakeAllConditionVariable(&g_loop_jobs);
  LeaveCriticalSection(&g_loop_cs);
}

// Sets [assignment] (`NAME=value`) where LibreOffice reads it: the process
// environment and the shared C runtime's copy (ucrtbase.dll), which was
// taken at start and is not refreshed by SetEnvironmentVariable; this DLL's
// own _putenv would change only its own runtime's copy.
static void tom_lok_setenv(const char *name, const char *value,
                           const char *assignment) {
  SetEnvironmentVariableA(name, value);
  HMODULE ucrt = GetModuleHandleW(L"ucrtbase.dll");
  if (ucrt != NULL) {
    typedef int (*PutenvFn)(const char *);
    PutenvFn shared = (PutenvFn)(void *)GetProcAddress(ucrt, "_putenv");
    if (shared != NULL) shared(assignment);
  }
  _putenv(assignment);
}

static DWORD WINAPI tom_lok_loop_main(LPVOID unused) {
  (void)unused;
  // One thread runs LibreOffice: its main loop is ours (runLoop).
  tom_lok_setenv("SAL_LOK_OPTIONS", "unipoll", "SAL_LOK_OPTIONS=unipoll");
  wchar_t *folder = lok_string_to_wide_string(g_loop_install);
  if (folder != NULL) {
    SetDllDirectoryW(folder);
    free(folder);
  }
  LibreOfficeKit *kit = lok_init_2(g_loop_install, g_loop_profile);
  if (kit == NULL) {
    fprintf(stderr, "tom_lok: lok_init_2 failed on the loop thread\n");
    tom_lok_loop_signal(-1);
    return 0;
  }
  g_loop_kit = kit;
  g_loop_on = 1;
  // tom_lok_poll reports ready at the first poll.
  kit->pClass->runLoop(kit, tom_lok_poll, tom_lok_wake, NULL);
  // A runLoop that ends without polling: LibreOffice did not take unipoll.
  fprintf(stderr, "tom_lok: runLoop returned (%s)\n",
          g_loop_state == 0 ? "never polled" : "after polling");
  fflush(stderr);
  if (g_loop_state == 0) tom_lok_loop_signal(-1);
  g_loop_on = 0;
  return 0;
}

// Starts LibreOffice on a thread of its own running its main loop; answers
// the office once the loop polls, NULL when LibreOfficeKit did not load.
TOM_LOK_EXPORT LibreOfficeKit *tom_lok_init_loop(const char *install_path,
                                                 const char *user_profile_url) {
  InitializeCriticalSection(&g_loop_cs);
  InitializeConditionVariable(&g_loop_jobs);
  InitializeConditionVariable(&g_loop_done);
  g_loop_install = _strdup(install_path);
  g_loop_profile = user_profile_url ? _strdup(user_profile_url) : NULL;
  HANDLE thread =
      CreateThread(NULL, 0, tom_lok_loop_main, NULL, 0, &g_loop_thread);
  if (thread == NULL) return NULL;
  CloseHandle(thread);
  EnterCriticalSection(&g_loop_cs);
  while (g_loop_state == 0) {
    SleepConditionVariableCS(&g_loop_done, &g_loop_cs, INFINITE);
  }
  LeaveCriticalSection(&g_loop_cs);
  return g_loop_state == 1 ? g_loop_kit : NULL;
}

static int64_t tom_lok_dispatch(TomLokJob *job) {
  if (!g_loop_on || GetCurrentThreadId() == g_loop_thread) {
    return tom_lok_run_job(job);
  }
  EnterCriticalSection(&g_loop_cs);
  job->next = g_loop_queue;
  g_loop_queue = job;
  WakeAllConditionVariable(&g_loop_jobs);
  while (!job->done) {
    SleepConditionVariableCS(&g_loop_done, &g_loop_cs, INFINITE);
  }
  LeaveCriticalSection(&g_loop_cs);
  return job->result;
}

#else

TOM_LOK_EXPORT LibreOfficeKit *tom_lok_init_loop(const char *install_path,
                                                 const char *user_profile_url) {
  return lok_init_2(install_path, user_profile_url);
}

static int64_t tom_lok_dispatch(TomLokJob *job) {
  return tom_lok_run_job(job);
}

#endif

// Calls [fn] with the arguments; on Windows on LibreOffice's thread.
TOM_LOK_EXPORT int64_t tom_lok_invoke(void *fn, int64_t a0, int64_t a1,
                                      int64_t a2, int64_t a3, int64_t a4,
                                      int64_t a5, int64_t a6, int64_t a7,
                                      int64_t a8, int64_t a9) {
  TomLokJob job;
  memset(&job, 0, sizeof job);
  job.fn = fn;
  job.a[0] = a0; job.a[1] = a1; job.a[2] = a2; job.a[3] = a3; job.a[4] = a4;
  job.a[5] = a5; job.a[6] = a6; job.a[7] = a7; job.a[8] = a8; job.a[9] = a9;
  return tom_lok_dispatch(&job);
}

// paintWindowDPI, whose last argument is a double.
TOM_LOK_EXPORT void tom_lok_invoke_paint_dpi(void *fn,
                                             LibreOfficeKitDocument *doc,
                                             unsigned window_id,
                                             unsigned char *buffer, int x,
                                             int y, int width, int height,
                                             double scale) {
  TomLokJob job;
  memset(&job, 0, sizeof job);
  job.fn = fn;
  job.kind = 1;
  job.a[0] = (int64_t)(intptr_t)doc;
  job.a[1] = window_id;
  job.a[2] = (int64_t)(intptr_t)buffer;
  job.a[3] = x; job.a[4] = y; job.a[5] = width; job.a[6] = height;
  job.scale = scale;
  tom_lok_dispatch(&job);
}

// paintPartTile, whose ten arguments do not all fit in registers.
TOM_LOK_EXPORT void tom_lok_invoke_paint_part_tile(
    void *fn, LibreOfficeKitDocument *doc, unsigned char *buffer, int part,
    int mode, int canvas_width, int canvas_height, int x, int y, int width,
    int height) {
  TomLokJob job;
  memset(&job, 0, sizeof job);
  job.fn = fn;
  job.kind = 2;
  job.a[0] = (int64_t)(intptr_t)doc;
  job.a[1] = (int64_t)(intptr_t)buffer;
  job.a[2] = part; job.a[3] = mode; job.a[4] = canvas_width;
  job.a[5] = canvas_height; job.a[6] = x; job.a[7] = y; job.a[8] = width;
  job.a[9] = height;
  tom_lok_dispatch(&job);
}
