# LED Slate marketing images for the README, built from the self-test screenshots.
# Same look as the other apps: navy gradient, orange accent, icon, big title, coloured pills.
# Usage: make-marketing.ps1 -Shots <self-test screenshot folder> [-Out docs\images]
param([Parameter(Mandatory)] [string] $Shots, [string] $Out)
$ErrorActionPreference = 'Stop'
$root = Resolve-Path (Join-Path $PSScriptRoot '..\..')
if (-not $Out) { $Out = Join-Path $root 'docs\images' }
New-Item -ItemType Directory -Force -Path $Out | Out-Null
$icon = Join-Path $root 'ledslate\branding\ledslate-icon-1024.png'

function Shot([string] $pattern) {
    $f = Get-ChildItem $Shots -Filter $pattern | Sort-Object Name | Select-Object -First 1
    if (-not $f) { throw "no screenshot matching $pattern in $Shots" }
    return $f.FullName
}

Add-Type -AssemblyName System.Drawing
Add-Type -ReferencedAssemblies System.Drawing -TypeDefinition @"
using System;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Imaging;
using System.Drawing.Text;

public static class Art
{
    public static readonly Color Top    = ColorTranslator.FromHtml("#162c48");
    public static readonly Color Bottom = ColorTranslator.FromHtml("#091321");
    public static readonly Color Accent = ColorTranslator.FromHtml("#FF8A1F");
    public static readonly Color Text   = ColorTranslator.FromHtml("#F1EFE8");
    public static readonly Color Muted  = ColorTranslator.FromHtml("#9DB4CF");

    public static Bitmap Canvas(int w, int h, out Graphics g)
    {
        var b = new Bitmap(w, h, PixelFormat.Format32bppArgb);
        g = Graphics.FromImage(b);
        g.SmoothingMode = SmoothingMode.AntiAlias;
        g.InterpolationMode = InterpolationMode.HighQualityBicubic;
        g.PixelOffsetMode = PixelOffsetMode.HighQuality;
        g.TextRenderingHint = TextRenderingHint.AntiAliasGridFit;
        using (var br = new LinearGradientBrush(new Rectangle(0, 0, w, h), Top, Bottom, 90f))
            g.FillRectangle(br, 0, 0, w, h);
        // soft orange glow in a corner, like light from the case
        using (var path = new GraphicsPath())
        {
            path.AddEllipse(w - h * 0.9f, -h * 0.5f, h * 1.6f, h * 1.3f);
            using (var pg = new PathGradientBrush(path))
            {
                pg.CenterColor = Color.FromArgb(46, Accent);
                pg.SurroundColors = new[] { Color.FromArgb(0, Accent) };
                g.FillPath(pg, path);
            }
        }
        return b;
    }

    public static GraphicsPath Round(RectangleF r, float rad)
    {
        var p = new GraphicsPath();
        float d = rad * 2;
        p.AddArc(r.X, r.Y, d, d, 180, 90);
        p.AddArc(r.Right - d, r.Y, d, d, 270, 90);
        p.AddArc(r.Right - d, r.Bottom - d, d, d, 0, 90);
        p.AddArc(r.X, r.Bottom - d, d, d, 90, 90);
        p.CloseFigure();
        return p;
    }

    // A screenshot as an app window: rounded corners, thin border and a soft shadow
    public static void Window(Graphics g, string file, RectangleF dst, RectangleF? crop = null)
    {
        using (var img = Image.FromFile(file))
        {
            RectangleF src = crop ?? new RectangleF(0, 0, img.Width, img.Height);
            float rad = 14;
            for (int i = 12; i >= 1; i--)
            {
                var sr = new RectangleF(dst.X - i + 6, dst.Y - i + 14, dst.Width + i * 2, dst.Height + i * 2);
                using (var sp = Round(sr, rad + i))
                using (var sb = new SolidBrush(Color.FromArgb(9, 0, 0, 0)))
                    g.FillPath(sb, sp);
            }
            using (var clip = Round(dst, rad))
            {
                var state = g.Save();
                g.SetClip(clip);
                g.DrawImage(img, dst, src, GraphicsUnit.Pixel);
                g.Restore(state);
                using (var pen = new Pen(Color.FromArgb(90, 255, 255, 255), 1.5f))
                    g.DrawPath(pen, clip);
            }
        }
    }

