pragma Singleton
import QtQuick
import LedSlate

// The user's case: which outline, which parts sit where, and which lighting header (zone)
// drives each part. Set up on the Devices tab, saved in the "caseSetup" setting, drawn by the
// Lighting tab's case view and handed to the effect engine as LED positions.
QtObject {
    id: setup

    readonly property real aspect: 1.25                 // matches EffectEngine::CASE_ASPECT
    property string outline: "dual"
    property var fixtures: []                           // { id, kind, shape, x1, y1, x2, y2, r, n, zone }
    property int nextId: 1
    property int revision: 0                            // bumped on every change, so views redraw
    property var headers: []                            // { key, device, zone, leds, color }
    property bool identifying: false

    readonly property var outlines: [
        { value: "dual",  label: "Dual chamber", note: "Glass front and side, fans up the side and along the bottom" },
        { value: "tower", label: "Mid tower",    note: "Fans in the front, top and rear, PSU shroud at the bottom" },
        { value: "plain", label: "Plain",        note: "Just the outline, place everything yourself" }
    ]
    readonly property var kinds: [
        { kind: "fan",    label: "Fan" },
        { kind: "fanrow", label: "Fan row" },
        { kind: "strip",  label: "LED strip" },
        { kind: "gpu",    label: "GPU light" },
        { kind: "ram",    label: "RAM stick" },
        { kind: "pump",   label: "Pump / cooler" },
        { kind: "spot",   label: "Logo / spot" }
    ]
    function kindLabel(k) {
        for (var i = 0; i < kinds.length; i++) if (kinds[i].kind === k) return kinds[i].label;
        return k;
    }

    // Identify colours, most distinct first. On real LEDs only the pure primaries and their
    // mixes stay unmistakable (red, blue, green, white, magenta, cyan). After those, the LED
    // value is tuned for how LEDs look (their green is much brighter than red, so a screen
    // yellow reads as lime on a fan); "screen" is how that LED colour looks, drawn in the app.
    readonly property var identColors: [
        { screen: "#FF0000", led: "#FF0000" },   // red
        { screen: "#2E6BFF", led: "#0000FF" },   // blue (pure blue is too dark to see on screen)
        { screen: "#00FF00", led: "#00FF00" },   // green
        { screen: "#FFFFFF", led: "#FFFFFF" },   // white
        { screen: "#FF00FF", led: "#FF00FF" },   // magenta
        { screen: "#00FFFF", led: "#00FFFF" },   // cyan
        { screen: "#FFD000", led: "#FF9600" },   // yellow
        { screen: "#FF7A00", led: "#FF2800" },   // orange
        { screen: "#8A3BFF", led: "#6000FF" }    // purple
    ]
    function identColor(i) {
        if (i < identColors.length) return identColors[i];
        var c = "" + Qt.hsva(((i - identColors.length) * 0.618 + 0.05) % 1, 1, 1, 1);
        return { screen: c, led: c };
    }

    // ------------------------------------------------------------ headers (every zone)
    // The headers with the most LEDs (the fan and strip headers) get the most distinct colours.
    function refreshHeaders() {
        var out = [], m = Backend.devices;
        for (var row = 0; row < m.count; row++) {
            var idx = m.index(row, 0);
            var key = m.data(idx, 268), name = m.data(idx, 257), zones = m.data(idx, 262);
            for (var z = 0; z < zones.length; z++)
                out.push({ key: key + "/" + z, device: name, zone: zones[z].name, leds: zones[z].leds });
        }
        var order = out.map(function (h, i) { return i });
        order.sort(function (a, b) { return (out[b].leds - out[a].leds) || (a - b) });
        for (var k = 0; k < order.length; k++) {
            var c = identColor(k);
            out[order[k]].color = c.screen;
            out[order[k]].led   = c.led;
        }
        headers = out;
        revision++;
        var moved = findMoved();
        if (moved.n > 0) {
            remapKeys(moved.map);                       // saves and pushes the layout
        }
        if (identifying) sendIdentify();
    }

    // ------------------------------------------------------------ headers that moved
    // A header key is "<device name>|<location>/<zone number>". The location changes on another
    // PC (an imported setup) or when a USB device goes to another port. A saved header that isn't
    // found is matched again to a found header of the same device name and zone number, but only
    // when exactly one fits and no part uses it yet, so two identical devices never get mixed up.
    function devName(key) { var i = key.indexOf("|"); return i < 0 ? key : key.substring(0, i) }
    function zoneNum(key) { var i = key.lastIndexOf("/"); return i < 0 ? "" : key.substring(i + 1) }
    function findMoved() {
        var used = {}, missing = [];
        for (var i = 0; i < fixtures.length; i++) {
            var z = fixtures[i].zone;
            if (!z || used[z]) continue;
            used[z] = true;
            if (header(z) === null) missing.push(z);
        }
        var map = {}, taken = {}, n = 0;
        for (var m = 0; m < missing.length; m++) {
            var old = missing[m];
            var hits = headers.filter(function (h) { return !used[h.key] && devName(h.key) === devName(old) && zoneNum(h.key) === zoneNum(old) });
            if (hits.length !== 1) continue;
            var to = hits[0].key;
            if (taken[to]) { delete map[taken[to]]; n--; continue; }   // two old headers want one: leave both
            taken[to] = old;
            map[old] = to;
            n++;
        }
        return { map: map, n: n };
    }
    function remapKeys(map) {
        var list = JSON.parse(JSON.stringify(fixtures));
        for (var i = 0; i < list.length; i++) if (list[i].zone && map[list[i].zone]) list[i].zone = map[list[i].zone];
        var sw = {}, hc = {};
        for (var a in swapRG)    sw[map[a] ? map[a] : a] = swapRG[a];
        for (var b in headerCfg) hc[map[b] ? map[b] : b] = headerCfg[b];
        fixtures = list; swapRG = sw; headerCfg = hc;
        pushColorOrder();
        changed();
    }

    // ------------------------------------------------------------ hardware setups
    // Saved by name (Backend.hardwareSetups), exported to a file and imported on another PC.
    // Loading or importing first keeps the current setup as "Previous setup", so one more load
    // of "Previous setup" undoes it.
    readonly property string previousName: "Previous setup"
    function snapshot() {
        return { outline: outline, fixtures: JSON.parse(JSON.stringify(fixtures)), nextId: nextId,
                 swapRG: JSON.parse(JSON.stringify(swapRG)), headerCfg: JSON.parse(JSON.stringify(headerCfg)) };
    }
    function applySetup(s) {
        outline   = s.outline ? s.outline : "dual";
        fixtures  = s.fixtures ? JSON.parse(JSON.stringify(s.fixtures)) : [];
        nextId    = s.nextId ? s.nextId : fixtures.length + 1;
        swapRG    = s.swapRG ? JSON.parse(JSON.stringify(s.swapRG)) : ({});
        headerCfg = s.headerCfg ? JSON.parse(JSON.stringify(s.headerCfg)) : ({});
        refreshHeaders();                               // matches moved headers
        pushColorOrder();
        changed();
    }
    function keepPrevious() {                           // a message, "" if the case was empty
        if (fixtures.length === 0) return "";
        return Backend.saveHardwareSetup(previousName, snapshot()) ? " The setup you had is kept as \"" + previousName + "\"." : "";
    }
    function summary(name) {
        var parts = fixtures.length, wired = assignedCount(), waiting = missingHeaders();
        return "\"" + name + "\": " + parts + (parts === 1 ? " part, " : " parts, ") + wired + " on a header"
             + (waiting > 0 ? ", " + waiting + (waiting === 1 ? " header" : " headers") + " not found on this PC" : "") + ".";
    }
    // Each returns a message for the user
    function saveSetupAs(name) {
        name = name.trim();
        if (name === "") return "Type a name first.";
        if (name === previousName) return "That name is kept for the automatic copy. Pick another.";
        if (fixtures.length === 0) return "The case is empty: add some parts first.";
        return Backend.saveHardwareSetup(name, snapshot()) ? "Saved \"" + name + "\"." : "Couldn't save \"" + name + "\".";
    }
    function loadSetup(name) {
        var m = Backend.readHardwareSetup(name);
        if (m.error) return m.error;
        var kept = keepPrevious();
        applySetup(m.setup);
        return "Loaded " + summary(name) + (name !== previousName ? kept : "");
    }
    function importSetup(m) {
        if (!m || (!m.error && !m.setup)) return "";    // cancelled
        if (m.error) return m.error;
        var kept = keepPrevious();
        applySetup(m.setup);
        Backend.saveHardwareSetup(m.name === previousName ? m.name + " (imported)" : m.name, m.setup);
        return "Imported " + summary(m.name) + kept;
    }
    function exportSetup(name) {
        var m = Backend.readHardwareSetup(name);
        if (m.error) return m.error;
        var path = Backend.exportHardwareSetup(name, m.setup);
        return path === "" ? "" : "Exported \"" + name + "\" to " + path;
    }
    function exportCurrent() {
        if (fixtures.length === 0) return "The case is empty: add some parts first.";
        var path = Backend.exportHardwareSetup("My PC", snapshot());
        return path === "" ? "" : "Exported this setup to " + path;
    }
    function header(key) {
        for (var i = 0; i < headers.length; i++) if (headers[i].key === key) return headers[i];
        return null;
    }
    // Headers the saved setup uses that aren't detected (yet). The parts stay saved; at start-up
    // the ASRock board shows up about 20 s after the GPU, so its parts wait, drawn grey.
    function missingHeaders() {
        var seen = {}, n = 0;
        for (var i = 0; i < fixtures.length; i++) {
            var z = fixtures[i].zone;
            if (z && !seen[z] && header(z) === null) { seen[z] = true; n++; }
        }
        return n;
    }
    function waitingText() {
        var n = missingHeaders();
        if (n === 0) return "";
        if (Backend.detecting)
            return "Finding your devices… " + Backend.detectionPercent + "%. Your case setup is saved: parts on "
                   + (n === 1 ? "a header that hasn't" : n + " headers that haven't") + " appeared yet are grey until their device is found.";
        return (n === 1 ? "1 header" : n + " headers") + " in your case setup weren't found this time (device off, unplugged or not detected). "
               + "Those parts are grey; your setup is kept and they light up again when the device is back.";
    }
    function colorFor(key) { var h = header(key); return h ? h.color : "#808080"; }      // as drawn in the app
    function ledColorFor(key) { var h = header(key); return h ? h.led : "#808080"; }     // as sent to the LEDs

    // ------------------------------------------------------------ colour order per header
    // Some LEDs are wired with red and green the other way round. The colour check lights
    // every header red, then green, then blue; a header that shows the wrong colour gets
    // its red/green swapped here, for identify and every PC effect.
    property var swapRG: ({})                            // header key -> true
    property string checkColor: ""                       // colour check running: every header shows this
    property int checkStep: -1
    readonly property var checkColors: [ { led: "#FF0000", name: "red" }, { led: "#00FF00", name: "green" }, { led: "#0000FF", name: "blue" } ]
    property Timer checkTimer: Timer {
        interval: 2500; repeat: true
        onTriggered: setup.stepColorCheck()
    }
    function isSwapped(key) { return swapRG[key] === true }
    function toggleSwap(key) {
        var m = JSON.parse(JSON.stringify(swapRG));
        if (m[key]) delete m[key]; else m[key] = true;
        swapRG = m;
        revision++;
        save();
        pushColorOrder();
        if (identifying) sendIdentify();
    }
    function pushColorOrder() { Backend.engine.setColorOrder(swapRG) }
    function startColorCheck() {
        checkStep = -1;
        stepColorCheck();
        checkTimer.restart();
    }
    function stepColorCheck() {
        checkStep++;
        if (checkStep >= checkColors.length) { stopColorCheck(); return; }
        checkColor = checkColors[checkStep].led;
        if (identifying) sendIdentify();
    }
    function stopColorCheck() {
        checkTimer.stop();
        checkColor = "";                                 // first, so nothing reads step -1 while a colour shows
        checkStep = -1;
        if (identifying) sendIdentify();
    }

    // ------------------------------------------------------------ fixtures
    function fixture(id) {
        for (var i = 0; i < fixtures.length; i++) if (fixtures[i].id === id) return fixtures[i];
        return null;
    }
    // ------------------------------------------------------------ one header, several parts
    // A header (zone) can light a chain of parts: its LEDs run through them in chain order.
    // Each part takes a share weighted by its fans (a 3-fan row = 3, anything else = 1),
    // unless the user set the part's own LED count (f.leds > 0).
    function partsFor(key) {
        var list = fixtures.filter(function (f) { return f.zone === key });
        list.sort(function (a, b) { return ((a.order || 0) - (b.order || 0)) || (a.id - b.id) });
        return list;
    }
    function weight(f) { return f.shape === "fans" ? Math.max(1, f.n) : 1 }

    // ------------------------------------------------------------ header wiring and real LEDs
    // A board reports a fixed number of slots per header (ASRock: 80), not what is plugged in.
    // real: how many LEDs the header really drives (0 = all slots). split: the parts hang off
    // a splitter/hub, so each part shows the same LEDs 0..real-1 instead of one after another.
    property var headerCfg: ({})                         // header key -> { real, split }
    function realLeds(key) {
        var h = header(key), c = headerCfg[key];
        if (!h) return 0;
        return c && c.real > 0 ? Math.min(c.real, h.leds) : h.leds;
    }
    function isSplit(key) { var c = headerCfg[key]; return c ? c.split === true : false }
    function setHeaderCfg(key, field, value) {
        var m = JSON.parse(JSON.stringify(headerCfg));
        var c = m[key] || { real: 0, split: false };
        c[field] = value;
        if (!(c.real > 0) && !c.split) delete m[key]; else m[key] = c;
        headerCfg = m;
        changed();
    }
    function setReal(key, n) {
        var h = header(key);
        n = Math.max(0, Math.round(n));
        if (h && n >= h.leds) n = 0;                                         // all slots = the default
        setHeaderCfg(key, "real", n);
    }
    function setSplit(key, on) { setHeaderCfg(key, "split", on === true) }

    function segmentsFor(key) {
        var h = header(key), parts = partsFor(key), out = [];
        if (!h || parts.length === 0) return out;
        var total = realLeds(key), fixed = 0, wsum = 0, i;
        if (isSplit(key)) {
            // every part shows the same LEDs from the start of the header
            for (i = 0; i < parts.length; i++) {
                var own = parts[i].leds > 0 ? Math.min(parts[i].leds, total) : total;
                out.push({ f: parts[i], id: parts[i].id, start: 0, count: own });
            }
            return out;
        }
        for (i = 0; i < parts.length; i++) {
            if (parts[i].leds > 0) fixed += parts[i].leds;
            else wsum += weight(parts[i]);
        }
        var left = Math.max(0, total - fixed), counts = [], given = 0;
        for (i = 0; i < parts.length; i++) {
            var c = parts[i].leds > 0 ? parts[i].leds : (wsum > 0 ? Math.floor(left * weight(parts[i]) / wsum) : 0);
            counts.push(c);
            if (!(parts[i].leds > 0)) given += c;
        }
        for (i = 0; i < parts.length && given < left; i++)          // rounding leftovers go to the first auto parts
            if (!(parts[i].leds > 0)) { counts[i]++; given++; }
        var start = 0;
        for (i = 0; i < parts.length; i++) {
            var n = Math.max(0, Math.min(counts[i], total - start));
            out.push({ f: parts[i], id: parts[i].id, start: start, count: n });
            start += n;
        }
        return out;
    }
    function usedLeds(key) {                                                // LEDs the header's parts take
        var segs = segmentsFor(key), n = 0;
        for (var i = 0; i < segs.length; i++) n = Math.max(n, segs[i].start + segs[i].count);
        return n;
    }
    function segmentOf(id) {
        var f = fixture(id);
        if (!f || !f.zone) return null;
        var segs = segmentsFor(f.zone);
        for (var i = 0; i < segs.length; i++) if (segs[i].id === id) return { index: i, of: segs.length, start: segs[i].start, count: segs[i].count };
        return null;
    }
    function moveInChain(id, delta) {
        var f = fixture(id);
        if (!f || !f.zone) return;
        var parts = partsFor(f.zone);
        for (var i = 0; i < parts.length; i++) parts[i].order = i;           // tidy numbering first
        var at = parts.indexOf(f), to = at + delta;
        if (to < 0 || to >= parts.length) return;
        parts[at].order = to;
        parts[to].order = at;
        changed();
    }
    function setLeds(id, n) {
        var f = fixture(id);
        if (!f) return;
        f.leds = Math.max(0, f.zone ? Math.min(n, realLeds(f.zone)) : n);      // 0 = automatic share
        changed();
    }
    function checkSegments() {                                              // self-test: shares add up per header
        var bad = 0;
        for (var i = 0; i < headers.length; i++) {
            var segs = segmentsFor(headers[i].key), sum = 0, manual = false;
            for (var k = 0; k < segs.length; k++) { sum += segs[k].count; if (segs[k].f.leds > 0) manual = true; }
            if (segs.length > 0 && !manual && !isSplit(headers[i].key) && sum !== realLeds(headers[i].key)) bad++;
        }
        return bad;
    }
    function clamp(v, lo, hi) { return Math.max(lo, Math.min(hi, v)) }

    function make(kind, cx, cy) {
        var e;
        if (kind === "fan")         e = { shape: "ring", x1: cx, y1: cy, x2: 0.075, y2: 0 };
        else if (kind === "pump")   e = { shape: "ring", x1: cx, y1: cy, x2: 0.045, y2: 0 };
        else if (kind === "fanrow") e = { shape: "fans", x1: clamp(cx - 0.17, 0, 1), y1: cy, x2: clamp(cx + 0.17, 0, 1), y2: cy, r: 0.075, n: 3 };
        else if (kind === "ram")    e = { shape: "line", x1: cx, y1: clamp(cy - 0.1, 0, 1), x2: cx, y2: clamp(cy + 0.1, 0, 1) };
        else if (kind === "spot")   e = { shape: "line", x1: clamp(cx - 0.03, 0, 1), y1: cy, x2: clamp(cx + 0.03, 0, 1), y2: cy };
        else if (kind === "gpu")    e = { shape: "line", x1: clamp(cx - 0.24, 0, 1), y1: cy, x2: clamp(cx + 0.24, 0, 1), y2: cy };
        else                        e = { shape: "line", x1: clamp(cx - 0.18, 0, 1), y1: cy, x2: clamp(cx + 0.18, 0, 1), y2: cy };
        e.kind = kind;
        e.zone  = "";
        e.order = 0;        // place in its header's chain
        e.leds  = 0;        // 0 = automatic share of the header's LEDs
        if (e.r === undefined) e.r = 0.075;
        if (e.n === undefined) e.n = 1;
        return e;
    }

    function add(kind, cx, cy) {
        var e = make(kind, cx, cy);
        e.id = nextId++;
        var list = fixtures.slice();
        list.push(e);
        fixtures = list;
        changed();
        return e.id;
    }
    function remove(id) {
        fixtures = fixtures.filter(function (f) { return f.id !== id });
        changed();
    }
    // A part is lit by one header; a header can light many parts (added to the end of its chain)
    function assign(id, key) {
        var f = fixture(id);
        if (!f || f.zone === key) return;
        var last = -1, parts = partsFor(key);
        for (var i = 0; i < parts.length; i++) last = Math.max(last, parts[i].order || 0);
        f.zone  = key;
        f.order = last + 1;
        f.leds  = 0;
        changed();
    }
    function unassign(id) {
        var f = fixture(id);
        if (f) { f.zone = ""; f.leds = 0; }
        changed();
    }
    function setOutline(o) {
        outline = o;
        changed();
    }
    function clearAll() {
        fixtures = [];
        changed();
    }

    // The usual parts of each outline, unassigned: the user then drops headers on them
    function fillPreset() {
        var list = fixtures.slice();
        function put(kind, over) {
            var e = make(kind, 0.5, 0.5);
            for (var k in over) e[k] = over[k];
            e.id = nextId++;
            list.push(e);
        }
        if (outline === "dual") {
            put("fanrow", { x1: 0.87, y1: 0.19, x2: 0.87, y2: 0.77, r: 0.085, n: 3 });
            put("fanrow", { x1: 0.20, y1: 0.86, x2: 0.64, y2: 0.86, r: 0.085, n: 3 });
            put("gpu",    { x1: 0.14, y1: 0.665, x2: 0.66, y2: 0.665 });
            put("pump",   { x1: 0.31, y1: 0.225, x2: 0.045 });
        } else if (outline === "tower") {
            put("fanrow", { x1: 0.88, y1: 0.20, x2: 0.88, y2: 0.70, r: 0.08, n: 3 });
            put("fanrow", { x1: 0.36, y1: 0.075, x2: 0.56, y2: 0.075, r: 0.055, n: 2 });
            put("fan",    { x1: 0.07, y1: 0.22, x2: 0.055 });
            put("gpu",    { x1: 0.16, y1: 0.665, x2: 0.62, y2: 0.665 });
            put("pump",   { x1: 0.33, y1: 0.26, x2: 0.045 });
        }
        fixtures = list;
        changed();
    }

    // ------------------------------------------------------------ saving and the engine
    function changed() {
        revision++;
        save();
        pushLayout();
        if (identifying) sendIdentify();                 // the end markers follow the real LED counts
    }
    function save() {
        Backend.setSetting("caseSetup", { outline: outline, fixtures: fixtures, nextId: nextId, swapRG: swapRG, headerCfg: headerCfg });
    }
    function load() {
        var s = Backend.setting("caseSetup", null);
        if (s && s.fixtures) {
            outline  = s.outline ? s.outline : "dual";
            fixtures = JSON.parse(JSON.stringify(s.fixtures));
            nextId   = s.nextId ? s.nextId : fixtures.length + 1;
            swapRG   = s.swapRG ? JSON.parse(JSON.stringify(s.swapRG)) : ({});
            headerCfg = s.headerCfg ? JSON.parse(JSON.stringify(s.headerCfg)) : ({});
        }
        refreshHeaders();
        pushColorOrder();
        pushLayout();
    }
    function geometry(f) {
        return { shape: f.shape, x1: f.x1, y1: f.y1, x2: f.x2, y2: f.y2, r: f.r, n: f.n };
    }
    // Engine layout: "<deviceKey>/<zone>" -> { segments: [ { shape, x1.., start, count } ] }
    function pushLayout() {
        var map = {};
        for (var i = 0; i < headers.length; i++) {
            var key  = headers[i].key;
            var segs = segmentsFor(key);
            var real = realLeds(key);
            if (segs.length === 0 && real >= headers[i].leds) continue;
            var list = [];
            for (var k = 0; k < segs.length; k++) {
                var g = geometry(segs[k].f);
                g.start = segs[k].start;
                g.count = segs[k].count;
                list.push(g);
            }
            // real: LEDs the header really drives; the engine keeps the slots past it dark
            map[key] = { segments: list, real: segs.length > 0 ? usedLeds(key) : real };
        }
        Backend.engine.setLayout(map);
    }
    function assignedCount() {
        var n = 0;
        for (var i = 0; i < fixtures.length; i++) if (fixtures[i].zone) n++;
        return n;
    }

    function sendIdentify() {
        var map = {};
        // { color, end }: LEDs past "end" stay dark, and in identify the last real LED is a
        // white end marker, so the user sees on the PC where LED Slate thinks the header ends
        for (var i = 0; i < headers.length; i++) {
            var k = headers[i].key;
            map[k] = { color: checkColor !== "" ? checkColor : headers[i].led,
                       end: realLeds(k) < headers[i].leds ? realLeds(k) : 0,
                       marker: checkColor === "" };
        }
        Backend.engine.setIdentify(identifying, map);
    }
    function setIdentify(on) {
        if (identifying === on) return;
        identifying = on;
        if (!on && checkColor !== "") { checkTimer.stop(); checkStep = -1; checkColor = ""; }
        sendIdentify();
    }

    // Self-test: the dual outline's usual parts. Addressable Header 1 lights the side fan row AND
    // the pump (one header, two parts), header 2 the bottom row, the first GPU zone the GPU light.
    // Returns how many parts got a header (4).
    function selfTestSetup() {
        outline = "dual";
        fixtures = [];
        fillPreset();
        for (var i = 0; i < headers.length; i++) {
            var h = headers[i];
            if (h.zone === "Addressable Header 1") { assign(fixtures[0].id, h.key); assign(fixtures[3].id, h.key); }
            else if (h.zone === "Addressable Header 2") assign(fixtures[1].id, h.key);
            else if (/GPU/.test(h.device) && !fixtures[2].zone) assign(fixtures[2].id, h.key);
        }
        return assignedCount();
    }

    property Connections deviceWatch: Connections {
        target: Backend.devices
        function onCountChanged() { setup.refreshHeaders(); setup.pushLayout(); }
    }
    Component.onCompleted: load()
}
