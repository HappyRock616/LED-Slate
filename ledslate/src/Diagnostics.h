/*---------------------------------------------------------*\
| Diagnostics.h                                             |
|                                                           |
|   LED Slate: log file, crash capture, no Windows pop-ups. |
|                                                           |
|   SPDX-License-Identifier: GPL-2.0-or-later               |
\*---------------------------------------------------------*/

#pragma once

#include <QString>

namespace Diagnostics
{
    /*-----------------------------------------------------*\
    | Call once, right after QApplication exists. Opens     |
    | <exe folder>\logs\ledslate_<time>.log, routes Qt and  |
    | QML messages and OpenRGB's log into it, turns off     |
    | Windows error dialogs and writes a minidump + log     |
    | line if the app crashes.                              |
    \*-----------------------------------------------------*/
    void    Install();

    void    Log(const QString& line);
    QString LogFolder();
    int     WarningCount();
}