    public static void Icon(Graphics g, string file, float x, float y, float size)
    {
        using (var img = Image.FromFile(file))
            g.DrawImage(img, x, y, size, size);
    }

    public static float Say(Graphics g, string text, float x, float y, float size, Color c, bool bold, float width = 2000)
    {
        using (var f = new Font(bold ? "Segoe UI Semibold" : "Segoe UI", size, GraphicsUnit.Pixel))
        using (var b = new SolidBrush(c))
        {
            var fmt = new StringFormat();
            var sz = g.MeasureString(text, f, (int)width, fmt);
            g.DrawString(text, f, b, new RectangleF(x, y, width, sz.Height + 4), fmt);
            return sz.Height;
        }
    }

    // A rounded pill with a coloured dot; returns its width
    public static float Pill(Graphics g, string text, float x, float y, Color c)
    {
        using (var f = new Font("Segoe UI Semibold", 19, GraphicsUnit.Pixel))
        {
            var sz = g.MeasureString(text, f);
            var r = new RectangleF(x, y, sz.Width + 46, 40);
            using (var p = Round(r, 20))
            using (var fill = new SolidBrush(Color.FromArgb(48, c)))
            using (var pen = new Pen(Color.FromArgb(200, c), 1.5f))
            {
                g.FillPath(fill, p);
                g.DrawPath(pen, p);
            }
            using (var dot = new SolidBrush(c)) g.FillEllipse(dot, x + 16, y + 14, 12, 12);
            using (var tb = new SolidBrush(Text)) g.DrawString(text, f, tb, x + 34, y + 8);
            return r.Width;
        }
    }

    public static void Dots(Graphics g, string[] colors, float x, float y, float d)
    {
        for (int i = 0; i < colors.Length; i++)
            using (var b = new SolidBrush(ColorTranslator.FromHtml(colors[i])))
            {
                g.FillEllipse(b, x + i * (d + 5), y, d, d);
                using (var pen = new Pen(Color.FromArgb(120, 0, 0, 0), 1)) g.DrawEllipse(pen, x + i * (d + 5), y, d, d);
            }
    }

    public static void Save(Bitmap b, Graphics g, string file)
    {
        g.Dispose();
        b.Save(file, ImageFormat.Png);
        b.Dispose();
    }
}
"@

$C = { param($h) [System.Drawing.ColorTranslator]::FromHtml($h) }
$lighting = Shot '*lighting-case_dark_orange*.png'
$strips   = Shot '*lighting-strips_dark_forest*.png'
$themes   = Shot '*themes_dark_orange*.png'
$devices  = Shot '*devices_dark_orange*.png'

# ------------------------------------------------------------------ 1. hero
$g = $null
$b = [Art]::Canvas(1600, 800, [ref]$g)
[Art]::Icon($g, $icon, 90, 120, 150)
[Art]::Say($g, 'LED Slate', 84, 290, 88, [Art]::Text, $true) | Out-Null
[Art]::Say($g, "Your PC's lighting, dressed for`nevery season. Automatically.", 90, 410, 36, [Art]::Accent, $true, 640) | Out-Null
[Art]::Say($g, 'RGB lighting for Windows  ·  free and open source', 92, 520, 22, [Art]::Muted, $false) | Out-Null
$x = 90; $y = 590
foreach ($p in @(@('13 themes', '#FF8A1F'), @('Calendar sync', '#4DABF7'), @('Case view', '#2E9E5B'))) {
    $x += [Art]::Pill($g, $p[0], $x, $y, (& $C $p[1])) + 12
}
$x = 90; $y = 642
foreach ($p in @(@('Per-LED effects', '#BD93F9'), @('Runs in the tray', '#19D3C5'))) {
    $x += [Art]::Pill($g, $p[0], $x, $y, (& $C $p[1])) + 12
}
[Art]::Window($g, $themes, (New-Object System.Drawing.RectangleF 1020, 70, 520, 323))
[Art]::Window($g, $lighting, (New-Object System.Drawing.RectangleF 780, 250, 760, 472))
[Art]::Save($b, $g, (Join-Path $Out 'hero.png'))

