import 'package:audio_service/audio_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:podpine/features/player/podpine_audio_handler.dart';

void main() {
  List<String> apply(List<String> ids, List<QueueEdit> edits) {
    final working = List<String>.of(ids);
    for (final edit in edits) {
      switch (edit) {
        case QueueRemove(:final index):
          working.removeAt(index);
        case QueueMove(:final from, :final to):
          working.insert(to, working.removeAt(from));
        case QueueInsert(:final index, :final id):
          working.insert(index, id);
      }
    }
    return working;
  }

  test('queue edits reach the new order', () {
    for (final (from, to) in [
      (['a', 'b', 'c'], ['b', 'c']),
      (['a', 'b', 'c'], ['a', 'c', 'b']),
      (['a', 'b', 'c'], ['c', 'a', 'd', 'b']),
      (['a'], ['x', 'a', 'y']),
      (['a', 'b', 'c', 'd'], ['d', 'c', 'b', 'a']),
    ]) {
      expect(
        apply(from, PodpineAudioHandler.planQueueEdits(from, to)),
        to,
        reason: '$from -> $to',
      );
    }
  });

  test('removing the finished episode is a single removal', () {
    expect(
      PodpineAudioHandler.planQueueEdits(['a', 'b', 'c'], ['b', 'c']),
      hasLength(1),
    );
  });

  MediaItem item(String id, [String url = 'https://media.test/x.mp3']) =>
      MediaItem(id: id, title: id, extras: {audioUrlExtra: '$url#$id'});

  test('a changed source or a missing active item rebuilds instead', () {
    final previous = [item('a'), item('b')];
    expect(
      PodpineAudioHandler.canEditInPlace(previous, [item('b'), item('a')], 'a'),
      isTrue,
    );
    expect(
      PodpineAudioHandler.canEditInPlace(previous, [
        item('a', 'file:///downloads/a.mp3'),
        item('b'),
      ], 'a'),
      isFalse,
    );
    expect(
      PodpineAudioHandler.canEditInPlace(previous, [item('b')], 'a'),
      isFalse,
    );
  });
}
