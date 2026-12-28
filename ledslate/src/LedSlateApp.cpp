/*---------------------------------------------------------*\
| LedSlateApp.cpp                                           |
|                                                           |
|   LED Slate application shell.                            |
|                                                           |
|   SPDX-License-Identifier: GPL-2.0-or-later               |
\*---------------------------------------------------------*/

#include "LedSlateApp.h"
#include "Backend.h"
#include "DeviceModel.h"
#include "Diagnostics.h"
#include "SingleInstance.h"

#include <QAction>
#include <QApplication>
#include <QIcon>
#include <QCursor>
#include <QMenu>
#include <QQmlContext>
#include <QQuickStyle>
#include <QQuickWindow>
#include <QDateTime>
#include <QDir>
#include <QImage>
#include <QTimer>
#include <QElapsedTimer>
#include <QThread>
#include <functional>
#include <memory>
#include <QFile>
#include <QJSValue>
#include <QMouseEvent>
#include <QQuickItem>
#include "DetectionManager.h"
#include "ResourceManager.h"
#include "LogManager.h"
#include "RGBController_Debug.h"
#include "ASRockPolychromeUSBController.h"

const std::string& LedSlateSettingsNote();     // ResourceManager.cpp: what the first start did with the OpenRGB settings

/*---------------------------------------------------------*\
| Self-test: the ASRock Polychrome USB Direct frame for a   |
| board laid out like an X570S PG Riptide (2 RGB headers,   |
| 2 ARGB headers with short chains, a 3-LED PCH with R/G    |
| swapped). Returns what is wrong, empty when right         |
\*---------------------------------------------------------*/
static QString CheckAsrockFrame()
{
    std::vector<PolychromeDeviceInfo> devs = {
        { 0, 1,  POLYCHROME_USB_ZONE_RGB1,  false, PolychromeDeviceType::FIXED },
        { 1, 1,  POLYCHROME_USB_ZONE_RGB2,  false, PolychromeDeviceType::FIXED },
        { 2, 80, POLYCHROME_USB_ZONE_ARGB1, false, PolychromeDeviceType::ADDRESSABLE },
        { 3, 80, POLYCHROME_USB_ZONE_ARGB2, false, PolychromeDeviceType::ADDRESSABLE },
        { 4, 3,  POLYCHROME_USB_ZONE_PCH,   true,  PolychromeDeviceType::FIXED },
    };
    const unsigned int counts[] = { 1, 1, 24, 30, 3 };
    std::vector<RGBColor> colors;
    for(int z = 0; z < 5; z++)
    {
        for(unsigned int i = 0; i < counts[z]; i++)
        {
            colors.push_back(ToRGBColor(10 * (z + 1), 100 + i, 200));   // R = zone, G = LED, B = 200
        }
    }
    std::vector<zone> zones(5);
    unsigned int at = 0;
    for(int z = 0; z < 5; z++)
    {
        zones[z].colors     = colors.data() + at;
        zones[z].leds_count = counts[z];
        at += counts[z];
    }
    std::vector<unsigned char> f = PolychromeUSBController::BuildDirectFrame(devs, zones);

    auto rgb_at = [&](std::size_t slot, bool swap) { return swap ? QString("%1,%2,%3").arg(f[slot * 3]).arg(f[slot * 3 + 1]).arg(f[slot * 3 + 2])
                                                                 : QString("%1,%2,%3").arg(f[slot * 3 + 1]).arg(f[slot * 3]).arg(f[slot * 3 + 2]); };
    QStringList bad;
    if(f.size() != 909)                                           bad << QString("frame is %1 bytes, expected 909 (16 packets, 303 slots)").arg(f.size());
    else
    {
        if(rgb_at(0, false)       != "10,100,200")                bad << "RGB header 1 not in slot 0";
        if(rgb_at(1, false)       != "20,100,200")                bad << "RGB header 2 not in slot 1";
        if(rgb_at(2, false)       != "30,100,200")                bad << "ARGB 1 does not start at slot 2";
        if(rgb_at(2 + 23, false)  != "30,123,200")                bad << "ARGB 1 last LED misplaced";
        if(rgb_at(2 + 24, false)  != "0,0,0")                     bad << "ARGB 1 padding not blank";
        if(rgb_at(82, false)      != "40,100,200")                bad << "ARGB 2 does not start at slot 82 (80 slots per header)";
        if(rgb_at(162, true)      != "50,100,200")                bad << "PCH does not start at slot 162, or its R/G swap is lost";
        for(std::size_t i = 165 * 3; i < f.size() && bad.isEmpty(); i++)
        {
            if(f[i] != 0) bad << QString("byte %1 after the last zone is not blank").arg(i);
        }
    }
    return bad.join("; ");
}

/*---------------------------------------------------------*\
| Qt GUI's mouse injection, the one Qt Test uses            |
\*---------------------------------------------------------*/
Q_GUI_EXPORT void qt_handleMouseEvent(QWindow* window, const QPointF& local, const QPointF& global,
                                      Qt::MouseButtons state, Qt::MouseButton button,
                                      QEvent::Type type, Qt::KeyboardModifiers mods, int timestamp);

LedSlateApp::LedSlateApp()
{
}

LedSlateApp::~LedSlateApp()
{
    tray.reset();
    engine.reset();
    backend.reset();
}

void LedSlateApp::Start(bool minimized)
{
    Diagnostics::Install();

    /*-----------------------------------------------------*\
    | Crash-capture test (LEDSLATE_CRASHTEST=stack|null):   |
    | the log must name the crash and a minidump be written |
    \*-----------------------------------------------------*/
    const QString crashtest = qEnvironmentVariable("LEDSLATE_CRASHTEST");
    if(!crashtest.isEmpty())
    {
        QTimer::singleShot(1500, qApp, [crashtest]()
        {
            Diagnostics::Log("Crash test: " + crashtest);
            if(crashtest == "stack")
            {
                struct R { static int Down(volatile int n) { volatile char pad[4096]; pad[0] = (char)n; return Down(n + 1) + pad[0]; } };
                R::Down(0);
            }
            *(volatile int*)nullptr = 1;
        });
    }

    selftest = qEnvironmentVariableIsSet("LEDSLATE_SELFTEST");
    if(selftest)
    {
        Diagnostics::Log("SELF-TEST mode: fake debug devices only, no tray, screenshots to logs/selftest");
    }

    QApplication::setApplicationName("LED Slate");
    QApplication::setApplicationDisplayName("LED Slate");
    QApplication::setWindowIcon(QIcon(":/ledslate/branding/ledslate-icon-256.png"));
    QQuickStyle::setStyle("Basic");

    backend = std::make_unique<Backend>();
    qmlRegisterSingletonInstance("LedSlate", 1, 0, "Backend", backend.get());
    qmlRegisterUncreatableType<DeviceModel>("LedSlate", 1, 0, "DeviceModel", "from Backend");
    qmlRegisterUncreatableType<EffectEngine>("LedSlate", 1, 0, "EffectEngine", "from Backend");

    backend->Start();
    Diagnostics::Log("Backend started");
    {
        /*-------------------------------------------------*\
        | Where the settings live, with %APPDATA% kept as a |
        | name so the log never shows the user's folder     |
        \*-------------------------------------------------*/
        QString dir     = QString::fromStdWString(ResourceManager::get()->GetConfigurationDirectory().wstring());
        QString appdata = QDir::fromNativeSeparators(qEnvironmentVariable("APPDATA"));
        dir = QDir::fromNativeSeparators(dir);
        if(!appdata.isEmpty() && dir.startsWith(appdata, Qt::CaseInsensitive))
        {
            dir = "%APPDATA%" + dir.mid(appdata.size());
        }
        Diagnostics::Log(QString("Settings folder: %1 (%2)").arg(QDir::toNativeSeparators(dir), QString::fromStdString(LedSlateSettingsNote())));
    }

    if(selftest)
    {
        AddSelfTestDevices();
    }

    engine = std::make_unique<QQmlApplicationEngine>();
    engine->load(QUrl(QStringLiteral("qrc:/qt/qml/LedSlate/Main.qml")));
    if(engine->rootObjects().isEmpty())
    {
        Diagnostics::Log("ERROR: the QML user interface did not load (see warnings above)");
        LOG_ERROR("[LED Slate] could not load the QML user interface");
        QTimer::singleShot(0, qApp, []() { QApplication::exit(1); });
        return;
    }
    window = qobject_cast<QQuickWindow*>(engine->rootObjects().first());
    Diagnostics::Log("QML user interface loaded");

    /*-----------------------------------------------------*\
    | Start-only self-test: note the look the app started   |
    | with in the given file, then quit. selftest.ps1 uses  |
    | it to check new, older and calendar installs          |
    \*-----------------------------------------------------*/
    const QString start_state = qEnvironmentVariable("LEDSLATE_SELFTEST_START");
    if(selftest && !start_state.isEmpty())
    {
        QTimer::singleShot(500, this, [this, start_state]()
        {
            EffectEngine* fx     = backend->engine();
            QObject*      themes = engine->singletonInstance<QObject*>("LedSlate", "LightingThemes");
            const QString line   = QString("calendar=%1 pc=%2 theme=%3 today=%4 effect=%5 speed=%6 brightness=%7")
                                       .arg(themes && themes->property("followCalendar").toBool() ? 1 : 0)
                                       .arg(fx->runOnPc() ? 1 : 0)
                                       .arg(themes ? themes->property("activeTheme").toString() : QString("?"))
                                       .arg(themes ? themes->property("today").toString() : QString("?"))
                                       .arg(fx->effect()).arg(fx->speed()).arg(fx->brightness());
            Diagnostics::Log("Self-test start state: " + line);
            QFile out(start_state);
            const bool ok = out.open(QIODevice::WriteOnly) && out.write(line.toUtf8()) > 0;
            QApplication::exit(ok ? 0 : 1);
        });
        return;
    }

    if(selftest)
    {
        RunSelfTest();
        return;
    }

    /*-----------------------------------------------------*\
    | Closing the window keeps effects running in the tray  |
    \*-----------------------------------------------------*/
    QApplication::setQuitOnLastWindowClosed(false);
    BuildTray();
    SingleInstance::ListenForShow(this, [this]()
    {
        Diagnostics::Log("Another launch asked for the window");
        ShowWindow();
    });

    if(!minimized)
    {
        ShowWindow();
    }
}

