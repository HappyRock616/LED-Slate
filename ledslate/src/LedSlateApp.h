/*---------------------------------------------------------*\
| LedSlateApp.h                                             |
|                                                           |
|   LED Slate: creates the Qt Quick window, the tray icon   |
|   and the Backend, replacing OpenRGBDialog at startup.    |
|                                                           |
|   SPDX-License-Identifier: GPL-2.0-or-later               |
\*---------------------------------------------------------*/

#pragma once

#include <QObject>
#include <QQmlApplicationEngine>
#include <QSystemTrayIcon>
#include <memory>

class Backend;
class QMenu;
class QQuickWindow;

class LedSlateApp : public QObject
{
    Q_OBJECT

public:
    LedSlateApp();
    ~LedSlateApp();

    void Start(bool minimized);

private:
    void ShowWindow();
    void BuildTray();
    void BuildTrayMenu();
    void AddSelfTestDevices();
    void RunSelfTest();

    bool                                    selftest = false;

    std::unique_ptr<Backend>                backend;
    std::unique_ptr<QQmlApplicationEngine>  engine;
    std::unique_ptr<QSystemTrayIcon>        tray;
    std::unique_ptr<QMenu>                  tray_menu;
    QQuickWindow*                           window = nullptr;
};
