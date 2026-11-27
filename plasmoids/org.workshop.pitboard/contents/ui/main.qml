// Pit board: a tray applet with core system information and the mouse battery.
//
// Tray icon: a mouse with a battery bar beside it (green / amber below 30 % / red below 15 %).
// Popup: CPU, GPU, memory, storage, network, devices and system sections.
//
// Cost: sensors only run while the popup is open (1 s). While closed, only the mouse battery
// is read, every 5 minutes (`mouseforge battery`). CPU model, IP address and the update count
// are read when the popup opens (updates at most every 10 minutes).
import QtQuick
import QtQuick.Layouts
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.components as PlasmaComponents
import org.kde.plasma.plasma5support as P5Support
import org.kde.kirigami as Kirigami
import org.kde.ksysguard.sensors as Sensors
import "shared"

PlasmoidItem {
    id: root

    WorkshopPalette { id: workshopPalette }

    // ---- mouse battery -----------------------------------------------------------------------
    property string mouseName: ""
    property int mouseBattery: -1      // -1 = unknown / no wireless mouse
    property bool mouseCharging: false
    readonly property color batteryColor: mouseBattery < 0 ? workshopPalette.dim
        : mouseBattery < 15 ? workshopPalette.danger
        : mouseBattery < 30 ? workshopPalette.warn : workshopPalette.ok

    toolTipMainText: i18n("Pit board")
    toolTipSubText: mouseBattery >= 0
        ? i18n("%1: %2 %%3", mouseName, mouseBattery, mouseCharging ? " ⚡" : "")
        : i18n("System information")
    Plasmoid.status: mouseBattery >= 0 && mouseBattery < 15 ? PlasmaCore.Types.NeedsAttentionStatus
                                                             : PlasmaCore.Types.ActiveStatus

    // ---- helper commands -------------------------------------------------------------------
    readonly property string batteryCmd: "\"$HOME/.local/bin/mouseforge\" battery 2>/dev/null"
    readonly property string infoCmd: "grep -m1 'model name' /proc/cpuinfo | cut -d: -f2; "
        + "ip -4 -o route get 1.1.1.1 2>/dev/null | sed -n 's/.* dev \\([^ ]*\\).* src \\([^ ]*\\).*/\\1 \\2/p'; "
        // mounted filesystems ksystemstats reports as disk/<uuid>
        + "findmnt -rn -o UUID -t btrfs,ext4,xfs,f2fs | sort -u | tr '\\n' ' '"
    readonly property string updatesCmd: "out=$(checkupdates 2>/dev/null); echo $?; printf '%s\\n' \"$out\" | grep -c ."

    property string cpuModel: ""
    property string netIface: ""
    property string netIp: ""
    property int updates: -1
    property double updatesAt: 0

    // Plasma's executable engine is shared by every widget: each run gets a unique " #tag".
    function run(cmd) {
        runner.connectSource(cmd + " #" + Date.now() + Math.floor(Math.random() * 1e6));
    }
    P5Support.DataSource {
        id: runner
        engine: "executable"
        connectedSources: []
        onNewData: (source, data) => {
            disconnectSource(source);
            const out = (data["stdout"] || "").trim();
            const src = source.replace(/ #\d+$/, "");
            if (src === root.batteryCmd) {
                // "Glorious Model D 2 PRO: 62%" or "...: 62% (charging)"
                const m = out.match(/^(.*):\s*(\d+)%( \(charging\))?/m);
                if (m) {
                    root.mouseName = m[1].replace(/ - .*$/, "");
                    root.mouseBattery = parseInt(m[2]);
                    root.mouseCharging = !!m[3];
                } else {
                    root.mouseBattery = -1;
                }
            } else if (src === root.infoCmd) {
                const lines = out.split("\n");
                root.cpuModel = (lines[0] || "").trim();
                const net = (lines[1] || "").split(" ");
                root.netIface = net[0] || "";
                root.netIp = net[1] || "";
                const uuids = (lines[2] || "").split(" ").filter(u => /^[0-9a-f-]{36}$/.test(u));
                if (uuids.length && JSON.stringify(uuids.map(u => "disk/" + u)) !== JSON.stringify(root.drives))
                    root.drives = uuids.map(u => "disk/" + u);
            } else if (src === root.updatesCmd) {
                const [rc, n] = out.split("\n").map(x => parseInt(x));
                if (rc === 0 || rc === 2) {
                    root.updates = rc === 2 ? 0 : (n || 0);
                    root.updatesAt = Date.now();
                }
            }
        }
    }
    Timer { // mouse battery: every 5 minutes, every 30 s while the popup is open
        interval: root.expanded ? 30000 : 300000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: root.run(root.batteryCmd)
    }
    onExpandedChanged: {
        if (!expanded)
            return;
        run(batteryCmd);
        run(infoCmd);
        if (Date.now() - updatesAt > 10 * 60 * 1000)
            run(updatesCmd);
    }

    // ---- sensors: only while the popup is open ------------------------------------------------
    component S: Sensors.Sensor {
        enabled: root.expanded
        updateRateLimit: 1000
    }
    S { id: cpuUse; sensorId: "cpu/all/usage" }
    S { id: cpuTemp; sensorId: "cpu/all/maximumTemperature" }
    S { id: cpuFreq; sensorId: "cpu/all/averageFrequency" }
    S { id: cpuMaxFreq; sensorId: "cpu/all/maximumFrequency" }
    S { id: gpuName; sensorId: "gpu/gpu0/name" }
    S { id: gpuUse; sensorId: "gpu/gpu0/usage" }
    S { id: gpuTemp; sensorId: "gpu/gpu0/temp2" }
    S { id: gpuFreq; sensorId: "gpu/gpu0/coreFrequency" }
    S { id: gpuPower; sensorId: "gpu/gpu0/power1" }
    S { id: vramUsed; sensorId: "gpu/gpu0/usedVram" }
    S { id: vramTotal; sensorId: "gpu/gpu0/totalVram" }
    S { id: vramPct; sensorId: "gpu/gpu0/usedPercent" }
    S { id: ramUsed; sensorId: "memory/physical/used" }
    S { id: ramTotal; sensorId: "memory/physical/total" }
    S { id: ramPct; sensorId: "memory/physical/usedPercent" }
    S { id: swapUsed; sensorId: "memory/swap/used" }
    S { id: swapTotal; sensorId: "memory/swap/total" }
    S { id: swapPct; sensorId: "memory/swap/usedPercent" }
    S { id: down; sensorId: "network/all/download" }
    S { id: up; sensorId: "network/all/upload" }
    S { id: kernel; sensorId: "os/kernel/prettyName" }
    S { id: plasma; sensorId: "os/plasma/plasmaVersion" }
    S { id: uptime; sensorId: "os/system/uptime"; updateRateLimit: 30000 }
    S { id: host; sensorId: "os/system/hostname" }

    // drives: disk/<uuid> for each mounted filesystem (filled in by infoCmd)
    property var drives: []

    function fmtUptime(s) {
        s = Math.floor(s || 0);
        const d = Math.floor(s / 86400), h = Math.floor(s % 86400 / 3600), m = Math.floor(s % 3600 / 60);
        return (d ? d + "d " : "") + h + "h " + m + "m";
    }
    function ghz(mhz) {
        return mhz ? (mhz / 1000).toFixed(2) + " GHz" : "—";
    }

    // ---- tray icon -------------------------------------------------------------------------------
    compactRepresentation: MouseArea {
        hoverEnabled: true
        onClicked: root.expanded = !root.expanded
        // the mouse glyph is narrow, so it takes the full icon size and the battery bar sits in
        // the empty space on its right
        Kirigami.Icon {
            id: mouseIcon
            anchors.centerIn: parent
            anchors.horizontalCenterOffset: root.mouseBattery >= 0 ? -Math.round(width * 0.14) : 0
            width: Math.min(parent.width, parent.height)
            height: width
            source: "input-mouse"
            isMask: true
            color: root.mouseBattery >= 0 && root.mouseBattery < 30 ? root.batteryColor : workshopPalette.panelInk
            active: parent.containsMouse
        }
        Rectangle { // battery
            visible: root.mouseBattery >= 0
            anchors.verticalCenter: parent.verticalCenter
            x: Math.round(mouseIcon.x + mouseIcon.width * 0.74)
            width: Math.max(5, Math.round(mouseIcon.width * 0.24))
            height: Math.round(mouseIcon.height * 0.78)
            radius: 2
            color: "transparent"
            border.color: workshopPalette.panelInk
            border.width: 1
            Rectangle {
                anchors.bottom: parent.bottom
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.bottomMargin: 2
                width: parent.width - 4
                height: Math.max(1, (parent.height - 4) * root.mouseBattery / 100)
                radius: 1
                color: root.batteryColor
            }
        }
    }

    // ---- popup -----------------------------------------------------------------------------------
    component Header: PlasmaComponents.Label {
        Layout.fillWidth: true
        Layout.topMargin: Kirigami.Units.smallSpacing
        font.bold: true
        font.capitalization: Font.AllUppercase
        font.letterSpacing: 1.5
        font.pixelSize: Kirigami.Theme.smallFont.pixelSize
        color: workshopPalette.accent
    }
    component Row2: RowLayout {
        property string label
        property string value
        property real pct: -1   // >= 0 draws a bar under the value
        Layout.fillWidth: true
        spacing: Kirigami.Units.largeSpacing
        PlasmaComponents.Label {
            text: parent.label
            opacity: 0.7
            Layout.preferredWidth: Kirigami.Units.gridUnit * 6
            elide: Text.ElideRight
        }
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 2
            PlasmaComponents.Label {
                Layout.fillWidth: true
                text: parent.parent.value
                horizontalAlignment: Text.AlignRight
                font.features: { "tnum": 1 }
                elide: Text.ElideLeft
            }
            Rectangle {
                visible: parent.parent.pct >= 0
                Layout.fillWidth: true
                Layout.preferredHeight: 3
                radius: 1.5
                color: Qt.rgba(workshopPalette.panelInk.r, workshopPalette.panelInk.g, workshopPalette.panelInk.b, 0.15)
                Rectangle {
                    width: parent.width * Math.max(0, Math.min(1, parent.parent.parent.pct / 100))
                    height: parent.height
                    radius: parent.radius
                    color: parent.parent.parent.pct >= 90 ? workshopPalette.danger
                         : parent.parent.parent.pct >= 75 ? workshopPalette.warn : workshopPalette.accent
                    Behavior on width { NumberAnimation { duration: 300 } }
                }
            }
        }
    }

    fullRepresentation: PlasmaComponents.ScrollView {
        Layout.preferredWidth: Kirigami.Units.gridUnit * 22
        Layout.preferredHeight: Math.min(body.implicitHeight + Kirigami.Units.largeSpacing * 2, Kirigami.Units.gridUnit * 34)
        Layout.minimumWidth: Kirigami.Units.gridUnit * 18

        ColumnLayout {
            id: body
            width: parent.width
            spacing: Kirigami.Units.smallSpacing

            Header { text: i18n("CPU") }
            Row2 { label: i18n("Model"); value: root.cpuModel.replace(/ \d+-Core Processor$/, "") || "—" }
            Row2 { label: i18n("Load"); value: Math.round(cpuUse.value || 0) + " %"; pct: cpuUse.value || 0 }
            Row2 { label: i18n("Temperature"); value: Math.round(cpuTemp.value || 0) + " °C" }
            Row2 { label: i18n("Clock"); value: ghz(cpuFreq.value) + "  (max " + ghz(cpuMaxFreq.value) + ")" }

            Header { text: i18n("GPU") }
            Row2 { label: i18n("Model"); value: (gpuName.value || "—").toString().replace(/^Navi \d+ \[(.*)\]$/, "$1") }
            Row2 { label: i18n("Load"); value: Math.round(gpuUse.value || 0) + " %"; pct: gpuUse.value || 0 }
            Row2 { label: i18n("Junction"); value: Math.round(gpuTemp.value || 0) + " °C" }
            Row2 { label: i18n("VRAM"); value: vramUsed.formattedValue + " / " + vramTotal.formattedValue; pct: vramPct.value || 0 }
            Row2 { label: i18n("Clock · power"); value: (gpuFreq.value ? gpuFreq.formattedValue : "—") + "  ·  " + (gpuPower.value ? gpuPower.formattedValue : "—") }

            Header { text: i18n("Memory") }
            Row2 { label: i18n("RAM"); value: ramUsed.formattedValue + " / " + ramTotal.formattedValue; pct: ramPct.value || 0 }
            Row2 { label: i18n("Swap"); value: swapUsed.formattedValue + " / " + swapTotal.formattedValue; pct: swapPct.value || 0 }

            Header { text: i18n("Storage") }
            Repeater {
                model: root.drives
                delegate: Row2 {
                    required property string modelData
                    Sensors.Sensor { id: dName; sensorId: modelData + "/name"; enabled: root.expanded; updateRateLimit: 30000 }
                    Sensors.Sensor { id: dFree; sensorId: modelData + "/free"; enabled: root.expanded; updateRateLimit: 30000 }
                    Sensors.Sensor { id: dTotal; sensorId: modelData + "/total"; enabled: root.expanded; updateRateLimit: 30000 }
                    Sensors.Sensor { id: dPct; sensorId: modelData + "/usedPercent"; enabled: root.expanded; updateRateLimit: 30000 }
                    label: dName.value || modelData.slice(5, 13)
                    value: dFree.formattedValue + " " + i18n("free of") + " " + dTotal.formattedValue
                    pct: dPct.value || 0
                }
            }

            Header { text: i18n("Network") }
            Row2 { label: i18n("Down · up"); value: down.formattedValue + "  ·  " + up.formattedValue }
            Row2 { label: root.netIface || i18n("Address"); value: root.netIp || "—" }

            Header { text: i18n("Devices") }
            Row2 {
                label: i18n("Mouse")
                value: root.mouseBattery >= 0
                    ? root.mouseName + "  " + root.mouseBattery + " %" + (root.mouseCharging ? " ⚡" : "")
                    : i18n("no wireless mouse found")
                pct: root.mouseBattery
            }

            Header { text: i18n("System") }
            Row2 { label: i18n("Host"); value: (host.value || "—").toString() }
            Row2 { label: i18n("Uptime"); value: fmtUptime(uptime.value) }
            Row2 { label: i18n("Kernel"); value: (kernel.value || "—").toString().replace(/^Linux /, "") }
            Row2 { label: i18n("Plasma"); value: (plasma.value || "—").toString() }
            Row2 { label: i18n("Updates"); value: root.updates < 0 ? i18n("checking…") : i18np("%1 pending", "%1 pending", root.updates) }
        }
    }
}
