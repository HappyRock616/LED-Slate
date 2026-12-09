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

        QString dump_path = log_folder + "/ledslate_" + log_stamp + ".dmp";
        HANDLE  dump = CreateFileW((LPCWSTR)dump_path.utf16(), GENERIC_WRITE, 0, nullptr, CREATE_ALWAYS, FILE_ATTRIBUTE_NORMAL, nullptr);
        if(dump != INVALID_HANDLE_VALUE)
        {
            MINIDUMP_EXCEPTION_INFORMATION mei;
            mei.ThreadId          = GetCurrentThreadId();
            mei.ExceptionPointers = info;
            mei.ClientPointers    = FALSE;
            MiniDumpWriteDump(GetCurrentProcess(), GetCurrentProcessId(), dump, MiniDumpWithThreadInfo, &mei, nullptr, nullptr);
            CloseHandle(dump);
        }

        Write(QString("CRASH: exception 0x%1 in %2 at offset 0x%3 (thread %4). Minidump: %5")
                  .arg((qulonglong)code, 8, 16, QChar('0'))
                  .arg(QString::fromWCharArray(module_name))
                  .arg((qulonglong)offset, 0, 16)
                  .arg(GetCurrentThreadId())
                  .arg(QDir::toNativeSeparators(dump_path)));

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
