/*---------------------------------------------------------*\
| Backend.cpp                                               |
|                                                           |
|   LED Slate adapter layer.                                |
|                                                           |
|   SPDX-License-Identifier: GPL-2.0-or-later               |
\*---------------------------------------------------------*/

#include "Backend.h"
#include "Diagnostics.h"

#include <QMetaObject>
#include <QThread>
#include "ProfileManager.h"
#include "ResourceManager.h"
#include "ResourceManagerCallback.h"
#include "SettingsManager.h"
#include "StringUtils.h"
#include "RGBController.h"
#include "filesystem.h"
#include <QColor>
#include <QJSValue>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QDateTime>
#include <QFileDialog>
#include <QJsonDocument>
#include <QJsonObject>
#include <QJsonArray>
#include <QSaveFile>
#include <QStandardPaths>
#ifdef _WIN32
#ifndef NOMINMAX
#define NOMINMAX
#endif
#include <windows.h>
#include <shellapi.h>
#endif
#include "nlohmann/json.hpp"

static const char* SETTINGS_KEY = "LEDSlate";

Backend::Backend(QObject* parent) : QObject(parent), device_model(this), effect_engine(&device_model, this)
{
}

Backend::~Backend()
{
    ResourceManager::get()->UnregisterResourceManagerCallback(&Backend::ResourceManagerCallback, this);
    effect_engine.Pause();
}

void Backend::Start()
{
    ResourceManager::get()->RegisterResourceManagerCallback(&Backend::ResourceManagerCallback, this);

    UseNewInstallDefaults();

    /*-----------------------------------------------------*\
    | Restore the last look                                 |
    \*-----------------------------------------------------*/
    effect_engine.setEffect(setting("effect", "wave").toString());
    effect_engine.setSpeed(setting("speed", 45).toInt());
    effect_engine.setBrightness(setting("brightness", 90).toInt());
    effect_engine.setMaster(setting("master", 80).toInt());
    effect_engine.setDirection(setting("direction", "right").toString());
    effect_engine.setRunOnPc(setting("runOnPc", false).toBool());
    QVariantList saved = setting("colors").toList();
    if(!saved.isEmpty())
    {
        effect_engine.setColors(saved);
    }

    OnDeviceListUpdated();
}

/*---------------------------------------------------------*\
| A new install follows the calendar themes, run from this  |
| PC, until the user picks something else. The choice is    |
| saved right away, and only when LED Slate has no settings |
| at all yet: an update never changes the look someone      |
| already has                                               |
\*---------------------------------------------------------*/
void Backend::UseNewInstallDefaults()
{
    SettingsManager* sm = ResourceManager::get()->GetSettingsManager();
    if(!sm)
    {
        return;
    }
    nlohmann::json saved = sm->GetSettings(SETTINGS_KEY);
    if(!saved.empty())
    {
        return;
    }
    setSetting("followCalendar", true);
    setSetting("runOnPc", true);
    Diagnostics::Log("New install: following the calendar themes, run from this PC");
}

/*---------------------------------------------------------*\
| ResourceManager events arrive on detection threads:       |
| hop to the GUI thread before touching anything            |
\*---------------------------------------------------------*/
void Backend::ResourceManagerCallback(void* arg, unsigned int reason)
{
    Backend* self = static_cast<Backend*>(arg);
    switch(reason)
    {
        case RESOURCEMANAGER_UPDATE_REASON_DETECTION_STARTED:
            QMetaObject::invokeMethod(self, "OnDetectionStarted", Qt::QueuedConnection);
            break;
        case RESOURCEMANAGER_UPDATE_REASON_DETECTION_PROGRESS_CHANGED:
            QMetaObject::invokeMethod(self, "OnDetectionProgress", Qt::QueuedConnection);
            break;
        case RESOURCEMANAGER_UPDATE_REASON_DETECTION_COMPLETE:
            QMetaObject::invokeMethod(self, "OnDetectionProgress", Qt::QueuedConnection);
            break;
        case RESOURCEMANAGER_UPDATE_REASON_DEVICE_LIST_UPDATED:
            /*---------------------------------------------*\
            | The controller list is about to change under  |
            | us: wait until the UI has let go of it. Same  |
            | pattern as OpenRGBDialog.                     |
            \*---------------------------------------------*/
            if(QThread::currentThread() == self->thread())
            {
                self->OnDeviceListUpdated();
            }
            else
            {
                QMetaObject::invokeMethod(self, "OnDeviceListUpdated", Qt::BlockingQueuedConnection);
            }
            break;
    }
}

