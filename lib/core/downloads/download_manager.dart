import '../l10n.dart';
import 'dart:async';
import 'dart:collection';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../database/app_database.dart';
import '../diagnostics/diagnostics.dart';
import 'download_file_store.dart';
import 'download_models.dart';
import 'download_platform.dart';

typedef DownloadClientFactory = http.Client Function();

class DownloadManager extends ChangeNotifier {
  DownloadManager(
    this.database, {
    DownloadFileStore? files,
    StorageSpaceProbe? storage,
    DownloadNetworkProbe? network,
    ChargingStateProbe? charging,
    DownloadClientFactory? clientFactory,
    this.onDownloadedChanged,
    this.storageReserveBytes = 100 * 1024 * 1024,
    this.diagnostics = const SentryDiagnosticReporter(),
    DateTime Function()? now,
  }) : files = files ?? const DeviceDownloadFileStore(),
       storage = storage ?? const DeviceStorageSpaceProbe(),
       network = network ?? const DeviceDownloadNetworkProbe(),
       charging = charging ?? const DeviceChargingStateProbe(),
       _now = now ?? DateTime.now,
       _clientFactory = clientFactory ?? http.Client.new;

  final AppDatabase database;
  final DownloadFileStore files;
  final StorageSpaceProbe storage;
  final DownloadNetworkProbe network;
  final ChargingStateProbe charging;
  final DownloadClientFactory _clientFactory;
  final DateTime Function() _now;
  final Future<void> Function(EpisodeRecord episode, bool downloaded)?
  onDownloadedChanged;
  final int storageReserveBytes;
  final DiagnosticReporter diagnostics;
  final Map<int, _ActiveDownload> _active = <int, _ActiveDownload>{};
  final Set<int> _starting = <int>{};
  final Queue<Completer<void>> _waitingForSlot = Queue<Completer<void>>();
  int _transfers = 0;
  String? _directory;

  /// Transfers that run at once; the rest wait their turn, queued.
  static const maxConcurrentTransfers = 3;

  /// Failed automatic downloads stop retrying after this many attempts.
  static const maxAutomaticAttempts = 8;
  StreamSubscription<List<EpisodeRecord>>? _episodeSubscription;
  StreamSubscription<List<int>>? _queueSubscription;
  Timer? _policyTimer;

  /// A hash of the episode fields the download rules read.
  int? _ruleInputs;
  DateTime? _policyDeadline;
  Future<void>? _evaluationInFlight;
  bool _evaluationRequested = false;

  bool _disposed = false;
  DownloadStorageSnapshot? _storageSnapshot;

  bool isActive(int episodeId) => _active.containsKey(episodeId);
  DownloadStorageSnapshot? get storageSnapshot => _storageSnapshot;
  bool get isLowStorage => _storageSnapshot?.isLowStorage ?? false;

  /// The absolute path of a stored download path. Jobs store bare file names
  /// because the app container moves on iOS updates and restores; older rows
  /// stored absolute paths, so only the file name is used either way. Null
  /// until [initialize] has found the downloads directory.
  String? resolvePath(String stored) {
    final directory = _directory;
    return directory == null ? null : '$directory/${_fileName(stored)}';
  }

  Future<String> _path(String stored) async {
    final directory = _directory ??= await files.downloadsDirectory();
    return '$directory/${_fileName(stored)}';
  }

  static String _fileName(String path) => path.split('/').last;