/*---------------------------------------------------------*\
| Self-test: OpenRGB's debug controllers stand in for real  |
| hardware, so nothing on the PC changes                    |
\*---------------------------------------------------------*/

/*---------------------------------------------------------*\
| OpenRGB's debug devices only have Direct. Real GPU lights |
| also have built-in modes (Static, Marquee...), so the     |
| debug GPU gets two, to test the built-in-mode path        |
\*---------------------------------------------------------*/
class SelfTestBuiltInModesDevice : public RGBController_Debug
{
public:
    explicit SelfTestBuiltInModesDevice(json settings) : RGBController_Debug(false, settings)
    {
        mode stat;
        stat.name       = "Static";
        stat.value      = 1;
        stat.flags      = MODE_FLAG_HAS_MODE_SPECIFIC_COLOR;
        stat.colors_min = 1;
        stat.colors_max = 1;
        stat.color_mode = MODE_COLORS_MODE_SPECIFIC;
        stat.colors.resize(1);
        modes.push_back(stat);

        mode marquee;
        marquee.name       = "Marquee";
        marquee.value      = 2;
        marquee.flags      = MODE_FLAG_HAS_MODE_SPECIFIC_COLOR | MODE_FLAG_HAS_SPEED;
        marquee.colors_min = 1;
        marquee.colors_max = 1;
        marquee.color_mode = MODE_COLORS_MODE_SPECIFIC;
        marquee.colors.resize(1);
        marquee.speed_min  = 0;
        marquee.speed_max  = 100;
        marquee.speed      = 50;
        modes.push_back(marquee);
    }
};

void LedSlateApp::AddSelfTestDevices()
{
    const char* types[] = { "motherboard", "gpu", "argb", "dram", "keyboard" };
    for(const char* type : types)
    {
        json settings;
        settings["type"] = type;
        RGBController* c = QByteArray(type) == "gpu" ? new SelfTestBuiltInModesDevice(settings) : new RGBController_Debug(false, settings);
        DetectionManager::get()->RegisterRGBController(c);
    }

    /*-----------------------------------------------------*\
    | A stand-in for an ASRock Polychrome board, with the   |
    | same zone names, so the case setup gets tested        |
    \*-----------------------------------------------------*/
    json board;
    board["DeviceName"] = "Debug ASRock-style Board";
    board["DeviceType"] = "motherboard";
    board["DeviceLocation"] = "selftest";
    auto add_zone = [&](const char* name, const char* type, int leds)
    {
        json z;
        z["name"] = name; z["type"] = type;
        z["leds_min"] = leds; z["leds_max"] = leds; z["leds_count"] = leds;
        board["DeviceZones"].push_back(z);
    };
    add_zone("RGB LED 1 Header",     "single", 1);
    add_zone("Addressable Header 1", "linear", 30);
    add_zone("Addressable Header 2", "linear", 30);
    add_zone("PCH",                  "linear", 3);
    DetectionManager::get()->RegisterRGBController(new RGBController_Debug(true, board));
    /*-----------------------------------------------------*\
    | --nodetect leaves ResourceManager unhooked from the   |
    | detection manager, so publish the list ourselves      |
    \*-----------------------------------------------------*/
    ResourceManager::get()->UpdateDeviceList();

    /*-----------------------------------------------------*\
    | Two sample profiles in the throwaway config, so the   |
    | Profiles screen has something to show                 |
    \*-----------------------------------------------------*/
    if(backend->profiles().isEmpty())
    {
        struct Sample { const char* name; QColor a; QColor b; };
        const Sample samples[] = { { "Ocean", QColor("#0077FF"), QColor("#19D3C5") }, { "Sunset", QColor("#FF4500"), QColor("#FFD84D") } };
        for(const Sample& smp : samples)
        {
            for(RGBController* c : ResourceManager::get()->GetRGBControllers())
            {
                unsigned int n = c->GetLEDCount();
                for(unsigned int l = 0; l < n; l++)
                {
                    float t = n > 1 ? (float)l / (float)(n - 1) : 0.0f;
                    c->SetColor(l, ToRGBColor((int)(smp.a.red() + (smp.b.red() - smp.a.red()) * t),
                                              (int)(smp.a.green() + (smp.b.green() - smp.a.green()) * t),
                                              (int)(smp.a.blue() + (smp.b.blue() - smp.a.blue()) * t)));
                }
            }
            backend->saveProfile(smp.name);
        }
    }
    for(const QString& name : backend->profiles())
    {
        if(backend->profileDetails(name).isEmpty())
        {
            qWarning("Self-test: profile '%s' has no readable devices", qPrintable(name));
        }
    }
    Diagnostics::Log("Self-test devices registered");
}

