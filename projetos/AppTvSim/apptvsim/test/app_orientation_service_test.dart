import 'package:apptvsim/app/services/app_orientation_service.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('trava o app em retrato e libera a rotação apenas para vídeo', () async {
    final calls = <MethodCall>[];
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      calls.add(call);
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );

    await AppOrientationService.lockPortrait();
    await AppOrientationService.enableVideoRotation();

    expect(calls, hasLength(2));
    expect(
      calls.first,
      isMethodCall(
        'SystemChrome.setPreferredOrientations',
        arguments: const <String>['DeviceOrientation.portraitUp'],
      ),
    );
    expect(
      calls.last,
      isMethodCall(
        'SystemChrome.setPreferredOrientations',
        arguments: const <String>[
          'DeviceOrientation.portraitUp',
          'DeviceOrientation.portraitDown',
          'DeviceOrientation.landscapeLeft',
          'DeviceOrientation.landscapeRight',
        ],
      ),
    );
  });
}
