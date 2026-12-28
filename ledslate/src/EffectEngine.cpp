/*---------------------------------------------------------*\
| EffectEngine.cpp                                          |
|                                                           |
|   LED Slate: software lighting effects.                   |
|                                                           |
|   SPDX-License-Identifier: GPL-2.0-or-later               |
\*---------------------------------------------------------*/

#include "EffectEngine.h"
#include "DeviceModel.h"

#include <QMetaObject>
#include <QSet>
#include <algorithm>
#include <chrono>
#include <cmath>
#include <random>
#include "RGBController.h"
#include "Diagnostics.h"

static constexpr float PI = 3.14159265f;

static float Fract(float v)
{
    return v - std::floor(v);
}

EffectEngine::EffectEngine(DeviceModel* m, QObject* parent) : QObject(parent), model(m)
{
}

EffectEngine::~EffectEngine()
{
    Pause();
}

/*---------------------------------------------------------*\
| Properties                                                |
\*---------------------------------------------------------*/
QString EffectEngine::effect() const
{
    std::lock_guard<std::mutex> lock(params_mutex);
    return effect_name;
}

QVariantList EffectEngine::colors() const
{
    std::lock_guard<std::mutex> lock(params_mutex);
    QVariantList list;
    for(const QColor& c : palette)
    {
        list.append(c);
    }
    return list;
}

QString EffectEngine::direction() const
{
    std::lock_guard<std::mutex> lock(params_mutex);
    return direction_name;
}

QStringList EffectEngine::effects() const
{
    return { "static", "breathing", "wave", "spectrum", "chase", "stars" };
}

void EffectEngine::setEffect(const QString& e)
{
    {
        std::lock_guard<std::mutex> lock(params_mutex);
        if(effect_name == e || !effects().contains(e))
        {
            return;
        }
        effect_name = e;
    }
    ParamsChanged();
}

void EffectEngine::setColors(const QVariantList& c)
{
    std::vector<QColor> next;
    for(const QVariant& v : c)
    {
        QColor col = v.value<QColor>();
        if(col.isValid())
        {
            next.push_back(col);
        }
    }
    if(next.empty())
    {
        return;
    }
    {
        std::lock_guard<std::mutex> lock(params_mutex);
        palette = next;
    }
    ParamsChanged();
}

void EffectEngine::setSpeed(int s)
{
    speed_value = std::clamp(s, 0, 100);
    ParamsChanged();
}

void EffectEngine::setBrightness(int b)
{
    brightness_value = std::clamp(b, 0, 100);
    ParamsChanged();
}

void EffectEngine::setMaster(int m)
{
    master_value = std::clamp(m, 0, 100);
    ParamsChanged();
}

void EffectEngine::setDirection(const QString& d)
{
    {
        std::lock_guard<std::mutex> lock(params_mutex);
        direction_name = d;
    }
    ParamsChanged();
}

void EffectEngine::setLightsOn(bool on)
{
    lights_on = on;
    ParamsChanged();
}

void EffectEngine::setRunOnPc(bool pc)
{
    run_on_pc = pc;
    ParamsChanged();
}

void EffectEngine::setFps(int f)
{
    fps_value = std::clamp(f, 5, 60);
    emit changed();
}

static long long SteadyMs()
{
    return std::chrono::duration_cast<std::chrono::milliseconds>(std::chrono::steady_clock::now().time_since_epoch()).count();
}

void EffectEngine::BuiltInModesDueIn(int ms)
{
    builtin_due_ms  = SteadyMs() + ms;
    builtin_pending = true;
}

void EffectEngine::ParamsChanged()
{
    hw_dirty = true;
    BuiltInModesDueIn(BUILTIN_SETTLE_MS);
    if(held)
    {
        /*-------------------------------------------------*\
        | The user changed something after loading a        |
        | profile: LED Slate takes the lights back          |
        \*-------------------------------------------------*/
        held = false;
        Resume();
    }
    emit changed();
}

void EffectEngine::Hold()
{
    Pause();
    held = true;
}

/*---------------------------------------------------------*\
| Start / stop                                              |
\*---------------------------------------------------------*/
void EffectEngine::Pause()
{
    running = false;
    if(worker.joinable())
    {
        worker.join();
    }
}

void EffectEngine::Resume()
{
    Pause();
    if(held)
    {
        return;
    }

    {
        std::lock_guard<std::mutex> lock(devices_mutex);
        devices.clear();

        const std::vector<RGBController*>& list = model->Controllers();
        std::mt19937 rng(1234);
        std::uniform_real_distribution<float> uni(0.0f, 1.0f);

        /*-------------------------------------------------*\
        | First layout: one row per device, LEDs spread     |
        | left to right. The canvas Arrange mode replaces   |
        | this with real positions later.                   |
        \*-------------------------------------------------*/
        for(std::size_t i = 0; i < list.size(); i++)
        {
            Device d;
            d.controller  = list[i];
            d.row         = (int)i;
            d.direct_mode = DeviceModel::FindDirectMode(list[i]);
            unsigned int n = list[i]->GetLEDCount();
            for(unsigned int l = 0; l < n; l++)
            {
                d.x.push_back(n > 1 ? (float)l / (float)(n - 1) : 0.5f);
                d.y.push_back(((float)i + 0.5f) / (float)list.size());
                d.seed.push_back(uni(rng));
            }
            BuildPositions(d);
            devices.push_back(d);
        }
    }

    hw_dirty = true;
    BuiltInModesDueIn(0);
    running  = true;
    worker   = std::thread(&EffectEngine::Run, this);
}

