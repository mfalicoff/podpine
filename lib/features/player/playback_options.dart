import 'dart:convert';

import '../../core/l10n.dart';

/// Whether silences are skipped. Earlier versions stored a strength
/// (conservative, moderate, aggressive) that never changed what the player
/// did; any of them now reads as [enabled].
enum SkipSilenceStrength {
  off,
  enabled;

  String get label => switch (this) {
    off => appStrings.silenceOff,
    enabled => appStrings.silenceOn,
  };

  static SkipSilenceStrength parse(String? value) => switch (value) {
    'enabled' || 'conservative' || 'moderate' || 'aggressive' => enabled,
    _ => off,
  };
}

class PlaybackPreferences {
  const PlaybackPreferences({
    this.speed = 1,
    this.skipSilence = SkipSilenceStrength.off,
  });

  final double speed;
  final SkipSilenceStrength skipSilence;
}

class PodcastPlaybackOverride {
  const PodcastPlaybackOverride({this.speed, this.skipSilence});

  final double? speed;
  final SkipSilenceStrength? skipSilence;

  bool get isEmpty => speed == null && skipSilence == null;
}

class PodcastChapter {
  const PodcastChapter({
    required this.start,
    required this.title,
    this.end,
    this.imageUrl,
    this.url,
  });

  final Duration start;
  final Duration? end;
  final String title;
  final String? imageUrl;
  final String? url;

  Map<String, Object?> toJson() => <String, Object?>{
    'startTime': start.inMilliseconds / 1000,
    if (end != null) 'endTime': end!.inMilliseconds / 1000,
    'title': title,
    if (imageUrl != null) 'img': imageUrl,
    if (url != null) 'url': url,
  };
}

class ChapterParser {
  const ChapterParser._();

  static List<PodcastChapter> parse(
    String metadata, {
    String description = '',
  }) {
    final decoded = _tryDecode(metadata);
    final rows = decoded is Map ? decoded['chapters'] : decoded;
    if (rows is List) {
      final chapters = rows
          .whereType<Map>()
          .map(_chapterFromJson)
          .whereType<PodcastChapter>()
          .toList();
      if (chapters.isNotEmpty) return _normalized(chapters);
    }
    return parseDescription(description);
  }

  /// Reads chapters from timestamps in show notes, such as
  /// `<p>00:00 Intro</p><p>05:12 Topic</p>` or `(00:00) Intro (05:12) Topic`.
  /// Each timestamp starts a chapter whose title runs to the next timestamp
  /// or line break. A single stray time ("recorded at 10:30") is not a list.
  static List<PodcastChapter> parseDescription(String description) {
    final plain = description
        .replaceAll(RegExp(r'<\s*br\s*/?\s*>', caseSensitive: false), '\n')
        .replaceAll(
          RegExp(
            r'<\s*/?\s*(p|div|li|ul|ol|h[1-6])\b[^>]*>',
            caseSensitive: false,
          ),
          '\n',
        )
        .replaceAll(RegExp(r'<[^>]+>'), ' ')
        .replaceAll('&nbsp;', ' ')
        .replaceAll('&amp;', '&');
    final timestamp = RegExp(
      r'(?<![\d:])[\(\[]?(?:(\d{1,2}):)?(\d{1,2}):(\d{2})(?![\d:])[\)\]]?',
    );
    final matches = timestamp.allMatches(plain).toList();
    final chapters = <PodcastChapter>[];
    for (var index = 0; index < matches.length; index++) {
      final match = matches[index];
      final hours = int.tryParse(match.group(1) ?? '') ?? 0;
      final minutes = int.tryParse(match.group(2)!) ?? 0;
      final seconds = int.tryParse(match.group(3)!) ?? 0;
      if (seconds > 59 || (hours > 0 && minutes > 59)) continue;
      final end = index + 1 < matches.length
          ? matches[index + 1].start
          : plain.length;
      var title = plain.substring(match.end, end);
      final lineBreak = title.indexOf('\n');
      if (lineBreak >= 0) title = title.substring(0, lineBreak);
      title = title
          .replaceFirst(RegExp(r'^[\s\-–—|:.)\]]+'), '')
          .replaceAll(RegExp(r'\s+'), ' ')
          .trim();
      if (title.isEmpty) continue;
      chapters.add(
        PodcastChapter(
          start: Duration(hours: hours, minutes: minutes, seconds: seconds),
          title: title,
        ),
      );
    }
    final normalized = _normalized(chapters);
    return normalized.length < 2 ? const <PodcastChapter>[] : normalized;
  }

  static String normalizeMetadata(Object? value) {
    if (value == null) return '[]';
    final decoded = value is String ? _tryDecode(value) : value;
    final rows = decoded is Map ? decoded['chapters'] : decoded;
    if (rows is! List) return '[]';
    final chapters = rows
        .whereType<Map>()
        .map(_chapterFromJson)
        .whereType<PodcastChapter>()
        .toList();
    return jsonEncode(
      _normalized(chapters).map((chapter) => chapter.toJson()).toList(),
    );
  }

  static Object? _tryDecode(String value) {
    if (value.trim().isEmpty) return null;
    try {
      return jsonDecode(value);
    } on FormatException {
      return null;
    }
  }

  static PodcastChapter? _chapterFromJson(Map row) {
    if (row['toc'] == false) return null;
    final seconds = _seconds(row['startTime'] ?? row['start']);
    if (seconds == null || seconds < 0) return null;
    final title = '${row['title'] ?? ''}'.trim();
    final endSeconds = _seconds(row['endTime'] ?? row['end']);
    return PodcastChapter(
      start: Duration(milliseconds: (seconds * 1000).round()),
      end: endSeconds == null
          ? null
          : Duration(milliseconds: (endSeconds * 1000).round()),
      title: title.isEmpty ? appStrings.chapter : title,
      imageUrl: _optionalText(row['img'] ?? row['imageUrl']),
      url: _optionalText(row['url']),
    );
  }

  /// Seconds as a number, a numeric string, or a clock like `01:02:03.5`.
  static double? _seconds(Object? value) {
    if (value is num) return value.toDouble();
    if (value is! String) return null;
    final text = value.trim();
    final plain = double.tryParse(text);
    if (plain != null) return plain;
    final parts = text.split(':');
    if (parts.length < 2 || parts.length > 3) return null;
    var total = 0.0;
    for (final part in parts) {
      final number = double.tryParse(part);
      if (number == null || number < 0) return null;
      total = total * 60 + number;
    }
    return total;
  }

  static String? _optionalText(Object? value) {
    final text = '${value ?? ''}'.trim();
    return text.isEmpty ? null : text;
  }

  static List<PodcastChapter> _normalized(List<PodcastChapter> chapters) {
    chapters.sort((a, b) => a.start.compareTo(b.start));
    final result = <PodcastChapter>[];
    for (final chapter in chapters) {
      if (result.isNotEmpty && result.last.start == chapter.start) continue;
      result.add(chapter);
    }
    return List<PodcastChapter>.unmodifiable(result);
  }
}
