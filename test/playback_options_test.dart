import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:podpine/features/player/playback_options.dart';

void main() {
  test('Podcasting 2.0 JSON chapters are normalized and sorted', () {
    final chapters = ChapterParser.parse(
      jsonEncode({
        'version': '1.2.0',
        'chapters': [
          {'startTime': 90.5, 'title': 'Topic'},
          {'startTime': 0, 'title': 'Intro'},
          {'startTime': 60, 'title': 'Hidden', 'toc': false},
          {'startTime': -1, 'title': 'Invalid'},
        ],
      }),
    );

    expect(chapters.map((chapter) => chapter.title), ['Intro', 'Topic']);
    expect(chapters.last.start, const Duration(milliseconds: 90500));
  });

  test('description timestamps provide offline chapter fallback', () {
    final chapters = ChapterParser.parse(
      '[]',
      description: '''
        <p>00:00 – Welcome</p><br>
        12:34 Interview<br/>
        1:02:03 | Listener questions
      ''',
    );

    expect(chapters.map((chapter) => chapter.title), [
      'Welcome',
      'Interview',
      'Listener questions',
    ]);
    expect(
      chapters.last.start,
      const Duration(hours: 1, minutes: 2, seconds: 3),
    );
  });

  test('paragraph show notes give one chapter per timestamp', () {
    final chapters = ChapterParser.parse(
      '[]',
      description:
          '<p>00:00 Intro</p><p>05:12 The trail</p><p>31:40 Wrap-up</p>',
    );

    expect(chapters.map((chapter) => chapter.title), [
      'Intro',
      'The trail',
      'Wrap-up',
    ]);
  });

  test('timestamps listed on one line still split into chapters', () {
    final chapters = ChapterParser.parse(
      '[]',
      description: 'Chapters: (00:00) Intro (05:12) The trail [31:40] Wrap-up',
    );

    expect(chapters.map((chapter) => chapter.title), [
      'Intro',
      'The trail',
      'Wrap-up',
    ]);
    expect(chapters[1].start, const Duration(minutes: 5, seconds: 12));
  });

  test('a lone time in the notes is not a chapter list', () {
    expect(
      ChapterParser.parse('[]', description: 'Recorded live at 10:30 today.'),
      isEmpty,
    );
  });

  test('clock-style JSON start times are understood', () {
    final chapters = ChapterParser.parse(
      jsonEncode([
        {'startTime': '00:00:00', 'title': 'Intro'},
        {'startTime': '00:05:12', 'title': 'The trail'},
        {'startTime': '01:02:03', 'title': 'Questions'},
      ]),
    );

    expect(chapters.map((chapter) => chapter.title), [
      'Intro',
      'The trail',
      'Questions',
    ]);
    expect(
      chapters.last.start,
      const Duration(hours: 1, minutes: 2, seconds: 3),
    );
  });

  test('skip-silence values round trip through persisted names', () {
    for (final value in SkipSilenceStrength.values) {
      expect(SkipSilenceStrength.parse(value.name), value);
    }
    expect(SkipSilenceStrength.parse('future-value'), SkipSilenceStrength.off);
    // The old strengths never changed playback; they all mean on.
    for (final legacy in ['conservative', 'moderate', 'aggressive']) {
      expect(SkipSilenceStrength.parse(legacy), SkipSilenceStrength.enabled);
    }
  });
}
