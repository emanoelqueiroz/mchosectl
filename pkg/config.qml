/*
    SPDX-FileCopyrightText: 2026 mchosectl contributors
    SPDX-License-Identifier: MIT
*/

import QtQuick
import org.kde.plasma.configuration

ConfigModel {
    ConfigCategory {
        name: i18nc("@title settings page", "Headset")
        icon: "mchosectl"
        source: "configHeadset.qml"
    }
    ConfigCategory {
        name: i18nc("@title settings page", "Widget")
        icon: "preferences-desktop-plasma"
        source: "configGeneral.qml"
    }
}