void Backend::OnDetectionStarted()
{
    /*-----------------------------------------------------*\
    | Controllers are about to be replaced: stop using them |
    \*-----------------------------------------------------*/
    effect_engine.Pause();
    device_model.Clear();
    is_detecting      = true;
    detection_percent = 0;
    emit detectionChanged();
}

void Backend::OnDetectionProgress()
{
    detection_percent = (int)ResourceManager::get()->GetDetectionPercent();
    is_detecting      = detection_percent < 100;
    emit detectionChanged();
}

void Backend::OnDeviceListUpdated()
{
    effect_engine.Pause();
    device_model.Reload();
    effect_engine.Resume();
    Diagnostics::Log(QString("Device list updated: %1 device(s), %2 LED(s)").arg(device_model.rowCount()).arg(device_model.totalLeds()));

    bool still = ResourceManager::get()->GetDetectionPercent() < 100;
    if(is_detecting != still)
    {
        is_detecting = still;
        emit detectionChanged();
    }
    emit profilesChanged();
}

void Backend::rescan()
{
    ResourceManager::get()->RescanDevices();
}

/*---------------------------------------------------------*\
| Profiles                                                  |
\*---------------------------------------------------------*/
QStringList Backend::profiles() const
{
    QStringList list;
    ProfileManager* pm = ResourceManager::get()->GetProfileManager();
    if(pm)
    {
        for(const std::string& p : pm->GetProfileList())
        {
            list.append(QString::fromStdString(p));
        }
    }
    return list;
}

QString Backend::activeProfile() const
{
    ProfileManager* pm = ResourceManager::get()->GetProfileManager();
    return pm ? QString::fromStdString(pm->GetActiveProfile()) : QString();
}

bool Backend::loadProfile(const QString& name)
{
    ProfileManager* pm = ResourceManager::get()->GetProfileManager();
    if(!pm)
    {
        return false;
    }
    /*-----------------------------------------------------*\
    | A profile sets devices directly, so stop PC effects   |
    | and let the profile's own modes run                   |
    \*-----------------------------------------------------*/
    effect_engine.setRunOnPc(false);
    effect_engine.Hold();
    bool ok = pm->LoadProfile(name.toStdString());
    emit profilesChanged();
    return ok;
}

bool Backend::saveProfile(const QString& name)
{
    ProfileManager* pm = ResourceManager::get()->GetProfileManager();
    if(!pm || name.trimmed().isEmpty())
    {
        return false;
    }
    bool ok = pm->SaveProfile(name.trimmed().toStdString());
    pm->UpdateProfileList();
    emit profilesChanged();
    return ok;
}

/*---------------------------------------------------------*\
| Profile files never get erased: they go to the Recycle    |
| Bin, so a delete or a replace can always be undone        |
\*---------------------------------------------------------*/
static QString ProfilePath(const QString& name)
{
    filesystem::path path = ResourceManager::get()->GetConfigurationDirectory() / filesystem::u8path("profiles")
                          / filesystem::u8path(StringUtils::make_filename(name.toStdString()) + ".json");
    return QString::fromStdWString(path.wstring());
}

static bool SendToRecycleBin(const QString& path)
{
    if(!QFileInfo::exists(path))
    {
        return true;
    }

    /*-----------------------------------------------------*\
    | The self-test replaces and deletes files every run:   |
    | they go to a folder in its throwaway config instead   |
    | of filling the user's Recycle Bin                     |
    \*-----------------------------------------------------*/
    if(qEnvironmentVariableIntValue("LEDSLATE_SELFTEST") == 1)
    {
        QString bin = QString::fromStdWString((ResourceManager::get()->GetConfigurationDirectory() / "selftest-recycled").wstring());
        QDir().mkpath(bin);
        QString to = bin + "/" + QDateTime::currentDateTime().toString("yyyyMMdd_HHmmss_zzz_") + QFileInfo(path).fileName();
        bool moved = QFile::rename(path, to);
        Diagnostics::Log(QString("Self-test: file %1 the self-test recycle folder: %2").arg(moved ? "moved to" : "could NOT be moved to", QFileInfo(path).fileName()));
        return moved;
    }
#ifdef _WIN32
    std::wstring from = QDir::toNativeSeparators(path).toStdWString();
    from.push_back(L'\0');                                  // SHFileOperation wants a double-null list
    SHFILEOPSTRUCTW op = {};
    op.wFunc  = FO_DELETE;
    op.pFrom  = from.c_str();
    op.fFlags = FOF_ALLOWUNDO | FOF_NOCONFIRMATION | FOF_SILENT | FOF_NOERRORUI;
    bool ok = SHFileOperationW(&op) == 0 && !op.fAnyOperationsAborted && !QFileInfo::exists(path);
#else
    bool ok = QFile::moveToTrash(path);
#endif
    Diagnostics::Log(QString("File %1 Recycle Bin: %2").arg(ok ? "sent to" : "could NOT be sent to", QDir::toNativeSeparators(path)));
    return ok;
}

