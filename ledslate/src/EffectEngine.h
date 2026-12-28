/*---------------------------------------------------------*\
| EffectEngine.h                                            |
|                                                           |
|   LED Slate: software lighting effects.                   |
|                                                           |
|   Devices with OpenRGB's "Direct" mode follow the effect  |
|   frame by frame ("Runs on: This PC"). Devices without    |
|   it get the closest built-in hardware mode instead.      |
|                                                           |
|   SPDX-License-Identifier: GPL-2.0-or-later               |
\*---------------------------------------------------------*/

#pragma once

#include <QColor>
#include <QObject>
#include <QVariantList>
#include "RGBController.h"
#include <algorithm>
#include <atomic>
#include <cmath>
#include <mutex>
#include <thread>
#include <vector>

class RGBController;
class DeviceModel;

class EffectEngine : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QString      effect      READ effect     WRITE setEffect     NOTIFY changed)
    Q_PROPERTY(QVariantList colors      READ colors     WRITE setColors     NOTIFY changed)
    Q_PROPERTY(int          speed       READ speed      WRITE setSpeed      NOTIFY changed)
    Q_PROPERTY(int          brightness  READ brightness WRITE setBrightness NOTIFY changed)
    Q_PROPERTY(int          master      READ master     WRITE setMaster     NOTIFY changed)
    Q_PROPERTY(QString      direction   READ direction  WRITE setDirection  NOTIFY changed)
    Q_PROPERTY(bool         lightsOn    READ lightsOn   WRITE setLightsOn   NOTIFY changed)
    Q_PROPERTY(bool         runOnPc     READ runOnPc    WRITE setRunOnPc    NOTIFY changed)
    Q_PROPERTY(int          fps         READ fps        WRITE setFps        NOTIFY changed)
    Q_PROPERTY(QStringList  effects     READ effects    CONSTANT)

public:
    explicit EffectEngine(DeviceModel* model, QObject* parent = nullptr);
    ~EffectEngine();

    QString         effect() const;
    QVariantList    colors() const;
    int             speed() const       { return speed_value; }
    int             brightness() const  { return brightness_value; }
    int             master() const      { return master_value; }
    QString         direction() const;
    bool            lightsOn() const    { return lights_on; }
    bool            runOnPc() const     { return run_on_pc; }
    int             fps() const         { return fps_value; }
    QStringList     effects() const;

    void            setEffect(const QString& e);
    void            setColors(const QVariantList& c);
    void            setSpeed(int s);
    void            setBrightness(int b);
    void            setMaster(int m);
    void            setDirection(const QString& d);
    void            setLightsOn(bool on);
    void            setRunOnPc(bool pc);
    void            setFps(int f);

    /*-----------------------------------------------------*\
    | Stop driving devices (before a rescan) and start      |
    | again with the model's current device list            |
    \*-----------------------------------------------------*/
    void            Pause();
    void            Resume();
    void            Hold();     // stop until the next change (a profile owns the lights)

    /*-----------------------------------------------------*\
    | Case layout: "<deviceKey>/<zone>" -> shape map        |
    | { shape: "line"|"ring"|"fans", x1, y1, x2, y2, r, n } |
    | in 0..1 case coordinates. ring: centre x1,y1, radius  |
    | x2 (fraction of the case width). fans: n fan rings of |
    | radius r, centres from x1,y1 to x2,y2. Zones without  |
    | an entry keep the simple one-row-per-device layout.   |
    | A zone on several parts: { segments: [ { shape map,   |
    | start, count } ] }, LEDs start..start+count-1 of the  |
    | zone along each part in chain order.                  |
    \*-----------------------------------------------------*/
    Q_INVOKABLE void setLayout(const QVariantMap& layout);
    int              LayoutZoneCount();
    int              LayoutShapeCount(const QString& shape);
    int              LayoutSegmentCount();               // parts placed (a header on 3 parts = 3)
    int              UnusedLedCount();                   // slots past the parts' real LEDs
    int              DarkSlotErrors();                   // unused slots that are lit (should be 0)
    QString          PaletteReport(bool all_at_once);    // self-test: "" if every lit LED shows a palette colour (and, all_at_once, long headers show them all)
    int              ChaseColourCount();                 // fewest distinct colours on any header with 9+ lit LEDs (self-test)
    static constexpr float CASE_ASPECT = 1.25f;          // case width / height, shared with CaseSetup.qml

    /*-----------------------------------------------------*\
    | Identify mode (Devices tab): every zone shows its own |
    | constant colour, "<deviceKey>/<zone>" -> "#rrggbb",   |
    | sent once in Direct mode (the same colour path as the |
    | PC effects, so what shows here is what effects use),  |
    | else Static                                           |
    \*-----------------------------------------------------*/
    Q_INVOKABLE void setIdentify(bool on, const QVariantMap& colors);
    bool             Identifying() const { return identify_on; }

    /*-----------------------------------------------------*\
    | Headers wired with red and green the other way round: |
    | "<deviceKey>/<zone>" -> true swaps R and G for every  |
    | colour LED Slate sends to that header                 |
    \*-----------------------------------------------------*/
    Q_INVOKABLE void setColorOrder(const QVariantMap& swap_rg);
    int              SwappedLedCount();                   // self-test

