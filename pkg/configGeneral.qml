/*
    SPDX-FileCopyrightText: 2026 mchosectl contributors
    SPDX-License-Identifier: MIT
*/

import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import org.kde.kirigami as Kirigami
import org.kde.kcmutils as KCM

KCM.SimpleKCM {
    property alias cfg_pollInterval: intervalBox.value
    property alias cfg_notifyPower: powerBox.checked
    property alias cfg_lowThreshold: lowBox.value
    property alias cfg_criticalThreshold: criticalBox.value
    property alias cfg_playSound: soundBox.checked
    property alias cfg_lowSound: lowSoundField.text
    property alias cfg_criticalSound: criticalSoundField.text
    property alias cfg_showPercent: showPercentBox.checked
    property alias cfg_hideWhenAbsent: hideBox.checked
    property alias cfg_command: commandField.text

    // Plasma 6 also passes the default values (cfg_<key>Default); declaring them
    // avoids "does not have a property called ..." warnings in the plasmashell log.
    property int cfg_pollIntervalDefault
    property bool cfg_notifyPowerDefault
    property int cfg_lowThresholdDefault
    property int cfg_criticalThresholdDefault
    property bool cfg_playSoundDefault
    property string cfg_lowSoundDefault
    property string cfg_criticalSoundDefault
    property bool cfg_showPercentDefault
    property bool cfg_hideWhenAbsentDefault
    property string cfg_commandDefault

    Kirigami.FormLayout {
        QQC2.SpinBox {
            id: intervalBox
            Kirigami.FormData.label: i18n("Check the headset every (seconds):")
            from: 2; to: 300
        }
        QQC2.CheckBox {
            id: powerBox
            text: i18n("Notify when the headset turns on or off")
        }

        Kirigami.Separator {
            Kirigami.FormData.isSection: true
            Kirigami.FormData.label: i18n("Battery warnings")
        }
        QQC2.SpinBox {
            id: lowBox
            Kirigami.FormData.label: i18n("Low battery warning (%):")
            from: 0; to: 100
        }
        QQC2.SpinBox {
            id: criticalBox
            Kirigami.FormData.label: i18n("Critical warning (%):")
            from: 0; to: lowBox.value   // never above the low warning
        }
        QQC2.CheckBox {
            id: soundBox
            Kirigami.FormData.label: i18n("Sound:")
            text: i18n("Play a sound with battery warnings")
        }
        QQC2.TextField {
            id: lowSoundField
            Kirigami.FormData.label: i18n("Low warning sound:")
            Layout.fillWidth: true
            enabled: soundBox.checked
            placeholderText: i18n("KDE default, or the full path of a sound file")
        }
        QQC2.TextField {
            id: criticalSoundField
            Kirigami.FormData.label: i18n("Critical warning sound:")
            Layout.fillWidth: true
            enabled: soundBox.checked
            placeholderText: i18n("KDE default, or the full path of a sound file")
        }

        Kirigami.Separator {
            Kirigami.FormData.isSection: true
            Kirigami.FormData.label: i18n("Appearance")
        }
        QQC2.CheckBox {
            id: showPercentBox
            Kirigami.FormData.label: i18n("Icon:")
            text: i18n("Show the percentage on the icon")
        }
        QQC2.CheckBox {
            id: hideBox
            text: i18n("Hide from the system tray when the dongle is unplugged")
        }

        Kirigami.Separator {
            Kirigami.FormData.isSection: true
            Kirigami.FormData.label: i18n("Advanced")
        }
        QQC2.TextField {
            id: commandField
            Kirigami.FormData.label: i18n("Backend command:")
            Layout.fillWidth: true
        }
    }
}
