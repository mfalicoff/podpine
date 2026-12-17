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
  unplayed,

  /// By each show's newest episode not yet played, so shows with something
  /// new to hear come first.
  latestUnplayed;

  String label(AppLocalizations l10n) => switch (this) {
    LibrarySort.title => l10n.sortTitle,
    LibrarySort.latest => l10n.sortLatestEpisode,
    LibrarySort.unplayed => l10n.sortMostUnplayed,
    LibrarySort.latestUnplayed => l10n.sortLatestUnplayed,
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
    Map<int, DateTime> latestUnplayedEpisodes = const {},
    Map<int, int> unplayedCounts = const {},
  }) {
    int byTitle(T a, T b) =>
        title(a).toLowerCase().compareTo(title(b).toLowerCase());
    final epoch = DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
    int Function(T, T) newestFirst(Map<int, DateTime> dates) => (T a, T b) {
      final result = (dates[id(b)] ?? epoch).compareTo(dates[id(a)] ?? epoch);
      return result != 0 ? result : byTitle(a, b);
    };
    final compare = switch (this) {
      LibrarySort.title => byTitle,
      LibrarySort.latest => newestFirst(latestEpisodes),
      LibrarySort.latestUnplayed => newestFirst(latestUnplayedEpisodes),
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
