/*---------------------------------------------------------*\
| DeviceModel.cpp                                           |
|                                                           |
|   LED Slate: list model of OpenRGB controllers for QML.   |
|                                                           |
|   SPDX-License-Identifier: GPL-2.0-or-later               |
\*---------------------------------------------------------*/

#include "DeviceModel.h"

#include <QVariantMap>
#include "RGBController.h"
#include "ResourceManager.h"

static QColor ToQColor(RGBColor c)
{
    return QColor(RGBGetRValue(c), RGBGetGValue(c), RGBGetBValue(c));
}

DeviceModel::DeviceModel(QObject* parent) : QAbstractListModel(parent)
{
    /*-----------------------------------------------------*\
    | Live LED colours for the canvas, 15 times a second    |
    \*-----------------------------------------------------*/
    color_timer.setInterval(66);
    connect(&color_timer, &QTimer::timeout, this, &DeviceModel::RefreshColors);
    color_timer.start();
}

int DeviceModel::rowCount(const QModelIndex& parent) const
{
    if(parent.isValid())
    {
        return 0;
    }
    return (int)controllers.size();
}

int DeviceModel::totalLeds() const
{
    int total = 0;
    for(RGBController* c : controllers)
    {
        total += (int)c->GetLEDCount();
    }
    return total;
}

int DeviceModel::FindDirectMode(RGBController* controller)
{
    /*-----------------------------------------------------*\
    | OpenRGB convention: per-LED software control uses the |
    | mode named "Direct"                                   |
    \*-----------------------------------------------------*/
    for(unsigned int m = 0; m < controller->GetModeCount(); m++)
    {
        if(controller->GetModeName(m) == "Direct")
        {
            return (int)m;
        }
    }
    return -1;
}

QString DeviceModel::Key(RGBController* controller)
{
    return QString::fromStdString(controller->GetName()) + "|" + QString::fromStdString(controller->GetLocation());
}

RGBController* DeviceModel::Controller(int row) const
{
    if(row < 0 || row >= (int)controllers.size())
    {
        return nullptr;
    }
    return controllers[row];
}

void DeviceModel::Clear()
{
    beginResetModel();
    controllers.clear();
    colors.clear();
    fallback.clear();
    endResetModel();
    emit countChanged();
}

void DeviceModel::Reload()
{
    beginResetModel();
    controllers.clear();
    for(RGBController* c : ResourceManager::get()->GetRGBControllers())
    {
        if(!c->GetHidden())
        {
            controllers.push_back(c);
        }
    }
    colors.assign(controllers.size(), QVariantList());
    fallback.assign(controllers.size(), QString());
    endResetModel();
    emit countChanged();
    RefreshColors();
}

void DeviceModel::SetFallbackMode(int row, const QString& mode)
{
    if(row < 0 || row >= (int)fallback.size() || fallback[row] == mode)
    {
        return;
    }
    fallback[row] = mode;
    QModelIndex idx = index(row);
    emit dataChanged(idx, idx, { FallbackModeRole, ActiveModeRole });
}

void DeviceModel::RefreshColors()
{
    for(std::size_t i = 0; i < controllers.size(); i++)
    {
        RGBController* c = controllers[i];
        QVariantList list;
        unsigned int n = c->GetLEDCount();
        list.reserve(n);
        for(unsigned int l = 0; l < n; l++)
        {
            list.append(ToQColor(c->GetColor(l)));
        }
        if(list != colors[i])
        {
            colors[i] = list;
            QModelIndex idx = index((int)i);
            emit dataChanged(idx, idx, { ColorsRole });
        }
    }
}

QVariant DeviceModel::data(const QModelIndex& index, int role) const
{
    if(!index.isValid() || index.row() >= (int)controllers.size())
    {
        return QVariant();
    }

    RGBController* c = controllers[index.row()];

    switch(role)
    {
        case NameRole:
            {
                std::string name = c->GetDisplayName();
                return QString::fromStdString(name.empty() ? c->GetName() : name);
            }
        case VendorRole:
            return QString::fromStdString(c->GetVendor());
        case TypeRole:
            return QString::fromStdString(RGBController::DeviceTypeToString(c->GetDeviceType()));
        case LocationRole:
            return QString::fromStdString(c->GetLocation());
        case LedCountRole:
            return (int)c->GetLEDCount();
        case ZonesRole:
            {
                QVariantList zones;
                for(unsigned int z = 0; z < c->GetZoneCount(); z++)
                {
                    QVariantMap zone;
                    std::string display = c->GetZoneDisplayName(z);
                    zone["name"]     = QString::fromStdString(display.empty() ? c->GetZoneName(z) : display);
                    zone["leds"]     = (int)c->GetZoneLEDsCount(z);
                    zone["start"]    = (int)c->GetZoneStartIndex(z);
                    zone["min"]      = (int)c->GetZoneLEDsMin(z);
                    zone["max"]      = (int)c->GetZoneLEDsMax(z);
                    zone["resizable"]= c->GetZoneLEDsMin(z) != c->GetZoneLEDsMax(z);
                    zones.append(zone);
                }
                return zones;
            }
        case ModesRole:
            {
                QStringList modes;
                for(unsigned int m = 0; m < c->GetModeCount(); m++)
                {
                    modes.append(QString::fromStdString(c->GetModeName(m)));
                }
                return modes;
            }
        case ActiveModeRole:
            {
                int m = c->GetActiveMode();
                if(m < 0 || m >= (int)c->GetModeCount())
                {
                    return QString();
                }
                return QString::fromStdString(c->GetModeName(m));
            }
        case HasDirectRole:
            return FindDirectMode(c) >= 0;
        case ColorsRole:
            return colors[index.row()];
        case FallbackModeRole:
            return fallback[index.row()];
        case KeyRole:
            return Key(c);
    }
    return QVariant();
}

QHash<int, QByteArray> DeviceModel::roleNames() const
{
    return {
        { NameRole,         "name" },
        { VendorRole,       "vendor" },
        { TypeRole,         "deviceType" },
        { LocationRole,     "location" },
        { LedCountRole,     "ledCount" },
        { ZonesRole,        "zones" },
        { ModesRole,        "modes" },
        { ActiveModeRole,   "activeMode" },
        { HasDirectRole,    "hasDirect" },
        { ColorsRole,       "ledColors" },
        { FallbackModeRole, "fallbackMode" },
        { KeyRole,          "deviceKey" },
    };
}
