import QtQuick
import QtTest
import ".."

// The panel's keyboard: KeyScope wrapped around buttons that follow the
// keyboard contract of Omarchy's Ui/Button (qs.Ui is only importable inside
// the shell): activeFocusOnTab when focusable, and Return, Enter and Space
// click it.
Item {
  id: window
  width: 400
  height: 200

  property int primary: 0
  property int closed: 0

  component FakeButton: Rectangle {
    id: button
    property bool focusable: true
    property int clicks: 0
    width: 60
    height: 20
    activeFocusOnTab: focusable
    Keys.onReturnPressed: if (focusable) button.clicks++
    Keys.onEnterPressed: if (focusable) button.clicks++
    Keys.onSpacePressed: if (focusable) button.clicks++
  }

  KeyScope {
    id: keys
    anchors.fill: parent
    onCloseRequested: window.closed++
    onPrimaryRequested: window.primary++

    Column {
      Row {
        FakeButton { id: stopStation }
        FakeButton { id: admin }
        FakeButton { id: hidden; visible: false }
        FakeButton { id: disabled; enabled: false }
      }
      Row {
        FakeButton { id: goPublic }
        FakeButton { id: copyAddress }
      }
    }
  }

  TestCase {
    name: "KeyScope"
    when: windowShown

    function init() {
      window.primary = 0
      window.closed = 0
      for (const b of [stopStation, admin, hidden, disabled, goPublic, copyAddress]) b.clicks = 0
      keys.reset()
    }

    function test_restingEnterRunsMainAction() {
      verify(keys.activeFocus)
      keyClick(Qt.Key_Return)
      keyClick(Qt.Key_Enter)
      compare(window.primary, 2)
      compare(stopStation.clicks, 0)
    }

    function test_spaceAtRestDoesNothing() {
      keyClick(Qt.Key_Space)
      compare(window.primary, 0)
      compare(stopStation.clicks, 0)
    }

    function test_tabWalksVisibleEnabledButtonsInOrder() {
      keyClick(Qt.Key_Tab)
      verify(stopStation.activeFocus)
      keyClick(Qt.Key_Tab)
      verify(admin.activeFocus)
      keyClick(Qt.Key_Tab)
      verify(goPublic.activeFocus, "hidden and disabled buttons are skipped")
      keyClick(Qt.Key_Tab)
      verify(copyAddress.activeFocus)
      keyClick(Qt.Key_Backtab)
      verify(goPublic.activeFocus)
      keyClick(Qt.Key_Tab, Qt.ShiftModifier)
      verify(admin.activeFocus)
    }

    function test_focusedButtonTakesEnterAndSpace() {
      keyClick(Qt.Key_Tab)
      keyClick(Qt.Key_Tab)
      verify(admin.activeFocus)
      keyClick(Qt.Key_Return)
      keyClick(Qt.Key_Enter)
      keyClick(Qt.Key_Space)
      compare(admin.clicks, 3)
      compare(window.primary, 0, "Enter on a focused button is not the main action")
    }

    function test_escapeClosesFromAButton() {
      keyClick(Qt.Key_Tab)
      verify(stopStation.activeFocus)
      keyClick(Qt.Key_Escape)
      compare(window.closed, 1)
    }

    function test_resetDropsButtonFocus() {
      keyClick(Qt.Key_Tab)
      verify(stopStation.activeFocus)
      keys.reset()
      verify(keys.activeFocus)
      verify(!stopStation.activeFocus)
      keyClick(Qt.Key_Return)
      compare(window.primary, 1)
      compare(stopStation.clicks, 0)
    }
  }
}
