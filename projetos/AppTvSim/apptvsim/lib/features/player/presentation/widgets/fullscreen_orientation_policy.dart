/// React to rotation, not to status/navigation-bar size changes.
enum FullscreenOrientationAction { none, enter, exit }

class FullscreenOrientationPolicy {
  bool? _lastLandscape;

  FullscreenOrientationAction update({required bool landscape}) {
    final previous = _lastLandscape;
    _lastLandscape = landscape;
    if (previous == landscape) return FullscreenOrientationAction.none;
    if (landscape) return FullscreenOrientationAction.enter;
    return previous == true
        ? FullscreenOrientationAction.exit
        : FullscreenOrientationAction.none;
  }
}
