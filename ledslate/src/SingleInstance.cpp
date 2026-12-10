/*---------------------------------------------------------*\
| SingleInstance.cpp                                        |
|                                                           |
|   SPDX-License-Identifier: GPL-2.0-or-later               |
\*---------------------------------------------------------*/

#include "SingleInstance.h"

#include <QObject>
#include <QtGlobal>

#ifdef _WIN32
#include <QWinEventNotifier>
#include <windows.h>

static const wchar_t* MUTEX_NAME = L"Local\\LEDSlate.Instance";
static const wchar_t* EVENT_NAME = L"Local\\LEDSlate.ShowWindow";
static HANDLE         show_event = NULL;

bool SingleInstance::AnotherIsRunning()
{
    /*-----------------------------------------------------*\
    | The self-test and the tray stress test run beside the |
    | installed copy on purpose (fake devices, own config)  |
    \*-----------------------------------------------------*/
    if(qEnvironmentVariableIntValue("LEDSLATE_SELFTEST") == 1 || qEnvironmentVariableIntValue("LEDSLATE_TRAYTEST") == 1)
    {
        return false;
    }

    /*-----------------------------------------------------*\
    | Held for the life of the process; Windows releases    |
    | it when the process ends, even after a crash          |
    \*-----------------------------------------------------*/
    HANDLE mutex = CreateMutexW(NULL, FALSE, MUTEX_NAME);
    if(mutex == NULL || GetLastError() != ERROR_ALREADY_EXISTS)
    {
        show_event = CreateEventW(NULL, FALSE, FALSE, EVENT_NAME);
        return false;
    }
    CloseHandle(mutex);

    HANDLE ev = OpenEventW(EVENT_MODIFY_STATE, FALSE, EVENT_NAME);
    if(ev)
    {
        AllowSetForegroundWindow(ASFW_ANY);             // let the running copy come to the front
        SetEvent(ev);
        CloseHandle(ev);
    }
    return true;
}

void SingleInstance::ListenForShow(QObject* owner, std::function<void()> show)
{
    if(show_event == NULL)
    {
        return;
    }
    QWinEventNotifier* notifier = new QWinEventNotifier(show_event, owner);
    QObject::connect(notifier, &QWinEventNotifier::activated, owner, [show](HANDLE) { show(); });
}

#else

bool SingleInstance::AnotherIsRunning()
{
    return false;
}

void SingleInstance::ListenForShow(QObject*, std::function<void()>)
{
}

#endif
