// Workshop popups: one motion for every popup, matching the launcher and the cards.
// Open: scale 0.96 -> 1 with a fade in (OutCubic, 160 ms). Close: to 0.97 with a fade out
// (InCubic, 120 ms). Bar popups, menus, notifications and on-screen displays scale and fade;
// tooltips and other small popups only fade (scaling them looks jittery).
// Replaces the stock Sliding popups and Fading popups (workshop-kwin.sh turns those off).
"use strict";

const blacklist = [
    "ksmserver ksmserver",
    "ksmserver-logout-greeter ksmserver-logout-greeter",
    "kscreenlocker_greet kscreenlocker_greet",
    "ksplashqml ksplashqml",
];

function kind(w) {
    const cls = w.windowClass || "";
    if (blacklist.indexOf(cls) >= 0 || cls.indexOf("workshop-launcher") >= 0
            || (w.caption || "").indexOf("workshop-") === 0)
        return "";          // Workshop's own overlays (theme cover, launcher, cards) animate themselves
    if (w.lockScreen || w.outline)
        return "";
    if (w.appletPopup || w.popupMenu || w.dropdownMenu || w.notification || w.criticalNotification
            || w.onScreenDisplay)
        return "scale";
    if (w.popupWindow || w.tooltip || w.splash || w.toolbar)
        return "fade";
    if (!w.managed && !w.utility)
        return "fade";
    return "";
}

const fx = {
    loadConfig() {
        fx.inTime = animationTime(160);
        fx.outTime = animationTime(120);
    },
    added(w) {
        if (effects.hasActiveFullScreenEffect || !w.visible)
            return;
        const k = kind(w);
        if (!k || !effect.grab(w, Effect.WindowAddedGrabRole))
            return;
        const anims = [{ type: Effect.Opacity, from: 0.0, to: 1.0 }];
        if (k === "scale")
            anims.push({ type: Effect.Scale, from: 0.96, to: 1.0 });
        w.workshopIn = animate({ window: w, curve: QEasingCurve.OutCubic, duration: fx.inTime, animations: anims });
    },
    closed(w) {
        if (effects.hasActiveFullScreenEffect || !w.visible || w.skipsCloseAnimation)
            return;
        const k = kind(w);
        if (!k || !effect.grab(w, Effect.WindowClosedGrabRole))
            return;
        if (w.workshopIn) {
            cancel(w.workshopIn);
            delete w.workshopIn;
        }
        const anims = [{ type: Effect.Opacity, from: 1.0, to: 0.0 }];
        if (k === "scale")
            anims.push({ type: Effect.Scale, from: 1.0, to: 0.97 });
        w.workshopOut = animate({ window: w, curve: QEasingCurve.InCubic, duration: fx.outTime, animations: anims });
    },
    dataChanged(w, role) {
        // another effect took the window over: stop ours
        if (role === Effect.WindowAddedGrabRole && w.workshopIn && effect.isGrabbed(w, role)) {
            cancel(w.workshopIn);
            delete w.workshopIn;
        } else if (role === Effect.WindowClosedGrabRole && w.workshopOut && effect.isGrabbed(w, role)) {
            cancel(w.workshopOut);
            delete w.workshopOut;
        }
    },
    init() {
        fx.loadConfig();
        effect.configChanged.connect(fx.loadConfig);
        effects.windowAdded.connect(fx.added);
        effects.windowClosed.connect(fx.closed);
        effects.windowDataChanged.connect(fx.dataChanged);
    },
};
fx.init();
