/*
    SPDX-FileCopyrightText: 2026 mchosectl contributors
    SPDX-License-Identifier: MIT
*/

import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import org.kde.kirigami as Kirigami
import org.kde.kcmutils as KCM

// "Headset" settings page. Everything here is stored in the headset itself and
// applied immediately; the dialog's Apply/OK buttons are not involved.
KCM.SimpleKCM {
    id: page

    // Plasma passes every config key to every page; declare them to avoid log warnings.
    property string cfg_command
    property int cfg_pollInterval
    property int cfg_lowThreshold
    property int cfg_criticalThreshold
    property bool cfg_playSound
    property string cfg_lowSound
    property string cfg_criticalSound
    property bool cfg_notifyPower
    property bool cfg_showPercent
    property bool cfg_hideWhenAbsent
    property string cfg_commandDefault
    property int cfg_pollIntervalDefault
    property int cfg_lowThresholdDefault
    property int cfg_criticalThresholdDefault
    property bool cfg_playSoundDefault
    property string cfg_lowSoundDefault
    property string cfg_criticalSoundDefault
    property bool cfg_notifyPowerDefault
    property bool cfg_showPercentDefault
    property bool cfg_hideWhenAbsentDefault

    readonly property var autoOffChoices: [0, 10, 15, 20, 30, 60, 90, 120]

    HeadsetBackend {
        id: hs
        command: page.cfg_command.replace(/\s+--json\s*$/, "")
        Component.onCompleted: reload()
    }

    // After every read, show what the headset actually has (user interaction
    // breaks the controls' original bindings).
    Connections {
        target: hs
        function onSettingsChanged() {
            if (hs.settings === null)
                return;
            if (hs.settings.voice_volume)
                volumeSlider.value = hs.settings.voice_volume;
            Qt.callLater(() => {
                autoOffBox.currentIndex = autoOffBox.indexOfValue(autoOffBox.current);
                if (hs.eq !== null)
                    modeBox.currentIndex = modeBox.indexOfValue(hs.eq.mode);
            });
        }
    }

    // Pending EQ edit, written to the headset shortly after the user stops dragging.
    property var pendingGains: []
    Timer {
        id: gainCommit
        interval: 500
        onTriggered: hs.setEqGains(page.pendingGains)
    }

    header: ColumnLayout {
        spacing: 0
        Kirigami.InlineMessage {
            Layout.fillWidth: true
            visible: hs.error.length > 0 && !hs.busy
            type: Kirigami.MessageType.Warning
            text: hs.error
            actions: [
                Kirigami.Action {
                    icon.name: "view-refresh"
                    text: i18n("Try again")
                    onTriggered: hs.reload()
                }
            ]
        }
        QQC2.ProgressBar {
            Layout.fillWidth: true
            visible: hs.busy
            indeterminate: true
        }
    }

    Kirigami.FormLayout {
        enabled: hs.settings !== null && !hs.busy

        // ---------------------------------------------------------- voice prompts
        Kirigami.Separator {
            Kirigami.FormData.isSection: true
            Kirigami.FormData.label: i18n("Voice prompts")
        }
        RowLayout {
            Kirigami.FormData.label: i18n("Prompt volume:")
            QQC2.Slider {
                id: volumeSlider
                Layout.preferredWidth: Kirigami.Units.gridUnit * 12
                from: 1; to: 16; stepSize: 1
                value: hs.settings !== null && hs.settings.voice_volume ? hs.settings.voice_volume : 8
                onMoved: volumeCommit.restart()
            }
            QQC2.Label { text: Math.round(volumeSlider.value) }
            Timer {
                id: volumeCommit
                interval: 400
                onTriggered: hs.setVoiceVolume(volumeSlider.value)
            }
        }
        QQC2.Label {
            Layout.fillWidth: true
            Layout.maximumWidth: Kirigami.Units.gridUnit * 22
            text: i18n("This headset cannot turn its voice prompts off; 1 is the quietest. MCHOSE offers firmware with English prompts on its <a href=\"%1\">update page</a>.",
                       "https://cdn.mchose.com.cn/OTA/PC/prod/index.html#/?foreign=1")
            textFormat: Text.StyledText
            wrapMode: Text.Wrap
            font: Kirigami.Theme.smallFont
            opacity: 0.8
            onLinkActivated: link => Qt.openUrlExternally(link)
            HoverHandler { cursorShape: parent.hoveredLink ? Qt.PointingHandCursor : Qt.ArrowCursor }
        }

        // ------------------------------------------------------------------ power
        Kirigami.Separator {
            Kirigami.FormData.isSection: true
            Kirigami.FormData.label: i18n("Power")
        }
        QQC2.ComboBox {
            id: autoOffBox
            Kirigami.FormData.label: i18n("Turn off after:")
            readonly property int current: hs.settings !== null && hs.settings.auto_off_minutes !== null
                                           ? hs.settings.auto_off_minutes : -1
            model: {
                let vals = page.autoOffChoices.slice();
                if (current >= 0 && vals.indexOf(current) < 0) {
                    vals.push(current);
                    vals.sort((x, y) => x - y);
                }
                return vals.map(v => ({
                    value: v,
                    text: v === 0 ? i18nc("@item:inlistbox auto power-off", "Never")
                                  : i18np("%1 minute", "%1 minutes", v)
                }));
            }
            textRole: "text"
            valueRole: "value"
            currentIndex: indexOfValue(current)
            onActivated: hs.setAutoOff(currentValue)
        }

        // -------------------------------------------------------------- equalizer
        Kirigami.Separator {
            Kirigami.FormData.isSection: true
            Kirigami.FormData.label: i18n("Equalizer")
        }
        QQC2.Label {
            visible: hs.settings !== null && hs.eq === null
            text: i18n("This headset did not report an equalizer.")
            opacity: 0.7
        }
        RowLayout {
            visible: hs.eq !== null && !renameRow.visible
            Kirigami.FormData.label: i18n("Mode:")
            QQC2.ComboBox {
                id: modeBox
                Layout.preferredWidth: Kirigami.Units.gridUnit * 16
                model: hs.eq !== null ? hs.eq.modes.map(m => ({ value: m.index, text: hs.modeText(m), original: m.name })) : []
                textRole: "text"
                valueRole: "value"
                currentIndex: hs.eq !== null ? indexOfValue(hs.eq.mode) : -1
                onActivated: hs.setEqMode(currentValue)
                // the name stored in the headset, when it was translated for display
                QQC2.ToolTip.visible: hovered && hs.eq !== null && currentIndex >= 0
                                      && model[currentIndex].original !== hs.modeName(hs.eq.modes[currentIndex])
                QQC2.ToolTip.text: hs.eq !== null && currentIndex >= 0
                                   ? i18n("Name stored in the headset: %1", model[currentIndex].original) : ""
            }
            QQC2.Button {
                icon.name: "edit-rename"
                text: i18n("Rename…")
                onClicked: {
                    nameField.text = hs.eq !== null ? hs.modeName(hs.eq.modes[hs.eq.mode]) : "";
                    renameRow.visible = true;
                    nameField.forceActiveFocus();
                    nameField.selectAll();
                }
            }
        }
        RowLayout {
            id: renameRow
            visible: false
            Kirigami.FormData.label: i18n("Mode name:")
            QQC2.TextField {
                id: nameField
                Layout.preferredWidth: Kirigami.Units.gridUnit * 16
                maximumLength: 40
                placeholderText: i18n("e.g. Games, Music…")
                onAccepted: saveName.clicked()
            }
            QQC2.Button {
                id: saveName
                icon.name: "dialog-ok-apply"
                text: i18n("Save")
                enabled: nameField.text.trim().length > 0
                onClicked: {
                    hs.renameEqMode(nameField.text.trim());
                    renameRow.visible = false;
                }
            }
            QQC2.Button {
                icon.name: "dialog-cancel"
                text: i18n("Cancel")
                onClicked: renameRow.visible = false
            }
        }

        // One vertical slider per band, as the headset reports them.
        RowLayout {
            visible: hs.eq !== null && hs.eq.bands.length > 0
            Kirigami.FormData.label: i18n("Bands (dB):")
            spacing: Kirigami.Units.smallSpacing

            Repeater {
                id: bands
                model: hs.eq !== null ? hs.eq.bands : []
                delegate: ColumnLayout {
                    required property var modelData
                    required property int index
                    spacing: Kirigami.Units.smallSpacing

                    QQC2.Label {
                        Layout.alignment: Qt.AlignHCenter
                        text: (bandSlider.value > 0 ? "+" : "") + bandSlider.value.toFixed(1)
                        font: Kirigami.Theme.smallFont
                    }
                    QQC2.Slider {
                        id: bandSlider
                        Layout.alignment: Qt.AlignHCenter
                        Layout.preferredHeight: Kirigami.Units.gridUnit * 9
                        orientation: Qt.Vertical
                        from: -12; to: 12; stepSize: 0.5
                        value: modelData.gain
                        enabled: modelData.enabled !== false
                        onMoved: {
                            const g = hs.eq.bands.map(b => b.gain);
                            for (let i = 0; i < bands.count; ++i) {
                                const item = bands.itemAt(i);
                                if (item)
                                    g[i] = item.gain;
                            }
                            page.pendingGains = g;
                            gainCommit.restart();
                        }
                    }
                    readonly property real gain: bandSlider.value
                    QQC2.Label {
                        Layout.alignment: Qt.AlignHCenter
                        text: hs.frequencyText(modelData.fc)
                        font: Kirigami.Theme.smallFont
                        opacity: 0.8
                    }
                }
            }
        }

        RowLayout {
            visible: hs.eq !== null
            QQC2.Button {
                icon.name: "zoom-fit-width"
                text: i18n("Flat")
                QQC2.ToolTip.text: i18n("Set every band to 0 dB")
                QQC2.ToolTip.visible: hovered
                onClicked: hs.setEqGains(hs.eq.bands.map(() => 0))
            }
            QQC2.Button {
                icon.name: "edit-reset"
                text: i18n("Restore mode")
                QQC2.ToolTip.text: i18n("Restore this mode to the factory settings")
                QQC2.ToolTip.visible: hovered
                onClicked: hs.resetEqMode()
            }
        }

        Item { Kirigami.FormData.isSection: true }
        QQC2.Label {
            Layout.fillWidth: true
            Layout.maximumWidth: Kirigami.Units.gridUnit * 22
            text: i18n("These settings are saved in the headset right away, so they also work on your phone or any other computer.")
            wrapMode: Text.Wrap
            font: Kirigami.Theme.smallFont
            opacity: 0.7
        }
    }
}