/*---------------------------------------------------------*\
| Helpers                                                   |
\*---------------------------------------------------------*/
QColor EffectEngine::Sample(const std::vector<QColor>& pal, float t) const
{
    if(pal.size() == 1)
    {
        return pal[0];
    }
    t = Fract(t) * (float)pal.size();
    int   i = (int)t % (int)pal.size();
    int   j = (i + 1) % (int)pal.size();
    float k = t - std::floor(t);
    const QColor& a = pal[i];
    const QColor& b = pal[j];
    return QColor::fromRgbF(a.redF()   + (b.redF()   - a.redF())   * k,
                            a.greenF() + (b.greenF() - a.greenF()) * k,
                            a.blueF()  + (b.blueF()  - a.blueF())  * k);
}

float EffectEngine::LoopSeconds(const QString& effect, int speed)
{
    float slow = 60.0f, fast = 2.0f;                        // wave: one pass over the case
    if(effect == "breathing")       { slow = 30.0f;  fast = 2.0f; }
    else if(effect == "stars")      { slow = 40.0f;  fast = 3.0f; }
    else if(effect == "spectrum")   { slow = 120.0f; fast = 5.0f; }
    return slow * std::pow(fast / slow, (float)std::clamp(speed, 0, 100) / 100.0f);
}

QColor EffectEngine::LedColor(const QColor& screen)
{
    const float top = std::max({ screen.redF(), screen.greenF(), screen.blueF() });
    if(top <= 0.0f)
    {
        return screen;
    }
    // Only the balance between the channels changes; the strongest one keeps its level
    auto led = [top](float v) { return top * std::pow(v / top, 2.2f); };
    return QColor::fromRgbF(led(screen.redF()), led(screen.greenF()), led(screen.blueF()));
}

static std::vector<QColor> LedPalette(std::vector<QColor> pal)
{
    for(QColor& c : pal)
    {
        c = EffectEngine::LedColor(c);
    }
    return pal;
}

/*---------------------------------------------------------*\
| Chaser: blocks of 3 LEDs per colour (red red red, green   |
| green green, white white white, red ...) marching along   |
| each header. The pattern repeats every few LEDs, so every |
| fan shows all its colours whatever its real LED count,    |
| on a hub or chained, with no setup. Pure colours only (no |
| blends), each block brightest at its leading LED          |
\*---------------------------------------------------------*/
static const int CHASE_BLOCK = 3;

// Starry night: how bright the background colour glows between twinkles
static const float STARS_GLOW = 0.3f;

QColor EffectEngine::ChaseColor(const std::vector<QColor>& pal, float pos, float* k)
{
    const int   n      = std::max(1, (int)pal.size());
    const float period = (float)(CHASE_BLOCK * n);
    float p = std::fmod(pos, period);
    if(p < 0.0f)
    {
        p += period;
    }
    const int   i = std::min(n - 1, (int)(p / (float)CHASE_BLOCK));
    const float w = (p - (float)(i * CHASE_BLOCK)) / (float)CHASE_BLOCK;   // 0..1 in the block, 1 = leading LED
    if(k)
    {
        *k = 0.5f + 0.5f * w;
    }
    return pal.empty() ? QColor(Qt::white) : pal[i];
}

static RGBColor Scale(const QColor& c, float k)
{
    k = std::clamp(k, 0.0f, 1.0f);
    unsigned int r = (unsigned int)std::lround(c.red()   * k);
    unsigned int g = (unsigned int)std::lround(c.green() * k);
    unsigned int b = (unsigned int)std::lround(c.blue()  * k);
    return ToRGBColor(r, g, b);
}

static int FindMode(RGBController* c, const QStringList& names)
{
    for(const QString& want : names)
    {
        for(unsigned int m = 0; m < c->GetModeCount(); m++)
        {
            if(QString::fromStdString(c->GetModeName(m)).compare(want, Qt::CaseInsensitive) == 0)
            {
                return (int)m;
            }
        }
    }
    return -1;
}

static unsigned int MapRange(unsigned int lo, unsigned int hi, int percent)
{
    double v = (double)lo + ((double)hi - (double)lo) * (double)percent / 100.0;
    return (unsigned int)std::lround(v);
}

static bool TakesColors(RGBController* c, int mode)
{
    unsigned int flags = c->GetModeFlags(mode);
    return (flags & MODE_FLAG_HAS_PER_LED_COLOR) || ((flags & MODE_FLAG_HAS_MODE_SPECIFIC_COLOR) && c->GetModeColorsMax(mode) > 0);
}

/*---------------------------------------------------------*\
| A palette that spans most of the colour wheel (Rainbow)   |
| is happy with a device's own colour-cycling modes; any    |
| other palette needs a mode that takes its colours         |
\*---------------------------------------------------------*/
static bool IsRainbow(const std::vector<QColor>& pal)
{
    if(pal.size() < 5)
    {
        return false;
    }
    bool sector[6] = { false };
    for(const QColor& c : pal)
    {
        if(c.hsvSaturationF() > 0.5f && c.hsvHueF() >= 0.0f)
        {
            sector[std::min(5, (int)(c.hsvHueF() * 6.0f))] = true;
        }
    }
    int covered = 0;
    for(bool s : sector)
    {
        covered += s ? 1 : 0;
    }
    return covered >= 5;
}

