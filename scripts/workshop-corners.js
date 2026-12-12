// Workshop hot corners (a KWin script, loaded by the resident workshop-launcher).
// Reports a pointer pushed into a screen corner to the launcher over D-Bus (cornerAction(name));
// what each corner does, if anything, is decided there from ~/.config/workshop/corners.json.
function tell(name) {
    callDBus("org.workshop.Launcher", "/Launcher", "org.workshop.Launcher", "cornerAction", name);
}
// edge numbers: 1 top right, 3 bottom right, 5 bottom left, 7 top left
registerScreenEdge(7, function () { tell("tl"); });
registerScreenEdge(1, function () { tell("tr"); });
registerScreenEdge(5, function () { tell("bl"); });
registerScreenEdge(3, function () { tell("br"); });
