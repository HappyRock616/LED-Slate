/*---------------------------------------------------------*\
| Diagnostics.cpp                                           |
|                                                           |
|   LED Slate: log file, crash capture, no Windows pop-ups. |
|                                                           |
|   SPDX-License-Identifier: GPL-2.0-or-later               |
\*---------------------------------------------------------*/

#include "Diagnostics.h"

#include <QCoreApplication>
#include <QDateTime>
#include <QDir>
#include <QFile>
#include <QMutex>
#include <QTextStream>
#include <atomic>
#include <cstdlib>
#include <exception>
#include "LogManager.h"

#ifdef _WIN32
#include <windows.h>
#include <dbghelp.h>
#pragma comment(lib, "dbghelp.lib")
#endif

namespace
{
    QMutex              log_mutex;
    QFile               log_file;
    QString             log_folder;
    QString             log_stamp;
    std::atomic<int>    warning_count { 0 };
#ifdef _WIN32
    HANDLE              crash_log_handle = INVALID_HANDLE_VALUE;   // second handle on the log, for the crash filter
    char                crash_dump_base[MAX_PATH] = "ledslate_crash";
#endif

    void Write(const QString& line)
    {
        QMutexLocker lock(&log_mutex);
        if(!log_file.isOpen())
        {
            return;
        }
        QString text = QDateTime::currentDateTime().toString("HH:mm:ss.zzz") + "  " + line + "\n";
        log_file.write(text.toUtf8());
        log_file.flush();
    }

    void QtHandler(QtMsgType type, const QMessageLogContext& ctx, const QString& msg)
    {
        const char* kind = "debug";
        switch(type)
        {
            case QtDebugMsg:    kind = "debug";   break;
            case QtInfoMsg:     kind = "info";    break;
            case QtWarningMsg:  kind = "WARNING"; warning_count++; break;
            case QtCriticalMsg: kind = "ERROR";   warning_count++; break;
            case QtFatalMsg:    kind = "FATAL";   warning_count++; break;
        }
        QString where;
        if(ctx.file)
        {
            where = QString(" (%1:%2)").arg(QString::fromUtf8(ctx.file)).arg(ctx.line);
        }
        Write(QString("[qt %1] %2%3").arg(kind, msg, where));
    }

    void OpenRGBLogCallback(void*, unsigned int, PLogMessage message)
    {
        /*-------------------------------------------------*\
        | Mirror OpenRGB's own warnings and errors          |
        \*-------------------------------------------------*/
        if(message && message->level <= LL_WARNING)
        {
            Write(QString("[openrgb] %1").arg(QString::fromStdString(message->text)));
        }
    }

    void TerminateHandler()
    {
        Write("FATAL: std::terminate called (uncaught C++ exception)");
        std::_Exit(3);
    }

#ifdef _WIN32

    /*-------------------------------------------------*\
    | Crash call stack into the log: module + offset    |
    | and the nearest symbol dbghelp can find (exports  |
    | when there's no PDB), so a crash on Darren's PC   |
    | can be traced without a debugger                  |
    \*-------------------------------------------------*/
    void CrashLine(const char* text)
    {
        if(crash_log_handle != INVALID_HANDLE_VALUE)
        {
            DWORD written = 0;
            WriteFile(crash_log_handle, text, (DWORD)strlen(text), &written, nullptr);
        }
    }

