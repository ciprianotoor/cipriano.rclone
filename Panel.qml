import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui

Panel {
  id: root
  moduleName: "rclone.activity"
  ipcTarget: "rclone.activity"
  manageIpc: false
  property var anchorItem: null
  property var hostWidget: null
  property var recentFiles: []
  property string lastAction: ""
  property string lastPath: ""
  property int lastDeletes: 0
  property string transfer: ""
  property string transfers: "No hay archivos sincronizándose ahora"
  property string serviceState: "comprobando…"
  property bool settingsOpen: false
  property bool rcloneInstalled: false
  property bool rcloneChecked: false
  property bool rsyncInstalled: false
  property bool rsyncChecked: false
  property var mimeHandlers: []
  property string settingsStatus: ""
  readonly property string mountPath: Quickshell.env("HOME") + "/OneDrive"
  readonly property string mimeHelper: Quickshell.env("HOME") + "/.config/omarchy/plugins/rclone.activity/scripts/rclone-mime-apps.py"
  readonly property string icon: "󰆼"
  readonly property string tooltip: "Rclone: " + serviceState + " · clic derecho: ajustes" + (transfer === "" ? "" : " · " + transfer)
  function openFromHotkey() { settingsOpen = false; root.controller.show(); refresh() }
  function toggle() { opened ? close() : openFromHotkey() }
  function close() { root.controller.hide() }
  function showSettings() {
    settingsOpen = true
    root.controller.show()
    settingsStatus = "Cargando aplicaciones…"
    mimeList.running = true
    rcloneCheck.running = true
    rsyncCheck.running = true
  }
  function handlerIndex(handler) {
    if (!handler || !handler.apps) return -1
    for (var i = 0; i < handler.apps.length; i++) {
      if (handler.apps[i].id === handler.default) return i
    }
    return -1
  }
  function refresh() {
    serviceCheck.running = true
    stats.running = true
    log.running = false
    Qt.callLater(function() { log.running = true })
  }
  function openWeb() { root.lastAction = "Interfaz web abierta"; if (root.bar) root.bar.run("rclone gui") }
  Process {
    id: serviceCheck
    command: ["systemctl", "--user", "is-active", "rclone-onedrive.service"]
    stdout: StdioCollector { onStreamFinished: root.serviceState = text.trim() === "active" ? "activo" : "detenido" }
  }
  Process {
    id: stats
    command: ["rclone", "rc", "--url", "http://127.0.0.1:5572", "core/stats"]
    stdout: StdioCollector {
      onStreamFinished: {
        try {
          var v = JSON.parse(text)
          var b = Number(v.bytes || 0)
          root.transfer = b > 0 ? (b / 1048576).toFixed(1) + " MiB transferidos" : "sin transferencias"
          var deletes = Number(v.deletes || 0)
          if (deletes > root.lastDeletes && root.lastDeletes > 0) root.lastAction = "Archivo eliminado de OneDrive"
          root.lastDeletes = deletes
          var active = v.transferring || []
          if (active.length > 0) {
            var names = []
            for (var i = 0; i < Math.min(active.length, 6); i++) {
              var item = active[i]
              var remoteName = String(item.name || item.path || "archivo en transferencia")
              var localName = remoteName.indexOf("/") === 0 ? remoteName : root.mountPath + "/" + remoteName
              names.push(localName)
            }
            root.transfers = names.join("\n")
          } else {
            root.transfers = "No hay archivos sincronizándose ahora"
          }
        } catch (e) {
          root.transfer = "sin estadísticas"
          root.transfers = "No se pudieron consultar las transferencias"
        }
      }
    }
  }
  Process {
    id: log
    command: [Quickshell.env("HOME") + "/.local/bin/rclone-latest-activity.sh"]
    stdout: StdioCollector {
      onStreamFinished: {
        var lines = text.trim().split("\n")
        var entries = []
        for (var i = 0; i < lines.length; i++) {
          var line = lines[i].trim()
          var fields = line.split("|")
          if (fields.length < 3) continue
          var path = fields.slice(2).join("|")
          if (path === "") continue
          entries.unshift({ time: fields[0], action: fields[1], path: path })
        }
        root.recentFiles = entries
        if (entries.length > 0) root.lastPath = entries[0].path
      }
    }
  }
  Process { id: openActivity; command: ["xdg-open", root.lastPath]; onExited: root.lastAction = "Actividad abierta" }
  Process { id: openFolder; command: ["xdg-open", root.mountPath] }
  Process {
    id: mimeList
    command: ["python3", root.mimeHelper, "list"]
    stdout: StdioCollector {
      onStreamFinished: {
        try {
          root.mimeHandlers = JSON.parse(text).types
          root.settingsStatus = ""
        } catch (error) {
          root.settingsStatus = "No se pudieron leer las aplicaciones disponibles"
        }
      }
    }
    stderr: StdioCollector { id: mimeListErrors }
    onExited: function(exitCode) {
      if (exitCode !== 0) root.settingsStatus = mimeListErrors.text.trim() || "Error al consultar aplicaciones"
    }
  }
  Process {
    id: mimeSet
    command: []
    stderr: StdioCollector { id: mimeSetErrors }
    onExited: function(exitCode) {
      if (exitCode === 0) {
        root.settingsStatus = "Aplicación predeterminada actualizada"
        mimeList.running = true
      } else {
        root.settingsStatus = mimeSetErrors.text.trim() || "No se pudo cambiar la aplicación predeterminada"
      }
    }
  }
  Process {
    id: rcloneCheck
    command: ["rclone", "version"]
    stdout: StdioCollector {}
    onExited: function(exitCode) {
      root.rcloneInstalled = exitCode === 0
      root.rcloneChecked = true
    }
  }
  Process {
    id: rsyncCheck
    command: ["rsync", "--version"]
    stdout: StdioCollector {}
    onExited: function(exitCode) {
      root.rsyncInstalled = exitCode === 0
      root.rsyncChecked = true
    }
  }
  readonly property string homeActivityLog: Quickshell.env("HOME") + "/.local/state/rclone/activity.log"
  Timer { interval: 1000; running: true; repeat: true; onTriggered: root.refresh() }
  Component.onCompleted: refresh()
  KeyboardPanel {
    id: panel
    anchorItem: root.anchorItem
    owner: root.hostWidget || root
    bar: root.bar
    open: root.opened
    centerOnBar: false
    contentWidth: Style.space(460)
    contentHeight: Style.space(460)
    content: StackLayout {
      anchors.fill: parent
      anchors.margins: Style.space(10)
      currentIndex: root.settingsOpen ? 1 : 0
      Column {
        Layout.fillWidth: true
        Layout.fillHeight: true
        clip: true
        Column {
          id: contentColumn
          width: parent.width - Style.space(12)
          anchors.left: parent.left
          anchors.leftMargin: Style.space(6)
      spacing: Style.space(12)
      Row {
        width: parent.width
        spacing: Style.space(10)
        Text { text: "󰆼"; textFormat: Text.PlainText; color: Commons.Color.accent; font.pixelSize: 30 }
        Column {
          spacing: Style.space(2)
          Text { text: "RCLONE"; textFormat: Text.PlainText; color: root.bar.foreground; font.pixelSize: Style.font.title; font.bold: true }
          Text { text: "OneDrive"; textFormat: Text.PlainText; color: Qt.darker(root.bar.foreground, 1.35); font.pixelSize: 12 }
        }
        Item { Layout.fillWidth: true }
        Text { text: root.serviceState === "activo" ? "● ACTIVO" : "● DETENIDO"; textFormat: Text.PlainText; color: root.serviceState === "activo" ? Commons.Color.accent : Commons.Color.urgent; font.pixelSize: 12; font.bold: true }
        Rectangle {
          width: Style.space(82)
          height: Style.space(28)
          radius: Style.space(6)
          color: settingsHeaderMouse.containsMouse
            ? Style.hoverStateColor(root.bar.foreground, Commons.Color.accent)
            : Style.normalFillFor(root.bar.foreground, Commons.Color.accent)
          Text {
            anchors.centerIn: parent
            text: "⚙ Ajustes"
            textFormat: Text.PlainText
            color: root.bar.foreground
            font.pixelSize: 11
            font.bold: true
          }
          MouseArea {
            id: settingsHeaderMouse
            anchors.fill: parent
            hoverEnabled: true
            onClicked: root.showSettings()
          }
        }
      }
      Rectangle {
        width: parent.width
        height: 1
        color: Qt.darker(root.bar.foreground, 3.0)
      }
      Rectangle {
        width: parent.width
        height: Style.space(64)
        radius: Style.space(8)
        color: Qt.darker(root.bar.foreground, 3.5)
        border.width: 1
        border.color: Qt.darker(root.bar.foreground, 2.8)
        Column {
          anchors.fill: parent
          anchors.margins: Style.space(10)
          spacing: Style.space(4)
          Text { text: "ACTIVIDAD"; textFormat: Text.PlainText; color: Qt.darker(root.bar.foreground, 1.4); font.pixelSize: 11; font.bold: true }
          Text { text: root.transfer === "" ? "Sin transferencias" : root.transfer; textFormat: Text.PlainText; color: Commons.Color.accent; font.bold: true }
          Text { text: "Destino  " + root.mountPath; textFormat: Text.PlainText; color: Qt.darker(root.bar.foreground, 1.25); font.pixelSize: 11 }
        }
      }
      Text { text: "TRANSFERENCIAS"; textFormat: Text.PlainText; color: Qt.darker(root.bar.foreground, 1.4); font.pixelSize: 11; font.bold: true }
      Rectangle {
        width: parent.width
        height: Style.space(52)
        radius: Style.space(8)
        color: Qt.darker(root.bar.foreground, 3.8)
        Text { id: transferText; anchors.fill: parent; anchors.margins: Style.space(10); text: root.transfers; textFormat: Text.PlainText; color: root.bar.foreground; height: Style.space(32); maximumLineCount: 2; elide: Text.ElideRight; wrapMode: Text.NoWrap; clip: true }
      }
      Text { text: "ACTIVIDAD RECIENTE · CLIC PARA ABRIR"; textFormat: Text.PlainText; color: Qt.darker(root.bar.foreground, 1.4); font.pixelSize: 11; font.bold: true }
      Rectangle {
        width: parent.width
        height: Style.space(112)
        radius: Style.space(7)
        color: Style.normalFillFor(root.bar.foreground, Commons.Color.background)
        ListView {
          id: activityList
          anchors.fill: parent
          anchors.margins: Style.space(4)
          clip: true
          model: root.recentFiles
          spacing: Style.space(3)
          ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
          delegate: Rectangle {
            required property var modelData
            width: activityList.width
            height: Style.space(32)
            radius: Style.space(5)
            color: activityMouse.containsMouse && activityMouse.enabled
              ? Style.hoverFillFor(root.bar.foreground, Commons.Color.accent)
              : Style.normalFillFor(root.bar.foreground, Commons.Color.background)
            Text {
              anchors.fill: parent
              anchors.margins: Style.space(8)
              text: modelData.time + "  " + modelData.action + "  " + modelData.path
              textFormat: Text.PlainText
              color: root.bar.foreground
              maximumLineCount: 1
              elide: Text.ElideMiddle
              verticalAlignment: Text.AlignVCenter
              clip: true
            }
            MouseArea {
              id: activityMouse
              anchors.fill: parent
              enabled: modelData.action !== "Eliminado"
              hoverEnabled: enabled
              cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
              onClicked: {
                root.lastPath = modelData.path
                openActivity.command = ["xdg-open", root.lastPath]
                openActivity.running = true
                root.close()
              }
            }
          }
        }
        Text {
          anchors.centerIn: parent
          visible: root.recentFiles.length === 0
          text: root.lastAction !== "" ? root.lastAction : "Sin actividad reciente"
          textFormat: Text.PlainText
          color: Qt.darker(root.bar.foreground, 1.25)
        }
      }
      Row {
        spacing: Style.space(8)
        Rectangle {
          width: Style.space(112); height: Style.space(30); radius: Style.space(6); color: webMouse.containsMouse ? Style.hoverStateColor(root.bar.foreground, Commons.Color.accent) : Style.normalFillFor(root.bar.foreground, Commons.Color.accent)
          Behavior on color { ColorAnimation { duration: Style.duration(160) } }
          Text { anchors.centerIn: parent; text: "Interfaz web"; textFormat: Text.PlainText; color: root.bar.foreground; font.pixelSize: 11; font.bold: true }
          MouseArea { id: webMouse; anchors.fill: parent; hoverEnabled: true; onClicked: { root.openWeb(); root.close() } }
        }
        Rectangle {
          width: Style.space(112); height: Style.space(30); radius: Style.space(6); color: folderMouse.containsMouse ? Style.hoverStateColor(root.bar.foreground, Commons.Color.accent) : Style.normalFillFor(root.bar.foreground, Commons.Color.background)
          Behavior on color { ColorAnimation { duration: Style.duration(160) } }
          Text { anchors.centerIn: parent; text: "Abrir carpeta"; textFormat: Text.PlainText; color: root.bar.foreground; font.pixelSize: 11 }
          MouseArea { id: folderMouse; anchors.fill: parent; hoverEnabled: true; onClicked: { root.lastAction = "Carpeta OneDrive abierta"; openFolder.command = ["xdg-open", root.mountPath]; openFolder.running = true; root.close() } }
        }
        Rectangle {
          width: Style.space(34); height: Style.space(30); radius: Style.space(6); color: refreshMouse.containsMouse ? Style.hoverStateColor(root.bar.foreground, Commons.Color.accent) : Style.normalFillFor(root.bar.foreground, Commons.Color.background)
          Behavior on color { ColorAnimation { duration: Style.duration(160) } }
          Text { anchors.centerIn: parent; text: "↻"; textFormat: Text.PlainText; color: root.bar.foreground; font.pixelSize: 18 }
          MouseArea { id: refreshMouse; anchors.fill: parent; hoverEnabled: true; onClicked: { root.lastAction = "Actividad actualizada"; root.refresh(); root.close() } }
        }
      }
        }
      }
      Column {
        Layout.fillWidth: true
        Layout.fillHeight: true
        clip: true
        spacing: Style.space(8)
        Row {
          width: parent.width
          spacing: Style.space(8)
          Rectangle {
            width: Style.space(72); height: Style.space(28); radius: Style.space(6)
            color: backMouse.containsMouse ? Style.hoverStateColor(root.bar.foreground, Commons.Color.accent) : Style.normalFillFor(root.bar.foreground, Commons.Color.background)
            Text { anchors.centerIn: parent; text: "← Volver"; textFormat: Text.PlainText; color: root.bar.foreground; font.pixelSize: 11 }
            MouseArea { id: backMouse; anchors.fill: parent; hoverEnabled: true; onClicked: root.settingsOpen = false }
          }
          Text { text: "CONFIGURACIÓN"; textFormat: Text.PlainText; color: root.bar.foreground; font.pixelSize: Style.font.title; font.bold: true; verticalAlignment: Text.AlignVCenter }
        }
        Rectangle { width: parent.width; height: 1; color: Qt.darker(root.bar.foreground, 3.0) }
        Text { text: "SINCRONIZACIÓN"; textFormat: Text.PlainText; color: Qt.darker(root.bar.foreground, 1.4); font.pixelSize: 11; font.bold: true }
        Text {
          width: parent.width
          text: "Rclone: " + (root.rcloneChecked ? (root.rcloneInstalled ? "instalado" : "no instalado") : "comprobando") +
            "  ·  Rsync: " + (root.rsyncChecked ? (root.rsyncInstalled ? "instalado" : "no instalado") : "comprobando")
          textFormat: Text.PlainText
          color: root.bar.foreground
          wrapMode: Text.WordWrap
        }
        Text {
          width: parent.width
          text: "Para OneDrive se usa rclone bisync; rsync no se conecta directamente al servicio."
          textFormat: Text.PlainText
          color: Qt.darker(root.bar.foreground, 1.25)
          wrapMode: Text.WordWrap
          font.pixelSize: 11
        }
        Text {
          width: parent.width
          text: "La sincronización local está pausada. El montaje actual usa ~/OneDrive; antes de activar bisync hay que resolver el acceso al remoto y evitar usar el montaje FUSE como carpeta local."
          textFormat: Text.PlainText
          color: Qt.darker(root.bar.foreground, 1.25)
          wrapMode: Text.WordWrap
          font.pixelSize: 11
        }
        Rectangle {
          visible: root.rcloneChecked && !root.rcloneInstalled
          width: Style.space(124); height: Style.space(28); radius: Style.space(6)
          color: installMouse.containsMouse ? Style.hoverStateColor(root.bar.foreground, Commons.Color.accent) : Style.normalFillFor(root.bar.foreground, Commons.Color.accent)
          Text { anchors.centerIn: parent; text: "Instalar rclone"; textFormat: Text.PlainText; color: root.bar.foreground; font.pixelSize: 11; font.bold: true }
          MouseArea {
            id: installMouse
            anchors.fill: parent
            hoverEnabled: true
            onClicked: if (root.bar) root.bar.run("xdg-terminal-exec omarchy pkg add rclone")
          }
        }
        Rectangle { width: parent.width; height: 1; color: Qt.darker(root.bar.foreground, 3.0) }
        Text { text: "APLICACIONES PARA ARCHIVOS OFFICE"; textFormat: Text.PlainText; color: Qt.darker(root.bar.foreground, 1.4); font.pixelSize: 11; font.bold: true }
        ListView {
          id: mimeListView
          width: parent.width
          height: Style.space(188)
          clip: true
          model: root.mimeHandlers
          spacing: Style.space(3)
          ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
          delegate: Row {
            required property var modelData
            width: mimeListView.width
            height: Style.space(32)
            spacing: Style.space(8)
            Text {
              width: Style.space(48)
              text: "." + modelData.extension
              textFormat: Text.PlainText
              color: root.bar.foreground
              font.pixelSize: 11
              verticalAlignment: Text.AlignVCenter
            }
            ComboBox {
              id: handlerChoice
              width: parent.width - Style.space(56)
              height: parent.height
              model: modelData.apps
              textRole: "name"
              currentIndex: root.handlerIndex(modelData)
              enabled: modelData.apps.length > 0
              onActivated: function(index) {
                var app = modelData.apps[index]
                mimeSet.command = ["python3", root.mimeHelper, "set", modelData.extension, app.id]
                mimeSet.running = true
              }
            }
          }
        }
        Text {
          width: parent.width
          text: root.settingsStatus
          visible: root.settingsStatus !== ""
          textFormat: Text.PlainText
          color: root.settingsStatus.indexOf("No se pudo") === 0 || root.settingsStatus.indexOf("rclone MIME") === 0
            ? Commons.Color.urgent : Qt.darker(root.bar.foreground, 1.3)
          wrapMode: Text.WordWrap
          font.pixelSize: 10
        }
      }
    }
  }
}