void LedSlateApp::RunSelfTest()
{
    struct Step { const char* screen; const char* look; const char* theme; const char* view; };
    static const Step steps[] =
    {
        { "lighting", "dark",  "orange",    "case"   },
        { "lighting", "dark",  "orange",    "strips" },
        { "themes",   "dark",  "orange",    "case"   },
        { "profiles", "dark",  "orange",    "case"   },
        { "devices",  "dark",  "orange",    "case"   },
        { "settings", "dark",  "orange",    "case"   },
        { "settings", "light", "purple",    "case"   },
        { "lighting", "light", "turquoise", "case"   },
        { "lighting", "dark",  "forest",    "strips" },
        { "profiles", "light", "orange",    "case"   },
        { "themes",   "light", "orange",    "case"   },
    };
    const int count = (int)(sizeof(steps) / sizeof(steps[0]));

    QString shots = Diagnostics::LogFolder() + "/selftest/" + QDateTime::currentDateTime().toString("yyyyMMdd_HHmmss");
    QDir().mkpath(shots);

    window->show();
    QObject* theme = engine->singletonInstance<QObject*>("LedSlate", "Theme");

    /*-----------------------------------------------------*\
    | Case setup as a user would drag it together           |
    \*-----------------------------------------------------*/
    QObject* setup = engine->singletonInstance<QObject*>("LedSlate", "CaseSetup");
    QVariant assigned;
    if(!setup || !QMetaObject::invokeMethod(setup, "selfTestSetup", Q_RETURN_ARG(QVariant, assigned)) || assigned.toInt() != 4)
    {
        qWarning("Self-test: case setup gave %d assigned part(s), expected 4", assigned.toInt());
    }

    /*-----------------------------------------------------*\
    | Start-up race / unplug: the case setup must survive a |
    | device that isn't there (an ASRock board can show     |
    | up ~20 s after start). Unregister the board: every    |
    | part and the saved setup stay, the page says it's     |
    | waiting; register it again: all parts are back        |
    \*-----------------------------------------------------*/
    if(setup)
    {
        RGBController* board_ctl = nullptr;
        for(RGBController* c : ResourceManager::get()->GetRGBControllers())
        {
            if(c->GetName() == "Debug ASRock-style Board")
            {
                board_ctl = c;
            }
        }
        auto saved_parts = [this]()
        {
            int n = 0;
            for(const QVariant& f : backend->setting("caseSetup").toMap().value("fixtures").toList())
            {
                n += f.toMap().value("zone").toString().isEmpty() ? 0 : 1;
            }
            return n;
        };
        auto call_int = [setup](const char* fn)
        {
            QVariant v;
            QMetaObject::invokeMethod(setup, fn, Q_RETURN_ARG(QVariant, v));
            return v.toInt();
        };
        auto wait_devices = [this](int want)
        {
            QElapsedTimer w;
            w.start();
            while(backend->devices()->rowCount() != want && w.elapsed() < 3000)
            {
                QCoreApplication::processEvents();
                QThread::msleep(10);
            }
            QCoreApplication::processEvents();
            return backend->devices()->rowCount();
        };
        const int devices_before = backend->devices()->rowCount();
        const int parts_before   = saved_parts();
        if(!board_ctl)
        {
            qWarning("Self-test unplug: no Debug ASRock-style Board to unplug");
        }
        else
        {
            DetectionManager::get()->UnregisterRGBController(board_ctl);
            ResourceManager::get()->UpdateDeviceList();
            const int devices_gone = wait_devices(devices_before - 1);
            const int missing      = call_int("missingHeaders");
            QVariant  wait_text;
            QMetaObject::invokeMethod(setup, "waitingText", Q_RETURN_ARG(QVariant, wait_text));
            const int parts_gone   = saved_parts();
            const int assigned_gone = call_int("assignedCount");
            window->setProperty("screen", "devices");
            QCoreApplication::processEvents();
            QThread::msleep(150);
            QCoreApplication::processEvents();
            QString shot = shots + "/00b_devices-board-not-found-yet.png";
            window->grabWindow().save(shot);

            DetectionManager::get()->RegisterRGBController(board_ctl);
            ResourceManager::get()->UpdateDeviceList();
            const int devices_back = wait_devices(devices_before);
            const int missing_back = call_int("missingHeaders");
            const int assigned_back = call_int("assignedCount");
            if(devices_gone != devices_before - 1 || missing != 2 || wait_text.toString().isEmpty() || parts_gone != parts_before
               || assigned_gone != 4 || devices_back != devices_before || missing_back != 0 || assigned_back != 4 || saved_parts() != parts_before)
            {
                qWarning("Self-test unplug: devices %d -> %d -> %d, headers missing %d then %d, parts %d/%d/%d saved, %d/%d assigned, banner '%s'",
                         devices_before, devices_gone, devices_back, missing, missing_back, parts_before, parts_gone, saved_parts(),
                         assigned_gone, assigned_back, qPrintable(wait_text.toString()));
            }
            Diagnostics::Log(QString("Self-test unplug: board gone -> %1 header(s) waiting, %2 of %3 parts still saved, banner shown; board back -> %4 waiting, %5 parts assigned. Screenshot %6")
                                 .arg(missing).arg(parts_gone).arg(parts_before).arg(missing_back).arg(assigned_back).arg(QDir::toNativeSeparators(shot)));
        }
    }
    /*-----------------------------------------------------*\
    | Hardware setups: save by name, export, clear the     |
    | case, import a copy "from another PC" (the board at  |
    | another location), load by name ("Previous setup"    |
    | keeps what was there), a bad file, delete            |
    \*-----------------------------------------------------*/
    if(setup)
    {
        auto to_var = [](const QVariant& v)
        {
            return v.userType() == qMetaTypeId<QJSValue>() ? v.value<QJSValue>().toVariant() : v;
        };
        auto call = [setup, to_var](const char* fn, const QVariant& arg = QVariant())
        {
            QVariant v;
            if(arg.isValid())
            {
                QMetaObject::invokeMethod(setup, fn, Q_RETURN_ARG(QVariant, v), Q_ARG(QVariant, arg));
            }
            else
            {
                QMetaObject::invokeMethod(setup, fn, Q_RETURN_ARG(QVariant, v));
            }
            return to_var(v);
        };
        QStringList problems;
        const QString name      = "Self-test case";
        const int     assigned0 = call("assignedCount").toInt();
        call("saveSetupAs", name);
        if(!backend->hardwareSetups().contains(name))           problems << "not listed after Save";

        const QString exported = shots + "/hardware-setup-export.json";
        const QString other    = shots + "/hardware-setup-other-pc.json";
        if(!backend->exportHardwareSetupTo(exported, name, call("snapshot").toMap())) problems << "export failed";
        QFile in(exported);
        QByteArray text = in.open(QIODevice::ReadOnly) ? in.readAll() : QByteArray();
        in.close();
        const int moved_keys = text.count("Debug ASRock-style Board|selftest/");
        text.replace("Debug ASRock-style Board|selftest/", "Debug ASRock-style Board|other-pc-port/");
        QFile out(other);
        if(moved_keys == 0 || !out.open(QIODevice::WriteOnly) || out.write(text) != text.size()) problems << "couldn't make the other-PC copy";
        out.close();

        call("clearAll");
        const int assigned_cleared = call("assignedCount").toInt();
        QVariant imported = call("importSetup", backend->importHardwareSetupFrom(other));
        if(imported.toString().contains("Previous setup"))     problems << "import into an empty case claims a Previous setup";
        const int assigned_imported = call("assignedCount").toInt();
        const int missing_imported  = call("missingHeaders").toInt();
        QString   board_key;
        for(const QVariant& f : backend->setting("caseSetup").toMap().value("fixtures").toList())
        {
            if(f.toMap().value("zone").toString().startsWith("Debug ASRock-style Board|"))
            {
                board_key = f.toMap().value("zone").toString();
            }
        }
        if(assigned_cleared != 0 || assigned_imported != assigned0 || missing_imported != 0 || !board_key.contains("|selftest/"))
        {
            problems << QString("import: %1 -> %2 -> %3 parts on headers, %4 missing, board header '%5'")
                            .arg(assigned0).arg(assigned_cleared).arg(assigned_imported).arg(missing_imported).arg(board_key);
        }

        call("loadSetup", name);
        if(call("assignedCount").toInt() != assigned0)           problems << "load by name lost parts";
        if(!backend->hardwareSetups().contains("Previous setup")) problems << "no Previous setup after load";
        if(!backend->importHardwareSetupFrom(shots + "/00b_devices-board-not-found-yet.png").contains("error")) problems << "a PNG was accepted";

        window->setProperty("screen", "devices");
        QCoreApplication::processEvents();
        QObject* dialog = window->findChild<QObject*>("hardwareSetupsDialog");
        QString  shot   = shots + "/00c_devices-hardware-setups.png";
        if(dialog)
        {
            QMetaObject::invokeMethod(dialog, "open");
            QCoreApplication::processEvents();
            QThread::msleep(250);
            QCoreApplication::processEvents();
            window->grabWindow().save(shot);
            QMetaObject::invokeMethod(dialog, "close");
            QCoreApplication::processEvents();
        }
        else
        {
            problems << "dialog not found";
        }

        backend->deleteHardwareSetup("Previous setup");
        if(backend->hardwareSetups().contains("Previous setup")) problems << "delete didn't remove it";

        if(!problems.isEmpty())
        {
            qWarning("Self-test hardware setups: %s", qPrintable(problems.join("; ")));
        }
        Diagnostics::Log(QString("Self-test hardware setups: saved, exported, %1 board header(s) moved to another location, cleared, imported -> %2 of %3 parts back on headers, %4 missing; load by name, Previous setup, bad file refused, delete. Import said: %5 Screenshot %6")
                             .arg(moved_keys).arg(assigned_imported).arg(assigned0).arg(missing_imported).arg(imported.toString(), QDir::toNativeSeparators(shot)));
    }

    auto identify_ok = std::make_shared<bool>(false);
    backend->engine()->setRunOnPc(true);                 // live colours in the screenshots

    /*-----------------------------------------------------*\
    | Calendar: each date must pick the expected theme      |
    \*-----------------------------------------------------*/
    QObject* themes = engine->singletonInstance<QObject*>("LedSlate", "LightingThemes");
    const char* dates[][2] =
    {
        { "2026-12-25", "christmas"    }, { "2026-12-09", "christmas"    }, { "2026-12-31", "newyear"      },
        { "2027-01-01", "newyear"      }, { "2027-01-20", "winter"       }, { "2026-02-14", "valentines"   },
        { "2026-03-17", "stpatricks"   }, { "2026-04-05", "easter"       }, { "2027-03-28", "easter"       },
        { "2026-04-20", "spring"       }, { "2026-05-25", "patriotic"    }, { "2026-07-04", "independence" },
        { "2026-08-10", "summer"       }, { "2026-09-07", "patriotic"    }, { "2026-10-05", "fall"         },
        { "2026-10-31", "halloween"    }, { "2026-11-11", "patriotic"    }, { "2026-11-26", "thanksgiving" },
        { "2026-11-27", "thanksgiving" }, { "2026-11-28", "fall"         },
    };
    int calendar_ok = 0;
    for(const auto& d : dates)
    {
        QVariant got;
        bool called = themes && QMetaObject::invokeMethod(themes, "themeForIso", Q_RETURN_ARG(QVariant, got), Q_ARG(QVariant, QString(d[0])));
        if(!called || got.toString() != d[1])
        {
            qWarning("Self-test calendar: %s gave '%s', expected '%s'", d[0], qPrintable(got.toString()), d[1]);
        }
        else
        {
            calendar_ok++;
        }
    }
    Diagnostics::Log(QString("Self-test calendar: %1 of %2 dates correct").arg(calendar_ok).arg((int)(sizeof(dates) / sizeof(dates[0]))));
    for(const QString& e : EffectEngine::SelfCheckPalettes())
    {
        qWarning("Self-test %s", qPrintable(e));
    }
    /*-----------------------------------------------------*\
    | Themes: every one must move at a sensible pace and    |
    | keep its colours apart on real LEDs, also when dimmed |
    \*-----------------------------------------------------*/
    auto theme_list = std::make_shared<QVariantList>();
    if(themes)
    {
        for(const char* group : { "seasons", "holidays" })
        {
            QVariant v = themes->property(group);
            if(v.canConvert<QJSValue>())
            {
                v = v.value<QJSValue>().toVariant();
            }
            *theme_list += v.toList();
        }
    }
    if(theme_list->size() != 13)
    {
        qWarning("Self-test themes: %d found, expected 13", (int)theme_list->size());
    }
    for(const QVariant& v : *theme_list)
    {
        const QVariantMap th    = v.toMap();
        const QString     id    = th.value("id").toString();
        const QString     fx    = th.value("effect").toString();
        const int         speed = th.value("speed").toInt();
        QString           pace;
        bool              good  = false;
        if(fx == "chase")
        {
            const float rate = EffectEngine::SpeedFactor(speed) * 30.0f;
            pace = QString("%1 LEDs/s").arg(rate, 0, 'f', 1);
            good = rate >= 1.4f && rate <= 3.6f;                    // Christmas is 2.0
        }
        else if(fx == "breathing" || fx == "stars")
        {
            const float loop = EffectEngine::LoopSeconds(fx, speed);
            pace = QString("%1 s per loop").arg(loop, 0, 'f', 1);
            good = loop >= 4.0f && loop <= 12.0f;
        }
        QStringList         sent;
        std::vector<QColor> dim;
        for(const QVariant& cv : th.value("colors").toList())
        {
            const QColor led = EffectEngine::LedColor(QColor(cv.toString()));
            const float  k   = 0.09f * th.value("brightness").toInt() / 100.0f;     // master brightness 9 %
            dim.push_back(QColor((int)std::lround(led.red() * k), (int)std::lround(led.green() * k), (int)std::lround(led.blue() * k)));
            sent << led.name();
        }
        for(std::size_t a = 0; a < dim.size(); a++)
        {
            for(std::size_t b = a + 1; b < dim.size(); b++)
            {
                const int diff = std::max({ std::abs(dim[a].red() - dim[b].red()), std::abs(dim[a].green() - dim[b].green()), std::abs(dim[a].blue() - dim[b].blue()) });
                if(diff < 4)
                {
                    qWarning("Self-test theme %s: colours %d and %d look the same on dimmed LEDs", qPrintable(id), (int)a + 1, (int)b + 1);
                }
            }
        }
        if(!good)
        {
            qWarning("Self-test theme %s: effect '%s' at speed %d (%s) is outside the tested pace", qPrintable(id), qPrintable(fx), speed, qPrintable(pace));
        }
        Diagnostics::Log(QString("Self-test theme %1: %2, %3, LED colours %4").arg(id, fx, pace, sent.join(" ")));
    }

    const QString asrock = CheckAsrockFrame();
    if(!asrock.isEmpty())
    {
        qWarning("Self-test ASRock frame: %s", qPrintable(asrock));
    }
    Diagnostics::Log(QString("Self-test ASRock Direct frame: %1").arg(asrock.isEmpty() ? "OK (909 bytes, 303 slots, 80 per ARGB header)" : asrock));

    auto index = std::make_shared<int>(0);
    auto timer = new QTimer(this);
    timer->setInterval(1200);
    connect(timer, &QTimer::timeout, this, [=]()
    {
        /*-------------------------------------------------*\
        | Capture the step set up on the previous tick      |
        \*-------------------------------------------------*/
        if(*index > 0)
        {
            const Step& s = steps[*index - 1];
            QString name = QString(s.screen) == "lighting" ? QString("lighting-%1").arg(s.view) : QString(s.screen);
            QString file = QString("%1/%2_%3_%4_%5.png").arg(shots).arg(*index, 2, 10, QChar('0')).arg(name, s.look, s.theme);
            bool    ok   = window->grabWindow().save(file);
            Diagnostics::Log(QString("Self-test screenshot %1: %2").arg(ok ? "saved" : "FAILED", QDir::toNativeSeparators(file)));

            /*---------------------------------------------*\
            | Devices tab open: every zone of every device  |
            | must be showing its own identify colour       |
            \*---------------------------------------------*/
            if(QString(s.screen) == "devices" && !*identify_ok)
            {
                int zones_total = 0, zones_right = 0;
                for(RGBController* c : ResourceManager::get()->GetRGBControllers())
                {
                    QString key = backend->devices()->Key(c);
                    for(unsigned int z = 0; z < c->GetZoneCount(); z++)
                    {
                        if(c->GetZoneLEDsCount(z) == 0)
                        {
                            continue;
                        }
                        zones_total++;
                        QVariant want;
                        QMetaObject::invokeMethod(setup, "ledColorFor", Q_RETURN_ARG(QVariant, want), Q_ARG(QVariant, key + "/" + QString::number(z)));
                        QColor   w(want.toString());
                        RGBColor got = c->GetColor(c->GetZoneStartIndex(z));
                        if(w.isValid() && RGBGetRValue(got) == w.red() && RGBGetGValue(got) == w.green() && RGBGetBValue(got) == w.blue())
                        {
                            zones_right++;
                        }
                    }
                }
                *identify_ok = true;
                if(zones_right != zones_total)
                {
                    qWarning("Self-test identify: %d of %d zones show their colour", zones_right, zones_total);
                }
                Diagnostics::Log(QString("Self-test identify: %1 of %2 zones show their colour").arg(zones_right).arg(zones_total));

                /*-----------------------------------------*\
                | The biggest headers get the most distinct |
                | colours: red, then blue                   |
                \*-----------------------------------------*/
                {
                    QVariantList hs = setup->property("headers").toList();
                    QStringList  by_size;
                    std::vector<QVariantMap> sorted;
                    for(const QVariant& v : hs) sorted.push_back(v.toMap());
                    std::stable_sort(sorted.begin(), sorted.end(), [](const QVariantMap& a, const QVariantMap& b) { return a.value("leds").toInt() > b.value("leds").toInt(); });
                    for(std::size_t i = 0; i < sorted.size() && i < 2; i++) by_size << sorted[i].value("led").toString().toUpper();
                    if(by_size != QStringList({ "#FF0000", "#0000FF" }))
                    {
                        qWarning("Self-test identify order: the two biggest headers got %s, expected #FF0000, #0000FF", qPrintable(by_size.join(", ")));
                    }
                    Diagnostics::Log(QString("Self-test identify order: biggest headers get %1").arg(by_size.join(", ")));
                }

                /*-----------------------------------------*\
                | Colour check + red/green swap, through    |
                | the engine to the controllers' colours:   |
                | all red, except the swapped header green  |
                \*-----------------------------------------*/
                {
                    QVariantList hs        = setup->property("headers").toList();
                    const QString swap_key = hs.isEmpty() ? QString() : hs[0].toMap().value("key").toString();
                    QMetaObject::invokeMethod(setup, "startColorCheck");
                    QMetaObject::invokeMethod(setup, "toggleSwap", Q_ARG(QVariant, swap_key));
                    /*-------------------------------------*\
                    | The engine thread applies it within a |
                    | frame or two: wait here (the step     |
                    | leaves this page right after)         |
                    \*-------------------------------------*/
                    auto all_set = [this, swap_key]()
                    {
                        for(RGBController* c : ResourceManager::get()->GetRGBControllers())
                        {
                            QString key = backend->devices()->Key(c);
                            for(unsigned int z = 0; z < c->GetZoneCount(); z++)
                            {
                                if(c->GetZoneLEDsCount(z) == 0) continue;
                                bool swap = key + "/" + QString::number(z) == swap_key;
                                if(c->GetColor(c->GetZoneStartIndex(z)) != (swap ? ToRGBColor(0, 255, 0) : ToRGBColor(255, 0, 0))) return false;
                            }
                        }
                        return true;
                    };
                    QElapsedTimer waited;
                    waited.start();
                    while(!all_set() && waited.elapsed() < 1500)
                    {
                        QThread::msleep(10);
                    }
                    {
                        int total = 0, red = 0, swapped_green = 0, swapped_total = 0;
                        for(RGBController* c : ResourceManager::get()->GetRGBControllers())
                        {
                            QString key = backend->devices()->Key(c);
                            for(unsigned int z = 0; z < c->GetZoneCount(); z++)
                            {
                                if(c->GetZoneLEDsCount(z) == 0) continue;
                                RGBColor got  = c->GetColor(c->GetZoneStartIndex(z));
                                bool     swap = key + "/" + QString::number(z) == swap_key;
                                total++;
                                if(swap)
                                {
                                    swapped_total++;
                                    swapped_green += got == ToRGBColor(0, 255, 0) ? 1 : 0;
                                }
                                else
                                {
                                    red += got == ToRGBColor(255, 0, 0) ? 1 : 0;
                                }
                            }
                        }
                        const int swapped_leds = backend->engine()->SwappedLedCount();
                        bool ok = red == total - swapped_total && swapped_total == 1 && swapped_green == 1 && swapped_leds > 0;
                        if(!ok)
                        {
                            RGBController* c0 = ResourceManager::get()->GetRGBControllers().empty() ? nullptr : ResourceManager::get()->GetRGBControllers()[0];
                            RGBColor       g0 = c0 ? c0->GetColor(0) : 0;
                            qWarning("Self-test colour check: %d of %d zones red, swapped header green %d of %d, %d swapped LED(s); checkColor '%s' step %d identifying %d; first LED %d,%d,%d",
                                     red, total - swapped_total, swapped_green, swapped_total, swapped_leds,
                                     qPrintable(setup->property("checkColor").toString()), setup->property("checkStep").toInt(), setup->property("identifying").toBool(),
                                     RGBGetRValue(g0), RGBGetGValue(g0), RGBGetBValue(g0));
                        }
                        Diagnostics::Log(QString("Self-test colour check: %1 (%2 zones red, the R/G-swapped header shows green)").arg(ok ? "OK" : "FAILED").arg(red));
                        Diagnostics::Log(QString("Self-test colour check applied in %1 ms").arg(waited.elapsed()));
                        QMetaObject::invokeMethod(setup, "toggleSwap", Q_ARG(QVariant, swap_key));
                        QMetaObject::invokeMethod(setup, "stopColorCheck");
                    }
                }

                /*-----------------------------------------*\
                | Real mouse drags, as the user does them:  |
                | the first header onto the pump, then a    |
                | Fan from the parts palette onto the board |
                \*-----------------------------------------*/
                auto drag = [this](QQuickItem* from, QPointF to)
                {
                    /*-------------------------------------*\
                    | Through Qt's own input path, the way  |
                    | Qt Test does it, so grabs work        |
                    \*-------------------------------------*/
                    static int stamp = 100000;
                    QPointF a = from->mapToScene(QPointF(from->width() / 2, from->height() / 2));
                    auto send = [this](QEvent::Type type, QPointF pt, Qt::MouseButtons state, Qt::MouseButton button)
                    {
                        stamp += 16;
                        qt_handleMouseEvent(window, pt, window->mapToGlobal(pt), state, button, type, Qt::NoModifier, stamp);
                    };
                    send(QEvent::MouseMove, a, Qt::NoButton, Qt::NoButton);
                    send(QEvent::MouseButtonPress, a, Qt::LeftButton, Qt::LeftButton);
                    for(int i = 1; i <= 20; i++)
                    {
                        send(QEvent::MouseMove, a + (to - a) * (i / 20.0), Qt::LeftButton, Qt::NoButton);
                    }
                    send(QEvent::MouseButtonRelease, to, Qt::NoButton, Qt::LeftButton);
                };
                std::function<QQuickItem*(QQuickItem*, const QString&)> find = [&find](QQuickItem* item, const QString& name) -> QQuickItem*
                {
                    if(item->objectName() == name)
                    {
                        return item;
                    }
                    for(QQuickItem* child : item->childItems())
                    {
                        if(QQuickItem* hit = find(child, name))
                        {
                            return hit;
                        }
                    }
                    return nullptr;
                };
                /*-----------------------------------------*\
                | Two Fans from the palette onto the board, |
                | then ONE header dropped on both of them:  |
                | a header must light several parts, its    |
                | LEDs shared between them in chain order   |
                \*-----------------------------------------*/
                auto call = [setup](const char* fn, const QVariant& arg = QVariant()) -> QVariant
                {
                    QVariant out;
                    if(arg.isValid()) QMetaObject::invokeMethod(setup, fn, Q_RETURN_ARG(QVariant, out), Q_ARG(QVariant, arg));
                    else              QMetaObject::invokeMethod(setup, fn, Q_RETURN_ARG(QVariant, out));
                    return out;
                };
                QVariantList headers = setup->property("headers").toList();
                int          pick    = -1;                       // first header not on any part yet, with LEDs to share
                for(int i = 0; i < headers.size() && pick < 0; i++)
                {
                    QVariantMap h = headers[i].toMap();
                    if(h.value("leds").toInt() >= 4 && call("partsFor", h.value("key")).toList().isEmpty())
                    {
                        pick = i;
                    }
                }
                const QString key    = pick >= 0 ? headers[pick].toMap().value("key").toString() : QString();
                const int     leds   = pick >= 0 ? headers[pick].toMap().value("leds").toInt() : 0;
                QQuickItem*   canvas = find(window->contentItem(), "setupCanvas");
                QQuickItem*   box    = canvas ? canvas->property("caseBox").value<QQuickItem*>() : nullptr;
                QQuickItem*   chip   = pick >= 0 ? find(window->contentItem(), "header_" + QString::number(pick)) : nullptr;
                QQuickItem*   tile   = find(window->contentItem(), "part_fan");
                if(!box || !chip || !tile)
                {
                    qWarning("Self-test drag: items not found (canvas %d, header %d, fan tile %d)", box != nullptr, chip != nullptr, tile != nullptr);
                }
                else
                {
                    const QPointF spot_a(0.50, 0.42), spot_b(0.60, 0.24);       // free board space in the dual outline
                    auto at = [box](QPointF p) { return box->mapToScene(QPointF(p.x() * box->width(), p.y() * box->height())); };
                    int parts_before = setup->property("fixtures").toList().size();
                    drag(tile, at(spot_a));
                    drag(tile, at(spot_b));
                    int parts_after = setup->property("fixtures").toList().size();
                    int before = call("assignedCount").toInt();
                    drag(chip, at(spot_a));
                    drag(chip, at(spot_b));
                    int after = call("assignedCount").toInt();
                    QVariantList segs = call("segmentsFor", key).toList();
                    int sum = 0;
                    for(const QVariant& s : segs)
                    {
                        sum += s.toMap().value("count").toInt();
                    }
                    int bad = call("checkSegments").toInt();
                    bool ok = parts_after == parts_before + 2 && after == before + 2 && segs.size() == 2 && sum == leds && bad == 0;
                    if(!ok)
                    {
                        qWarning("Self-test drag: parts %d -> %d, assigned %d -> %d, header on %d part(s) sharing %d of %d LEDs, %d header(s) with wrong shares",
                                 parts_before, parts_after, before, after, (int)segs.size(), sum, leds, bad);
                    }
                    Diagnostics::Log(QString("Self-test drag and drop: %1 (parts %2 -> %3, assigned %4 -> %5, one header on %6 parts sharing %7 of %8 LEDs)")
                                         .arg(ok ? "OK" : "FAILED").arg(parts_before).arg(parts_after).arg(before).arg(after)
                                         .arg(segs.size()).arg(sum).arg(leds));
                    /*-------------------------------------*\
                    | Real LED counts: the two fans really  |
                    | have 3 and 2 LEDs, so the header's    |
                    | other 5 slots must stay dark          |
                    \*-------------------------------------*/
                    if(segs.size() == 2)
                    {
                        QVariant r;
                        QMetaObject::invokeMethod(setup, "setLeds", Q_RETURN_ARG(QVariant, r), Q_ARG(QVariant, segs[0].toMap().value("id")), Q_ARG(QVariant, 3));
                        QMetaObject::invokeMethod(setup, "setLeds", Q_RETURN_ARG(QVariant, r), Q_ARG(QVariant, segs[1].toMap().value("id")), Q_ARG(QVariant, 2));
                        int used = call("usedLeds", key).toInt();
                        if(used != 5)
                        {
                            qWarning("Self-test LED counts: header uses %d LEDs after setting its parts to 3 + 2, expected 5", used);
                        }
                        Diagnostics::Log(QString("Self-test LED counts: parts set to 3 + 2, header uses %1 of %2 LEDs").arg(used).arg(leds));

                        /*---------------------------------*\
                        | Split header (fans on a hub): both |
                        | parts show LEDs 0..3; identify    |
                        | lights 0..2 in the header colour, |
                        | LED 3 white, the rest dark        |
                        \*---------------------------------*/
                        QMetaObject::invokeMethod(setup, "setLeds", Q_RETURN_ARG(QVariant, r), Q_ARG(QVariant, segs[0].toMap().value("id")), Q_ARG(QVariant, 0));
                        QMetaObject::invokeMethod(setup, "setLeds", Q_RETURN_ARG(QVariant, r), Q_ARG(QVariant, segs[1].toMap().value("id")), Q_ARG(QVariant, 0));
                        QMetaObject::invokeMethod(setup, "setSplit", Q_RETURN_ARG(QVariant, r), Q_ARG(QVariant, key), Q_ARG(QVariant, true));
                        QMetaObject::invokeMethod(setup, "setReal",  Q_RETURN_ARG(QVariant, r), Q_ARG(QVariant, key), Q_ARG(QVariant, 4));
                        QVariantList split_segs = call("segmentsFor", key).toList();
                        bool split_ok = split_segs.size() == 2;
                        for(const QVariant& s : split_segs)
                        {
                            split_ok = split_ok && s.toMap().value("start").toInt() == 0 && s.toMap().value("count").toInt() == 4;
                        }
                        QColor want(call("ledColorFor", key).toString());
                        RGBController* zc = nullptr;
                        unsigned int   zs = 0;
                        for(RGBController* c : ResourceManager::get()->GetRGBControllers())
                        {
                            for(unsigned int z = 0; z < c->GetZoneCount(); z++)
                            {
                                if(backend->devices()->Key(c) + "/" + QString::number(z) == key) { zc = c; zs = c->GetZoneStartIndex(z); }
                            }
                        }
                        auto marker_ok = [&]()
                        {
                            if(!zc) return false;
                            RGBColor head = ToRGBColor(want.red(), want.green(), want.blue());
                            RGBColor mark = head == ToRGBColor(255, 255, 255) ? ToRGBColor(255, 0, 0) : ToRGBColor(255, 255, 255);
                            for(unsigned int l = 0; l < (unsigned int)leds; l++)
                            {
                                RGBColor expect = l < 3 ? head : (l == 3 ? mark : ToRGBColor(0, 0, 0));
                                if(zc->GetColor(zs + l) != expect) return false;
                            }
                            return true;
                        };
                        QElapsedTimer mw;
                        mw.start();
                        while(!marker_ok() && mw.elapsed() < 1500)
                        {
                            QThread::msleep(10);
                        }
                        const bool mark_ok = marker_ok();
                        if(!split_ok || !mark_ok)
                        {
                            qWarning("Self-test split header: segments %s, end marker on the LEDs %s", split_ok ? "OK" : "wrong", mark_ok ? "OK" : "wrong");
                        }
                        Diagnostics::Log(QString("Self-test split header: both parts show LEDs 0-3 %1, white end marker at LED 4 of 10 %2 (%3 ms)")
                                             .arg(split_ok ? "OK" : "WRONG", mark_ok ? "OK" : "WRONG").arg(mw.elapsed()));
                        canvas->setProperty("selectedId", segs[1].toMap().value("id"));
                        QString split_file = QString("%1/%2c_devices-split-header-end-marker.png").arg(shots).arg(*index, 2, 10, QChar('0'));
                        window->grabWindow().save(split_file);

                        // back to chained 3 + 2 for the rest of the test
                        QMetaObject::invokeMethod(setup, "setSplit", Q_RETURN_ARG(QVariant, r), Q_ARG(QVariant, key), Q_ARG(QVariant, false));
                        QMetaObject::invokeMethod(setup, "setReal",  Q_RETURN_ARG(QVariant, r), Q_ARG(QVariant, key), Q_ARG(QVariant, 0));
                        QMetaObject::invokeMethod(setup, "setLeds", Q_RETURN_ARG(QVariant, r), Q_ARG(QVariant, segs[0].toMap().value("id")), Q_ARG(QVariant, 3));
                        QMetaObject::invokeMethod(setup, "setLeds", Q_RETURN_ARG(QVariant, r), Q_ARG(QVariant, segs[1].toMap().value("id")), Q_ARG(QVariant, 2));
                    }
                    canvas->setProperty("selectedId", segs.size() == 2 ? segs[1].toMap().value("id") : QVariant(-1));
                    QString after_file = QString("%1/%2b_devices-one-header-two-parts.png").arg(shots).arg(*index, 2, 10, QChar('0'));
                    Diagnostics::Log(QString("Self-test screenshot %1: %2")
                                         .arg(window->grabWindow().save(after_file) ? "saved" : "FAILED", QDir::toNativeSeparators(after_file)));
                }
            }
        }
        if(*index >= count)
        {
            timer->stop();

            /*---------------------------------------------*\
            | Engine check: PC effects for 6 s, then the    |
            | devices' own modes. Each device should get    |
            | its mode set once per switch, never per frame |
            \*---------------------------------------------*/
            EffectEngine* fx      = backend->engine();
            const int     devices = backend->devices()->rowCount();

            /*---------------------------------------------*\
            | Case view must have handed every zone's spot  |
            | to the engine                                 |
            \*---------------------------------------------*/
            int zones = 0;
            for(RGBController* c : ResourceManager::get()->GetRGBControllers())
            {
                zones += (int)c->GetZoneCount();
            }
            const int placed   = fx->LayoutZoneCount();
            const int rows     = fx->LayoutShapeCount("fans");
            const int segments = fx->LayoutSegmentCount();
            if(segments != 6)
            {
                qWarning("Self-test: case layout has %d part(s) lit, expected 6 (4 headers, two of them on 2 parts)", segments);
            }
            if(rows != 2)
            {
                qWarning("Self-test: %d fan row(s) in the case layout, expected 2 (side and bottom)", rows);
            }
            if(!*identify_ok)
            {
                qWarning("Self-test: identify colours were never checked");
            }
            if(placed != 4)
            {
                qWarning("Self-test: case layout has %d zone(s) placed, expected 4 (of %d)", placed, zones);
            }
            Diagnostics::Log(QString("Self-test case layout: %1 of %2 zones placed on %3 parts, %4 fan rows").arg(placed).arg(zones).arg(segments).arg(rows));
            const int unused = fx->UnusedLedCount();
            if(unused != 5)
            {
                qWarning("Self-test: %d LED slot(s) past the parts' real LEDs, expected 5", unused);
            }

            /*---------------------------------------------*\
            | Speed scale: the chaser's pattern (9 LEDs for |
            | 3 colours) must take half a minute+ to pass   |
            | one LED at the slow end, under a second at    |
            | the top                                       |
            \*---------------------------------------------*/
            auto cycle = [](int s) { return 9.0f / (EffectEngine::SpeedFactor(s) * 30.0f); };
            const float loop_slowest = cycle(0);
            const float loop_fastest = cycle(100);
            bool rising = true;
            for(int s = 1; s <= 100; s++)
            {
                rising = rising && EffectEngine::SpeedFactor(s) > EffectEngine::SpeedFactor(s - 1);
            }
            if(loop_slowest < 30.0f || loop_fastest > 1.0f || !rising)
            {
                qWarning("Self-test speed scale: one colour cycle at an LED takes %.0f s at speed 0 and %.1f s at 100 (want 30 s+ and 1 s or less), rising %d", loop_slowest, loop_fastest, rising);
            }
            Diagnostics::Log(QString("Self-test speed scale: chaser colour cycle at an LED %1 s at speed 0, %2 s at 40, %3 s at 50, %4 s at 100; %5 unused LED slots")
                                 .arg(loop_slowest, 0, 'f', 0).arg(cycle(40), 0, 'f', 1)
                                 .arg(cycle(50), 0, 'f', 1).arg(loop_fastest, 0, 'f', 2).arg(unused));

            auto engine_phase = [=]()
            {
            const int     before  = fx->ModeApplyCount();
            Diagnostics::Log("Self-test engine phase: PC effect (chase) for 6 s");
            fx->setColors(QVariantList{ "#FF0000", "#00C850", "#FFFFFF" });
            fx->setEffect("chase");
            fx->setSpeed(100);
            fx->setRunOnPc(true);
            QTimer::singleShot(6000, this, [=]()
            {
                const int lit = fx->DarkSlotErrors();
                if(lit != 0)
                {
                    qWarning("Self-test: %d LED slot(s) past the parts' real LEDs were lit during the chase", lit);
                }
                const int hues = fx->ChaseColourCount();
                if(hues != 3)
                {
                    qWarning("Self-test chaser: a header with 9+ LEDs showed %d colour(s), expected red, green and white", hues);
                }
                Diagnostics::Log(QString("Self-test chase: %1 unused slot(s) lit (expected 0), fewest colours on a header %2 (expected 3)").arg(lit).arg(hues));

                /*-----------------------------------------*\
                | Tray menu: opens as LED Slate's own menu  |
                | (no native one) and the Profiles submenu  |
                | refills itself when opened, twice         |
                \*-----------------------------------------*/
                BuildTrayMenu();
                QMenu* profiles_menu = nullptr;
                for(QAction* a : tray_menu->actions())
                {
                    if(a->menu())
                    {
                        profiles_menu = a->menu();
                    }
                }
                // offscreen has no popups: run what opening does (aboutToShow refills Profiles)
                QCoreApplication::processEvents();
                int filled = -1;
                if(profiles_menu)
                {
                    for(int round = 0; round < 2; round++)
                    {
                        emit profiles_menu->aboutToShow();
                        QCoreApplication::processEvents();
                        filled = profiles_menu->actions().size();
                        emit profiles_menu->aboutToHide();
                        QCoreApplication::processEvents();
                    }
                }
                const bool menu_shown = !tray_menu->actions().isEmpty();
                tray_menu->hide();
                if(!menu_shown || filled < 1 || tray_menu->actions().size() < 4)
                {
                    qWarning("Self-test tray menu: shown %d, %d item(s), Profiles submenu %d entr(ies)", menu_shown, (int)tray_menu->actions().size(), filled);
                }
                Diagnostics::Log(QString("Self-test tray menu: opened with %1 items, Profiles submenu refilled twice with %2 entr(ies)").arg(tray_menu->actions().size()).arg(filled));
                int pc_switches = fx->ModeApplyCount() - before;
                if(pc_switches > devices)
                {
                    qWarning("Self-test: %d mode switches during 6 s of PC effect for %d devices (expected at most %d): something re-applies modes every frame", pc_switches, devices, devices);
                }
                Diagnostics::Log("Self-test engine phase: devices' built-in modes, then a fast slider drag");
                const int mid = fx->ModeApplyCount();
                fx->setRunOnPc(false);
                QTimer::singleShot(1500, this, [=]()
                {
                    int hw_switches = fx->ModeApplyCount() - mid;
                    if(hw_switches < 1 || hw_switches > devices)
                    {
                        qWarning("Self-test: %d mode switches for built-in modes on %d devices (expected 1 to %d)", hw_switches, devices, devices);
                    }

                    /*-------------------------------------*\
                    | Fast slider drag: 20 speed changes in |
                    | 0.8 s. The debug GPU (the only device |
                    | with built-in modes) must get its     |
                    | mode once, after the drag, with the   |
                    | final speed, not once per tick        |
                    | (The window is hidden meanwhile: the  |
                    | offscreen software renderer needs     |
                    | ~0.4 s per repaint, which would turn  |
                    | the drag into 20 separate changes)    |
                    \*-------------------------------------*/
                    if(window)
                    {
                        window->hide();
                    }
                    const int before_drag = fx->ModeApplyCount();
                    auto      ticks       = std::make_shared<int>(0);
                    auto      clock       = std::make_shared<QElapsedTimer>();
                    auto      max_gap     = std::make_shared<qint64>(0);
                    auto      last_tick   = std::make_shared<qint64>(0);
                    QTimer*   drag        = new QTimer(this);
                    drag->setInterval(40);
                    clock->start();
                    connect(drag, &QTimer::timeout, this, [=]()
                    {
                        const qint64 now = clock->elapsed();
                        *max_gap   = std::max(*max_gap, now - *last_tick);
                        *last_tick = now;
                        (*ticks)++;
                        fx->setSpeed(*ticks * 5);       // 5 .. 100
                        if(*ticks < 20)
                        {
                            return;
                        }
                        drag->stop();
                        drag->deleteLater();
                        const qint64 drag_ms = clock->elapsed();
                        Diagnostics::Log(QString("Self-test slider drag took %1 ms, longest gap between changes %2 ms").arg(drag_ms).arg(*max_gap));
                        if(*max_gap >= 250)
                        {
                            qWarning("Self-test slider drag: the UI thread stalled %lld ms between changes, so the drag test can't tell a drag from separate changes", (long long)*max_gap);
                        }
                        QTimer::singleShot(1000, this, [=]()
                        {
                            const int drag_switches = fx->ModeApplyCount() - before_drag;
                            int       gpu_speed     = -1;
                            QString   gpu_mode;
                            for(RGBController* c : ResourceManager::get()->GetRGBControllers())
                            {
                                if(c->GetName() == "Debug GPU" && c->GetActiveMode() >= 0)
                                {
                                    gpu_mode  = QString::fromStdString(c->GetModeName(c->GetActiveMode()));
                                    gpu_speed = (int)c->GetModeSpeed(c->GetActiveMode());
                                }
                            }
                            if(drag_switches != 1 || gpu_mode != "Marquee" || gpu_speed != 100)
                            {
                                qWarning("Self-test slider drag: %d mode send(s) for 20 speed changes (expected 1), GPU mode '%s' speed %d (expected 'Marquee' 100)",
                                         drag_switches, qPrintable(gpu_mode), gpu_speed);
                            }
                            Diagnostics::Log(QString("Self-test slider drag: 20 speed changes in 0.8 s -> %1 built-in mode send(s), GPU '%2' at speed %3")
                                                 .arg(drag_switches).arg(gpu_mode).arg(gpu_speed));

                            int warnings = Diagnostics::WarningCount();
                            Diagnostics::Log(QString("SELF-TEST %1: %2 warning(s), %3 device(s) shown, mode switches PC=%4 built-in=%5 drag=%6")
                                                 .arg(warnings == 0 ? "PASSED" : "FINISHED WITH WARNINGS")
                                                 .arg(warnings)
                                                 .arg(devices)
                                                 .arg(pc_switches)
                                                 .arg(hw_switches)
                                                 .arg(drag_switches));
                            QApplication::exit(warnings == 0 ? 0 : 2);
                        });
                    });
                    drag->start();
                });
            });
            };

            /*---------------------------------------------*\
            | Apply every theme the way the Themes screen   |
            | does and look at what the LEDs really get     |
            \*---------------------------------------------*/
            Diagnostics::Log(QString("Self-test engine phase: all %1 themes").arg(theme_list->size()));
            fx->setRunOnPc(true);
            fx->setMaster(100);
            auto   at    = std::make_shared<int>(-1);
            auto   right = std::make_shared<int>(0);
            QTimer* walk = new QTimer(this);
            walk->setInterval(900);
            connect(walk, &QTimer::timeout, this, [=]()
            {
                if(*at >= 0)
                {
                    const QVariantMap th      = theme_list->at(*at).toMap();
                    const QString     effect  = th.value("effect").toString();
                    const QString     problem = effect == "stars" ? QString() : fx->PaletteReport(effect == "chase");
                    if(!problem.isEmpty() || fx->effect() != effect)
                    {
                        qWarning("Self-test theme %s on the LEDs: %s", qPrintable(th.value("id").toString()), qPrintable(problem.isEmpty() ? QString("effect not applied") : problem));
                    }
                    else
                    {
                        (*right)++;
                    }
                }
                (*at)++;
                if(*at >= theme_list->size())
                {
                    walk->stop();
                    walk->deleteLater();
                    Diagnostics::Log(QString("Self-test themes on the LEDs: %1 of %2 right").arg(*right).arg(theme_list->size()));
                    engine_phase();
                    return;
                }
                QMetaObject::invokeMethod(themes, "apply", Q_ARG(QVariant, theme_list->at(*at).toMap().value("id")), Q_ARG(QVariant, false));
            });
            walk->start();
            return;
        }
        const Step& s = steps[*index];
        if(theme)
        {
            theme->setProperty("look", QString(s.look));
            theme->setProperty("themeName", QString(s.theme));
        }
        window->setProperty("screen", QString(s.screen));
        if(QObject* stage = window->findChild<QObject*>("ledStage"))
        {
            stage->setProperty("view", QString(s.view));
        }
        else if(*index == 0)
        {
            qWarning("Self-test: LED stage not found");
        }
        (*index)++;
    });
    timer->start();
}

