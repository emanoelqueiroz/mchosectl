/*
    SPDX-FileCopyrightText: 2026 mchosectl contributors
    SPDX-License-Identifier: MIT
*/

import QtQuick
import org.kde.plasma.plasma5support as P5Support

// Talks to the headset through the mchosectl backend (voice prompts, auto
// power-off, equalizer). Shared by the popup and the "Headset" settings page.
Item {
    id: backend
    visible: false

    // Backend command without "--json", e.g. 'PATH="$HOME/.local/bin:$PATH" mchosectl'
    property string command: ""

    // {voice_volume, auto_off_minutes, eq: {mode, modes: [{index, name}], bands: [...]},
    //  changes: {...}, cached: true when it came from the last successful read}
    property var settings: null
    property bool busy: false          // a request to the headset is running
    property string error: ""          // translated, empty when the last call succeeded

    readonly property var eq: settings !== null && settings.eq ? settings.eq : null

    // Show the last known values at once, then ask the headset.
    function reload() {
        if (command.length === 0)
            return;
        if (settings === null)
            exec.connectSource(command + " --settings --cached --json");
        run("--settings");
    }

    // Every call returns the full, freshly read settings, so the UI always shows
    // what the headset actually has after a change.
    function run(args) {
        if (command.length === 0)
            return;
        busy = true;
        exec.connectSource(command + " " + args + " --json");
    }

    // The "executable" engine runs commands through sh -c; quote what we pass.
    function shq(s) {
        return "'" + String(s).replace(/'/g, "'\\''") + "'";
    }

    function setVoiceVolume(v)   { run("--voice-volume " + Math.round(v)); }
    function setAutoOff(min)     { run("--auto-off " + Math.round(min)); }
    function setEqMode(index)    { run("--eq-mode " + (index + 1)); }
    function resetEqMode()       { run("--eq-reset"); }
    function renameEqMode(name)  { run("--eq-name " + shq(name)); }
    function setEqGains(gains) {
        // "=" form so a leading minus sign is not parsed as an option
        run("--eq-gains=" + gains.map(g => (Math.round(g * 10) / 10).toFixed(1)).join(","));
    }

    function errorText(code, fallback) {
        switch (code) {
        case "asleep":      return i18n("Turn the headset on to change its settings.");
        case "absent":      return i18n("Dongle not connected.");
        case "unsupported": return i18n("This model has no adjustable settings yet.");
        case "permission":  return i18n("No permission to access the dongle.");
        case "no_response": return i18n("The dongle did not respond.");
        case "busy":        return i18n("The dongle is busy. Try again.");
        case "invalid":     return fallback || i18n("The headset rejected that value.");
        default:            return fallback || i18n("Could not read the headset settings.");
        }
    }

    function apply(stdout, stderr) {
        let r;
        try {
            r = JSON.parse(stdout.trim());
        } catch (e) {
            busy = false;
            error = errorText("", stderr.trim());
            settings = null;
            return;
        }
        if (r.cached || r.code === "no_cache") {
            // instant first paint only; never overrides a real answer
            if (r.cached && settings === null)
                settings = r;
            return;
        }
        busy = false;
        if (r.error) {
            error = errorText(r.code, r.error);
            settings = null;      // never show stale values as if they were current
            return;
        }
        error = "";
        settings = r;
    }

    P5Support.DataSource {
        id: exec
        engine: "executable"
        connectedSources: []
        onNewData: (sourceName, data) => {
            disconnectSource(sourceName);
            backend.apply(data["stdout"] || "", data["stderr"] || "");
        }
    }

    // ------------------------------------------------------------ formatting

    function frequencyText(hz) {
        return hz >= 1000 ? i18nc("@label frequency in kilohertz", "%1k", +(hz / 1000).toFixed(hz % 1000 === 0 ? 0 : 1))
                          : i18nc("@label frequency in hertz", "%1", hz);
    }

    // The factory mode names are stored in the headset in Chinese. Known terms
    // are shown translated; game titles keep their international names. Longer
    // terms come first so "三角洲行动" wins over "三角洲".
    readonly property var nameTerms: [
        ["官方预设", i18nc("@item EQ preset name part", "Official preset")],
        ["自定义", i18nc("@item EQ preset name part", "Custom")],
        ["默认", i18nc("@item EQ preset name part", "Default")],
        ["听声辨位", i18nc("@item EQ preset name part", "Footsteps")],
        ["重低音", i18nc("@item EQ preset name part", "Heavy bass")],
        ["低音", i18nc("@item EQ preset name part", "Bass")],
        ["人声", i18nc("@item EQ preset name part", "Vocals")],
        ["影音", i18nc("@item EQ preset name part", "Movies & music")],
        ["电影", i18nc("@item EQ preset name part", "Movies")],
        ["音乐", i18nc("@item EQ preset name part", "Music")],
        ["游戏", i18nc("@item EQ preset name part", "Game")],
        ["竞技", i18nc("@item EQ preset name part", "Competitive")],
        ["均衡", i18nc("@item EQ preset name part", "Balanced")],
        ["平衡", i18nc("@item EQ preset name part", "Balanced")],
        ["原声", i18nc("@item EQ preset name part", "Original")],
        ["环绕", i18nc("@item EQ preset name part", "Surround")],
        ["三角洲行动", "Delta Force"],
        ["三角洲", "Delta Force"],
        ["无畏契约", "Valorant"],
        ["瓦罗兰特", "Valorant"],
        ["绝地求生", "PUBG"],
        ["吃鸡", "PUBG"],
        ["和平精英", "Game for Peace"],
        ["永劫无间", "Naraka: Bladepoint"],
        ["英雄联盟", "League of Legends"],
        ["穿越火线", "CrossFire"],
        ["反恐精英", "Counter-Strike"],
        ["守望先锋", "Overwatch"],
        ["使命召唤", "Call of Duty"],
        ["彩虹六号", "Rainbow Six"],
        ["原神", "Genshin Impact"]
    ]

    function translateName(name) {
        let out = name;
        for (const [zh, tr] of nameTerms)
            out = out.split(zh).join(" " + tr + " ");
        if (out === name)
            return name;
        return out.replace(/\s*[-－–]\s*/g, " · ").replace(/\s+/g, " ").trim();
    }

    function modeName(mode) {
        return mode.name.length > 0 ? translateName(mode.name) : "";
    }

    function modeText(mode) {
        const n = modeName(mode);
        return n.length > 0 ? i18nc("@item:inlistbox EQ mode number and name", "%1 · %2", mode.index + 1, n)
                            : i18nc("@item:inlistbox EQ mode number", "Mode %1", mode.index + 1);
    }
}