/*---------------------------------------------------------*\
| Built-in modes for devices that can't follow PC effects,  |
| and the one-time setup for devices that can               |
|                                                           |
| Two passes: devices that follow the PC effect (Direct)    |
| right away, devices on built-in modes once the settings   |
| have settled                                              |
\*---------------------------------------------------------*/
void EffectEngine::ApplyHardwareModes(bool direct_devices, bool builtin_devices)
{
    QString             fx;
    std::vector<QColor> pal;
    QVariantMap         ident;
    {
        std::lock_guard<std::mutex> lock(params_mutex);
        fx    = effect_name;
        pal   = palette;
        ident = identify_map;
    }
    if(identify_on)
    {
        if(direct_devices)
        {
            std::lock_guard<std::mutex> lock(devices_mutex);
            ApplyIdentify(ident);
        }
        return;
    }
    const bool  on     = lights_on;
    const bool  pc     = run_on_pc;
    const float bright = (float)brightness_value * (float)master_value / 10000.0f;
    const bool  rainbow = IsRainbow(pal);
    pal = LedPalette(pal);

    std::lock_guard<std::mutex> lock(devices_mutex);
    for(Device& d : devices)
    {
        RGBController* c = d.controller;

        if(pc && d.direct_mode >= 0)
        {
            if(!direct_devices)
            {
                continue;
            }
            /*---------------------------------------------*\
            | Always send the full mode switch once, even   |
            | if the device already reports Direct: some    |
            | drivers (ASRock Polychrome USB) only apply    |
            | their anti-flicker setup in UpdateMode        |
            \*---------------------------------------------*/
            if(!d.engaged || c->GetActiveMode() != d.direct_mode)
            {
                c->SetActiveMode(d.direct_mode);
                c->UpdateMode();
                mode_apply_count++;
                Diagnostics::Log(QString("Engine: %1 -> Direct (per-LED from this PC)").arg(QString::fromStdString(c->GetName())));
            }
            d.engaged     = true;
            d.last.clear();                         // first frame always goes out
            d.warned_mode = false;
            if(!on || fx == "static")
            {
                for(unsigned int l = 0; l < c->GetLEDCount(); l++)
                {
                    c->SetColor(l, Out(d, l, on && (l >= d.used.size() || d.used[l]) ? Scale(pal[0], bright) : ToRGBColor(0, 0, 0)));
                }
                c->UpdateLEDs();
            }
            int row = d.row;
            QMetaObject::invokeMethod(model, [this, row]() { model->SetFallbackMode(row, QString()); }, Qt::QueuedConnection);
            continue;
        }

        if(!builtin_devices)
        {
            continue;
        }

        /*-------------------------------------------------*\
        | Pick the closest built-in mode                    |
        \*-------------------------------------------------*/
        int mode = -1;
        if(!on)
        {
            mode = FindMode(c, { "Off" });
            if(mode < 0)
            {
                mode = FindMode(c, { "Static", "Direct" });
            }
        }
        else if(fx == "static")    mode = FindMode(c, { "Static", "Direct" });
        else if(fx == "breathing") mode = FindMode(c, { "Breathing", "Breath", "Pulse", "Pulsing", "Fade" });
        else if(fx == "wave")      mode = FindMode(c, { "Wave", "Rainbow Wave", "Color Wave", "Rainbow", "Spectrum Cycle" });
        else if(fx == "spectrum")  mode = FindMode(c, { "Spectrum Cycle", "Spectrum", "Color Cycle", "Rainbow", "Cycle" });
        else if(fx == "chase")     mode = FindMode(c, { "Chase", "Marquee", "Comet", "Running", "Scan", "Slide", "Rainbow (circuit)" });
        else if(fx == "stars")     mode = FindMode(c, { "Twinkle", "Starry Night", "Random", "Sparkle", "Flash" });
        if(mode < 0)
        {
            mode = FindMode(c, { "Static" });
        }

        /*-------------------------------------------------*\
        | Keep the palette: if the closest mode ignores     |
        | colours (Wave, Rainbow...), use a calm colour     |
        | mode instead, unless the palette is a rainbow     |
        \*-------------------------------------------------*/
        if(on && mode >= 0 && fx != "spectrum" && !rainbow && !TakesColors(c, mode))
        {
            int alt = -1;
            if(fx != "static")
            {
                alt = FindMode(c, { "Breathing", "Breath", "Pulse", "Pulsing", "Fade" });
                if(alt >= 0 && !TakesColors(c, alt))
                {
                    alt = -1;
                }
            }
            if(alt < 0)
            {
                alt = FindMode(c, { "Static", "Direct" });
                if(alt >= 0 && !TakesColors(c, alt))
                {
                    alt = -1;
                }
            }
            if(alt >= 0)
            {
                mode = alt;
            }
        }
        if(mode < 0)
        {
            continue;
        }

        unsigned int flags = c->GetModeFlags(mode);
        QColor       first = on ? pal[0] : QColor(0, 0, 0);

        if((flags & MODE_FLAG_HAS_MODE_SPECIFIC_COLOR) && c->GetModeColorsMax(mode) > 0)
        {
            unsigned int count = std::clamp((unsigned int)pal.size(), c->GetModeColorsMin(mode), c->GetModeColorsMax(mode));
            c->SetModeColorMode(mode, MODE_COLORS_MODE_SPECIFIC);
            c->SetModeColorsCount(mode, count);
            for(unsigned int i = 0; i < count; i++)
            {
                c->SetModeColor(mode, i, Scale(on ? pal[i % pal.size()] : first, 1.0f));
            }
        }
        else if(flags & MODE_FLAG_HAS_PER_LED_COLOR)
        {
            c->SetModeColorMode(mode, MODE_COLORS_PER_LED);
        }
        if(flags & MODE_FLAG_HAS_SPEED)
        {
            c->SetModeSpeed(mode, MapRange(c->GetModeSpeedMin(mode), c->GetModeSpeedMax(mode), speed_value));
        }
        if(flags & MODE_FLAG_HAS_BRIGHTNESS)
        {
            c->SetModeBrightness(mode, MapRange(c->GetModeBrightnessMin(mode), c->GetModeBrightnessMax(mode), (int)std::lround(bright * 100.0f)));
        }

        c->SetActiveMode(mode);
        c->UpdateMode();
        d.engaged = false;
        mode_apply_count++;
        Diagnostics::Log(QString("Engine: %1 -> built-in mode '%2'").arg(QString::fromStdString(c->GetName()), QString::fromStdString(c->GetModeName(mode))));

        if(flags & MODE_FLAG_HAS_PER_LED_COLOR)
        {
            /*---------------------------------------------*\
            | Spread the palette: zone z starts on colour z |
            | and LEDs alternate after that. Devices that   |
            | take one colour per zone (ASRock USB) show a  |
            | different palette colour on each header       |
            \*---------------------------------------------*/
            const float k = (flags & MODE_FLAG_HAS_BRIGHTNESS) ? 1.0f : bright;
            if(!on)
            {
                c->SetAllColors(ToRGBColor(0, 0, 0));
            }
            else
            {
                for(unsigned int z = 0; z < c->GetZoneCount(); z++)
                {
                    unsigned int start = c->GetZoneStartIndex(z);
                    unsigned int count = c->GetZoneLEDsCount(z);
                    for(unsigned int l = 0; l < count; l++)
                    {
                        c->SetColor(start + l, Out(d, start + l, Scale(pal[(z + l) % pal.size()], k)));
                    }
                }
            }
            c->UpdateLEDs();
        }

        int     row  = d.row;
        QString name = QString::fromStdString(c->GetModeName(mode));
        QMetaObject::invokeMethod(model, [this, row, name]() { model->SetFallbackMode(row, name); }, Qt::QueuedConnection);
    }
}

