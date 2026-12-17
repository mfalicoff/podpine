import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'generated/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations)!;
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[Locale('en')];

  /// No description provided for @appName.
  ///
  /// In en, this message translates to:
  /// **'Podpine'**
  String get appName;

  /// No description provided for @home.
  ///
  /// In en, this message translates to:
  /// **'Home'**
  String get home;

  /// No description provided for @inbox.
  ///
  /// In en, this message translates to:
  /// **'Inbox'**
  String get inbox;

  /// No description provided for @library.
  ///
  /// In en, this message translates to:
  /// **'Library'**
  String get library;

  /// No description provided for @queue.
  ///
  /// In en, this message translates to:
  /// **'Queue'**
  String get queue;

  /// No description provided for @search.
  ///
  /// In en, this message translates to:
  /// **'Search'**
  String get search;

  /// No description provided for @navigationLabel.
  ///
  /// In en, this message translates to:
  /// **'Primary navigation'**
  String get navigationLabel;

  /// No description provided for @openPlayer.
  ///
  /// In en, this message translates to:
  /// **'Open player for {title}'**
  String openPlayer(String title);

  /// No description provided for @skipBack.
  ///
  /// In en, this message translates to:
  /// **'Skip back 15 seconds'**
  String get skipBack;

  /// No description provided for @skipForward.
  ///
  /// In en, this message translates to:
  /// **'Skip forward 30 seconds'**
  String get skipForward;

  /// No description provided for @play.
  ///
  /// In en, this message translates to:
  /// **'Play'**
  String get play;

  /// No description provided for @pause.
  ///
  /// In en, this message translates to:
  /// **'Pause'**
  String get pause;

  /// No description provided for @resume.
  ///
  /// In en, this message translates to:
  /// **'Resume'**
  String get resume;

  /// No description provided for @retry.
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get retry;

  /// No description provided for @dismissPlaybackError.
  ///
  /// In en, this message translates to:
  /// **'Dismiss playback error'**
  String get dismissPlaybackError;

  /// No description provided for @playbackPosition.
  ///
  /// In en, this message translates to:
  /// **'Playback position'**
  String get playbackPosition;

  /// No description provided for @speed.
  ///
  /// In en, this message translates to:
  /// **'Speed'**
  String get speed;

  /// No description provided for @silence.
  ///
  /// In en, this message translates to:
  /// **'Silence'**
  String get silence;

  /// No description provided for @timer.
  ///
  /// In en, this message translates to:
  /// **'Timer'**
  String get timer;

  /// No description provided for @showNotes.
  ///
  /// In en, this message translates to:
  /// **'Show notes'**
  String get showNotes;

  /// No description provided for @noShowNotes.
  ///
  /// In en, this message translates to:
  /// **'No show notes were provided for this episode.'**
  String get noShowNotes;

  /// No description provided for @playbackSpeed.
  ///
  /// In en, this message translates to:
  /// **'Playback speed'**
  String get playbackSpeed;

  /// No description provided for @skipSilence.
  ///
  /// In en, this message translates to:
  /// **'Skip silence'**
  String get skipSilence;

  /// No description provided for @onlyForPodcast.
  ///
  /// In en, this message translates to:
  /// **'Only for {podcast}'**
  String onlyForPodcast(String podcast);

  /// No description provided for @globalDefaultExplanation.
  ///
  /// In en, this message translates to:
  /// **'Otherwise this becomes the global default.'**
  String get globalDefaultExplanation;

  /// No description provided for @useGlobal.
  ///
  /// In en, this message translates to:
  /// **'Use global'**
  String get useGlobal;

  /// No description provided for @cancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get cancel;

  /// No description provided for @apply.
  ///
  /// In en, this message translates to:
  /// **'Apply'**
  String get apply;

  /// No description provided for @sleepTimer.
  ///
  /// In en, this message translates to:
  /// **'Sleep timer'**
  String get sleepTimer;

  /// No description provided for @minutes.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 minute} other{{count} minutes}}'**
  String minutes(int count);

  /// No description provided for @endOfEpisode.
  ///
  /// In en, this message translates to:
  /// **'End of episode'**
  String get endOfEpisode;

  /// No description provided for @cancelTimer.
  ///
  /// In en, this message translates to:
  /// **'Cancel timer'**
  String get cancelTimer;

  /// No description provided for @chapters.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 chapter} other{{count} chapters}}'**
  String chapters(int count);

  /// No description provided for @chaptersButton.
  ///
  /// In en, this message translates to:
  /// **'Chapters'**
  String get chaptersButton;

  /// No description provided for @chapter.
  ///
  /// In en, this message translates to:
  /// **'Chapter'**
  String get chapter;

  /// No description provided for @theme.
  ///
  /// In en, this message translates to:
  /// **'Theme'**
  String get theme;

  /// No description provided for @themeSystem.
  ///
  /// In en, this message translates to:
  /// **'Use device setting'**
  String get themeSystem;

  /// No description provided for @themeLight.
  ///
  /// In en, this message translates to:
  /// **'Light'**
  String get themeLight;

  /// No description provided for @themeDark.
  ///
  /// In en, this message translates to:
  /// **'Dark'**
  String get themeDark;

  /// No description provided for @themeDialogTitle.
  ///
  /// In en, this message translates to:
  /// **'Choose theme'**
  String get themeDialogTitle;

  /// No description provided for @backgroundSyncStatus.
  ///
  /// In en, this message translates to:
  /// **'Background sync status'**
  String get backgroundSyncStatus;

  /// No description provided for @leaveDemo.
  ///
  /// In en, this message translates to:
  /// **'Leave demo'**
  String get leaveDemo;

  /// No description provided for @disconnectServer.
  ///
  /// In en, this message translates to:
  /// **'Disconnect server'**
  String get disconnectServer;

  /// No description provided for @disconnectConfirmTitle.
  ///
  /// In en, this message translates to:
  /// **'Disconnect from this server?'**
  String get disconnectConfirmTitle;

  /// No description provided for @disconnectConfirmBody.
  ///
  /// In en, this message translates to:
  /// **'Your library, queue and downloads are removed from this device. They stay on the server.'**
  String get disconnectConfirmBody;

  /// No description provided for @disconnectConfirmUnsent.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 change has not reached the server yet and will be lost.} other{{count} changes have not reached the server yet and will be lost.}}'**
  String disconnectConfirmUnsent(int count);

  /// No description provided for @disconnect.
  ///
  /// In en, this message translates to:
  /// **'Disconnect'**
  String get disconnect;

  /// No description provided for @goodListening.
  ///
  /// In en, this message translates to:
  /// **'Good listening.'**
  String get goodListening;

  /// No description provided for @continueListening.
  ///
  /// In en, this message translates to:
  /// **'Continue listening'**
  String get continueListening;

  /// No description provided for @allEpisodes.
  ///
  /// In en, this message translates to:
  /// **'All episodes'**
  String get allEpisodes;

  /// No description provided for @refresh.
  ///
  /// In en, this message translates to:
  /// **'Refresh'**
  String get refresh;

  /// No description provided for @selectEpisodes.
  ///
  /// In en, this message translates to:
  /// **'Select episodes'**
  String get selectEpisodes;

  /// No description provided for @libraryUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Library unavailable'**
  String get libraryUnavailable;

  /// No description provided for @pullToRetry.
  ///
  /// In en, this message translates to:
  /// **'Pull down to try loading it again.'**
  String get pullToRetry;

  /// No description provided for @libraryReady.
  ///
  /// In en, this message translates to:
  /// **'Your library is ready'**
  String get libraryReady;

  /// No description provided for @discoverFirstSubscription.
  ///
  /// In en, this message translates to:
  /// **'Use Search to add your first subscription.'**
  String get discoverFirstSubscription;

  /// No description provided for @noMatchingEpisodes.
  ///
  /// In en, this message translates to:
  /// **'No matching episodes'**
  String get noMatchingEpisodes;

  /// No description provided for @chooseAnotherFilter.
  ///
  /// In en, this message translates to:
  /// **'Choose another filter or refresh your subscriptions.'**
  String get chooseAnotherFilter;

  /// No description provided for @filterAll.
  ///
  /// In en, this message translates to:
  /// **'All'**
  String get filterAll;

  /// No description provided for @filterUnplayed.
  ///
  /// In en, this message translates to:
  /// **'Unplayed'**
  String get filterUnplayed;

  /// No description provided for @filterPlayed.
  ///
  /// In en, this message translates to:
  /// **'Played'**
  String get filterPlayed;

  /// No description provided for @filterDownloaded.
  ///
  /// In en, this message translates to:
  /// **'Downloaded'**
  String get filterDownloaded;

  /// No description provided for @filterQueued.
  ///
  /// In en, this message translates to:
  /// **'Queued'**
  String get filterQueued;

  /// No description provided for @onboardingTitle.
  ///
  /// In en, this message translates to:
  /// **'Your podcasts,\nwherever you listen.'**
  String get onboardingTitle;

  /// No description provided for @onboardingBody.
  ///
  /// In en, this message translates to:
  /// **'Connect Podpine to your Pinepods server. Your library stays available when the server doesn’t.'**
  String get onboardingBody;

  /// No description provided for @pinepodsServer.
  ///
  /// In en, this message translates to:
  /// **'Pinepods server'**
  String get pinepodsServer;

  /// No description provided for @serverHint.
  ///
  /// In en, this message translates to:
  /// **'https://podcasts.example.com'**
  String get serverHint;

  /// No description provided for @serverRequired.
  ///
  /// In en, this message translates to:
  /// **'Enter your server address.'**
  String get serverRequired;

  /// No description provided for @apiKey.
  ///
  /// In en, this message translates to:
  /// **'API key'**
  String get apiKey;

  /// No description provided for @apiKeyHint.
  ///
  /// In en, this message translates to:
  /// **'Paste a key from Pinepods settings'**
  String get apiKeyHint;

  /// No description provided for @apiKeyRequired.
  ///
  /// In en, this message translates to:
  /// **'Enter your API key.'**
  String get apiKeyRequired;

  /// No description provided for @updateApiKey.
  ///
  /// In en, this message translates to:
  /// **'Update API key'**
  String get updateApiKey;

  /// No description provided for @updateApiKeyBody.
  ///
  /// In en, this message translates to:
  /// **'Paste a new key from Pinepods settings. Changes waiting on this device are sent once the server accepts it.'**
  String get updateApiKeyBody;

  /// No description provided for @save.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get save;

  /// No description provided for @connectSecurely.
  ///
  /// In en, this message translates to:
  /// **'Connect securely'**
  String get connectSecurely;

  /// No description provided for @exploreDemo.
  ///
  /// In en, this message translates to:
  /// **'Explore with a demo library'**
  String get exploreDemo;

  /// No description provided for @secureStorageExplanation.
  ///
  /// In en, this message translates to:
  /// **'Your key is stored in this device’s secure storage.'**
  String get secureStorageExplanation;

  /// No description provided for @showApiKey.
  ///
  /// In en, this message translates to:
  /// **'Show API key'**
  String get showApiKey;

  /// No description provided for @hideApiKey.
  ///
  /// In en, this message translates to:
  /// **'Hide API key'**
  String get hideApiKey;

  /// No description provided for @episodeActions.
  ///
  /// In en, this message translates to:
  /// **'Episode actions'**
  String get episodeActions;

  /// No description provided for @markPlayed.
  ///
  /// In en, this message translates to:
  /// **'Mark played'**
  String get markPlayed;

  /// No description provided for @markUnplayed.
  ///
  /// In en, this message translates to:
  /// **'Mark unplayed'**
  String get markUnplayed;

  /// No description provided for @addToQueue.
  ///
  /// In en, this message translates to:
  /// **'Add to queue'**
  String get addToQueue;

  /// No description provided for @removeFromQueue.
  ///
  /// In en, this message translates to:
  /// **'Remove from queue'**
  String get removeFromQueue;

  /// No description provided for @playNext.
  ///
  /// In en, this message translates to:
  /// **'Play next'**
  String get playNext;

  /// No description provided for @removeFromInboxKeepUnplayed.
  ///
  /// In en, this message translates to:
  /// **'Remove from Inbox (keep unplayed)'**
  String get removeFromInboxKeepUnplayed;

  /// No description provided for @download.
  ///
  /// In en, this message translates to:
  /// **'Download'**
  String get download;

  /// No description provided for @pauseDownload.
  ///
  /// In en, this message translates to:
  /// **'Pause download'**
  String get pauseDownload;

  /// No description provided for @cancelDownload.
  ///
  /// In en, this message translates to:
  /// **'Cancel download'**
  String get cancelDownload;

  /// No description provided for @resumeDownload.
  ///
  /// In en, this message translates to:
  /// **'Resume download'**
  String get resumeDownload;

  /// No description provided for @retryDownload.
  ///
  /// In en, this message translates to:
  /// **'Retry download'**
  String get retryDownload;

  /// No description provided for @deleteDownload.
  ///
  /// In en, this message translates to:
  /// **'Delete download'**
  String get deleteDownload;

  /// No description provided for @downloaded.
  ///
  /// In en, this message translates to:
  /// **'Downloaded'**
  String get downloaded;

  /// No description provided for @minutesShort.
  ///
  /// In en, this message translates to:
  /// **'{count} min'**
  String minutesShort(int count);

  /// No description provided for @hoursMinutesShort.
  ///
  /// In en, this message translates to:
  /// **'{hours} hr {minutes} min'**
  String hoursMinutesShort(int hours, int minutes);

  /// No description provided for @hoursShort.
  ///
  /// In en, this message translates to:
  /// **'{hours} hr'**
  String hoursShort(int hours);

  /// No description provided for @exitSelection.
  ///
  /// In en, this message translates to:
  /// **'Exit selection'**
  String get exitSelection;

  /// No description provided for @selectedCount.
  ///
  /// In en, this message translates to:
  /// **'{selected} of {total} selected'**
  String selectedCount(int selected, int total);

  /// No description provided for @expandSelection.
  ///
  /// In en, this message translates to:
  /// **'Expand selection'**
  String get expandSelection;

  /// No description provided for @selectAll.
  ///
  /// In en, this message translates to:
  /// **'Select all'**
  String get selectAll;

  /// No description provided for @selectAllAbove.
  ///
  /// In en, this message translates to:
  /// **'Select all above'**
  String get selectAllAbove;

  /// No description provided for @selectAllBelow.
  ///
  /// In en, this message translates to:
  /// **'Select all below'**
  String get selectAllBelow;

  /// No description provided for @selectedActions.
  ///
  /// In en, this message translates to:
  /// **'Actions for selected items'**
  String get selectedActions;

  /// No description provided for @deleteFromDevice.
  ///
  /// In en, this message translates to:
  /// **'Delete from device'**
  String get deleteFromDevice;

  /// No description provided for @removeFromInbox.
  ///
  /// In en, this message translates to:
  /// **'Remove from Inbox'**
  String get removeFromInbox;

  /// No description provided for @bulkActionResult.
  ///
  /// In en, this message translates to:
  /// **'{action}: {succeeded} updated.{failure}'**
  String bulkActionResult(String action, int succeeded, String failure);

  /// No description provided for @bulkFailures.
  ///
  /// In en, this message translates to:
  /// **' {count} failed.'**
  String bulkFailures(int count);

  /// No description provided for @podcast.
  ///
  /// In en, this message translates to:
  /// **'Podcast'**
  String get podcast;

  /// No description provided for @episode.
  ///
  /// In en, this message translates to:
  /// **'Episode'**
  String get episode;

  /// No description provided for @about.
  ///
  /// In en, this message translates to:
  /// **'About'**
  String get about;

  /// No description provided for @episodes.
  ///
  /// In en, this message translates to:
  /// **'Episodes'**
  String get episodes;

  /// No description provided for @website.
  ///
  /// In en, this message translates to:
  /// **'Website'**
  String get website;

  /// No description provided for @feedUrl.
  ///
  /// In en, this message translates to:
  /// **'Feed URL'**
  String get feedUrl;

  /// No description provided for @subscribe.
  ///
  /// In en, this message translates to:
  /// **'Subscribe'**
  String get subscribe;

  /// No description provided for @subscribed.
  ///
  /// In en, this message translates to:
  /// **'Subscribed'**
  String get subscribed;

  /// No description provided for @unsubscribe.
  ///
  /// In en, this message translates to:
  /// **'Unsubscribe'**
  String get unsubscribe;

  /// No description provided for @unsubscribeQuestion.
  ///
  /// In en, this message translates to:
  /// **'Unsubscribe?'**
  String get unsubscribeQuestion;

  /// No description provided for @unsubscribeBody.
  ///
  /// In en, this message translates to:
  /// **'Remove {podcast} and its locally cached episodes from your library?'**
  String unsubscribeBody(String podcast);

  /// No description provided for @podcastDownloadSettings.
  ///
  /// In en, this message translates to:
  /// **'Podcast download settings'**
  String get podcastDownloadSettings;

  /// No description provided for @refreshDetails.
  ///
  /// In en, this message translates to:
  /// **'Refresh details'**
  String get refreshDetails;

  /// No description provided for @noEpisodesAvailable.
  ///
  /// In en, this message translates to:
  /// **'No episodes available'**
  String get noEpisodesAvailable;

  /// No description provided for @feedUpdating.
  ///
  /// In en, this message translates to:
  /// **'This feed may still be updating. Pull down to try again.'**
  String get feedUpdating;

  /// No description provided for @totalCount.
  ///
  /// In en, this message translates to:
  /// **'{count} total'**
  String totalCount(int count);

  /// No description provided for @episodeCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 episode} other{{count} episodes}}'**
  String episodeCount(int count);

  /// No description provided for @explicit.
  ///
  /// In en, this message translates to:
  /// **'Explicit'**
  String get explicit;

  /// No description provided for @untitledPodcast.
  ///
  /// In en, this message translates to:
  /// **'Untitled podcast'**
  String get untitledPodcast;

  /// No description provided for @untitledEpisode.
  ///
  /// In en, this message translates to:
  /// **'Untitled episode'**
  String get untitledEpisode;

  /// No description provided for @publicationUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Publication date unavailable'**
  String get publicationUnavailable;

  /// No description provided for @played.
  ///
  /// In en, this message translates to:
  /// **'Played'**
  String get played;

  /// No description provided for @inProgress.
  ///
  /// In en, this message translates to:
  /// **'In progress'**
  String get inProgress;

  /// No description provided for @queued.
  ///
  /// In en, this message translates to:
  /// **'Queued'**
  String get queued;

  /// No description provided for @podcastOffline.
  ///
  /// In en, this message translates to:
  /// **'Podcast details are unavailable while offline.'**
  String get podcastOffline;

  /// No description provided for @savedOffline.
  ///
  /// In en, this message translates to:
  /// **'Offline — showing saved details.'**
  String get savedOffline;

  /// No description provided for @openLink.
  ///
  /// In en, this message translates to:
  /// **'Open {url}'**
  String openLink(String url);

  /// No description provided for @linkLaunchFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn’t open this link.'**
  String get linkLaunchFailed;

  /// No description provided for @findSomething.
  ///
  /// In en, this message translates to:
  /// **'Find something worth hearing'**
  String get findSomething;

  /// No description provided for @discover.
  ///
  /// In en, this message translates to:
  /// **'Discover'**
  String get discover;

  /// No description provided for @searchBody.
  ///
  /// In en, this message translates to:
  /// **'Search through the discovery provider configured on your Pinepods server.'**
  String get searchBody;

  /// No description provided for @offlineSavedSearch.
  ///
  /// In en, this message translates to:
  /// **'Offline — showing saved search results.'**
  String get offlineSavedSearch;

  /// No description provided for @searchPodcasts.
  ///
  /// In en, this message translates to:
  /// **'Search podcasts'**
  String get searchPodcasts;

  /// No description provided for @searchProvider.
  ///
  /// In en, this message translates to:
  /// **'Pinepods search provider'**
  String get searchProvider;

  /// No description provided for @podcastIndex.
  ///
  /// In en, this message translates to:
  /// **'Podcast Index'**
  String get podcastIndex;

  /// No description provided for @itunes.
  ///
  /// In en, this message translates to:
  /// **'iTunes'**
  String get itunes;

  /// No description provided for @noPodcastsFound.
  ///
  /// In en, this message translates to:
  /// **'No podcasts found'**
  String get noPodcastsFound;

  /// No description provided for @tryDifferentSearch.
  ///
  /// In en, this message translates to:
  /// **'Try another title, author, or search provider.'**
  String get tryDifferentSearch;

  /// No description provided for @upNext.
  ///
  /// In en, this message translates to:
  /// **'Up next'**
  String get upNext;

  /// No description provided for @queueFollowsDevices.
  ///
  /// In en, this message translates to:
  /// **'This queue follows you across devices.'**
  String get queueFollowsDevices;

  /// No description provided for @nothingQueued.
  ///
  /// In en, this message translates to:
  /// **'Nothing queued'**
  String get nothingQueued;

  /// No description provided for @queueEmptyBody.
  ///
  /// In en, this message translates to:
  /// **'Open an episode menu and choose Add to queue.'**
  String get queueEmptyBody;

  /// No description provided for @playQueue.
  ///
  /// In en, this message translates to:
  /// **'Play queue'**
  String get playQueue;

  /// No description provided for @clearQueue.
  ///
  /// In en, this message translates to:
  /// **'Clear queue'**
  String get clearQueue;

  /// No description provided for @clearQueueQuestion.
  ///
  /// In en, this message translates to:
  /// **'Clear queue?'**
  String get clearQueueQuestion;

  /// No description provided for @clearQueueBody.
  ///
  /// In en, this message translates to:
  /// **'This removes every queued episode on all connected devices. Anything already playing will keep playing.'**
  String get clearQueueBody;

  /// No description provided for @queueUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Couldn’t open the queue'**
  String get queueUnavailable;

  /// No description provided for @queueUnavailableBody.
  ///
  /// In en, this message translates to:
  /// **'Try again in a moment.'**
  String get queueUnavailableBody;

  /// No description provided for @subscriptionsSaved.
  ///
  /// In en, this message translates to:
  /// **'Your subscriptions, saved on this device.'**
  String get subscriptionsSaved;

  /// No description provided for @selectPodcasts.
  ///
  /// In en, this message translates to:
  /// **'Select podcasts'**
  String get selectPodcasts;

  /// No description provided for @automaticDownloadSettings.
  ///
  /// In en, this message translates to:
  /// **'Automatic download settings'**
  String get automaticDownloadSettings;

  /// No description provided for @lowStorage.
  ///
  /// In en, this message translates to:
  /// **'Device storage is low'**
  String get lowStorage;

  /// No description provided for @lowStorageBody.
  ///
  /// In en, this message translates to:
  /// **'Clean up downloads before saving more episodes.'**
  String get lowStorageBody;

  /// No description provided for @noSubscriptions.
  ///
  /// In en, this message translates to:
  /// **'No subscriptions yet'**
  String get noSubscriptions;

  /// No description provided for @noSubscriptionsBody.
  ///
  /// In en, this message translates to:
  /// **'Use Search to find and subscribe to a podcast.'**
  String get noSubscriptionsBody;

  /// No description provided for @libraryUnavailableBody.
  ///
  /// In en, this message translates to:
  /// **'Try again in a moment.'**
  String get libraryUnavailableBody;

  /// No description provided for @unsubscribeSelectedQuestion.
  ///
  /// In en, this message translates to:
  /// **'Unsubscribe from {count, plural, =1{1 podcast} other{{count} podcasts}}?'**
  String unsubscribeSelectedQuestion(int count);

  /// No description provided for @unsubscribeSelectedBody.
  ///
  /// In en, this message translates to:
  /// **'Their locally cached episodes will be removed from the library.'**
  String get unsubscribeSelectedBody;

  /// No description provided for @unsubscribedResult.
  ///
  /// In en, this message translates to:
  /// **'Unsubscribed from {count}.{failure}'**
  String unsubscribedResult(int count, String failure);

  /// No description provided for @keyboardNavigationHint.
  ///
  /// In en, this message translates to:
  /// **'Use Alt plus 1 through 4 to switch sections, and Alt plus 5 to find podcasts.'**
  String get keyboardNavigationHint;

  /// No description provided for @settings.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get settings;

  /// No description provided for @find.
  ///
  /// In en, this message translates to:
  /// **'Find'**
  String get find;

  /// No description provided for @findPodcasts.
  ///
  /// In en, this message translates to:
  /// **'Find podcasts'**
  String get findPodcasts;

  /// No description provided for @nowPlaying.
  ///
  /// In en, this message translates to:
  /// **'Now playing'**
  String get nowPlaying;

  /// No description provided for @server.
  ///
  /// In en, this message translates to:
  /// **'Server'**
  String get server;

  /// No description provided for @demoServer.
  ///
  /// In en, this message translates to:
  /// **'Demo library'**
  String get demoServer;

  /// No description provided for @appearance.
  ///
  /// In en, this message translates to:
  /// **'Appearance'**
  String get appearance;

  /// No description provided for @developer.
  ///
  /// In en, this message translates to:
  /// **'Developer'**
  String get developer;

  /// No description provided for @downloadsSection.
  ///
  /// In en, this message translates to:
  /// **'Downloads'**
  String get downloadsSection;

  /// No description provided for @playlists.
  ///
  /// In en, this message translates to:
  /// **'Playlists'**
  String get playlists;

  /// No description provided for @playlistCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 playlist} other{{count} playlists}}'**
  String playlistCount(int count);

  /// No description provided for @noPlaylists.
  ///
  /// In en, this message translates to:
  /// **'No playlists yet'**
  String get noPlaylists;

  /// No description provided for @noPlaylistsBody.
  ///
  /// In en, this message translates to:
  /// **'Create smart playlists in Pinepods on the web. They appear here after a refresh.'**
  String get noPlaylistsBody;

  /// No description provided for @playlistsUnsupported.
  ///
  /// In en, this message translates to:
  /// **'Playlists need a Pinepods server'**
  String get playlistsUnsupported;

  /// No description provided for @playlistsUnsupportedBody.
  ///
  /// In en, this message translates to:
  /// **'Connect to Pinepods to see your smart playlists here.'**
  String get playlistsUnsupportedBody;

  /// No description provided for @playlistsUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Couldn’t load playlists'**
  String get playlistsUnavailable;

  /// No description provided for @playlistEmpty.
  ///
  /// In en, this message translates to:
  /// **'Nothing in this playlist'**
  String get playlistEmpty;

  /// No description provided for @playlistEmptyBody.
  ///
  /// In en, this message translates to:
  /// **'Its rules match no episodes right now. New episodes are added as they arrive.'**
  String get playlistEmptyBody;

  /// No description provided for @queueAll.
  ///
  /// In en, this message translates to:
  /// **'Queue all'**
  String get queueAll;

  /// No description provided for @queuedCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Added 1 episode to the queue} other{Added {count} episodes to the queue}}'**
  String queuedCount(int count);

  /// No description provided for @systemPlaylist.
  ///
  /// In en, this message translates to:
  /// **'Built in'**
  String get systemPlaylist;

  /// No description provided for @downloadStorage.
  ///
  /// In en, this message translates to:
  /// **'Storage'**
  String get downloadStorage;

  /// No description provided for @account.
  ///
  /// In en, this message translates to:
  /// **'Account'**
  String get account;

  /// No description provided for @sectionNewCount.
  ///
  /// In en, this message translates to:
  /// **'{count} new'**
  String sectionNewCount(int count);

  /// No description provided for @showCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 show} other{{count} shows}}'**
  String showCount(int count);

  /// No description provided for @podcastDownloads.
  ///
  /// In en, this message translates to:
  /// **'Podcast downloads'**
  String get podcastDownloads;

  /// No description provided for @automaticDownloads.
  ///
  /// In en, this message translates to:
  /// **'Automatic downloads'**
  String get automaticDownloads;

  /// No description provided for @thisPodcast.
  ///
  /// In en, this message translates to:
  /// **'This podcast'**
  String get thisPodcast;

  /// No description provided for @useCustomRules.
  ///
  /// In en, this message translates to:
  /// **'Use custom rules'**
  String get useCustomRules;

  /// No description provided for @useCustomRulesBody.
  ///
  /// In en, this message translates to:
  /// **'Turn this off to inherit the global download rules.'**
  String get useCustomRulesBody;

  /// No description provided for @downloadNewAutomatically.
  ///
  /// In en, this message translates to:
  /// **'Download new episodes automatically'**
  String get downloadNewAutomatically;

  /// No description provided for @downloadNewAutomaticallyBody.
  ///
  /// In en, this message translates to:
  /// **'Keeps the newest unplayed episodes available offline.'**
  String get downloadNewAutomaticallyBody;

  /// No description provided for @downloadQueuedEpisodes.
  ///
  /// In en, this message translates to:
  /// **'Download queued episodes'**
  String get downloadQueuedEpisodes;

  /// No description provided for @downloadQueuedEpisodesBody.
  ///
  /// In en, this message translates to:
  /// **'Downloads every episode you add to Up Next, following each show\'s Wi-Fi, charging and storage rules.'**
  String get downloadQueuedEpisodesBody;

  /// No description provided for @episodeLimit.
  ///
  /// In en, this message translates to:
  /// **'Episode limit'**
  String get episodeLimit;

  /// No description provided for @wifiOnly.
  ///
  /// In en, this message translates to:
  /// **'Wi-Fi only'**
  String get wifiOnly;

  /// No description provided for @wifiOnlyBody.
  ///
  /// In en, this message translates to:
  /// **'Automatic downloads wait for Wi-Fi or Ethernet.'**
  String get wifiOnlyBody;

  /// No description provided for @onlyWhileCharging.
  ///
  /// In en, this message translates to:
  /// **'Only while charging'**
  String get onlyWhileCharging;

  /// No description provided for @keepFreeStorage.
  ///
  /// In en, this message translates to:
  /// **'Keep free storage'**
  String get keepFreeStorage;

  /// No description provided for @sizeGigabytes.
  ///
  /// In en, this message translates to:
  /// **'{count} GB'**
  String sizeGigabytes(int count);

  /// No description provided for @sizeMegabytes.
  ///
  /// In en, this message translates to:
  /// **'{count} MB'**
  String sizeMegabytes(int count);

  /// No description provided for @deletePlayedDownloads.
  ///
  /// In en, this message translates to:
  /// **'Delete played downloads'**
  String get deletePlayedDownloads;

  /// No description provided for @retentionNever.
  ///
  /// In en, this message translates to:
  /// **'Never'**
  String get retentionNever;

  /// No description provided for @retentionImmediately.
  ///
  /// In en, this message translates to:
  /// **'Immediately'**
  String get retentionImmediately;

  /// No description provided for @retentionDelayed.
  ///
  /// In en, this message translates to:
  /// **'After a delay'**
  String get retentionDelayed;

  /// No description provided for @deletionDelay.
  ///
  /// In en, this message translates to:
  /// **'Deletion delay'**
  String get deletionDelay;

  /// No description provided for @delayHours.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 hour} other{{count} hours}}'**
  String delayHours(int count);

  /// No description provided for @delayDays.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 day} other{{count} days}}'**
  String delayDays(int count);

  /// No description provided for @delayOneWeek.
  ///
  /// In en, this message translates to:
  /// **'1 week'**
  String get delayOneWeek;

  /// No description provided for @manageDownloadStorage.
  ///
  /// In en, this message translates to:
  /// **'Manage download storage'**
  String get manageDownloadStorage;

  /// No description provided for @calculatingStorage.
  ///
  /// In en, this message translates to:
  /// **'Calculating storage use…'**
  String get calculatingStorage;

  /// No description provided for @storageAcrossEpisodes.
  ///
  /// In en, this message translates to:
  /// **'{size} across {count} downloaded episodes'**
  String storageAcrossEpisodes(String size, int count);

  /// No description provided for @delete.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get delete;

  /// No description provided for @deleteDownloadsQuestion.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Delete 1 download?} other{Delete {count} downloads?}}'**
  String deleteDownloadsQuestion(int count);

  /// No description provided for @deleteDownloadsBody.
  ///
  /// In en, this message translates to:
  /// **'This will free about {size}. Active and partial downloads are always protected.'**
  String deleteDownloadsBody(String size);

  /// No description provided for @cleanupProtected.
  ///
  /// In en, this message translates to:
  /// **' {count} active or partial downloads were protected.'**
  String cleanupProtected(int count);

  /// No description provided for @cleanupResult.
  ///
  /// In en, this message translates to:
  /// **'Deleted {count} and freed {size}.{protected}'**
  String cleanupResult(int count, String size, String protected);

  /// No description provided for @deletedEpisode.
  ///
  /// In en, this message translates to:
  /// **'Deleted “{title}”.'**
  String deletedEpisode(String title);

  /// No description provided for @refreshStorage.
  ///
  /// In en, this message translates to:
  /// **'Refresh storage'**
  String get refreshStorage;

  /// No description provided for @byPodcast.
  ///
  /// In en, this message translates to:
  /// **'By podcast'**
  String get byPodcast;

  /// No description provided for @noDownloadsUsingStorage.
  ///
  /// In en, this message translates to:
  /// **'No downloaded episodes are using storage.'**
  String get noDownloadsUsingStorage;

  /// No description provided for @bulkCleanup.
  ///
  /// In en, this message translates to:
  /// **'Bulk cleanup'**
  String get bulkCleanup;

  /// No description provided for @allPodcasts.
  ///
  /// In en, this message translates to:
  /// **'All podcasts'**
  String get allPodcasts;

  /// No description provided for @playedState.
  ///
  /// In en, this message translates to:
  /// **'Played state'**
  String get playedState;

  /// No description provided for @downloadAge.
  ///
  /// In en, this message translates to:
  /// **'Download age'**
  String get downloadAge;

  /// No description provided for @anyAge.
  ///
  /// In en, this message translates to:
  /// **'Any age'**
  String get anyAge;

  /// No description provided for @olderThanDays.
  ///
  /// In en, this message translates to:
  /// **'Older than {count} days'**
  String olderThanDays(int count);

  /// No description provided for @olderThanOneYear.
  ///
  /// In en, this message translates to:
  /// **'Older than 1 year'**
  String get olderThanOneYear;

  /// No description provided for @deleteMatchingDownloads.
  ///
  /// In en, this message translates to:
  /// **'Delete {count} matching downloads'**
  String deleteMatchingDownloads(int count);

  /// No description provided for @downloadedEpisodes.
  ///
  /// In en, this message translates to:
  /// **'Downloaded episodes'**
  String get downloadedEpisodes;

  /// No description provided for @downloadedEpisodesEmpty.
  ///
  /// In en, this message translates to:
  /// **'Downloaded episodes will appear here.'**
  String get downloadedEpisodesEmpty;

  /// No description provided for @downloadedEpisodeCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 downloaded episode} other{{count} downloaded episodes}}'**
  String downloadedEpisodeCount(int count);

  /// No description provided for @freeOnDevice.
  ///
  /// In en, this message translates to:
  /// **'{size} free on device'**
  String freeOnDevice(String size);

  /// No description provided for @lowStorageReserveBody.
  ///
  /// In en, this message translates to:
  /// **'Free space is below your download reserve. Clean up media before starting another download.'**
  String get lowStorageReserveBody;

  /// No description provided for @playedOrUnplayed.
  ///
  /// In en, this message translates to:
  /// **'Played or unplayed'**
  String get playedOrUnplayed;

  /// No description provided for @playedOnly.
  ///
  /// In en, this message translates to:
  /// **'Played only'**
  String get playedOnly;

  /// No description provided for @unplayedOnly.
  ///
  /// In en, this message translates to:
  /// **'Unplayed only'**
  String get unplayedOnly;

  /// No description provided for @downloadStorageTitle.
  ///
  /// In en, this message translates to:
  /// **'Download storage'**
  String get downloadStorageTitle;

  /// No description provided for @inboxSettings.
  ///
  /// In en, this message translates to:
  /// **'Inbox settings'**
  String get inboxSettings;

  /// No description provided for @sortInbox.
  ///
  /// In en, this message translates to:
  /// **'Sort Inbox'**
  String get sortInbox;

  /// No description provided for @inboxUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Couldn’t open the Inbox'**
  String get inboxUnavailable;

  /// No description provided for @pullToTryAgain.
  ///
  /// In en, this message translates to:
  /// **'Pull down to try again.'**
  String get pullToTryAgain;

  /// No description provided for @inboxZero.
  ///
  /// In en, this message translates to:
  /// **'Inbox zero'**
  String get inboxZero;

  /// No description provided for @inboxZeroBody.
  ///
  /// In en, this message translates to:
  /// **'New episodes will appear after your next refresh.'**
  String get inboxZeroBody;

  /// No description provided for @inboxNoMatchBody.
  ///
  /// In en, this message translates to:
  /// **'Try another filter or refresh your subscriptions.'**
  String get inboxNoMatchBody;

  /// No description provided for @podcastSwipeSettings.
  ///
  /// In en, this message translates to:
  /// **'Podcast swipe settings'**
  String get podcastSwipeSettings;

  /// No description provided for @removedFromInboxMarkedPlayed.
  ///
  /// In en, this message translates to:
  /// **'Removed from Inbox and marked played'**
  String get removedFromInboxMarkedPlayed;

  /// No description provided for @undo.
  ///
  /// In en, this message translates to:
  /// **'Undo'**
  String get undo;

  /// No description provided for @swipeLeft.
  ///
  /// In en, this message translates to:
  /// **'Swipe left'**
  String get swipeLeft;

  /// No description provided for @swipeRight.
  ///
  /// In en, this message translates to:
  /// **'Swipe right'**
  String get swipeRight;

  /// No description provided for @markRemovedAsPlayed.
  ///
  /// In en, this message translates to:
  /// **'Mark removed episodes as played'**
  String get markRemovedAsPlayed;

  /// No description provided for @markRemovedAsPlayedBody.
  ///
  /// In en, this message translates to:
  /// **'App-wide behavior whenever Remove from Inbox is used.'**
  String get markRemovedAsPlayedBody;

  /// No description provided for @podcastSwipes.
  ///
  /// In en, this message translates to:
  /// **'{podcast} swipes'**
  String podcastSwipes(String podcast);

  /// No description provided for @useGlobalDefault.
  ///
  /// In en, this message translates to:
  /// **'Use global default'**
  String get useGlobalDefault;

  /// No description provided for @sortNewestDiscovered.
  ///
  /// In en, this message translates to:
  /// **'Newest discovered'**
  String get sortNewestDiscovered;

  /// No description provided for @sortOldestDiscovered.
  ///
  /// In en, this message translates to:
  /// **'Oldest discovered'**
  String get sortOldestDiscovered;

  /// No description provided for @swipeRemove.
  ///
  /// In en, this message translates to:
  /// **'Remove'**
  String get swipeRemove;

  /// No description provided for @swipeTogglePlayed.
  ///
  /// In en, this message translates to:
  /// **'Played / unplayed'**
  String get swipeTogglePlayed;

  /// No description provided for @removedFromQueue.
  ///
  /// In en, this message translates to:
  /// **'Removed from queue'**
  String get removedFromQueue;

  /// No description provided for @addedToQueue.
  ///
  /// In en, this message translates to:
  /// **'Added to queue'**
  String get addedToQueue;

  /// No description provided for @removedFromInbox.
  ///
  /// In en, this message translates to:
  /// **'Removed from Inbox'**
  String get removedFromInbox;

  /// No description provided for @markedUnplayed.
  ///
  /// In en, this message translates to:
  /// **'Marked unplayed'**
  String get markedUnplayed;

  /// No description provided for @markedPlayed.
  ///
  /// In en, this message translates to:
  /// **'Marked played'**
  String get markedPlayed;

  /// No description provided for @downloadDeleted.
  ///
  /// In en, this message translates to:
  /// **'Download deleted'**
  String get downloadDeleted;

  /// No description provided for @downloadRequested.
  ///
  /// In en, this message translates to:
  /// **'Download requested'**
  String get downloadRequested;

  /// No description provided for @movedToPlayNext.
  ///
  /// In en, this message translates to:
  /// **'Moved to play next'**
  String get movedToPlayNext;

  /// No description provided for @artworkSmall.
  ///
  /// In en, this message translates to:
  /// **'Small'**
  String get artworkSmall;

  /// No description provided for @artworkMedium.
  ///
  /// In en, this message translates to:
  /// **'Medium'**
  String get artworkMedium;

  /// No description provided for @artworkLarge.
  ///
  /// In en, this message translates to:
  /// **'Large'**
  String get artworkLarge;

  /// No description provided for @sortTitle.
  ///
  /// In en, this message translates to:
  /// **'A–Z'**
  String get sortTitle;

  /// No description provided for @sortLatestEpisode.
  ///
  /// In en, this message translates to:
  /// **'Latest episode'**
  String get sortLatestEpisode;

  /// No description provided for @sortMostUnplayed.
  ///
  /// In en, this message translates to:
  /// **'Most unplayed'**
  String get sortMostUnplayed;

  /// No description provided for @sortLatestUnplayed.
  ///
  /// In en, this message translates to:
  /// **'Latest unplayed'**
  String get sortLatestUnplayed;

  /// No description provided for @sortLibrary.
  ///
  /// In en, this message translates to:
  /// **'Sort library'**
  String get sortLibrary;

  /// No description provided for @customizeLibrary.
  ///
  /// In en, this message translates to:
  /// **'Customize library'**
  String get customizeLibrary;

  /// No description provided for @unfiled.
  ///
  /// In en, this message translates to:
  /// **'Unfiled'**
  String get unfiled;

  /// No description provided for @movePodcast.
  ///
  /// In en, this message translates to:
  /// **'Move {podcast}'**
  String movePodcast(String podcast);

  /// No description provided for @createFoldersFirst.
  ///
  /// In en, this message translates to:
  /// **'Create folders from Customize library first.'**
  String get createFoldersFirst;

  /// No description provided for @organizePodcast.
  ///
  /// In en, this message translates to:
  /// **'Organize {podcast}'**
  String organizePodcast(String podcast);

  /// No description provided for @unplayedEpisodeCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 unplayed episode} other{{count} unplayed episodes}}'**
  String unplayedEpisodeCount(int count);

  /// No description provided for @close.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get close;

  /// No description provided for @artworkSize.
  ///
  /// In en, this message translates to:
  /// **'Artwork size'**
  String get artworkSize;

  /// No description provided for @folders.
  ///
  /// In en, this message translates to:
  /// **'Folders'**
  String get folders;

  /// No description provided for @newFolder.
  ///
  /// In en, this message translates to:
  /// **'New folder'**
  String get newFolder;

  /// No description provided for @foldersEmptyBody.
  ///
  /// In en, this message translates to:
  /// **'Create a folder, then use the folder button on a podcast to move it.'**
  String get foldersEmptyBody;

  /// No description provided for @renameFolderNamed.
  ///
  /// In en, this message translates to:
  /// **'Rename {folder}'**
  String renameFolderNamed(String folder);

  /// No description provided for @deleteFolderNamed.
  ///
  /// In en, this message translates to:
  /// **'Delete {folder}'**
  String deleteFolderNamed(String folder);

  /// No description provided for @renameFolder.
  ///
  /// In en, this message translates to:
  /// **'Rename folder'**
  String get renameFolder;

  /// No description provided for @deleteFolderQuestion.
  ///
  /// In en, this message translates to:
  /// **'Delete {folder}?'**
  String deleteFolderQuestion(String folder);

  /// No description provided for @deleteFolderBody.
  ///
  /// In en, this message translates to:
  /// **'Podcasts in this folder will move back to Unfiled.'**
  String get deleteFolderBody;

  /// No description provided for @folderName.
  ///
  /// In en, this message translates to:
  /// **'Folder name'**
  String get folderName;

  /// No description provided for @folderNameEmpty.
  ///
  /// In en, this message translates to:
  /// **'Folder name cannot be empty.'**
  String get folderNameEmpty;

  /// No description provided for @folderExists.
  ///
  /// In en, this message translates to:
  /// **'Folder already exists.'**
  String get folderExists;

  /// No description provided for @silenceOff.
  ///
  /// In en, this message translates to:
  /// **'Off'**
  String get silenceOff;

  /// No description provided for @silenceOn.
  ///
  /// In en, this message translates to:
  /// **'On'**
  String get silenceOn;

  /// No description provided for @silenceSkippingOff.
  ///
  /// In en, this message translates to:
  /// **'Silence skipping is off.'**
  String get silenceSkippingOff;

  /// No description provided for @silenceSkippingDemo.
  ///
  /// In en, this message translates to:
  /// **'Silence skipping is on (demo playback).'**
  String get silenceSkippingDemo;

  /// No description provided for @silenceSkippingFailed.
  ///
  /// In en, this message translates to:
  /// **'Silence skipping could not be enabled: {error}'**
  String silenceSkippingFailed(String error);

  /// No description provided for @silenceSkippingDownloaded.
  ///
  /// In en, this message translates to:
  /// **'Skipping silences in this download.'**
  String get silenceSkippingDownloaded;

  /// No description provided for @silenceSkippingScanning.
  ///
  /// In en, this message translates to:
  /// **'Finding the silences in this download…'**
  String get silenceSkippingScanning;

  /// No description provided for @silenceSkippingScanFailed.
  ///
  /// In en, this message translates to:
  /// **'This download couldn\'t be scanned, so its silences aren\'t skipped.'**
  String get silenceSkippingScanFailed;

  /// No description provided for @silenceSkippingStreaming.
  ///
  /// In en, this message translates to:
  /// **'Skipping silences as it streams. Downloaded episodes skip them using less battery.'**
  String get silenceSkippingStreaming;

  /// No description provided for @silenceSkippingStreamingPowerSaving.
  ///
  /// In en, this message translates to:
  /// **'Skipping silences as it streams, except while power-saving audio is in use. Downloaded episodes always skip them.'**
  String get silenceSkippingStreamingPowerSaving;

  /// No description provided for @silenceSkippingNeedsDownload.
  ///
  /// In en, this message translates to:
  /// **'Silences are skipped in downloaded episodes. Download this one to skip its silences.'**
  String get silenceSkippingNeedsDownload;

  /// No description provided for @skipSilenceDownloadsNote.
  ///
  /// In en, this message translates to:
  /// **'Downloads are scanned once for silences, then skipped with almost no battery cost.'**
  String get skipSilenceDownloadsNote;

  /// No description provided for @playbackSection.
  ///
  /// In en, this message translates to:
  /// **'Playback'**
  String get playbackSection;

  /// No description provided for @powerSavingAudio.
  ///
  /// In en, this message translates to:
  /// **'Power-saving audio'**
  String get powerSavingAudio;

  /// No description provided for @powerSavingAudioBody.
  ///
  /// In en, this message translates to:
  /// **'Lets the phone\'s audio chip play episodes so the processor can sleep. Turn it off if playback stutters or skips. While it\'s in use, streamed episodes can\'t skip silences; downloaded ones still can.'**
  String get powerSavingAudioBody;

  /// No description provided for @powerSavingAudioRestart.
  ///
  /// In en, this message translates to:
  /// **'Takes effect the next time Podpine starts.'**
  String get powerSavingAudioRestart;

  /// No description provided for @episodeCouldNotPlay.
  ///
  /// In en, this message translates to:
  /// **'This episode could not be played.'**
  String get episodeCouldNotPlay;

  /// No description provided for @episodeCouldNotPlayRetry.
  ///
  /// In en, this message translates to:
  /// **'This episode could not be played. Try again.'**
  String get episodeCouldNotPlayRetry;

  /// No description provided for @thisEpisode.
  ///
  /// In en, this message translates to:
  /// **'this episode'**
  String get thisEpisode;

  /// No description provided for @playbackErrorSkipped.
  ///
  /// In en, this message translates to:
  /// **'Couldn’t play “{title}”. Skipped to the next episode.'**
  String playbackErrorSkipped(String title);

  /// No description provided for @playbackErrorRetry.
  ///
  /// In en, this message translates to:
  /// **'Couldn’t play “{title}”. Check your connection and try again.'**
  String playbackErrorRetry(String title);

  /// No description provided for @cellularDownloadQuestion.
  ///
  /// In en, this message translates to:
  /// **'Download using cellular data?'**
  String get cellularDownloadQuestion;

  /// No description provided for @cellularDownloadBody.
  ///
  /// In en, this message translates to:
  /// **'You are not connected to Wi-Fi. This episode may use a significant amount of cellular data.'**
  String get cellularDownloadBody;

  /// No description provided for @demoLibrary.
  ///
  /// In en, this message translates to:
  /// **'Demo library'**
  String get demoLibrary;

  /// No description provided for @offlineSavedLibrary.
  ///
  /// In en, this message translates to:
  /// **'Offline — showing saved library'**
  String get offlineSavedLibrary;

  /// No description provided for @connectToSubscribe.
  ///
  /// In en, this message translates to:
  /// **'Connect a Pinepods account to subscribe.'**
  String get connectToSubscribe;

  /// No description provided for @subscriptionSavedOffline.
  ///
  /// In en, this message translates to:
  /// **'Subscription saved offline and will sync automatically.'**
  String get subscriptionSavedOffline;

  /// No description provided for @unsubscriptionSavedOffline.
  ///
  /// In en, this message translates to:
  /// **'Unsubscription saved offline and will sync automatically.'**
  String get unsubscriptionSavedOffline;

  /// No description provided for @savedOfflineWillSync.
  ///
  /// In en, this message translates to:
  /// **'Saved offline. The change will sync when the server is available.'**
  String get savedOfflineWillSync;

  /// No description provided for @queueChangedOffline.
  ///
  /// In en, this message translates to:
  /// **'Queue changed offline.'**
  String get queueChangedOffline;

  /// No description provided for @queueOrderSavedOffline.
  ///
  /// In en, this message translates to:
  /// **'Queue order saved offline.'**
  String get queueOrderSavedOffline;

  /// No description provided for @queueClearSavedOffline.
  ///
  /// In en, this message translates to:
  /// **'Queue clear saved offline.'**
  String get queueClearSavedOffline;

  /// No description provided for @enterValidServerUrl.
  ///
  /// In en, this message translates to:
  /// **'Enter a valid Pinepods server URL.'**
  String get enterValidServerUrl;

  /// No description provided for @pinepodsTimeout.
  ///
  /// In en, this message translates to:
  /// **'Pinepods did not respond before the request timed out.'**
  String get pinepodsTimeout;

  /// No description provided for @pinepodsMalformedJson.
  ///
  /// In en, this message translates to:
  /// **'Pinepods returned malformed JSON.'**
  String get pinepodsMalformedJson;

  /// No description provided for @apiKeyRejected.
  ///
  /// In en, this message translates to:
  /// **'The API key was rejected by this server.'**
  String get apiKeyRejected;

  /// No description provided for @apiKeyForbidden.
  ///
  /// In en, this message translates to:
  /// **'The API key is not allowed to perform this action.'**
  String get apiKeyForbidden;

  /// No description provided for @pinepodsEndpointNotFound.
  ///
  /// In en, this message translates to:
  /// **'The requested Pinepods endpoint was not found.'**
  String get pinepodsEndpointNotFound;

  /// No description provided for @notPinepodsServer.
  ///
  /// In en, this message translates to:
  /// **'This URL is not a Pinepods server.'**
  String get notPinepodsServer;

  /// No description provided for @pinepodsNoUser.
  ///
  /// In en, this message translates to:
  /// **'The server did not return a user for this API key.'**
  String get pinepodsNoUser;

  /// No description provided for @pinepodsMalformedSearch.
  ///
  /// In en, this message translates to:
  /// **'Pinepods returned a malformed search response.'**
  String get pinepodsMalformedSearch;

  /// No description provided for @pinepodsMalformedPodcast.
  ///
  /// In en, this message translates to:
  /// **'Pinepods returned malformed podcast details.'**
  String get pinepodsMalformedPodcast;

  /// No description provided for @pinepodsMalformedEpisodes.
  ///
  /// In en, this message translates to:
  /// **'Pinepods returned malformed podcast episodes.'**
  String get pinepodsMalformedEpisodes;

  /// No description provided for @pinepodsAddFailed.
  ///
  /// In en, this message translates to:
  /// **'Pinepods could not add this podcast.'**
  String get pinepodsAddFailed;

  /// No description provided for @pinepodsRemoveFailed.
  ///
  /// In en, this message translates to:
  /// **'Pinepods could not remove this podcast.'**
  String get pinepodsRemoveFailed;

  /// No description provided for @pinepodsMalformedPodcasting20.
  ///
  /// In en, this message translates to:
  /// **'Pinepods returned malformed Podcasting 2.0 data.'**
  String get pinepodsMalformedPodcasting20;

  /// No description provided for @pinepodsInvalidPodcastId.
  ///
  /// In en, this message translates to:
  /// **'Pinepods returned a subscription without a valid podcast ID.'**
  String get pinepodsInvalidPodcastId;

  /// No description provided for @pinepodsInvalidEpisodeId.
  ///
  /// In en, this message translates to:
  /// **'Pinepods returned an episode without a valid episode ID.'**
  String get pinepodsInvalidEpisodeId;

  /// No description provided for @downloadFileMissing.
  ///
  /// In en, this message translates to:
  /// **'The downloaded file was missing or incomplete.'**
  String get downloadFileMissing;

  /// No description provided for @downloadNoMediaUrl.
  ///
  /// In en, this message translates to:
  /// **'This episode has no downloadable media URL.'**
  String get downloadNoMediaUrl;

  /// No description provided for @downloadUrlExpired.
  ///
  /// In en, this message translates to:
  /// **'The media URL expired. Refresh the podcast and retry.'**
  String get downloadUrlExpired;

  /// No description provided for @downloadFailedRetry.
  ///
  /// In en, this message translates to:
  /// **'Download failed. Check your connection and retry.'**
  String get downloadFailedRetry;

  /// No description provided for @downloadServerEnded.
  ///
  /// In en, this message translates to:
  /// **'The server ended the download before the media file was complete.'**
  String get downloadServerEnded;

  /// No description provided for @downloadInvalidUrl.
  ///
  /// In en, this message translates to:
  /// **'The episode media URL is invalid.'**
  String get downloadInvalidUrl;

  /// No description provided for @downloadEmpty.
  ///
  /// In en, this message translates to:
  /// **'The downloaded media file was empty.'**
  String get downloadEmpty;

  /// No description provided for @downloadIncomplete.
  ///
  /// In en, this message translates to:
  /// **'The downloaded media file was incomplete.'**
  String get downloadIncomplete;

  /// No description provided for @downloadLowStorage.
  ///
  /// In en, this message translates to:
  /// **'Not enough free storage to download this episode.'**
  String get downloadLowStorage;

  /// No description provided for @downloadConfirmCellular.
  ///
  /// In en, this message translates to:
  /// **'Confirm this download to use your cellular connection.'**
  String get downloadConfirmCellular;

  /// No description provided for @playbackChannelName.
  ///
  /// In en, this message translates to:
  /// **'Podcast playback'**
  String get playbackChannelName;

  /// No description provided for @playbackChannelDescription.
  ///
  /// In en, this message translates to:
  /// **'Playback controls for the active Podpine episode.'**
  String get playbackChannelDescription;

  /// No description provided for @pinepodsUnreachable.
  ///
  /// In en, this message translates to:
  /// **'Could not reach Pinepods: {error}'**
  String pinepodsUnreachable(String error);

  /// No description provided for @pinepodsHttpError.
  ///
  /// In en, this message translates to:
  /// **'Pinepods returned HTTP {code}.'**
  String pinepodsHttpError(int code);

  /// No description provided for @pinepodsMalformedResource.
  ///
  /// In en, this message translates to:
  /// **'Pinepods returned a malformed {resource} response.'**
  String pinepodsMalformedResource(String resource);

  /// No description provided for @pinepodsMalformedResourceItem.
  ///
  /// In en, this message translates to:
  /// **'Pinepods returned a malformed {resource} item.'**
  String pinepodsMalformedResourceItem(String resource);

  /// No description provided for @downloadHttpError.
  ///
  /// In en, this message translates to:
  /// **'Download failed with HTTP {code}.'**
  String downloadHttpError(int code);

  /// No description provided for @apiKeyRejectedKeptChanges.
  ///
  /// In en, this message translates to:
  /// **'The server rejected your API key. Unsent changes are kept on this device.'**
  String get apiKeyRejectedKeptChanges;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['en'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AppLocalizationsEn();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