    void LogCrashStack(MINIDUMP_EXCEPTION_INFORMATION* m)
    {
        HANDLE proc = GetCurrentProcess();
        SymSetOptions(SYMOPT_UNDNAME | SYMOPT_DEFERRED_LOADS);
        SymInitialize(proc, nullptr, TRUE);
        CONTEXT      ctx = *m->ExceptionPointers->ContextRecord;
        STACKFRAME64 f   = {};
        f.AddrPC.Offset    = ctx.Rip;  f.AddrPC.Mode    = AddrModeFlat;
        f.AddrFrame.Offset = ctx.Rbp;  f.AddrFrame.Mode = AddrModeFlat;
        f.AddrStack.Offset = ctx.Rsp;  f.AddrStack.Mode = AddrModeFlat;
        HANDLE thread = OpenThread(THREAD_ALL_ACCESS, FALSE, m->ThreadId);
        alignas(SYMBOL_INFO) char buffer[sizeof(SYMBOL_INFO) + 256];
        CrashLine("Crash call stack (innermost first, repeats folded):\r\n");
        DWORD64 last_pc = 0;
        int     repeats = 0;
        int     printed = 0;
        for(int i = 0; i < 200000 && printed < 80 && StackWalk64(IMAGE_FILE_MACHINE_AMD64, proc, thread, &f, &ctx, nullptr,
                                             SymFunctionTableAccess64, SymGetModuleBase64, nullptr); i++)
        {
            const DWORD64 pc   = f.AddrPC.Offset;
            if(pc == last_pc)
            {
                repeats++;
                continue;
            }
            char line[512];
            if(repeats > 0)
            {
                _snprintf_s(line, sizeof(line), _TRUNCATE, "      ... same frame %d more time(s)\r\n", repeats);
                CrashLine(line);
                repeats = 0;
            }
            last_pc = pc;
            printed++;
            const DWORD64 base = SymGetModuleBase64(proc, pc);
            char module[MAX_PATH] = "?";
            if(base)
            {
                GetModuleFileNameA((HMODULE)base, module, MAX_PATH);
            }
            const char* slash = strrchr(module, 92);
            const char* name  = slash ? slash + 1 : module;
            SYMBOL_INFO* sym = (SYMBOL_INFO*)buffer;
            sym->SizeOfStruct = sizeof(SYMBOL_INFO);
            sym->MaxNameLen   = 255;
            DWORD64 disp = 0;
            if(SymFromAddr(proc, pc, &disp, sym))
            {
                _snprintf_s(line, sizeof(line), _TRUNCATE, "  #%02d %s+0x%llX  %s+0x%llX\r\n", i, name, pc - base, sym->Name, disp);
            }
            else
            {
                _snprintf_s(line, sizeof(line), _TRUNCATE, "  #%02d %s+0x%llX\r\n", i, name, pc - base);
            }
            CrashLine(line);
        }
        if(repeats > 0)
        {
            char line[96];
            _snprintf_s(line, sizeof(line), _TRUNCATE, "      ... same frame %d more time(s)\r\n", repeats);
            CrashLine(line);
        }
        if(thread)
        {
            CloseHandle(thread);
        }
        FlushFileBuffers(crash_log_handle);
    }
    LONG WINAPI CrashFilter(EXCEPTION_POINTERS* info)
    {
        DWORD     code = info->ExceptionRecord->ExceptionCode;
        void*     addr = info->ExceptionRecord->ExceptionAddress;
        HMODULE   module = nullptr;
        wchar_t   module_name[MAX_PATH] = L"?";
        if(GetModuleHandleExW(GET_MODULE_HANDLE_EX_FLAG_FROM_ADDRESS | GET_MODULE_HANDLE_EX_FLAG_UNCHANGED_REFCOUNT, (LPCWSTR)addr, &module))
        {
            GetModuleFileNameW(module, module_name, MAX_PATH);
        }
        quintptr offset = module ? (quintptr)addr - (quintptr)module : (quintptr)addr;

        /*-------------------------------------------------*\
        | Log line first, with no Qt calls (heap or stack   |
        | may be broken, e.g. a stack overflow), then the   |
        | minidump from a fresh thread with its own stack   |
        \*-------------------------------------------------*/
        char line[700];
        _snprintf_s(line, sizeof(line), _TRUNCATE, "CRASH: exception 0x%08lX in %ls at offset 0x%llX (thread %lu). Minidump: %s.dmp\r\n",
                    code, module_name, (unsigned long long)offset, GetCurrentThreadId(), crash_dump_base);
        if(crash_log_handle != INVALID_HANDLE_VALUE)
        {
            DWORD written = 0;
            WriteFile(crash_log_handle, line, (DWORD)strlen(line), &written, nullptr);
            FlushFileBuffers(crash_log_handle);
        }

        static MINIDUMP_EXCEPTION_INFORMATION mei;
        mei.ThreadId          = GetCurrentThreadId();
        mei.ExceptionPointers = info;
        mei.ClientPointers    = FALSE;
        HANDLE writer = CreateThread(nullptr, 256 * 1024, [](LPVOID p) -> DWORD
        {
            char path[MAX_PATH + 8];
            _snprintf_s(path, sizeof(path), _TRUNCATE, "%s.dmp", crash_dump_base);
            HANDLE dump = CreateFileA(path, GENERIC_WRITE, 0, nullptr, CREATE_ALWAYS, FILE_ATTRIBUTE_NORMAL, nullptr);
            if(dump != INVALID_HANDLE_VALUE)
            {
                MiniDumpWriteDump(GetCurrentProcess(), GetCurrentProcessId(), dump, MiniDumpWithThreadInfo,
                                  (MINIDUMP_EXCEPTION_INFORMATION*)p, nullptr, nullptr);
                CloseHandle(dump);
            }
            LogCrashStack((MINIDUMP_EXCEPTION_INFORMATION*)p);
            return 0;
        }, &mei, 0, nullptr);
        if(writer)
        {
            WaitForSingleObject(writer, 15000);
            CloseHandle(writer);
        }

        /*-------------------------------------------------*\
        | End quietly: no "stopped working" dialog          |
        \*-------------------------------------------------*/
        TerminateProcess(GetCurrentProcess(), 4);
        return EXCEPTION_EXECUTE_HANDLER;
    }
#endif
}

