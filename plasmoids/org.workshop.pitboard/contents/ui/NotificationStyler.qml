/*
    Workshop notification popups: Plasma's popups restyled as Workshop cards, in the OSD and
    launcher style. Plasma's dialog frame is hidden and a card drawn behind the content: the
    card colour of the theme, a faint edge, an accent stripe on the left that shrinks as the
    popup's time runs out (amber for critical ones, which don't time out), and the app icon in
    a soft accent disc. Plasma's own timeout bar and heading background give way to it.

    Only the look changes: the popups are still Plasma's (actions, replies, progress, history,
    do-not-disturb). The notifications applet's QML is compiled into it and can't be replaced,
    so this follows its popups as they're made and dresses each one; loaded by the quick panel
    (which is in every Workshop layout). If a Plasma update renames what this looks for, the
    parts it can't find simply stay Plasma's.
*/
import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import plasma.applet.org.kde.plasma.notifications as Notifications

Item {
    id: styler

    readonly property var instantiator: Notifications.Globals.popupInstantiator
    property bool square: false   // the terminal widget style (Kissa): square cards

    function walk(item, fn) {
        if (!item)
            return;
        fn(item);
        const kids = item.children || [];
        for (let i = 0; i < kids.length; ++i)
            walk(kids[i], fn);
    }

    function hideFrame(popup) {
        const kids = popup.contentItem.children;
        for (let i = 0; i < kids.length; ++i) {
            const c = kids[i];
            if (c !== popup.mainItem && c.objectName !== "workshopCard" && String(c).indexOf("DialogBackground") >= 0)
                c.visible = false;   // Plasma's dialog frame behind the content
        }
    }

    function dress(popup) {
        if (!popup || !popup.contentItem || !popup.mainItem)
            return;
        const kids = popup.contentItem.children;
        for (let i = 0; i < kids.length; ++i)
            if (kids[i].objectName === "workshopCard")
                return;   // the quick panel on the other screen got here first
        card.createObject(popup.contentItem, { popup: popup });
        hideFrame(popup);
        popup.visibleChanged.connect(() => { if (popup.visible) hideFrame(popup); });
        walk(popup.mainItem, it => {
            if (it.completionFraction !== undefined && it.parent)   // Plasma's timeout bar
                it.parent.visible = false;
            else if (it.closeButtonTooltip !== undefined)            // the heading row
                discIcon(it);
            else if (it.topInset !== undefined && it.background && it.contentItem
                     && it.contentItem.closeButtonTooltip !== undefined)
                it.background.visible = false;                       // the heading's own background
            else if (it.implicitWidth === 4 && it.color !== undefined && it.Layout.rowSpan === 3)
                it.opacity = 0;                                      // the critical bar: the stripe shows it
        });
    }

    function discIcon(row) {
        const icon = row.children[0];
        if (!icon || icon.source === undefined)
            return;
        icon.Layout.leftMargin = 5;
        icon.Layout.rightMargin = 5;
        disc.createObject(icon, {});
    }

    Component {
        id: disc
        Rectangle {
            anchors.centerIn: parent
            width: parent.width + 10
            height: width
            radius: width / 2
            z: -1
            color: Qt.rgba(Kirigami.Theme.highlightColor.r, Kirigami.Theme.highlightColor.g, Kirigami.Theme.highlightColor.b, 0.16)
        }
    }

    Component {
        id: card
        Item {
            id: c
            objectName: "workshopCard"
            property var popup
            anchors.fill: parent
            z: -1
            Kirigami.Theme.colorSet: Kirigami.Theme.View
            Kirigami.Theme.inherit: false
            readonly property color base: Kirigami.Theme.backgroundColor
            readonly property color ink: Kirigami.Theme.textColor
            readonly property bool light: base.hslLightness > 0.5
            readonly property color cardSolid: light ? Qt.lighter(base, 1.03) : Qt.darker(base, 1.45)
            readonly property var mi: popup ? popup.modelInterface : null
            readonly property bool critical: !!mi && mi.urgency === 4   // NotificationManager CriticalUrgency (a bit flag: low 1, normal 2, critical 4)
            readonly property color stripe: critical ? Kirigami.Theme.neutralTextColor : Kirigami.Theme.highlightColor
            readonly property real timeLeft: {
                const r = mi ? Number(mi.remainingTime) : NaN, t = mi ? Number(mi.timeout) : 0;
                return (critical || !(t > 0) || !isFinite(r)) ? 1 : Math.max(0, Math.min(1, r / t));
            }

            Rectangle {
                anchors.fill: parent
                radius: styler.square ? 3 : 14
                color: Qt.rgba(c.cardSolid.r, c.cardSolid.g, c.cardSolid.b, 0.97)
                border.color: Qt.rgba(c.ink.r, c.ink.g, c.ink.b, 0.10)
                border.width: 1
            }
            Rectangle {   // the track the stripe shrinks along
                x: 4; y: 14; width: 3; height: parent.height - 28; radius: 1.5
                color: Qt.rgba(c.stripe.r, c.stripe.g, c.stripe.b, 0.15)
                Rectangle {
                    width: parent.width; radius: 1.5
                    height: parent.height * c.timeLeft
                    color: c.stripe
                }
            }
        }
    }

    Connections {
        target: styler.instantiator
        function onObjectAdded(index, object) { styler.dress(object); }
    }
    Component.onCompleted: {
        for (let i = 0; i < instantiator.count; ++i)
            dress(instantiator.objectAt(i));
    }
}
