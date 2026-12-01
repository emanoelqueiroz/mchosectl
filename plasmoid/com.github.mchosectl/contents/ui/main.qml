/*
    SPDX-FileCopyrightText: 2026 mchosectl contributors
    SPDX-License-Identifier: MIT
*/

import QtQuick
import QtQuick.Layouts
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.components as PlasmaComponents3
import org.kde.plasma.plasma5support as P5Support
import org.kde.kirigami as Kirigami

PlasmoidItem {
    id: root

    // Reported by the backend script:
    // charging | full | discharging | sleep | absent | permission | busy | error | unknown
    property string status: "unknown"
    property int percent: -1
    property string deviceName: i18n("MCHOSE headset")
    property string message: ""
    property bool notifiedLow: false
    property bool notifiedCritical: false
    property string lastPower: ""      // "on" | "off" | "" (not known yet)

    readonly property bool hasLevel: percent >= 0
    readonly property bool isCharging: status === "charging" || status === "full"
    readonly property bool isLow: hasLevel && !isCharging && percent <= Plasmoid.configuration.lowThreshold
    readonly property bool isCritical: hasLevel && !isCharging && percent <= Plasmoid.configuration.criticalThreshold

    readonly property string batteryIcon: {
        if (!hasLevel)
            return "mchosectl-symbolic";
        const step = Math.min(100, Math.round(percent / 10) * 10);
        const name = "battery-" + String(step).padStart(3, "0");
        return isCharging ? name + "-charging" : name;
    }

    readonly property string statusText: {
        switch (status) {
        case "charging":    return i18n("Charging");
        case "full":        return i18n("Fully charged");
        case "discharging": return i18n("On battery");
        case "sleep":       return i18n("Headset off or asleep");
        case "absent":      return i18n("Dongle not connected");
        case "permission":  return i18n("No permission to access the dongle");
        case "busy":        return i18n("Dongle busy, trying again soon");
        case "error":       return i18n("The dongle did not respond");
        default:            return i18n("Reading…");
        }
    }

    Plasmoid.icon: batteryIcon
    Plasmoid.status: {
        if (status === "absent" && Plasmoid.configuration.hideWhenAbsent)
            return PlasmaCore.Types.HiddenStatus;
        if (isLow)
            return PlasmaCore.Types.NeedsAttentionStatus;
        if (hasLevel)
            return PlasmaCore.Types.ActiveStatus;
        return PlasmaCore.Types.PassiveStatus;
    }

    toolTipMainText: deviceName
    toolTipSubText: hasLevel ? i18nc("@info:tooltip battery percent and state", "%1% · %2", percent, statusText)
                             : statusText

    // ---------------------------------------------------------------- backend

    // The "executable" engine runs commands through sh -c; quote everything we pass.
    function shq(s) {
        return "'" + String(s).replace(/'/g, "'\\''") + "'";
    }

    readonly property string baseCmd: Plasmoid.configuration.command.replace(/\s+--json\s*$/, "")

    P5Support.DataSource {
        id: exec
        engine: "executable"
        connectedSources: []
        onNewData: (sourceName, data) => {
            disconnectSource(sourceName);
            if (sourceName === Plasmoid.configuration.command)
                root.applyBattery(data["stdout"] || "", data["stderr"] || "");
            // anything else (sounds, notify-send fallback) needs no handling
        }
    }

    function refresh() {
        const cmd = Plasmoid.configuration.command;
        exec.disconnectSource(cmd);
        exec.connectSource(cmd);
    }

    function applyBattery(stdout, stderr) {
        let r;
        try {
            r = JSON.parse(stdout.trim());
        } catch (e) {
            status = "error";
            percent = -1;
            message = (stderr || stdout || i18n("The backend script returned nothing. Is it installed?")).trim();
            return;
        }
        status = r.status || "unknown";
        percent = (typeof r.percent === "number") ? r.percent : -1;
        message = (status === "error" || status === "permission") ? (r.message || "") : "";
        if (r.device)
            deviceName = r.device;

        checkPower();
        checkBattery();
    }

    // The headset does not announce power on/off, so it is detected by polling
    // (the MCHOSE app does the same). The first reading only sets the baseline.
    function checkPower() {
        const power = status === "sleep" ? "off" : (hasLevel ? "on" : "");
        if (power === "")
            return;                       // dongle unplugged or no answer: keep the last state
        if (lastPower !== "" && power !== lastPower && Plasmoid.configuration.notifyPower) {
            if (power === "on") {
                notify("power", i18n("Headset turned on"), "mchosectl");
                playSound(kdePowerOnSounds, 1);
            } else {
                notify("power", i18n("Headset turned off"), "mchosectl");
                playSound(kdePowerOffSounds, 1);
            }
        }
        lastPower = power;
    }

    function checkBattery() {
        if (isCritical && !notifiedCritical) {
            notifiedCritical = true;
            notifiedLow = true;
            // Critical urgency: Plasma keeps it on screen until dismissed.
            notify("critical", i18n("Battery at %1%. The headset may turn off at any moment.", percent), "battery-empty");
            playSound(customOr(Plasmoid.configuration.criticalSound, kdeCriticalSounds), 2);
        } else if (isLow && !notifiedLow) {
            notifiedLow = true;
            notify("low", i18n("Battery low: %1%", percent), "battery-caution");
            playSound(customOr(Plasmoid.configuration.lowSound, kdeLowSounds), 1);
        }
        // Re-arm only after charging, so a 1%↔2% wobble does not repeat the warnings.
        if (isCharging || (hasLevel && percent > Plasmoid.configuration.lowThreshold + 2)) {
            notifiedLow = false;
            notifiedCritical = false;
        }
    }

    Timer {
        // Short interval so power on/off is noticed quickly; the backend call is cheap.
        interval: Math.max(2, Plasmoid.configuration.pollInterval) * 1000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: root.refresh()
    }

    // ---------------------------------------------------------- notifications

    // Native KDE notification (KNotification). The QML module name differs between
    // KF6 releases, so try both; if neither is available, fall back to notify-send.
    property var notifiers: ({})

    function makeNotifier(critical) {
        for (const mod of ["org.kde.notification", "org.kde.notifications"]) {
            try {
                return Qt.createQmlObject(
                    "import QtQuick\nimport " + mod + "\n"
                    + "Notification { componentName: \"plasma_workspace\"; eventId: \"notification\""
                    + (critical ? "; urgency: Notification.CriticalUrgency" : "") + " }",
                    root, "mchoseNotification");
            } catch (e) {
                // module not found: try the next name
            }
        }
        return null;
    }

    // kind: "low" | "critical" | "power"
    function notify(kind, text, icon) {
        const critical = kind === "critical";
        if (!(kind in notifiers))
            notifiers[kind] = makeNotifier(critical);
        const n = notifiers[kind];
        if (n) {
            n.title = deviceName;
            n.text = text;
            n.iconName = icon;
            n.sendEvent();
        } else {
            exec.connectSource("notify-send " + (critical ? "-u critical " : "") + "-a MCHOSE -i "
                               + shq(icon) + " " + shq(deviceName) + " " + shq(text));
        }
    }

    // Sounds from the KDE (Ocean) sound theme, with freedesktop fallbacks.
    readonly property var kdeLowSounds: [
        "/usr/share/sounds/ocean/stereo/battery-low.oga",
        "/usr/share/sounds/ocean/stereo/battery-caution.oga",
        "/usr/share/sounds/ocean/stereo/dialog-warning.oga",
        "/usr/share/sounds/freedesktop/stereo/dialog-warning.oga"
    ]
    readonly property var kdeCriticalSounds: [
        "/usr/share/sounds/ocean/stereo/battery-caution.oga",
        "/usr/share/sounds/ocean/stereo/battery-low.oga",
        "/usr/share/sounds/ocean/stereo/dialog-error-critical.oga",
        "/usr/share/sounds/ocean/stereo/dialog-warning.oga",
        "/usr/share/sounds/freedesktop/stereo/dialog-warning.oga"
    ]
    readonly property var kdePowerOnSounds: [
        "/usr/share/sounds/ocean/stereo/device-added.oga",
        "/usr/share/sounds/freedesktop/stereo/device-added.oga"
    ]
    readonly property var kdePowerOffSounds: [
        "/usr/share/sounds/ocean/stereo/device-removed.oga",
        "/usr/share/sounds/freedesktop/stereo/device-removed.oga"
    ]

    function customOr(path, fallback) {
        const p = (path || "").trim();
        return p.length > 0 ? [p] : fallback;
    }

    // Play the first file that exists `times` times: pw-play (PipeWire), paplay as a fallback.
    function playSound(files, times) {
        if (!Plasmoid.configuration.playSound)
            return;
        exec.connectSource("for f in " + files.map(shq).join(" ") + "; do "
                           + "if [ -f \"$f\" ]; then for i in $(seq " + times + "); do "
                           + "pw-play \"$f\" 2>/dev/null || paplay \"$f\" 2>/dev/null; done; break; fi; done");
    }

    // ------------------------------------------------- quick headset controls

    HeadsetBackend {
        id: hs
        command: root.baseCmd
    }

    onExpandedChanged: if (expanded) hs.reload()

    function openHeadsetSettings() {
        root.expanded = false;
        Plasmoid.internalAction("configure").trigger();   // opens on the "Headset" page
    }

    // ------------------------------------------------------------------- views

    // Tray / panel icon: battery icon with the percentage in a small badge.
    compactRepresentation: MouseArea {
        id: compact
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.MiddleButton
        onClicked: mouse => {
            if (mouse.button === Qt.MiddleButton)
                root.refresh();
            else
                root.expanded = !root.expanded;
        }

        Kirigami.Icon {
            anchors.fill: parent
            source: root.batteryIcon
            active: compact.containsMouse
        }

        Rectangle {
            visible: root.hasLevel && Plasmoid.configuration.showPercent
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            width: badge.implicitWidth + 4
            height: badge.implicitHeight
            radius: height / 3
            color: root.isLow ? Kirigami.Theme.negativeBackgroundColor : Kirigami.Theme.backgroundColor
            opacity: 0.9

            PlasmaComponents3.Label {
                id: badge
                anchors.centerIn: parent
                text: root.percent
                font.pixelSize: Math.max(8, Math.round(compact.height * 0.38))
                font.bold: true
                color: root.isLow ? Kirigami.Theme.negativeTextColor : Kirigami.Theme.textColor
            }
        }
    }

    // Popup shown when the icon is clicked: battery and quick controls, laid out
    // like Plasma's own tray applets (content at the top, actions at the bottom).
    fullRepresentation: Item {
        Layout.minimumWidth: Kirigami.Units.gridUnit * 18
        Layout.preferredWidth: Kirigami.Units.gridUnit * 20
        Layout.minimumHeight: popupLayout.implicitHeight + Kirigami.Units.largeSpacing * 2
        Layout.preferredHeight: Layout.minimumHeight

        ColumnLayout {
            id: popupLayout
            anchors.fill: parent
            anchors.margins: Kirigami.Units.smallSpacing
            spacing: Kirigami.Units.largeSpacing

            // ---- device and battery
            RowLayout {
                Layout.fillWidth: true
                spacing: Kirigami.Units.largeSpacing

                Kirigami.Icon {
                    source: "mchosectl"
                    Layout.preferredWidth: Kirigami.Units.iconSizes.huge
                    Layout.preferredHeight: Kirigami.Units.iconSizes.huge
                    opacity: root.hasLevel ? 1 : 0.5
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: Kirigami.Units.smallSpacing

                    Kirigami.Heading {
                        Layout.fillWidth: true
                        level: 3
                        text: root.deviceName
                        elide: Text.ElideRight
                    }
                    RowLayout {
                        Layout.fillWidth: true
                        visible: root.hasLevel
                        PlasmaComponents3.ProgressBar {
                            Layout.fillWidth: true
                            from: 0; to: 100
                            value: Math.max(0, root.percent)
                        }
                        PlasmaComponents3.Label {
                            text: i18nc("@info battery percent", "%1%", root.percent)
                            font.weight: Font.Bold
                            color: root.isLow ? Kirigami.Theme.negativeTextColor : Kirigami.Theme.textColor
                        }
                    }
                    RowLayout {
                        spacing: Kirigami.Units.smallSpacing
                        Kirigami.Icon {
                            visible: root.hasLevel
                            source: root.batteryIcon
                            Layout.preferredWidth: Kirigami.Units.iconSizes.small
                            Layout.preferredHeight: Kirigami.Units.iconSizes.small
                        }
                        PlasmaComponents3.Label {
                            text: root.statusText
                            opacity: 0.8
                        }
                    }
                }
            }

            PlasmaComponents3.Label {
                Layout.fillWidth: true
                visible: root.message.length > 0
                text: root.message
                wrapMode: Text.Wrap
                opacity: 0.7
                font: Kirigami.Theme.smallFont
            }

            // ---- quick settings
            Kirigami.Heading {
                Layout.fillWidth: true
                Layout.topMargin: Kirigami.Units.smallSpacing
                level: 5
                text: i18n("Quick settings")
                opacity: 0.7
            }

            PlasmaComponents3.Label {
                Layout.fillWidth: true
                visible: hs.settings === null
                text: hs.busy ? i18n("Reading headset settings…")
                              : (hs.error.length > 0 ? hs.error : i18n("Turn the headset on to see its settings."))
                wrapMode: Text.Wrap
                opacity: 0.7
            }

            ColumnLayout {
                Layout.fillWidth: true
                visible: hs.settings !== null
                enabled: !hs.busy
                spacing: Kirigami.Units.smallSpacing

                Connections {
                    target: hs
                    function onSettingsChanged() {
                        if (hs.settings === null)
                            return;
                        if (hs.settings.voice_volume)
                            promptSlider.value = hs.settings.voice_volume;
                        if (hs.eq !== null)
                            Qt.callLater(() => modeBox.currentIndex = modeBox.indexOfValue(hs.eq.mode));
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: Kirigami.Units.largeSpacing
                    Kirigami.Icon {
                        source: "audio-volume-high"
                        Layout.preferredWidth: Kirigami.Units.iconSizes.smallMedium
                        Layout.preferredHeight: Kirigami.Units.iconSizes.smallMedium
                    }
                    PlasmaComponents3.Label {
                        text: i18n("Voice prompts")
                        elide: Text.ElideRight
                    }
                    PlasmaComponents3.Slider {
                        id: promptSlider
                        Layout.fillWidth: true
                        Layout.minimumWidth: Kirigami.Units.gridUnit * 6
                        from: 1; to: 16; stepSize: 1
                        value: hs.settings !== null && hs.settings.voice_volume ? hs.settings.voice_volume : 8
                        onMoved: promptCommit.restart()
                        PlasmaComponents3.ToolTip.text: i18n("Volume of the headset's spoken announcements (1 is the quietest; they cannot be turned off).")
                        PlasmaComponents3.ToolTip.visible: hovered
                    }
                    PlasmaComponents3.Label {
                        text: Math.round(promptSlider.value)
                        Layout.minimumWidth: Kirigami.Units.gridUnit
                        horizontalAlignment: Text.AlignRight
                    }
                    Timer {
                        id: promptCommit
                        interval: 400
                        onTriggered: hs.setVoiceVolume(promptSlider.value)
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    visible: hs.eq !== null
                    spacing: Kirigami.Units.largeSpacing
                    Kirigami.Icon {
                        source: "view-media-equalizer"
                        Layout.preferredWidth: Kirigami.Units.iconSizes.smallMedium
                        Layout.preferredHeight: Kirigami.Units.iconSizes.smallMedium
                    }
                    PlasmaComponents3.Label {
                        text: i18n("Equalizer")
                        elide: Text.ElideRight
                    }
                    PlasmaComponents3.ComboBox {
                        id: modeBox
                        Layout.fillWidth: true
                        Layout.minimumWidth: Kirigami.Units.gridUnit * 8
                        model: hs.eq !== null ? hs.eq.modes.map(m => ({ value: m.index, text: hs.modeText(m) })) : []
                        textRole: "text"
                        valueRole: "value"
                        currentIndex: hs.eq !== null ? indexOfValue(hs.eq.mode) : -1
                        onActivated: hs.setEqMode(currentValue)
                    }
                }
            }

            Item { Layout.fillHeight: true }

            // ---- actions
            Kirigami.Separator { Layout.fillWidth: true }
            RowLayout {
                Layout.fillWidth: true
                PlasmaComponents3.BusyIndicator {
                    visible: hs.busy
                    running: visible
                    Layout.preferredWidth: Kirigami.Units.iconSizes.smallMedium
                    Layout.preferredHeight: Kirigami.Units.iconSizes.smallMedium
                }
                Item { Layout.fillWidth: true }
                PlasmaComponents3.Button {
                    icon.name: "configure"
                    text: i18n("Headset settings…")
                    onClicked: root.openHeadsetSettings()
                }
            }
        }
    }
}