void Backend::deleteProfile(const QString& name)
{
    ProfileManager* pm = ResourceManager::get()->GetProfileManager();
    if(pm && SendToRecycleBin(ProfilePath(name)))
    {
        pm->UpdateProfileList();
        emit profilesChanged();
    }
}

bool Backend::replaceProfile(const QString& name)
{
    ProfileManager* pm = ResourceManager::get()->GetProfileManager();
    if(!pm || !SendToRecycleBin(ProfilePath(name)))
    {
        return false;
    }
    bool ok = pm->SaveProfile(name.toStdString());
    pm->UpdateProfileList();
    emit profilesChanged();
    return ok;
}

bool Backend::renameProfile(const QString& from, const QString& to)
{
    ProfileManager* pm = ResourceManager::get()->GetProfileManager();
    QString target = to.trimmed();
    if(!pm || target.isEmpty() || target == from || profiles().contains(target))
    {
        return false;
    }
    nlohmann::json j = pm->ReadProfileJSON(from.toStdString());
    if(!j.is_object() || !j.contains("controllers"))
    {
        return false;
    }
    j["profile_name"] = target.toStdString();
    if(!pm->SaveProfileFromJSON(j))
    {
        return false;
    }
    SendToRecycleBin(ProfilePath(from));

    /*-----------------------------------------------------*\
    | Keep OpenRGB's automatic profile choices pointing at  |
    | the renamed profile                                   |
    \*-----------------------------------------------------*/
    SettingsManager* sm = ResourceManager::get()->GetSettingsManager();
    if(sm)
    {
        nlohmann::json pms = sm->GetSettings("ProfileManager");
        bool changed = false;
        for(auto& item : pms.items())
        {
            if(item.value().is_object() && item.value().contains("name") && item.value()["name"] == from.toStdString())
            {
                item.value()["name"] = target.toStdString();
                changed = true;
            }
        }
        if(changed)
        {
            sm->SetSettings("ProfileManager", pms);
            sm->SaveSettings();
        }
    }
    pm->UpdateProfileList();
    emit profilesChanged();
    return true;
}

/*---------------------------------------------------------*\
| What a profile does to each device, for the preview:      |
| device, mode and the colours it sets                      |
\*---------------------------------------------------------*/
QVariantList Backend::profileDetails(const QString& name) const
{
    QVariantList out;
    ProfileManager* pm = ResourceManager::get()->GetProfileManager();
    if(!pm)
    {
        return out;
    }
    nlohmann::json j = pm->ReadProfileJSON(name.toStdString());
    if(!j.is_object() || !j.contains("controllers") || !j["controllers"].is_array())
    {
        return out;
    }
    auto hex = [](unsigned int c)
    {
        return QColor(c & 0xFF, (c >> 8) & 0xFF, (c >> 16) & 0xFF).name();
    };
    for(const nlohmann::json& c : j["controllers"])
    {
        QVariantMap dev;
        std::string display = c.value("display_name", std::string());
        dev["name"] = QString::fromStdString(display.empty() ? c.value("name", std::string("Device")) : display);

        QString     mode_name;
        QStringList colors;
        bool        per_led = false;
        int         active  = c.value("active_mode", -1);
        if(c.contains("modes") && active >= 0 && active < (int)c["modes"].size())
        {
            const nlohmann::json& m = c["modes"][active];
            mode_name = QString::fromStdString(m.value("name", std::string()));
            per_led   = m.value("color_mode", 0) == MODE_COLORS_PER_LED;
            if(!per_led && m.contains("colors") && m["colors"].is_array())
            {
                for(const nlohmann::json& col : m["colors"])
                {
                    colors.append(hex(col.get<unsigned int>()));
                }
            }
        }
        if((per_led || mode_name == "Direct") && c.contains("colors") && c["colors"].is_array())
        {
            /*-------------------------------------------------*\
            | Up to 40 evenly spaced LEDs is plenty to show     |
            | the pattern                                       |
            \*-------------------------------------------------*/
            const nlohmann::json& all = c["colors"];
            std::size_t n    = all.size();
            std::size_t show = std::min<std::size_t>(n, 40);
            for(std::size_t i = 0; i < show; i++)
            {
                colors.append(hex(all[(i * n) / show].get<unsigned int>()));
            }
        }
        dev["mode"]   = mode_name;
        dev["colors"] = colors;
        out.append(dev);
    }
    return out;
}

