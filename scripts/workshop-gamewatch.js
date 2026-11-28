// Workshop game mode watcher (a KWin script, loaded by the resident workshop-launcher).
// Reports windows that go fullscreen, and when the last such window of a process closes, to
// the launcher over D-Bus (gameWindow(pid, started)). Whether a process is a game is decided
// there (workshop-gamemode checks for Steam's app id), so video players etc. are ignored.
const tracked = {};   // pid -> number of fullscreen windows seen

function report(pid, started) {
    callDBus("org.workshop.Launcher", "/Launcher", "org.workshop.Launcher", "gameWindow", pid, started);
}

function check(w) {
    if (!w || !w.fullScreen || !w.pid || w.workshopSeen)
        return;
    w.workshopSeen = true;
    tracked[w.pid] = (tracked[w.pid] || 0) + 1;
    report(w.pid, true);
}

function watch(w) {
    if (!w || !w.normalWindow)
        return;
    w.fullScreenChanged.connect(function () { check(w); });
    check(w);
}

workspace.windowList().forEach(watch);
workspace.windowAdded.connect(watch);
workspace.windowRemoved.connect(function (w) {
    if (!w || !w.workshopSeen || !tracked[w.pid])
        return;
    tracked[w.pid] -= 1;
    if (tracked[w.pid] <= 0) {
        delete tracked[w.pid];
        report(w.pid, false);
    }
});