namespace Diagnostics
{
    void Install()
    {
#ifdef _WIN32
        /*-------------------------------------------------*\
        | No Windows error boxes for this process: missing  |
        | files, crashes and abort() all end up in the log  |
        \*-------------------------------------------------*/
        SetErrorMode(SEM_FAILCRITICALERRORS | SEM_NOGPFAULTERRORBOX | SEM_NOOPENFILEERRORBOX);
        _set_abort_behavior(0, _WRITE_ABORT_MSG | _CALL_REPORTFAULT);
        SetUnhandledExceptionFilter(CrashFilter);
#endif
        std::set_terminate(TerminateHandler);

        log_folder = QCoreApplication::applicationDirPath() + "/logs";
        QDir().mkpath(log_folder);
        log_stamp = QDateTime::currentDateTime().toString("yyyyMMdd_HHmmss");
        log_file.setFileName(log_folder + "/ledslate_" + log_stamp + ".log");
        log_file.open(QIODevice::WriteOnly | QIODevice::Text);
#ifdef _WIN32
        crash_log_handle = CreateFileW((LPCWSTR)log_file.fileName().utf16(), FILE_APPEND_DATA, FILE_SHARE_READ | FILE_SHARE_WRITE,
                                       nullptr, OPEN_EXISTING, FILE_ATTRIBUTE_NORMAL, nullptr);
        strncpy_s(crash_dump_base, QDir::toNativeSeparators(log_folder + "/ledslate_" + log_stamp).toLocal8Bit().constData(), _TRUNCATE);
#endif

        qInstallMessageHandler(QtHandler);
        LogManager::get()->RegisterLogManagerCallback(OpenRGBLogCallback, nullptr);

        Write(QString("LED Slate starting. Exe: %1").arg(QDir::toNativeSeparators(QCoreApplication::applicationFilePath())));
        Write(QString("Arguments: %1").arg(QCoreApplication::arguments().mid(1).join(' ')));
#ifdef _WIN32
        BOOL  admin = FALSE;
        SID_IDENTIFIER_AUTHORITY nt = SECURITY_NT_AUTHORITY;
        PSID  group = nullptr;
        if(AllocateAndInitializeSid(&nt, 2, SECURITY_BUILTIN_DOMAIN_RID, DOMAIN_ALIAS_RID_ADMINS, 0, 0, 0, 0, 0, 0, &group))
        {
            CheckTokenMembership(nullptr, group, &admin);
            FreeSid(group);
        }
        Write(QString("Running as administrator: %1").arg(admin ? "yes" : "no"));
#endif
        QObject::connect(qApp, &QCoreApplication::aboutToQuit, []() { Write("Quitting normally."); });
    }

    void Log(const QString& line)
    {
        Write(line);
    }

    QString LogFolder()
    {
        return log_folder;
    }

    int WarningCount()
    {
        return warning_count;
    }
}
