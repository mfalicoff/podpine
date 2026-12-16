enum LibraryArtworkSize {
  small('Small'),
  medium('Medium'),
  large('Large');

  const LibraryArtworkSize(this.label);

  final String label;

  static LibraryArtworkSize parse(String? value) => values.firstWhere(
    (size) => size.name == value,
    orElse: () => LibraryArtworkSize.medium,
  );
}

enum LibrarySort {
  title('A–Z'),
  latest('Latest episode'),
  unplayed('Most unplayed');

  const LibrarySort(this.label);

  final String label;

  static LibrarySort parse(String? value) => values.firstWhere(
    (sort) => sort.name == value,
    orElse: () => LibrarySort.title,
  );

  /// Orders [podcasts]; ties, and shows with no data, fall back to A–Z.
  List<T> apply<T>(
    List<T> podcasts, {
    required int Function(T podcast) id,
    required String Function(T podcast) title,
    Map<int, DateTime> latestEpisodes = const {},
    Map<int, int> unplayedCounts = const {},
  }) {
    int byTitle(T a, T b) =>
        title(a).toLowerCase().compareTo(title(b).toLowerCase());
    final epoch = DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
    final compare = switch (this) {
      LibrarySort.title => byTitle,
      LibrarySort.latest => (T a, T b) {
        final result = (latestEpisodes[id(b)] ?? epoch).compareTo(
          latestEpisodes[id(a)] ?? epoch,
        );
        return result != 0 ? result : byTitle(a, b);
      },
      LibrarySort.unplayed => (T a, T b) {
        final result = (unplayedCounts[id(b)] ?? 0).compareTo(
          unplayedCounts[id(a)] ?? 0,
        );
        return result != 0 ? result : byTitle(a, b);
      },
    };
    return List<T>.of(podcasts)..sort(compare);
  }
}

class LibraryPreferences {
  const LibraryPreferences({
    this.artworkSize = LibraryArtworkSize.medium,
    this.sort = LibrarySort.title,
  });

  final LibraryArtworkSize artworkSize;
  final LibrarySort sort;
}
