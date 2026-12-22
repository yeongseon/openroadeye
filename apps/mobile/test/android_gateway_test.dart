import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openroadeye_mobile/src/camera/android_camera_gateway.dart';
import 'package:openroadeye_mobile/src/camera/camera_gateway.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel(AndroidCameraGateway.channelName);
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
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  test('only the documented methods are used', () async {
    mock((call) async {
      return switch (call.method) {
        'requestPermission' => 'granted',
        'diagnostics' => <Object?, Object?>{'analyzedFrames': 2},
        _ => null,
      };
    });
    final gateway = AndroidCameraGateway();
    expect(await gateway.requestPermission(), isTrue);
    await gateway.start();
    await gateway.pollDiagnostics();
    await gateway.stop();
    expect(calls, ['requestPermission', 'start', 'diagnostics', 'stop']);
  });

  test('denied permission', () async {
    mock((_) async => 'denied');
    expect(await AndroidCameraGateway().requestPermission(), isFalse);
  });

  test('platform errors become CameraGatewayException', () async {
    mock((_) async => throw PlatformException(code: 'camera_unavailable'));
    await expectLater(
      AndroidCameraGateway().start(),
      throwsA(
        isA<CameraGatewayException>().having(
          (e) => e.code,
          'code',
          'camera_unavailable',
        ),
      ),
    );
  });

  test('diagnostics are clamped and unknown data is dropped', () async {
    mock(
      (_) async => <Object?, Object?>{
        'analyzedFrames': 1 << 40,
        'width': -5,
        'height': 1e9,
        'previewStreaming': 'yes',
        'pixels': List<int>.filled(1000, 1),
      },
    );
    final d = await AndroidCameraGateway().pollDiagnostics();
    expect(d.analyzedFrames, maxDiagnosticCount);
    expect(d.width, 0);
    expect(d.height, maxDiagnosticDimension);
    expect(d.previewStreaming, isFalse);
  });

  test('null or malformed diagnostics are empty', () {
    expect(CameraDiagnostics.fromMap(null), const CameraDiagnostics());
    expect(
      CameraDiagnostics.fromMap({'analyzedFrames': double.nan}),
      const CameraDiagnostics(),
    );
  });

  test('unsupported gateway never starts', () async {
    const gateway = UnsupportedCameraGateway();
    expect(await gateway.isSupported(), isFalse);
    expect(await gateway.requestPermission(), isFalse);
    await expectLater(gateway.start(), throwsA(isA<CameraGatewayException>()));
    await gateway.stop();
  });
}