  Future<void> initialize() async {
    _directory ??= await files.downloadsDirectory();
    final known = <String>{};
    for (var job in await database.downloadJobs()) {
      if (job.filePath.contains('/') || job.partialPath.contains('/')) {
        await database.updateDownloadJob(
          job.episodeId,
          DownloadJobRowsCompanion(
            filePath: Value(_fileName(job.filePath)),
            partialPath: Value(_fileName(job.partialPath)),
          ),
        );
        job = (await database.downloadJob(job.episodeId))!;
      }
      final episode = await database.episodeById(job.episodeId);
      if (episode == null) {
        await _deleteFiles(job);
        await database.deleteDownloadJob(job.episodeId);
        continue;
      }
      if (job.downloadState == DownloadState.dismissed) continue;
      known
        ..add(job.filePath)
        ..add(job.partialPath);
      if (job.downloadState == DownloadState.completed) {
        final path = await _path(job.filePath);
        final exists = await files.exists(path);
        final length = exists ? await files.length(path) : 0;
        final valid =
            exists &&
            length > 0 &&
            (job.totalBytes == null || length == job.totalBytes);
        if (!valid) {
          await _deleteFiles(job);
          await database.updateDownloadJob(
            job.episodeId,
            DownloadJobRowsCompanion(
              state: Value(DownloadState.failed.name),
              bytesDownloaded: const Value(0),
              error: Value(appStrings.downloadFileMissing),
              updatedAt: Value(DateTime.now().toUtc()),
            ),
          );
          await _setDownloaded(episode, false);
        } else if (!episode.downloaded) {
          await _setDownloaded(episode, true);
        }
        continue;
      }

      final partialPath = await _path(job.partialPath);
      final partialExists = await files.exists(partialPath);
      final partialLength = partialExists ? await files.length(partialPath) : 0;
      final interrupted =
          job.downloadState == DownloadState.downloading ||
          job.downloadState == DownloadState.queued;
      await database.updateDownloadJob(
        job.episodeId,
        DownloadJobRowsCompanion(
          // Automatic downloads cut off by the app closing pick up again by
          // themselves; ones the listener started wait for them.
          state: Value(
            interrupted
                ? (job.automatic
                      ? DownloadState.queued.name
                      : DownloadState.paused.name)
                : job.state,
          ),
          bytesDownloaded: Value(partialLength),
          updatedAt: Value(DateTime.now().toUtc()),
        ),
      );
    }
    await _sweepOrphans(known);
    _episodeSubscription = database.watchAllEpisodes().listen((episodes) {
      // Episode rows change every 15 s while one plays, as its position is
      // saved. Only the fields the rules read are worth a re-evaluation,
      // which checks the network and the charger.
      final signature = Object.hashAll([
        for (final episode in episodes)
          Object.hash(
            episode.id,
            episode.podcastId,
            episode.completed,
            episode.audioUrl,
            episode.publishedAt,
            episode.positionSeconds == 0,
          ),
      ]);
      if (signature == _ruleInputs) return;
      _ruleInputs = signature;
      unawaited(evaluateRules());
    });
    // Queued episodes download when the setting is on. The first event is
    // the queue as it stands, which the evaluation below already covers.
    _queueSubscription = database
        .watchQueueEpisodeIds()
        .skip(1)
        .listen((_) => unawaited(evaluateRules()));
    await evaluateRules();
    await refreshStorageSnapshot();
  }

  /// Deletes files in the downloads directory that no job owns: left by a
  /// crash, an unsubscribe, a disconnect or an older version.
  Future<void> _sweepOrphans(Set<String> known) async {
    try {
      final directory = _directory ??= await files.downloadsDirectory();
      for (final name in await files.list(directory)) {
        if (!known.contains(name)) await files.delete('$directory/$name');
      }
    } catch (_) {
      // Best effort; the next launch tries again.
    }
  }

  Future<bool> requiresCellularConfirmation() async {
    final connections = await network.current();
    return connections.contains(ConnectivityResult.mobile) &&
        !connections.contains(ConnectivityResult.wifi) &&
        !connections.contains(ConnectivityResult.ethernet);
  }

  Future<void> start(
    EpisodeRecord episode, {
    bool allowCellular = false,
    bool automatic = false,
    int? storageFloorBytes,
  }) async {
    if (_disposed ||
        _active.containsKey(episode.id) ||
        !_starting.add(episode.id)) {
      return;
    }
    try {
      await _start(
        episode,
        allowCellular: allowCellular,
        automatic: automatic,
        storageFloorBytes: storageFloorBytes,
      );
    } finally {
      _starting.remove(episode.id);
    }
  }

  Future<void> _start(
    EpisodeRecord episode, {
    required bool allowCellular,
    required bool automatic,
    int? storageFloorBytes,
  }) async {
    if (!automatic && !allowCellular && await requiresCellularConfirmation()) {
      throw CellularDownloadConfirmationRequired();
    }
    if (episode.audioUrl.trim().isEmpty) {
      throw DownloadException(appStrings.downloadNoMediaUrl);
    }
    final effectiveFloor = storageFloorBytes ?? storageReserveBytes;
    final available = await storage.availableBytes();
    if (available != null && available < effectiveFloor) {
      await refreshStorageSnapshot(availableBytes: available);
      if (!automatic) {
        throw LowStorageException();
      }
    }
    final current = await database.downloadJob(episode.id);
    if (current?.downloadState == DownloadState.completed) return;

    if (current == null) {
      final extension = _fileExtension(episode.audioUrl);
      final filePath = 'episode-${episode.id}$extension';
      await database.upsertDownloadJob(
        DownloadJobRowsCompanion.insert(
          episodeId: Value(episode.id),
          sourceUrl: episode.audioUrl,
          filePath: filePath,
          partialPath: '$filePath.part',
          state: DownloadState.queued.name,
          automatic: Value(automatic),
          createdAt: DateTime.now().toUtc(),
          updatedAt: DateTime.now().toUtc(),
        ),
      );
    } else {
      await database.updateDownloadJob(
        episode.id,
        DownloadJobRowsCompanion(
          state: Value(DownloadState.queued.name),
          error: const Value(null),
          // Starting a removed download again by hand makes it the
          // listener's own: automatic rules no longer prune it.
          automatic: Value(
            current.downloadState == DownloadState.dismissed
                ? automatic
                : automatic || current.automatic,
          ),
          attempts: current.downloadState == DownloadState.dismissed
              ? const Value(0)
              : const Value.absent(),
          nextAttemptAt: const Value(null),
          updatedAt: Value(DateTime.now().toUtc()),
        ),
      );
    }
    await database.setDownloaded(episode.id, false);

    final active = _ActiveDownload(
      _clientFactory(),
      effectiveFloor,
      automatic: automatic,
    );
    _active[episode.id] = active;
    await diagnostics.breadcrumb(
      DiagnosticArea.download,
      'queued',
      data: {
        'outcome': 'queued',
        'automatic': automatic,
        'resumed': current != null,
      },
    );
    notifyListeners();
    unawaited(_run(episode.id, active));
  }

