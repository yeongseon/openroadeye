// Local desktop-only boundary timing (not a CI gate, not a device result).
//   cargo build --locked --release -p openroadeye-mobile
//   OPENROADEYE_BRIDGE_LIB=../../target/release/libopenroadeye_mobile.so \
//     flutter test tool/boundary_timing.dart   (needs flutter_test for the VM runner)
// Measures Dart->Rust->Dart round trips of Session.feed on a synthetic frame.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:openroadeye_bridge/openroadeye_bridge.dart';

void main() {
  test('feed round trip timing', () async {
    await initOpenRoadEyeBridge(
        libraryPath: Platform.environment['OPENROADEYE_BRIDGE_LIB'] ??
            '../../target/release/libopenroadeye_mobile.so');
    const n = 2000;
    final session = BridgeSession.newSession(headerJson: '{"contract_version":1}');
    const lane =
        '{"points":[[0.5,0.4],[0.5,1.0]],"kind":"solid","confidence":0.9}';
    const veh = '{"bbox":[0.28,0.5,0.48,0.8],"confidence":0.9}';
    for (var i = 0; i < 200; i++) {
      await session.feed(
          frameJson:
              '{"frame_seq":$i,"capture_ns":${i * 1000},"vehicles":[$veh],"lanes":[$lane]}');
    }
    final us = <int>[];
    final sw = Stopwatch();
    for (var i = 200; i < 200 + n; i++) {
      final f =
          '{"frame_seq":$i,"capture_ns":${i * 1000},"vehicles":[$veh],"lanes":[$lane]}';
      sw
        ..reset()
        ..start();
      await session.feed(frameJson: f);
      sw.stop();
      us.add(sw.elapsedMicroseconds);
    }
    us.sort();
    // ignore: avoid_print
    print('feed round trip over $n calls (1 vehicle, 1 lane): '
        'median ${us[n ~/ 2]} us, p95 ${us[(n * 0.95).floor()]} us, max ${us.last} us');
    session.dispose();
  });
}
