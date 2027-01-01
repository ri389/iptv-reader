// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appTitle => 'IPTV Reader';

  @override
  String get welcomeTitle => 'Welcome';

  @override
  String get welcomeSubtitle => 'Add the IPTV account you already own.';

  @override
  String get addAccountTitle => 'Add an account';

  @override
  String get tabXtream => 'Xtream Codes';

  @override
  String get tabM3u => 'M3U link';

  @override
  String get fieldAccountName => 'Account name (optional)';

  @override
  String get fieldServer => 'Server address';

  @override
  String get fieldServerHint => 'http://example.com:8080';

  @override
  String get fieldUsername => 'Username';

  @override
  String get fieldPassword => 'Password';

  @override
  String get fieldM3uUrl => 'M3U or M3U8 link';

  @override
  String get fieldUserAgent => 'User-Agent (optional)';

  @override
  String get fieldRequired => 'Required';

  @override
  String get connect => 'Connect';

  @override
  String get checking => 'Checking…';

  @override
  String importing(int percent) {
    return 'Importing catalog… $percent%';
  }

  @override
  String get httpWarning =>
      'Unencrypted connection (HTTP): your credentials travel in clear text.';

  @override
  String get xtreamDetected =>
      'This link comes from an Xtream server. Xtream mode is richer (details, guide, account status).';

  @override
  String get useXtream => 'Use Xtream';

  @override
  String get keepM3u => 'Keep M3U';

  @override
  String get legalNotice =>
      'IPTV Reader is a player: it does not provide, sell or host any content.';

  @override
  String get errorInvalidCredentials => 'Wrong username or password.';

  @override
  String get errorUnreachable =>
      'Server unreachable. Check the address and your connection.';

  @override
  String get errorExpired => 'This account has expired or is disabled.';

  @override
  String get errorInvalidList => 'The server did not return a valid list.';

  @override
  String get errorTimeout => 'The server takes too long to answer.';

  @override
  String errorUnknownCode(String code) {
    return 'An unexpected error occurred ($code).';
  }

  @override
  String get errorUnknown => 'An unexpected error occurred.';

  @override
  String get navHome => 'Home';

  @override
  String get navLive => 'Live';

  @override
  String get navMovies => 'Movies';

  @override
  String get navSeries => 'Series';

  @override
  String get navSearch => 'Search';

  @override
  String get navSettings => 'Settings';

  @override
  String get continueWatching => 'Continue watching';

  @override
  String get recentChannels => 'Recent channels';

  @override
  String get favorites => 'Favorites';

  @override
  String get recentMovies => 'Recently added movies';

  @override
  String get recentSeries => 'Recently added series';

  @override
  String get catalogLoading => 'Your catalog is loading…';

  @override
  String get homeEmpty =>
      'Nothing to resume yet. Pick a channel or a movie to get started.';

  @override
  String syncing(int percent) {
    return 'Refreshing… $percent%';
  }

  @override
  String get syncFailed => 'Refresh failed. The previous catalog is kept.';

  @override
  String expiresInDays(int days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: 'Your subscription expires in $days days',
      one: 'Your subscription expires tomorrow',
      zero: 'Your subscription expires today',
    );
    return '$_temp0';
  }

  @override
  String get accountExpired => 'Your subscription has expired.';

  @override
  String get seeAll => 'See all';

  @override
  String get favoritesAndHistory => 'Favorites and history';

  @override
  String get categories => 'Categories';

  @override
  String get noChannels => 'No channel in this category';

  @override
  String get noContent => 'Nothing in this category';

  @override
  String get noEpg => 'No programme information';

  @override
  String get upNext => 'Up next';

  @override
  String get backToLive => 'Back to live';

  @override
  String get pauseTooLong => 'Long pause: back to live';

  @override
  String get currentList => 'Current list';

  @override
  String get liveBadge => 'LIVE';

  @override
  String replayDays(int days) {
    return 'Replay $days d';
  }

  @override
  String get play => 'Play';

  @override
  String resumeAt(String time) {
    return 'Resume at $time';
  }

  @override
  String get restart => 'Start over';

  @override
  String get addFavorite => 'Add to favorites';

  @override
  String get removeFavorite => 'Remove from favorites';

  @override
  String get favoriteAdded => 'Added to favorites';

  @override
  String get favoriteRemoved => 'Removed from favorites';

  @override
  String get markWatched => 'Mark as watched';

  @override
  String get markUnwatched => 'Mark as unwatched';

  @override
  String season(int number) {
    return 'Season $number';
  }

  @override
  String episodeCode(int season, int episode) {
    return 'S$season E$episode';
  }

  @override
  String playEpisode(int season, int episode) {
    return 'Play S$season E$episode';
  }

  @override
  String resumeEpisode(int season, int episode) {
    return 'Resume S$season E$episode';
  }

  @override
  String get cast => 'Cast';

  @override
  String get director => 'Director';

  @override
  String get genre => 'Genre';

  @override
  String durationMinutes(int minutes) {
    return '$minutes min';
  }

  @override
  String get loadFailed => 'Could not load the details.';

  @override
  String get noEpisodes => 'No episode available';

  @override
  String get errorStreamDead => 'This stream does not respond.';

  @override
  String get errorAccessDenied => 'Access denied by the server.';

  @override
  String get errorTooManyConnections =>
      'Too many simultaneous connections on this account.';

  @override
  String get errorNoNetwork => 'No network connection.';

  @override
  String reconnecting(int attempt, int max) {
    return 'Reconnecting… ($attempt/$max)';
  }

  @override
  String get retry => 'Retry';

  @override
  String tryVariant(String name) {
    return 'Try $name';
  }

  @override
  String nextEpisodeIn(int seconds) {
    return 'Next episode in $seconds s';
  }

  @override
  String get playNow => 'Play now';

  @override
  String get cancel => 'Cancel';

  @override
  String get close => 'Close';

  @override
  String get audioTrack => 'Audio';

  @override
  String get subtitles => 'Subtitles';

  @override
  String get tracksOff => 'Off';

  @override
  String trackNumber(int number) {
    return 'Track $number';
  }

  @override
  String get aspectRatio => 'Aspect ratio';

  @override
  String get aspectFit => 'Fit';

  @override
  String get aspectFill => 'Fill';

  @override
  String get aspectStretch => 'Stretch';

  @override
  String get aspect169 => '16:9';

  @override
  String get aspect43 => '4:3';

  @override
  String get openExternal => 'External player';

  @override
  String get externalUnavailable =>
      'No external player could open this stream.';

  @override
  String get channelList => 'Channels';

  @override
  String get pause => 'Pause';

  @override
  String get back10 => 'Back 10 s';

  @override
  String get forward10 => 'Forward 10 s';

  @override
  String get previousChannel => 'Previous channel';

  @override
  String get mobileDataWarning =>
      'You are on mobile data. Playback may use a lot of data.';

  @override
  String get continueAnyway => 'Continue';

  @override
  String get searchHint => 'Channels, movies, series…';

  @override
  String get searchMinChars => 'Type at least 2 characters';

  @override
  String get searchNoResult => 'No results';

  @override
  String get channels => 'Channels';

  @override
  String get movies => 'Movies';

  @override
  String get series => 'Series';

  @override
  String get accounts => 'Accounts';

  @override
  String get addAccount => 'Add an account';

  @override
  String get refresh => 'Refresh';

  @override
  String lastSync(String date) {
    return 'Last refresh: $date';
  }

  @override
  String get never => 'never';

  @override
  String get editAccount => 'Edit';

  @override
  String get save => 'Save';

  @override
  String get deleteAccount => 'Delete account';

  @override
  String deleteAccountConfirm(String name) {
    return 'Delete “$name” and its whole catalog?';
  }

  @override
  String get delete => 'Delete';

  @override
  String expiresOn(String date) {
    return 'Expires on $date';
  }

  @override
  String get noExpiry => 'No expiry date';

  @override
  String connections(String active, String max) {
    return 'Connections: $active of $max';
  }

  @override
  String accountStatus(String status) {
    return 'Status: $status';
  }

  @override
  String skippedEntries(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count invalid entries skipped',
      one: '1 invalid entry skipped',
    );
    return '$_temp0';
  }

  @override
  String get activeAccount => 'Active account';

  @override
  String get switchAccount => 'Use this account';

  @override
  String get autoRefresh => 'Automatic refresh';

  @override
  String everyHours(int hours) {
    return 'Every $hours h';
  }

  @override
  String get disabled => 'Off';

  @override
  String get language => 'Language';

  @override
  String get languageSystem => 'System language';

  @override
  String get theme => 'Theme';

  @override
  String get themeDark => 'Dark';

  @override
  String get themeLight => 'Light';

  @override
  String get playback => 'Playback';

  @override
  String get dataSaver => 'Data saver';

  @override
  String get dataSaverHint =>
      'Lighter posters and channel qualities, for a slow connection';

  @override
  String get slowConnection => 'Slow connection. Switch to:';

  @override
  String get hardwareDecoding => 'Hardware decoding';

  @override
  String get directVideo => 'Direct video display';

  @override
  String get directVideoHint =>
      'Smoother on most TVs. Turn off if the picture is black or distorted.';

  @override
  String videoFps(int fps) {
    return '$fps fps';
  }

  @override
  String get videoDirect => 'direct display';

  @override
  String get videoHardware => 'hardware decoding';

  @override
  String get videoSoftware => 'software decoding';

  @override
  String videoDropped(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count pictures lost',
      one: '1 picture lost',
      zero: 'no picture lost',
    );
    return '$_temp0';
  }

  @override
  String get warnMobileData => 'Warn before playing on mobile data';

  @override
  String get history => 'History';

  @override
  String get emptyHistory => 'Nothing watched yet';

  @override
  String get emptyFavorites => 'No favorites. Long press an item to add it.';

  @override
  String get clearHistory => 'Clear history';

  @override
  String get clearHistoryConfirm => 'Clear the whole history of this profile?';

  @override
  String get removeEntry => 'Remove';

  @override
  String get about => 'About';

  @override
  String screenDrawn(String size) {
    return 'App drawn in $size';
  }

  @override
  String screenOfTv(String panel, String system, String abi) {
    return 'Screen: $panel · system: $system · $abi';
  }

  @override
  String get legal => 'Legal notice';

  @override
  String get legalText =>
      'IPTV Reader is a media player. It does not provide, sell or host any content, subscription or channel list. You are responsible for the sources you add and their legality.';

  @override
  String get licenses => 'Licenses';

  @override
  String version(String version) {
    return 'Version $version';
  }

  @override
  String get parentalControl => 'Parental control';

  @override
  String get setPin => 'Set a PIN';

  @override
  String get changePin => 'Change the PIN';

  @override
  String get removePin => 'Remove the PIN';

  @override
  String get enterPin => 'Enter the PIN';

  @override
  String get newPin => 'New PIN (4 digits)';

  @override
  String get confirmPin => 'Confirm the PIN';

  @override
  String get pinMismatch => 'The two codes do not match.';

  @override
  String pinWrong(int attempts) {
    String _temp0 = intl.Intl.pluralLogic(
      attempts,
      locale: localeName,
      other: 'Wrong code. $attempts tries left.',
      one: 'Wrong code. 1 try left.',
    );
    return '$_temp0';
  }

  @override
  String pinBlocked(int minutes) {
    return 'Too many tries. Try again in $minutes min.';
  }

  @override
  String get forgotPin => 'Forgot the PIN?';

  @override
  String get forgotPinHelp =>
      'Type the password or the M3U link of one of your accounts to remove the PIN.';

  @override
  String get resetPin => 'Reset';

  @override
  String get resetFailed => 'This password matches no account.';

  @override
  String get pinRemoved => 'PIN removed';

  @override
  String get pinSaved => 'PIN saved';

  @override
  String get unlockContent => 'Unlock content';

  @override
  String get lockAgain => 'Lock content again';

  @override
  String get contentUnlocked => 'Content unlocked until the app is closed';

  @override
  String get manageCategories => 'Hidden and locked categories';

  @override
  String get hiddenLabel => 'Hidden';

  @override
  String get lockedLabel => 'Locked';

  @override
  String get pinNeededFirst => 'Set a PIN first to lock content.';

  @override
  String get lockedCategory => 'Locked category';

  @override
  String digitKey(int digit) {
    return 'Digit $digit';
  }

  @override
  String get eraseKey => 'Erase';

  @override
  String get whoIsWatching => 'Who is watching?';

  @override
  String get addProfile => 'Add a profile';

  @override
  String get editProfile => 'Edit profile';

  @override
  String get deleteProfile => 'Delete profile';

  @override
  String deleteProfileConfirm(String name) {
    return 'Delete the profile “$name”, its favorites and its history?';
  }

  @override
  String get profileName => 'Profile name';

  @override
  String get avatar => 'Avatar';

  @override
  String get profiles => 'Profiles';

  @override
  String get switchProfile => 'Switch profile';

  @override
  String get programmeInfo => 'Programme';

  @override
  String seasonCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count seasons',
      one: '1 season',
    );
    return '$_temp0';
  }

  @override
  String episodeNumber(int number) {
    return 'Episode $number';
  }

  @override
  String get general => 'General';

  @override
  String get readLegal => 'Read the legal notice';

  @override
  String searchResultCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count results',
      one: '1 result',
    );
    return '$_temp0';
  }

  @override
  String get chooseCategory => 'Choose a category';

  @override
  String get filterCategories => 'Filter categories';

  @override
  String get allTags => 'All';

  @override
  String get linkedDevices => 'Linked devices';

  @override
  String get linkWithPhone => 'Sign in with your phone';

  @override
  String get linkScan => 'Scan the QR code of a PC or TV';

  @override
  String get linkExplain =>
      'Accounts, profiles, favorites and resume points shared between your devices';

  @override
  String get linkActive => 'Linked, syncs when the phone is on the same Wi-Fi';

  @override
  String get linkRemove => 'Unlink';

  @override
  String linkRemoveConfirm(String name) {
    return 'Unlink “$name”? Data already shared stays on both devices.';
  }

  @override
  String get linkStep1 => 'Open IPTV Reader on your phone, on the same Wi-Fi.';

  @override
  String get linkStep2 => 'Go to Settings > Linked devices > Scan the QR code.';

  @override
  String get linkStep3 =>
      'Point at this code: your accounts and favorites arrive here.';

  @override
  String get linkFirewall =>
      'If Windows asks for network access, choose Allow.';

  @override
  String linkValidFor(String time) {
    return 'Code valid for $time';
  }

  @override
  String get linkExpired => 'This code has expired.';

  @override
  String get linkNewCode => 'New code';

  @override
  String linkDone(String name) {
    return '“$name” is linked';
  }

  @override
  String get linkDoneDetail => 'Channels are loading in the background.';

  @override
  String get linkScanTitle => 'Scan the QR code';

  @override
  String get linkScanHint =>
      'Point at the QR code shown by IPTV Reader on the PC or TV.';

  @override
  String linkConfirm(String name) {
    return 'Link “$name”? Your IPTV accounts, passwords included, will be shared with this device.';
  }

  @override
  String get linkConfirmAction => 'Link';

  @override
  String get linkInProgress => 'Linking…';

  @override
  String get linkErrorUnreachable =>
      'Device not found. Check that both devices are on the same Wi-Fi and that the firewall allows IPTV Reader.';

  @override
  String get linkErrorInvalid =>
      'Linking failed. Show a new code and try again.';

  @override
  String get linkNoNetwork =>
      'No local network. Connect this device to Wi-Fi or a network cable.';

  @override
  String get linkCameraDenied =>
      'The camera is not available. Allow it for IPTV Reader in the phone settings.';

  @override
  String get linkCodeFound => 'QR code detected';

  @override
  String get linkCodeForeign => 'This QR code is not from IPTV Reader.';

  @override
  String get nowPlaying => 'Now playing';

  @override
  String get closePlayer => 'Close player';

  @override
  String get fullscreen => 'Full screen';

  @override
  String get exitFullscreen => 'Exit full screen';

  @override
  String get playbackSpeed => 'Playback speed';

  @override
  String get episodes => 'Episodes';

  @override
  String get gridView => 'Grid view';

  @override
  String get listView => 'List view';

  @override
  String get previousEpisode => 'Previous episode';

  @override
  String get nextEpisode => 'Next episode';

  @override
  String get nextChannel => 'Next channel';

  @override
  String get louder => 'Boost the sound';

  @override
  String get mute => 'Mute';

  @override
  String get unmute => 'Unmute';

  @override
  String get everywhere => 'Everywhere';

  @override
  String get back => 'Back';

  @override
  String get chooseChannel => 'Choose a channel';

  @override
  String get movieCategories => 'Film categories';

  @override
  String get seriesCategories => 'Series categories';

  @override
  String get liveCategories => 'Channel categories';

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
  String get multiView => 'Multi-view';

  @override
  String get addChannel => 'Add a channel';

  @override
  String get searchChannel => 'Search for a channel';

  @override
  String get changeChannel => 'Change channel';

  @override
  String get enlarge => 'Enlarge';

  @override
  String get showAllScreens => 'Back to all screens';

  @override
  String get removeScreen => 'Remove this screen';

  @override
  String get lighterQuality => 'Switch to a lighter quality';

  @override
  String multiLimit(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          'Your subscription announces $count streams at a time. Beyond that, the provider may cut everything, including the current channels.',
      one: 'Your subscription announces only one stream at a time. You can try to add more, but the provider may cut everything, including the current channel.',
    );
    return '$_temp0';
  }

  @override
  String get tryAnyway => 'Try anyway';

  @override
  String get download => 'Download';

  @override
  String get downloads => 'Downloads';

  @override
  String get downloadNotice =>
      'You may only download what your provider allows you to keep. Files stay inside the app, to watch without a connection.';

  @override
  String get downloadAdded => 'Added to downloads';

  @override
  String get downloadQueued => 'Waiting';

  @override
  String get downloadHeld => 'Resumes after the current video';

  @override
  String get downloadRunning => 'Downloading…';

  @override
  String downloadPercent(int percent) {
    return 'Downloading $percent%';
  }

  @override
  String get downloadPaused => 'Paused';

  @override
  String get downloadDone => 'Downloaded';

  @override
  String get downloadRefused => 'The provider refuses downloads.';

  @override
  String get downloadNoSpace => 'Not enough space on the device.';

  @override
  String get downloadNotAFile => 'This content cannot be downloaded.';

  @override
  String get downloadMissing => 'File not found.';

  @override
  String get downloadCut => 'Connection lost.';

  @override
  String get downloadPause => 'Pause download';

  @override
  String get downloadResume => 'Resume download';

  @override
  String get downloadCancel => 'Cancel download';

  @override
  String get downloadDelete => 'Delete file';

  @override
  String downloadDeleteConfirm(String title) {
    return 'Delete “$title” from this device?';
  }

  @override
  String get emptyDownloads =>
      'No downloads. Open a film or an episode to keep it on this device.';

  @override
  String downloadUsed(String used) {
    return '$used used';
  }

  @override
  String downloadSpace(String used, String free) {
    return '$used used, $free free on the device';
  }

  @override
  String sizeGb(double value) {
    final intl.NumberFormat valueNumberFormat =
        intl.NumberFormat.decimalPatternDigits(
          locale: localeName,
          decimalDigits: 1,
        );
    final String valueString = valueNumberFormat.format(value);

    return '$valueString GB';
  }

  @override
  String sizeMb(int value) {
    return '$value MB';
  }

  @override
  String get reminders => 'Reminders';

  @override
  String get reminderSet => 'Remind me';

  @override
  String get reminderRemove => 'Remove reminder';

  @override
  String get reminderAdded => 'You will be told when it starts';

  @override
  String get reminderRemoved => 'Reminder removed';

  @override
  String get reminderNoNotification =>
      'Reminder added, shown only while the app is open: notifications are off.';

  @override
  String reminderDue(String title) {
    return '“$title” is starting';
  }

  @override
  String get watch => 'Watch';

  @override
  String get pip => 'Picture in picture';

  @override
  String get pipLeave => 'Back to the normal window';

  @override
  String get pipUnavailable =>
      'Picture in picture is not available on this device.';

  @override
  String get record => 'Record';

  @override
  String get recordStop => 'Stop recording';

  @override
  String recordSaved(String path) {
    return 'Recording: $path';
  }

  @override
  String get recordUnsupported => 'This channel cannot be recorded.';

  @override
  String get recordCut => 'The channel stopped, so did the recording.';

  @override
  String get recordDisk => 'Cannot write to the recording folder.';

  @override
  String get recordFolder => 'Recording folder';

  @override
  String get hideChannel => 'Hide channel';

  @override
  String get channelHidden =>
      'Channel hidden. To bring it back: Settings > Parental control.';

  @override
  String get hiddenChannels => 'Hidden channels';

  @override
  String get noHiddenChannels => 'No hidden channels';

  @override
  String get showAgain => 'Show again';

  @override
  String get editAccountTitle => 'Edit account';

  @override
  String get accountFromFile =>
      'This list comes from a file on this device. Open the file again to refresh it.';

  @override
  String get fileOpening => 'Adding the list…';

  @override
  String get fileAdded => 'List added';

  @override
  String get alwaysOnTop => 'Always on top';

  @override
  String get clearCache => 'Clear image cache';

  @override
  String cacheSize(String size) {
    return '$size used';
  }

  @override
  String get cacheCleared => 'Cache cleared';

  @override
  String get buffer => 'Buffer';

  @override
  String get bufferNormal => 'Normal';

  @override
  String get bufferLow => 'Small, starts faster';

  @override
  String get bufferHigh => 'Large, for an uneven connection';

  @override
  String get preferredAudio => 'Preferred audio language';

  @override
  String get preferredSubtitles => 'Preferred subtitles';

  @override
  String get languageOfStream => 'As in the stream';

  @override
  String get tvPointer => 'On-screen mouse';

  @override
  String get tvPointerHint =>
      'The arrows of the remote move a pointer, OK clicks.';

  @override
  String get tvPointerStart => 'Use an on-screen mouse';

  @override
  String get tvPointerStop => 'Back to the arrows';

  @override
  String get tvPointerOn =>
      'The arrows move the mouse, OK clicks, an edge scrolls.\nMenu key or mouse button to go back to the arrows.';

  @override
  String get catalogFailed => 'The catalog could not be loaded.';
}