  Future<void> pause(int episodeId) async {
    final active = _active[episodeId];
    if (active == null) return;
    active.command = _DownloadCommand.pause;
    active.client.close();
    await database.updateDownloadJob(
      episodeId,
      DownloadJobRowsCompanion(
        state: Value(DownloadState.paused.name),
        updatedAt: Value(DateTime.now().toUtc()),
      ),
    );
  }

  Future<void> resume(int episodeId) async {
    final episode = await database.episodeById(episodeId);
    if (episode == null) return;
    await start(episode);
  }

  Future<void> retry(int episodeId) => resume(episodeId);

  /// Stops and removes a download the listener no longer wants. Automatic
  /// downloads will not fetch the episode again.
  Future<void> cancel(int episodeId) => _remove(episodeId, dismiss: true);

  /// Removes a download the listener no longer wants. Automatic downloads
  /// will not fetch the episode again.
  Future<void> delete(int episodeId) => _remove(episodeId, dismiss: true);

  Future<void> _remove(int episodeId, {bool dismiss = false}) async {
    final active = _active[episodeId];
    if (active != null) {
      active.command = _DownloadCommand.cancel;
      active.client.close();
    }
    final job = await database.downloadJob(episodeId);
    if (job != null) await _deleteFiles(job);
    if (dismiss && job != null) {
      await database.updateDownloadJob(
        episodeId,
        DownloadJobRowsCompanion(
          state: Value(DownloadState.dismissed.name),
          bytesDownloaded: const Value(0),
          error: const Value(null),
          nextAttemptAt: const Value(null),
          updatedAt: Value(DateTime.now().toUtc()),
        ),
      );
    } else {
      await database.deleteDownloadJob(episodeId);
    }
    final episode = await database.episodeById(episodeId);
    if (episode != null) await _setDownloaded(episode, false);
    await refreshStorageSnapshot();
    notifyListeners();
  }

  Future<DownloadStorageSnapshot> refreshStorageSnapshot({
    int? availableBytes,
  }) async {
    final global =
        (await database.downloadPreferences())?.settings ??
        const DownloadRuleSettings();
    final overrides = await database.podcastDownloadOverrides();
    var floorBytes = global.storageFloorBytes;
    for (final override in overrides.values) {
      if (override.storageFloorBytes > floorBytes) {
        floorBytes = override.storageFloorBytes;
      }
    }
    if (storageReserveBytes > floorBytes) floorBytes = storageReserveBytes;

    final episodes = {
      for (final episode in await database.allEpisodes()) episode.id: episode,
    };
    final items = <DownloadStorageItem>[];
    for (final job in await database.downloadJobs()) {
      if (job.downloadState != DownloadState.completed) continue;
      final episode = episodes[job.episodeId];
      if (episode != null) {
        items.add(DownloadStorageItem(episode: episode, job: job));
      }
    }
    items.sort(
      (left, right) => right.downloadedAt.compareTo(left.downloadedAt),
    );

    final usage = <int, List<DownloadStorageItem>>{};
    for (final item in items) {
      usage.putIfAbsent(item.episode.podcastId, () => []).add(item);
    }
    final podcasts =
        usage.entries
            .map(
              (entry) => PodcastStorageUsage(
                podcastId: entry.key,
                title: entry.value.first.episode.podcastTitle,
                episodeCount: entry.value.length,
                sizeBytes: entry.value.fold(
                  0,
                  (sum, item) => sum + item.sizeBytes,
                ),
              ),
            )
            .toList()
          ..sort((left, right) => right.sizeBytes.compareTo(left.sizeBytes));
    final snapshot = DownloadStorageSnapshot(
      items: List.unmodifiable(items),
      podcasts: List.unmodifiable(podcasts),
      totalBytes: items.fold(0, (sum, item) => sum + item.sizeBytes),
      availableBytes: availableBytes ?? await storage.availableBytes(),
      storageFloorBytes: floorBytes,
    );
    _storageSnapshot = snapshot;
    if (!_disposed) notifyListeners();
    return snapshot;
  }