/*---------------------------------------------------------*\
| Frame loop                                                |
\*---------------------------------------------------------*/
void EffectEngine::Run()
{
    using clock = std::chrono::steady_clock;
    const auto start = clock::now();
    auto       last_stats = start;
    frame_count  = 0;
    stream_count = 0;

    while(running)
    {
        const auto frame_start = clock::now();

        if(hw_dirty.exchange(false))
        {
            ApplyHardwareModes(true, false);
        }
        if(builtin_pending && SteadyMs() >= builtin_due_ms && builtin_pending.exchange(false))
        {
            ApplyHardwareModes(false, true);
        }

        QString             fx;
        QString             dir;
        std::vector<QColor> pal;
        {
            std::lock_guard<std::mutex> lock(params_mutex);
            fx  = effect_name;
            dir = direction_name;
            pal = palette;
        }
        pal = LedPalette(pal);

        if(lights_on && run_on_pc && fx != "static")
        {
            const float t      = std::chrono::duration<float>(frame_start - start).count();
            const float sp     = SpeedFactor(speed_value);
            const float loops  = t / LoopSeconds(fx, speed_value);
            const float bright = (float)brightness_value * (float)master_value / 10000.0f;

            std::lock_guard<std::mutex> lock(devices_mutex);
            for(Device& d : devices)
            {
                if(d.direct_mode < 0 || !d.engaged)
                {
                    continue;
                }
                RGBController* c = d.controller;
                if(c->GetActiveMode() != d.direct_mode)
                {
                    /*-------------------------------------*\
                    | Something else (a profile, another    |
                    | app) changed the mode: never stream   |
                    | frames into a non-Direct mode, that   |
                    | makes hardware flash                  |
                    \*-------------------------------------*/
                    if(!d.warned_mode)
                    {
                        int m = c->GetActiveMode();
                        Diagnostics::Log(QString("Engine: %1 left Direct mode (now '%2'); PC effect paused for it")
                                             .arg(QString::fromStdString(c->GetName()),
                                                  (m >= 0 && m < (int)c->GetModeCount()) ? QString::fromStdString(c->GetModeName(m)) : QString::number(m)));
                        d.warned_mode = true;
                    }
                    continue;
                }
                const unsigned int n = (unsigned int)d.x.size();
                if(n != c->GetLEDCount())
                {
                    continue;
                }

                for(unsigned int l = 0; l < n; l++)
                {
                    if(l < d.used.size() && !d.used[l])
                    {
                        c->SetColor(l, ToRGBColor(0, 0, 0));
                        continue;
                    }
                    const float x  = d.x[l];
                    const float y  = d.y[l];
                    QColor col;
                    float  k = 1.0f;

                    if(fx == "breathing")
                    {
                        /*---------------------------------*\
                        | One palette colour per breath,    |
                        | changing while the LEDs are dark, |
                        | so colours never mix              |
                        \*---------------------------------*/
                        k   = 0.5f - 0.5f * std::cos(2.0f * PI * Fract(loops));
                        col = pal[(std::size_t)loops % pal.size()];
                    }
                    else if(fx == "wave")
                    {
                        float u = x;
                        if(dir == "left")       u = 1.0f - x;
                        else if(dir == "up")    u = 1.0f - y;
                        else if(dir == "down")  u = y;
                        else if(dir == "diag")  u = (x + y) * 0.5f;
                        else if(dir == "out")   u = std::hypot(x - 0.5f, y - 0.5f) * 1.4f;
                        col = Sample(pal, u - loops);
                    }
                    else if(fx == "spectrum")
                    {
                        col = QColor::fromHsvF(Fract(loops), 1.0f, 1.0f);
                    }
                    else if(fx == "chase")
                    {
                        const float led = l < d.idx.size() ? d.idx[l] : (float)l;
                        col = ChaseColor(pal, led - t * sp * 30.0f, &k);
                    }
                    else if(fx == "stars")
                    {
                        const float glow = STARS_GLOW;
                        const float v = Fract(d.seed[l] * 8.0f + loops);
                        const float twinkle = v < 0.15f ? std::sin(PI * v / 0.15f) : 0.0f;
                        const QColor base = pal[0];
                        const QColor star = pal.size() > 1 ? pal[1] : QColor(255, 248, 224);
                        col = QColor::fromRgbF(base.redF()   * glow + (star.redF()   - base.redF()   * glow) * twinkle,
                                               base.greenF() * glow + (star.greenF() - base.greenF() * glow) * twinkle,
                                               base.blueF()  * glow + (star.blueF()  - base.blueF()  * glow) * twinkle);
                    }
                    else
                    {
                        col = pal[0];
                    }

                    c->SetColor(l, Out(d, l, Scale(col, k * bright)));
                }

                /*-----------------------------------------*\
                | Only send frames that changed: slow       |
                | effects and still parts cost nothing      |
                \*-----------------------------------------*/
                bool same = d.last.size() == n;
                for(unsigned int l = 0; same && l < n; l++)
                {
                    same = c->GetColor(l) == d.last[l];
                }
                if(same)
                {
                    continue;
                }
                d.last.resize(n);
                for(unsigned int l = 0; l < n; l++)
                {
                    d.last[l] = c->GetColor(l);
                }
                c->UpdateLEDs();
                stream_count++;
            }
        }

        frame_count++;
        if(std::chrono::duration<float>(clock::now() - last_stats).count() >= 5.0f)
        {
            LogStats();
            last_stats = clock::now();
        }

        const int  fps    = std::max(5, fps_value.load());
        const auto period = std::chrono::microseconds(1000000 / fps);
        const auto next   = frame_start + period;
        while(running && clock::now() < next)
        {
            std::this_thread::sleep_for(std::chrono::milliseconds(2));
        }
    }
}