QString Backend::backendVersion() const
{
    return QStringLiteral("OpenRGB " VERSION_STRING);
}

/*---------------------------------------------------------*\
| Preferences                                               |
\*---------------------------------------------------------*/
static nlohmann::json ToJson(const QVariant& in)
{
    QVariant v = in;
    if(v.metaType() == QMetaType::fromType<QJSValue>())
    {
        v = v.value<QJSValue>().toVariant();            // JS objects arriving from QML
    }
    switch(v.typeId())
    {
        case QMetaType::QVariantMap:
            {
                nlohmann::json obj = nlohmann::json::object();
                QVariantMap map = v.toMap();
                for(auto it = map.cbegin(); it != map.cend(); ++it)
                {
                    obj[it.key().toStdString()] = ToJson(it.value());
                }
                return obj;
            }
        case QMetaType::Bool:    return v.toBool();
        case QMetaType::Int:
        case QMetaType::LongLong:return v.toLongLong();
        case QMetaType::Double:  return v.toDouble();
        case QMetaType::QColor:  return v.value<QColor>().name().toStdString();
        case QMetaType::QVariantList:
        case QMetaType::QStringList:
            {
                nlohmann::json arr = nlohmann::json::array();
                for(const QVariant& item : v.toList())
                {
                    arr.push_back(ToJson(item));
                }
                return arr;
            }
        default:                 return v.toString().toStdString();
    }
}

static QVariant FromJson(const nlohmann::json& j)
{
    if(j.is_boolean())          return j.get<bool>();
    if(j.is_number_integer())   return (qlonglong)j.get<long long>();
    if(j.is_number())           return j.get<double>();
    if(j.is_string())           return QString::fromStdString(j.get<std::string>());
    if(j.is_object())
    {
        QVariantMap map;
        for(auto it = j.begin(); it != j.end(); ++it)
        {
            map.insert(QString::fromStdString(it.key()), FromJson(it.value()));
        }
        return map;
    }
    if(j.is_array())
    {
        QVariantList list;
        for(const nlohmann::json& item : j)
        {
            list.append(FromJson(item));
        }
        return list;
    }
    return QVariant();
}

QVariant Backend::setting(const QString& key, const QVariant& fallback) const
{
    SettingsManager* sm = ResourceManager::get()->GetSettingsManager();
    if(!sm)
    {
        return fallback;
    }
    nlohmann::json all = sm->GetSettings(SETTINGS_KEY);
    std::string k = key.toStdString();
    if(!all.is_object() || !all.contains(k))
    {
        return fallback;
    }
    return FromJson(all[k]);
}

void Backend::setSetting(const QString& key, const QVariant& value)
{
    SettingsManager* sm = ResourceManager::get()->GetSettingsManager();
    if(!sm)
    {
        return;
    }
    nlohmann::json all = sm->GetSettings(SETTINGS_KEY);
    if(!all.is_object())
    {
        all = nlohmann::json::object();
    }
    all[key.toStdString()] = ToJson(value);
    sm->SetSettings(SETTINGS_KEY, all);
    sm->SaveSettings();
}

/*---------------------------------------------------------*\
| Hardware setups                                           |
|                                                           |
|   File: { format, version, name, saved, caseSetup }.      |
|   caseSetup is the Devices tab's setup as CaseSetup.qml  |
|   keeps it. Header keys are "<device>|<location>/<zone>"; |
|   on another PC the location differs, so CaseSetup.qml    |
|   matches them again by device name and zone number       |
\*---------------------------------------------------------*/
static const char* HW_FORMAT  = "LED Slate hardware setup";
static const int   HW_VERSION = 1;

static QString HardwareDir()
{
    return QString::fromStdWString((ResourceManager::get()->GetConfigurationDirectory() / "hardware").wstring());
}

static QString HardwarePath(const QString& name)
{
    return HardwareDir() + "/" + QString::fromStdString(StringUtils::make_filename(name.trimmed().toStdString())) + ".json";
}

static bool WriteHardwareFile(const QString& path, const QString& name, const QVariantMap& setup)
{
    QJsonObject o;
    o["format"]    = HW_FORMAT;
    o["version"]   = HW_VERSION;
    o["name"]      = name.trimmed();
    o["saved"]     = QDateTime::currentDateTime().toString(Qt::ISODate);
    o["caseSetup"] = QJsonObject::fromVariantMap(setup);

    QDir().mkpath(QFileInfo(path).absolutePath());
    QSaveFile f(path);                                      // written in full or not at all
    if(!f.open(QIODevice::WriteOnly))
    {
        return false;
    }
    f.write(QJsonDocument(o).toJson(QJsonDocument::Indented));
    return f.commit();
}