  Future<DownloadCleanupResult> cleanupDownloads(
    DownloadCleanupFilter filter,
  ) async {
    final snapshot = await refreshStorageSnapshot();
    var deletedCount = 0;
    var reclaimedBytes = 0;
    var skippedUnsafeCount = 0;
    for (final item in snapshot.items.where(filter.matches)) {
      final current = await database.downloadJob(item.episode.id);
      if (current?.downloadState != DownloadState.completed ||
          isActive(item.episode.id)) {
        skippedUnsafeCount++;
        continue;
      }
      await _remove(item.episode.id, dismiss: true);
      deletedCount++;
      reclaimedBytes += item.sizeBytes;
    }
    await refreshStorageSnapshot();
    return DownloadCleanupResult(
      deletedCount: deletedCount,
      reclaimedBytes: reclaimedBytes,
      skippedUnsafeCount: skippedUnsafeCount,
    );
  }

  Future<void> _acquireTransferSlot() async {
    if (_transfers < maxConcurrentTransfers) {
      _transfers++;
      return;
    }
    final turn = Completer<void>();
    _waitingForSlot.add(turn);
    await turn.future;
  }

  void _releaseTransferSlot() {
    if (_waitingForSlot.isNotEmpty) {
      _waitingForSlot.removeFirst().complete();
    } else {
      _transfers--;
    }
  }

  Future<void> _run(int episodeId, _ActiveDownload active) async {
    await _acquireTransferSlot();
    try {
      await _transfer(episodeId, active);
    } finally {
      _releaseTransferSlot();
    }
  }

