import '../../l10n/generated/app_localizations.dart';

enum LibraryArtworkSize {
  small,
  medium,
  large;

  String label(AppLocalizations l10n) => switch (this) {
    LibraryArtworkSize.small => l10n.artworkSmall,
    LibraryArtworkSize.medium => l10n.artworkMedium,
    LibraryArtworkSize.large => l10n.artworkLarge,
  };

  static LibraryArtworkSize parse(String? value) => values.firstWhere(
    (size) => size.name == value,
    orElse: () => LibraryArtworkSize.medium,
  );
}

enum LibrarySort {
  title,
  latest,
  unplayed;

  String label(AppLocalizations l10n) => switch (this) {
    LibrarySort.title => l10n.sortTitle,
    LibrarySort.latest => l10n.sortLatestEpisode,
    LibrarySort.unplayed => l10n.sortMostUnplayed,
  };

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
