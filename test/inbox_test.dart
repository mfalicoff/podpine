import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:podpine/core/database/app_database.dart';
import 'package:podpine/features/inbox/inbox_models.dart';

void main() {
  final today = DateTime.now().toUtc();
  final yesterday = today.subtract(const Duration(days: 1));

  test('the first sync files episodes older than a week as seen', () async {
    final database = AppDatabase(NativeDatabase.memory());
    addTearDown(database.close);
    await database.replaceRemoteSnapshot(
      podcasts: [_podcast()],
      episodes: [
        _episode(1, publishedAt: today.subtract(const Duration(days: 20))),
        _episode(2, publishedAt: yesterday),
      ],
      queue: const [],
    );

    expect((await database.watchInbox().first).map((e) => e.id), [2]);
    expect(await database.watchRecentEpisodes().first, hasLength(2));

    // Later syncs bring new episodes whatever their date.
    await database.replaceRemoteSnapshot(
      podcasts: [_podcast()],
      episodes: [
        _episode(1, publishedAt: today.subtract(const Duration(days: 20))),
        _episode(2, publishedAt: yesterday),
        _episode(3, publishedAt: today.subtract(const Duration(days: 10))),
      ],
      queue: const [],
    );
    expect(
      (await database.watchInbox().first).map((e) => e.id),
      unorderedEquals([2, 3]),
    );
  });

  test(
    'Inbox discovery, tombstones, and preferences persist across restarts',
    () async {
      final directory = await Directory.systemTemp.createTemp('podpine-inbox-');
      final file = File('${directory.path}/podpine.sqlite');
      addTearDown(() => directory.delete(recursive: true));

      var database = AppDatabase(NativeDatabase(file));
      await database.replaceRemoteSnapshot(
        podcasts: [_podcast()],
        episodes: [
          _episode(
            1,
            publishedAt: yesterday.subtract(const Duration(hours: 1)),
          ),
        ],
        queue: const [],
      );

      expect((await database.watchInbox().first).map((e) => e.id), [1]);
      expect(await database.watchInboxUnreadCount().first, 1);
      await database.removeFromInbox(1);
      await database.close();

      database = AppDatabase(NativeDatabase(file));
      addTearDown(database.close);
      expect(await database.watchInbox().first, isEmpty);
      expect((await database.watchRecentEpisodes().first).single.id, 1);

      await database.replaceRemoteSnapshot(
        podcasts: [_podcast()],
        episodes: [
          _episode(
            1,
            publishedAt: yesterday.subtract(const Duration(hours: 1)),
          ),
          _episode(2, publishedAt: yesterday),
        ],
        queue: const [],
      );
      expect((await database.watchInbox().first).map((e) => e.id), [2]);

      await database.restoreToInbox(1);
      await database.setDownloaded(2, true);

      expect(
        (await database
                .watchInbox(filter: InboxFilter.all, sort: InboxSort.oldest)
                .first)
            .map((e) => e.id),
        [1, 2],
      );

      await database.addToQueue(2);
      expect((await database.watchInbox().first).map((episode) => episode.id), [
        1,
      ]);
      expect(await database.watchInboxUnreadCount().first, 1);

      await database.setCompleted(1, true);
      expect(await database.watchInbox().first, isEmpty);
      expect(await database.watchInboxUnreadCount().first, 0);

      await database.removeFromQueue(2);
      expect(
        (await database.watchInbox(filter: InboxFilter.downloaded).first)
            .single
            .id,
        2,
      );
      expect(await database.watchInboxUnreadCount().first, 1);

      await database.setInboxSwipePreferences(
        const InboxSwipePreferences(
          left: InboxSwipeAction.download,
          right: InboxSwipeAction.playNext,
          markRemovedAsPlayed: false,
        ),
      );
      await database.setPodcastInboxOverride(
        7,
        const PodcastInboxOverride(left: InboxSwipeAction.remove),
      );
      final preferences = await database.resolvedInboxSwipePreferences(7);
      expect(preferences.left, InboxSwipeAction.remove);
      expect(preferences.right, InboxSwipeAction.playNext);
      expect(preferences.markRemovedAsPlayed, isFalse);
    },
  );
}

PodcastRowsCompanion _podcast() =>
    const PodcastRowsCompanion(id: Value(7), title: Value('Inbox Cast'));

EpisodeRowsCompanion _episode(int id, {required DateTime publishedAt}) =>
    EpisodeRowsCompanion.insert(
      id: Value(id),
      podcastId: 7,
      podcastTitle: 'Inbox Cast',
      title: 'Episode $id',
      publishedAt: publishedAt,
      updatedAt: publishedAt,
    );
