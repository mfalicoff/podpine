import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:podpine/features/player/podpine_audio_handler.dart';
import 'package:podpine/features/player/silence_map.dart';

/// Builds levels from (level, milliseconds) runs, one byte per 10 ms.
Uint8List _levels(List<(int, int)> runs) => Uint8List.fromList([
  for (final (level, ms) in runs) ...List<int>.filled(ms ~/ 10, level),
]);

/// Speech that dips between words but never goes quiet for long.
List<(int, int)> _speech(int ms) => [
  for (var at = 0; at < ms; at += 300) ...[(72, 240), (55, 60)],
];

void main() {
  const detector = SilenceDetector();

  test('a long pause is shortened, keeping a natural beat', () {
    final map = detector.detect(
      _levels([..._speech(6000), (12, 1500), ..._speech(6000)]),
    );

    expect(map.ranges, hasLength(1));
    final range = map.ranges.single;
    // The pause runs 6000-7500 ms; 200 ms before and 150 ms after are kept.
    expect(range.startMs, 6200);
    expect(range.endMs, 7350);
  });

  test('an episode with few pauses still finds them', () {
    // One pause in a minute of speech: under 3 % of the file is quiet.
    final map = detector.detect(
      _levels([..._speech(30000), (12, 1500), ..._speech(30000)]),
    );

    expect(map.ranges, hasLength(1));
  });

  test('pauses between words and short breaths are left alone', () {
    final map = detector.detect(
      _levels([..._speech(6000), (12, 400), ..._speech(6000)]),
    );

    expect(map.ranges, isEmpty);
  });

  test('a click inside a pause does not split it', () {
    final map = detector.detect(
      _levels([
        ..._speech(6000),
        (12, 600),
        (70, 20),
        (12, 600),
        ..._speech(6000),
      ]),
    );

    expect(map.ranges, hasLength(1));
    expect(map.ranges.single.startMs, 6200);
  });

  test('a noisy recording finds pauses above its room tone', () {
    // Room tone around -55 dB, speech around -25 dB.
    final map = detector.detect(
      _levels([
        for (var i = 0; i < 4; i++) ...[
          for (var at = 0; at < 5000; at += 300) ...[(75, 240), (62, 60)],
          (45, 1200),
        ],
      ]),
    );

    expect(map.ranges, hasLength(4));
  });

  test('music with no quiet parts is never cut', () {
    final map = detector.detect(
      _levels([
        for (var at = 0; at < 20000; at += 500) ...[(70, 250), (62, 250)],
      ]),
    );

    expect(map.ranges, isEmpty);
  });

  test('maps survive storage; old versions and failures are recognised', () {
    const map = SilenceMap([
      SilenceRange(1000, 2000),
      SilenceRange(5000, 5600),
    ]);

    expect(SilenceMap.decode(map.encode())?.ranges, map.ranges);
    expect(map.skippedMs, 1600);
    expect(
      SilenceMap.decode(const SilenceMap.failed().encode())?.failed,
      isTrue,
    );
    expect(SilenceMap.decode('{"v":0,"r":[1,2]}'), isNull);
    expect(SilenceMap.decode('not json'), isNull);
    expect(SilenceMap.decode(null), isNull);
  });

  test('the handler skips with the map only for scanned downloads', () {
    String mode({
      bool enabled = true,
      bool local = true,
      bool hasMap = true,
      bool nativeSupported = true,
    }) => PodpineAudioHandler.silenceModeFor(
      enabled: enabled,
      local: local,
      hasMap: hasMap,
      nativeSupported: nativeSupported,
    );

    expect(mode(enabled: false), SilenceMode.off);
    expect(mode(), SilenceMode.map);
    expect(mode(nativeSupported: false), SilenceMode.map);
    // A stream, or a download still being scanned.
    expect(mode(local: false), SilenceMode.native);
    expect(mode(hasMap: false), SilenceMode.native);
    expect(mode(local: false, nativeSupported: false), SilenceMode.unavailable);
  });

  test('the next silence is found from the playing position', () {
    const ranges = [
      SilenceRange(1000, 2000),
      SilenceRange(5000, 6000),
      SilenceRange(9000, 9500),
    ];

    expect(PodpineAudioHandler.nextSilence(ranges, 0), ranges[0]);
    expect(PodpineAudioHandler.nextSilence(ranges, 1500), ranges[0]);
    // Nothing left to skip within the last 50 ms.
    expect(PodpineAudioHandler.nextSilence(ranges, 1960), ranges[1]);
    expect(PodpineAudioHandler.nextSilence(ranges, 7000), ranges[2]);
    expect(PodpineAudioHandler.nextSilence(ranges, 9500), isNull);
  });
}
