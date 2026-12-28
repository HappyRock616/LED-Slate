// Lighting themes for the seasons and major US holidays, and the calendar that picks one.
// Holidays win over seasons while they are on. Dates are local time.
pragma Singleton
import QtQuick
import LedSlate

QtObject {
    id: lt

    // Goes up when the themes below change, so the calendar's theme is applied again after an update
    readonly property int revision: 2

    // Moving themes use the chaser: pure colours in blocks of 3 LEDs that march along every header,
    // so each fan shows the whole palette. ("wave" stretches one blend over the whole case: a fan only
    // sees a sliver of it, as one mixed colour.) Speed 40 = 2 LEDs a second.
    readonly property var seasons: [
        { id: "winter", name: "Winter", when: "Dec 21 – Mar 19", effect: "chase",     speed: 38, brightness: 90, direction: "right",
          colors: ["#1E5BFF", "#6FD3FF", "#FFFFFF"], note: "Deep blue, ice and snow drifting by" },
        { id: "spring", name: "Spring", when: "Mar 20 – Jun 20", effect: "chase",     speed: 40, brightness: 90, direction: "right",
          colors: ["#6FDB3F", "#FF85B8", "#FFE04A", "#9F7DFF"], note: "Fresh greens and blossom pastels" },
        { id: "summer", name: "Summer", when: "Jun 21 – Sep 21", effect: "chase",     speed: 42, brightness: 95, direction: "right",
          colors: ["#FF8A1F", "#FFD84D", "#19D3C5", "#FF5E7E"], note: "Sun, sand and sea" },
        { id: "fall",   name: "Fall",   when: "Sep 22 – Dec 20", effect: "chase",     speed: 38, brightness: 90, direction: "right",
          colors: ["#FF8000", "#D42A00", "#FFC800"], note: "Falling leaves in orange, rust and gold" }
    ]

    readonly property var holidays: [
        { id: "newyear",      name: "New Year's",        when: "Dec 30 – Jan 2",          effect: "stars",     speed: 65, brightness: 100, direction: "right",
          colors: ["#FFC21A", "#FFFFFF"], note: "Gold with champagne sparkles" },
        { id: "valentines",   name: "Valentine's Day",   when: "Feb 10 – 14",             effect: "breathing", speed: 60, brightness: 90,  direction: "right",
          colors: ["#FF1030", "#FF7AA8"], note: "Slow red and pink heartbeat" },
        { id: "stpatricks",   name: "St. Patrick's Day", when: "Mar 14 – 17",             effect: "chase",     speed: 40, brightness: 90,  direction: "right",
          colors: ["#00B84A", "#A6FF1A", "#FFC400"], note: "Shamrock greens with a little gold" },
        { id: "easter",       name: "Easter",            when: "Easter week",             effect: "chase",     speed: 38, brightness: 85,  direction: "right",
          colors: ["#FF8CC6", "#7CCBFF", "#FFE873", "#A98BFF", "#86F0A0"], note: "Painted-egg pastels" },
        { id: "patriotic",    name: "Memorial, Labor & Veterans Day", when: "Holiday weekends", effect: "chase", speed: 36, brightness: 90, direction: "right",
          colors: ["#FF0000", "#FFFFFF", "#1F3BFF"], note: "Calm red, white and blue" },
        { id: "independence", name: "Independence Day",  when: "Jul 1 – 4",               effect: "chase",     speed: 50, brightness: 100, direction: "right",
          colors: ["#FF0000", "#FFFFFF", "#1F3BFF"], note: "Red, white and blue on the march" },
        { id: "halloween",    name: "Halloween",         when: "Oct 24 – 31",             effect: "chase",     speed: 42, brightness: 95,  direction: "right",
          colors: ["#FF7A00", "#8A2BE2", "#39FF14"], note: "Pumpkin, potion and slime" },
        { id: "thanksgiving", name: "Thanksgiving",      when: "Thanksgiving week",       effect: "breathing", speed: 45, brightness: 85,  direction: "right",
          colors: ["#E8501E", "#FFC04D", "#D98A1E"], note: "Warm harvest glow" },
        { id: "christmas",    name: "Christmas",         when: "Dec 1 – 26",              effect: "chase",     speed: 40, brightness: 95,  direction: "right",
          colors: ["#FF0000", "#00C850", "#FFFFFF"], note: "Red, green and white running lights" }
    ]

    function byId(id) {
        var all = seasons.concat(holidays);
        for (var i = 0; i < all.length; i++)
            if (all[i].id === id) return all[i];
        return null;
    }

    // ---------------------------------------------------------------- calendar helpers
    function day(y, m, d) { return new Date(y, m - 1, d); }
    function sameOrAfter(a, b) { return a.getTime() >= b.getTime(); }
    function inRange(date, from, to) { return sameOrAfter(date, from) && sameOrAfter(to, date); }
    function addDays(date, n) { var r = new Date(date.getTime()); r.setDate(r.getDate() + n); return r; }

    // nth weekday of a month (weekday 0 = Sunday); n = -1 means the last one
    function nthWeekday(y, m, weekday, n) {
        if (n > 0) {
            var first = day(y, m, 1);
            var offset = (weekday - first.getDay() + 7) % 7;
            return day(y, m, 1 + offset + (n - 1) * 7);
        }
        var last = new Date(y, m, 0);                       // last day of month m
        var back = (last.getDay() - weekday + 7) % 7;
        return day(y, m, last.getDate() - back);
    }

    // Easter Sunday (Anonymous Gregorian algorithm)
    function easter(y) {
        var a = y % 19, b = Math.floor(y / 100), c = y % 100, d = Math.floor(b / 4), e = b % 4;
        var f = Math.floor((b + 8) / 25), g = Math.floor((b - f + 1) / 3);
        var h = (19 * a + b - d - g + 15) % 30, i = Math.floor(c / 4), k = c % 4;
        var l = (32 + 2 * e + 2 * i - h - k) % 7, m = Math.floor((a + 11 * h + 22 * l) / 451);
        var month = Math.floor((h + l - 7 * m + 114) / 31), dd = ((h + l - 7 * m + 114) % 31) + 1;
        return day(y, month, dd);
    }

    // The holiday on this date, or "" if none
    function holidayFor(date) {
        var t = day(date.getFullYear(), date.getMonth() + 1, date.getDate());
        var y = t.getFullYear();
        if (inRange(t, day(y, 12, 30), day(y, 12, 31)) || inRange(t, day(y, 1, 1), day(y, 1, 2))) return "newyear";
        if (inRange(t, day(y, 2, 10), day(y, 2, 14))) return "valentines";
        if (inRange(t, day(y, 3, 14), day(y, 3, 17))) return "stpatricks";
        var es = easter(y);
        if (inRange(t, addDays(es, -6), es)) return "easter";
        var memorial = nthWeekday(y, 5, 1, -1);
        if (inRange(t, addDays(memorial, -2), memorial)) return "patriotic";
        if (inRange(t, day(y, 7, 1), day(y, 7, 4))) return "independence";
        var labor = nthWeekday(y, 9, 1, 1);
        if (inRange(t, addDays(labor, -2), labor)) return "patriotic";
        if (inRange(t, day(y, 10, 24), day(y, 10, 31))) return "halloween";
        if (inRange(t, day(y, 11, 10), day(y, 11, 11))) return "patriotic";
        var thanks = nthWeekday(y, 11, 4, 4);
        if (inRange(t, addDays(thanks, -3), addDays(thanks, 1))) return "thanksgiving";
        if (inRange(t, day(y, 12, 1), day(y, 12, 26))) return "christmas";
        return "";
    }

    function seasonFor(date) {
        var t = day(date.getFullYear(), date.getMonth() + 1, date.getDate());
        var y = t.getFullYear();
        if (inRange(t, day(y, 3, 20), day(y, 6, 20))) return "spring";
        if (inRange(t, day(y, 6, 21), day(y, 9, 21))) return "summer";
        if (inRange(t, day(y, 9, 22), day(y, 12, 20))) return "fall";
        return "winter";
    }

    // What the calendar picks for a date: the holiday if one is on, otherwise the season
    function themeFor(date) {
        var h = holidayFor(date);
        return h !== "" ? h : seasonFor(date);
    }

    // For the self-test: "yyyy-mm-dd" -> theme id
    function themeForIso(iso) {
        var p = iso.split("-");
        return themeFor(day(parseInt(p[0]), parseInt(p[1]), parseInt(p[2])));
    }

    // Set the engine to a theme and remember it
    function apply(id, keepBrightness) {
        var th = byId(id);
        if (!th) return;
        var eng = Backend.engine;
        var bright = keepBrightness === true ? eng.brightness : th.brightness;
        eng.colors = th.colors;
        eng.speed = th.speed;
        eng.brightness = bright;
        eng.direction = th.direction;
        eng.effect = th.effect;
        Backend.setSetting("colors", th.colors);
        Backend.setSetting("speed", th.speed);
        Backend.setSetting("brightness", bright);
        Backend.setSetting("direction", th.direction);
        Backend.setSetting("effect", th.effect);
        Backend.setSetting("activeTheme", id);
        activeTheme = id;
    }

    property string activeTheme: Backend.setting("activeTheme", "")
    property bool followCalendar: Backend.setting("followCalendar", false)
    // Reading the saved value at start-up also counts as a change; applying the theme then would
    // wipe the speed and brightness the user set. checkCalendar handles start-up
    property bool ready: false
    Component.onCompleted: ready = true
    onFollowCalendarChanged: {
        if (!ready) return;
        Backend.setSetting("followCalendar", followCalendar);
        if (followCalendar) {                       // switching it on applies today's pick at once
            today = themeFor(new Date());
            apply(today);
            Backend.setSetting("calendarApplied", today);
        }
    }
    property string today: themeFor(new Date())

    // Apply the calendar's pick when it changes (start-up, a new day), not on every check,
    // so a manual change made today is kept until the date moves on
    function checkCalendar() {
        today = themeFor(new Date());
        if (!followCalendar) return;
        // After an update that changed the themes, refresh the one that is on (the user's brightness stays)
        if (Backend.setting("themeRevision", 1) !== revision) {
            apply(today, Backend.setting("calendarApplied", "") === today);
            Backend.setSetting("calendarApplied", today);
            Backend.setSetting("themeRevision", revision);
            return;
        }
        if (Backend.setting("calendarApplied", "") !== today) {
            apply(today);
            Backend.setSetting("calendarApplied", today);
        }
    }

    property Timer calendarTimer: Timer {
        interval: 10 * 60 * 1000; repeat: true; running: true; triggeredOnStart: true
        onTriggered: lt.checkCalendar()
    }
}
