import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import "../../../../core"
import "../../../../services"
import "../../../../widgets"
import "../../../../widgets/phone"

/**
 * File transfer (MTP) settings page: the same switch as the Quick Settings tile,
 * reachable from Settings > Connected devices.
 */
SettingPage {
    id: root
    title: I18nService.tr("USB & file transfer")

    SettingSection {
        title: I18nService.tr("USB cable")
        SwitchRow {
            title: I18nService.tr("File transfer")
            note: I18nService.tr("Your folders on the computer, over the cable")
            on: FileTransferStatus.enabled
            onFlip: FileTransferStatus.toggle()
        }
        StyledText {
            Layout.fillWidth: true
            Layout.topMargin: 8 * Appearance.effectiveScale
            wrapMode: Text.WordWrap
            text: I18nService.tr("Plug the tablet into a computer with a USB cable to see its folders in the computer’s file manager. The cable’s network (172.16.42.1) stays active while file transfer is on.")
            font.pixelSize: Appearance.font.pixelSize.small
            color: Appearance.colors.colSubtext
        }
    }
}
