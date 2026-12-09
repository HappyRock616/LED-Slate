/*---------------------------------------------------------*\
| DeviceModel.h                                             |
|                                                           |
|   LED Slate: list model of OpenRGB controllers for QML.   |
|   Part of the adapter layer: the only place (with         |
|   Backend and EffectEngine) that touches OpenRGB classes. |
|                                                           |
|   SPDX-License-Identifier: GPL-2.0-or-later               |
\*---------------------------------------------------------*/

#pragma once

#include <QAbstractListModel>
#include <QColor>
#include <QTimer>
#include <QVariantList>
#include <vector>

class RGBController;

class DeviceModel : public QAbstractListModel
{
    Q_OBJECT
    Q_PROPERTY(int count READ rowCount NOTIFY countChanged)
    Q_PROPERTY(int totalLeds READ totalLeds NOTIFY countChanged)

public:
    enum Roles
    {
        NameRole = Qt::UserRole + 1,
        VendorRole,
        TypeRole,
        LocationRole,
        LedCountRole,
        ZonesRole,
        ModesRole,
        ActiveModeRole,
        HasDirectRole,
        ColorsRole,
        FallbackModeRole,
        KeyRole,                // stable id for layouts: name|location
    };

    explicit DeviceModel(QObject* parent = nullptr);

    int                     rowCount(const QModelIndex& parent = QModelIndex()) const override;
    QVariant                data(const QModelIndex& index, int role) const override;
    QHash<int, QByteArray>  roleNames() const override;

    int                     totalLeds() const;

    /*-----------------------------------------------------*\
    | Rebuild from ResourceManager (call on the GUI thread) |
    \*-----------------------------------------------------*/
    void                    Reload();
    void                    Clear();

    RGBController*          Controller(int row) const;
    const std::vector<RGBController*>& Controllers() const { return controllers; }

    /*-----------------------------------------------------*\
    | Name of the built-in mode a device fell back to when  |
    | it can't follow a PC effect (set by EffectEngine)     |
    \*-----------------------------------------------------*/
    void                    SetFallbackMode(int row, const QString& mode);

    static int              FindDirectMode(RGBController* controller);
    static QString      Key(RGBController* controller);

signals:
    void                    countChanged();

private:
    void                    RefreshColors();

    std::vector<RGBController*> controllers;
    std::vector<QVariantList>   colors;
    std::vector<QString>        fallback;
    QTimer                      color_timer;
};
