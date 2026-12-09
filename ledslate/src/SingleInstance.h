/*---------------------------------------------------------*\
| SingleInstance.h                                          |
|                                                           |
|   LED Slate runs once per Windows session. A second       |
|   launch (desktop shortcut, Start menu) just asks the     |
|   running copy to show its window and exits, so two       |
|   copies never fight over the same devices.               |
|                                                           |
|   SPDX-License-Identifier: GPL-2.0-or-later               |
\*---------------------------------------------------------*/

#pragma once

#include <functional>

class QObject;

namespace SingleInstance
{
    /*-----------------------------------------------------*\
    | Call before device detection. Returns true when       |
    | another copy is running: it has been asked to show    |
    | its window and this process should exit.              |
    \*-----------------------------------------------------*/
    bool AnotherIsRunning();

    /*-----------------------------------------------------*\
    | In the running copy: call show() whenever a second    |
    | launch asks for the window                            |
    \*-----------------------------------------------------*/
    void ListenForShow(QObject* owner, std::function<void()> show);
}
