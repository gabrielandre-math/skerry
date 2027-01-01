import Quickshell.Wayland
import qs.Commons
import qs.Commons as Commons
import QtQuick

// One screen of the lock.
WlSessionLockSurface {
  id: surface
  color: Commons.Color.background
  Binding { target: surface.contentItem; property: "LayoutMirroring.enabled"; value: Commons.I18n.rightToLeft }
  Binding { target: surface.contentItem; property: "LayoutMirroring.childrenInherit"; value: true }
  View { anchors.fill: parent; screen: surface.screen }
}
