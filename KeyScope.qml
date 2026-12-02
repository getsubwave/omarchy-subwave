import QtQuick

// The panel's keyboard, wrapped around the card's content so keys a focused
// button leaves alone bubble up to it.
//
// - Tab and Shift+Tab walk the buttons through Qt's own focus chain, which
//   skips hidden and disabled ones. A focused button draws the theme's focus
//   ring and takes Enter and Space itself.
// - Enter that no button took runs the panel's main action (LISTEN, START…).
// - Esc closes the panel wherever the focus is.
Item {
  id: scope

  signal closeRequested()
  signal primaryRequested()

  // Back to the resting state: no button focused, Enter means the main action.
  function reset() {
    forceActiveFocus()
  }

  focus: true

  Keys.onPressed: function(event) {
    if (event.key === Qt.Key_Escape) {
      scope.closeRequested()
      event.accepted = true
    } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
      scope.primaryRequested()
      event.accepted = true
    }
  }
}
