pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import "../core"

/**
 * File transfer (MTP) state for the Quick Settings tile.
 * Reads the /var/lib/gtowifi/mtp marker the gtowifi-mtp root script keeps,
 * and toggles through gtowifi-file-transfer (sudo -n, no password).
 */
Singleton {
    id: root

    readonly property bool enabled: root._enabled
    property bool _enabled: false

    FileView {
        id: marker
        path: "/var/lib/gtowifi/mtp"
        watchChanges: true
        printErrors: false
        onLoaded: root._enabled = true
        onLoadFailed: root._enabled = false
    }

    // watchChanges covers edits to the marker; this timer covers it being
    // created or removed by something else (pShell, the app)
    Timer {
        interval: 2000
        running: true
        repeat: true
        onTriggered: marker.reload()
    }

    function toggle(): void {
        Quickshell.execDetached(["gtowifi-file-transfer", "toggle"]);
        // optimistic update; the marker read corrects within 2 s
        root._enabled = !root._enabled;
    }
}