void LedSlateApp::ShowWindow()
{
    if(window)
    {
        if(window->visibility() == QWindow::Minimized)
        {
            window->showNormal();
        }
        window->show();
        window->raise();
        window->requestActivate();
    }
}

void LedSlateApp::BuildTrayMenu()
{
    tray_menu = std::make_unique<QMenu>();

    QAction* open = tray_menu->addAction("Open LED Slate");
    connect(open, &QAction::triggered, this, &LedSlateApp::ShowWindow);

    QAction* lights = tray_menu->addAction("Lights on");
    lights->setCheckable(true);
    lights->setChecked(backend->engine()->lightsOn());
    connect(lights, &QAction::toggled, backend->engine(), &EffectEngine::setLightsOn);
    connect(backend->engine(), &EffectEngine::changed, lights, [this, lights]()
    {
        QSignalBlocker block(lights);
        lights->setChecked(backend->engine()->lightsOn());
    });

    QMenu* profiles = tray_menu->addMenu("Profiles");
    connect(profiles, &QMenu::aboutToShow, this, [this, profiles]()
    {
        profiles->clear();
        for(const QString& p : backend->profiles())
        {
            QAction* a = profiles->addAction(p);
            connect(a, &QAction::triggered, this, [this, p]() { backend->loadProfile(p); });
        }
        if(profiles->isEmpty())
        {
            profiles->addAction("No profiles")->setEnabled(false);
        }
    });

    tray_menu->addSeparator();
    QAction* quit = tray_menu->addAction("Quit");
    connect(quit, &QAction::triggered, qApp, &QApplication::quit);

}

