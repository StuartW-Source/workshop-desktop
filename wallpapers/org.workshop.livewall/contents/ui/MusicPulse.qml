// Workshop Live: how loud the music is right now, for the wallpaper's beat. Plasma's own audio
// peak meter on the speakers (no extra process), and only while a media player is playing, so
// notification sounds and calls don't set it off and nothing is measured in silence. Loaded by
// main.qml only while the effect runs; if Plasma's audio or media modules are missing it just
// doesn't load and the wallpaper stays still.
import QtQuick
import org.kde.plasma.private.volume as PA
import org.kde.plasma.private.mpris as Mpris

Item {
    id: pulse
    Mpris.Mpris2Model { id: mpris }
    readonly property bool playing: !!mpris.currentPlayer
                                    && mpris.currentPlayer.playbackStatus === Mpris.PlaybackStatus.Playing
    PA.VolumeMonitor {
        id: meter
        target: pulse.playing ? PA.PreferredDevice.sink : null
    }
    readonly property real peak: playing ? meter.volume : 0   // 0..1
}
