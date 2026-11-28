// Workshop snap layouts: the KWin side (a KWin script, loaded by the resident workshop-launcher,
// which draws the layouts and snap assist in its own overlay).
//
//   Meta+Z      tell the launcher to show the layouts for the active window
//   dragging    while a window is moved and the pointer is at the top middle of the screen (just
//               under the bar), report the pointer to the launcher, which shows the layouts and
//               lights the space under it; on drop, the launcher snaps the window there
//
// Each report carries what the launcher needs: the window, the screen and its work area, and
// the other windows on that screen and desktop (for snap assist). Moving windows is done by the
// launcher with one-shot scripts. The pointer is only watched while a window is being dragged.
const L = ["org.workshop.Launcher", "/Launcher", "org.workshop.Launcher"];
const MAXIMIZE_AREA = 2;   // KWin.MaximizeArea

function snappable(w) {
    return w && w.normalWindow && !w.fullScreen && w.moveable && w.resizeable && !w.specialWindow;
}

function rect(r) {
    return { x: Math.round(r.x), y: Math.round(r.y), width: Math.round(r.width), height: Math.round(r.height) };
}

function info(w, output) {
    const desk = workspace.currentDesktop;
    const others = [];
    const order = workspace.stackingOrder;
    for (let i = order.length - 1; i >= 0; --i) {   // top first
        const o = order[i];
        if (o === w || !snappable(o) || o.skipTaskbar || o.output !== output)
            continue;
        if (!o.onAllDesktops && o.desktops.indexOf(desk) < 0)
            continue;
        others.push({ id: String(o.internalId), caption: o.caption,
                      app: o.desktopFileName || o.resourceClass || "", minimized: o.minimized });
    }
    return {
        id: String(w.internalId),
        screen: output.name,
        screenGeometry: rect(output.geometry),
        area: rect(workspace.clientArea(MAXIMIZE_AREA, output, desk)),
        others: others
    };
}

registerShortcut("Workshop Snap Layouts", "Workshop: snap layouts for the active window", "Meta+Z", function () {
    const w = workspace.activeWindow;
    if (snappable(w))
        callDBus(L[0], L[1], L[2], "snapOpen", JSON.stringify(info(w, w.output)));
});

// ---- dragging -------------------------------------------------------------------------------
let dragging = null;     // the window being moved
let reporting = false;   // the pointer has been in the zone during this move
let last = 0;

function watch(w) {
    if (!w || !w.normalWindow)
        return;
    w.interactiveMoveResizeStarted.connect(function () {
        if (w.move && snappable(w)) {
            dragging = w;
            reporting = false;
            workspace.cursorPosChanged.connect(onCursor);   // only while a window is dragged
        }
    });
    w.interactiveMoveResizeFinished.connect(function () {
        if (dragging !== w)
            return;
        workspace.cursorPosChanged.disconnect(onCursor);
        if (reporting)
            callDBus(L[0], L[1], L[2], "snapDrop", JSON.stringify(info(w, w.output)));
        dragging = null;
        reporting = false;
    });
}
workspace.windowList().forEach(watch);
workspace.windowAdded.connect(watch);

function onCursor() {
    if (!dragging)
        return;
    const p = workspace.cursorPos;
    const now = Date.now();
    if (now - last < 30)   // about 30 reports a second is plenty
        return;
    const output = workspace.screenAt(p);
    const area = workspace.clientArea(MAXIMIZE_AREA, output, workspace.currentDesktop);
    // in the zone: at or above the top of the work area (over the bar), middle half of the screen
    const zone = p.y <= area.y + 8 && Math.abs(p.x - (area.x + area.width / 2)) < area.width / 4;
    if (!zone && !reporting)
        return;
    last = now;
    reporting = true;
    const msg = info(dragging, output);
    msg.cursor = { x: Math.round(p.x), y: Math.round(p.y) };
    msg.zone = zone;
    callDBus(L[0], L[1], L[2], "snapDrag", JSON.stringify(msg));
}
