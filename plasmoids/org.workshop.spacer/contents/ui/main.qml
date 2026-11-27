// Drop-in for Plasma's panel spacer (org.kde.plasma.panelspacer), same config keys.
//
// Plasma's expanding spacers size themselves so the group between two of them is centred,
// but they measure each widget by its size hints only. Panel Colorizer pads islands with
// Layout.leftMargin / rightMargin, which the stock spacer leaves out, so the middle island
// ended up off-centre (by half the difference in padding between the left and right groups).
// This version adds each widget's layout margins. Panel Colorizer is set to treat this
// plugin as its island separator (islandSeparatorWidget).
import QtQuick
import QtQuick.Layouts
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.plasmoid
import org.kde.kirigami as Kirigami

PlasmoidItem {
    id: root

    readonly property bool horizontal: Plasmoid.formFactor !== PlasmaCore.Types.Vertical
    readonly property bool expanding: Plasmoid.configuration.expanding
    readonly property bool editMode: Plasmoid.containment.corona?.editMode ?? false

    Layout.fillWidth: expanding
    Layout.fillHeight: expanding
    Layout.minimumWidth: editMode ? Kirigami.Units.gridUnit * 2 : 1
    Layout.minimumHeight: editMode ? Kirigami.Units.gridUnit * 2 : 1
    Layout.preferredWidth: horizontal ? (expanding ? optimalSize : Plasmoid.configuration.length) : 0
    Layout.preferredHeight: horizontal ? 0 : (expanding ? optimalSize : Plasmoid.configuration.length)
    preferredRepresentation: fullRepresentation
    fullRepresentation: Item {}

    // the panel's GridLayout
    readonly property GridLayout panelLayout: {
        let c = root.parent;
        while (c) {
            if (c instanceof GridLayout)
                return c;
            c = c.parent;
        }
        return null;
    }

    function isSpacer(child) {
        const n = child.applet?.plasmoid?.pluginName;
        return n === "org.workshop.spacer" || n === "org.kde.plasma.panelspacer";
    }

    // A fixed gap between islands is only needed when both sides have a visible widget before
    // the next expanding spacer. Next to a hidden island (e.g. no music playing) it would
    // just push the centre island off-centre, so it hides itself.
    readonly property bool dangling: {
        if (expanding || !panelLayout)
            return false;
        const kids = Array.from(panelLayout.children);
        const me = kids.findIndex(c => c.applet?.plasmoid === Plasmoid);
        if (me < 0)
            return false;
        function sideHasWidget(step) {
            for (let i = me + step; i >= 0 && i < kids.length; i += step) {
                const c = kids[i];
                if (!c.visible || !c.applet)
                    continue;
                if (isSpacer(c)) {
                    if (c.applet.plasmoid.configuration.expanding)
                        return false;
                    continue;
                }
                return true;
            }
            return false;
        }
        return !sideHasWidget(-1) || !sideHasWidget(1);
    }
    Plasmoid.status: dangling && !editMode ? PlasmaCore.Types.HiddenStatus : PlasmaCore.Types.PassiveStatus

    function isExpandingSpacer(child) {
        const p = child.applet?.plasmoid;
        return p && (p.pluginName === "org.workshop.spacer" || p.pluginName === "org.kde.plasma.panelspacer")
               && p.configuration.expanding;
    }

    readonly property real optimalSize: {
        if (!panelLayout || !expanding)
            return Plasmoid.configuration.length;
        let spacers = 0;
        let mine = null;
        const sizes = [0];
        for (const child of panelLayout.children) {
            if (!child.visible)
                continue;
            if (isExpandingSpacer(child)) {
                if (child.applet.plasmoid === Plasmoid)
                    mine = spacers;
                sizes.push(0);
                spacers += 1;
            } else if (horizontal) {
                const L = child.Layout;
                sizes[sizes.length - 1] += Math.min(L.maximumWidth, Math.max(L.minimumWidth, L.preferredWidth))
                                           + L.leftMargin + L.rightMargin + panelLayout.columnSpacing;
            } else {
                const L = child.Layout;
                sizes[sizes.length - 1] += Math.min(L.maximumHeight, Math.max(L.minimumHeight, L.preferredHeight))
                                           + L.topMargin + L.bottomMargin + panelLayout.rowSpacing;
            }
        }
        if (mine === null)
            return 0;
        // the outer groups count double, so the groups between spacers end up centred
        sizes[0] *= 2;
        sizes[sizes.length - 1] *= 2;
        const total = horizontal ? panelLayout.width : panelLayout.height;
        return Math.max(0, total / spacers - sizes[mine] / 2 - sizes[mine + 1] / 2);
    }

    Rectangle { // visible only while editing the panel, like the stock spacer
        anchors.fill: parent
        color: Kirigami.Theme.highlightColor
        opacity: 0.2
        visible: root.editMode
    }
}
