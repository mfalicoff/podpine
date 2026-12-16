import 'package:flutter_test/flutter_test.dart';
import 'package:podpine/core/app_preferences.dart';
import 'package:podpine/core/backend/podcast_backend.dart';
import 'package:podpine/core/database/app_database.dart';
import 'package:podpine/features/details/podcast_detail_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  RemoteEpisode remote({
    bool completed = false,
    int position = 0,
    bool downloaded = false,
  }) => RemoteEpisode(
    id: 1,
    podcastId: 7,
    podcastTitle: 'Cast',
    title: 'Episode',
    description: '',
    artworkUrl: '',
    audioUrl: '',
    publishedAt: DateTime.utc(2026, 12, 1),
    durationSeconds: 600,
    positionSeconds: position,
    completed: completed,
    queued: false,
    downloaded: downloaded,
    isYoutube: false,
  );

  List<PodcastEpisodeFilter> matching(
    RemoteEpisode episode, [
    EpisodeRecord? local,
  ]) => PodcastEpisodeFilter.values
      .where((filter) => filter.matches(episode, local))
      .toList();

  test('a fresh episode is unplayed only', () {
    expect(matching(remote()), [
      PodcastEpisodeFilter.all,
      PodcastEpisodeFilter.unplayed,
    ]);
  });

  test('a started episode is unplayed and in progress', () {
    expect(matching(remote(position: 30)), [
      PodcastEpisodeFilter.all,
      PodcastEpisodeFilter.unplayed,
      PodcastEpisodeFilter.inProgress,
    ]);
  });

  test('a finished download is played and downloaded, not unplayed', () {
    expect(matching(remote(completed: true, downloaded: true)), [
      PodcastEpisodeFilter.all,
      PodcastEpisodeFilter.played,
      PodcastEpisodeFilter.downloaded,
    ]);
  });

  test('local playback state wins over the server copy', () {
    final local = EpisodeRecord(
      id: 1,
      podcastId: 7,
      podcastTitle: 'Cast',
      title: 'Episode',
      description: '',
      artworkUrl: '',
      audioUrl: '',
      publishedAt: DateTime.utc(2026, 12, 1),
      durationSeconds: 600,
      positionSeconds: 600,
      completed: true,
      queued: false,
      downloaded: false,
      isYoutube: false,
      chaptersJson: '[]',
      playbackIntent: 'progress',
      playbackMediaIdentity: '',
      updatedAt: DateTime.utc(2026, 12, 2),
    );
    expect(PodcastEpisodeFilter.unplayed.matches(remote(), local), isFalse);
    expect(PodcastEpisodeFilter.played.matches(remote(), local), isTrue);
  });

  test('each podcast remembers its own filter', () async {
    SharedPreferences.setMockInitialValues({});
    final preferences = AppPreferences();
    await preferences.setPodcastEpisodeFilter(7, 'unplayed');

    expect(await preferences.podcastEpisodeFilter(7), 'unplayed');
    expect(await preferences.podcastEpisodeFilter(8), isNull);
    expect(
      PodcastEpisodeFilter.parse('unplayed'),
      PodcastEpisodeFilter.unplayed,
    );
    expect(PodcastEpisodeFilter.parse(null), PodcastEpisodeFilter.all);
  });
}