/*---------------------------------------------------------*\
| Every 5 s: what the engine did and what mode each device  |
| reports, so a hardware problem shows up in the log        |
\*---------------------------------------------------------*/
void EffectEngine::LogStats()
{
    QStringList parts;
    {
        std::lock_guard<std::mutex> lock(devices_mutex);
        for(const Device& d : devices)
        {
            int m = d.controller->GetActiveMode();
            QString mode = (m >= 0 && m < (int)d.controller->GetModeCount()) ? QString::fromStdString(d.controller->GetModeName(m)) : QString::number(m);
            parts.append(QString("%1=%2").arg(QString::fromStdString(d.controller->GetName()), mode));
        }
    }
    Diagnostics::Log(QString("Engine stats (5 s): %1 frames, %2 device updates, %3 mode switches so far, effect=%4, runs on %5. Modes: %6")
                         .arg(frame_count.exchange(0))
                         .arg(stream_count.exchange(0))
                         .arg(mode_apply_count.load())
                         .arg(effect())
                         .arg(run_on_pc ? "PC" : "devices")
                         .arg(parts.join(", ")));
}

/*---------------------------------------------------------*\
| Self-test: the rainbow rule decides whether a device's    |
| own colour-cycling modes may be used for a palette        |
\*---------------------------------------------------------*/
QStringList EffectEngine::SelfCheckPalettes()
{
    struct Case { const char* name; std::vector<QColor> pal; bool rainbow; };
    const Case cases[] =
    {
        { "Rainbow",   { QColor("#FF0000"), QColor("#FFFF00"), QColor("#00FF00"), QColor("#00FFFF"), QColor("#0000FF"), QColor("#FF00FF") }, true  },
        { "Christmas", { QColor("#FF0000"), QColor("#00C850"), QColor("#FFFFFF") },                                                       false },
        { "Easter",    { QColor("#FFB3D9"), QColor("#B3E5FF"), QColor("#FFF2A8"), QColor("#C8B3FF"), QColor("#B8F5C8") },                 false },
        { "Autumn",    { QColor("#FF8A1F"), QColor("#C2410C"), QColor("#FFD84D") },                                                       false },
    };
    QStringList errors;
    for(const Case& c : cases)
    {
        if(IsRainbow(c.pal) != c.rainbow)
        {
            errors.append(QString("palette %1: rainbow=%2, expected %3").arg(c.name).arg(IsRainbow(c.pal)).arg(c.rainbow));
        }
    }

    /*-----------------------------------------------------*\
    | Chaser: LEDs 0-8 read red x3, green x3, white x3 and  |
    | repeat; a short fan (any 3+ LEDs over time, any 8 at  |
    | once) shows every colour; one LED cycles through all  |
    | colours as the pattern moves; only pure palette       |
    | colours, never a blend                                |
    \*-----------------------------------------------------*/
    const std::vector<QColor> rgw = { QColor("#FF0000"), QColor("#00FF00"), QColor("#FFFFFF") };
    const char* want[] = { "#ff0000", "#ff0000", "#ff0000", "#00ff00", "#00ff00", "#00ff00", "#ffffff", "#ffffff", "#ffffff", "#ff0000" };
    for(int l = 0; l < 10; l++)
    {
        float k = 0.0f;
        QString got = ChaseColor(rgw, (float)l, &k).name();
        if(got != want[l] || k < 0.5f || k > 1.0f)
        {
            errors.append(QString("chaser: LED %1 got %2 at brightness %3, expected %4").arg(l).arg(got).arg(k).arg(want[l]));
        }
    }
    for(int fan = 3; fan <= 24; fan++)
    {
        QSet<QString> at_once, over_time;
        for(int l = 0; l < fan; l++)
        {
            at_once.insert(ChaseColor(rgw, (float)l - 1.7f, nullptr).name());
        }
        for(int s = 0; s < 90; s++)
        {
            over_time.insert(ChaseColor(rgw, (float)(fan - 1) - (float)s * 0.1f, nullptr).name());
        }
        if(over_time.size() != 3 || (fan >= 8 && at_once.size() != 3))
        {
            errors.append(QString("chaser: a %1-LED fan shows %2 colour(s) at once and %3 over time, expected 3").arg(fan).arg(at_once.size()).arg(over_time.size()));
        }
    }

    /*-----------------------------------------------------*\
    | Screen -> LED colours: white and pure colours stay,   |
    | orange loses most of its green                        |
    \*-----------------------------------------------------*/
    for(const char* same : { "#ffffff", "#ff0000", "#00ff00", "#0000ff", "#ffff00", "#ff00ff", "#00ffff", "#000000" })
    {
        if(LedColor(QColor(same)).name() != same)
        {
            errors.append(QString("LED colour: %1 became %2").arg(same, LedColor(QColor(same)).name()));
        }
    }
    const QColor orange = LedColor(QColor("#FF8000"));
    if(orange.red() != 255 || orange.green() < 45 || orange.green() > 65 || orange.blue() != 0)
    {
        errors.append(QString("LED colour: orange #FF8000 became %1, expected about #ff3800").arg(orange.name()));
    }
    return errors;
}