signals:
    void            changed();

private:
    struct Device
    {
        RGBController*      controller;
        int                 row;
        int                 direct_mode;
        std::vector<float>  x;
        std::vector<float>  y;
        std::vector<float>  seed;
        std::vector<unsigned int> last;             // last frame sent as RGBColor (skip repeats)
        std::vector<float>  chain;                  // 0..1 along the LED's header (its real LEDs)
        std::vector<float>  idx;                    // LED number within its header (0, 1, 2 ...)
        std::vector<unsigned char> used;            // 0 = slot past the header's real LEDs: kept dark
        std::vector<unsigned char> swap;            // 1 = this LED's header has red and green swapped
        bool                engaged      = false;   // Direct mode sent since Resume
        bool                warned_mode  = false;   // logged "left Direct mode" once
    };
    static RGBColor Out(const Device& d, unsigned int l, RGBColor c)
    {
        return (l < d.swap.size() && d.swap[l]) ? ToRGBColor(RGBGetGValue(c), RGBGetRValue(c), RGBGetBValue(c)) : c;
    }
    QVariantMap     swap_map;                            // guarded by devices_mutex

public:
    /*-----------------------------------------------------*\
    | Diagnostics, read by the self-test and the log        |
    \*-----------------------------------------------------*/
    int             ModeApplyCount() const { return mode_apply_count; }
    static QStringList SelfCheckPalettes();   // empty = OK
    /*-----------------------------------------------------*\
    | Speed slider 0..100 -> effect rate, exponential so    |
    | the low end is very slow: the chaser moves 0.24 LEDs  |
    | a second at 0, 2 at 40, 5 at 60 and 48 at 100 (rate   |
    | = SpeedFactor x 30 LEDs/s)                            |
    \*-----------------------------------------------------*/
    static float    SpeedFactor(int speed) { return 0.008f * std::pow(200.0f, (float)std::clamp(speed, 0, 100) / 100.0f); }
    /*-----------------------------------------------------*\
    | The other effects have their own scale: seconds for   |
    | one full loop (a breath, a pass of the wave, the time |
    | between two twinkles of an LED), from slow at 0 to    |
    | fast at 100, exponential in between. They used to     |
    | borrow the chaser's scale, which made them crawl      |
    \*-----------------------------------------------------*/
    static float    LoopSeconds(const QString& effect, int speed);
    /*-----------------------------------------------------*\
    | Screen colour -> LED colour. Screens darken the lower |
    | channels of a colour (gamma), LEDs don't, so orange   |
    | came out yellow and pastels almost white. White and   |
    | pure colours stay as they are                         |
    \*-----------------------------------------------------*/
    static QColor   LedColor(const QColor& screen);

private:
    std::atomic<int>    mode_apply_count { 0 };
    std::atomic<int>    frame_count      { 0 };
    std::atomic<int>    stream_count     { 0 };
    void            LogStats();
    void            BuildPositions(Device& d);          // devices_mutex held
    void            PlaceShape(Device& d, const QVariantMap& shape, unsigned int start, unsigned int count);
    QVariantMap     layout_map;                          // guarded by devices_mutex

    void            Run();
    void            ApplyHardwareModes(bool direct_devices, bool builtin_devices);
    void            BuiltInModesDueIn(int ms);
    void            ApplyIdentify(const QVariantMap& colors);   // devices_mutex held
    std::atomic<bool>   identify_on     { false };
    QVariantMap         identify_map;                   // guarded by params_mutex
    void            ParamsChanged();
    QColor          Sample(const std::vector<QColor>& palette, float t) const;      // looping blend (waves)
public:
    static QColor   ChaseColor(const std::vector<QColor>& palette, float pos, float* k);  // pos = LED number minus the run offset; blocks of 3 LEDs per colour, repeating
private:

    DeviceModel*        model;

    mutable std::mutex  params_mutex;
    QString             effect_name     = "wave";
    std::vector<QColor> palette         = { QColor("#FF8A1F"), QColor("#C2410C"), QColor("#FFD84D") };
    QString             direction_name  = "right";
    std::atomic<int>    speed_value     { 45 };
    std::atomic<int>    brightness_value{ 90 };
    std::atomic<int>    master_value    { 80 };
    std::atomic<bool>   lights_on       { true };
    std::atomic<bool>   run_on_pc       { false };
    std::atomic<int>    fps_value       { 30 };

    std::mutex          devices_mutex;
    std::vector<Device> devices;

    std::atomic<bool>   running         { false };
    std::atomic<bool>   hw_dirty        { true };       // Direct devices / identify: next frame

    /*-----------------------------------------------------*\
    | Built-in modes wait until the settings stop changing: |
    | a slider drag would otherwise re-send the mode on     |
    | every tick, and some hardware (GPU lights) restarts   |
    | its effect each time, so it flickers                  |
    \*-----------------------------------------------------*/
    static constexpr int    BUILTIN_SETTLE_MS = 300;
    std::atomic<bool>       builtin_pending { true };
    std::atomic<long long>  builtin_due_ms  { 0 };      // steady clock
    bool                held            = false;
    std::thread         worker;
};