  Future<void> _transfer(int episodeId, _ActiveDownload active) async {
    DownloadByteSink? sink;
    int? responseStatus;
    try {
      var job = await database.downloadJob(episodeId);
      if (job == null || active.command != _DownloadCommand.none) return;
      await database.updateDownloadJob(
        episodeId,
        DownloadJobRowsCompanion(
          state: Value(DownloadState.downloading.name),
          error: const Value(null),
          updatedAt: Value(DateTime.now().toUtc()),
        ),
      );

      var partialPath = await _path(job.partialPath);
      var offset = await files.exists(partialPath)
          ? await files.length(partialPath)
          : 0;
      var response = await _send(job, offset, active.client);
      responseStatus = response.statusCode;

      if (response.statusCode == 401 || response.statusCode == 403) {
        await response.stream.drain<void>();
        final episode = await database.episodeById(episodeId);
        final refreshedUrl = episode?.audioUrl.trim() ?? '';
        if (refreshedUrl.isNotEmpty && refreshedUrl != job.sourceUrl) {
          await database.updateDownloadJob(
            episodeId,
            DownloadJobRowsCompanion(
              sourceUrl: Value(refreshedUrl),
              updatedAt: Value(DateTime.now().toUtc()),
            ),
          );
          job = (await database.downloadJob(episodeId))!;
          response = await _send(job, offset, active.client);
          responseStatus = response.statusCode;
        }
      }

      if (response.statusCode == 416) {
        final serverLength = _unsatisfiedLength(
          response.headers['content-range'],
        );
        await response.stream.drain<void>();
        if (offset > 0 && serverLength == offset) {
          await _complete(job, offset);
          return;
        }
        await files.delete(partialPath);
        offset = 0;
        response = await _send(job, 0, active.client);
        responseStatus = response.statusCode;
      }

      if (response.statusCode < 200 || response.statusCode >= 300) {
        await response.stream.drain<void>();
        final message = response.statusCode == 401 || response.statusCode == 403
            ? appStrings.downloadUrlExpired
            : appStrings.downloadHttpError(response.statusCode);
        throw DownloadException(message);
      }

      var append = offset > 0 && response.statusCode == 206;
      if (append && _rangeStart(response.headers['content-range']) != offset) {
        await response.stream.drain<void>();
        await files.delete(partialPath);
        offset = 0;
        response = await _send(job, 0, active.client);
        responseStatus = response.statusCode;
        append = false;
      } else if (offset > 0 && response.statusCode == 200) {
        await files.delete(partialPath);
        offset = 0;
        append = false;
      }

      // A URL without an extension: name the file after the media type, so
      // the platform players recognise it.
      if (offset == 0 && job.filePath.endsWith('.media')) {
        final extension = _extensionForType(response.headers['content-type']);
        if (extension != null) {
          final filePath = 'episode-$episodeId$extension';
          await database.updateDownloadJob(
            episodeId,
            DownloadJobRowsCompanion(
              filePath: Value(filePath),
              partialPath: Value('$filePath.part'),
            ),
          );
          job = (await database.downloadJob(episodeId))!;
          partialPath = await _path(job.partialPath);
        }
      }

      final contentLength = response.contentLength;
      final rangeTotal = _rangeTotal(response.headers['content-range']);
      final totalBytes = response.statusCode == 206
          ? rangeTotal ??
                (contentLength == null ? null : offset + contentLength)
          : contentLength;
      await _ensureStorage(
        totalBytes == null ? null : totalBytes - offset,
        active.storageFloorBytes,
      );
      await database.updateDownloadJob(
        episodeId,
        DownloadJobRowsCompanion(
          bytesDownloaded: Value(offset),
          totalBytes: Value(totalBytes),
          etag: Value(response.headers['etag'] ?? job.etag),
          lastModified: Value(
            response.headers['last-modified'] ?? job.lastModified,
          ),
          updatedAt: Value(DateTime.now().toUtc()),
        ),
      );

      sink = await files.open(partialPath, append: append);
      var downloaded = offset;
      var lastPersisted = offset;
      var lastPersistedAt = DateTime.now();
      var lastNetworkCheck = DateTime.now();
      await for (final chunk in response.stream) {
        if (active.command != _DownloadCommand.none) break;
        if (active.automatic &&
            DateTime.now().difference(lastNetworkCheck) >=
                networkCheckInterval) {
          lastNetworkCheck = DateTime.now();
          if (!await _automaticAllowedNow(episodeId)) {
            // Wi-Fi went away under a Wi-Fi-only rule: stop, and let the
            // rules start it again on an allowed network.
            active.command = _DownloadCommand.defer;
            break;
          }
        }
        final bytes = chunk is Uint8List ? chunk : Uint8List.fromList(chunk);
        sink.add(bytes);
        downloaded += bytes.length;
        final now = DateTime.now();
        // Progress is for the screen; a resume reads the file's length. On
        // fast Wi-Fi a write per 256 KB was dozens a second, each one
        // re-running every query that watches downloads.
        if (downloaded != lastPersisted &&
            now.difference(lastPersistedAt) >= const Duration(seconds: 1)) {
          await database.updateDownloadJob(
            episodeId,
            DownloadJobRowsCompanion(
              bytesDownloaded: Value(downloaded),
              updatedAt: Value(now.toUtc()),
            ),
          );
          lastPersisted = downloaded;
          lastPersistedAt = now;
        }
      }
      await sink.flush();
      await sink.close();
      sink = null;

      if (active.command == _DownloadCommand.defer) {
        await database.updateDownloadJob(
          episodeId,
          DownloadJobRowsCompanion(
            state: Value(DownloadState.queued.name),
            bytesDownloaded: Value(downloaded),
            updatedAt: Value(DateTime.now().toUtc()),
          ),
        );
        return;
      }
      if (active.command == _DownloadCommand.pause ||
          active.command == _DownloadCommand.cancel) {
        await diagnostics.breadcrumb(
          DiagnosticArea.download,
          active.command == _DownloadCommand.pause ? 'paused' : 'cancelled',
          data: {
            'outcome': active.command == _DownloadCommand.pause
                ? 'paused'
                : 'cancelled',
          },
        );
        return;
      }
      if (totalBytes != null && downloaded != totalBytes) {
        throw DownloadException(appStrings.downloadServerEnded);
      }
      await _complete(job, downloaded, totalBytes: totalBytes);
    } catch (error, stackTrace) {
      if (active.command == _DownloadCommand.none &&
          await database.downloadJob(episodeId) != null) {
        final message = _storageError(error)
            ? LowStorageException().message
            : error is DownloadException
            ? error.message
            : appStrings.downloadFailedRetry;
        final partial = await database.downloadJob(episodeId);
        final partialPath = partial == null
            ? null
            : await _path(partial.partialPath);
        final length = partialPath != null && await files.exists(partialPath)
            ? await files.length(partialPath)
            : 0;
        final automatic = partial?.automatic == true;
        final attempts = automatic
            ? (partial?.attempts ?? 0) + 1
            : (partial?.attempts ?? 0);
        final givingUp = automatic && attempts >= maxAutomaticAttempts;
        final nextAttemptAt = automatic && !givingUp
            ? _now().toUtc().add(_retryDelay(attempts))
            : null;
        await database.updateDownloadJob(
          episodeId,
          DownloadJobRowsCompanion(
            state: Value(DownloadState.failed.name),
            bytesDownloaded: Value(length),
            error: Value(message),
            attempts: Value(attempts),
            nextAttemptAt: Value(nextAttemptAt),
            updatedAt: Value(DateTime.now().toUtc()),
          ),
        );
        // Automatic retries of the same failure are reported once, and again
        // when they give up.
        if (!automatic || attempts == 1 || givingUp) {
          await diagnostics.failure(
            DiagnosticArea.download,
            'transfer',
            error,
            stackTrace,
            data: {
              'automatic': automatic,
              'attempts': attempts,
              'retry_scheduled': nextAttemptAt != null,
              'http_status_family': httpStatusFamily(responseStatus),
              'bytes_bucket': downloadBytesBucket(length),
              'gave_up': givingUp,
            },
          );
        }
        if (nextAttemptAt != null) _schedulePolicyAt(nextAttemptAt);
      }
    } finally {
      try {
        await sink?.close();
      } catch (_) {}
      active.client.close();
      if (identical(_active[episodeId], active)) _active.remove(episodeId);
      if (!_disposed) notifyListeners();
    }
  }