/*---------------------------------------------------------*\
| Case view positions                                       |
\*---------------------------------------------------------*/
void EffectEngine::setLayout(const QVariantMap& layout)
{
    std::lock_guard<std::mutex> lock(devices_mutex);
    layout_map = layout;
    for(Device& d : devices)
    {
        BuildPositions(d);
    }
}

void EffectEngine::BuildPositions(Device& d)
{
    RGBController* c   = d.controller;
    const QString  key = DeviceModel::Key(c);
    const unsigned int total = (unsigned int)d.x.size();
    d.chain.assign(total, 0.0f);
    d.idx.assign(total, 0.0f);
    d.used.assign(total, 1);
    d.swap.assign(total, 0);
    for(unsigned int z = 0; z < c->GetZoneCount(); z++)
    {
        unsigned int start = c->GetZoneStartIndex(z);
        unsigned int count = c->GetZoneLEDsCount(z);
        if(swap_map.value(key + "/" + QString::number(z)).toBool())
        {
            for(unsigned int i = 0; i < count && start + i < total; i++)
            {
                d.swap[start + i] = 1;
            }
        }

        /*-------------------------------------------------*\
        | Chain position 0..1 along the header, so effects  |
        | run over each header's own LEDs. A placed header  |
        | only has the LEDs its parts take: the rest of its |
        | slots (ASRock reports 80) aren't real, stay dark  |
        \*-------------------------------------------------*/
        QVariant     entry   = layout_map.value(key + "/" + QString::number(z));
        unsigned int covered = count;
        if(entry.isValid() && entry.toMap().contains("real"))
        {
            covered = std::min(count, entry.toMap().value("real").toUInt());
        }
        else if(entry.isValid() && entry.toMap().contains("segments"))
        {
            covered = 0;
            for(const QVariant& sv : entry.toMap().value("segments").toList())
            {
                QVariantMap s = sv.toMap();
                covered = std::max(covered, s.value("start", 0).toUInt() + s.value("count", 0).toUInt());
            }
            covered = std::min(covered, count);
        }
        for(unsigned int i = 0; i < count && start + i < total; i++)
        {
            d.used[start + i]  = i < covered ? 1 : 0;
            d.chain[start + i] = covered > 0 ? (float)i / (float)covered : 0.0f;
            d.idx[start + i]   = (float)i;
        }

        if(!entry.isValid())
        {
            continue;
        }
        QVariantMap  e     = entry.toMap();
        if(e.contains("segments"))
        {
            /*-------------------------------------------------*\
            | One header lighting several parts: its LEDs run   |
            | through them in chain order, a slice per part     |
            \*-------------------------------------------------*/
            for(const QVariant& sv : e.value("segments").toList())
            {
                QVariantMap  s     = sv.toMap();
                unsigned int first = s.value("start", 0).toUInt();
                unsigned int n     = s.value("count", 0).toUInt();
                if(first >= count)
                {
                    continue;
                }
                n = std::min(n, count - first);
                PlaceShape(d, s, start + first, n);
            }
        }
        else
        {
            PlaceShape(d, e, start, count);
        }
    }
}

void EffectEngine::PlaceShape(Device& d, const QVariantMap& e, unsigned int start, unsigned int count)
{
    QString shape = e.value("shape").toString();
    bool    ring  = shape == "ring";
    bool    fans  = shape == "fans";
    int     n     = std::max(1, e.value("n", 1).toInt());
    float   r     = e.value("r", 0.085).toFloat();
    float   x1    = e.value("x1").toFloat();
    float   y1    = e.value("y1").toFloat();
    float   x2    = e.value("x2").toFloat();
    float   y2    = e.value("y2").toFloat();
    for(unsigned int i = 0; i < count && start + i < d.x.size(); i++)
    {
        if(fans)
        {
            /*---------------------------------------------*\
            | A chain of n fans: the LEDs split evenly,     |
            | each share around its own fan                 |
            \*---------------------------------------------*/
            float f  = (float)i * (float)n / (float)std::max(1u, count);
            int   k  = std::min(n - 1, (int)f);
            float t  = n > 1 ? (float)k / (float)(n - 1) : 0.0f;
            float cx = x1 + (x2 - x1) * t;
            float cy = y1 + (y2 - y1) * t;
            float a  = 2.0f * PI * (f - (float)k) - PI / 2.0f;
            d.x[start + i] = cx + r * std::cos(a);
            d.y[start + i] = cy + r * CASE_ASPECT * std::sin(a);
        }
        else if(ring)
        {
            float a = 2.0f * PI * (float)i / (float)std::max(1u, count) - PI / 2.0f;
            d.x[start + i] = x1 + x2 * std::cos(a);
            d.y[start + i] = y1 + x2 * CASE_ASPECT * std::sin(a);
        }
        else
        {
            float t = count > 1 ? (float)i / (float)(count - 1) : 0.5f;
            d.x[start + i] = x1 + (x2 - x1) * t;
            d.y[start + i] = y1 + (y2 - y1) * t;
        }
    }
}

int EffectEngine::LayoutZoneCount()
{
    std::lock_guard<std::mutex> lock(devices_mutex);
    return layout_map.size();
}

