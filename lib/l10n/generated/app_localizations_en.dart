// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appName => 'Podpine';

  @override
  String get home => 'Home';

  @override
  String get inbox => 'Inbox';

  @override
  String get library => 'Library';

  @override
  String get queue => 'Queue';

  @override
  String get search => 'Search';

  @override
  String get navigationLabel => 'Primary navigation';

  @override
  String openPlayer(String title) {
    return 'Open player for $title';
  }

  @override
  String get skipBack => 'Skip back 15 seconds';

  @override
  String get skipForward => 'Skip forward 30 seconds';

  @override
  String get play => 'Play';

  @override
  String get pause => 'Pause';

  @override
  String get resume => 'Resume';

  @override
  String get retry => 'Retry';

  @override
  String get dismissPlaybackError => 'Dismiss playback error';

  @override
  String get playbackPosition => 'Playback position';

  @override
  String get speed => 'Speed';

  @override
  String get silence => 'Silence';

  @override
  String get timer => 'Timer';

  @override
  String get showNotes => 'Show notes';

  @override
  String get noShowNotes => 'No show notes were provided for this episode.';

  @override
  String get playbackSpeed => 'Playback speed';

  @override
  String get skipSilence => 'Skip silence';

  @override
  String onlyForPodcast(String podcast) {
    return 'Only for $podcast';
  }

  @override
  String get globalDefaultExplanation =>
      'Otherwise this becomes the global default.';

  @override
  String get useGlobal => 'Use global';

  @override
  String get cancel => 'Cancel';

  @override
  String get apply => 'Apply';

  @override
  String get sleepTimer => 'Sleep timer';

  @override
  String minutes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count minutes',
      one: '1 minute',
    );
    return '$_temp0';
  }

  @override
  String get endOfEpisode => 'End of episode';

  @override
  String get cancelTimer => 'Cancel timer';

  @override
  String chapters(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count chapters',
      one: '1 chapter',
    );
    return '$_temp0';
  }

  @override
  String get chaptersButton => 'Chapters';

  @override
  String get chapter => 'Chapter';

  @override
  String get theme => 'Theme';

  @override
  String get themeSystem => 'Use device setting';

  @override
  String get themeLight => 'Light';

  @override
  String get themeDark => 'Dark';

  @override
  String get themeDialogTitle => 'Choose theme';

  @override
  String get backgroundSyncStatus => 'Background sync status';

  @override
  String get leaveDemo => 'Leave demo';

  @override
  String get disconnectServer => 'Disconnect server';

  @override
  String get disconnectConfirmTitle => 'Disconnect from this server?';

  @override
  String get disconnectConfirmBody =>
      'Your library, queue and downloads are removed from this device. They stay on the server.';

  @override
  String disconnectConfirmUnsent(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count changes have not reached the server yet and will be lost.',
      one: '1 change has not reached the server yet and will be lost.',
    );
    return '$_temp0';
  }

  @override
  String get disconnect => 'Disconnect';

  @override
  String get goodListening => 'Good listening.';

  @override
  String get continueListening => 'Continue listening';

  @override
  String get allEpisodes => 'All episodes';

  @override
  String get refresh => 'Refresh';

  @override
  String get selectEpisodes => 'Select episodes';

  @override
  String get libraryUnavailable => 'Library unavailable';

  @override
  String get pullToRetry => 'Pull down to try loading it again.';

  @override
  String get libraryReady => 'Your library is ready';

  @override
  String get discoverFirstSubscription =>
      'Use Search to add your first subscription.';

  @override
  String get noMatchingEpisodes => 'No matching episodes';

  @override
  String get chooseAnotherFilter =>
      'Choose another filter or refresh your subscriptions.';

  @override
  String get filterAll => 'All';

  @override
  String get filterUnplayed => 'Unplayed';

  @override
  String get filterPlayed => 'Played';

  @override
  String get filterDownloaded => 'Downloaded';

  @override
  String get filterQueued => 'Queued';

  @override
  String get onboardingTitle => 'Your podcasts,\nwherever you listen.';

  @override
  String get onboardingBody =>
      'Connect Podpine to your Pinepods server. Your library stays available when the server doesn’t.';

  @override
  String get pinepodsServer => 'Pinepods server';

  @override
  String get serverHint => 'https://podcasts.example.com';

  @override
  String get serverRequired => 'Enter your server address.';

  @override
  String get apiKey => 'API key';

  @override
  String get apiKeyHint => 'Paste a key from Pinepods settings';

  @override
  String get apiKeyRequired => 'Enter your API key.';

  @override
  String get updateApiKey => 'Update API key';

  @override
  String get updateApiKeyBody =>
      'Paste a new key from Pinepods settings. Changes waiting on this device are sent once the server accepts it.';

  @override
  String get save => 'Save';

  @override
  String get connectSecurely => 'Connect securely';

  @override
  String get exploreDemo => 'Explore with a demo library';

  @override
  String get secureStorageExplanation =>
      'Your key is stored in this device’s secure storage.';

  @override
  String get showApiKey => 'Show API key';

  @override
  String get hideApiKey => 'Hide API key';

  @override
  String get episodeActions => 'Episode actions';

  @override
  String get markPlayed => 'Mark played';

  @override
  String get markUnplayed => 'Mark unplayed';

  @override
  String get addToQueue => 'Add to queue';

  @override
  String get removeFromQueue => 'Remove from queue';

  @override
  String get playNext => 'Play next';

  @override
  String get removeFromInboxKeepUnplayed => 'Remove from Inbox (keep unplayed)';

  @override
  String get download => 'Download';

  @override
  String get pauseDownload => 'Pause download';

  @override
  String get cancelDownload => 'Cancel download';

  @override
  String get resumeDownload => 'Resume download';

  @override
  String get retryDownload => 'Retry download';

  @override
  String get deleteDownload => 'Delete download';

  @override
  String get downloaded => 'Downloaded';

  @override
  String minutesShort(int count) {
    return '$count min';
  }

  @override
  String hoursMinutesShort(int hours, int minutes) {
    return '$hours hr $minutes min';
  }

  @override
  String hoursShort(int hours) {
    return '$hours hr';
  }

  @override
  String get exitSelection => 'Exit selection';

  @override
  String selectedCount(int selected, int total) {
    return '$selected of $total selected';
  }

  @override
  String get expandSelection => 'Expand selection';

  @override
  String get selectAll => 'Select all';

  @override
  String get selectAllAbove => 'Select all above';

  @override
  String get selectAllBelow => 'Select all below';

  @override
  String get selectedActions => 'Actions for selected items';

  @override
  String get deleteFromDevice => 'Delete from device';

  @override
  String get removeFromInbox => 'Remove from Inbox';

  @override
  String bulkActionResult(String action, int succeeded, String failure) {
    return '$action: $succeeded updated.$failure';
  }

  @override
  String bulkFailures(int count) {
    return ' $count failed.';
  }

  @override
  String get podcast => 'Podcast';

  @override
  String get episode => 'Episode';

  @override
  String get about => 'About';

  @override
  String get episodes => 'Episodes';

  @override
  String get website => 'Website';

  @override
  String get feedUrl => 'Feed URL';

  @override
  String get subscribe => 'Subscribe';

  @override
  String get subscribed => 'Subscribed';

  @override
  String get unsubscribe => 'Unsubscribe';

  @override
  String get unsubscribeQuestion => 'Unsubscribe?';

  @override
  String unsubscribeBody(String podcast) {
    return 'Remove $podcast and its locally cached episodes from your library?';
  }

  @override
  String get podcastDownloadSettings => 'Podcast download settings';

  @override
  String get refreshDetails => 'Refresh details';

  @override
  String get noEpisodesAvailable => 'No episodes available';

  @override
  String get feedUpdating =>
      'This feed may still be updating. Pull down to try again.';

  @override
  String totalCount(int count) {
    return '$count total';
  }

  @override
  String episodeCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count episodes',
      one: '1 episode',
    );
    return '$_temp0';
  }

  @override
  String get explicit => 'Explicit';

  @override
  String get untitledPodcast => 'Untitled podcast';

  @override
  String get untitledEpisode => 'Untitled episode';

  @override
  String get publicationUnavailable => 'Publication date unavailable';

  @override
  String get played => 'Played';

  @override
  String get inProgress => 'In progress';

  @override
  String get queued => 'Queued';

  @override
  String get podcastOffline => 'Podcast details are unavailable while offline.';

  @override
  String get savedOffline => 'Offline — showing saved details.';

  @override
  String openLink(String url) {
    return 'Open $url';
  }

  @override
  String get linkLaunchFailed => 'Couldn’t open this link.';

  @override
  String get findSomething => 'Find something worth hearing';

  @override
  String get discover => 'Discover';

  @override
  String get searchBody =>
      'Search through the discovery provider configured on your Pinepods server.';

  @override
  String get offlineSavedSearch => 'Offline — showing saved search results.';

  @override
  String get searchPodcasts => 'Search podcasts';

  @override
  String get searchProvider => 'Pinepods search provider';

  @override
  String get podcastIndex => 'Podcast Index';

  @override
  String get itunes => 'iTunes';

  @override
  String get noPodcastsFound => 'No podcasts found';

  @override
  String get tryDifferentSearch =>
      'Try another title, author, or search provider.';

  @override
  String get upNext => 'Up next';

  @override
  String get queueFollowsDevices => 'This queue follows you across devices.';

  @override
  String get nothingQueued => 'Nothing queued';

  @override
  String get queueEmptyBody => 'Open an episode menu and choose Add to queue.';

  @override
  String get playQueue => 'Play queue';

  @override
  String get clearQueue => 'Clear queue';

  @override
  String get clearQueueQuestion => 'Clear queue?';

  @override
  String get clearQueueBody =>
      'This removes every queued episode on all connected devices. Anything already playing will keep playing.';

  @override
  String get queueUnavailable => 'Couldn’t open the queue';

  @override
  String get queueUnavailableBody => 'Try again in a moment.';

  @override
  String get subscriptionsSaved => 'Your subscriptions, saved on this device.';

  @override
  String get selectPodcasts => 'Select podcasts';

  @override
  String get automaticDownloadSettings => 'Automatic download settings';

  @override
  String get lowStorage => 'Device storage is low';

  @override
  String get lowStorageBody =>
      'Clean up downloads before saving more episodes.';

  @override
  String get noSubscriptions => 'No subscriptions yet';

  @override
  String get noSubscriptionsBody =>
      'Use Search to find and subscribe to a podcast.';

  @override
  String get libraryUnavailableBody => 'Try again in a moment.';

  @override
  String unsubscribeSelectedQuestion(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count podcasts',
      one: '1 podcast',
    );
    return 'Unsubscribe from $_temp0?';
  }

  @override
  String get unsubscribeSelectedBody =>
      'Their locally cached episodes will be removed from the library.';

  @override
  String unsubscribedResult(int count, String failure) {
    return 'Unsubscribed from $count.$failure';
  }

  @override
  String get keyboardNavigationHint =>
      'Use Alt plus 1 through 4 to switch sections, and Alt plus 5 to find podcasts.';

  @override
  String get settings => 'Settings';

  @override
  String get find => 'Find';

  @override
  String get findPodcasts => 'Find podcasts';

  @override
  String get nowPlaying => 'Now playing';

  @override
  String get server => 'Server';

  @override
  String get demoServer => 'Demo library';

  @override
  String get appearance => 'Appearance';

  @override
  String get developer => 'Developer';

  @override
  String get downloadsSection => 'Downloads';

  @override
  String get playlists => 'Playlists';

  @override
  String playlistCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count playlists',
      one: '1 playlist',
    );
    return '$_temp0';
  }

  @override
  String get noPlaylists => 'No playlists yet';

  @override
  String get noPlaylistsBody =>
      'Create smart playlists in Pinepods on the web. They appear here after a refresh.';

  @override
  String get playlistsUnsupported => 'Playlists need a Pinepods server';

  @override
  String get playlistsUnsupportedBody =>
      'Connect to Pinepods to see your smart playlists here.';

  @override
  String get playlistsUnavailable => 'Couldn’t load playlists';

  @override
  String get playlistEmpty => 'Nothing in this playlist';

  @override
  String get playlistEmptyBody =>
      'Its rules match no episodes right now. New episodes are added as they arrive.';

  @override
  String get queueAll => 'Queue all';

  @override
  String queuedCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Added $count episodes to the queue',
      one: 'Added 1 episode to the queue',
    );
    return '$_temp0';
  }

  @override
  String get systemPlaylist => 'Built in';

  @override
  String get downloadStorage => 'Storage';

  @override
  String get account => 'Account';

  @override
  String sectionNewCount(int count) {
    return '$count new';
  }

  @override
  String showCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count shows',
      one: '1 show',
    );
    return '$_temp0';
  }

  @override
  String get podcastDownloads => 'Podcast downloads';

  @override
  String get automaticDownloads => 'Automatic downloads';

  @override
  String get thisPodcast => 'This podcast';

  @override
  String get useCustomRules => 'Use custom rules';

  @override
  String get useCustomRulesBody =>
      'Turn this off to inherit the global download rules.';

  @override
  String get downloadNewAutomatically => 'Download new episodes automatically';

  @override
  String get downloadNewAutomaticallyBody =>
      'Keeps the newest unplayed episodes available offline.';

  @override
  String get downloadQueuedEpisodes => 'Download queued episodes';

  @override
  String get downloadQueuedEpisodesBody =>
      'Downloads every episode you add to Up Next, following each show\'s Wi-Fi, charging and storage rules.';

  @override
  String get episodeLimit => 'Episode limit';

  @override
  String get wifiOnly => 'Wi-Fi only';

  @override
  String get wifiOnlyBody => 'Automatic downloads wait for Wi-Fi or Ethernet.';

  @override
  String get onlyWhileCharging => 'Only while charging';

  @override
  String get keepFreeStorage => 'Keep free storage';

  @override
  String sizeGigabytes(int count) {
    return '$count GB';
  }

  @override
  String sizeMegabytes(int count) {
    return '$count MB';
  }

  @override
  String get deletePlayedDownloads => 'Delete played downloads';

  @override
  String get retentionNever => 'Never';

  @override
  String get retentionImmediately => 'Immediately';

  @override
  String get retentionDelayed => 'After a delay';

  @override
  String get deletionDelay => 'Deletion delay';

  @override
  String delayHours(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count hours',
      one: '1 hour',
    );
    return '$_temp0';
  }

  @override
  String delayDays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count days',
      one: '1 day',
    );
    return '$_temp0';
  }

  @override
  String get delayOneWeek => '1 week';

  @override
  String get manageDownloadStorage => 'Manage download storage';

  @override
  String get calculatingStorage => 'Calculating storage use…';

  @override
  String storageAcrossEpisodes(String size, int count) {
    return '$size across $count downloaded episodes';
  }

  @override
  String get delete => 'Delete';

  @override
  String deleteDownloadsQuestion(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Delete $count downloads?',
      one: 'Delete 1 download?',
    );
    return '$_temp0';
  }

  @override
  String deleteDownloadsBody(String size) {
    return 'This will free about $size. Active and partial downloads are always protected.';
  }

  @override
  String cleanupProtected(int count) {
    return ' $count active or partial downloads were protected.';
  }

  @override
  String cleanupResult(int count, String size, String protected) {
    return 'Deleted $count and freed $size.$protected';
  }

  @override
  String deletedEpisode(String title) {
    return 'Deleted “$title”.';
  }

  @override
  String get refreshStorage => 'Refresh storage';

  @override
  String get byPodcast => 'By podcast';

  @override
  String get noDownloadsUsingStorage =>
      'No downloaded episodes are using storage.';

  @override
  String get bulkCleanup => 'Bulk cleanup';

  @override
  String get allPodcasts => 'All podcasts';

  @override
  String get playedState => 'Played state';

  @override
  String get downloadAge => 'Download age';

  @override
  String get anyAge => 'Any age';

  @override
  String olderThanDays(int count) {
    return 'Older than $count days';
  }

  @override
  String get olderThanOneYear => 'Older than 1 year';

  @override
  String deleteMatchingDownloads(int count) {
    return 'Delete $count matching downloads';
  }

  @override
  String get downloadedEpisodes => 'Downloaded episodes';

  @override
  String get downloadedEpisodesEmpty => 'Downloaded episodes will appear here.';

  @override
  String downloadedEpisodeCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count downloaded episodes',
      one: '1 downloaded episode',
    );
    return '$_temp0';
  }

  @override
  String freeOnDevice(String size) {
    return '$size free on device';
  }

  @override
  String get lowStorageReserveBody =>
      'Free space is below your download reserve. Clean up media before starting another download.';

  @override
  String get playedOrUnplayed => 'Played or unplayed';

  @override
  String get playedOnly => 'Played only';

  @override
  String get unplayedOnly => 'Unplayed only';

  @override
  String get downloadStorageTitle => 'Download storage';

  @override
  String get inboxSettings => 'Inbox settings';

  @override
  String get sortInbox => 'Sort Inbox';

  @override
  String get inboxUnavailable => 'Couldn’t open the Inbox';

  @override
  String get pullToTryAgain => 'Pull down to try again.';

  @override
  String get inboxZero => 'Inbox zero';

  @override
  String get inboxZeroBody =>
      'New episodes will appear after your next refresh.';

  @override
  String get inboxNoMatchBody =>
      'Try another filter or refresh your subscriptions.';

  @override
  String get podcastSwipeSettings => 'Podcast swipe settings';

  @override
  String get removedFromInboxMarkedPlayed =>
      'Removed from Inbox and marked played';

  @override
  String get undo => 'Undo';

  @override
  String get swipeLeft => 'Swipe left';

  @override
  String get swipeRight => 'Swipe right';

  @override
  String get markRemovedAsPlayed => 'Mark removed episodes as played';

  @override
  String get markRemovedAsPlayedBody =>
      'App-wide behavior whenever Remove from Inbox is used.';

  @override
  String podcastSwipes(String podcast) {
    return '$podcast swipes';
  }

  @override
  String get useGlobalDefault => 'Use global default';

  @override
  String get sortNewestDiscovered => 'Newest discovered';

  @override
  String get sortOldestDiscovered => 'Oldest discovered';

  @override
  String get swipeRemove => 'Remove';

  @override
  String get swipeTogglePlayed => 'Played / unplayed';

  @override
  String get removedFromQueue => 'Removed from queue';

  @override
  String get addedToQueue => 'Added to queue';

  @override
  String get removedFromInbox => 'Removed from Inbox';

  @override
  String get markedUnplayed => 'Marked unplayed';

  @override
  String get markedPlayed => 'Marked played';

  @override
  String get downloadDeleted => 'Download deleted';

  @override
  String get downloadRequested => 'Download requested';

  @override
  String get movedToPlayNext => 'Moved to play next';

  @override
  String get artworkSmall => 'Small';

  @override
  String get artworkMedium => 'Medium';

  @override
  String get artworkLarge => 'Large';

  @override
  String get sortTitle => 'A–Z';

  @override
  String get sortLatestEpisode => 'Latest episode';

  @override
  String get sortMostUnplayed => 'Most unplayed';

  @override
  String get sortLatestUnplayed => 'Latest unplayed';

  @override
  String get sortLibrary => 'Sort library';

  @override
  String get customizeLibrary => 'Customize library';

  @override
  String get unfiled => 'Unfiled';

  @override
  String movePodcast(String podcast) {
    return 'Move $podcast';
  }

  @override
  String get createFoldersFirst =>
      'Create folders from Customize library first.';

  @override
  String organizePodcast(String podcast) {
    return 'Organize $podcast';
  }

  @override
  String unplayedEpisodeCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count unplayed episodes',
      one: '1 unplayed episode',
    );
    return '$_temp0';
  }

  @override
  String get close => 'Close';

  @override
  String get artworkSize => 'Artwork size';

  @override
  String get folders => 'Folders';

  @override
  String get newFolder => 'New folder';

  @override
  String get foldersEmptyBody =>
      'Create a folder, then use the folder button on a podcast to move it.';

  @override
  String renameFolderNamed(String folder) {
    return 'Rename $folder';
  }

  @override
  String deleteFolderNamed(String folder) {
    return 'Delete $folder';
  }

  @override
  String get renameFolder => 'Rename folder';

  @override
  String deleteFolderQuestion(String folder) {
    return 'Delete $folder?';
  }

  @override
  String get deleteFolderBody =>
      'Podcasts in this folder will move back to Unfiled.';

  @override
  String get folderName => 'Folder name';

  @override
  String get folderNameEmpty => 'Folder name cannot be empty.';

  @override
  String get folderExists => 'Folder already exists.';

  @override
  String get silenceOff => 'Off';

  @override
  String get silenceOn => 'On';

  @override
  String get silenceSkippingOff => 'Silence skipping is off.';

  @override
  String get silenceSkippingDemo => 'Silence skipping is on (demo playback).';

  @override
  String silenceSkippingFailed(String error) {
    return 'Silence skipping could not be enabled: $error';
  }

  @override
  String get silenceSkippingDownloaded => 'Skipping silences in this download.';

  @override
  String get silenceSkippingScanning =>
      'Finding the silences in this download…';

  @override
  String get silenceSkippingScanFailed =>
      'This download couldn\'t be scanned, so its silences aren\'t skipped.';

  @override
  String get silenceSkippingStreaming =>
      'Skipping silences as it streams. Downloaded episodes skip them using less battery.';

  @override
  String get silenceSkippingStreamingPowerSaving =>
      'Skipping silences as it streams, except while power-saving audio is in use. Downloaded episodes always skip them.';

  @override
  String get silenceSkippingNeedsDownload =>
      'Silences are skipped in downloaded episodes. Download this one to skip its silences.';

  @override
  String get skipSilenceDownloadsNote =>
      'Downloads are scanned once for silences, then skipped with almost no battery cost.';

  @override
  String get playbackSection => 'Playback';

  @override
  String get powerSavingAudio => 'Power-saving audio';

  @override
  String get powerSavingAudioBody =>
      'Lets the phone\'s audio chip play episodes so the processor can sleep. Turn it off if playback stutters or skips. While it\'s in use, streamed episodes can\'t skip silences; downloaded ones still can.';

  @override
  String get powerSavingAudioRestart =>
      'Takes effect the next time Podpine starts.';

  @override
  String get episodeCouldNotPlay => 'This episode could not be played.';

  @override
  String get episodeCouldNotPlayRetry =>
      'This episode could not be played. Try again.';

  @override
  String get thisEpisode => 'this episode';

  @override
  String playbackErrorSkipped(String title) {
    return 'Couldn’t play “$title”. Skipped to the next episode.';
  }

  @override
  String playbackErrorRetry(String title) {
    return 'Couldn’t play “$title”. Check your connection and try again.';
  }

  @override
  String get cellularDownloadQuestion => 'Download using cellular data?';

  @override
  String get cellularDownloadBody =>
      'You are not connected to Wi-Fi. This episode may use a significant amount of cellular data.';

  @override
  String get demoLibrary => 'Demo library';

  @override
  String get offlineSavedLibrary => 'Offline — showing saved library';

  @override
  String get connectToSubscribe => 'Connect a Pinepods account to subscribe.';

  @override
  String get subscriptionSavedOffline =>
      'Subscription saved offline and will sync automatically.';

  @override
  String get unsubscriptionSavedOffline =>
      'Unsubscription saved offline and will sync automatically.';

  @override
  String get savedOfflineWillSync =>
      'Saved offline. The change will sync when the server is available.';

  @override
  String get queueChangedOffline => 'Queue changed offline.';

  @override
  String get queueOrderSavedOffline => 'Queue order saved offline.';

  @override
  String get queueClearSavedOffline => 'Queue clear saved offline.';

  @override
  String get enterValidServerUrl => 'Enter a valid Pinepods server URL.';

  @override
  String get pinepodsTimeout =>
      'Pinepods did not respond before the request timed out.';

  @override
  String get pinepodsMalformedJson => 'Pinepods returned malformed JSON.';

  @override
  String get apiKeyRejected => 'The API key was rejected by this server.';

  @override
  String get apiKeyForbidden =>
      'The API key is not allowed to perform this action.';

  @override
  String get pinepodsEndpointNotFound =>
      'The requested Pinepods endpoint was not found.';

  @override
  String get notPinepodsServer => 'This URL is not a Pinepods server.';

  @override
  String get pinepodsNoUser =>
      'The server did not return a user for this API key.';

  @override
  String get pinepodsMalformedSearch =>
      'Pinepods returned a malformed search response.';

  @override
  String get pinepodsMalformedPodcast =>
      'Pinepods returned malformed podcast details.';

  @override
  String get pinepodsMalformedEpisodes =>
      'Pinepods returned malformed podcast episodes.';

  @override
  String get pinepodsAddFailed => 'Pinepods could not add this podcast.';

  @override
  String get pinepodsRemoveFailed => 'Pinepods could not remove this podcast.';

  @override
  String get pinepodsMalformedPodcasting20 =>
      'Pinepods returned malformed Podcasting 2.0 data.';

  @override
  String get pinepodsInvalidPodcastId =>
      'Pinepods returned a subscription without a valid podcast ID.';

  @override
  String get pinepodsInvalidEpisodeId =>
      'Pinepods returned an episode without a valid episode ID.';

  @override
  String get downloadFileMissing =>
      'The downloaded file was missing or incomplete.';

  @override
  String get downloadNoMediaUrl =>
      'This episode has no downloadable media URL.';

  @override
  String get downloadUrlExpired =>
      'The media URL expired. Refresh the podcast and retry.';

  @override
  String get downloadFailedRetry =>
      'Download failed. Check your connection and retry.';

  @override
  String get downloadServerEnded =>
      'The server ended the download before the media file was complete.';

  @override
  String get downloadInvalidUrl => 'The episode media URL is invalid.';

  @override
  String get downloadEmpty => 'The downloaded media file was empty.';

  @override
  String get downloadIncomplete => 'The downloaded media file was incomplete.';

  @override
  String get downloadLowStorage =>
      'Not enough free storage to download this episode.';

  @override
  String get downloadConfirmCellular =>
      'Confirm this download to use your cellular connection.';

  @override
  String get playbackChannelName => 'Podcast playback';

  @override
  String get playbackChannelDescription =>
      'Playback controls for the active Podpine episode.';

  @override
  String pinepodsUnreachable(String error) {
    return 'Could not reach Pinepods: $error';
  }

  @override
  String pinepodsHttpError(int code) {
    return 'Pinepods returned HTTP $code.';
  }

  @override
  String pinepodsMalformedResource(String resource) {
    return 'Pinepods returned a malformed $resource response.';
  }

  @override
  String pinepodsMalformedResourceItem(String resource) {
    return 'Pinepods returned a malformed $resource item.';
  }

  @override
  String downloadHttpError(int code) {
    return 'Download failed with HTTP $code.';
  }

  @override
  String get apiKeyRejectedKeptChanges =>
      'The server rejected your API key. Unsent changes are kept on this device.';
}