  Future<http.StreamedResponse> _send(
    DownloadJobRecord job,
    int offset,
    http.Client client,
  ) {
    final uri = Uri.tryParse(job.sourceUrl);
    if (uri == null || (uri.scheme != 'http' && uri.scheme != 'https')) {
      throw DownloadException(appStrings.downloadInvalidUrl);
    }
    final request = http.Request('GET', uri)
      ..followRedirects = true
      ..maxRedirects = 8;
    if (offset > 0) {
      request.headers['Range'] = 'bytes=$offset-';
      final validator = job.etag ?? job.lastModified;
      if (validator != null && validator.isNotEmpty) {
        request.headers['If-Range'] = validator;
      }
    }
    return client.send(request);
  }

  Future<void> _complete(
    DownloadJobRecord job,
    int bytes, {
    int? totalBytes,
  }) async {
    final partialPath = await _path(job.partialPath);
    if (!await files.exists(partialPath) || bytes <= 0) {
      throw DownloadException(appStrings.downloadEmpty);
    }
    final actualLength = await files.length(partialPath);
    final expected = totalBytes ?? job.totalBytes;
    if (actualLength != bytes ||
        (expected != null && actualLength != expected)) {
      throw DownloadException(appStrings.downloadIncomplete);
    }
    await files.move(partialPath, await _path(job.filePath));
    await database.updateDownloadJob(
      job.episodeId,
      DownloadJobRowsCompanion(
        state: Value(DownloadState.completed.name),
        // A new file: any silence map was for the one it replaced.
        silenceMap: const Value(null),
        bytesDownloaded: Value(actualLength),
        totalBytes: Value(expected ?? actualLength),
        error: const Value(null),
        attempts: const Value(0),
        nextAttemptAt: const Value(null),
        updatedAt: Value(DateTime.now().toUtc()),
      ),
    );
    final episode = await database.episodeById(job.episodeId);
    if (episode != null) await _setDownloaded(episode, true);
    await refreshStorageSnapshot();
    await diagnostics.breadcrumb(
      DiagnosticArea.download,
      'completed',
      data: {
        'outcome': 'succeeded',
        'automatic': job.automatic,
        'bytes_bucket': downloadBytesBucket(actualLength),
      },
    );
  }

  Future<void> _setDownloaded(EpisodeRecord episode, bool value) async {
    await database.setDownloaded(episode.id, value);
    final callback = onDownloadedChanged;
    if (callback != null) unawaited(callback(episode, value));
  }

  Future<void> _ensureStorage(int? remainingBytes, int floorBytes) async {
    final available = await storage.availableBytes();
    if (available == null) return;
    final required = floorBytes + (remainingBytes ?? 0);
    if (available < required) throw LowStorageException();
  }

  Future<void> evaluateRules() async {
    if (_disposed) return;
    _evaluationRequested = true;
    final current = _evaluationInFlight;
    if (current != null) return current;
    final operation = _drainRuleEvaluations();
    _evaluationInFlight = operation;
    try {
      await operation;
    } finally {
      if (identical(_evaluationInFlight, operation)) {
        _evaluationInFlight = null;
      }
    }
  }

  Future<void> _drainRuleEvaluations() async {
    do {
      _evaluationRequested = false;
      await _evaluateRules();
    } while (_evaluationRequested && !_disposed);
  }