int EffectEngine::LayoutShapeCount(const QString& shape)
{
    std::lock_guard<std::mutex> lock(devices_mutex);
    int n = 0;
    for(const QVariant& v : layout_map)
    {
        QVariantMap e = v.toMap();
        if(e.contains("segments"))
        {
            for(const QVariant& s : e.value("segments").toList())
            {
                if(s.toMap().value("shape").toString() == shape)
                {
                    n++;
                }
            }
        }
        else if(e.value("shape").toString() == shape)
        {
            n++;
        }
    }
    return n;
}

void EffectEngine::setColorOrder(const QVariantMap& swap_rg)
{
    {
        std::lock_guard<std::mutex> lock(devices_mutex);
        swap_map = swap_rg;
        for(Device& d : devices)
        {
            BuildPositions(d);
            d.last.clear();                             // resend, the bytes change
        }
    }
    Diagnostics::Log(QString("Colour order: red/green swapped on %1 header(s)").arg(swap_rg.size()));
    hw_dirty = true;
    BuiltInModesDueIn(0);
}

int EffectEngine::SwappedLedCount()
{
    std::lock_guard<std::mutex> lock(devices_mutex);
    int n = 0;
    for(const Device& d : devices)
    {
        for(unsigned char s : d.swap)
        {
            n += s ? 1 : 0;
        }
    }
    return n;
}

int EffectEngine::UnusedLedCount()
{
    std::lock_guard<std::mutex> lock(devices_mutex);
    int n = 0;
    for(const Device& d : devices)
    {
        for(unsigned char u : d.used)
        {
            n += u ? 0 : 1;
        }
    }
    return n;
}

int EffectEngine::DarkSlotErrors()
{
    std::lock_guard<std::mutex> lock(devices_mutex);
    int n = 0;
    for(const Device& d : devices)
    {
        for(unsigned int l = 0; l < d.used.size() && l < d.controller->GetLEDCount(); l++)
        {
            if(!d.used[l] && d.controller->GetColor(l) != ToRGBColor(0, 0, 0))
            {
                n++;
            }
        }
    }
    return n;
}

/*---------------------------------------------------------*\
| Self-test: what the hardware really gets. Per header with |
| 9+ real LEDs, the distinct colours (brightness taken out) |
| on its LEDs; the smallest count over all headers          |
\*---------------------------------------------------------*/
int EffectEngine::ChaseColourCount()
{
    std::lock_guard<std::mutex> lock(devices_mutex);
    int fewest = -1;
    for(const Device& d : devices)
    {
        RGBController* c = d.controller;
        for(unsigned int z = 0; z < c->GetZoneCount(); z++)
        {
            const unsigned int start = c->GetZoneStartIndex(z);
            const unsigned int count = c->GetZoneLEDsCount(z);
            QSet<unsigned int> seen;
            unsigned int real = 0;
            for(unsigned int i = 0; i < count && start + i < d.used.size(); i++)
            {
                if(!d.used[start + i])
                {
                    continue;
                }
                real++;
                RGBColor col = c->GetColor(start + i);
                int r = RGBGetRValue(col), g = RGBGetGValue(col), b = RGBGetBValue(col);
                int m = std::max({ r, g, b });
                if(m == 0)
                {
                    continue;
                }
                seen.insert(((r * 4 / (m + 1)) << 4) | ((g * 4 / (m + 1)) << 2) | (b * 4 / (m + 1)));
            }
            if(real >= 9 && (fewest < 0 || (int)seen.size() < fewest))
            {
                fewest = (int)seen.size();
            }
        }
    }
    return fewest;
}

/*---------------------------------------------------------*\
| Self-test: every lit LED must show one of the palette's   |
| LED colours, unmixed; with all_at_once every header with  |
| 3 LEDs or more per colour must show all of them           |
\*---------------------------------------------------------*/
QString EffectEngine::PaletteReport(bool all_at_once)
{
    std::vector<QColor> pal;
    {
        std::lock_guard<std::mutex> lock(params_mutex);
        pal = LedPalette(palette);
    }
    std::lock_guard<std::mutex> lock(devices_mutex);
    int checked = 0;
    for(const Device& d : devices)
    {
        RGBController* c = d.controller;
        if(d.direct_mode < 0 || !d.engaged)
        {
            continue;
        }
        for(unsigned int z = 0; z < c->GetZoneCount(); z++)
        {
            const unsigned int start = c->GetZoneStartIndex(z);
            QSet<int>    seen;
            unsigned int real = 0;
            for(unsigned int i = start; i < start + c->GetZoneLEDsCount(z) && i < d.used.size(); i++)
            {
                if(!d.used[i])
                {
                    continue;
                }
                real++;
                const RGBColor col = Out(d, i, c->GetColor(i));     // undo a red/green swap
                const float r = RGBGetRValue(col), g = RGBGetGValue(col), b = RGBGetBValue(col);
                const float m = std::max({ r, g, b });
                if(m < 40.0f)
                {
                    continue;                                       // too dark to judge
                }
                int   best = -1;
                float dist = 0.06f;
                for(std::size_t p = 0; p < pal.size(); p++)
                {
                    const float pm = std::max({ pal[p].redF(), pal[p].greenF(), pal[p].blueF() });
                    const float e  = std::max({ std::fabs(r / m - pal[p].redF() / pm), std::fabs(g / m - pal[p].greenF() / pm), std::fabs(b / m - pal[p].blueF() / pm) });
                    if(e < dist)
                    {
                        dist = e;
                        best = (int)p;
                    }
                }
                if(best < 0)
                {
                    return QString("%1 LED %2 shows %3,%4,%5, not a theme colour").arg(QString::fromStdString(c->GetName())).arg(i).arg(r).arg(g).arg(b);
                }
                seen.insert(best);
                checked++;
            }
            if(all_at_once && real >= 3 * pal.size() && seen.size() != (int)pal.size())
            {
                return QString("%1 zone %2 (%3 LEDs) shows %4 of %5 colours").arg(QString::fromStdString(c->GetName())).arg(z).arg(real).arg(seen.size()).arg(pal.size());
            }
        }
    }
    return checked > 0 || !all_at_once ? QString() : QString("no lit LEDs to check");
}