static QVariantMap ReadHardwareFile(const QString& path)
{
    QFile f(path);
    if(!f.open(QIODevice::ReadOnly))
    {
        return { { "error", "The file can't be opened." } };
    }
    QJsonParseError err;
    QJsonDocument   d = QJsonDocument::fromJson(f.readAll(), &err);
    if(err.error != QJsonParseError::NoError || !d.isObject())
    {
        return { { "error", "This isn't a LED Slate hardware setup file." } };
    }
    QJsonObject o     = d.object();
    QJsonObject setup = o.value("caseSetup").toObject();
    if(o.value("format").toString() != HW_FORMAT || !setup.value("fixtures").isArray())
    {
        return { { "error", "This isn't a LED Slate hardware setup file." } };
    }
    if(o.value("version").toInt() > HW_VERSION)
    {
        return { { "error", "This file was saved by a newer LED Slate." } };
    }
    QString name = o.value("name").toString().trimmed();
    if(name.isEmpty())
    {
        name = QFileInfo(path).completeBaseName();
    }
    return { { "name", name }, { "saved", o.value("saved").toString() }, { "setup", setup.toVariantMap() } };
}

QStringList Backend::hardwareSetups() const
{
    QStringList names;
    for(const QFileInfo& fi : QDir(HardwareDir()).entryInfoList({ "*.json" }, QDir::Files))
    {
        QVariantMap m = ReadHardwareFile(fi.absoluteFilePath());
        if(!m.contains("error"))
        {
            names << m.value("name").toString();
        }
    }
    names.sort(Qt::CaseInsensitive);
    return names;
}

bool Backend::saveHardwareSetup(const QString& name, const QVariantMap& setup)
{
    if(name.trimmed().isEmpty() || !setup.value("fixtures").canConvert<QVariantList>())
    {
        return false;
    }
    const QString path = HardwarePath(name);
    if(!SendToRecycleBin(path))                             // an older setup with this name: recoverable
    {
        return false;
    }
    bool ok = WriteHardwareFile(path, name, setup);
    Diagnostics::Log(QString("Hardware setup '%1' %2 (%3 part(s))").arg(name.trimmed(), ok ? "saved" : "could NOT be saved").arg(setup.value("fixtures").toList().size()));
    emit hardwareSetupsChanged();
    return ok;
}

QVariantMap Backend::readHardwareSetup(const QString& name) const
{
    return ReadHardwareFile(HardwarePath(name));
}

bool Backend::deleteHardwareSetup(const QString& name)
{
    bool ok = SendToRecycleBin(HardwarePath(name));
    emit hardwareSetupsChanged();
    return ok;
}

bool Backend::exportHardwareSetupTo(const QString& path, const QString& name, const QVariantMap& setup)
{
    if(path.isEmpty() || !SendToRecycleBin(path))           // the file the user chose to replace: recoverable
    {
        return false;
    }
    bool ok = WriteHardwareFile(path, name, setup);
    Diagnostics::Log(QString("Hardware setup '%1' %2 %3").arg(name.trimmed(), ok ? "exported to" : "could NOT be exported to", QDir::toNativeSeparators(path)));
    return ok;
}

QVariantMap Backend::importHardwareSetupFrom(const QString& path) const
{
    QVariantMap m = ReadHardwareFile(path);
    Diagnostics::Log(QString("Hardware setup import from %1: %2").arg(QDir::toNativeSeparators(path), m.contains("error") ? m.value("error").toString() : "'" + m.value("name").toString() + "'"));
    return m;
}

QString Backend::exportHardwareSetup(const QString& name, const QVariantMap& setup)
{
    const QString start = QStandardPaths::writableLocation(QStandardPaths::DocumentsLocation) + "/"
                        + QString::fromStdString(StringUtils::make_filename(name.trimmed().toStdString())) + ".json";
    const QString path  = QFileDialog::getSaveFileName(nullptr, "Export hardware setup", start, "LED Slate hardware setup (*.json)");
    if(path.isEmpty())
    {
        return QString();
    }
    return exportHardwareSetupTo(path, name, setup) ? path : QString();
}

QVariantMap Backend::importHardwareSetup()
{
    const QString path = QFileDialog::getOpenFileName(nullptr, "Import hardware setup", QStandardPaths::writableLocation(QStandardPaths::DocumentsLocation),
                                                      "LED Slate hardware setup (*.json)");
    if(path.isEmpty())
    {
        return QVariantMap();
    }
    return importHardwareSetupFrom(path);
}