  Future<void> _evaluateRules() async {
    _policyTimer?.cancel();
    _policyTimer = null;
    _policyDeadline = null;
    final global =
        (await database.downloadPreferences())?.settings ??
        const DownloadRuleSettings();
    final overrides = await database.podcastDownloadOverrides();
    final episodes = await database.allEpisodes();
    final jobs = {
      for (final job in await database.downloadJobs()) job.episodeId: job,
    };
    final now = _now().toUtc();

    await _applyRetention(episodes, jobs, global, overrides, now);

    final connections = await network.current();
    final hasNetwork = connections.any(
      (result) => result != ConnectivityResult.none,
    );
    if (!hasNetwork) return;
    final hasUnmetered =
        connections.contains(ConnectivityResult.wifi) ||
        connections.contains(ConnectivityResult.ethernet);
    bool? isCharging;
    Future<bool> allowedNow(DownloadRuleSettings settings) async {
      if (settings.wifiOnly && !hasUnmetered) return false;
      if (!settings.chargingOnly) return true;
      isCharging ??= await charging.isCharging();
      return isCharging == true;
    }

    final queued = global.downloadQueued
        ? await database.queueEpisodeIds()
        : const <int>[];
    final queuedIds = queued.toSet();
    final podcastIds =
        episodes.map((episode) => episode.podcastId).toSet().toList()..sort();
    for (final podcastId in podcastIds) {
      final settings = overrides[podcastId]?.settings ?? global;
      if (!settings.automatic || !await allowedNow(settings)) continue;
      final candidates =
          episodes
              .where(
                (episode) =>
                    episode.podcastId == podcastId &&
                    !episode.completed &&
                    episode.audioUrl.trim().isNotEmpty,
              )
              .toList()
            ..sort((left, right) {
              final published = right.publishedAt.compareTo(left.publishedAt);
              return published != 0 ? published : right.id.compareTo(left.id);
            });
      final selected = candidates.take(settings.episodeLimit).toList();
      for (final episode in candidates.skip(settings.episodeLimit)) {
        final job = jobs[episode.id];
        // Never prune an episode the listener has started, or one kept
        // because it is queued.
        if (job?.automatic == true &&
            job?.downloadState != DownloadState.dismissed &&
            episode.positionSeconds == 0 &&
            !queuedIds.contains(episode.id) &&
            !_active.containsKey(episode.id)) {
          await _remove(episode.id);
        }
      }
      for (final episode in selected) {
        await _startByRule(episode, jobs[episode.id], settings, now);
      }
    }

    // Up Next, in its order, under each show's limits.
    final episodeById = {for (final episode in episodes) episode.id: episode};
    for (final id in queued) {
      final episode = episodeById[id];
      if (episode == null ||
          episode.completed ||
          episode.audioUrl.trim().isEmpty) {
        continue;
      }
      final settings = overrides[episode.podcastId]?.settings ?? global;
      if (!await allowedNow(settings)) continue;
      await _startByRule(episode, jobs[id], settings, now);
    }
  }

  /// Starts [episode] as an automatic download unless [job] says to leave
  /// it: done, removed or paused by the listener, or waiting for a retry.
  Future<void> _startByRule(
    EpisodeRecord episode,
    DownloadJobRecord? job,
    DownloadRuleSettings settings,
    DateTime now,
  ) async {
    if (_active.containsKey(episode.id)) return;
    switch (job?.downloadState) {
      // Done, removed by the listener, or paused by the listener.
      case DownloadState.completed ||
          DownloadState.dismissed ||
          DownloadState.paused:
        return;
      case DownloadState.failed:
        final retryAt = job!.nextAttemptAt;
        // A manual failure, or an automatic one that gave up, waits for
        // the listener's retry.
        if (retryAt == null) return;
        if (retryAt.isAfter(now)) {
          _schedulePolicyAt(retryAt);
          return;
        }
      case null || DownloadState.queued || DownloadState.downloading:
        break;
    }
    await start(
      episode,
      allowCellular: true,
      automatic: true,
      storageFloorBytes: settings.storageFloorBytes,
    );
  }

  Future<void> _applyRetention(
    List<EpisodeRecord> episodes,
    Map<int, DownloadJobRecord> jobs,
    DownloadRuleSettings global,
    Map<int, PodcastDownloadOverrideRecord> overrides,
    DateTime now,
  ) async {
    final episodeById = {for (final episode in episodes) episode.id: episode};
    for (final job in jobs.values) {
      if (job.downloadState != DownloadState.completed) continue;
      final episode = episodeById[job.episodeId];
      if (episode == null) continue;
      if (!episode.completed) {
        if (job.playedAt != null) {
          await database.updateDownloadJob(
            job.episodeId,
            const DownloadJobRowsCompanion(playedAt: Value(null)),
          );
        }
        continue;
      }
      final settings = overrides[episode.podcastId]?.settings ?? global;
      switch (settings.retention) {
        case PlayedDownloadRetention.never:
          continue;
        case PlayedDownloadRetention.immediate:
          await _remove(episode.id);
        case PlayedDownloadRetention.delayed:
          final playedAt = job.playedAt?.toUtc() ?? now;
          if (job.playedAt == null) {
            await database.updateDownloadJob(
              job.episodeId,
              DownloadJobRowsCompanion(playedAt: Value(playedAt)),
            );
          }
          final deleteAt = playedAt.add(
            Duration(hours: settings.retentionDelayHours),
          );
          if (!deleteAt.isAfter(now)) {
            await _remove(episode.id);
          } else {
            _schedulePolicyAt(deleteAt);
          }
      }
    }
  }

