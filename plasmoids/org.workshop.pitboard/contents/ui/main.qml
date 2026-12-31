// Pit board: the tray's quick panel.
//
// Tray icon: a mouse with a battery bar beside it (green / amber below 30 % / red below 15 %).
// Popup (rounded, in the theme's colours):
//   - quick toggles (workshop-controls): Do not disturb, night light, mic, audio output
//   - the latest notifications (Plasma's history model), with a page for all and Clear
//   - your most-used apps (from the launcher's usage, `workshop-launcher top`)
//   - shortcuts: Settings, Files, Terminal, All apps, Theme, Wallpaper, Screenshot, Lock
//   - Theme: switch theme in place;  Wallpaper: pick from the current theme's folder
//   - Power: Restart / Shut down, each confirmed on a centred card (workshop-launcher power)
//   - Bar blur slider (workshop-theme blur 0-15)
// Warm the main page at startup. While closed only battery checks repeat (every 5 minutes).
import QtQuick
import QtQuick.Layouts
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.components as PlasmaComponents
import org.kde.kirigami as Kirigami
import org.kde.notificationmanager as NotificationManager
import org.kde.plasma.private.volume as PA
import "shared"

PlasmoidItem {
    id: root

    // Have Plasma build the controls before the first click, including after a long idle.
    preloadFullRepresentation: true
    WorkshopPalette { id: workshopPalette }

    // ---- device batteries (workshop-batteries: mouse, headset, controller, phone...) -----------
    // The bar button shows the lowest one; the panel lists them all.
    property var devices: []
    property string mouseName: ""      // the lowest device's name, level and charging state
    property int mouseBattery: -1      // -1 = no device with a battery
    property bool mouseCharging: false
    readonly property color batteryColor: mouseBattery < 0 ? workshopPalette.dim
        : mouseBattery < 15 ? workshopPalette.danger
        : mouseBattery < 30 ? workshopPalette.warn : workshopPalette.ok

    toolTipMainText: i18n("Quick panel")
    toolTipSubText: devices.length
        ? devices.map(d => d.name + ": " + d.percent + " %" + (d.charging ? " ⚡" : "")).join("\n")
        : i18n("Apps, settings, theme and wallpaper")
    Plasmoid.status: mouseBattery >= 0 && mouseBattery < 15 ? PlasmaCore.Types.NeedsAttentionStatus
                                                             : PlasmaCore.Types.ActiveStatus

    // ---- helper commands -------------------------------------------------------------------
    readonly property string bin: "\"$HOME/.local/bin/"
    readonly property string batteryCmd: bin + "workshop-batteries\" 2>/dev/null"
    // never stuck: a theme switch that doesn't report back (killed, or Plasma restarted around it) frees
    // the panel after a while
    Timer {
        id: busyGuard
        interval: 90000
        onTriggered: { root.busy = false; root.run(root.themeCmd); }
    }
    onBusyChanged: busy ? busyGuard.restart() : busyGuard.stop()
    readonly property string topCmd: bin + "workshop-launcher\" top 8"
    readonly property string themeCmd: "cat \"$HOME/.config/workshop/theme\" 2>/dev/null"
    property int barBlur: 0

    property var topApps: []
    property var displays: []
    property string theme: ""
    property string page: "main"      // main | themes | wallpapers | notifications | outputs | inputs | mixer | settings

    // ---- sound (Plasma's own audio module: live, no polling) ------------------------------------
    readonly property int normalVolume: 65536   // 100 %
    PA.SinkInputModel { id: paStreams }
    PA.SourceModel { id: paSources }
    function appName(o) {
        if (!o) return "";
        const p = o.properties || {};
        return p["application.name"] || (o.client ? o.client.name : "") || o.name;
    }
    function appIcon(o) {
        const p = (o && o.properties) || {};
        return p["application.icon_name"] || (p["application.process.binary"] || appName(o)).toLowerCase();
    }
    // pages open from the main page (or from each other); back goes one page up, and the main
    // page is the top: it has no back arrow
    property var pageStack: []
    function goTo(p) {
        pageStack = pageStack.concat([page]);
        page = p;
        // These pages don't need to be refreshed on every main panel click.
        if (p === "settings")
            run(settingsCmd);   // includes the bar blur
        if (p === "themes" || p === "wallpapers")
            run(listCmd);
    }
    function goBack() {
        if (!pageStack.length) {
            page = "main";
            return;
        }
        page = pageStack[pageStack.length - 1];
        pageStack = pageStack.slice(0, -1);
    }

    // ---- Workshop settings (workshop-settings) ------------------------------------------------
    readonly property string settingsCmd: bin + "workshop-settings\""
    property var settings: ({ barBlur: 0, live: true, liveStrength: 100, pauseOnMaximized: true, liveMusic: true, focusMinutes: 25, corners: {}, games: [], potd: false, potdTitle: "", style: "theme",
                              launcherFolder: "recent", popupAnimations: true, autoTheme: false, loginCheck: true,
                              gameModeAuto: true, gameModeGauges: false })
    function setSetting(key, value) {
        const s = Object.assign({}, settings);
        s[key] = value;
        settings = s;                     // show it at once
        run(settingsCmd + " " + key + " " + (value === true ? "on" : value === false ? "off" : value));
    }

    // ---- quick toggles (workshop-controls) ------------------------------------------------------
    readonly property string ctlCmd: bin + "workshop-controls\" state"
    // game mode (workshop-gamemode)
    readonly property string gmCmd: bin + "workshop-gamemode\" status"
    property var gm: ({ on: false, auto: true, byAuto: false })
    property var ctl: ({ dnd: false, night: false, mic_muted: false, sinks: [], awake: { on: false }, focus: { on: false, left: 0 } })
    // the focus countdown, ticking while the panel is open
    property double focusEnds: 0
    readonly property int focusMinLeft: Math.max(0, Math.ceil((focusEnds - nowMs) / 60000))
    property double nowMs: Date.now()
    Timer { interval: 15000; running: root.expanded && root.ctl.focus && root.ctl.focus.on; repeat: true; onTriggered: root.nowMs = Date.now() }
    onCtlChanged: { nowMs = Date.now(); focusEnds = (ctl.focus && ctl.focus.on) ? nowMs + ctl.focus.left * 1000 : 0; }
    readonly property var currentSink: (ctl.sinks || []).find(s => s.default) || null
    function control(args) {
        run(bin + "workshop-controls\" " + args);
    }

    // ---- notification history (Plasma's own model) ----------------------------------------------
    NotificationManager.Notifications {
        id: notifs
        showExpired: true
        showDismissed: true
        showJobs: false
        groupMode: NotificationManager.Notifications.GroupDisabled
        sortMode: NotificationManager.Notifications.SortByDate
    }
    // The bar shows only the theme and wallpaper switchers, this panel and the tray's arrow. Plasma's
    // notifications applet joins the tray as soon as a notification is unread (an empty slot
    // beside the arrow), so each notification is marked read as it arrives; it stays in the list
    // below and in the history. Both bars' panels do this: it is harmless to repeat.
    function markNotificationsRead() {
        for (let i = 0; i < notifs.count; i++) {
            const idx = notifs.index(i, 0);
            if (!notifs.data(idx, NotificationManager.Notifications.ReadRole))
                notifs.setData(idx, true, NotificationManager.Notifications.ReadRole);
        }
    }
    Connections {
        target: notifs
        function onRowsInserted() { Qt.callLater(root.markNotificationsRead); }
        function onCountChanged() { Qt.callLater(root.markNotificationsRead); }
    }
    Timer {   // and once at start (anything already waiting), after the model has loaded
        interval: 2500
        running: true
        onTriggered: root.markNotificationsRead()
    }
    property string deleting: ""   // the theme the delete × is asking about

    // the notification centre at the screen edge (NotificationCentre.qml), made when first opened
    Loader {
        id: centre
        active: false
        source: "NotificationCentre.qml"
        onLoaded: {
            item.model = notifs;
            item.muteApp.connect(entry => {
                if (/^[A-Za-z0-9._-]+$/.test(entry))
                    root.run("kwriteconfig6 --file plasmanotifyrc --group Applications --group " + entry + " --key ShowPopups false; kwriteconfig6 --file plasmanotifyrc --group Applications --group " + entry + " --key ShowInHistory false");
            });
            item.square = Qt.binding(() => workshopPalette.terminal);
        }
    }
    Connections {   // Meta+N (the widget's global shortcut) opens the centre
        target: Plasmoid
        function onActivated() { root.openCentre(0); }
    }
    function openCentre(row) {
        root.expanded = false;
        centre.active = true;
        if (centre.item)
            centre.item.show_(row);
    }
    function plainText(html) {   // a notification's markup as text ("&quot;" and the like decoded)
        return String(html || "").replace(/<br\s*\/?>/gi, "\n").replace(/<[^>]*>/g, "")
            .replace(/&lt;/g, "<").replace(/&gt;/g, ">").replace(/&quot;/g, "\"").replace(/&apos;/g, "'").replace(/&amp;/g, "&");
    }
    function clearNotifications() {
        notifs.clear(NotificationManager.Notifications.ClearExpired);
        for (let i = notifs.count - 1; i >= 0; i--)
            notifs.close(notifs.index(i, 0));
    }
    function ago(d) {
        if (!d)
            return "";
        const m = Math.floor((Date.now() - d.getTime()) / 60000);
        if (m < 1) return i18n("now");
        if (m < 60) return i18n("%1 min", m);
        const h = Math.floor(m / 60);
        if (h < 24) return i18n("%1 h", h);
        return Qt.formatDate(d, "d MMM");
    }
    property bool busy: false

    // every theme in presets/themes (workshop-theme list --json), so a new theme shows up by
    // itself; this built-in list only fills the moment before the first read
    readonly property string listCmd: "\"$HOME/.local/bin/workshop-theme\" list --json"
    property var themes: [
        { name: "graphite", title: "Graphite", color: "#2b2d31", ring: "#e6e7ea", base: "#141518", accent: "#d4d7dd" },
        { name: "mist", title: "Mist", color: "#eceef1", ring: "#5b5f66", base: "#eceef1", accent: "#2b2e34" },
        { name: "midnight", title: "Midnight", color: "#1f2d4a", ring: "#7aa2f7", base: "#0f1522", accent: "#7aa2f7" },
        { name: "crimson", title: "Crimson", color: "#5a0f1a", ring: "#ef3e55", base: "#22090d", accent: "#ef3e55" },
        { name: "forest", title: "Forest", color: "#1b3326", ring: "#5fbf8a", base: "#101814", accent: "#5fbf8a" },
        { name: "lightning", title: "Lightning", color: "#13243b", ring: "#f0a830", base: "#0a1626", accent: "#f0a830" },
        { name: "amethyst", title: "Amethyst", color: "#2a1440", ring: "#c45ce6", base: "#150a21", accent: "#c45ce6" },
        { name: "xp", title: "XP", color: "#2459d6", ring: "#5cbd47", base: "#2459d6", accent: "#5cbd47" },
    ]
    function titleOf(n) {
        const t = themes.find(t => t.name === n);
        return t ? t.title : n;
    }

    function shq(s) {
        return "'" + String(s).replace(/'/g, "'\\''") + "'";
    }
    // Do not tear down buttons between a press and its release when a refresh
    // returns the same rows. Keep the last good data if a helper fails.
    function changed(previous, next) {
        return JSON.stringify(previous) !== JSON.stringify(next);
    }
    function run(cmd) {
        runner.run(cmd);
    }
    CommandRunner {
        id: runner
        onFinished: (src, data) => {
            const out = (data["stdout"] || "").trim();
            if (src === root.listCmd) {
                // Keep the existing buttons when the list hasn't changed.
                try {
                    const list = JSON.parse(data["stdout"]);
                    if (list.length && JSON.stringify(list) !== JSON.stringify(root.themes))
                        root.themes = list;
                } catch (e) {}
            } else if (src === root.batteryCmd) {
                // {"devices": [{name, kind, percent, charging}]}, lowest first
                try {
                    const devices = JSON.parse(out).devices;
                    if (Array.isArray(devices) && root.changed(root.devices, devices))
                        root.devices = devices;
                } catch (e) {}
                const low = root.devices[0];
                root.mouseName = low ? low.name : "";
                root.mouseBattery = low ? low.percent : -1;
                root.mouseCharging = low ? low.charging : false;
                // nothing yet (at login the mouse's receiver and the services that report the
                // others can take a while to come up): ask again soon instead of in 5 minutes
                if (!low && batteryRetry.tries < 8)
                    batteryRetry.start();
                else if (low)
                    batteryRetry.tries = 8;   // found: back to the 5-minute rhythm
            } else if (src === root.topCmd) {
                try {
                    const apps = JSON.parse(out);
                    if (Array.isArray(apps) && root.changed(root.topApps, apps))
                        root.topApps = apps;
                } catch (e) {}
            } else if (src === root.themeCmd) {
                root.theme = out;
            } else if (src === root.gmCmd) {
                try { root.gm = JSON.parse(out); } catch (e) {}
            } else if (src.indexOf("workshop-gamemode\" ") >= 0) {
                root.run(root.gmCmd);
                root.run(root.ctlCmd);   // game mode turns Do Not Disturb on / back
            } else if (src === root.ctlCmd) {
                try {
                    const state = JSON.parse(out);
                    if (root.changed(root.displays, state.displays || []))
                        root.displays = state.displays || [];
                    if (root.changed(root.ctl, state))
                        root.ctl = state;
                } catch (e) {}
            } else if (src.indexOf("workshop-controls\" ") >= 0) {
                root.run(root.ctlCmd);
                root.run(root.gmCmd);   // a toggle finished: read the new state
            } else if (src === root.settingsCmd) {
                try { root.settings = JSON.parse(out); root.barBlur = root.settings.barBlur; } catch (e) {}
            } else if (src.indexOf("workshop-settings\" ") >= 0) {
                root.run(root.settingsCmd);   // a change finished: read back the real state
            } else if (src.indexOf("workshop-theme\" ") >= 0) {
                root.busy = false;
                if (src.indexOf(" delete ") >= 0) {   // a theme was deleted (or refused): the list as it is now
                    root.deleting = "";
                    root.run(root.listCmd);
                }
                root.run(root.themeCmd);
            }
        }
    }
    // the theme, for the tray icon's look (XP: full colour); re-read when workshop-theme
    // bumps the stamp, and at start
    readonly property bool colourIcon: workshopPalette.colourIcons || theme === "xp"
    Connections {   // a theme switch (the colour scheme changed): read the theme again
        target: workshopPalette
        function onThemeFilesChanged() { root.run(root.themeCmd); }
    }
    Component.onCompleted: {
        run(themeCmd);
        run(topCmd);
        run(ctlCmd);
        run(gmCmd);
    }

    // Workshop notification popups (NotificationStyler.qml). Loaded once the tray's notifications
    // applet is up (its module only exists then); tried again a few times if not yet.
    Loader {
        id: notificationStyler
        active: false
        onLoaded: item.square = Qt.binding(() => workshopPalette.terminal)
    }
    Timer {
        property int tries: 0
        interval: 4000
        running: true
        repeat: true
        onTriggered: {
            if (notificationStyler.status === Loader.Ready || ++tries > 6) {
                stop();
                return;
            }
            notificationStyler.source = "";
            notificationStyler.source = Qt.resolvedUrl("NotificationStyler.qml");
            notificationStyler.active = true;
        }
    }

    Timer {
        id: batteryRetry
        property int tries: 0
        interval: 15000
        onTriggered: { tries++; root.run(root.batteryCmd); }
    }
    Timer { // mouse battery: every 5 minutes
        interval: 300000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: root.run(root.batteryCmd)
    }
    onExpandedChanged: {
        if (!root.expanded)
            return;
        root.page = "main";
        root.pageStack = [];
        // Render the populated main page first. A rapid close/reopen shares
        // the pending refresh. Batteries and theme already have their own updates.
        refresh.restart();
    }
    Timer {
        id: refresh
        interval: 32
        onTriggered: {
            if (!root.expanded)
                return;
            root.run(root.ctlCmd);
            root.run(root.gmCmd);
            root.run(root.topCmd);
        }
    }

    function launchApp(id) {
        run(bin + "workshop-launcher\" launch " + shq(id));
        root.expanded = false;
    }
    function runAndClose(cmd) {
        run(cmd);
        root.expanded = false;
    }

    // ---- tray icon -------------------------------------------------------------------------------
    compactRepresentation: MouseArea {
        id: button
        // on the bar itself (not in the tray): the same side padding as the theme and wallpaper
        // buttons, and as wide as the icon plus the battery bar, so the bar never runs into the
        // tray next to it (whole pixels: no seam)
        readonly property int iconSize: Kirigami.Units.iconSizes.smallMedium
        readonly property int sidePad: Math.round(iconSize * 0.175)
        Layout.minimumWidth: content.width + 2 * sidePad
        Layout.preferredWidth: Layout.minimumWidth
        Layout.maximumWidth: Layout.minimumWidth
        hoverEnabled: true
        onClicked: root.expanded = !root.expanded
        // what the panel is (quick controls: two toggle switches), and the wireless mouse's battery
        // as a small level bar on its right
        Row {
            id: content
            anchors.centerIn: parent
            spacing: Math.round(Kirigami.Units.smallSpacing * 0.75)
            Item {
                width: button.iconSize
                height: button.iconSize
                anchors.verticalCenter: parent.verticalCenter
                Kirigami.Icon {
                    visible: !root.colourIcon
                    anchors.fill: parent
                    source: root.wi("controls")
                    isMask: true
                    color: workshopPalette.panelInk
                    active: button.containsMouse
                }
                // XP theme: a full-colour settings icon. Drawn from the file: Plasma picks the line
                // ("symbolic") version of any icon shown by name in a panel.
                Image {
                    visible: root.colourIcon
                    anchors.fill: parent
                    source: "file:///usr/share/icons/Tela-circle-blue/scalable/apps/preferences-system.svg"
                    sourceSize.width: width * 2
                    sourceSize.height: height * 2
                    smooth: true
                }
            }
            Rectangle { // battery
                visible: root.mouseBattery >= 0
                anchors.verticalCenter: parent.verticalCenter
                width: Math.max(7, Math.round(button.iconSize * 0.36))
                height: Math.round(button.iconSize * 0.9)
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
    }

    // ---- popup pieces --------------------------------------------------------------------------
    readonly property color ink: Kirigami.Theme.textColor
    readonly property color tileBg: Qt.rgba(ink.r, ink.g, ink.b, 0.06)
    readonly property color tileHover: Qt.rgba(ink.r, ink.g, ink.b, 0.12)

    // Workshop line icons (scripts/workshop-icons.py), drawn as masks in the theme's colours
    function wi(name) { return Qt.resolvedUrl("shared/wi-" + name + ".svg"); }

    // a rounded tile: icon over a label
    component Tile: Rectangle {
        id: tile
        property string icon
        property string label
        property bool mask: false
        property bool themeGlyph: false   // the appearance glyph (as in the tray) instead of an icon
        signal clicked
        Layout.fillWidth: true
        Layout.preferredHeight: Kirigami.Units.gridUnit * 4.2
        radius: 14
        color: tileMouse.containsMouse ? root.tileHover : root.tileBg
        Behavior on color { ColorAnimation { duration: 90 } }
        ColumnLayout {
            anchors.centerIn: parent
            width: parent.width - 12
            spacing: Kirigami.Units.smallSpacing
            ThemeSwatch {
                visible: tile.themeGlyph
                Layout.alignment: Qt.AlignHCenter
                Layout.preferredWidth: Kirigami.Units.iconSizes.smallMedium
                Layout.preferredHeight: Layout.preferredWidth
                Layout.topMargin: (Kirigami.Units.iconSizes.medium - Kirigami.Units.iconSizes.smallMedium) / 2
                Layout.bottomMargin: Layout.topMargin
                glyph: true
                ink: root.ink
            }
            Kirigami.Icon {
                visible: !tile.themeGlyph
                Layout.alignment: Qt.AlignHCenter
                // line icons at small-medium size (the theme's larger icons are full-colour discs)
                Layout.preferredWidth: tile.mask ? Kirigami.Units.iconSizes.smallMedium : Kirigami.Units.iconSizes.medium
                Layout.preferredHeight: Layout.preferredWidth
                Layout.topMargin: tile.mask ? (Kirigami.Units.iconSizes.medium - Kirigami.Units.iconSizes.smallMedium) / 2 : 0
                Layout.bottomMargin: Layout.topMargin
                source: tile.icon
                isMask: tile.mask
                color: root.ink
            }
            PlasmaComponents.Label {
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignHCenter
                text: tile.label
                elide: Text.ElideRight
                font: Kirigami.Theme.smallFont
            }
        }
        MouseArea {
            id: tileMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: tile.clicked()
        }
    }

    // a volume row: icon (click: mute), name (click: choose device), slider, percent
    component VolumeRow: Rectangle {
        id: vr
        property var target: null          // a PulseAudio sink, source or stream
        property string icon
        property string label
        property bool chooser: false        // the name opens a device list
        property bool level: false          // live level meter under the slider (inputs)
        signal choose
        Layout.fillWidth: true
        Layout.preferredHeight: col.implicitHeight + Kirigami.Units.largeSpacing * 2
        radius: 14
        color: root.tileBg
        readonly property bool muted: !!(target && target.muted)
        ColumnLayout {
            id: col
            anchors.fill: parent
            anchors.margins: Kirigami.Units.largeSpacing
            spacing: Kirigami.Units.smallSpacing
            RowLayout {
                Layout.fillWidth: true
                spacing: Kirigami.Units.smallSpacing
                // icon: click to mute / unmute
                Rectangle {
                    Layout.preferredWidth: Kirigami.Units.iconSizes.medium
                    Layout.preferredHeight: Layout.preferredWidth
                    radius: width / 2
                    color: muteMouse.containsMouse ? root.tileHover : "transparent"
                    Kirigami.Icon {
                        anchors.centerIn: parent
                        width: Kirigami.Units.iconSizes.smallMedium; height: width
                        source: vr.icon
                        opacity: vr.muted ? 0.35 : 1
                    }
                    Rectangle {   // a slash when muted
                        visible: vr.muted
                        anchors.centerIn: parent
                        width: parent.width * 0.75; height: 2; rotation: -45
                        color: workshopPalette.danger
                    }
                    MouseArea {
                        id: muteMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: if (vr.target) vr.target.muted = !vr.target.muted
                    }
                }
                PlasmaComponents.Label {
                    Layout.fillWidth: true
                    text: vr.label + (vr.chooser ? "  ›" : "")
                    elide: Text.ElideRight
                    MouseArea {
                        anchors.fill: parent
                        enabled: vr.chooser
                        cursorShape: vr.chooser ? Qt.PointingHandCursor : Qt.ArrowCursor
                        onClicked: vr.choose()
                    }
                }
                PlasmaComponents.Label {
                    text: vr.target ? Math.round(vr.target.volume / root.normalVolume * 100) + "%" : ""
                    opacity: 0.7
                    font: Kirigami.Theme.smallFont
                }
            }
            PlasmaComponents.Slider {
                Layout.fillWidth: true
                from: 0
                to: root.normalVolume
                stepSize: root.normalVolume / 100
                enabled: !!vr.target
                value: vr.target ? vr.target.volume : 0
                onMoved: if (vr.target) vr.target.volume = Math.round(value)
            }
            // live input level (Plasma's VolumeMonitor: peak, 0..1)
            Rectangle {
                visible: vr.level
                Layout.fillWidth: true
                Layout.preferredHeight: 4
                radius: 2
                color: Qt.rgba(root.ink.r, root.ink.g, root.ink.b, 0.1)
                PA.VolumeMonitor { id: meter; target: vr.level ? vr.target : null }
                Rectangle {
                    width: parent.width * Math.min(1, meter.volume)
                    height: parent.height
                    radius: 2
                    color: meter.volume > 0.9 ? workshopPalette.danger : Kirigami.Theme.highlightColor
                    Behavior on width { NumberAnimation { duration: 60 } }
                }
            }
        }
    }

    // a settings row: label, a short hint, and a pill switch
    component SettingSwitch: Rectangle {
        id: ss
        property string label
        property string hint: ""
        property bool checked: false
        signal toggled
        Layout.fillWidth: true
        Layout.preferredHeight: Kirigami.Units.gridUnit * 3.2
        radius: 14
        color: ssMouse.containsMouse && enabled ? root.tileHover : root.tileBg
        opacity: enabled ? 1 : 0.45
        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: Kirigami.Units.largeSpacing * 1.5
            anchors.rightMargin: Kirigami.Units.largeSpacing * 1.5
            spacing: Kirigami.Units.largeSpacing
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 0
                PlasmaComponents.Label { text: ss.label; Layout.fillWidth: true; elide: Text.ElideRight }
                PlasmaComponents.Label {
                    visible: ss.hint !== ""
                    text: ss.hint
                    opacity: 0.6
                    font: Kirigami.Theme.smallFont
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                }
            }
            Rectangle {
                width: 40; height: 22; radius: 11
                color: ss.checked ? Kirigami.Theme.highlightColor : Qt.rgba(root.ink.r, root.ink.g, root.ink.b, 0.18)
                Behavior on color { ColorAnimation { duration: 120 } }
                Rectangle {
                    width: 16; height: 16; radius: 8; y: 3
                    x: ss.checked ? parent.width - width - 3 : 3
                    color: "white"
                    Behavior on x { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
                }
            }
        }
        MouseArea {
            id: ssMouse
            anchors.fill: parent
            hoverEnabled: true
            enabled: ss.enabled
            cursorShape: Qt.PointingHandCursor
            onClicked: ss.toggled()
        }
    }

    // a pill toggle: icon + label, filled with the accent tint while on
    component Toggle: Rectangle {
        id: tg
        property string icon
        property string label
        property bool on: false
        signal clicked
        Layout.fillWidth: true
        Layout.preferredHeight: Kirigami.Units.gridUnit * 2.6
        radius: height / 2
        readonly property color hi: Kirigami.Theme.highlightColor
        color: on ? Qt.rgba(hi.r, hi.g, hi.b, tgMouse.containsMouse ? 0.45 : 0.32)
                  : (tgMouse.containsMouse ? root.tileHover : root.tileBg)
        Behavior on color { ColorAnimation { duration: 110 } }
        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: Kirigami.Units.largeSpacing
            anchors.rightMargin: Kirigami.Units.largeSpacing
            spacing: Kirigami.Units.smallSpacing
            Kirigami.Icon {
                source: tg.icon
                isMask: true
                color: root.ink
                Layout.preferredWidth: Kirigami.Units.iconSizes.small
                Layout.preferredHeight: Layout.preferredWidth
            }
            PlasmaComponents.Label {
                Layout.fillWidth: true
                text: tg.label
                elide: Text.ElideRight
                font: Kirigami.Theme.smallFont
            }
        }
        MouseArea {
            id: tgMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: tg.clicked()
        }
    }

    // one notification row: app icon, summary, body, age, close
    component NoteRow: Rectangle {
        id: nr
        required property int index
        required property var model
        Layout.fillWidth: true
        width: ListView.view ? ListView.view.width : implicitWidth
        height: Kirigami.Units.gridUnit * 3.1
        radius: 14
        // a title even when the app sent no summary: its text, else its name
        readonly property string title: root.plainText(nr.model.summary)
            || root.plainText(nr.model.body).split("\n")[0]
            || nr.model.applicationName || i18n("Notification")
        color: nrMouse.containsMouse ? root.tileHover : root.tileBg
        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: Kirigami.Units.largeSpacing
            anchors.rightMargin: Kirigami.Units.smallSpacing
            spacing: Kirigami.Units.largeSpacing
            Kirigami.Icon {
                source: nr.model.applicationIconName || nr.model.iconName || "preferences-desktop-notification"
                Layout.preferredWidth: Kirigami.Units.iconSizes.medium
                Layout.preferredHeight: Layout.preferredWidth
            }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 0
                RowLayout {
                    Layout.fillWidth: true
                    PlasmaComponents.Label {
                        Layout.fillWidth: true
                        text: nr.title
                        font.weight: Font.Medium
                        elide: Text.ElideRight
                    }
                    PlasmaComponents.Label {
                        text: root.ago(nr.model.updated || nr.model.created)
                        opacity: 0.55
                        font: Kirigami.Theme.smallFont
                    }
                }
                PlasmaComponents.Label {
                    Layout.fillWidth: true
                    // the body, or the app's name when the title came from the body
                    text: nr.model.summary ? root.plainText(nr.model.body).replace(/\n/g, " ") : (nr.model.applicationName || "")
                    opacity: 0.7
                    elide: Text.ElideRight
                    maximumLineCount: 1
                    font: Kirigami.Theme.smallFont
                }
            }
            PlasmaComponents.ToolButton {
                icon.name: "window-close"
                display: PlasmaComponents.AbstractButton.IconOnly
                onClicked: notifs.close(notifs.index(nr.index, 0))
            }
        }
        MouseArea {   // click: the whole notification in the centre at the side
            id: nrMouse
            anchors.fill: parent
            anchors.rightMargin: Kirigami.Units.gridUnit * 2.4
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: root.openCentre(nr.index)
        }
    }

    component Heading: RowLayout {
        property alias text: lbl.text
        property bool back: false
        Layout.fillWidth: true
        PlasmaComponents.ToolButton {
            visible: parent.back
            icon.name: "go-previous"
            onClicked: root.goBack()
        }
        PlasmaComponents.Label {
            id: lbl
            Layout.fillWidth: true
            opacity: 0.65
            font.capitalization: Font.AllUppercase
            font.letterSpacing: 1.2
            font.pixelSize: Kirigami.Theme.smallFont.pixelSize
        }
    }

    // Create each secondary page on its first visit. Keep it so a pending
    // settings slider write survives Back and repeat visits need no rebuild.
    component Subpage: Loader {
        anchors.fill: parent
        anchors.margins: Kirigami.Units.smallSpacing
        required property bool selected
        visible: selected
        active: false
        onSelectedChanged: if (selected) active = true
    }

    fullRepresentation: Item {
        id: pages
        // as tall as the page showing (the lists on the notifications and wallpaper pages get a
        // fixed height), so there's no empty space below the main page
        readonly property real pageHeight: {
            // Effective visibility is false while the popup is hidden. Size it
            // from the selected page so opening doesn't start at minimum height.
            let h = mainPage.implicitHeight;
            for (const child of children) {
                if (child instanceof Subpage && child.selected && child.item) {
                    h = child.item.implicitHeight;
                    break;
                }
            }
            return h + Kirigami.Units.smallSpacing * 2;
        }
        Layout.preferredWidth: Kirigami.Units.gridUnit * 22
        Layout.minimumWidth: Kirigami.Units.gridUnit * 20
        Layout.preferredHeight: root.page === "notifications" ? Kirigami.Units.gridUnit * 34
                              : root.page === "wallpapers" ? Kirigami.Units.gridUnit * 22
                              : Math.max(Kirigami.Units.gridUnit * 12, pageHeight)
        Layout.minimumHeight: Layout.preferredHeight
        Layout.maximumHeight: Layout.preferredHeight

        // ---- main page ----
        ColumnLayout {
            id: mainPage
            anchors.fill: parent
            anchors.margins: Kirigami.Units.smallSpacing
            visible: root.page === "main"
            spacing: Kirigami.Units.smallSpacing

            // quick toggles
            GridLayout {
                Layout.fillWidth: true
                columns: 2
                columnSpacing: Kirigami.Units.smallSpacing
                rowSpacing: Kirigami.Units.smallSpacing
                Toggle {
                    icon: root.wi(root.ctl.dnd ? "bell-off" : "bell")
                    label: root.ctl.held ? i18n("Popups held by an app") : i18n("Do not disturb")
                    on: root.ctl.dnd
                    onClicked: root.control("dnd " + (root.ctl.dnd ? "off" : "on"))
                }
                Toggle {
                    icon: root.wi("moon")
                    label: i18n("Night light")
                    on: root.ctl.night
                    onClicked: root.control("night " + (root.ctl.night ? "off" : "on"))
                }
                Toggle {
                    icon: root.wi(root.ctl.mic_muted ? "mic-off" : "mic")
                    label: root.ctl.mic_muted ? i18n("Mic muted") : i18n("Mic on")
                    on: root.ctl.mic_muted
                    onClicked: root.control("mic toggle")
                }
                Toggle {
                    icon: root.wi("speaker")
                    label: root.currentSink ? root.currentSink.desc : i18n("Audio output")
                    onClicked: root.goTo("mixer")
                }
                Toggle {
                    icon: root.wi("awake")
                    label: root.ctl.awake && root.ctl.awake.on ? i18n("Staying awake") : i18n("Keep awake")
                    on: !!(root.ctl.awake && root.ctl.awake.on)
                    onClicked: root.control("awake " + (on ? "off" : "on"))
                }
                Toggle {
                    icon: root.wi("focus")
                    label: root.ctl.focus && root.ctl.focus.on ? i18n("Focus · %1 min left", root.focusMinLeft) : i18n("Focus")
                    on: !!(root.ctl.focus && root.ctl.focus.on)
                    onClicked: root.control("focus " + (on ? "off" : "on"))
                }
                Toggle {   // game mode: across both columns
                    Layout.columnSpan: 2
                    icon: root.wi("games")
                    label: root.gm.on ? (root.gm.byAuto ? i18n("Game mode: on (game running)") : i18n("Game mode: on"))
                                      : i18n("Game mode")
                    on: root.gm.on
                    onClicked: {
                        root.gm = Object.assign({}, root.gm, { on: !root.gm.on });
                        root.run(root.bin + "workshop-gamemode\" " + (root.gm.on ? "on" : "off"));
                    }
                }
            }

            // screen brightness: one slider per screen (monitors too, over DDC)
            Repeater {
                model: root.displays
                delegate: RowLayout {
                    id: brow
                    required property var modelData
                    Layout.fillWidth: true
                    spacing: Kirigami.Units.smallSpacing
                    Kirigami.Icon { source: root.wi("sun"); isMask: true; color: root.ink; opacity: 0.7; Layout.preferredWidth: 18; Layout.preferredHeight: 18 }
                    PlasmaComponents.Label { text: brow.modelData.label; font: Kirigami.Theme.smallFont; opacity: 0.7; Layout.preferredWidth: Kirigami.Units.gridUnit * 5; elide: Text.ElideRight }
                    PlasmaComponents.Slider {
                        id: bslider
                        Layout.fillWidth: true
                        from: 1; to: 100; stepSize: 1
                        value: brow.modelData.percent
                        onMoved: bsend.restart()
                    }
                    PlasmaComponents.Label { text: Math.round(bslider.value) + "%"; font: Kirigami.Theme.smallFont; opacity: 0.7; Layout.preferredWidth: Kirigami.Units.gridUnit * 2; horizontalAlignment: Text.AlignRight }
                    Timer { id: bsend; interval: 250; onTriggered: root.control("brightness " + brow.modelData.id + " " + Math.round(bslider.value)) }
                }
            }

            // device batteries (hidden when none report one)
            GridLayout {
                visible: root.devices.length > 0
                Layout.fillWidth: true
                columns: 2
                columnSpacing: Kirigami.Units.smallSpacing
                rowSpacing: Kirigami.Units.smallSpacing
                Repeater {
                    model: root.devices
                    delegate: Rectangle {
                        id: dev
                        required property var modelData
                        readonly property color level: modelData.percent < 15 ? workshopPalette.danger
                                                     : modelData.percent < 30 ? workshopPalette.warn : workshopPalette.ok
                        Layout.fillWidth: true
                        Layout.preferredHeight: Kirigami.Units.gridUnit * 2.4
                        radius: 12
                        color: root.tileBg
                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 10
                            anchors.rightMargin: 10
                            spacing: 8
                            Kirigami.Icon {
                                Layout.preferredWidth: 18
                                Layout.preferredHeight: 18
                                source: ({ mouse: "input-mouse-symbolic", keyboard: "input-keyboard-symbolic",
                                           headset: "audio-headset-symbolic", controller: "input-gaming-symbolic",
                                           phone: "phone-symbolic", tablet: "tablet-symbolic", pen: "input-tablet-symbolic" })
                                        [dev.modelData.kind] || "battery-symbolic"
                                color: root.ink
                                isMask: true
                            }
                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 3
                                PlasmaComponents.Label {
                                    Layout.fillWidth: true
                                    text: dev.modelData.name
                                    elide: Text.ElideRight
                                    font.pixelSize: 12
                                }
                                Rectangle {   // level bar
                                    Layout.fillWidth: true
                                    height: 3
                                    radius: 1.5
                                    color: Qt.rgba(root.ink.r, root.ink.g, root.ink.b, 0.12)
                                    Rectangle {
                                        width: parent.width * Math.max(0.02, dev.modelData.percent / 100)
                                        height: parent.height
                                        radius: parent.radius
                                        color: dev.level
                                    }
                                }
                            }
                            PlasmaComponents.Label {
                                text: dev.modelData.percent + "%" + (dev.modelData.charging ? " ⚡" : "")
                                font.family: Kirigami.Theme.fixedWidthFont.family
                                font.pixelSize: 12
                                color: dev.modelData.percent < 30 ? dev.level : root.ink
                            }
                        }
                    }
                }
            }

            // latest notifications (hidden when there are none)
            RowLayout {
                visible: notifs.count > 0
                Layout.fillWidth: true
                Layout.topMargin: Kirigami.Units.smallSpacing
                Heading { text: i18n("Notifications (%1)", notifs.count); Layout.fillWidth: true }
                PlasmaComponents.ToolButton {
                    text: i18n("All")
                    visible: notifs.count > 2
                    onClicked: root.goTo("notifications")
                }
                PlasmaComponents.ToolButton {
                    icon.name: "edit-clear-all"
                    text: i18n("Clear")
                    onClicked: root.clearNotifications()
                }
            }
            ListView {
                visible: notifs.count > 0
                Layout.fillWidth: true
                Layout.preferredHeight: Math.min(count, 2) * (Kirigami.Units.gridUnit * 3.1 + spacing)
                interactive: false
                clip: true
                spacing: Kirigami.Units.smallSpacing
                model: notifs
                delegate: NoteRow {}
            }

            Heading { text: i18n("Most used"); Layout.topMargin: Kirigami.Units.smallSpacing }
            GridLayout {
                Layout.fillWidth: true
                columns: 4
                columnSpacing: Kirigami.Units.smallSpacing
                rowSpacing: Kirigami.Units.smallSpacing
                Repeater {
                    model: root.topApps
                    delegate: Tile {
                        required property var modelData
                        icon: modelData.icon
                        label: modelData.name
                        onClicked: root.launchApp(modelData.id)
                    }
                }
            }

            Heading { text: i18n("Shortcuts"); Layout.topMargin: Kirigami.Units.smallSpacing }
            GridLayout {
                Layout.fillWidth: true
                columns: 4
                columnSpacing: Kirigami.Units.smallSpacing
                rowSpacing: Kirigami.Units.smallSpacing
                Tile { icon: root.wi("settings"); mask: true; label: i18n("Settings"); onClicked: root.launchApp("systemsettings.desktop") }
                Tile { icon: root.wi("folder"); mask: true; label: i18n("Files"); onClicked: root.launchApp("org.kde.dolphin.desktop") }
                Tile { icon: root.wi("terminal"); mask: true; label: i18n("Terminal"); onClicked: root.launchApp("com.mitchellh.ghostty.desktop") }
                Tile { icon: root.wi("all"); mask: true; label: i18n("All apps"); onClicked: root.runAndClose(root.bin + "workshop-launcher\" toggle") }
                Tile { themeGlyph: true; mask: true; label: i18n("Theme"); onClicked: root.goTo("themes") }
                Tile { icon: root.wi("image"); mask: true; label: i18n("Wallpaper"); onClicked: root.goTo("wallpapers") }
                Tile { icon: root.wi("camera"); mask: true; label: i18n("Screenshot"); onClicked: root.runAndClose("spectacle -r") }
                Tile { icon: root.wi("lock"); mask: true; label: i18n("Lock"); onClicked: root.runAndClose("loginctl lock-session") }
            }

            // power: each opens a centred confirmation card (workshop-launcher power ...)
            Heading { text: i18n("Power"); Layout.topMargin: Kirigami.Units.smallSpacing }
            RowLayout {
                Layout.fillWidth: true
                spacing: Kirigami.Units.smallSpacing
                Repeater {
                    model: [
                        { action: "reboot", label: i18n("Restart"), icon: root.wi("reboot") },
                        { action: "shutdown", label: i18n("Shut down"), icon: root.wi("shutdown") },
                    ]
                    delegate: Rectangle {
                        id: pw
                        required property var modelData
                        Layout.fillWidth: true
                        Layout.preferredHeight: Kirigami.Units.gridUnit * 2.8
                        radius: height / 2
                        color: pwMouse.containsMouse ? root.tileHover : root.tileBg
                        Behavior on color { ColorAnimation { duration: 90 } }
                        RowLayout {
                            anchors.centerIn: parent
                            spacing: Kirigami.Units.smallSpacing
                            Kirigami.Icon {
                                source: pw.modelData.icon
                                isMask: true
                                color: pwMouse.containsMouse ? workshopPalette.danger : root.ink
                                Layout.preferredWidth: Kirigami.Units.iconSizes.small
                                Layout.preferredHeight: Layout.preferredWidth
                            }
                            PlasmaComponents.Label { text: pw.modelData.label }
                        }
                        MouseArea {
                            id: pwMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.runAndClose(root.bin + "workshop-launcher\" power " + pw.modelData.action)
                        }
                    }
                }
            }

            // Workshop settings: everything adjustable in one page
            Rectangle {
                Layout.fillWidth: true
                Layout.topMargin: Kirigami.Units.smallSpacing
                Layout.preferredHeight: Kirigami.Units.gridUnit * 2.8
                radius: height / 2
                color: setMouse.containsMouse ? root.tileHover : root.tileBg
                Behavior on color { ColorAnimation { duration: 90 } }
                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: Kirigami.Units.largeSpacing * 1.5
                    anchors.rightMargin: Kirigami.Units.largeSpacing * 1.5
                    spacing: Kirigami.Units.largeSpacing
                    Kirigami.Icon {
                        source: root.wi("settings")
                        isMask: true
                        color: root.ink
                        Layout.preferredWidth: Kirigami.Units.iconSizes.small
                        Layout.preferredHeight: Layout.preferredWidth
                    }
                    PlasmaComponents.Label { text: i18n("Workshop settings"); Layout.fillWidth: true }
                    Kirigami.Icon {
                        source: root.wi("back")
                        rotation: 180
                        isMask: true
                        color: root.ink
                        opacity: 0.6
                        Layout.preferredWidth: Kirigami.Units.iconSizes.small
                        Layout.preferredHeight: Layout.preferredWidth
                    }
                }
                MouseArea {
                    id: setMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.goTo("settings")
                }
            }
            Item { Layout.fillHeight: true }
        }

        // ---- settings page ----
        Subpage { selected: root.page === "settings"; sourceComponent: pages.settingsPage }
        readonly property Component settingsPage: ColumnLayout {
            spacing: Kirigami.Units.smallSpacing
            Heading { text: i18n("Workshop settings"); back: true }

            Heading { text: i18n("Bar") }
            Rectangle {   // the look on any theme: pills or [ brackets ] (re-applies the theme)
                Layout.fillWidth: true
                Layout.preferredHeight: Kirigami.Units.gridUnit * 3.2
                radius: 14
                color: root.tileBg
                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: Kirigami.Units.largeSpacing * 1.5
                    anchors.rightMargin: Kirigami.Units.largeSpacing
                    spacing: Kirigami.Units.smallSpacing
                    PlasmaComponents.Label { text: i18n("Look"); Layout.fillWidth: true }
                    Repeater {
                        model: [{ key: "theme", label: i18n("Theme's own") },
                                { key: "classic", label: i18n("Classic") },
                                { key: "kissa", label: i18n("Kissa") }]
                        delegate: Rectangle {
                            id: lchip
                            required property var modelData
                            readonly property bool sel: root.settings.style === modelData.key
                            readonly property color hi: Kirigami.Theme.highlightColor
                            implicitWidth: lLabel.implicitWidth + Kirigami.Units.largeSpacing * 2
                            implicitHeight: Kirigami.Units.gridUnit * 1.8
                            radius: workshopPalette.terminal ? 3 : height / 2
                            color: sel ? Qt.rgba(hi.r, hi.g, hi.b, 0.32) : (lMouse.containsMouse ? root.tileHover : "transparent")
                            border.color: sel ? "transparent" : Qt.rgba(root.ink.r, root.ink.g, root.ink.b, 0.12)
                            PlasmaComponents.Label {
                                id: lLabel
                                anchors.centerIn: parent
                                text: lchip.modelData.label
                                font: Kirigami.Theme.smallFont
                            }
                            MouseArea {
                                id: lMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: if (!lchip.sel) root.setSetting("style", lchip.modelData.key)
                            }
                        }
                    }
                }
            }
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: Kirigami.Units.gridUnit * 3.2
                radius: 14
                color: root.tileBg
                RowLayout {
                    id: blurRow
                    anchors.fill: parent
                    anchors.leftMargin: Kirigami.Units.largeSpacing * 1.5
                    anchors.rightMargin: Kirigami.Units.largeSpacing * 1.5
                    spacing: Kirigami.Units.largeSpacing
                    Kirigami.Icon {
                        source: root.wi("blur")
                        isMask: true
                        color: root.ink
                        Layout.preferredWidth: Kirigami.Units.iconSizes.small
                        Layout.preferredHeight: Kirigami.Units.iconSizes.small
                    }
                    PlasmaComponents.Label { text: i18n("Bar blur") }
                    PlasmaComponents.Slider {
                        id: blurSlider
                        Layout.fillWidth: true
                        from: 0
                        to: 15
                        stepSize: 1
                        snapMode: PlasmaComponents.Slider.SnapAlways
                        value: root.barBlur
                        onMoved: blurApply.restart()
                    }
                    PlasmaComponents.Label {
                        text: blurSlider.value === 0 ? i18n("Off") : Math.round(blurSlider.value)
                        Layout.preferredWidth: Kirigami.Units.gridUnit * 1.6
                        horizontalAlignment: Text.AlignRight
                        opacity: 0.7
                    }
                    Timer { // apply shortly after the slider stops moving
                        id: blurApply
                        interval: 180
                        onTriggered: {
                            root.barBlur = Math.round(blurSlider.value);
                            root.run(root.bin + "workshop-theme\" blur " + root.barBlur);
                        }
                    }
                }
            }

            Heading { text: i18n("Wallpaper"); Layout.topMargin: Kirigami.Units.smallSpacing }
            SettingSwitch {
                label: i18n("Animated wallpaper")
                hint: i18n("The theme's effect over your image")
                checked: root.settings.live
                onToggled: root.setSetting("live", !root.settings.live)
            }
            SettingSwitch {
                label: i18n("Wallpaper of the day")
                hint: root.settings.potdTitle ? root.settings.potdTitle : i18n("Commons' picture of the day, with a theme made from it (08:00)")
                checked: !!root.settings.potd
                onToggled: root.setSetting("potd", !root.settings.potd)
            }
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: Kirigami.Units.gridUnit * 3.2
                radius: 14
                color: root.tileBg
                opacity: root.settings.live ? 1 : 0.45
                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: Kirigami.Units.largeSpacing * 1.5
                    anchors.rightMargin: Kirigami.Units.largeSpacing * 1.5
                    spacing: Kirigami.Units.largeSpacing
                    PlasmaComponents.Label { text: i18n("Effect strength") }
                    PlasmaComponents.Slider {
                        id: strengthSlider
                        Layout.fillWidth: true
                        enabled: root.settings.live
                        from: 0
                        to: 150
                        stepSize: 10
                        snapMode: PlasmaComponents.Slider.SnapAlways
                        value: root.settings.liveStrength
                        onMoved: strengthApply.restart()
                    }
                    PlasmaComponents.Label {
                        text: Math.round(strengthSlider.value) + "%"
                        Layout.preferredWidth: Kirigami.Units.gridUnit * 2.2
                        horizontalAlignment: Text.AlignRight
                        opacity: 0.7
                    }
                    Timer {
                        id: strengthApply
                        interval: 250
                        onTriggered: root.setSetting("liveStrength", Math.round(strengthSlider.value))
                    }
                }
            }
            SettingSwitch {
                label: i18n("Pause behind maximised windows")
                hint: i18n("Saves power when the wallpaper can't be seen")
                enabled: root.settings.live
                checked: root.settings.pauseOnMaximized
                onToggled: root.setSetting("pauseOnMaximized", !root.settings.pauseOnMaximized)
            }
            SettingSwitch {
                label: i18n("Pulse with music")
                hint: i18n("The effect beats along with what's playing")
                enabled: root.settings.live
                checked: root.settings.liveMusic
                onToggled: root.setSetting("liveMusic", !root.settings.liveMusic)
            }

            Heading { text: i18n("Games"); visible: (root.settings.games || []).length > 0; Layout.topMargin: Kirigami.Units.smallSpacing }
            Rectangle {   // each game game mode has seen: how it should treat it
                visible: (root.settings.games || []).length > 0
                Layout.fillWidth: true
                Layout.preferredHeight: gamesCol.implicitHeight + Kirigami.Units.largeSpacing * 2
                radius: 14
                color: root.tileBg
                ColumnLayout {
                    id: gamesCol
                    anchors.fill: parent
                    anchors.margins: Kirigami.Units.largeSpacing
                    spacing: Kirigami.Units.smallSpacing
                    Repeater {
                        model: root.settings.games || []
                        delegate: RowLayout {
                            id: grow
                            required property var modelData
                            readonly property var ways: ["default", "gauges", "skip"]
                            readonly property var names: [i18n("Game mode"), i18n("Keep gauges"), i18n("Leave alone")]
                            Layout.fillWidth: true
                            PlasmaComponents.Label { text: grow.modelData.name; Layout.fillWidth: true; elide: Text.ElideRight }
                            Rectangle {
                                implicitWidth: gLabel.implicitWidth + Kirigami.Units.largeSpacing * 2
                                implicitHeight: Kirigami.Units.gridUnit * 1.8
                                radius: workshopPalette.terminal ? 3 : height / 2
                                color: gMouse.containsMouse ? root.tileHover : "transparent"
                                border.color: Qt.rgba(root.ink.r, root.ink.g, root.ink.b, 0.12)
                                PlasmaComponents.Label { id: gLabel; anchors.centerIn: parent; text: grow.names[Math.max(0, grow.ways.indexOf(grow.modelData.way))]; font: Kirigami.Theme.smallFont }
                                MouseArea {
                                    id: gMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.setSetting("gameWay", grow.modelData.id + "=" + grow.ways[(grow.ways.indexOf(grow.modelData.way) + 1) % grow.ways.length])
                                }
                            }
                        }
                    }
                    PlasmaComponents.Label { text: i18n("Games appear here after they have run once."); font: Kirigami.Theme.smallFont; opacity: 0.6; Layout.fillWidth: true; wrapMode: Text.Wrap }
                }
            }

            Heading { text: i18n("Hot corners"); Layout.topMargin: Kirigami.Units.smallSpacing }
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: cornersCol.implicitHeight + Kirigami.Units.largeSpacing * 2
                radius: 14
                color: root.tileBg
                ColumnLayout {
                    id: cornersCol
                    anchors.fill: parent
                    anchors.margins: Kirigami.Units.largeSpacing
                    spacing: Kirigami.Units.smallSpacing
                    Repeater {
                        model: [{ k: "tl", n: i18n("Top left") }, { k: "tr", n: i18n("Top right") },
                                { k: "bl", n: i18n("Bottom left") }, { k: "br", n: i18n("Bottom right") }]
                        delegate: RowLayout {
                            id: crow
                            required property var modelData
                            readonly property var acts: ["none", "overview", "desktop", "launcher", "clipboard", "keys", "lock"]
                            readonly property var names: [i18n("Nothing"), i18n("Overview"), i18n("Show desktop"), i18n("Launcher"), i18n("Clipboard"), i18n("Shortcuts"), i18n("Lock screen")]
                            readonly property string cur: (root.settings.corners || {})[modelData.k] || "none"
                            Layout.fillWidth: true
                            PlasmaComponents.Label { text: crow.modelData.n; Layout.fillWidth: true }
                            Rectangle {
                                implicitWidth: cLabel.implicitWidth + Kirigami.Units.largeSpacing * 2
                                implicitHeight: Kirigami.Units.gridUnit * 1.8
                                radius: workshopPalette.terminal ? 3 : height / 2
                                color: cMouse.containsMouse ? root.tileHover : "transparent"
                                border.color: Qt.rgba(root.ink.r, root.ink.g, root.ink.b, 0.12)
                                PlasmaComponents.Label { id: cLabel; anchors.centerIn: parent; text: crow.names[Math.max(0, crow.acts.indexOf(crow.cur))]; font: Kirigami.Theme.smallFont }
                                MouseArea {
                                    id: cMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.setSetting("corner" + crow.modelData.k.toUpperCase(), crow.acts[(crow.acts.indexOf(crow.cur) + 1) % crow.acts.length])
                                }
                            }
                        }
                    }
                    PlasmaComponents.Label { text: i18n("Push the pointer into a corner. Off while game mode is on."); font: Kirigami.Theme.smallFont; opacity: 0.6; wrapMode: Text.Wrap; Layout.fillWidth: true }
                }
            }

            Heading { text: i18n("Focus"); Layout.topMargin: Kirigami.Units.smallSpacing }
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: Kirigami.Units.gridUnit * 3.2
                radius: 14
                color: root.tileBg
                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: Kirigami.Units.largeSpacing * 1.5
                    anchors.rightMargin: Kirigami.Units.largeSpacing
                    spacing: Kirigami.Units.smallSpacing
                    PlasmaComponents.Label { text: i18n("Session length"); Layout.fillWidth: true }
                    Repeater {
                        model: [15, 25, 45, 60]
                        delegate: Rectangle {
                            id: fchipm
                            required property int modelData
                            readonly property bool sel: root.settings.focusMinutes === modelData
                            readonly property color hi: Kirigami.Theme.highlightColor
                            implicitWidth: fLabel.implicitWidth + Kirigami.Units.largeSpacing * 2
                            implicitHeight: Kirigami.Units.gridUnit * 1.8
                            radius: workshopPalette.terminal ? 3 : height / 2
                            color: sel ? Qt.rgba(hi.r, hi.g, hi.b, 0.32) : (fMouseM.containsMouse ? root.tileHover : "transparent")
                            border.color: sel ? "transparent" : Qt.rgba(root.ink.r, root.ink.g, root.ink.b, 0.12)
                            PlasmaComponents.Label { id: fLabel; anchors.centerIn: parent; text: i18n("%1 min", fchipm.modelData); font: Kirigami.Theme.smallFont }
                            MouseArea { id: fMouseM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.setSetting("focusMinutes", fchipm.modelData) }
                        }
                    }
                }
            }

            Heading { text: i18n("Launcher"); Layout.topMargin: Kirigami.Units.smallSpacing }
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: Kirigami.Units.gridUnit * 3.2
                radius: 14
                color: root.tileBg
                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: Kirigami.Units.largeSpacing * 1.5
                    anchors.rightMargin: Kirigami.Units.largeSpacing
                    spacing: Kirigami.Units.smallSpacing
                    PlasmaComponents.Label { text: i18n("Opens on"); Layout.fillWidth: true }
                    Repeater {
                        model: [{ key: "recent", label: i18n("Recent"), icon: "recent" },
                                { key: "all", label: i18n("All"), icon: "all" },
                                { key: "files", label: i18n("Files"), icon: "files" }]
                        delegate: Rectangle {
                            id: fchip
                            required property var modelData
                            readonly property bool sel: root.settings.launcherFolder === modelData.key
                            readonly property color hi: Kirigami.Theme.highlightColor
                            implicitWidth: fRow.implicitWidth + Kirigami.Units.largeSpacing * 2
                            implicitHeight: Kirigami.Units.gridUnit * 1.8
                            radius: height / 2
                            color: sel ? Qt.rgba(hi.r, hi.g, hi.b, 0.32) : (fMouse.containsMouse ? root.tileHover : "transparent")
                            border.color: sel ? "transparent" : Qt.rgba(root.ink.r, root.ink.g, root.ink.b, 0.12)
                            Row {
                                id: fRow
                                anchors.centerIn: parent
                                spacing: Kirigami.Units.smallSpacing
                                Kirigami.Icon {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: Kirigami.Units.iconSizes.small; height: width
                                    source: root.wi(fchip.modelData.icon)
                                    isMask: true
                                    color: root.ink
                                }
                                PlasmaComponents.Label { text: fchip.modelData.label; font: Kirigami.Theme.smallFont }
                            }
                            MouseArea {
                                id: fMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.setSetting("launcherFolder", fchip.modelData.key)
                            }
                        }
                    }
                }
            }

            Heading { text: i18n("Desktop"); Layout.topMargin: Kirigami.Units.smallSpacing }
            SettingSwitch {
                label: i18n("Popup animations")
                hint: i18n("Workshop scale-and-fade (off: Plasma's own)")
                checked: root.settings.popupAnimations
                onToggled: root.setSetting("popupAnimations", !root.settings.popupAnimations)
            }
            SettingSwitch {
                label: i18n("Day and night themes")
                hint: i18n("Times and themes: in the theme switcher")
                checked: root.settings.autoTheme
                onToggled: root.setSetting("autoTheme", !root.settings.autoTheme)
            }
            SettingSwitch {
                label: i18n("Game mode for Steam games")
                hint: i18n("On by itself when a game goes fullscreen, off when it closes")
                checked: root.settings.gameModeAuto
                onToggled: root.setSetting("gameModeAuto", !root.settings.gameModeAuto)
            }
            SettingSwitch {
                label: i18n("Keep gauges during game mode")
                hint: i18n("Watch load and temperatures while you play")
                checked: root.settings.gameModeGauges
                onToggled: root.setSetting("gameModeGauges", !root.settings.gameModeGauges)
            }
            SettingSwitch {
                label: i18n("Health check at login")
                hint: i18n("A notification only if something needs fixing")
                checked: root.settings.loginCheck
                onToggled: root.setSetting("loginCheck", !root.settings.loginCheck)
            }
            Item { Layout.fillHeight: true }
        }

        // ---- notifications page ----
        Subpage { selected: root.page === "notifications"; sourceComponent: pages.notificationsPage }
        readonly property Component notificationsPage: ColumnLayout {
            spacing: Kirigami.Units.smallSpacing
            RowLayout {
                Layout.fillWidth: true
                Heading { text: i18n("Notifications (%1)", notifs.count); back: true; Layout.fillWidth: true }
                PlasmaComponents.ToolButton {
                    icon.name: "edit-clear-all"
                    text: i18n("Clear all")
                    enabled: notifs.count > 0
                    onClicked: root.clearNotifications()
                }
            }
            ListView {
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                spacing: Kirigami.Units.smallSpacing
                model: notifs
                delegate: NoteRow {}
                PlasmaComponents.Label {
                    anchors.centerIn: parent
                    visible: notifs.count === 0
                    text: i18n("No notifications")
                    opacity: 0.6
                }
            }
        }

        // ---- sound mixer page ----
        Subpage { selected: root.page === "mixer"; sourceComponent: pages.mixerPage }
        readonly property Component mixerPage: ColumnLayout {
            spacing: Kirigami.Units.smallSpacing
            Heading { text: i18n("Sound"); back: true }

            Heading { text: i18n("Output") }
            VolumeRow {
                target: PA.PreferredDevice.sink
                icon: "audio-speakers"
                label: target ? target.description : i18n("No output")
                chooser: true
                onChoose: root.goTo("outputs")
            }

            Heading { text: i18n("Input"); Layout.topMargin: Kirigami.Units.smallSpacing }
            VolumeRow {
                target: PA.PreferredDevice.source
                icon: "audio-input-microphone"
                label: target ? target.description : i18n("No input")
                chooser: true
                level: root.page === "mixer"   // the meter only runs while it's on screen
                onChoose: root.goTo("inputs")
            }
            SettingSwitch {
                label: i18n("Hear my mic")
                hint: i18n("Plays your input through the output (use headphones)")
                checked: !!root.ctl.monitor
                onToggled: root.control("monitor " + (root.ctl.monitor ? "off" : "on"))
            }

            Heading { text: i18n("Apps"); Layout.topMargin: Kirigami.Units.smallSpacing }
            Repeater {
                model: paStreams
                delegate: VolumeRow {
                    required property var model
                    target: model.PulseObject
                    icon: root.appIcon(model.PulseObject)
                    label: root.appName(model.PulseObject)
                }
            }
            PlasmaComponents.Label {
                visible: paStreams.count === 0
                Layout.fillWidth: true
                Layout.margins: Kirigami.Units.largeSpacing
                horizontalAlignment: Text.AlignHCenter
                text: i18n("Nothing is playing")
                opacity: 0.6
            }
            Item { Layout.fillHeight: true }
        }

        // ---- audio input page ----
        Subpage { selected: root.page === "inputs"; sourceComponent: pages.inputsPage }
        readonly property Component inputsPage: ColumnLayout {
            spacing: Kirigami.Units.smallSpacing
            Heading { text: i18n("Audio input"); back: true }
            Repeater {
                model: paSources
                delegate: Rectangle {
                    id: srcRow
                    required property var model
                    readonly property var o: model.PulseObject
                    readonly property bool isDefault: !!(o && o.default)
                    Layout.fillWidth: true
                    Layout.preferredHeight: Kirigami.Units.gridUnit * 2.6
                    radius: height / 2
                    readonly property color hi: Kirigami.Theme.highlightColor
                    color: isDefault ? Qt.rgba(hi.r, hi.g, hi.b, 0.32) : (srcMouse.containsMouse ? root.tileHover : root.tileBg)
                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: Kirigami.Units.largeSpacing
                        anchors.rightMargin: Kirigami.Units.largeSpacing
                        Kirigami.Icon {
                            source: root.wi("mic")
                            isMask: true
                            color: root.ink
                            Layout.preferredWidth: Kirigami.Units.iconSizes.small
                            Layout.preferredHeight: Layout.preferredWidth
                        }
                        PlasmaComponents.Label { Layout.fillWidth: true; text: srcRow.o ? srcRow.o.description : ""; elide: Text.ElideRight }
                    }
                    MouseArea {
                        id: srcMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.control("source '" + srcRow.o.name + "'")
                    }
                }
            }
            Item { Layout.fillHeight: true }
        }

        // ---- audio output page ----
        Subpage { selected: root.page === "outputs"; sourceComponent: pages.outputsPage }
        readonly property Component outputsPage: ColumnLayout {
            spacing: Kirigami.Units.smallSpacing
            Heading { text: i18n("Audio output"); back: true }
            Repeater {
                model: root.ctl.sinks || []
                delegate: Rectangle {
                    id: sk
                    required property var modelData
                    Layout.fillWidth: true
                    Layout.preferredHeight: Kirigami.Units.gridUnit * 2.6
                    radius: height / 2
                    readonly property color hi: Kirigami.Theme.highlightColor
                    color: modelData.default ? Qt.rgba(hi.r, hi.g, hi.b, 0.32)
                                             : (skMouse.containsMouse ? root.tileHover : root.tileBg)
                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: Kirigami.Units.largeSpacing
                        anchors.rightMargin: Kirigami.Units.largeSpacing
                        Kirigami.Icon {
                            source: /head|arctis|chat|game/i.test(sk.modelData.desc) ? "audio-headphones" : "audio-speakers-symbolic"
                            isMask: true
                            color: root.ink
                            Layout.preferredWidth: Kirigami.Units.iconSizes.small
                            Layout.preferredHeight: Layout.preferredWidth
                        }
                        PlasmaComponents.Label {
                            Layout.fillWidth: true
                            text: sk.modelData.desc
                            elide: Text.ElideRight
                        }
                    }
                    MouseArea {
                        id: skMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.control("sink '" + sk.modelData.name + "'")
                    }
                }
            }
            Item { Layout.fillHeight: true }
        }

        // ---- themes page ----
        Subpage { selected: root.page === "themes"; sourceComponent: pages.themesPage }
        readonly property Component themesPage: ColumnLayout {
            spacing: Kirigami.Units.smallSpacing
            Heading { text: i18n("Theme"); back: true }
            GridLayout {
                Layout.fillWidth: true
                columns: 3
                columnSpacing: Kirigami.Units.smallSpacing
                rowSpacing: Kirigami.Units.smallSpacing
                Repeater {
                    model: root.themes
                    delegate: Rectangle {
                        id: th
                        required property var modelData
                        readonly property bool current: root.theme === modelData.name
                        Layout.fillWidth: true
                        Layout.preferredHeight: Kirigami.Units.gridUnit * 4.2 + (root.deleting === modelData.name ? Kirigami.Units.gridUnit * 2.6 : 0)
                        radius: 14
                        color: thMouse.containsMouse || current ? root.tileHover : root.tileBg
                        border.color: current ? Kirigami.Theme.highlightColor : "transparent"
                        border.width: 2
                        ColumnLayout {
                            anchors.centerIn: parent
                            spacing: Kirigami.Units.smallSpacing
                            ThemeSwatch {
                                Layout.alignment: Qt.AlignHCenter
                                Layout.preferredWidth: Kirigami.Units.iconSizes.medium
                                Layout.preferredHeight: Kirigami.Units.iconSizes.medium
                                base: th.modelData.base
                                accent: th.modelData.accent
                                selected: th.current
                                opacity: root.busy && th.current ? 0.5 : 1
                            }
                            PlasmaComponents.Label {
                                Layout.alignment: Qt.AlignHCenter
                                text: th.modelData.title
                                font: Kirigami.Theme.smallFont
                            }
                        }
                        MouseArea {
                            id: thMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (root.busy || th.current)
                                    return;
                                root.busy = true;
                                root.theme = th.modelData.name;
                                root.run(root.bin + "workshop-theme\" " + th.modelData.name);
                            }
                        }
                        // delete: a small × on a theme that isn't in use, then a question over the tile
                        Rectangle {
                            visible: !th.current && (thMouse.containsMouse || thDelMouse.containsMouse) && root.deleting === ""
                            anchors.top: parent.top
                            anchors.right: parent.right
                            anchors.margins: 5
                            width: 20; height: 20; radius: 10
                            color: thDelMouse.containsMouse ? Qt.rgba(0.9, 0.25, 0.3, 0.9) : Qt.rgba(root.ink.r, root.ink.g, root.ink.b, 0.18)
                            Kirigami.Icon {
                                anchors.centerIn: parent
                                width: 12; height: 12
                                source: "window-close-symbolic"
                                isMask: true
                                color: thDelMouse.containsMouse ? "#ffffff" : root.ink
                            }
                            MouseArea {
                                id: thDelMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.deleting = th.modelData.name
                            }
                        }
                        Rectangle {
                            visible: root.deleting === th.modelData.name
                            anchors.fill: parent
                            radius: th.radius
                            color: Qt.rgba(0.12, 0.05, 0.06, 0.96)
                            border.color: Qt.rgba(0.9, 0.25, 0.3, 0.8)
                            border.width: 1
                            MouseArea { anchors.fill: parent }
                            ColumnLayout {
                                anchors.centerIn: parent
                                width: parent.width - 10
                                spacing: 3
                                PlasmaComponents.Label {
                                    Layout.fillWidth: true
                                    horizontalAlignment: Text.AlignHCenter
                                    text: i18n("Delete %1?", th.modelData.title)
                                    font.weight: Font.Medium
                                    elide: Text.ElideRight
                                }
                                PlasmaComponents.Label {
                                    Layout.fillWidth: true
                                    horizontalAlignment: Text.AlignHCenter
                                    wrapMode: Text.WordWrap
                                    opacity: 0.75
                                    text: i18n("Its own files go; its wallpapers move to the Trash. Anything other themes use stays.")
                                    font.pixelSize: Math.round(Kirigami.Theme.smallFont.pixelSize * 0.85)
                                }
                                RowLayout {
                                    Layout.alignment: Qt.AlignHCenter
                                    spacing: 6
                                    PlasmaComponents.Button {
                                        text: i18n("Keep")
                                        onClicked: root.deleting = ""
                                    }
                                    PlasmaComponents.Button {
                                        text: i18n("Delete")
                                        onClicked: {
                                            if (root.busy)
                                                return;
                                            root.busy = true;
                                            root.run(root.bin + "workshop-theme\" delete " + th.modelData.name + " --yes");
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
            Item { Layout.fillHeight: true }
        }

        // ---- wallpapers page: the current theme's folder ----
        Subpage { selected: root.page === "wallpapers"; sourceComponent: pages.wallpapersPage }
        readonly property Component wallpapersPage: ColumnLayout {
            spacing: Kirigami.Units.smallSpacing
            Heading { text: i18n("%1 wallpapers", root.titleOf(root.theme)); back: true }
            WallpaperGrid {
                Layout.fillWidth: true
                Layout.fillHeight: true
                theme: root.theme
                onPicked: (path) => root.runAndClose(root.bin + "workshop-wallpaper\" set " + root.shq(path) + " --screen all --no-palette")
            }
        }
    }
}
