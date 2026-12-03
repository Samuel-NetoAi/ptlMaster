import 'package:apptvsim/features/player/presentation/widgets/fullscreen_orientation_policy.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('portrait metrics changes do not undo manually entered fullscreen', () {
    final policy = FullscreenOrientationPolicy();
    expect(policy.update(landscape: false), FullscreenOrientationAction.none);
    // Hiding system bars changes metrics without rotating the device.
    expect(policy.update(landscape: false), FullscreenOrientationAction.none);
    expect(policy.update(landscape: false), FullscreenOrientationAction.none);
  });
  test('rotation enters/exits once and preserves manual exit in landscape', () {
    final policy = FullscreenOrientationPolicy();
    expect(policy.update(landscape: true), FullscreenOrientationAction.enter);
    expect(policy.update(landscape: true), FullscreenOrientationAction.none);
    expect(policy.update(landscape: false), FullscreenOrientationAction.exit);
    expect(policy.update(landscape: false), FullscreenOrientationAction.none);
    expect(policy.update(landscape: true), FullscreenOrientationAction.enter);
  });
}