# ------------------------------------------------------------------ 2. themes
$g = $null
$b = [Art]::Canvas(1600, 900, [ref]$g)
[Art]::Say($g, '13 prebuilt themes', 80, 70, 64, [Art]::Text, $true) | Out-Null
[Art]::Say($g, 'Four seasons and nine US holidays, each with its own colours, effect and speed. One click and your whole PC changes.', 84, 160, 26, [Art]::Muted, $false, 1440) | Out-Null
[Art]::Window($g, $themes, (New-Object System.Drawing.RectangleF 80, 250, 980, 609))
$list = @(
    @('Christmas',        'Red, green and white running lights', @('#FF0000', '#00C850', '#FFFFFF')),
    @('Halloween',        'Pumpkin, potion and slime',           @('#FF6A00', '#8A2BE2', '#39FF14')),
    @('Independence Day', 'Red, white and blue fireworks',       @('#FF2A2A', '#FFFFFF', '#1F3BFF')),
    @("New Year's",       'Gold with champagne sparkles',        @('#C9A227', '#FFFFFF')),
    @("Valentine's Day",  'Slow red and pink heartbeat',         @('#FF1F5A', '#FF7AA8')),
    @('Winter',           'Snow twinkling on deep blue',         @('#1E5BFF', '#FFFFFF'))
)
# each theme: name, then its colours beside a short description, as one block
$y = 258
foreach ($t in $list) {
    [Art]::Say($g, $t[0], 1110, $y, 26, [Art]::Text, $true) | Out-Null
    [Art]::Dots($g, $t[2], 1112, $y + 42, 16)
    [Art]::Say($g, $t[1], 1112 + $t[2].Count * 21 + 8, $y + 35, 19, [Art]::Muted, $false, 400) | Out-Null
    $y += 100
}
[Art]::Save($b, $g, (Join-Path $Out 'themes.png'))

