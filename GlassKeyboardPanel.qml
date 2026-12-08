import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.Commons
import qs.Commons as Commons

// Local glass surface for Rclone. KeyboardPanel's built-in card has a fixed
// opaque popup color, so this keeps the same basic popup contract while making
// the actual BorderSurface translucent and theme-aware.
PanelWindow {
  id: root
  required property Item anchorItem
  required property QtObject bar
  property var owner: null
  property bool open: false
  property int contentWidth: Style.space(460)
  property int contentHeight: Style.space(460)
  property int padding: Style.spacing.popupPadding
  property bool centerOnBar: false
  default property alias contentItem: holder.children

  screen: anchorItem && anchorItem.QsWindow ? anchorItem.QsWindow.window.screen : null
  visible: root.open
  color: "transparent"
  exclusionMode: ExclusionMode.Ignore
  WlrLayershell.namespace: "omarchy-rclone-glass-panel"
  WlrLayershell.layer: WlrLayer.Overlay
  WlrLayershell.keyboardFocus: root.open ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None
  anchors { top: true; bottom: true; left: true; right: true }

  readonly property real barSize: root.bar && root.bar.barSize ? root.bar.barSize : Style.space(36)
  readonly property point anchorPos: anchorItem && anchorItem.QsWindow
    ? anchorItem.mapToItem(anchorItem.QsWindow.window.contentItem, 0, 0)
    : Qt.point(0, 0)

  function close() { root.open = false }

  MouseArea {
    anchors.fill: parent
    z: -1
    acceptedButtons: Qt.AllButtons
    onPressed: root.close()
  }

  BorderSurface {
    id: card
    x: Math.max(Style.gapsOut, Math.min(root.anchorPos.x, root.width - width - Style.gapsOut))
    y: root.bar && root.bar.position === "bottom"
      ? root.height - root.barSize - height - Style.gapsOut
      : root.barSize + Style.gapsOut
    width: root.contentWidth
    height: root.contentHeight
    color: Qt.rgba(Commons.Color.popups.background.r,
                   Commons.Color.popups.background.g,
                   Commons.Color.popups.background.b, 0.18)
    borderSpec: Border.surfaceSpec("popups", "border",
      Qt.rgba(Commons.Color.popups.border.r,
              Commons.Color.popups.border.g,
              Commons.Color.popups.border.b, 0.72), Math.max(1, Style.space(2)))
    radius: Style.cornerRadius
    padding: root.padding

    Item {
      id: holder
      anchors.fill: parent
    }
  }
}