  void _schedulePolicyAt(DateTime at) {
    if (_disposed) return;
    final delay = at.difference(_now().toUtc());
    final bounded = delay.isNegative ? Duration.zero : delay;
    final existing = _policyTimer;
    if (existing != null &&
        existing.isActive &&
        _policyDeadline != null &&
        !_policyDeadline!.isAfter(at)) {
      return;
    }
    existing?.cancel();
    _policyDeadline = at;
    _policyTimer = Timer(bounded, () {
      _policyTimer = null;
      _policyDeadline = null;
      unawaited(evaluateRules());
    });
  }

  static Duration _retryDelay(int attempts) {
    final exponent = attempts.clamp(1, 7) - 1;
    return Duration(minutes: 1 << exponent);
  }

  Future<void> _deleteFiles(DownloadJobRecord job) async {
    await files.delete(await _path(job.partialPath));
    await files.delete(await _path(job.filePath));
  }

  /// How often an automatic transfer checks that its rules still allow it.
  static const networkCheckInterval = Duration(seconds: 10);

  Future<bool> _automaticAllowedNow(int episodeId) async {
    final episode = await database.episodeById(episodeId);
    if (episode == null) return false;
    final global =
        (await database.downloadPreferences())?.settings ??
        const DownloadRuleSettings();
    final overrides = await database.podcastDownloadOverrides();
    final settings = overrides[episode.podcastId]?.settings ?? global;
    if (!settings.wifiOnly) return true;
    final connections = await network.current();
    return connections.contains(ConnectivityResult.wifi) ||
        connections.contains(ConnectivityResult.ethernet);
  }

  static String? _extensionForType(String? contentType) =>
      switch (contentType?.split(';').first.trim().toLowerCase()) {
        'audio/mpeg' || 'audio/mp3' => '.mp3',
        'audio/mp4' || 'audio/x-m4a' || 'audio/m4a' => '.m4a',
        'audio/aac' || 'audio/x-aac' => '.aac',
        'audio/ogg' || 'application/ogg' => '.ogg',
        'audio/opus' => '.opus',
        'audio/wav' || 'audio/x-wav' => '.wav',
        'audio/flac' || 'audio/x-flac' => '.flac',
        'video/mp4' => '.mp4',
        'video/quicktime' => '.mov',
        _ => null,
      };

  static int? _rangeStart(String? contentRange) {
    final match = RegExp(r'^bytes (\d+)-\d+/').firstMatch(contentRange ?? '');
    return match == null ? null : int.tryParse(match.group(1)!);
  }

  static int? _unsatisfiedLength(String? contentRange) {
    final match = RegExp(r'^bytes \*/(\d+)$').firstMatch(contentRange ?? '');
    return match == null ? null : int.tryParse(match.group(1)!);
  }

  static int? _rangeTotal(String? contentRange) {
    final match = RegExp(
      r'^bytes \d+-\d+/(\d+)$',
    ).firstMatch(contentRange ?? '');
    return match == null ? null : int.tryParse(match.group(1)!);
  }

  static String _fileExtension(String url) {
    final path = Uri.tryParse(url)?.path ?? '';
    final match = RegExp(r'\.[A-Za-z0-9]{1,5}$').firstMatch(path);
    return match?.group(0)?.toLowerCase() ?? '.media';
  }

  static bool _storageError(Object error) {
    final text = '$error'.toLowerCase();
    return text.contains('no space left') ||
        text.contains('disk full') ||
        text.contains('enospc');
  }

  @override
  void dispose() {
    _disposed = true;
    unawaited(_episodeSubscription?.cancel());
    unawaited(_queueSubscription?.cancel());
    _policyTimer?.cancel();
    _policyDeadline = null;
    for (final active in _active.values) {
      active.command = _DownloadCommand.pause;
      active.client.close();
    }
    _active.clear();
    super.dispose();
  }
}

enum _DownloadCommand { none, pause, cancel, defer }

class _ActiveDownload {
  _ActiveDownload(
    this.client,
    this.storageFloorBytes, {
    required this.automatic,
  });

  final http.Client client;
  final int storageFloorBytes;
  final bool automatic;
  _DownloadCommand command = _DownloadCommand.none;
}