# ------------------------------------------------------------------ 3. calendar
$g = $null
$b = [Art]::Canvas(1600, 900, [ref]$g)
[Art]::Say($g, 'Follows the calendar', 80, 70, 64, [Art]::Text, $true) | Out-Null
[Art]::Say($g, "Turn on Follow the calendar once. LED Slate picks the holiday when one is on, otherwise the season, at start-up and the moment the date changes. Easter, Thanksgiving and the holiday weekends are worked out for every year.", 84, 160, 26, [Art]::Muted, $false, 1430) | Out-Null
# the year as a strip: seasons as colour bands, holidays as flags
$x0 = 110.0; $x1 = 1490.0; $yb = 470.0; $hb = 70.0
$dayX = { param($doy) $x0 + ($x1 - $x0) * ($doy - 1) / 365.0 }
$seasons = @(
    @(1, 79, @('#1E5BFF', '#FFFFFF'), 'Winter'), @(79, 172, @('#7ED957', '#FF9EC7', '#FFE066', '#B39DFF'), 'Spring'),
    @(172, 265, @('#FF8A1F', '#FFD84D', '#19D3C5', '#FF5E7E'), 'Summer'), @(265, 355, @('#FF6A00', '#C2410C', '#FFB000', '#E25822'), 'Fall'),
    @(355, 366, @('#1E5BFF', '#FFFFFF'), '')
)
foreach ($s in $seasons) {
    $sx = & $dayX $s[0]; $ex = & $dayX $s[1]
    $cols = $s[2]
    $w = ($ex - $sx) / $cols.Count
    for ($i = 0; $i -lt $cols.Count; $i++) {
        $br = New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::FromArgb(205, (& $C $cols[$i])))
        $g.FillRectangle($br, [float]($sx + $i * $w), [float]$yb, [float]($w + 1), [float]$hb)
        $br.Dispose()
    }
    if ($s[3]) { [Art]::Say($g, $s[3], $sx + 12, $yb + $hb + 14, 24, [Art]::Text, $true) | Out-Null }
}
$months = 'Jan','Feb','Mar','Apr','May','Jun','Jul','Aug','Sep','Oct','Nov','Dec'
$starts = 1, 32, 60, 91, 121, 152, 182, 213, 244, 274, 305, 335
$pen = New-Object System.Drawing.Pen ([System.Drawing.Color]::FromArgb(110, 255, 255, 255)), 1
for ($m = 0; $m -lt 12; $m++) {
    $mx = & $dayX $starts[$m]
    $g.DrawLine($pen, [float]$mx, [float]($yb + $hb), [float]$mx, [float]($yb + $hb + 8))
    [Art]::Say($g, $months[$m], $mx + 4, $yb + $hb + 52, 18, [Art]::Muted, $false) | Out-Null
}
# holidays (2026 dates): name, day of year, colours, label row (0 = high, 1 = low)
$hol = @(
    @("New Year's", 1, @('#C9A227', '#FFFFFF'), 2), @("Valentine's", 45, @('#FF1F5A', '#FF7AA8'), 0),
    @("St. Patrick's", 76, @('#00A651', '#7CFC00', '#FFD700'), 2), @('Easter', 95, @('#FFB3D9', '#B3E5FF', '#FFF2A8'), 0),
    @('Memorial Day', 145, @('#FF2A2A', '#FFFFFF', '#1F3BFF'), 1), @('July 4th', 185, @('#FF2A2A', '#FFFFFF', '#1F3BFF'), 0),
    @('Labor Day', 250, @('#FF2A2A', '#FFFFFF', '#1F3BFF'), 1), @('Halloween', 304, @('#FF6A00', '#8A2BE2', '#39FF14'), 0),
    @('Veterans', 315, @('#FF2A2A', '#FFFFFF', '#1F3BFF'), 1), @('Thanksgiving', 330, @('#E25822', '#FFC04D', '#B5651D'), 0),
    @('Christmas', 345, @('#FF0000', '#00C850', '#FFFFFF'), 2)
)
$flag = New-Object System.Drawing.Pen ([System.Drawing.Color]::FromArgb(200, 255, 255, 255)), 2
foreach ($h in $hol) {
    $hx = & $dayX $h[1]
    $top = 285 + 62 * $h[3]
    $g.DrawLine($flag, [float]$hx, [float]($top + 52), [float]$hx, [float]($yb + $hb))
    $g.FillEllipse([System.Drawing.Brushes]::White, [float]($hx - 5), [float]($yb - 5), 10, 10)
    $lx = [Math]::Min([Math]::Max($hx - 40, 90), 1400)
    [Art]::Say($g, $h[0], $lx, $top, 19, [Art]::Text, $true) | Out-Null
    [Art]::Dots($g, $h[2], $lx, $top + 28, 16)
}
[Art]::Say($g, 'Holidays win over seasons while they are on. Pick any theme by hand and it stays until the next change.', 110, 700, 24, [Art]::Accent, $true, 1400) | Out-Null
[Art]::Save($b, $g, (Join-Path $Out 'calendar.png'))

# ------------------------------------------------------------------ 4. case view
$g = $null
$b = [Art]::Canvas(1600, 900, [ref]$g)
[Art]::Say($g, 'Your PC, drawn live', 80, 70, 64, [Art]::Text, $true) | Out-Null
[Art]::Say($g, 'Drop fans, strips, the pump and the GPU on a case outline, then drag each glowing header onto what it lights. Effects follow your real layout, fan by fan.', 84, 160, 26, [Art]::Muted, $false, 1440) | Out-Null
[Art]::Window($g, $devices, (New-Object System.Drawing.RectangleF 160, 262, 1280, 630), (New-Object System.Drawing.RectangleF 0, 0, 1320, 650))
[Art]::Save($b, $g, (Join-Path $Out 'case-setup.png'))

# ------------------------------------------------------------------ 5. effects
$g = $null
$b = [Art]::Canvas(1600, 900, [ref]$g)
[Art]::Say($g, 'Effects on every LED', 80, 70, 64, [Art]::Text, $true) | Out-Null
[Art]::Say($g, 'Static, breathing, wave, spectrum, chaser and starry night, run per LED from your PC or handed to each device''s own modes. Five app colour themes, dark and light.', 84, 160, 26, [Art]::Muted, $false, 1440) | Out-Null
[Art]::Window($g, $strips, (New-Object System.Drawing.RectangleF 160, 262, 1280, 630), (New-Object System.Drawing.RectangleF 0, 0, 1320, 650))
[Art]::Save($b, $g, (Join-Path $Out 'effects.png'))

Get-ChildItem $Out -Filter *.png | ForEach-Object { "{0}  {1:N0} KB" -f $_.Name, ($_.Length / 1KB) }
