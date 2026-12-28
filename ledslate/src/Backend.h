/*---------------------------------------------------------*\
| Backend.h                                                 |
|                                                           |
|   LED Slate adapter layer: the one object QML talks to.   |
|   Wraps OpenRGB's ResourceManager, ProfileManager and     |
|   SettingsManager so upstream changes are fixed here.     |
|                                                           |
|   SPDX-License-Identifier: GPL-2.0-or-later               |
\*---------------------------------------------------------*/

#pragma once

#include <QObject>
#include <QStringList>
#include <QVariant>
#include "DeviceModel.h"
#include "EffectEngine.h"

class Backend : public QObject
{
    Q_OBJECT
    Q_PROPERTY(DeviceModel*  devices          READ devices          CONSTANT)
    Q_PROPERTY(EffectEngine* engine           READ engine           CONSTANT)
    Q_PROPERTY(QStringList   profiles         READ profiles         NOTIFY profilesChanged)
    Q_PROPERTY(QString       activeProfile    READ activeProfile    NOTIFY profilesChanged)
    Q_PROPERTY(bool          detecting        READ detecting        NOTIFY detectionChanged)
    Q_PROPERTY(int           detectionPercent READ detectionPercent NOTIFY detectionChanged)
    Q_PROPERTY(QStringList   hardwareSetups   READ hardwareSetups   NOTIFY hardwareSetupsChanged)
    Q_PROPERTY(QString       backendVersion   READ backendVersion   CONSTANT)
    Q_PROPERTY(QString       appVersion       READ appVersion       CONSTANT)

public:
    explicit Backend(QObject* parent = nullptr);
    ~Backend();

    DeviceModel*        devices()       { return &device_model; }
    EffectEngine*       engine()        { return &effect_engine; }
    QStringList         profiles() const;
    QString             activeProfile() const;
    bool                detecting() const        { return is_detecting; }
    int                 detectionPercent() const { return detection_percent; }
    QString             backendVersion() const;
    QString             appVersion() const       { return QStringLiteral("0.1.0"); }

    Q_INVOKABLE void    rescan();
    Q_INVOKABLE bool    loadProfile(const QString& name);
    Q_INVOKABLE bool    saveProfile(const QString& name);
    Q_INVOKABLE void    deleteProfile(const QString& name);          // to the Recycle Bin
    Q_INVOKABLE QVariantList profileDetails(const QString& name) const;
    Q_INVOKABLE bool    renameProfile(const QString& from, const QString& to);
    Q_INVOKABLE bool    replaceProfile(const QString& name);          // old version to the Recycle Bin

    /*-----------------------------------------------------*\
    | Hardware setups: the case setup (outline, parts,      |
    | header wiring, LED counts, colour order) saved under  |
    | a name in hardware\, or exported to / imported from a |
    | file to carry it to another PC. A replaced or deleted |
    | setup goes to the Recycle Bin                         |
    \*-----------------------------------------------------*/
    QStringList             hardwareSetups() const;
    Q_INVOKABLE bool        saveHardwareSetup(const QString& name, const QVariantMap& setup);
    Q_INVOKABLE QVariantMap readHardwareSetup(const QString& name) const;
    Q_INVOKABLE bool        deleteHardwareSetup(const QString& name);
    Q_INVOKABLE QString     exportHardwareSetup(const QString& name, const QVariantMap& setup);    // asks for a file; "" if cancelled
    Q_INVOKABLE QVariantMap importHardwareSetup();                                                 // asks for a file; empty if cancelled
    Q_INVOKABLE bool        exportHardwareSetupTo(const QString& path, const QString& name, const QVariantMap& setup);
    Q_INVOKABLE QVariantMap importHardwareSetupFrom(const QString& path) const;                     // { name, setup } or { error }

    /*-----------------------------------------------------*\
    | LED Slate preferences, kept in its own settings file  |
    | under the "LEDSlate" key                              |
    \*-----------------------------------------------------*/
    Q_INVOKABLE QVariant setting(const QString& key, const QVariant& fallback = QVariant()) const;
    Q_INVOKABLE void     setSetting(const QString& key, const QVariant& value);

    void                Start();

signals:
    void                profilesChanged();
    void                detectionChanged();
    void                hardwareSetupsChanged();

private slots:
    void                OnDetectionStarted();
    void                OnDetectionProgress();
    void                OnDeviceListUpdated();

private:
    static void         ResourceManagerCallback(void* arg, unsigned int reason);
    void                UseNewInstallDefaults();

    DeviceModel         device_model;
    EffectEngine        effect_engine;
    bool                is_detecting        = false;
    int                 detection_percent   = 0;
};
