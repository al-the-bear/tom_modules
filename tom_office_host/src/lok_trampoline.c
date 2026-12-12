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
//    it. On macOS and Linux it calls the function at once. On Windows it
//    runs the call on LibreOffice's main thread (a message hook there,
//    tom_lok_init_loop): LibreOffice's windows belong to that thread, and a
//    call from another thread that touches one (Calc's and Impress's loads
//    do) deadlocks with it.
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

#include <tlhelp32.h>

// The message hook and thread messages are user32's.
#pragma comment(lib, "user32.lib")

// LibreOffice's windows belong to its main thread ("VCL Main", started by
// lok_init_2), and Windows sends that thread a message whenever another
// thread changes one of them. That thread answers only while it pumps
// messages; when it waits for the SolarMutex the caller holds, a call from
// another thread that touches a window deadlocks (Calc's and Impress's loads
// do, through SetWindowPos). So on Windows every call runs on LibreOffice's
// main thread: queued here, picked up by a WH_GETMESSAGE hook on that thread
// whenever it takes a message (it pumps messages while idle), and woken by
// a registered thread message, taken in order after what was posted before it.

static CRITICAL_SECTION g_main_cs;
static CONDITION_VARIABLE g_main_done;
static TomLokJob *g_main_queue = NULL;
static DWORD g_main_thread = 0;
static HHOOK g_main_hook = NULL;
// The thread message that wakes the main thread for the queue: the queue
// runs when it is taken, after everything posted before it (typed keys).
static UINT g_main_wake = 0;

// Runs the queued calls, oldest first; on LibreOffice's main thread only.
// It may run nested inside a call that runs a modal loop (a dialog opened by
// a UNO command): the calls queued meanwhile (painting the dialog, input to
// it) must run while the dialog is open.
static void tom_lok_run_queue(void) {
  for (;;) {
    EnterCriticalSection(&g_main_cs);
    TomLokJob *jobs = g_main_queue;
    g_main_queue = NULL;
    LeaveCriticalSection(&g_main_cs);
    if (jobs == NULL) break;
    TomLokJob *ordered = NULL; // the queue is a stack
    while (jobs != NULL) {
      TomLokJob *next = jobs->next;
      jobs->next = ordered;
      ordered = jobs;
      jobs = next;
    }
    while (ordered != NULL) {
      TomLokJob *next = ordered->next;
      int64_t result = tom_lok_run_job(ordered);
      EnterCriticalSection(&g_main_cs);
      ordered->result = result;
      ordered->done = 1;
      WakeAllConditionVariable(&g_main_done);
      LeaveCriticalSection(&g_main_cs);
      ordered = next;
    }
  }
}

static LRESULT CALLBACK tom_lok_message_hook(int code, WPARAM wparam,
                                             LPARAM lparam) {
  MSG *message = (MSG *)lparam;
  if (code >= 0 && wparam == PM_REMOVE && message->hwnd == NULL &&
      message->message == g_main_wake) {
    message->message = WM_NULL;
    tom_lok_run_queue();
  }
  return CallNextHookEx(NULL, code, wparam, lparam);
}

// LibreOffice's main thread: the thread of this process named "VCL Main"
// (lo_startmain names it so once VCL runs on it).
static DWORD tom_lok_find_main_thread(void) {
  typedef HRESULT(WINAPI * GetDescriptionFn)(HANDLE, PWSTR *);
  GetDescriptionFn describe = (GetDescriptionFn)(void *)GetProcAddress(
      GetModuleHandleW(L"kernel32.dll"), "GetThreadDescription");
  if (describe == NULL) return 0;
  DWORD found = 0;
  HANDLE snapshot = CreateToolhelp32Snapshot(TH32CS_SNAPTHREAD, 0);
  if (snapshot == INVALID_HANDLE_VALUE) return 0;
  THREADENTRY32 entry;
  entry.dwSize = sizeof entry;
  DWORD pid = GetCurrentProcessId();
  for (BOOL more = Thread32First(snapshot, &entry); more && !found;
       more = Thread32Next(snapshot, &entry)) {
    if (entry.th32OwnerProcessID != pid) continue;
    HANDLE thread =
        OpenThread(THREAD_QUERY_LIMITED_INFORMATION, FALSE, entry.th32ThreadID);
    if (thread == NULL) continue;
    PWSTR name = NULL;
    if (SUCCEEDED(describe(thread, &name)) && name != NULL) {
      if (wcscmp(name, L"VCL Main") == 0 || wcscmp(name, L"lo_startmain") == 0) {
        found = entry.th32ThreadID;
      }
      LocalFree(name);
    }
    CloseHandle(thread);
  }
  CloseHandle(snapshot);
  return found;
}

