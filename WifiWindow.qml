import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland
import Quickshell.Networking
import qs.Ui
import qs.Commons
import qs.Commons as Commons
import "Model.js" as Model

// Standalone theme-synced Wi-Fi manager window opened from the bottom
// "Wi-Fi Settings…" button in the bar dropdown. Shares live NetworkManager
// state, scanner lifecycle, and credential prompts with the bar panel.
Item {
  id: root

  required property var panelRoot
  required property var strings
  property bool shown: false

  signal closeRequested()

  property bool _wasVisible: false
  property string filterText: ""
  property string focusArea: "list" // "header" | "list"
  property string focusedKey: ""
  property int focusedIndex: 0
  property bool actionFocused: false
  property bool cursorActive: false
  property int hyprRevision: 0

  function findOwnToplevel() {
    var list = Hyprland.toplevels ? Hyprland.toplevels.values : []
    for (var i = 0; i < list.length; i++) {
      var tl = list[i]
      if (!tl) continue
      var ipc = tl.lastIpcObject || null
      var cls = ipc && ipc.class ? String(ipc.class) : ""
      var title = ipc && ipc.title ? String(ipc.title) : String(tl.title || "")
      if (title === window.title && (cls === "" || cls === "org.quickshell")) return tl
    }
    return null
  }

  readonly property bool windowFloating: {
    var _ = root.hyprRevision
    var tl = root.findOwnToplevel()
    if (tl && tl.lastIpcObject && tl.lastIpcObject.floating !== undefined)
      return tl.lastIpcObject.floating === true
    return true
  }

  readonly property color background: Commons.Color.background
  readonly property color foreground: Commons.Color.foreground
  readonly property color accent: Commons.Color.accent
  readonly property color urgent: Commons.Color.urgent
  readonly property color dim: Qt.darker(foreground, 1.45)
  readonly property color muted: Qt.darker(foreground, 1.55)
  readonly property string fontFamily: panelRoot && panelRoot.bar && panelRoot.bar.fontFamily
    ? panelRoot.bar.fontFamily
    : Style.font.family
  readonly property color hoverFill: Style.hoverFillFor(foreground, accent)
  readonly property color selectedFill: Style.selectedFillFor(foreground, accent)

  readonly property var securityTypes: ({
    Open: WifiSecurityType.Open,
    Owe: WifiSecurityType.Owe,
    Sae: WifiSecurityType.Sae,
    Wpa3SuiteB192: WifiSecurityType.Wpa3SuiteB192,
    Wpa2Psk: WifiSecurityType.Wpa2Psk,
    Wpa2Eap: WifiSecurityType.Wpa2Eap,
    WpaPsk: WifiSecurityType.WpaPsk,
    WpaEap: WifiSecurityType.WpaEap,
    StaticWep: WifiSecurityType.StaticWep,
    DynamicWep: WifiSecurityType.DynamicWep,
    Leap: WifiSecurityType.Leap
  })

  readonly property bool wifiAvailable: !!(panelRoot && panelRoot.wifiStationAvailable)
  readonly property bool wifiEnabled: Networking.wifiEnabled
  readonly property bool canToggleWifi: !!(panelRoot && panelRoot.canToggleWifi)
  readonly property bool restricted: !!(panelRoot && panelRoot.restricted)
  readonly property bool hasCaptivePortal: !!(panelRoot && panelRoot.hasCaptivePortal)
  readonly property bool busy: !!(panelRoot && panelRoot.busy)
  readonly property string passwordSsid: panelRoot ? panelRoot.passwordSsid : ""

  readonly property var allNetworks: panelRoot && panelRoot.wifiStationAvailable ? (panelRoot.wifiNetworks || []) : []
  readonly property var rows: Model.windowWifiRows(allNetworks, filterText, passwordSsid)
  readonly property var rowsByKey: {
    var map = new Map()
    for (var i = 0; i < rows.length; i++) map.set(rows[i].key, rows[i])
    return map
  }
  readonly property int focusedRowIndex: {
    if (!focusedKey) return -1
    for (var i = 0; i < rows.length; i++) {
      if (rows[i].key === focusedKey) return i
    }
    return -1
  }

  readonly property int connectedTotal: {
    var count = 0
    for (var i = 0; i < allNetworks.length; i++) if (allNetworks[i] && allNetworks[i].connected) count++
    return count
  }
  readonly property int knownTotal: {
    var count = 0
    for (var i = 0; i < allNetworks.length; i++) if (allNetworks[i] && allNetworks[i].known) count++
    return count
  }
  readonly property int otherTotal: Math.max(0, allNetworks.length - knownTotal)

  readonly property bool headerHasCursor: cursorActive && focusArea === "header"

  readonly property string headerSubtitle: {
    if (!panelRoot) return ""
    if (panelRoot.switchingNetwork)
      return Commons.I18n.t("network.connecting") + " " + (panelRoot.actionSsid || Commons.I18n.t("network.hidden"))
    if (panelRoot.hasCaptivePortal) return Commons.I18n.t("network.signInRequired")
    if (panelRoot.restricted) return Commons.I18n.t("network.limitedAccessHeader")

    var parts = []
    if (panelRoot.kind === "wifi") {
      var ssid = (panelRoot.connectedWifiNetwork && panelRoot.connectedWifiNetwork.name)
        || (panelRoot.info && panelRoot.info.ssid)
        || "Wi-Fi"
      parts.push(ssid)
      if (panelRoot.bandCurrent) parts.push(panelRoot.bandLabel(panelRoot.bandCurrent))
      if (panelRoot.info && panelRoot.info.ip) parts.push(panelRoot.info.ip)
    } else if (panelRoot.kind === "ethernet") {
      var eth = Commons.I18n.t("network.ethernet")
      var detail = panelRoot.headerDetail()
      parts.push(detail !== "" ? eth + " (" + detail + ")" : eth)
      if (panelRoot.info && panelRoot.info.ip) parts.push(panelRoot.info.ip)
    } else if (canToggleWifi && !wifiEnabled) {
      parts.push(strings.t("wifiOff"))
    } else if (!wifiAvailable) {
      parts.push(strings.t("noWifiAdapter"))
    } else if (panelRoot.scanning) {
      parts.push(Commons.I18n.t("network.scanningWifi"))
    } else {
      parts.push(Commons.I18n.t("network.notConnected"))
    }
    return parts.join(" · ")
  }

  readonly property string footerSummary: {
    if (!panelRoot) return ""
    if (canToggleWifi && !wifiEnabled) return strings.t("wifiOff")
    if (!wifiAvailable) return strings.t("noWifiAdapter")
    var parts = []
    if (connectedTotal > 0)
      parts.push(strings.tn("connectedCount", connectedTotal).arg(Commons.I18n.formatNumber(connectedTotal)))
    parts.push(strings.tn("knownCount", knownTotal).arg(Commons.I18n.formatNumber(knownTotal)))
    parts.push(strings.tn("otherCount", otherTotal).arg(Commons.I18n.formatNumber(otherTotal)))
    return parts.join(" · ")
  }

  function sectionHeaderText(index) {
    if (index < 0 || index >= rows.length) return ""
    var current = rows[index]
    if (index > 0 && rows[index - 1].section === current.section) return ""
    var label = current.section === "known"
      ? Commons.I18n.t("network.knownNetworks")
      : Commons.I18n.t("network.otherNetworks")
    return label + " · " + Commons.I18n.formatNumber(current.sectionTotal)
  }

  function formatSecurity(security) {
    return Model.securityLabel(security, securityTypes, function(key, fallback) {
      var value = strings.t(key)
      return value && value !== key ? value : fallback
    })
  }

  function selectHeader() {
    cursorActive = true
    focusArea = "header"
    focusedKey = ""
    focusedIndex = 0
    actionFocused = false
  }

  function selectRow(index, action) {
    if (index < 0 || index >= rows.length) return
    var row = rows[index]
    focusArea = "list"
    focusedKey = row.key
    focusedIndex = index
    var canForget = panelRoot && row.net ? panelRoot.canForgetNetwork(row.net) : false
    actionFocused = !!(action && canForget)
  }

  function revealRow(index) {
    if (index >= 0 && index < listModel.count) {
      Qt.callLater(function() {
        if (index >= 0 && index < listModel.count)
          deviceListView.positionViewAtIndex(index, ListView.Contain)
      })
    }
  }

  function moveCursor(delta) {
    pointerGate.reset()
    reselectCursor()
    if (!cursorActive) {
      cursorActive = true
      if (rows.length > 0) {
        selectRow(delta < 0 ? rows.length - 1 : 0, false)
        revealRow(focusedIndex)
      } else if (canToggleWifi) {
        selectHeader()
      }
      return
    }

    if (focusArea === "header") {
      if (delta > 0 && rows.length > 0) {
        selectRow(0, false)
        revealRow(0)
      }
      return
    }

    if (rows.length === 0) {
      if (canToggleWifi) selectHeader()
      return
    }

    var next = focusedIndex + delta
    if (next < 0) {
      if (delta === -1 && canToggleWifi) {
        selectHeader()
      } else {
        selectRow(0, false)
        revealRow(0)
      }
      return
    }
    if (next >= rows.length) {
      selectRow(rows.length - 1, false)
      revealRow(rows.length - 1)
      return
    }
    selectRow(next, false)
    revealRow(next)
  }

  function moveCursorH(delta) {
    reselectCursor()
    if (!cursorActive) { cursorActive = true; return }
    if (focusArea !== "list") return
    var row = focusedRowIndex >= 0 ? rows[focusedRowIndex] : null
    if (!row || !row.net || !panelRoot || !panelRoot.canForgetNetwork(row.net)) {
      actionFocused = false
      return
    }
    if (delta > 0) actionFocused = true
    else if (delta < 0) actionFocused = false
  }

  function activateRow(row) {
    if (!row || !row.net || !panelRoot || panelRoot.busy) return
    var net = row.net
    if (net.connected) {
      panelRoot.disconnectRow(net.ssid)
      return
    }
    if (panelRoot.requiresCredentials(net.security) && !net.known) {
      panelRoot.openPasswordPrompt(net.ssid)
      return
    }
    panelRoot.connectDirectly(net.ssid)
  }

  function forgetRow(row) {
    if (!row || !row.net || !panelRoot || panelRoot.busy) return
    if (!panelRoot.canForgetNetwork(row.net)) return
    panelRoot.forget(row.net)
  }

  function activateCursor() {
    if (!reselectCursor()) return
    if (focusArea === "header") {
      if (panelRoot) panelRoot.toggleNetwork()
      return
    }
    var idx = focusedRowIndex
    if (idx < 0 || idx >= rows.length) return
    var row = rows[idx]
    if (actionFocused) forgetRow(row)
    else activateRow(row)
  }

  function activateFromSearch() {
    if (rows.length === 0) return
    var idx = (cursorActive && focusArea === "list" && focusedRowIndex >= 0) ? focusedRowIndex : 0
    cursorActive = true
    selectRow(idx, false)
    revealRow(idx)
    activateRow(rows[idx])
  }

  function deleteSelected() {
    if (!reselectCursor() || focusArea !== "list") return
    var idx = focusedRowIndex
    if (idx < 0 || idx >= rows.length) return
    forgetRow(rows[idx])
  }

  function reselectCursor() {
    if (focusArea === "header") return canToggleWifi
    if (passwordSsid !== "") {
      for (var p = 0; p < rows.length; p++) {
        if (rows[p].net && rows[p].net.ssid === passwordSsid) {
          focusedIndex = p
          focusedKey = rows[p].key
          actionFocused = false
          return true
        }
      }
    }
    if (focusedKey) {
      for (var i = 0; i < rows.length; i++) {
        if (rows[i].key === focusedKey) {
          var canForget = panelRoot && rows[i].net ? panelRoot.canForgetNetwork(rows[i].net) : false
          focusedIndex = i
          actionFocused = canForget && actionFocused
          return true
        }
      }
    }

    cursorActive = false
    actionFocused = false
    if (rows.length > 0) {
      var clamped = Math.max(0, Math.min(focusedIndex, rows.length - 1))
      focusedIndex = clamped
      focusedKey = rows[clamped].key
      focusArea = "list"
    } else if (canToggleWifi) {
      focusArea = "header"
      focusedKey = ""
      focusedIndex = 0
    }
    return false
  }

  function clearFilter() {
    if (searchField) searchField.text = ""
    filterText = ""
  }

  function onWindowShown() {
    clearFilter()
    pointerGate.reset()
    actionFocused = false
    cursorActive = false
    if (rows.length > 0) {
      focusArea = "list"
      focusedIndex = 0
      focusedKey = rows[0].key
    } else {
      focusArea = "header"
      focusedIndex = 0
      focusedKey = ""
    }
    Qt.callLater(function() {
      if (root.shown && keyCatcher) keyCatcher.forceActiveFocus()
    })
    hyprRefreshTimer.restart()
  }

  Connections {
    target: Hyprland
    enabled: root.shown
    function onRawEvent(event) {
      switch (event.name) {
      case "openwindow": case "changefloatingmode": case "movewindowv2": case "windowtitlev2":
        hyprRefreshTimer.restart()
      }
    }
  }

  Timer {
    id: hyprRefreshTimer
    interval: 40
    onTriggered: {
      Hyprland.refreshToplevels()
      hyprSettleTimer.restart()
    }
  }

  Timer {
    id: hyprSettleTimer
    interval: 120
    onTriggered: root.hyprRevision++
  }

  function present() {
    if (window.visible) {
      window.requestActivate()
      Hyprland.dispatch("focuswindow title:^(Wi-Fi Settings)$")
      Qt.callLater(function() {
        if (root.shown && keyCatcher) keyCatcher.forceActiveFocus()
      })
    }
  }

  onRowsChanged: Qt.callLater(reselectCursor)

  Connections {
    target: root.panelRoot
    function onPasswordSsidChanged() {
      if (root.shown && root.panelRoot && root.panelRoot.passwordSsid === "") {
        Qt.callLater(function() {
          if (root.shown && keyCatcher) keyCatcher.forceActiveFocus()
        })
      }
    }
  }

  FloatingWindow {
    id: window
    title: "Wi-Fi Settings"
    color: root.background
    implicitWidth: Style.space(620)
    implicitHeight: Style.space(660)
    minimumSize: Qt.size(Style.space(440), Style.space(400))
    visible: root.shown

    onVisibleChanged: {
      if (visible) {
        root._wasVisible = true
        root.onWindowShown()
      } else if (root._wasVisible) {
        root._wasVisible = false
        if (root.shown) root.closeRequested()
      }
    }

    Binding {
      target: window.contentItem
      property: "LayoutMirroring.enabled"
      value: Commons.I18n.rightToLeft
    }
    Binding {
      target: window.contentItem
      property: "LayoutMirroring.childrenInherit"
      value: true
    }

    PointerMoveGate {
      id: pointerGate
      referenceItem: windowContent
    }

    FocusScope {
      id: focusScope
      anchors.fill: parent
      focus: true

      Keys.priority: Keys.AfterItem
      Keys.onPressed: function(event) {
        if (searchField.activeFocus || root.passwordSsid !== "") return
        if (event.key === Qt.Key_PageDown) {
          root.moveCursor(8); event.accepted = true
        } else if (event.key === Qt.Key_PageUp) {
          root.moveCursor(-8); event.accepted = true
        } else if (event.key === Qt.Key_Home && root.rows.length > 0) {
          pointerGate.reset()
          root.cursorActive = true
          root.selectRow(0, false)
          root.revealRow(0)
          event.accepted = true
        } else if (event.key === Qt.Key_End && root.rows.length > 0) {
          pointerGate.reset()
          root.cursorActive = true
          root.selectRow(root.rows.length - 1, false)
          root.revealRow(root.rows.length - 1)
          event.accepted = true
        }
      }

      PanelKeyCatcher {
        id: keyCatcher
        anchors.fill: parent
        blocked: searchField.activeFocus || root.passwordSsid !== ""
        onMoveRequested: function(dx, dy) {
          if (dy !== 0) root.moveCursor(dy)
          else if (dx !== 0) root.moveCursorH(dx)
        }
        onActivateRequested: if (root.cursorActive) root.activateCursor()
        onDeleteRequested: if (root.cursorActive) root.deleteSelected()
        onCloseRequested: {
          if (root.filterText !== "") {
            root.clearFilter()
          } else {
            root.closeRequested()
          }
        }
        onTextKey: function(t) {
          if (t === "/") {
            searchField.forceActiveFocus()
            searchField.selectAll()
          } else if (t === "r" || t === "R") {
            if (root.panelRoot) root.panelRoot.refresh(true)
          } else if (t === "w" || t === "W") {
            if (root.panelRoot) root.panelRoot.toggleNetwork()
          }
        }

        ColumnLayout {
          id: windowContent
          anchors.fill: parent
          anchors.margins: Style.space(20)
          spacing: Style.space(12)

          // ---------- Header: icon · title · subtitle · actions · power · close ----------
          RowLayout {
            Layout.fillWidth: true
            spacing: Style.space(10)

            Text {
              textFormat: Text.PlainText
              text: root.panelRoot ? root.panelRoot.icon : "󰤨"
              color: root.restricted ? root.urgent : root.foreground
              font.family: root.fontFamily
              font.pixelSize: Style.font.display
              opacity: root.panelRoot && root.panelRoot.networkManagerAvailable ? 1.0 : 0.5
              Layout.alignment: Qt.AlignVCenter
            }

            ColumnLayout {
              Layout.fillWidth: true
              spacing: Style.space(2)

              Text {
                textFormat: Text.PlainText
                Layout.fillWidth: true
                text: root.strings.t("windowTitle")
                color: root.foreground
                font.family: root.fontFamily
                font.pixelSize: Style.font.title
                font.bold: true
                elide: Text.ElideRight
              }

              Text {
                textFormat: Text.PlainText
                Layout.fillWidth: true
                text: root.headerSubtitle.toUpperCase()
                color: root.restricted ? root.urgent : root.dim
                font.family: root.fontFamily
                font.pixelSize: Style.font.caption
                font.bold: true
                font.letterSpacing: 1.2
                elide: Text.ElideRight
              }
            }

            PanelActionButton {
              visible: root.wifiAvailable && root.wifiEnabled
              iconText: "󰑐"
              tooltipText: root.strings.t("rescan")
              foreground: root.dim
              hoverColor: root.foreground
              fontFamily: root.fontFamily
              Layout.alignment: Qt.AlignVCenter
              onClicked: if (root.panelRoot) root.panelRoot.refresh(true)
            }

            PanelActionButton {
              visible: !!(root.panelRoot && root.panelRoot.canShareWifi)
              iconText: "󰐲"
              tooltipText: Commons.I18n.t("network.showQrCode")
              foreground: root.dim
              hoverColor: root.foreground
              fontFamily: root.fontFamily
              Layout.alignment: Qt.AlignVCenter
              onClicked: if (root.panelRoot) root.panelRoot.summonWifiQr()
            }

            PanelActionButton {
              visible: !!(root.panelRoot && root.panelRoot.canRunSpeedTest)
              iconText: "󰓅"
              tooltipText: Commons.I18n.t("network.runSpeedTest")
              foreground: root.dim
              hoverColor: root.foreground
              fontFamily: root.fontFamily
              Layout.alignment: Qt.AlignVCenter
              onClicked: if (root.panelRoot) root.panelRoot.summonSpeedTest()
            }

            ToggleSwitch {
              id: powerSwitch
              visible: root.canToggleWifi
              checked: root.wifiEnabled
              hasCursor: root.headerHasCursor
              foreground: root.foreground
              Layout.alignment: Qt.AlignVCenter
              onHovered: function(on) { if (on) root.selectHeader() }
              onToggled: if (root.panelRoot) root.panelRoot.toggleNetwork()

              PanelToolTip {
                visible: powerSwitch.containsMouse
                text: root.panelRoot ? root.panelRoot.toggleHint : ""
                fontFamily: root.fontFamily
              }
            }

            PanelActionButton {
              id: closeButton
              visible: !root.windowFloating
              iconText: "✕"
              fontSize: Style.font.bodySmall
              tooltipText: root.strings.t("closeWindow")
              foreground: root.dim
              hoverColor: root.foreground
              fontFamily: root.fontFamily
              Layout.alignment: Qt.AlignVCenter
              onClicked: root.closeRequested()
            }
          }

          // ---------- Captive portal sign-in banner ----------
          Button {
            visible: root.hasCaptivePortal
            Layout.fillWidth: true
            text: Commons.I18n.t("network.openCaptivePortal")
            iconText: "󰏌"
            foreground: root.urgent
            accent: root.urgent
            fontFamily: root.fontFamily
            verticalPadding: Style.space(10)
            bordered: true
            active: true
            onClicked: {
              root.closeRequested()
              if (root.panelRoot) root.panelRoot.openCaptivePortal()
            }
          }

          // ---------- Search / filter bar ----------
          TextField {
            id: searchField
            Layout.fillWidth: true
            placeholderText: root.strings.t("searchPlaceholder")
            foreground: root.foreground
            accent: root.accent
            font.family: root.fontFamily
            horizontalPadding: Style.space(32)
            trailingPadding: clearFilterBtn.visible ? clearFilterBtn.width + Style.space(10) : Style.spacing.controlPaddingX
            enabled: root.wifiAvailable && root.wifiEnabled
            onEnabledChanged: if (!enabled && activeFocus) keyCatcher.forceActiveFocus()

            onTextChanged: {
              if (root.filterText !== text) {
                root.filterText = text
                if (deviceListView.count > 0) deviceListView.contentY = 0
              }
            }

            Keys.onDownPressed: root.moveCursor(1)
            Keys.onUpPressed: root.moveCursor(-1)
            Keys.onReturnPressed: root.activateFromSearch()
            Keys.onEnterPressed: root.activateFromSearch()
            Keys.onEscapePressed: {
              if (text !== "") {
                root.clearFilter()
              } else {
                keyCatcher.forceActiveFocus()
                root.closeRequested()
              }
            }
            Keys.onPressed: function(event) {
              if (event.key === Qt.Key_PageDown) {
                root.moveCursor(8); event.accepted = true
              } else if (event.key === Qt.Key_PageUp) {
                root.moveCursor(-8); event.accepted = true
              }
            }

            Text {
              textFormat: Text.PlainText
              anchors.left: parent.left
              anchors.leftMargin: Style.space(10)
              anchors.verticalCenter: parent.verticalCenter
              text: "󰍉"
              color: searchField.activeFocus ? root.foreground : root.dim
              font.family: root.fontFamily
              font.pixelSize: Style.font.body
            }

            PanelActionButton {
              id: clearFilterBtn
              visible: searchField.text !== ""
              anchors.right: parent.right
              anchors.rightMargin: Style.space(4)
              anchors.verticalCenter: parent.verticalCenter
              iconText: "✕"
              fontSize: Style.font.bodySmall
              tooltipText: root.strings.t("clearSearch")
              foreground: root.dim
              hoverColor: root.foreground
              fontFamily: root.fontFamily
              onClicked: {
                root.clearFilter()
                keyCatcher.forceActiveFocus()
              }
            }
          }

          PanelSeparator {
            Layout.fillWidth: true
            foreground: root.foreground
          }

          // ---------- Full scrollable network list ----------
          Item {
            Layout.fillWidth: true
            Layout.fillHeight: true

            ListView {
              id: deviceListView
              anchors.fill: parent
              visible: root.wifiAvailable && root.wifiEnabled && root.rows.length > 0
              spacing: Style.space(4)
              clip: true
              boundsBehavior: Flickable.StopAtBounds
              interactive: contentHeight > height
              currentIndex: -1

              ScrollBar.vertical: ScrollBar {
                id: listScrollBar
                policy: ScrollBar.AsNeeded
                minimumSize: 0.12
                contentItem: Rectangle {
                  visible: listScrollBar.size < 1.0
                  implicitWidth: Style.space(5)
                  implicitHeight: Style.space(40)
                  radius: width / 2
                  color: listScrollBar.pressed
                    ? Util.alpha(root.foreground, 0.55)
                    : (listScrollBar.hovered
                      ? Util.alpha(root.foreground, 0.38)
                      : Util.alpha(root.foreground, 0.22))
                  Behavior on color { ColorAnimation { duration: Style.duration(120) } }
                }
                background: Item { implicitWidth: Style.space(5) }
              }

              WheelScroll {
                flickable: deviceListView
                stepHeight: Style.space(52)
                gate: pointerGate
              }

              model: ListModel { id: listModel }

              function refreshRows() {
                var nextRows = root.rows
                var nextByKey = root.rowsByKey
                for (var i = listModel.count - 1; i >= 0; i--) {
                  if (!nextByKey.has(listModel.get(i).rowKey)) listModel.remove(i)
                }
                for (var index = 0; index < nextRows.length; index++) {
                  var key = nextRows[index].key
                  var existing = index
                  while (existing < listModel.count && listModel.get(existing).rowKey !== key) existing++
                  if (existing === listModel.count)
                    listModel.insert(index, { rowKey: key })
                  else if (existing !== index)
                    listModel.move(existing, index, 1)
                }
              }

              Component.onCompleted: refreshRows()
              Connections {
                target: root
                function onRowsByKeyChanged() { deviceListView.refreshRows() }
              }

              delegate: Item {
                id: delegateItem
                required property string rowKey
                required property int index
                readonly property var rowData: root.rowsByKey.get(rowKey)
                readonly property string headerText: root.sectionHeaderText(index)

                width: deviceListView.width - (deviceListView.interactive ? listScrollBar.width + Style.space(8) : 0)
                height: delegateColumn.implicitHeight

                function revealPrompt() {
                  if (netRow.isPasswordOpen) deviceListView.positionViewAtIndex(index, ListView.Contain)
                }
                onHeightChanged: if (netRow.isPasswordOpen) Qt.callLater(revealPrompt)

                Column {
                  id: delegateColumn
                  width: parent.width
                  spacing: Style.space(8)
                  topPadding: delegateItem.index > 0 && delegateItem.headerText !== "" ? Style.space(8) : 0

                  PanelSeparator {
                    visible: delegateItem.index > 0 && delegateItem.headerText !== ""
                    foreground: root.foreground
                  }

                  PanelSectionHeader {
                    visible: delegateItem.headerText !== ""
                    text: delegateItem.headerText
                    foreground: root.foreground
                    fontFamily: root.fontFamily
                  }

                  WindowNetworkRow {
                    id: netRow
                    width: parent.width
                    rowData: delegateItem.rowData
                    rowIndex: delegateItem.index
                  }
                }
              }
            }

            // ---------- Empty / off / no-match state ----------
            Column {
              visible: !deviceListView.visible
              anchors.centerIn: parent
              width: Math.min(parent.width - Style.space(32), Style.space(360))
              spacing: Style.space(12)

              Text {
                textFormat: Text.PlainText
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.WordWrap
                text: !root.wifiAvailable
                  ? root.strings.t("noWifiAdapter")
                  : (!root.wifiEnabled
                    ? root.strings.t("wifiOff")
                    : (root.filterText.trim() !== ""
                      ? root.strings.t("noMatches").arg(root.filterText.trim())
                      : (root.panelRoot && root.panelRoot.scanning
                        ? Commons.I18n.t("network.scanningWifi")
                        : root.strings.t("noNetworks"))))
                color: root.dim
                font.family: root.fontFamily
                font.pixelSize: Style.font.body
              }

              Button {
                visible: root.wifiAvailable && root.wifiEnabled && root.filterText.trim() !== ""
                anchors.horizontalCenter: parent.horizontalCenter
                text: root.strings.t("clearSearch")
                foreground: root.foreground
                accent: root.accent
                fontFamily: root.fontFamily
                bordered: true
                onClicked: {
                  root.clearFilter()
                  keyCatcher.forceActiveFocus()
                }
              }
            }
          }

          PanelSeparator {
            Layout.fillWidth: true
            foreground: root.foreground
          }

          // ---------- Footer status & hints ----------
          RowLayout {
            Layout.fillWidth: true
            spacing: Style.space(12)

            Text {
              textFormat: Text.PlainText
              Layout.fillWidth: true
              text: root.footerSummary
              color: root.dim
              font.family: root.fontFamily
              font.pixelSize: Style.font.caption
              elide: Text.ElideRight
            }

            Text {
              textFormat: Text.PlainText
              text: root.strings.t("shortcutsHint")
              color: root.muted
              font.family: root.fontFamily
              font.pixelSize: Style.font.caption
              elide: Text.ElideRight
            }
          }
        }
      }
    }
  }

  component WindowNetworkRow: CursorSurface {
    id: row
    required property var rowData
    required property int rowIndex

    readonly property var net: rowData ? rowData.net : null
    readonly property bool isConnected: !!(net && net.connected)
    readonly property bool isKnown: !!(net && net.known)
    readonly property bool requiresCredentials: net && root.panelRoot ? root.panelRoot.requiresCredentials(net.security) : false
    readonly property bool isEnterprise: net
      ? (net.security === WifiSecurityType.Wpa2Eap || net.security === WifiSecurityType.WpaEap)
      : false
    readonly property bool canForget: net && root.panelRoot ? root.panelRoot.canForgetNetwork(net) : false
    readonly property bool rowSelected: root.cursorActive
      && root.focusArea === "list"
      && !!root.focusedKey
      && !!rowData
      && rowData.key === root.focusedKey
    readonly property bool showForgetButton: canForget && rowSelected
    readonly property bool isBusy: !!(root.panelRoot && root.panelRoot.actionKind !== "" && net && root.panelRoot.actionSsid === net.ssid)
    readonly property bool isFailed: !!(root.panelRoot && root.panelRoot.failureReason !== "" && net && root.panelRoot.failureSsid === net.ssid)
    readonly property bool isPasswordOpen: !!(root.panelRoot && root.panelRoot.passwordSsid !== "" && net && root.panelRoot.passwordSsid === net.ssid)

    function submitCredentials() {
      if (!net || !root.panelRoot || root.busy || root.panelRoot.passwordText.length === 0) return
      if (!isEnterprise) {
        root.panelRoot.connectWithPassphrase(net.ssid, root.panelRoot.passwordText)
        return
      }
      if (root.panelRoot.identityText.length > 0)
        root.panelRoot.connectEnterprise(net.ssid, root.panelRoot.identityText, root.panelRoot.passwordText)
    }

    Connections {
      target: root.shown && row.net && root.panelRoot ? root.panelRoot.networkForSsid(row.net.ssid) : null
      function onConnectionFailed(reason) {
        if (!root.panelRoot || !row.net) return
        var ours = root.panelRoot.actionKind === "connect" && root.panelRoot.actionSsid === (row.net.ssid || "")
        root.panelRoot.failNetworkAction(root.panelRoot.networkForSsid(row.net.ssid), reason)
        if (ours && root.panelRoot.shouldRepromptPassphrase(reason, row.requiresCredentials))
          root.panelRoot.openPasswordPrompt(row.net.ssid)
      }
    }

    readonly property string actionLabel: {
      if (!net || isPasswordOpen) return ""
      if (isBusy && root.panelRoot.actionKind === "connect") return Commons.I18n.t("network.connecting")
      if (isBusy && root.panelRoot.actionKind === "disconnect") return Commons.I18n.t("network.disconnecting")
      if (isBusy && root.panelRoot.actionKind === "forget") return Commons.I18n.t("network.forgetting")
      if (isConnected) return root.strings.t("disconnect")
      return Commons.I18n.t("network.connect")
    }

    readonly property string secondaryText: {
      if (!net || isPasswordOpen) return ""
      var parts = []
      if (isBusy && root.panelRoot.actionKind === "connect") parts.push(Commons.I18n.t("network.connecting"))
      else if (isBusy && root.panelRoot.actionKind === "disconnect") parts.push(Commons.I18n.t("network.disconnecting"))
      else if (isBusy && root.panelRoot.actionKind === "forget") parts.push(Commons.I18n.t("network.forgetting"))
      else if (isFailed) parts.push(root.panelRoot.failureReason || Commons.I18n.t("network.failed"))
      else if (isConnected && root.panelRoot && root.panelRoot.kind === "wifi" && root.hasCaptivePortal)
        parts.push(Commons.I18n.t("network.signInRequired"))
      else if (isConnected) parts.push(Commons.I18n.t("network.connected"))

      var sec = root.formatSecurity(net.security)
      if (sec !== "") parts.push(sec)
      if (net.signal > 0) parts.push(Commons.I18n.formatNumber(net.signal) + "%")
      return parts.join(" · ")
    }

    readonly property color statusColor: {
      if (isFailed) return root.urgent
      if (isConnected && root.panelRoot && root.panelRoot.kind === "wifi" && root.hasCaptivePortal) return root.urgent
      if (isConnected || isBusy) return root.foreground
      return root.dim
    }

    hasCursor: rowSelected && !root.actionFocused
    current: isConnected
    foreground: root.foreground
    accent: root.accent
    fill: root.hoverFill
    currentFill: root.selectedFill

    implicitHeight: rowBody.implicitHeight + (isPasswordOpen ? passwordPanel.implicitHeight + Style.spacing.md : 0)
    clip: true
    Behavior on implicitHeight {
      NumberAnimation { duration: Style.duration(180); easing.type: Easing.Bezier; easing.bezierCurve: Style.easeOut }
    }

    MouseArea {
      id: rowMouse
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.top: parent.top
      height: rowBody.implicitHeight
      hoverEnabled: true
      acceptedButtons: Qt.LeftButton
      cursorShape: row.isPasswordOpen ? Qt.ArrowCursor : Qt.PointingHandCursor
      enabled: !root.busy

      onPositionChanged: function(mouse) {
        if (!pointerGate.moved(row, mouse)) return
        root.cursorActive = true
        root.selectRow(row.rowIndex, false)
      }

      onClicked: {
        if (!row.rowData) return
        if (!row.isPasswordOpen) keyCatcher.forceActiveFocus()
        root.cursorActive = true
        root.selectRow(row.rowIndex, false)
        if (row.isPasswordOpen) return
        root.activateRow(row.rowData)
      }
    }

    Item {
      id: rowBody
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.top: parent.top
      anchors.leftMargin: Style.space(12)
      anchors.rightMargin: Style.space(10)
      implicitHeight: rowLayout.implicitHeight + Style.spacing.rowPaddingX

      RowLayout {
        id: rowLayout
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        spacing: Style.space(10)

        Text {
          textFormat: Text.PlainText
          text: row.net ? Model.connectionIcon("wifi", row.net.signal,
            row.isConnected && root.panelRoot && root.panelRoot.kind === "wifi" ? root.panelRoot.connectivity : "") : ""
          color: row.statusColor
          font.family: root.fontFamily
          font.pixelSize: Style.font.title
          Layout.alignment: Qt.AlignVCenter
        }

        ColumnLayout {
          Layout.fillWidth: true
          spacing: Style.space(1)

          Text {
            textFormat: Text.PlainText
            Layout.fillWidth: true
            text: row.net ? (row.net.ssid || Commons.I18n.t("network.hidden")) : ""
            color: root.foreground
            font.family: root.fontFamily
            font.pixelSize: Style.font.body
            font.bold: row.isConnected
            elide: Text.ElideRight
          }

          Text {
            textFormat: Text.PlainText
            Layout.fillWidth: true
            visible: row.secondaryText !== ""
            text: row.secondaryText
            color: row.isFailed || (row.isConnected && root.hasCaptivePortal)
              ? root.urgent
              : (row.isConnected ? root.dim : root.muted)
            font.family: root.fontFamily
            font.pixelSize: Style.font.caption
            elide: Text.ElideRight
          }
        }

        Text {
          textFormat: Text.PlainText
          visible: row.actionLabel !== "" && (row.rowSelected || row.isBusy)
          text: row.actionLabel
          color: root.dim
          font.family: root.fontFamily
          font.pixelSize: Style.font.caption
          Layout.alignment: Qt.AlignVCenter
        }

        Text {
          textFormat: Text.PlainText
          visible: row.requiresCredentials && !row.showForgetButton
          text: "󰌾"
          color: root.dim
          font.family: root.fontFamily
          font.pixelSize: Style.font.subtitle
          Layout.alignment: Qt.AlignVCenter
        }

        PanelActionButton {
          id: forgetBtn
          visible: row.showForgetButton
          iconText: "󰅙"
          tooltipText: Commons.I18n.t("network.forgetNetwork")
          foreground: root.urgent
          hoverColor: root.urgent
          fontFamily: root.fontFamily
          hasCursor: row.rowSelected && root.actionFocused
          Layout.alignment: Qt.AlignVCenter
          HoverHandler {
            onPointChanged: if (hovered && pointerGate.moved(forgetBtn, point.position)) {
              root.cursorActive = true
              root.selectRow(row.rowIndex, true)
            }
          }
          onClicked: {
            keyCatcher.forceActiveFocus()
            root.cursorActive = true
            root.selectRow(row.rowIndex, true)
            root.forgetRow(row.rowData)
          }
        }
      }
    }

    Timer {
      id: failureTimer
      interval: 2000
      running: root.shown && row.isFailed && row.isPasswordOpen
      onTriggered: {
        if (!root.panelRoot) return
        root.panelRoot.failureSsid = ""
        root.panelRoot.failureReason = ""
        pwField.forceActiveFocus()
      }
    }

    // Inline passphrase / Enterprise credentials prompt inside the floating window.
    Item {
      id: passwordPanel
      visible: opacity > 0
      opacity: row.isPasswordOpen ? 1 : 0
      Behavior on opacity {
        NumberAnimation { duration: Style.duration(row.isPasswordOpen ? 180 : 90); easing.type: Easing.OutCubic }
      }
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.top: rowMouse.bottom
      anchors.leftMargin: Style.space(12)
      anchors.rightMargin: Style.space(10)
      anchors.topMargin: Style.space(4)
      implicitHeight: (idField.visible ? idField.implicitHeight + Style.space(4) : 0) + pwField.implicitHeight + Style.spacing.rowGap
      height: implicitHeight

      property bool revealed: false
      readonly property bool open: row.isPasswordOpen
      onOpenChanged: {
        if (!open) {
          revealed = false
        } else if (root.shown && !row.isBusy && !row.isFailed) {
          Qt.callLater(function() {
            if (!row.isPasswordOpen || row.isBusy || row.isFailed) return
            if (row.isEnterprise) idField.forceActiveFocus()
            else pwField.forceActiveFocus()
          })
        }
      }

      TextField {
        id: idField
        visible: row.isEnterprise && !row.isBusy && !row.isFailed
        anchors.left: parent.left
        anchors.right: pwActions.left
        anchors.top: parent.top
        anchors.rightMargin: Style.space(6)
        placeholderText: Commons.I18n.t("network.identity")
        font.family: Style.font.family
        font.pixelSize: Style.font.body
        foreground: root.foreground
        horizontalPadding: Style.spacing.controlGap
        verticalPadding: Style.spacing.controlPaddingY
        enabled: !row.isBusy
        text: row.isPasswordOpen && root.panelRoot ? root.panelRoot.identityText : ""

        onAccepted: pwField.forceActiveFocus()
        onTextChanged: if (row.isPasswordOpen && root.panelRoot && text !== root.panelRoot.identityText) root.panelRoot.identityText = text
        Keys.onEscapePressed: if (root.panelRoot) root.panelRoot.cancelPasswordPrompt()

        onVisibleChanged: if (visible) Qt.callLater(forceActiveFocus)
        Component.onCompleted: if (visible) Qt.callLater(forceActiveFocus)
      }

      TextField {
        id: pwField
        visible: !row.isBusy && !row.isFailed
        anchors.left: parent.left
        anchors.right: pwActions.left
        anchors.bottom: parent.bottom
        anchors.bottomMargin: Style.spacing.rowGap / 2
        anchors.rightMargin: Style.space(6)
        password: true
        revealed: passwordPanel.revealed
        placeholderText: Commons.I18n.t("network.passphrase")
        font.family: Style.font.family
        font.pixelSize: Style.font.body
        foreground: root.foreground
        horizontalPadding: Style.spacing.controlGap
        verticalPadding: Style.spacing.controlPaddingY
        enabled: !row.isBusy
        text: row.isPasswordOpen && root.panelRoot ? root.panelRoot.passwordText : ""

        onAccepted: row.submitCredentials()
        onTextChanged: if (row.isPasswordOpen && root.panelRoot && text !== root.panelRoot.passwordText) root.panelRoot.passwordText = text
        Keys.onEscapePressed: if (root.panelRoot) root.panelRoot.cancelPasswordPrompt()

        onVisibleChanged: if (visible && !row.isEnterprise) Qt.callLater(forceActiveFocus)
        Component.onCompleted: if (visible && !row.isEnterprise) Qt.callLater(forceActiveFocus)
      }

      BorderSurface {
        visible: row.isBusy || row.isFailed
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        height: Style.spacing.controlHeight
        color: Style.normalFillFor(root.foreground)
        borderSpec: Border.controlSpec("normal", root.foreground, root.accent)
        radius: Style.cornerRadius

        Text {
          textFormat: Text.PlainText
          anchors.fill: parent
          horizontalAlignment: Text.AlignHCenter
          verticalAlignment: Text.AlignVCenter
          text: row.isFailed ? Commons.I18n.t("network.wrongPassword") : Commons.I18n.t("network.connecting")
          color: row.isFailed ? root.urgent : root.foreground
          font.family: root.fontFamily
          font.pixelSize: Style.font.bodySmall
        }
      }

      Row {
        id: pwActions
        visible: !row.isBusy && !row.isFailed
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        spacing: Style.space(2)

        PanelActionButton {
          iconText: passwordPanel.revealed ? "󰈉" : "󰈈"
          tooltipText: passwordPanel.revealed ? Commons.I18n.t("network.hidePassword") : Commons.I18n.t("network.showPassword")
          foreground: root.foreground
          fontFamily: root.fontFamily
          onClicked: passwordPanel.revealed = !passwordPanel.revealed
        }

        PanelActionButton {
          enabled: row.net && pwField.text.length > 0 && (!row.isEnterprise || idField.text.length > 0)
          iconText: "󰄬"
          tooltipText: Commons.I18n.t("network.connect")
          foreground: root.foreground
          fontFamily: root.fontFamily
          onClicked: row.submitCredentials()
        }

        PanelActionButton {
          iconText: "✕"
          fontSize: Style.font.bodySmall
          tooltipText: Commons.I18n.t("common.cancel")
          foreground: root.foreground
          fontFamily: root.fontFamily
          onClicked: if (root.panelRoot) root.panelRoot.cancelPasswordPrompt()
        }
      }
    }
  }
}
