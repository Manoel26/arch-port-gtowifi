/* extension.js — Gnome File Transferitor
 *
 * Quick Settings tile for the USB file transfer (gtowifi-mtp): the same
 * switch the app has, reachable from the GNOME notification menu without
 * opening anything. The state is the /var/lib/gtowifi/mtp marker the root
 * script keeps; toggling runs `sudo -n gtowifi-mtp on|off` (NOPASSWD).
 *
 * SPDX-License-Identifier: GPL-2.0-or-later
 */
import Gio from 'gi://Gio';
import GLib from 'gi://GLib';
import GObject from 'gi://GObject';

import * as Main from 'resource:///org/gnome/shell/ui/main.js';
import {Extension, gettext as _} from 'resource:///org/gnome/shell/extensions/extension.js';
import {QuickToggle, SystemIndicator} from 'resource:///org/gnome/shell/ui/quickSettings.js';

const MARK = '/var/lib/gtowifi/mtp';
const GTOWIFI_MTP = '/usr/local/sbin/gtowifi-mtp';

const TransferToggle = GObject.registerClass(
class TransferToggle extends QuickToggle {
    constructor(extension) {
        super({
            title: _('File transfer'),
            subtitle: _('Off'),
            iconName: 'folder-remote-symbolic',
            toggleMode: true,
        });
        this._extension = extension;
        // toggleMode flipped `checked` already; it is the desired state.
        this.connect('clicked', () => this._extension.toggle(this.checked));
    }
});

const TransferIndicator = GObject.registerClass(
class TransferIndicator extends SystemIndicator {
    constructor(extension) {
        super();
        // No _addIndicator(): the tile alone, no permanent panel icon.
        this.transferToggle = new TransferToggle(extension);
        this.quickSettingsItems.push(this.transferToggle);
    }
});

export default class FileTransferitorExtension extends Extension {
    enable() {
        this._indicator = new TransferIndicator(this);
        Main.panel.statusArea.quickSettings.addExternalIndicator(this._indicator);
        this._sync();
        this._sourceId = GLib.timeout_add_seconds(GLib.PRIORITY_DEFAULT, 2, () => {
            this._sync();
            return GLib.SOURCE_CONTINUE;
        });
    }

    disable() {
        if (this._sourceId) {
            GLib.source_remove(this._sourceId);
            this._sourceId = 0;
        }
        this._indicator.quickSettingsItems.forEach(item => item.destroy());
        this._indicator.destroy();
        this._indicator = null;
    }

    _on() {
        return Gio.File.new_for_path(MARK).query_exists(null);
    }

    _sync() {
        if (!this._indicator)
            return;
        const on = this._on();
        const toggle = this._indicator.transferToggle;
        toggle.checked = on;
        toggle.subtitle = on ? _('On') : _('Off');
    }

    toggle(want) {
        if (want === this._on()) {
            this._sync();
            return;
        }
        try {
            const proc = Gio.Subprocess.new(
                ['sudo', '-n', GTOWIFI_MTP, want ? 'on' : 'off'],
                Gio.SubprocessFlags.STDOUT_SILENCE |
                Gio.SubprocessFlags.STDERR_SILENCE);
            proc.communicate_utf8_async(null, null, (p, res) => {
                try {
                    p.communicate_utf8_finish(res);
                } catch (e) {
                    console.error(e);
                }
                this._sync();
            });
        } catch (e) {
            console.error(e);
            this._sync();
        }
    }
}
