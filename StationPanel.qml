import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs.Commons
import qs.Ui
import "StationModel.js" as StationModel

Item {
  id: root

  property var shell: null
  property var manifest: null
  property bool opened: false
  property var status: ({})
  property bool playerRunning: false
  property string errorText: ""
  property string copiedUrl: ""
  readonly property var host: StationModel.hostView(status)
  readonly property var visibility: StationModel.visibilityView(status)
  readonly property string hostPath: Qt.resolvedUrl("subwave-host").toString().replace(/^file:\/\//, "")
  readonly property string playerPath: Qt.resolvedUrl("subwave-player").toString().replace(/^file:\/\//, "")
  readonly property string playerStatusPath: Quickshell.env("XDG_RUNTIME_DIR") + "/omarchy-subwave/status.json"
  readonly property color background: Color.menu.background
  readonly property color foreground: Color.menu.text
  readonly property color border: Color.menu.border
  readonly property color scrim: Color.menu.scrim
  readonly property color accent: Color.accent
  readonly property color faint: Qt.rgba(foreground.r, foreground.g, foreground.b, 0.035)
  readonly property color hairline: Qt.rgba(foreground.r, foreground.g, foreground.b, 0.10)
  readonly property int cardWidth: Math.min(Style.space(560), panel.width - Style.gapsOut * 2)

  function open(payloadJson) {
    opened = true
    errorText = ""
    copiedUrl = ""
    // The last known state paints at once; the real one replaces it a moment later.
    if (!cachedProcess.running) cachedProcess.running = true
    Qt.callLater(function() { keys.reset() })
  }

  function close() {
    opened = false
  }

  function dismiss() {
    close()
    if (shell && typeof shell.hide === "function") shell.hide((manifest && manifest.id) || StationModel.PLUGIN_ID)
  }

  function refresh() {
    if (opened && !statusProcess.running) statusProcess.running = true
  }

  function applyStatus(raw) {
    try {
      if (typeof raw !== "string" || raw.length > 262144) return
      var parsed = JSON.parse(raw || "{}")
      if (parsed && typeof parsed === "object") status = parsed
    } catch (error) {}
  }

  function applyPlayer(raw) {
    try {
      if (typeof raw !== "string" || raw.length > 65536) return
      playerRunning = JSON.parse(raw || "{}").running === true
    } catch (error) {}
  }

  // `action` is a subwave-host command line such as "start" or "open admin".
  // Everything but opening a page or copying runs in a terminal, so the panel
  // gets out of its way.
  function runHost(action) {
    if (!action || hostProcess.running) return
    var words = String(action).split(" ")
    errorText = ""
    hostProcess.leavesPanel = words[0] !== "copy"
    hostProcess.command = [hostPath].concat(words)
    hostProcess.running = true
  }

  function copyUrl() {
    if (!visibility.url) return
    copiedUrl = visibility.url
    runHost("copy " + visibility.url)
  }

  function toggleListening() {
    if (playerProcess.running) return
    if (playerRunning) playerProcess.command = [playerPath, "stop"]
    else if (host.canListen) playerProcess.command = [playerPath, "play", host.web, "My station"]
    else return
    errorText = ""
    playerProcess.running = true
  }

  function primaryAction() {
    if (host.action) runHost(host.action)
    else if (host.canListen || playerRunning) toggleListening()
  }

  FileView {
    path: root.playerStatusPath
    watchChanges: true
    atomicWrites: true
    printErrors: false
    onLoaded: root.applyPlayer(text())
    onFileChanged: reload()
  }

  Process {
    id: cachedProcess
    command: [root.hostPath, "cached"]
    stdout: StdioCollector { id: cachedOutput; waitForEnd: true }
    onExited: {
      root.applyStatus(cachedOutput.text)
      root.refresh()
    }
  }

  Process {
    id: statusProcess
    command: [root.hostPath, "status"]
    stdout: StdioCollector { id: statusOutput; waitForEnd: true }
    onExited: function(exitCode) {
      if (exitCode === 0) root.applyStatus(statusOutput.text)
    }
  }

  Process {
    id: hostProcess
    property bool leavesPanel: false
    command: []
    stderr: StdioCollector { id: hostError; waitForEnd: true }
    onExited: function(exitCode) {
      if (exitCode !== 0) {
        root.copiedUrl = ""
        root.errorText = StationModel.singleLine(hostError.text, 200) || "That did not work"
      } else if (leavesPanel) root.dismiss()
    }
  }

  Process {
    id: playerProcess
    command: []
    stdout: StdioCollector { id: playerOutput; waitForEnd: true }
    stderr: StdioCollector { id: playerError; waitForEnd: true }
    onExited: function(exitCode) {
      if (exitCode === 0) root.applyPlayer(playerOutput.text)
      else root.errorText = StationModel.singleLine(playerError.text, 200) || "Could not start playback"
    }
  }

  Timer {
    interval: 5000
    repeat: true
    running: root.opened
    onTriggered: root.refresh()
  }

  component Badge: BorderSurface {
    id: badge
    property string label: ""
    property bool lit: false
    implicitWidth: badgeText.implicitWidth + Style.spacing.md * 2
    implicitHeight: badgeText.implicitHeight + Style.spacing.xs * 2
    radius: Style.cornerRadius
    color: "transparent"
    borderSpec: Border.flat(lit ? root.accent : root.hairline, 1)

    Text {
      id: badgeText
      anchors.centerIn: parent
      text: badge.label
      color: badge.lit ? root.accent : root.foreground
      opacity: badge.lit ? 1 : 0.62
      font.family: Style.font.menuFamily
      font.pixelSize: Style.font.caption
      font.bold: true
    }
  }

  component PanelButton: Button {
    id: panelButton
    focusable: true
    bordered: true
    foreground: root.foreground
    accent: root.accent
    fontFamily: Style.font.menuFamily
    fontSize: Style.font.caption

    // The kit's focus state is a fill and border close to hover, faint next
    // to these bordered buttons and lost on a lit one (LISTEN). Tab focus
    // gets an outline of its own, outside the button so nothing moves.
    Rectangle {
      readonly property real gap: Math.max(2, Style.space(2))
      visible: panelButton.activeFocus
      anchors.fill: parent
      anchors.margins: -gap
      radius: panelButton.radius > 0 ? panelButton.radius + gap : 0
      color: "transparent"
      border.width: Math.max(2, Style.space(2))
      border.color: panelButton.accent
    }
  }

  PanelWindow {
    id: panel
    visible: root.opened
    anchors { top: true; bottom: true; left: true; right: true }
    color: "transparent"
    WlrLayershell.namespace: "omarchy-subwave"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: root.opened ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
    exclusionMode: ExclusionMode.Ignore

    Rectangle { anchors.fill: parent; color: root.scrim }
    MouseArea { anchors.fill: parent; onClicked: root.dismiss() }

    BorderSurface {
      id: card
      width: root.cardWidth
      height: content.implicitHeight + Style.spacing.panelPadding * 2
      anchors.centerIn: parent
      radius: Style.cornerRadius
      color: root.background
      borderSpec: Border.surfaceSpec("menu", "border", root.border, Math.max(1, Style.space(2)))

      MouseArea { anchors.fill: parent; onClicked: keys.reset() }

      KeyScope {
        id: keys
        anchors.fill: parent
        onCloseRequested: root.dismiss()
        onPrimaryRequested: root.primaryAction()

        Column {
          id: content
          anchors.left: parent.left
          anchors.right: parent.right
          anchors.top: parent.top
          anchors.margins: Style.spacing.panelPadding
          spacing: Style.spacing.md

          Item {
            width: parent.width
            implicitHeight: Math.max(titleText.implicitHeight, stateBadge.implicitHeight)

            Text {
              id: titleText
              anchors.left: parent.left
              anchors.verticalCenter: parent.verticalCenter
              text: "SUB/WAVE"
              color: root.foreground
              font.family: Style.font.menuFamily
              font.pixelSize: Style.font.title
              font.bold: true
            }

            Badge {
              id: stateBadge
              anchors.right: parent.right
              anchors.verticalCenter: parent.verticalCenter
              label: root.host.badge
              lit: root.host.live
            }
          }

          BorderSurface {
            width: parent.width
            implicitHeight: stationBlock.implicitHeight + Style.spacing.md * 2
            color: root.faint
            radius: Style.cornerRadius
            borderSpec: Border.flat(root.hairline, 1)

            Column {
              id: stationBlock
              anchors.left: parent.left
              anchors.right: parent.right
              anchors.verticalCenter: parent.verticalCenter
              anchors.leftMargin: Style.spacing.md
              anchors.rightMargin: Style.spacing.md
              spacing: Style.spacing.sm

              Text {
                width: parent.width
                text: root.host.headline
                color: root.foreground
                font.family: Style.font.menuFamily
                font.pixelSize: Style.font.body
                font.bold: true
                wrapMode: Text.Wrap
                maximumLineCount: 2
                elide: Text.ElideRight
              }

              Text {
                visible: text !== ""
                width: parent.width
                text: root.host.detail
                color: root.foreground
                opacity: 0.62
                font.family: Style.font.menuFamily
                font.pixelSize: Style.font.caption
                wrapMode: Text.Wrap
              }

              Flow {
                width: parent.width
                spacing: Style.spacing.sm

                PanelButton {
                  visible: root.host.actionLabel !== ""
                  text: root.host.actionLabel
                  active: true
                  enabled: !hostProcess.running
                  onClicked: root.runHost(root.host.action)
                }

                PanelButton {
                  visible: root.host.canListen || root.playerRunning
                  text: root.playerRunning ? "STOP LISTENING" : "LISTEN"
                  active: !root.playerRunning
                  enabled: !playerProcess.running
                  onClicked: root.toggleListening()
                }

                PanelButton {
                  visible: root.host.canOpen && root.host.state === "on-air"
                  text: "ADMIN ↗"
                  tooltipText: "Open the admin console"
                  onClicked: root.runHost("open admin")
                }

                PanelButton {
                  visible: root.host.canOpen && root.host.state === "on-air"
                  text: "PLAYER ↗"
                  tooltipText: "Open the web player"
                  onClicked: root.runHost("open listen")
                }

                PanelButton {
                  visible: root.host.canStop
                  text: "STOP STATION"
                  foreground: Color.urgent
                  accent: Color.urgent
                  enabled: !hostProcess.running
                  onClicked: root.runHost("stop")
                }
              }
            }
          }

          BorderSurface {
            visible: root.visibility.available
            width: parent.width
            implicitHeight: visibilityBlock.implicitHeight + Style.spacing.md * 2
            color: root.faint
            radius: Style.cornerRadius
            borderSpec: Border.flat(root.hairline, 1)

            Column {
              id: visibilityBlock
              anchors.left: parent.left
              anchors.right: parent.right
              anchors.verticalCenter: parent.verticalCenter
              anchors.leftMargin: Style.spacing.md
              anchors.rightMargin: Style.spacing.md
              spacing: Style.spacing.sm

              Badge {
                label: root.visibility.badge + (root.visibility.temporary ? " · TEMPORARY" : "")
                lit: root.visibility.isPublic
              }

              Text {
                width: parent.width
                text: root.visibility.headline
                color: root.foreground
                font.family: Style.font.menuFamily
                font.pixelSize: Style.font.body
                font.bold: true
                elide: Text.ElideMiddle
              }

              Text {
                width: parent.width
                text: root.visibility.detail
                color: root.foreground
                opacity: 0.62
                font.family: Style.font.menuFamily
                font.pixelSize: Style.font.caption
                wrapMode: Text.Wrap
              }

              Flow {
                width: parent.width
                spacing: Style.spacing.sm

                PanelButton {
                  text: root.visibility.actionLabel
                  active: !root.visibility.isPublic
                  enabled: !hostProcess.running
                  onClicked: root.runHost("tunnel")
                }

                PanelButton {
                  visible: root.visibility.url !== ""
                  text: root.copiedUrl === root.visibility.url ? "COPIED" : "COPY ADDRESS"
                  onClicked: root.copyUrl()
                }
              }
            }
          }

          Text {
            visible: root.errorText !== ""
            width: parent.width
            text: root.errorText
            color: Color.urgent
            font.family: Style.font.menuFamily
            font.pixelSize: Style.font.caption
            wrapMode: Text.Wrap
          }
        }
      }
    }
  }
}
