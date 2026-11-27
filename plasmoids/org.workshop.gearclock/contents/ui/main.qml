// Exposed-gear clock. The hands are driven by a gear train whose rotations are all
// derived from one time value, so every pair of gears meshes correctly:
//
//   centre:  hour wheel H (72 t, 1 rev / 12 h) behind, minute wheel M (40 t, 1 rev / h)
//   A (20 t) meshes H        B (18 t) meshes M        G (10 t) meshes B
//   E (26 t) seconds wheel, 1 rev / min, carries the small seconds hand; F (12 t) meshes E
//
// Meshing: a gear of N2 teeth placed at angle phi from a gear of N1 teeth turns at
//   theta2 = -(N1/N2) * (theta1 - phi) + phi + 180 + 180/N2
// (the 180/N2 puts a gap of gear 2 where gear 1 has a tooth).
//
// It ticks once a second: `t` steps by 1 with a short OutBack ease, like an escapement.
// Between ticks nothing animates, so idle cost is one small animation per second.
import QtQuick
import QtQuick.Layouts
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.kirigami as Kirigami
import "shared"

PlasmoidItem {
    id: root

    preferredRepresentation: fullRepresentation
    Plasmoid.backgroundHints: PlasmaCore.Types.NoBackground
    toolTipMainText: Qt.formatTime(new Date(), Qt.locale().timeFormat(Locale.ShortFormat))

    WorkshopPalette { id: workshopPalette }

    // local time in seconds; keeps counting up, so rotations never jump backwards
    function localSeconds() {
        const d = new Date();
        return d.getTime() / 1000 - d.getTimezoneOffset() * 60;
    }
    property real t: Math.floor(localSeconds())
    property bool ticking: false
    Behavior on t {
        enabled: root.ticking
        NumberAnimation { duration: 220; easing.type: Easing.OutBack; easing.overshoot: 2.2 }
    }
    Timer {
        interval: 1000 - (Date.now() % 1000) + 5 // first tick on the second boundary
        running: true
        repeat: true
        onTriggered: {
            interval = 1000 - (Date.now() % 1000) + 5;
            const now = Math.floor(root.localSeconds());
            root.ticking = now - root.t < 5; // after sleep/resume, jump instead of spinning
            root.t = now;
        }
    }

    // hand angles (degrees, clockwise from 12 o'clock)
    readonly property real hourA: (t / 120) % 360
    readonly property real minA: (t * 0.1) % 360
    readonly property real secA: (t * 6) % 360

    function mesh(theta1, n1, n2, phi) {
        return -(n1 / n2) * (theta1 - phi) + phi + 180 + 180 / n2;
    }

    fullRepresentation: Item {
        id: clock
        Layout.preferredWidth: Kirigami.Units.gridUnit * 22
        Layout.preferredHeight: Kirigami.Units.gridUnit * 22
        Layout.minimumWidth: Kirigami.Units.gridUnit * 10
        Layout.minimumHeight: Kirigami.Units.gridUnit * 10

        readonly property real rad: Math.min(width, height) / 2 - 2
        readonly property real cx: width / 2
        readonly property real cy: height / 2
        readonly property real m: rad * 0.016  // gear module

        // gear colours per style: carbon = aluminium/titanium, neon = pink/violet/cyan,
        // outline = blueprint line art, metal = brass/steel
        readonly property bool lineArt: workshopPalette.outline
        // minimal: flat greys tinted from the face toward the ink, one gear in the needle colour
        function tone(t) { return Qt.tint(workshopPalette.face, Qt.rgba(workshopPalette.ink.r, workshopPalette.ink.g, workshopPalette.ink.b, t)); }
        readonly property color brass: workshopPalette.minimal ? tone(0.5) : workshopPalette.carbon ? "#b9bec6" : workshopPalette.neon ? Qt.darker(workshopPalette.accent, 1.25)
                                       : lineArt ? workshopPalette.ink : Qt.darker(workshopPalette.warn, 1.35)
        readonly property color brassDark: workshopPalette.minimal ? tone(0.14) : workshopPalette.carbon ? "#4a4f57" : workshopPalette.neon ? workshopPalette.bezel
                                           : lineArt ? workshopPalette.dim : Qt.darker(workshopPalette.warn, 1.9)
        readonly property color steel: workshopPalette.minimal ? tone(0.3) : workshopPalette.carbon ? "#868c95" : workshopPalette.neon ? Qt.darker(workshopPalette.second, 1.3)
                                       : lineArt ? workshopPalette.ink : Qt.lighter(workshopPalette.bezel, 1.5)
        readonly property color anodised: lineArt ? workshopPalette.accent : Qt.darker(workshopPalette.needle, 1.1)

        // gear rotations; H and M carry the hands (rotation 0 = tooth along +x = 3 o'clock,
        // so subtract 90 to line hands up with 12 o'clock)
        readonly property real hRot: root.hourA - 90
        readonly property real mRot: root.minA - 90
        readonly property real eRot: root.secA - 90

        // positions (angles clockwise from +x)
        readonly property real phiA: 200
        readonly property real phiB: -40
        readonly property real phiG: -90
        readonly property real phiF: 0
        function polar(r, deg) { return Qt.point(r * Math.cos(deg * Math.PI / 180), r * Math.sin(deg * Math.PI / 180)); }
        readonly property point posA: polar(m * (72 + 20) / 2, phiA)
        readonly property point posB: polar(m * (40 + 18) / 2, phiB)
        readonly property point posG: Qt.point(posB.x + polar(m * (18 + 10) / 2, phiG).x, posB.y + polar(m * (18 + 10) / 2, phiG).y)
        readonly property point posE: Qt.point(0, rad * 0.56)
        readonly property point posF: Qt.point(posE.x + m * (26 + 12) / 2, posE.y)

        // ---- bezel and plate -------------------------------------------------------------------
        Rectangle {
            visible: !workshopPalette.minimal
            anchors.centerIn: parent
            width: clock.rad * 2
            height: width
            radius: width / 2
            gradient: Gradient {
                GradientStop { position: 0.0; color: Qt.lighter(workshopPalette.bezel, 1.7) }
                GradientStop { position: 0.5; color: workshopPalette.bezel }
                GradientStop { position: 1.0; color: Qt.darker(workshopPalette.bezel, 2.2) }
            }
        }
        CarbonFace {
            visible: workshopPalette.carbon
            anchors.centerIn: parent
            width: clock.rad * 1.88
            height: width
        }
        Rectangle { // minimal: a flat face with a hairline rim
            visible: workshopPalette.minimal
            anchors.centerIn: parent
            width: clock.rad * 2
            height: width
            radius: width / 2
            color: workshopPalette.face
            border.color: Qt.rgba(workshopPalette.ink.r, workshopPalette.ink.g, workshopPalette.ink.b, 0.16)
            border.width: Math.max(1, clock.rad * 0.008)
        }
        Rectangle {
            visible: !workshopPalette.carbon && !workshopPalette.minimal
            anchors.centerIn: parent
            width: clock.rad * 1.88
            height: width
            radius: width / 2
            gradient: Gradient {
                GradientStop { position: 0; color: workshopPalette.faceHi }
                GradientStop { position: 1; color: Qt.darker(workshopPalette.face, 1.3) }
            }
        }

        // ---- back plane: hour wheel and its idler ---------------------------------------------
        Gear {
            teeth: 72; module_: clock.m; outline: clock.lineArt
            cx: clock.cx; cy: clock.cy
            color: clock.brassDark
            rotation: clock.hRot
        }
        Gear {
            teeth: 20; module_: clock.m; outline: clock.lineArt
            cx: clock.cx + clock.posA.x; cy: clock.cy + clock.posA.y
            color: clock.steel
            rotation: root.mesh(clock.hRot, 72, 20, clock.phiA)
        }

        // ---- front plane: minute wheel, its idlers, and the seconds train --------------------
        Gear {
            teeth: 40; module_: clock.m; outline: clock.lineArt
            cx: clock.cx; cy: clock.cy
            color: clock.brass
            rotation: clock.mRot
        }
        Gear {
            id: gearB
            teeth: 18; module_: clock.m; outline: clock.lineArt
            cx: clock.cx + clock.posB.x; cy: clock.cy + clock.posB.y
            color: clock.steel
            rotation: root.mesh(clock.mRot, 40, 18, clock.phiB)
        }
        Gear {
            teeth: 10; module_: clock.m; outline: clock.lineArt
            cx: clock.cx + clock.posG.x; cy: clock.cy + clock.posG.y
            color: clock.anodised
            rotation: root.mesh(gearB.rotation, 18, 10, clock.phiG)
        }
        Gear {
            id: gearE
            teeth: 26; module_: clock.m; outline: clock.lineArt
            cx: clock.cx + clock.posE.x; cy: clock.cy + clock.posE.y
            color: clock.anodised
            rotation: clock.eRot
        }
        Gear {
            teeth: 12; module_: clock.m; outline: clock.lineArt
            cx: clock.cx + clock.posF.x; cy: clock.cy + clock.posF.y
            color: clock.steel
            rotation: root.mesh(clock.eRot, 26, 12, clock.phiF)
        }

        // ---- chapter ring: hour markers above the movement -----------------------------------
        Repeater {
            model: 60
            Item {
                required property int index
                readonly property bool hour: index % 5 === 0
                width: clock.width
                height: clock.height
                rotation: index * 6
                Rectangle {
                    width: Math.max(1, clock.rad * (parent.hour ? 0.035 : 0.012))
                    height: clock.rad * (parent.hour ? 0.11 : 0.045)
                    x: clock.cx - width / 2
                    y: clock.cy - clock.rad * 0.95
                    color: parent.hour ? workshopPalette.ink : workshopPalette.dim
                    antialiasing: true
                }
            }
        }

        // ---- hands -------------------------------------------------------------------------
        // A zero-size pivot at the arbor; rotating it swings the hand about the arbor.
        component Hand: Item {
            id: hand
            property real angle: 0
            property real length: 0.5
            property real thickness: 0.04
            property real tail: 0.12
            property color color: workshopPalette.ink
            property point centre: Qt.point(clock.cx, clock.cy)
            property real scaleR: clock.rad
            x: centre.x
            y: centre.y
            width: 0
            height: 0
            rotation: angle
            Rectangle {
                width: Math.max(2, hand.scaleR * hand.thickness)
                height: hand.scaleR * (hand.length + hand.tail)
                radius: width / 2
                x: -width / 2
                y: -hand.scaleR * hand.length
                color: hand.color
                antialiasing: true
            }
        }
        Hand { angle: root.hourA; length: 0.48; thickness: 0.055; color: workshopPalette.ink }
        Hand { angle: root.minA; length: 0.78; thickness: 0.035; color: workshopPalette.ink }
        // small seconds on the seconds wheel
        Hand {
            angle: root.secA
            centre: Qt.point(clock.cx + clock.posE.x, clock.cy + clock.posE.y)
            scaleR: clock.m * 13
            length: 0.95; thickness: 0.09; tail: 0.25
            color: workshopPalette.ink  // white: the seconds wheel itself is orange
        }
        Rectangle { // centre cap
            width: clock.rad * 0.07; height: width; radius: width / 2
            anchors.centerIn: parent
            color: workshopPalette.needle
            border.color: Qt.darker(workshopPalette.needle, 1.6)
        }
    }
}