// Starts LibreOfficeKit and routes every later call to LibreOffice's main
// thread; NULL when LibreOfficeKit did not load. Without that thread (an
// older LibreOffice that does not name it) calls run on the caller's thread.
TOM_LOK_EXPORT LibreOfficeKit *tom_lok_init_loop(const char *install_path,
                                                 const char *user_profile_url) {
  InitializeCriticalSection(&g_main_cs);
  InitializeConditionVariable(&g_main_done);
  LibreOfficeKit *kit = tom_lok_init_2(install_path, user_profile_url);
  if (kit == NULL) return NULL;
  g_main_wake = RegisterWindowMessageW(L"TomOfficeHostRunQueue");
  g_main_thread = tom_lok_find_main_thread();
  if (g_main_thread != 0) {
    g_main_hook = SetWindowsHookExW(WH_GETMESSAGE, tom_lok_message_hook, NULL,
                                    g_main_thread);
  }
  if (g_main_hook == NULL) {
    fprintf(stderr, "tom_lok: LibreOffice's main thread not found (%lu); "
                    "calls run on the caller's thread\n",
            (unsigned long)g_main_thread);
    g_main_thread = 0;
  }
  return kit;
}

static int64_t tom_lok_dispatch(TomLokJob *job) {
  if (g_main_hook == NULL || GetCurrentThreadId() == g_main_thread) {
    return tom_lok_run_job(job);
  }
  EnterCriticalSection(&g_main_cs);
  job->next = g_main_queue;
  g_main_queue = job;
  while (!job->done) {
    // Wakes the main thread's GetMessage; again every 50 ms in case it was
    // inside a call when the message came.
    PostThreadMessageW(g_main_thread, g_main_wake, 0, 0);
    SleepConditionVariableCS(&g_main_done, &g_main_cs, 50);
  }
  LeaveCriticalSection(&g_main_cs);
  return job->result;
}

// LibreOffice dispatches a UNO command to the desktop's active frame, and a
// frame becomes active when its window gets the focus. A document's window
// on Windows is real but never shown, so it never gets the focus, and every
// postUnoCommand fails ("Failed to dispatch"). This gives LibreOffice's frame
// windows the focus, on its main thread; answers how many it found.
static BOOL CALLBACK tom_lok_focus_one(HWND window, LPARAM found) {
  wchar_t name[64];
  if (GetClassNameW(window, name, 64) > 0 &&
      wcsncmp(name, L"SALFRAME", 8) == 0) {
    SetFocus(window);
    ++*(int *)found;
  }
  return TRUE;
}

static int64_t tom_lok_focus_impl(int64_t a0, int64_t a1, int64_t a2,
                                  int64_t a3, int64_t a4, int64_t a5,
                                  int64_t a6, int64_t a7, int64_t a8,
                                  int64_t a9) {
  (void)a0; (void)a1; (void)a2; (void)a3; (void)a4;
  (void)a5; (void)a6; (void)a7; (void)a8; (void)a9;
  int found = 0;
  EnumThreadWindows(GetCurrentThreadId(), tom_lok_focus_one, (LPARAM)&found);
  return found;
}

TOM_LOK_EXPORT int tom_lok_focus_frames(void) {
  if (g_main_hook == NULL) return -1;
  TomLokJob job;
  memset(&job, 0, sizeof job);
  job.fn = (void *)tom_lok_focus_impl;
  return (int)tom_lok_dispatch(&job);
}

#else

TOM_LOK_EXPORT LibreOfficeKit *tom_lok_init_loop(const char *install_path,
                                                 const char *user_profile_url) {
  return lok_init_2(install_path, user_profile_url);
}

static int64_t tom_lok_dispatch(TomLokJob *job) {
  return tom_lok_run_job(job);
}

// Only Windows' real windows need it (see the Windows block).
TOM_LOK_EXPORT int tom_lok_focus_frames(void) { return 0; }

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
