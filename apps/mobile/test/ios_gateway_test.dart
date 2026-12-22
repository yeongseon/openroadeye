import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:openroadeye_mobile/src/app.dart';
import 'package:openroadeye_mobile/src/camera/android_camera_gateway.dart';
import 'package:openroadeye_mobile/src/camera/camera_gateway.dart';
import 'package:openroadeye_mobile/src/camera/channel_camera_gateway.dart';
import 'package:openroadeye_mobile/src/camera/ios_camera_gateway.dart';
import 'package:openroadeye_mobile/src/camera/platform_camera_gateway.dart';
import 'package:openroadeye_mobile/src/session_controller.dart';

import 'fakes.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel(IosCameraGateway.channelName);
  final calls = <String>[];

  void mock(Future<Object?> Function(MethodCall) handler) {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) {
          calls.add(call.method);
          return handler(call);
        });
  }

  setUp(calls.clear);
  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  test('iOS and Android share one channel name and view type', () {
    expect(IosCameraGateway.channelName, AndroidCameraGateway.channelName);
    expect(IosCameraGateway.channelName, 'openroadeye/camera');
    expect(IosCameraGateway.previewViewType, 'openroadeye/camera_preview');
    expect(IosCameraGateway(), isA<ChannelCameraGateway>());
    expect(AndroidCameraGateway(), isA<ChannelCameraGateway>());
  });

  group('support', () {
    test('supported when the native side reports a rear camera', () async {
      mock((_) async => true);
      expect(await IosCameraGateway().isSupported(), isTrue);
      expect(calls, ['isSupported']);
    });

    test('simulator without a camera is unsupported', () async {
      mock((_) async => false);
      expect(await IosCameraGateway().isSupported(), isFalse);
    });

    test('anything but true is unsupported', () async {
      mock((_) async => 'true');
      expect(await IosCameraGateway().isSupported(), isFalse);
      mock((_) async => null);
      expect(await IosCameraGateway().isSupported(), isFalse);
    });

    test('platform error or missing handler is unsupported', () async {
      mock((_) async => throw PlatformException(code: 'boom'));
      expect(await IosCameraGateway().isSupported(), isFalse);
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
      expect(await IosCameraGateway().isSupported(), isFalse);
    });
  });

  group('protocol', () {
    test('only the documented methods are used', () async {
      mock((call) async {
        return switch (call.method) {
          'requestPermission' => 'granted',
          'diagnostics' => <Object?, Object?>{'analyzedFrames': 3},
          _ => null,
        };
      });
      final gateway = IosCameraGateway();
      expect(await gateway.requestPermission(), isTrue);
      await gateway.start();
      expect((await gateway.pollDiagnostics()).analyzedFrames, 3);
      await gateway.stop();
      expect(calls, ['requestPermission', 'start', 'diagnostics', 'stop']);
    });

    test('denied permission', () async {
      mock((_) async => 'denied');
      expect(await IosCameraGateway().requestPermission(), isFalse);
    });

    for (final code in const [
      'permission_denied',
      'cancelled',
      'not_foreground',
      'camera_unavailable',
      'configuration_failed',
      'unsupported',
    ]) {
      test('start error "$code" becomes CameraGatewayException', () async {
        mock((_) async => throw PlatformException(code: code));
        await expectLater(
          IosCameraGateway().start(),
          throwsA(
            isA<CameraGatewayException>().having((e) => e.code, 'code', code),
          ),
        );
      });
    }

    test('permission and diagnostics errors are mapped too', () async {
      mock((_) async => throw PlatformException(code: 'closed'));
      final gateway = IosCameraGateway();
      await expectLater(
        gateway.requestPermission(),
        throwsA(isA<CameraGatewayException>()),
      );
      await expectLater(
        gateway.pollDiagnostics(),
        throwsA(isA<CameraGatewayException>()),
      );
      await expectLater(gateway.stop(), throwsA(isA<CameraGatewayException>()));
    });

    test('diagnostics are clamped and pixels are dropped', () async {
      mock(
        (_) async => <Object?, Object?>{
          'analyzedFrames': 1 << 40,
          'width': 1920,
          'height': -1,
          'previewStreaming': true,
          'pixels': Uint8List(1000),
        },
      );
      final d = await IosCameraGateway().pollDiagnostics();
      expect(d.analyzedFrames, maxDiagnosticCount);
      expect(d.width, 1920);
      expect(d.height, 0);
      expect(d.previewStreaming, isTrue);
    });
  });

  group('preview', () {
    testWidgets('builds a UiKitView of the shared view type', (tester) async {
      final created = <Object?>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform_views,
        (call) async {
          if (call.method == 'create') {
            created.add((call.arguments as Map)['viewType']);
          }
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform_views,
          null,
        ),
      );
      late Widget built;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => built = SizedBox.expand(
              child: IosCameraGateway().buildPreview(context),
            ),
          ),
        ),
      );
      expect(find.byType(UiKitView), findsOneWidget);
      expect(
        tester.widget<UiKitView>(find.byType(UiKitView)).viewType,
        'openroadeye/camera_preview',
      );
      expect(built, isA<SizedBox>());
      await tester.pump();
      expect(created, ['openroadeye/camera_preview']);
    }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

    testWidgets('unsupported gateway renders nothing', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) =>
                const UnsupportedCameraGateway().buildPreview(context),
          ),
        ),
      );
      expect(find.byType(UiKitView), findsNothing);
    });
  });

  group('platform selection', () {
    test('iOS, Android, others', () {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      expect(createPlatformCameraGateway(), isA<IosCameraGateway>());
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      expect(createPlatformCameraGateway(), isA<AndroidCameraGateway>());
      debugDefaultTargetPlatformOverride = TargetPlatform.linux;
      expect(createPlatformCameraGateway(), isA<UnsupportedCameraGateway>());
    });
  });

  group('simulator without a camera', () {
    testWidgets('app shows unsupported and keeps synthetic replay', (
      tester,
    ) async {
      mock((call) async => call.method == 'isSupported' ? false : null);
      final replay = FakeReplay();
      final controller = SessionController(
        camera: IosCameraGateway(),
        replayEngine: replay,
      );
      await tester.pumpWidget(OpenRoadEyeApp(controller: controller));
      await tester.pump();
      await tester.pump();

      expect(controller.phase, Phase.unsupported);
      expect(find.text('Camera unsupported on this platform'), findsOneWidget);
      expect(controller.canStart, isFalse);
      expect(controller.canReplay, isTrue);

      await controller.runReplay();
      await tester.pump();
      expect(replay.replayCalls, 1);
      expect(controller.candidates, hasLength(1));
      expect(calls, ['isSupported']); // no permission prompt, no start

      // The app owns and disposes the controller when unmounted.
      await tester.pumpWidget(const SizedBox());
    });
  });
}
