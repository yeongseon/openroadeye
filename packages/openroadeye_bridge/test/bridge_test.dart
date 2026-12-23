// Runs against the real native library (Linux desktop host). Build it first:
//   cargo build --locked -p openroadeye-mobile
// Override the location with OPENROADEYE_BRIDGE_LIB. Missing library is a
// failure, not a skip.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:openroadeye_bridge/openroadeye_bridge.dart';

const header = '{"contract_version":1}';
const maxLineBytes = 128 * 1024; // mirrors openroadeye_core::MAX_LINE_BYTES

String empty(int seq, int ns) =>
    '{"frame_seq":$seq,"capture_ns":$ns,"vehicles":[],"lanes":[]}';

String padded(String record, int size) => record.padRight(size);

final fixtures = Directory('../../fixtures/replay');

Map<String, List<String>> loadExpected() {
  final raw = jsonDecode(
    File('${fixtures.path}/expected.json').readAsStringSync(),
  ) as Map<String, dynamic>;
  return raw.map((k, v) => MapEntry(k, List<String>.from(v as List)));
}

String wireName(CrossingDirection d) =>
    d == CrossingDirection.leftToRight ? 'left_to_right' : 'right_to_left';

void main() {
  final expected = loadExpected();

  setUpAll(() async {
    final path =
        Platform.environment['OPENROADEYE_BRIDGE_LIB'] ??
        '../../target/debug/libopenroadeye_mobile.so';
    expect(
      File(path).existsSync(),
      isTrue,
      reason: 'native library missing: build with cargo build --locked -p openroadeye-mobile',
    );
    await initOpenRoadEyeBridge(libraryPath: path);
  });

  test('every shared fixture has an expectation and vice versa', () {
    final onDisk = fixtures
        .listSync()
        .map((f) => f.uri.pathSegments.last)
        .where((n) => n.endsWith('.jsonl'))
        .map((n) => n.substring(0, n.length - '.jsonl'.length))
        .toSet();
    expect(onDisk, expected.keys.toSet());
  });

  group('shared synthetic fixtures', () {
    for (final entry in expected.entries) {
      test('${entry.key}: replay and session match goldens', () async {
        final text = File('${fixtures.path}/${entry.key}.jsonl')
            .readAsStringSync();

        final replayed = await replay(jsonl: text);
        expect(replayed.map((e) => wireName(e.direction)), entry.value);

        final lines = const LineSplitter().convert(text);
        final session = BridgeSession.newSession(headerJson: lines.first);
        final streamed = <RoadEvent>[];
        for (final line in lines.skip(1)) {
          streamed.addAll(await session.feed(frameJson: line));
        }
        await session.stop();
        expect(streamed, replayed);
        for (final e in streamed) {
          expect(e.startNs <= e.endNs, isTrue);
          expect(
            e.motionChecked,
            isFalse,
          ); // synthetic fixtures carry no motion
        }
        session.dispose();
      });
    }
  });

  test(
    'motion samples set the evidence flag without changing decisions',
    () async {
      final lines = const LineSplitter().convert(
        File('${fixtures.path}/solid_crossing.jsonl').readAsStringSync(),
      );
      final withMotion = [
        lines.first,
        for (final l in lines.skip(1))
          jsonEncode({
            ...jsonDecode(l) as Map<String, dynamic>,
            'motion': {'yaw_rate_rad_s': 0.0},
          }),
      ].join('\n');
      final events = await replay(jsonl: withMotion);
      expect(
        events.map((e) => wireName(e.direction)),
        expected['solid_crossing'],
      );
      expect(events.every((e) => e.motionChecked), isTrue);
    },
  );

  test('capture timestamps above 2^53 retain exact nanoseconds', () async {
    const offset = 9007199254740993;
    final text = File('${fixtures.path}/solid_crossing.jsonl')
        .readAsStringSync();
    final lines = const LineSplitter().convert(text);
    final shifted = [
      lines.first,
      for (final line in lines.skip(1))
        jsonEncode(
          (jsonDecode(line) as Map<String, dynamic>)
            ..update('capture_ns', (value) => (value as int) + offset),
        ),
    ].join('\n');
    final original = (await replay(jsonl: text)).single;
    final result = (await replay(jsonl: shifted)).single;
    expect(result.direction, original.direction);
    expect(result.startNs, original.startNs + BigInt.from(offset));
    expect(result.endNs, original.endNs + BigInt.from(offset));
  });

  group('errors', () {
    test('unsupported and malformed headers', () async {
      expect(
        () => BridgeSession.newSession(headerJson: '{"contract_version":2}'),
        throwsA(BridgeError.unsupportedVersion),
      );
      expect(
        () => BridgeSession.newSession(headerJson: ''),
        throwsA(BridgeError.invalidObservation),
      );
      await expectLater(
        replay(jsonl: '{"contract_version":2}\n'),
        throwsA(BridgeError.unsupportedVersion),
      );
    });

    test('bad input is rejected and the session can retry', () async {
      final session = BridgeSession.newSession(headerJson: header);
      for (final bad in ['', '{', '{"plate":"x"}']) {
        await expectLater(
          session.feed(frameJson: bad),
          throwsA(BridgeError.invalidObservation),
        );
      }
      expect(await session.feed(frameJson: empty(1, 1)), isEmpty);
      session.dispose();
    });

    test('line cap is exact', () async {
      final session = BridgeSession.newSession(headerJson: header);
      await expectLater(
        session.feed(frameJson: padded(empty(1, 1), maxLineBytes + 1)),
        throwsA(BridgeError.invalidObservation),
      );
      // The rejected frame did not consume seq 1.
      expect(
        await session.feed(frameJson: padded(empty(1, 1), maxLineBytes)),
        isEmpty,
      );
      await expectLater(
        replay(jsonl: '$header\n${padded(empty(1, 1), maxLineBytes + 1)}\n'),
        throwsA(BridgeError.invalidObservation),
      );
      session.dispose();
    });

    test(
      'stale frames are rejected, then stop is idempotent and closes',
      () async {
        final session = BridgeSession.newSession(headerJson: header);
        await session.feed(frameJson: empty(1, 10));
        await expectLater(
          session.feed(frameJson: empty(1, 20)),
          throwsA(BridgeError.staleFrame),
        );
        await expectLater(
          session.feed(frameJson: empty(2, 10)),
          throwsA(BridgeError.staleFrame),
        );
        await session.feed(frameJson: empty(2, 20));
        expect(session.isClosed, isFalse);
        await session.stop();
        await session.stop();
        expect(session.isClosed, isTrue);
        await expectLater(
          session.feed(frameJson: empty(3, 30)),
          throwsA(BridgeError.closedSession),
        );
        session.dispose();
        expect(session.isDisposed, isTrue);
      },
    );

    test('stats and session id match the core after stop', () async {
      final session = BridgeSession.newSession(
        headerJson: '{"contract_version":1,"session_id":"abc-123"}',
      );
      expect(session.sessionId, 'abc-123');
      await session.feed(frameJson: empty(1, 10));
      await expectLater(
        session.feed(frameJson: empty(1, 20)),
        throwsA(BridgeError.staleFrame),
      );
      await expectLater(
        session.feed(frameJson: '{'),
        throwsA(BridgeError.invalidObservation),
      );
      await session.stop();
      final stats = session.stats;
      expect(stats.acceptedFrames, BigInt.one);
      expect(stats.rejectedStale, BigInt.one);
      expect(stats.rejectedInvalid, BigInt.one);
      expect(stats.framesWithoutSolidLine, BigInt.one);
      expect(stats.events, BigInt.zero);
      session.dispose();
      final bare = BridgeSession.newSession(headerJson: header);
      expect(bare.sessionId, isNull);
      bare.dispose();
    });

    test('sessions are independent: no cross-session state', () async {
      final a = BridgeSession.newSession(headerJson: header);
      final b = BridgeSession.newSession(headerJson: header);
      await a.feed(frameJson: empty(5, 50));
      expect(await b.feed(frameJson: empty(1, 1)), isEmpty);
      await a.stop();
      expect(b.isClosed, isFalse);
      a.dispose();
      b.dispose();
    });
  });
}