int EffectEngine::LayoutSegmentCount()
{
    std::lock_guard<std::mutex> lock(devices_mutex);
    int n = 0;
    for(const QVariant& v : layout_map)
    {
        QVariantMap e = v.toMap();
        n += e.contains("segments") ? e.value("segments").toList().size() : 1;
    }
    return n;
}

/*---------------------------------------------------------*\
| Identify mode                                             |
\*---------------------------------------------------------*/
void EffectEngine::setIdentify(bool on, const QVariantMap& colors)
{
    {
        std::lock_guard<std::mutex> lock(params_mutex);
        identify_map = colors;
    }
    bool was = identify_on.exchange(on);
    if(was != on)
    {
        Diagnostics::Log(QString("Identify mode %1 (%2 zones)").arg(on ? "on" : "off").arg(colors.size()));
    }
    if(on && held)
    {
        held = false;                                   // the Devices tab needs the lights
        Resume();
    }
    hw_dirty = true;
    BuiltInModesDueIn(0);
}

void EffectEngine::ApplyIdentify(const QVariantMap& colors)
{
    for(Device& d : devices)
    {
        RGBController* c   = d.controller;
        const QString  key = DeviceModel::Key(c);
        /*-------------------------------------------------*\
        | Each zone: "#rrggbb", or { color, end, marker }:  |
        | LEDs from "end" on stay dark and, with marker,    |
        | LED end-1 is white (red on a white header), so    |
        | the user sees where the header's real LEDs end    |
        \*-------------------------------------------------*/
        auto zone_entry = [&](unsigned int z) { return colors.value(key + "/" + QString::number(z)); };
        auto zone_color = [&](unsigned int z)
        {
            QVariant v = zone_entry(z);
            QColor   q(v.typeId() == QMetaType::QVariantMap ? v.toMap().value("color").toString() : v.toString());
            return q.isValid() ? q : QColor(255, 255, 255);
        };
        auto zone_end = [&](unsigned int z) -> unsigned int
        {
            QVariant v = zone_entry(z);
            return v.typeId() == QMetaType::QVariantMap ? v.toMap().value("end", 0).toUInt() : 0u;
        };
        auto zone_marker = [&](unsigned int z) -> bool
        {
            QVariant v = zone_entry(z);
            return v.typeId() == QMetaType::QVariantMap && v.toMap().value("marker", false).toBool();
        };

        /*-------------------------------------------------*\
        | Direct, sent once (no stream): the same colour    |
        | path as the PC effects, so the colours shown here |
        | are the ones effects use. (ASRock Static took a   |
        | different path, where the board's own red/green   |
        | swap could apply twice.) Then Static per-LED,     |
        | then one-colour Static                            |
        \*-------------------------------------------------*/
        int  mode    = d.direct_mode;
        bool per_led = mode >= 0;
        if(!per_led)
        {
            mode    = FindMode(c, { "Static" });
            per_led = mode >= 0 && (c->GetModeFlags(mode) & MODE_FLAG_HAS_PER_LED_COLOR);
        }
        if(mode < 0)
        {
            continue;
        }

        unsigned int flags = c->GetModeFlags(mode);
        if(per_led && (flags & MODE_FLAG_HAS_PER_LED_COLOR))
        {
            c->SetModeColorMode(mode, MODE_COLORS_PER_LED);
        }
        else if((flags & MODE_FLAG_HAS_MODE_SPECIFIC_COLOR) && c->GetModeColorsMax(mode) > 0)
        {
            unsigned int count = std::max(1u, c->GetModeColorsMin(mode));
            c->SetModeColorMode(mode, MODE_COLORS_MODE_SPECIFIC);
            c->SetModeColorsCount(mode, count);
            for(unsigned int i = 0; i < count; i++)
            {
                c->SetModeColor(mode, i, Scale(zone_color(0), 1.0f));
            }
        }
        if(flags & MODE_FLAG_HAS_BRIGHTNESS)
        {
            c->SetModeBrightness(mode, c->GetModeBrightnessMax(mode));
        }

        c->SetActiveMode(mode);
        c->UpdateMode();
        d.engaged     = false;                          // re-engage Direct properly afterwards
        mode_apply_count++;

        if(per_led)
        {
            for(unsigned int z = 0; z < c->GetZoneCount(); z++)
            {
                unsigned int start = c->GetZoneStartIndex(z);
                unsigned int count = c->GetZoneLEDsCount(z);
                RGBColor     color  = Scale(zone_color(z), 1.0f);
                unsigned int end    = zone_end(z);
                RGBColor     marker = color == ToRGBColor(255, 255, 255) ? ToRGBColor(255, 0, 0) : ToRGBColor(255, 255, 255);
                for(unsigned int l = 0; l < count; l++)
                {
                    RGBColor out = color;
                    if(end > 0 && l >= end)
                    {
                        out = ToRGBColor(0, 0, 0);
                    }
                    else if(end > 0 && l == end - 1 && zone_marker(z))
                    {
                        out = marker;
                    }
                    c->SetColor(start + l, Out(d, start + l, out));
                }
            }
            c->UpdateLEDs();
        }
        Diagnostics::Log(QString("Identify: %1 -> '%2', %3 zone colour(s)")
                             .arg(QString::fromStdString(c->GetName()), QString::fromStdString(c->GetModeName(mode)))
                             .arg(per_led ? c->GetZoneCount() : 1));

        int     row  = d.row;
        QString name = QString::fromStdString(c->GetModeName(mode));
        QMetaObject::invokeMethod(model, [this, row, name]() { model->SetFallbackMode(row, name); }, Qt::QueuedConnection);
    }
}
