import QtQuick
import QtQuick.Controls
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs.Commons
import qs.Ui

Panel {
  id: root
  moduleName: "io.github.ofilafoo.idle-timer"
  ipcTarget: "io.github.ofilafoo.idle-timer"

  property int screensaverMinutes: 15
  property bool editingMinutes: false
  property bool cursorActive: false
  property int focusIndex: 0
  property int actionIndex: 0
  property bool idleEnabled: true
  property bool screensaverEnabled: true
  property bool idleNow: false
  property bool idleCycleRunning: false
  property bool screensaverRunning: false
  property int secondsIdle: 0
  property int stayAwakeUntil: 0
  property int nowEpoch: Math.floor(Date.now() / 1000)
  property int pendingDelayMinutes: -1
  property int presetIndex: 0
  property int stayAwakeIndex: 0
  property real wheelAccumulator: 0
  property string operationError: ""
  readonly property var presets: [5, 10, 15, 30, 60]
  readonly property var stayAwakeOptions: [30, 60, 120]
  readonly property int lockMinutes: screensaverMinutes * 2
  readonly property int secondsRemaining: Math.max(0, screensaverMinutes * 60 - secondsIdle)
  readonly property string countdownText: {
    var minutes = Math.floor(secondsRemaining / 60)
    var seconds = secondsRemaining % 60
    return minutes + ":" + (seconds < 10 ? "0" : "") + seconds
  }
  readonly property string statusText: {
    if (operationError !== "") return "ERROR · " + operationError
    if (!idleEnabled) {
      if (stayAwakeUntil > 0) {
        var remaining = Math.max(0, stayAwakeUntil - nowEpoch)
        return "STAY AWAKE · " + Math.ceil(remaining / 60) + " MIN LEFT"
      }
      return "IDLE DISABLED"
    }
    if (!screensaverEnabled) return "SCREENSAVER DISABLED"
    if (screensaverRunning) return "SCREENSAVER RUNNING"
    if (idleNow) return "SCREENSAVER IN " + countdownText
    return "ACTIVE · " + screensaverMinutes + " MIN"
  }

  function reportProcess(name, exitCode, errorText) {
    if (exitCode === 0) {
      root.operationError = ""
      return
    }
    var detail = String(errorText || "").trim()
    if (detail === "") detail = "exit " + exitCode
    if (detail.length > 100) detail = detail.substring(0, 97) + "..."
    root.operationError = name + ": " + detail
    console.warn("Idle Timer " + name + " failed (exit " + exitCode + "): " + detail)
  }

  function refresh() {
    if (!readConfig.running)
      readConfig.running = true
    if (!idleStatusProcess.running)
      idleStatusProcess.running = true
    if (!screensaverStatusProcess.running)
      screensaverStatusProcess.running = true
    if (!stayAwakeStatusProcess.running)
      stayAwakeStatusProcess.running = true
  }

  function setDelay(value) {
    var minutes = Math.max(1, Math.min(60, Math.round(value)))
    root.screensaverMinutes = minutes

    if (setConfig.running) {
      root.pendingDelayMinutes = minutes
      return
    }

    root.pendingDelayMinutes = -1
    setConfig.command = [
      Quickshell.env("HOME") + "/.config/omarchy/plugins/io.github.ofilafoo.idle-timer/cycle-timer",
      String(minutes)
    ]
    setConfig.running = true
  }

  function beginMinuteEdit() {
    minuteInput.text = String(root.screensaverMinutes)
    root.editingMinutes = true
    Qt.callLater(function() {
      minuteInput.forceActiveFocus()
      minuteInput.selectAll()
    })
  }

  function commitMinuteEdit(restorePanelFocus) {
    if (!root.editingMinutes) return
    var value = parseInt(minuteInput.text, 10)
    root.editingMinutes = false
    if (!isNaN(value) && value >= 1 && value <= 60)
      root.setDelay(value)
    if (restorePanelFocus === true)
      keyCatcher.forceActiveFocus()
  }

  function cancelMinuteEdit() {
    root.editingMinutes = false
    keyCatcher.forceActiveFocus()
  }

  function moveCursor(delta) {
    root.focusIndex = Math.max(0, Math.min(6, root.focusIndex + delta))
  }

  function moveCursorHorizontal(delta) {
    if (root.focusIndex === 3) {
      root.screensaverMinutes = Math.max(1, Math.min(60, root.screensaverMinutes + delta))
      saveDebounce.restart()
    } else if (root.focusIndex === 4) {
      root.presetIndex = Math.max(0, Math.min(root.presets.length - 1, root.presetIndex + delta))
    } else if (root.focusIndex === 5) {
      root.stayAwakeIndex = Math.max(0, Math.min(root.stayAwakeOptions.length - 1, root.stayAwakeIndex + delta))
    } else if (root.focusIndex === 6) {
      root.actionIndex = Math.max(0, Math.min(1, root.actionIndex + delta))
    }
  }

  function toggleIdle() {
    if (idleToggleProcess.running) return
    root.idleEnabled = !root.idleEnabled
    root.screensaverEnabled = root.idleEnabled
    idleToggleProcess.command = [
      Quickshell.env("HOME") + "/.config/omarchy/plugins/io.github.ofilafoo.idle-timer/stay-awake-for",
      root.idleEnabled ? "resume" : "indefinite"
    ]
    idleToggleProcess.running = true
  }

  function toggleScreensaver() {
    if (screensaverToggleProcess.running) return
    if (!root.idleEnabled && !root.screensaverEnabled) return
    root.screensaverEnabled = !root.screensaverEnabled
    screensaverToggleProcess.command = [
      "omarchy-toggle", "screensaver-off", root.screensaverEnabled ? "off" : "on"
    ]
    screensaverToggleProcess.running = true
  }

  function stayAwakeFor(minutes) {
    if (idleToggleProcess.running) return
    root.idleEnabled = false
    root.screensaverEnabled = false
    idleToggleProcess.command = [
      Quickshell.env("HOME") + "/.config/omarchy/plugins/io.github.ofilafoo.idle-timer/stay-awake-for",
      String(minutes)
    ]
    idleToggleProcess.running = true
  }

  function choosePreset(index) {
    if (index < 0 || index >= root.presets.length) return
    root.presetIndex = index
    root.setDelay(root.presets[index])
  }

  function startScreensaver() {
    root.close()
    if (!screensaverProcess.running)
      screensaverProcess.running = true
  }

  function lockNow() {
    root.close()
    if (!lockProcess.running)
      lockProcess.running = true
  }

  function toggleFromPointer() {
    if (root.opened) {
      root.close()
      return
    }

    root.open()
    // KeyboardPanel needs a short Exclusive-focus prime for keyboard/IPC
    // summons. A pointer-opened panel already has pointer ownership, so make
    // bar click-forwarding available immediately instead of swallowing a
    // rapid second click during that 75 ms window.
    panel.focusPrimed = true
  }

  function activateCursor() {
    if (root.focusIndex === 0) {
      root.toggleIdle()
    } else if (root.focusIndex === 1) {
      root.toggleScreensaver()
    } else if (root.focusIndex === 2) {
      root.beginMinuteEdit()
    } else if (root.focusIndex === 4) {
      root.choosePreset(root.presetIndex)
    } else if (root.focusIndex === 5) {
      root.stayAwakeFor(root.stayAwakeOptions[root.stayAwakeIndex])
    } else if (root.focusIndex === 6) {
      if (root.actionIndex === 0) root.startScreensaver()
      else root.lockNow()
    }
  }

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  Component.onCompleted: refresh()
  onOpenedChanged: {
    if (opened) {
      refresh()
      root.editingMinutes = false
      root.focusIndex = 0
      root.actionIndex = 0
      root.presetIndex = Math.max(0, root.presets.indexOf(root.screensaverMinutes))
      root.stayAwakeIndex = 0
      root.cursorActive = false
    }
  }

  Process {
    id: readConfig
    command: [
      "jq", "-r",
      "(.idle.screensaver // 900) / 60 | round",
      Quickshell.env("HOME") + "/.config/omarchy/shell.json"
    ]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        var value = parseInt(String(text).trim(), 10)
        if (!isNaN(value) && !setConfig.running && root.pendingDelayMinutes < 0)
          root.screensaverMinutes = Math.max(1, Math.min(60, value))
      }
    }
  }

  Process {
    id: setConfig
    stderr: StdioCollector { id: setConfigError; waitForEnd: true }
    onExited: function(exitCode) {
      root.reportProcess("timing", exitCode, setConfigError.text)
      if (root.pendingDelayMinutes >= 0) {
        var next = root.pendingDelayMinutes
        root.pendingDelayMinutes = -1
        Qt.callLater(function() { root.setDelay(next) })
      } else {
        root.refresh()
      }
    }
  }

  Process {
    id: idleStatusProcess
    command: ["omarchy-shell", "idle", "status"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        try {
          var state = JSON.parse(String(text || "{}"))
          root.idleEnabled = state.enabled === true
          root.idleNow = state.idle === true
          root.idleCycleRunning = state.inIdleCycle === true
          root.screensaverRunning = state.screensaverStarted === true
        } catch (error) {}
      }
    }
  }

  Process {
    id: screensaverStatusProcess
    command: ["bash", "-c", "if omarchy-toggle-enabled screensaver-off; then echo disabled; else echo enabled; fi"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: root.screensaverEnabled = String(text).trim() === "enabled"
    }
  }

  Process {
    id: stayAwakeStatusProcess
    command: [
      "bash", "-c",
      "test -f \"$HOME/.local/state/omarchy/io.github.ofilafoo.idle-timer/stay-awake-until\" && cat \"$HOME/.local/state/omarchy/io.github.ofilafoo.idle-timer/stay-awake-until\" || echo 0"
    ]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        var value = parseInt(String(text).trim(), 10)
        root.stayAwakeUntil = isNaN(value) ? 0 : value
      }
    }
  }

  Process {
    id: idleToggleProcess
    stderr: StdioCollector { id: idleToggleError; waitForEnd: true }
    onExited: function(exitCode) {
      root.reportProcess("idle control", exitCode, idleToggleError.text)
      root.refresh()
    }
  }

  Process {
    id: screensaverToggleProcess
    stderr: StdioCollector { id: screensaverToggleError; waitForEnd: true }
    onExited: function(exitCode) {
      root.reportProcess("screensaver control", exitCode, screensaverToggleError.text)
      root.refresh()
    }
  }


  Timer {
    id: saveDebounce
    interval: 180
    repeat: false
    onTriggered: root.setDelay(root.screensaverMinutes)
  }

  Timer {
    interval: 3000
    running: root.opened
    repeat: true
    onTriggered: root.refresh()
  }

  IdleMonitor {
    id: activityMonitor
    enabled: root.idleEnabled
    timeout: 1
    respectInhibitors: true
    onIsIdleChanged: {
      root.secondsIdle = isIdle ? 1 : 0
      root.refresh()
    }
  }

  Timer {
    interval: 1000
    running: root.idleEnabled && activityMonitor.isIdle
    repeat: true
    onTriggered: {
      root.secondsIdle = root.secondsIdle + 1
      root.nowEpoch = Math.floor(Date.now() / 1000)
    }
  }

  Timer {
    interval: 1000
    running: root.opened && !root.idleEnabled
    repeat: true
    onTriggered: root.nowEpoch = Math.floor(Date.now() / 1000)
  }

  Process {
    id: screensaverProcess
    command: ["omarchy-launch-screensaver", "force"]
    stderr: StdioCollector { id: screensaverError; waitForEnd: true }
    onExited: function(exitCode) { root.reportProcess("start screensaver", exitCode, screensaverError.text) }
  }

  Process {
    id: lockProcess
    command: ["omarchy", "system", "lock"]
    stderr: StdioCollector { id: lockError; waitForEnd: true }
    onExited: function(exitCode) { root.reportProcess("lock", exitCode, lockError.text) }
  }

  BarIconButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: !root.idleEnabled ? "󰒳" : (root.screensaverRunning ? "󱄄" : "󰒲")
    opacity: root.idleEnabled ? 1.0 : 0.55
    tooltipText: root.operationError !== "" ? root.operationError : (!root.idleEnabled ? "Automation disabled"
      : (!root.screensaverEnabled ? "Screensaver disabled" : "Screensaver after " + root.screensaverMinutes + " min")
      )
    onPressed: function(mouseButton) {
      if (mouseButton === Qt.LeftButton) root.toggleFromPointer()
      else if (mouseButton === Qt.RightButton) root.toggleIdle()
    }
    onWheelMoved: function(delta) {
      var wheel = Util.wheelSteps(root.wheelAccumulator, delta)
      root.wheelAccumulator = wheel.remainder
      if (wheel.steps === 0) return
      root.setDelay(root.screensaverMinutes + wheel.steps * 5)
    }
  }

  KeyboardPanel {
    id: panel
    anchorItem: button
    owner: root
    bar: root.bar
    open: root.opened
    focusTarget: keyCatcher
    contentWidth: panel.fittedContentWidth(Style.space(380))
    contentHeight: panel.fittedContentHeight(panelColumn.implicitHeight)

    PanelKeyCatcher {
      id: keyCatcher
      anchors.fill: parent
      blocked: minuteInput.activeFocus
      onMoveRequested: function(dx, dy) {
        if (!root.cursorActive) {
          root.cursorActive = true
          return
        }
        if (dy !== 0) root.moveCursor(dy)
        else if (dx !== 0) root.moveCursorHorizontal(dx)
      }
      onActivateRequested: if (root.cursorActive) root.activateCursor()
      onCloseRequested: root.close()
      onTabRequested: function(direction) { root.switchPanel(direction) }
      onTextKey: function(value) {
        if (root.focusIndex !== 2 || !/^\d$/.test(value)) return
        root.beginMinuteEdit()
        Qt.callLater(function() {
          minuteInput.text = value
          minuteInput.select(1, 1)
        })
      }

      Column {
        id: panelColumn
        width: parent.width
        spacing: Style.space(14)

        Item {
          width: parent.width
          implicitHeight: Math.max(heroIcon.implicitHeight, heroLabels.implicitHeight)

          Text {
            id: heroIcon
            text: "󰒲"
            color: root.bar.foreground
            font.family: root.bar.fontFamily
            font.pixelSize: Style.font.display
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
          }

          Column {
            id: heroLabels
            anchors.left: heroIcon.right
            anchors.leftMargin: Style.space(14)
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            spacing: Style.space(2)

            Text {
              text: "Idle Timer"
              color: root.bar.foreground
              font.family: root.bar.fontFamily
              font.pixelSize: Style.font.title
              font.bold: true
              width: parent.width
            }

            Text {
              text: root.statusText
              color: Qt.darker(root.bar.foreground, 1.4)
              font.family: root.bar.fontFamily
              font.pixelSize: Style.font.caption
              font.bold: true
              font.letterSpacing: 1.2
              width: parent.width
            }
          }
        }

        PanelSeparator {
          foreground: root.bar.foreground
        }

        Column {
          width: parent.width
          spacing: Style.space(2)

          PanelSectionHeader {
            text: "AUTOMATION"
            foreground: root.bar.foreground
            fontFamily: root.bar.fontFamily
          }

          CursorSurface {
            id: idleToggleRow
            width: parent.width
            implicitHeight: Math.max(idleToggleLabel.implicitHeight, idleToggle.implicitHeight)
            hasCursor: root.cursorActive && root.focusIndex === 0
            foreground: root.bar.foreground
            outline: true

            MouseArea {
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onEntered: {
                root.cursorActive = true
                root.focusIndex = 0
              }
              onClicked: root.toggleIdle()
            }

            Text {
              id: idleToggleLabel
              text: "Idle detection"
              color: root.bar.foreground
              font.family: root.bar.fontFamily
              font.pixelSize: Style.font.body
              anchors.left: parent.left
              anchors.leftMargin: Style.space(6)
              anchors.verticalCenter: parent.verticalCenter
            }

            ToggleSwitch {
              id: idleToggle
              checked: root.idleEnabled
              busy: idleToggleProcess.running
              hasCursor: idleToggleRow.hasCursor
              foreground: root.bar.foreground
              anchors.right: parent.right
              anchors.rightMargin: Style.space(6)
              anchors.verticalCenter: parent.verticalCenter
              onHovered: function(isHovered) {
                if (isHovered) {
                  root.cursorActive = true
                  root.focusIndex = 0
                }
              }
              onToggled: root.toggleIdle()
            }
          }

          CursorSurface {
            id: screensaverToggleRow
            width: parent.width
            implicitHeight: Math.max(screensaverToggleLabel.implicitHeight, screensaverToggle.implicitHeight)
            hasCursor: root.cursorActive && root.focusIndex === 1
            foreground: root.bar.foreground
            outline: true

            MouseArea {
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onEntered: {
                root.cursorActive = true
                root.focusIndex = 1
              }
              onClicked: root.toggleScreensaver()
            }

            Text {
              id: screensaverToggleLabel
              text: "Screensaver"
              color: root.bar.foreground
              font.family: root.bar.fontFamily
              font.pixelSize: Style.font.body
              anchors.left: parent.left
              anchors.leftMargin: Style.space(6)
              anchors.verticalCenter: parent.verticalCenter
            }

            ToggleSwitch {
              id: screensaverToggle
              checked: root.screensaverEnabled
              busy: screensaverToggleProcess.running
              hasCursor: screensaverToggleRow.hasCursor
              foreground: root.bar.foreground
              anchors.right: parent.right
              anchors.rightMargin: Style.space(6)
              anchors.verticalCenter: parent.verticalCenter
              onHovered: function(isHovered) {
                if (isHovered) {
                  root.cursorActive = true
                  root.focusIndex = 1
                }
              }
              onToggled: root.toggleScreensaver()
            }
          }

        }

        PanelSeparator {
          foreground: root.bar.foreground
        }

        Column {
          id: timingControls
          width: parent.width
          spacing: Style.space(6)
          opacity: root.idleEnabled && root.screensaverEnabled ? 1.0 : 0.45

          Item {
            width: parent.width
            implicitHeight: Math.max(delayHeader.implicitHeight, delayValue.implicitHeight, minuteInput.implicitHeight)

            PanelSectionHeader {
              id: delayHeader
              text: "SCREENSAVER"
              foreground: root.bar.foreground
              fontFamily: root.bar.fontFamily
              anchors.left: parent.left
              anchors.verticalCenter: parent.verticalCenter
            }

            Button {
              id: delayValue
              visible: !root.editingMinutes
              text: Math.round(delaySlider.dragging ? delaySlider.liveValue : root.screensaverMinutes) + " min"
              foreground: root.bar.foreground
              fontFamily: root.bar.fontFamily
              fontSize: Style.font.caption
              horizontalPadding: Style.space(6)
              verticalPadding: Style.space(2)
              hasCursor: root.cursorActive && root.focusIndex === 2
              anchors.right: parent.right
              anchors.verticalCenter: parent.verticalCenter
              onClicked: root.beginMinuteEdit()
              onHovered: function(isHovered) {
                if (isHovered) {
                  root.cursorActive = true
                  root.focusIndex = 2
                }
              }
            }

            TextField {
              id: minuteInput
              visible: root.editingMinutes
              width: Style.space(72)
              foreground: root.bar.foreground
              font.family: root.bar.fontFamily
              horizontalAlignment: TextInput.AlignHCenter
              inputMethodHints: Qt.ImhDigitsOnly
              validator: IntValidator { bottom: 1; top: 60 }
              anchors.right: parent.right
              anchors.rightMargin: Style.space(6)
              anchors.verticalCenter: parent.verticalCenter

              onAccepted: root.commitMinuteEdit(true)
              onActiveFocusChanged: {
                if (!activeFocus && root.editingMinutes)
                  root.commitMinuteEdit(false)
              }
              Keys.onEscapePressed: function(event) {
                root.cancelMinuteEdit()
                event.accepted = true
              }
            }
          }

          CursorSurface {
            id: delaySliderRow
            width: parent.width
            height: delaySlider.implicitHeight + Style.spacing.controlGap
            hasCursor: root.cursorActive && root.focusIndex === 3
            foreground: root.bar.foreground
            outline: true

            PanelSlider {
              id: delaySlider
              bar: root.bar
              anchors.fill: parent
              anchors.leftMargin: Style.space(6)
              anchors.rightMargin: Style.space(6)
              minimum: 1
              maximum: 60
              step: 1
              value: root.screensaverMinutes
              integer: true
              tickCount: 7
              onReleased: function(value) { root.setDelay(value) }
            }

            HoverHandler {
              onHoveredChanged: if (hovered) {
                root.cursorActive = true
                root.focusIndex = 3
              }
            }
          }

          Row {
            id: presetRow
            width: parent.width
            spacing: Style.space(4)

            Repeater {
              model: root.presets

              Button {
                required property int modelData
                required property int index
                width: (presetRow.width - presetRow.spacing * (root.presets.length - 1)) / root.presets.length
                text: modelData + "m"
                foreground: root.bar.foreground
                fontFamily: root.bar.fontFamily
                fontSize: Style.font.caption
                horizontalPadding: Style.space(4)
                verticalPadding: Style.space(3)
                bordered: true
                active: root.screensaverMinutes === modelData
                hasCursor: root.cursorActive && root.focusIndex === 4 && root.presetIndex === index
                onClicked: root.choosePreset(index)
                onHovered: function(isHovered) {
                  if (isHovered) {
                    root.cursorActive = true
                    root.focusIndex = 4
                    root.presetIndex = index
                  }
                }
              }
            }
          }

          Text {
            text: !root.idleEnabled ? "Idle detection and screensaver are disabled."
              : (!root.screensaverEnabled ? "Screensaver is disabled. Lock remains scheduled after " + root.lockMinutes + " min."
                : "The PC becomes idle after " + root.screensaverMinutes + " min. Locks after " + root.lockMinutes + " min.")
            color: Qt.darker(root.bar.foreground, 1.4)
            font.family: root.bar.fontFamily
            font.pixelSize: Style.font.caption
            wrapMode: Text.WordWrap
            width: parent.width
          }
        }

        PanelSeparator {
          foreground: root.bar.foreground
        }

        Column {
          width: parent.width
          spacing: Style.space(6)

          PanelSectionHeader {
            text: "STAY AWAKE"
            foreground: root.bar.foreground
            fontFamily: root.bar.fontFamily
          }

          Row {
            id: stayAwakeRow
            width: parent.width
            spacing: Style.space(6)

            Repeater {
              model: root.stayAwakeOptions

              Button {
                required property int modelData
                required property int index
                width: (stayAwakeRow.width - stayAwakeRow.spacing * (root.stayAwakeOptions.length - 1)) / root.stayAwakeOptions.length
                text: modelData < 60 ? modelData + " min" : (modelData / 60) + " h"
                foreground: root.bar.foreground
                fontFamily: root.bar.fontFamily
                bordered: true
                hasCursor: root.cursorActive && root.focusIndex === 5 && root.stayAwakeIndex === index
                onClicked: root.stayAwakeFor(modelData)
                onHovered: function(isHovered) {
                  if (isHovered) {
                    root.cursorActive = true
                    root.focusIndex = 5
                    root.stayAwakeIndex = index
                  }
                }
              }
            }
          }
        }

        PanelSeparator {
          foreground: root.bar.foreground
        }

        Column {
          width: parent.width
          spacing: Style.space(8)

          PanelSectionHeader {
            text: "START NOW"
            foreground: root.bar.foreground
            fontFamily: root.bar.fontFamily
          }

          Row {
            width: parent.width
            spacing: Style.space(8)

            Button {
              id: screensaverButton
              width: (parent.width - parent.spacing) / 2
              text: "Screensaver"
              iconText: "󱄄"
              foreground: root.bar.foreground
              fontFamily: root.bar.fontFamily
              bordered: true
              hasCursor: root.cursorActive && root.focusIndex === 6 && root.actionIndex === 0
              onClicked: root.startScreensaver()
              onHovered: function(isHovered) {
                if (isHovered) {
                  root.cursorActive = true
                  root.focusIndex = 6
                  root.actionIndex = 0
                }
              }
            }

            Button {
              id: lockButton
              width: (parent.width - parent.spacing) / 2
              text: "Lock now"
              iconText: ""
              foreground: root.bar.foreground
              fontFamily: root.bar.fontFamily
              bordered: true
              hasCursor: root.cursorActive && root.focusIndex === 6 && root.actionIndex === 1
              onClicked: root.lockNow()
              onHovered: function(isHovered) {
                if (isHovered) {
                  root.cursorActive = true
                  root.focusIndex = 6
                  root.actionIndex = 1
                }
              }
            }
          }
        }

        Text {
          text: "j/k navigate · h/l adjust · Enter select · Esc close"
          color: Qt.darker(root.bar.foreground, 1.6)
          font.family: root.bar.fontFamily
          font.pixelSize: Style.font.caption
          horizontalAlignment: Text.AlignHCenter
          width: parent.width
        }
      }
    }
  }
}
