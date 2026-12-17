import 'package:flutter_test/flutter_test.dart';
import 'package:podpine/features/library/library_models.dart';

void main() {
  const shows = [(1, 'banana'), (2, 'Apple'), (3, 'cherry')];
  List<String> order(
    LibrarySort sort, {
    Map<int, DateTime> latest = const {},
    Map<int, DateTime> latestUnplayed = const {},
    Map<int, int> unplayed = const {},
  }) => sort
      .apply(
        shows,
        id: (show) => show.$1,
        title: (show) => show.$2,
        latestEpisodes: latest,
        latestUnplayedEpisodes: latestUnplayed,
        unplayedCounts: unplayed,
      )
      .map((show) => show.$2)
      .toList();

  test('A–Z ignores case', () {
    expect(order(LibrarySort.title), ['Apple', 'banana', 'cherry']);
  });

  test('latest puts the newest episode first and unknown dates last', () {
    expect(
      order(
        LibrarySort.latest,
        latest: {1: DateTime.utc(2026, 12, 1), 3: DateTime.utc(2026, 12, 14)},
      ),
      ['cherry', 'banana', 'Apple'],
    );
  });

  test('most unplayed first, ties broken alphabetically', () {
    expect(order(LibrarySort.unplayed, unplayed: {1: 2, 2: 5, 3: 2}), [
      'Apple',
      'banana',
      'cherry',
    ]);
  });

  test('latest unplayed ignores played episodes; fully played shows last', () {
    expect(
      order(
        LibrarySort.latestUnplayed,
        // Banana has the newest episode overall, but it has been played.
        latest: {1: DateTime.utc(2026, 12, 16), 3: DateTime.utc(2026, 12, 14)},
        latestUnplayed: {
          1: DateTime.utc(2026, 12, 1),
          3: DateTime.utc(2026, 12, 14),
        },
      ),
      ['cherry', 'banana', 'Apple'],
    );
  });

  test('unknown stored values fall back to A–Z', () {
    expect(LibrarySort.parse('nonsense'), LibrarySort.title);
    expect(LibrarySort.parse('latest'), LibrarySort.latest);
    expect(LibrarySort.parse('latestUnplayed'), LibrarySort.latestUnplayed);
  });
}