void LedSlateApp::BuildTray()
{
    tray = std::make_unique<QSystemTrayIcon>(QIcon(":/ledslate/branding/ledslate-icon-64.png"));
    BuildTrayMenu();

    /*-----------------------------------------------------*\
    | No setContextMenu: Qt 6.8 then shows a native Windows |
    | menu, and refreshing the Profiles submenu while it    |
    | opens recursed inside qwindows.dll until the stack    |
    | overflowed (right-click = crash). LED Slate shows its |
    | own Qt menu at the cursor instead                     |
    \*-----------------------------------------------------*/
    /*-----------------------------------------------------*\
    | Windows lists a tray icon per exe path: a copy run    |
    | from the build folder says so, so it can be told      |
    | apart from the installed one in Settings              |
    \*-----------------------------------------------------*/
    const bool installed = QCoreApplication::applicationDirPath().contains("/dist/", Qt::CaseInsensitive);
    tray->setToolTip(installed ? "LED Slate" : "LED Slate (test build)");
    connect(tray.get(), &QSystemTrayIcon::activated, this, [this](QSystemTrayIcon::ActivationReason reason)
    {
        if(reason == QSystemTrayIcon::Trigger || reason == QSystemTrayIcon::DoubleClick)
        {
            ShowWindow();
        }
        else if(reason == QSystemTrayIcon::Context)
        {
            Diagnostics::Log("Tray menu opened");
            tray_menu->popup(QCursor::pos());
            tray_menu->activateWindow();

            /*---------------------------------------------*\
            | Tray stress test (LEDSLATE_TRAYTEST=1, real   |
            | desktop): also open the Profiles submenu the  |
            | way hovering does, then close both            |
            \*---------------------------------------------*/
            if(qEnvironmentVariableIntValue("LEDSLATE_TRAYTEST") == 1)
            {
                QTimer::singleShot(300, this, [this]()
                {
                    for(QAction* a : tray_menu->actions())
                    {
                        if(a->menu())
                        {
                            tray_menu->setActiveAction(a);
                            a->menu()->popup(tray_menu->geometry().topRight());
                            Diagnostics::Log(QString("Tray test: Profiles submenu open with %1 entr(ies)").arg(a->menu()->actions().size()));
                        }
                    }
                });
                QTimer::singleShot(900, this, [this]()
                {
                    tray_menu->hide();
                    Diagnostics::Log("Tray test: menu closed");
                });
            }
        }
    });
    tray->show();
}
