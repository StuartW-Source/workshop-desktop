// Workshop Media: what's playing, from any MPRIS player (Spotify, browsers, ...).
//   bar:   play/pause glyph + "Title · Artist" at a fixed width (the island never resizes)
//   hover: a card with album art, title, artist and progress
//   click: the full player card: art, title, artist · album, seekable progress, previous /
//          play-pause / next, and the player's name (click it to bring the app forward)
// Hidden while no player is running. Position is only polled while something is playing and
// the card or the hover card is showing.
import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.components as PlasmaComponents
import org.kde.plasma.private.mpris as Mpris
import org.kde.kirigami as Kirigami
import "shared"

PlasmoidItem {
    id: root

    WorkshopPalette { id: workshopPalette }

    Mpris.Mpris2Model { id: mpris }
    readonly property var player: mpris.currentPlayer
    // the model can keep an empty placeholder player around: only count one that has a track
    // (or is playing)
    readonly property bool hasPlayer: !!player && (!!player.track || player.playbackStatus === Mpris.PlaybackStatus.Playing)
    readonly property bool playing: hasPlayer && player.playbackStatus === Mpris.PlaybackStatus.Playing
    readonly property string track: hasPlayer ? (player.track || "") : ""
    readonly property string artist: hasPlayer ? (player.artist || "") : ""
    readonly property string album: hasPlayer ? (player.album || "") : ""
    readonly property string art: hasPlayer ? (player.artUrl || "") : ""
    readonly property real length: hasPlayer ? player.length : 0          // microseconds
    readonly property real position: hasPlayer ? player.position : 0

    Plasmoid.status: hasPlayer ? PlasmaCore.Types.ActiveStatus : PlasmaCore.Types.HiddenStatus
    Plasmoid.backgroundHints: PlasmaCore.Types.NoBackground
    preferredRepresentation: compactRepresentation

    function fmt(us) {
        const s = Math.max(0, Math.floor(us / 1e6));
        return Math.floor(s / 60) + ":" + String(s % 60).padStart(2, "0");
    }
    // keep the position fresh only while it's visible and moving
    property bool hovering: false
    Timer {
        interval: 1000
        repeat: true
        running: root.playing && (root.expanded || root.hovering)
        triggeredOnStart: true
        onTriggered: if (root.player) root.player.updatePosition()
    }

    readonly property color ink: Kirigami.Theme.textColor
    readonly property color tileBg: Qt.rgba(ink.r, ink.g, ink.b, 0.06)
    readonly property color tileHover: Qt.rgba(ink.r, ink.g, ink.b, 0.12)

    // rounded album art (or a music glyph when there is none)
    component Art: Item {
        id: artItem
        property real r: 12
        Rectangle { anchors.fill: parent; radius: artItem.r; color: root.tileBg }
        Kirigami.Icon {
            anchors.centerIn: parent
            visible: img.status !== Image.Ready
            width: parent.width * 0.4; height: width
            source: "media-default-album"
            isMask: true
            color: root.ink
            opacity: 0.4
        }
        Image {
            id: img
            anchors.fill: parent
            source: root.art
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            sourceSize.width: 400
            visible: false
        }
        Rectangle { id: artMask; anchors.fill: parent; radius: artItem.r; visible: false; layer.enabled: true }
        MultiEffect {
            anchors.fill: parent
            visible: img.status === Image.Ready
            source: img
            maskEnabled: true
            maskSource: artMask
        }
    }

    // thin progress bar; seekable when `seekable`
    // live scrubbing, like a DAW: while the bar is held the track plays from wherever the
    // playhead is, following the mouse (absolute seeks, at most every 80 ms). A paused track
    // plays while you scrub and pauses again when you let go.
    property bool scrubbing: false
    property real scrubFrac: 0
    property real sentFrac: -1
    property bool resumePaused: false
    readonly property real shownPosition: scrubbing ? scrubFrac * length : position
    function scrubStart(frac) {
        scrubFrac = frac;
        sentFrac = -1;
        scrubbing = true;
        resumePaused = player.playbackStatus !== Mpris.PlaybackStatus.Playing;
        scrubSend();
        if (resumePaused)
            player.Play();
    }
    function scrubSend() {
        if (!scrubbing || Math.abs(scrubFrac - sentFrac) * length < 50000)   // moved < 50 ms
            return;
        sentFrac = scrubFrac;
        player.position = Math.round(scrubFrac * length);   // MPRIS SetPosition
    }
    function scrubEnd(frac) {
        scrubFrac = frac;
        scrubSend();
        scrubbing = false;
        if (resumePaused)
            player.Pause();
        player.updatePosition();
    }
    Timer {
        interval: 80
        repeat: true
        running: root.scrubbing
        onTriggered: root.scrubSend()
    }

    component Progress: Item {
        id: pr
        property bool seekable: false
        readonly property bool canScrub: seekable && root.hasPlayer && root.player.canSeek && root.length > 0
        readonly property bool active: canScrub && (seekMouse.containsMouse || seekMouse.pressed)
        implicitHeight: 18
        readonly property real frac: seekable && root.scrubbing ? root.scrubFrac
                                   : (root.length > 0 ? Math.min(1, root.position / root.length) : 0)
        Rectangle {
            id: track
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width
            height: pr.active ? 6 : 4
            radius: height / 2
            color: Qt.rgba(root.ink.r, root.ink.g, root.ink.b, 0.15)
            Behavior on height { NumberAnimation { duration: 90 } }
            Rectangle {
                width: parent.width * pr.frac; height: parent.height; radius: parent.radius
                color: Kirigami.Theme.highlightColor
            }
        }
        // playhead knob, shown on hover / while dragging
        Rectangle {
            visible: pr.canScrub
            width: seekMouse.pressed ? 16 : 13; height: width; radius: width / 2
            x: Math.max(0, Math.min(pr.width - width, pr.width * pr.frac - width / 2))
            anchors.verticalCenter: parent.verticalCenter
            color: Kirigami.Theme.highlightColor
            border.color: root.ink
            border.width: 1
            opacity: pr.active ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: 90 } }
            Behavior on width { NumberAnimation { duration: 90 } }
        }
        MouseArea {
            id: seekMouse
            anchors.fill: parent
            anchors.topMargin: -6; anchors.bottomMargin: -6   // easier to grab
            enabled: pr.canScrub
            hoverEnabled: true
            preventStealing: true
            cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
            function at(x) { return Math.max(0, Math.min(1, x / width)); }
            onPressed: (m) => root.scrubStart(at(m.x))
            onPositionChanged: (m) => { if (pressed) root.scrubFrac = at(m.x); }
            onReleased: (m) => root.scrubEnd(at(m.x))
            onCanceled: root.scrubEnd(root.scrubFrac)
        }
    }

    component RoundButton: Rectangle {
        id: rb
        property string icon
        property bool primary: false
        property bool enabledState: true
        signal clicked
        width: primary ? 52 : 40
        height: width
        radius: width / 2
        opacity: enabledState ? 1 : 0.35
        readonly property color hi: Kirigami.Theme.highlightColor
        color: primary ? Qt.rgba(hi.r, hi.g, hi.b, rbMouse.containsMouse ? 0.55 : 0.4)
                       : (rbMouse.containsMouse ? root.tileHover : root.tileBg)
        Kirigami.Icon {
            anchors.centerIn: parent
            width: rb.primary ? 22 : 18; height: width
            source: rb.icon
            isMask: true
            color: root.ink
        }
        MouseArea {
            id: rbMouse
            anchors.fill: parent
            hoverEnabled: true
            enabled: rb.enabledState
            cursorShape: Qt.PointingHandCursor
            onClicked: rb.clicked()
        }
    }

    // ---- bar -------------------------------------------------------------------------------------
    compactRepresentation: MouseArea {
        id: bar
        Layout.minimumWidth: Kirigami.Units.gridUnit * 13
        Layout.preferredWidth: Layout.minimumWidth
        Layout.maximumWidth: Layout.minimumWidth
        Layout.fillHeight: true
        hoverEnabled: true
        onContainsMouseChanged: root.hovering = containsMouse
        onClicked: root.expanded = !root.expanded
        RowLayout {
            anchors.fill: parent
            spacing: Kirigami.Units.smallSpacing
            Kirigami.Icon {
                Layout.preferredWidth: Kirigami.Units.iconSizes.small
                Layout.preferredHeight: Layout.preferredWidth
                source: root.playing ? "media-playback-pause" : "media-playback-start"
                isMask: true
                color: workshopPalette.panelInk
                MouseArea {   // the glyph itself plays / pauses
                    anchors.fill: parent
                    anchors.margins: -4
                    cursorShape: Qt.PointingHandCursor
                    onClicked: if (root.player) root.player.PlayPause()
                }
            }
            PlasmaComponents.Label {
                Layout.fillWidth: true
                text: root.track + (root.artist ? "  ·  " + root.artist : "")
                color: workshopPalette.panelInk
                elide: Text.ElideRight
            }
        }
    }

    // ---- hover card (the tooltip) ----------------------------------------------------------------
    toolTipItem: RowLayout {
        spacing: Kirigami.Units.largeSpacing
        Layout.margins: Kirigami.Units.smallSpacing
        Art { Layout.preferredWidth: 64; Layout.preferredHeight: 64; r: 10 }
        ColumnLayout {
            Layout.preferredWidth: Kirigami.Units.gridUnit * 13
            spacing: 2
            PlasmaComponents.Label { Layout.fillWidth: true; text: root.track; font.weight: Font.Medium; elide: Text.ElideRight }
            PlasmaComponents.Label { Layout.fillWidth: true; text: root.artist; opacity: 0.7; elide: Text.ElideRight }
            Progress { Layout.fillWidth: true; Layout.topMargin: 4 }
            PlasmaComponents.Label {
                text: root.fmt(root.position) + " / " + root.fmt(root.length)
                opacity: 0.55
                font: Kirigami.Theme.smallFont
            }
        }
    }

    // ---- full player card -------------------------------------------------------------------------
    fullRepresentation: ColumnLayout {
        Layout.preferredWidth: Kirigami.Units.gridUnit * 18
        Layout.minimumWidth: Kirigami.Units.gridUnit * 16
        spacing: Kirigami.Units.largeSpacing

        Art {
            Layout.alignment: Qt.AlignHCenter
            Layout.preferredWidth: Kirigami.Units.gridUnit * 14
            Layout.preferredHeight: Layout.preferredWidth
            Layout.topMargin: Kirigami.Units.smallSpacing
            r: 16
        }
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 2
            PlasmaComponents.Label {
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignHCenter
                text: root.track || i18n("Nothing playing")
                font.pixelSize: Kirigami.Theme.defaultFont.pixelSize * 1.25
                font.weight: Font.Medium
                elide: Text.ElideRight
            }
            PlasmaComponents.Label {
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignHCenter
                text: root.artist + (root.album ? "  ·  " + root.album : "")
                opacity: 0.7
                elide: Text.ElideRight
            }
        }
        ColumnLayout {
            Layout.fillWidth: true
            Layout.leftMargin: Kirigami.Units.largeSpacing
            Layout.rightMargin: Kirigami.Units.largeSpacing
            spacing: 0
            Progress { Layout.fillWidth: true; seekable: true }
            RowLayout {
                Layout.fillWidth: true
                PlasmaComponents.Label {
                    text: root.fmt(root.shownPosition)
                    opacity: root.scrubbing ? 1 : 0.55
                    color: root.scrubbing ? Kirigami.Theme.highlightColor : Kirigami.Theme.textColor
                    font: Kirigami.Theme.smallFont
                }
                Item { Layout.fillWidth: true }
                PlasmaComponents.Label { text: root.fmt(root.length); opacity: 0.55; font: Kirigami.Theme.smallFont }
            }
        }
        RowLayout {
            Layout.alignment: Qt.AlignHCenter
            spacing: Kirigami.Units.largeSpacing
            RoundButton { icon: "media-skip-backward"; enabledState: root.hasPlayer && root.player.canGoPrevious; onClicked: root.player.Previous() }
            RoundButton { icon: root.playing ? "media-playback-pause" : "media-playback-start"; primary: true; onClicked: root.player.PlayPause() }
            RoundButton { icon: "media-skip-forward"; enabledState: root.hasPlayer && root.player.canGoNext; onClicked: root.player.Next() }
        }
        // which app is playing: click to bring it forward
        Rectangle {
            Layout.alignment: Qt.AlignHCenter
            Layout.bottomMargin: Kirigami.Units.smallSpacing
            implicitWidth: srcRow.implicitWidth + Kirigami.Units.largeSpacing * 2
            implicitHeight: srcRow.implicitHeight + Kirigami.Units.smallSpacing * 2
            radius: height / 2
            color: srcMouse.containsMouse ? root.tileHover : root.tileBg
            RowLayout {
                id: srcRow
                anchors.centerIn: parent
                Kirigami.Icon {
                    source: root.hasPlayer ? (root.player.iconName || "applications-multimedia") : ""
                    Layout.preferredWidth: Kirigami.Units.iconSizes.small
                    Layout.preferredHeight: Layout.preferredWidth
                }
                PlasmaComponents.Label { text: root.hasPlayer ? root.player.identity : ""; font: Kirigami.Theme.smallFont }
            }
            MouseArea {
                id: srcMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: { if (root.player && root.player.canRaise) root.player.Raise(); root.expanded = false; }
            }
        }
    }
}
