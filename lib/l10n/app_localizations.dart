import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show GlobalMaterialLocalizations;
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';
import 'app_localizations_fr.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/app_localizations.dart';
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
  /// GlobalMaterialLocalizations.delegates.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        ...GlobalMaterialLocalizations.delegates,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('en'),
    Locale('fr'),
  ];

  /// No description provided for @appTitle.
  ///
  /// In fr, this message translates to:
  /// **'IPTV Reader'**
  String get appTitle;

  /// No description provided for @welcomeTitle.
  ///
  /// In fr, this message translates to:
  /// **'Bienvenue'**
  String get welcomeTitle;

  /// No description provided for @welcomeSubtitle.
  ///
  /// In fr, this message translates to:
  /// **'Ajoutez le compte IPTV que vous possédez déjà.'**
  String get welcomeSubtitle;

  /// No description provided for @addAccountTitle.
  ///
  /// In fr, this message translates to:
  /// **'Ajouter un compte'**
  String get addAccountTitle;

  /// No description provided for @tabXtream.
  ///
  /// In fr, this message translates to:
  /// **'Xtream Codes'**
  String get tabXtream;

  /// No description provided for @tabM3u.
  ///
  /// In fr, this message translates to:
  /// **'Lien M3U'**
  String get tabM3u;

  /// No description provided for @fieldAccountName.
  ///
  /// In fr, this message translates to:
  /// **'Nom du compte (facultatif)'**
  String get fieldAccountName;

  /// No description provided for @fieldServer.
  ///
  /// In fr, this message translates to:
  /// **'Adresse du serveur'**
  String get fieldServer;

  /// No description provided for @fieldServerHint.
  ///
  /// In fr, this message translates to:
  /// **'http://exemple.com:8080'**
  String get fieldServerHint;

  /// No description provided for @fieldUsername.
  ///
  /// In fr, this message translates to:
  /// **'Identifiant'**
  String get fieldUsername;

  /// No description provided for @fieldPassword.
  ///
  /// In fr, this message translates to:
  /// **'Mot de passe'**
  String get fieldPassword;

  /// No description provided for @fieldM3uUrl.
  ///
  /// In fr, this message translates to:
  /// **'Lien M3U ou M3U8'**
  String get fieldM3uUrl;

  /// No description provided for @fieldUserAgent.
  ///
  /// In fr, this message translates to:
  /// **'User-Agent (facultatif)'**
  String get fieldUserAgent;

  /// No description provided for @fieldRequired.
  ///
  /// In fr, this message translates to:
  /// **'Champ obligatoire'**
  String get fieldRequired;

  /// No description provided for @connect.
  ///
  /// In fr, this message translates to:
  /// **'Se connecter'**
  String get connect;

  /// No description provided for @checking.
  ///
  /// In fr, this message translates to:
  /// **'Vérification…'**
  String get checking;

  /// No description provided for @importing.
  ///
  /// In fr, this message translates to:
  /// **'Import du catalogue… {percent} %'**
  String importing(int percent);

  /// No description provided for @httpWarning.
  ///
  /// In fr, this message translates to:
  /// **'Connexion non chiffrée (HTTP) : vos identifiants circulent en clair sur le réseau.'**
  String get httpWarning;

  /// No description provided for @xtreamDetected.
  ///
  /// In fr, this message translates to:
  /// **'Ce lien vient d’un serveur Xtream. Le mode Xtream est plus complet (fiches, guide, état du compte).'**
  String get xtreamDetected;

  /// No description provided for @useXtream.
  ///
  /// In fr, this message translates to:
  /// **'Utiliser Xtream'**
  String get useXtream;

  /// No description provided for @keepM3u.
  ///
  /// In fr, this message translates to:
  /// **'Garder M3U'**
  String get keepM3u;

  /// No description provided for @legalNotice.
  ///
  /// In fr, this message translates to:
  /// **'IPTV Reader est un lecteur : il ne fournit, ne vend et n’héberge aucun contenu.'**
  String get legalNotice;

  /// No description provided for @errorInvalidCredentials.
  ///
  /// In fr, this message translates to:
  /// **'Identifiant ou mot de passe incorrect.'**
  String get errorInvalidCredentials;

  /// No description provided for @errorUnreachable.
  ///
  /// In fr, this message translates to:
  /// **'Serveur injoignable. Vérifiez l’adresse et votre connexion.'**
  String get errorUnreachable;

  /// No description provided for @errorExpired.
  ///
  /// In fr, this message translates to:
  /// **'Ce compte a expiré ou est désactivé.'**
  String get errorExpired;

  /// No description provided for @errorInvalidList.
  ///
  /// In fr, this message translates to:
  /// **'Le serveur n’a pas renvoyé une liste valide.'**
  String get errorInvalidList;

  /// No description provided for @errorTimeout.
  ///
  /// In fr, this message translates to:
  /// **'Le serveur met trop de temps à répondre.'**
  String get errorTimeout;

  /// No description provided for @errorUnknownCode.
  ///
  /// In fr, this message translates to:
  /// **'Une erreur inattendue est survenue ({code}).'**
  String errorUnknownCode(String code);

  /// No description provided for @errorUnknown.
  ///
  /// In fr, this message translates to:
  /// **'Une erreur inattendue est survenue.'**
  String get errorUnknown;

  /// No description provided for @navHome.
  ///
  /// In fr, this message translates to:
  /// **'Accueil'**
  String get navHome;

  /// No description provided for @navLive.
  ///
  /// In fr, this message translates to:
  /// **'Direct'**
  String get navLive;

  /// No description provided for @navMovies.
  ///
  /// In fr, this message translates to:
  /// **'Films'**
  String get navMovies;

  /// No description provided for @navSeries.
  ///
  /// In fr, this message translates to:
  /// **'Séries'**
  String get navSeries;

  /// No description provided for @navSearch.
  ///
  /// In fr, this message translates to:
  /// **'Recherche'**
  String get navSearch;

  /// No description provided for @navSettings.
  ///
  /// In fr, this message translates to:
  /// **'Réglages'**
  String get navSettings;

  /// No description provided for @continueWatching.
  ///
  /// In fr, this message translates to:
  /// **'Reprendre'**
  String get continueWatching;

  /// No description provided for @recentChannels.
  ///
  /// In fr, this message translates to:
  /// **'Dernières chaînes'**
  String get recentChannels;

  /// No description provided for @favorites.
  ///
  /// In fr, this message translates to:
  /// **'Favoris'**
  String get favorites;

  /// No description provided for @recentMovies.
  ///
  /// In fr, this message translates to:
  /// **'Films ajoutés récemment'**
  String get recentMovies;

  /// No description provided for @recentSeries.
  ///
  /// In fr, this message translates to:
  /// **'Séries ajoutées récemment'**
  String get recentSeries;

  /// No description provided for @catalogLoading.
  ///
  /// In fr, this message translates to:
  /// **'Votre catalogue se charge…'**
  String get catalogLoading;

  /// No description provided for @homeEmpty.
  ///
  /// In fr, this message translates to:
  /// **'Rien à reprendre pour l\'instant. Choisissez une chaîne ou un film pour commencer.'**
  String get homeEmpty;

  /// No description provided for @syncing.
  ///
  /// In fr, this message translates to:
  /// **'Actualisation… {percent} %'**
  String syncing(int percent);

  /// No description provided for @syncFailed.
  ///
  /// In fr, this message translates to:
  /// **'L’actualisation a échoué. L’ancien catalogue est conservé.'**
  String get syncFailed;

  /// No description provided for @expiresInDays.
  ///
  /// In fr, this message translates to:
  /// **'{days, plural, =0{Votre abonnement expire aujourd’hui} =1{Votre abonnement expire demain} other{Votre abonnement expire dans {days} jours}}'**
  String expiresInDays(int days);

  /// No description provided for @accountExpired.
  ///
  /// In fr, this message translates to:
  /// **'Votre abonnement a expiré.'**
  String get accountExpired;

  /// No description provided for @seeAll.
  ///
  /// In fr, this message translates to:
  /// **'Tout voir'**
  String get seeAll;

  /// No description provided for @favoritesAndHistory.
  ///
  /// In fr, this message translates to:
  /// **'Favoris et historique'**
  String get favoritesAndHistory;

  /// No description provided for @categories.
  ///
  /// In fr, this message translates to:
  /// **'Catégories'**
  String get categories;

  /// No description provided for @noChannels.
  ///
  /// In fr, this message translates to:
  /// **'Aucune chaîne dans cette catégorie'**
  String get noChannels;

  /// No description provided for @noContent.
  ///
  /// In fr, this message translates to:
  /// **'Aucun contenu dans cette catégorie'**
  String get noContent;

  /// No description provided for @noEpg.
  ///
  /// In fr, this message translates to:
  /// **'Pas de programme disponible'**
  String get noEpg;

  /// No description provided for @upNext.
  ///
  /// In fr, this message translates to:
  /// **'À suivre'**
  String get upNext;

  /// No description provided for @backToLive.
  ///
  /// In fr, this message translates to:
  /// **'Revenir au direct'**
  String get backToLive;

  /// No description provided for @pauseTooLong.
  ///
  /// In fr, this message translates to:
  /// **'Pause longue : retour au direct'**
  String get pauseTooLong;

  /// No description provided for @currentList.
  ///
  /// In fr, this message translates to:
  /// **'Liste en cours'**
  String get currentList;

  /// No description provided for @liveBadge.
  ///
  /// In fr, this message translates to:
  /// **'DIRECT'**
  String get liveBadge;

  /// No description provided for @replayDays.
  ///
  /// In fr, this message translates to:
  /// **'Replay {days} j'**
  String replayDays(int days);

  /// No description provided for @play.
  ///
  /// In fr, this message translates to:
  /// **'Lire'**
  String get play;

  /// No description provided for @resumeAt.
  ///
  /// In fr, this message translates to:
  /// **'Reprendre à {time}'**
  String resumeAt(String time);

  /// No description provided for @restart.
  ///
  /// In fr, this message translates to:
  /// **'Recommencer'**
  String get restart;

  /// No description provided for @addFavorite.
  ///
  /// In fr, this message translates to:
  /// **'Ajouter aux favoris'**
  String get addFavorite;

  /// No description provided for @removeFavorite.
  ///
  /// In fr, this message translates to:
  /// **'Retirer des favoris'**
  String get removeFavorite;

  /// No description provided for @favoriteAdded.
  ///
  /// In fr, this message translates to:
  /// **'Ajouté aux favoris'**
  String get favoriteAdded;

  /// No description provided for @favoriteRemoved.
  ///
  /// In fr, this message translates to:
  /// **'Retiré des favoris'**
  String get favoriteRemoved;

  /// No description provided for @markWatched.
  ///
  /// In fr, this message translates to:
  /// **'Marquer comme vu'**
  String get markWatched;

  /// No description provided for @markUnwatched.
  ///
  /// In fr, this message translates to:
  /// **'Marquer comme non vu'**
  String get markUnwatched;

  /// No description provided for @season.
  ///
  /// In fr, this message translates to:
  /// **'Saison {number}'**
  String season(int number);

  /// No description provided for @episodeCode.
  ///
  /// In fr, this message translates to:
  /// **'S{season} É{episode}'**
  String episodeCode(int season, int episode);

  /// No description provided for @playEpisode.
  ///
  /// In fr, this message translates to:
  /// **'Lire S{season} É{episode}'**
  String playEpisode(int season, int episode);

  /// No description provided for @resumeEpisode.
  ///
  /// In fr, this message translates to:
  /// **'Reprendre S{season} É{episode}'**
  String resumeEpisode(int season, int episode);

  /// No description provided for @cast.
  ///
  /// In fr, this message translates to:
  /// **'Distribution'**
  String get cast;

  /// No description provided for @director.
  ///
  /// In fr, this message translates to:
  /// **'Réalisation'**
  String get director;

  /// No description provided for @genre.
  ///
  /// In fr, this message translates to:
  /// **'Genre'**
  String get genre;

  /// No description provided for @durationMinutes.
  ///
  /// In fr, this message translates to:
  /// **'{minutes} min'**
  String durationMinutes(int minutes);

  /// No description provided for @loadFailed.
  ///
  /// In fr, this message translates to:
  /// **'Impossible de charger les informations.'**
  String get loadFailed;

  /// No description provided for @noEpisodes.
  ///
  /// In fr, this message translates to:
  /// **'Aucun épisode disponible'**
  String get noEpisodes;

  /// No description provided for @errorStreamDead.
  ///
  /// In fr, this message translates to:
  /// **'Ce flux ne répond pas.'**
  String get errorStreamDead;

  /// No description provided for @errorAccessDenied.
  ///
  /// In fr, this message translates to:
  /// **'Accès refusé par le serveur.'**
  String get errorAccessDenied;

  /// No description provided for @errorTooManyConnections.
  ///
  /// In fr, this message translates to:
  /// **'Trop de connexions simultanées sur ce compte.'**
  String get errorTooManyConnections;

  /// No description provided for @errorNoNetwork.
  ///
  /// In fr, this message translates to:
  /// **'Pas de connexion réseau.'**
  String get errorNoNetwork;

  /// No description provided for @reconnecting.
  ///
  /// In fr, this message translates to:
  /// **'Reconnexion… ({attempt}/{max})'**
  String reconnecting(int attempt, int max);

  /// No description provided for @retry.
  ///
  /// In fr, this message translates to:
  /// **'Réessayer'**
  String get retry;

  /// No description provided for @tryVariant.
  ///
  /// In fr, this message translates to:
  /// **'Essayer {name}'**
  String tryVariant(String name);

  /// No description provided for @nextEpisodeIn.
  ///
  /// In fr, this message translates to:
  /// **'Épisode suivant dans {seconds} s'**
  String nextEpisodeIn(int seconds);

  /// No description provided for @playNow.
  ///
  /// In fr, this message translates to:
  /// **'Lire maintenant'**
  String get playNow;

  /// No description provided for @cancel.
  ///
  /// In fr, this message translates to:
  /// **'Annuler'**
  String get cancel;

  /// No description provided for @close.
  ///
  /// In fr, this message translates to:
  /// **'Fermer'**
  String get close;

  /// No description provided for @audioTrack.
  ///
  /// In fr, this message translates to:
  /// **'Audio'**
  String get audioTrack;

  /// No description provided for @subtitles.
  ///
  /// In fr, this message translates to:
  /// **'Sous-titres'**
  String get subtitles;

  /// No description provided for @tracksOff.
  ///
  /// In fr, this message translates to:
  /// **'Désactivés'**
  String get tracksOff;

  /// No description provided for @trackNumber.
  ///
  /// In fr, this message translates to:
  /// **'Piste {number}'**
  String trackNumber(int number);

  /// No description provided for @aspectRatio.
  ///
  /// In fr, this message translates to:
  /// **'Format d’image'**
  String get aspectRatio;

  /// No description provided for @aspectFit.
  ///
  /// In fr, this message translates to:
  /// **'Adapté'**
  String get aspectFit;

  /// No description provided for @aspectFill.
  ///
  /// In fr, this message translates to:
  /// **'Rempli'**
  String get aspectFill;

  /// No description provided for @aspectStretch.
  ///
  /// In fr, this message translates to:
  /// **'Étiré'**
  String get aspectStretch;

  /// No description provided for @aspect169.
  ///
  /// In fr, this message translates to:
  /// **'16:9'**
  String get aspect169;

  /// No description provided for @aspect43.
  ///
  /// In fr, this message translates to:
  /// **'4:3'**
  String get aspect43;

  /// No description provided for @openExternal.
  ///
  /// In fr, this message translates to:
  /// **'Lecteur externe'**
  String get openExternal;

  /// No description provided for @externalUnavailable.
  ///
  /// In fr, this message translates to:
  /// **'Aucun lecteur externe n’a pu ouvrir ce flux.'**
  String get externalUnavailable;

  /// No description provided for @channelList.
  ///
  /// In fr, this message translates to:
  /// **'Chaînes'**
  String get channelList;

  /// No description provided for @pause.
  ///
  /// In fr, this message translates to:
  /// **'Pause'**
  String get pause;

  /// No description provided for @back10.
  ///
  /// In fr, this message translates to:
  /// **'Reculer de 10 s'**
  String get back10;

  /// No description provided for @forward10.
  ///
  /// In fr, this message translates to:
  /// **'Avancer de 10 s'**
  String get forward10;

  /// No description provided for @previousChannel.
  ///
  /// In fr, this message translates to:
  /// **'Chaîne précédente'**
  String get previousChannel;

  /// No description provided for @mobileDataWarning.
  ///
  /// In fr, this message translates to:
  /// **'Vous êtes sur le réseau mobile. La lecture peut consommer beaucoup de données.'**
  String get mobileDataWarning;

  /// No description provided for @continueAnyway.
  ///
  /// In fr, this message translates to:
  /// **'Continuer'**
  String get continueAnyway;

  /// No description provided for @searchHint.
  ///
  /// In fr, this message translates to:
  /// **'Chaînes, films, séries…'**
  String get searchHint;

  /// No description provided for @searchMinChars.
  ///
  /// In fr, this message translates to:
  /// **'Tapez au moins 2 caractères'**
  String get searchMinChars;

  /// No description provided for @searchNoResult.
  ///
  /// In fr, this message translates to:
  /// **'Aucun résultat'**
  String get searchNoResult;

  /// No description provided for @channels.
  ///
  /// In fr, this message translates to:
  /// **'Chaînes'**
  String get channels;

  /// No description provided for @movies.
  ///
  /// In fr, this message translates to:
  /// **'Films'**
  String get movies;

  /// No description provided for @series.
  ///
  /// In fr, this message translates to:
  /// **'Séries'**
  String get series;

  /// No description provided for @accounts.
  ///
  /// In fr, this message translates to:
  /// **'Comptes'**
  String get accounts;

  /// No description provided for @addAccount.
  ///
  /// In fr, this message translates to:
  /// **'Ajouter un compte'**
  String get addAccount;

  /// No description provided for @refresh.
  ///
  /// In fr, this message translates to:
  /// **'Actualiser'**
  String get refresh;

  /// No description provided for @lastSync.
  ///
  /// In fr, this message translates to:
  /// **'Dernière actualisation : {date}'**
  String lastSync(String date);

  /// No description provided for @never.
  ///
  /// In fr, this message translates to:
  /// **'jamais'**
  String get never;

  /// No description provided for @editAccount.
  ///
  /// In fr, this message translates to:
  /// **'Modifier'**
  String get editAccount;

  /// No description provided for @save.
  ///
  /// In fr, this message translates to:
  /// **'Enregistrer'**
  String get save;

  /// No description provided for @deleteAccount.
  ///
  /// In fr, this message translates to:
  /// **'Supprimer le compte'**
  String get deleteAccount;

  /// No description provided for @deleteAccountConfirm.
  ///
  /// In fr, this message translates to:
  /// **'Supprimer « {name} » et tout son catalogue ?'**
  String deleteAccountConfirm(String name);

  /// No description provided for @delete.
  ///
  /// In fr, this message translates to:
  /// **'Supprimer'**
  String get delete;

  /// No description provided for @expiresOn.
  ///
  /// In fr, this message translates to:
  /// **'Expire le {date}'**
  String expiresOn(String date);

  /// No description provided for @noExpiry.
  ///
  /// In fr, this message translates to:
  /// **'Sans date d’expiration'**
  String get noExpiry;

  /// No description provided for @connections.
  ///
  /// In fr, this message translates to:
  /// **'Connexions : {active} sur {max}'**
  String connections(String active, String max);

  /// No description provided for @accountStatus.
  ///
  /// In fr, this message translates to:
  /// **'Statut : {status}'**
  String accountStatus(String status);

  /// No description provided for @skippedEntries.
  ///
  /// In fr, this message translates to:
  /// **'{count, plural, =1{1 entrée invalide ignorée} other{{count} entrées invalides ignorées}}'**
  String skippedEntries(int count);

  /// No description provided for @activeAccount.
  ///
  /// In fr, this message translates to:
  /// **'Compte actif'**
  String get activeAccount;

  /// No description provided for @switchAccount.
  ///
  /// In fr, this message translates to:
  /// **'Utiliser ce compte'**
  String get switchAccount;

  /// No description provided for @autoRefresh.
  ///
  /// In fr, this message translates to:
  /// **'Actualisation automatique'**
  String get autoRefresh;

  /// No description provided for @everyHours.
  ///
  /// In fr, this message translates to:
  /// **'Toutes les {hours} h'**
  String everyHours(int hours);

  /// No description provided for @disabled.
  ///
  /// In fr, this message translates to:
  /// **'Désactivée'**
  String get disabled;

  /// No description provided for @language.
  ///
  /// In fr, this message translates to:
  /// **'Langue'**
  String get language;

  /// No description provided for @languageSystem.
  ///
  /// In fr, this message translates to:
  /// **'Langue du système'**
  String get languageSystem;

  /// No description provided for @theme.
  ///
  /// In fr, this message translates to:
  /// **'Thème'**
  String get theme;

  /// No description provided for @themeDark.
  ///
  /// In fr, this message translates to:
  /// **'Sombre'**
  String get themeDark;

  /// No description provided for @themeLight.
  ///
  /// In fr, this message translates to:
  /// **'Clair'**
  String get themeLight;

  /// No description provided for @playback.
  ///
  /// In fr, this message translates to:
  /// **'Lecture'**
  String get playback;

  /// No description provided for @dataSaver.
  ///
  /// In fr, this message translates to:
  /// **'Économie de données'**
  String get dataSaver;

  /// No description provided for @dataSaverHint.
  ///
  /// In fr, this message translates to:
  /// **'Affiches et chaînes plus légères, pour une connexion lente'**
  String get dataSaverHint;

  /// No description provided for @slowConnection.
  ///
  /// In fr, this message translates to:
  /// **'Connexion lente. Passer en :'**
  String get slowConnection;

  /// No description provided for @hardwareDecoding.
  ///
  /// In fr, this message translates to:
  /// **'Décodage matériel'**
  String get hardwareDecoding;

  /// No description provided for @directVideo.
  ///
  /// In fr, this message translates to:
  /// **'Affichage vidéo direct'**
  String get directVideo;

  /// No description provided for @directVideoHint.
  ///
  /// In fr, this message translates to:
  /// **'Plus fluide sur la plupart des télés. À désactiver si l’image est noire ou déformée.'**
  String get directVideoHint;

  /// No description provided for @videoFps.
  ///
  /// In fr, this message translates to:
  /// **'{fps} images/s'**
  String videoFps(int fps);

  /// No description provided for @videoDirect.
  ///
  /// In fr, this message translates to:
  /// **'affichage direct'**
  String get videoDirect;

  /// No description provided for @videoHardware.
  ///
  /// In fr, this message translates to:
  /// **'décodage matériel'**
  String get videoHardware;

  /// No description provided for @videoSoftware.
  ///
  /// In fr, this message translates to:
  /// **'décodage logiciel'**
  String get videoSoftware;

  /// No description provided for @videoDropped.
  ///
  /// In fr, this message translates to:
  /// **'{count, plural, =0{aucune image perdue} one{1 image perdue} other{{count} images perdues}}'**
  String videoDropped(int count);

  /// No description provided for @warnMobileData.
  ///
  /// In fr, this message translates to:
  /// **'Avertir avant de lire en réseau mobile'**
  String get warnMobileData;

  /// No description provided for @history.
  ///
  /// In fr, this message translates to:
  /// **'Historique'**
  String get history;

  /// No description provided for @emptyHistory.
  ///
  /// In fr, this message translates to:
  /// **'Rien de regardé pour l’instant'**
  String get emptyHistory;

  /// No description provided for @emptyFavorites.
  ///
  /// In fr, this message translates to:
  /// **'Aucun favori. Appui long sur un élément pour l’ajouter.'**
  String get emptyFavorites;

  /// No description provided for @clearHistory.
  ///
  /// In fr, this message translates to:
  /// **'Effacer l’historique'**
  String get clearHistory;

  /// No description provided for @clearHistoryConfirm.
  ///
  /// In fr, this message translates to:
  /// **'Effacer tout l’historique de ce profil ?'**
  String get clearHistoryConfirm;

  /// No description provided for @removeEntry.
  ///
  /// In fr, this message translates to:
  /// **'Retirer'**
  String get removeEntry;

  /// No description provided for @about.
  ///
  /// In fr, this message translates to:
  /// **'À propos'**
  String get about;

  /// No description provided for @screenDrawn.
  ///
  /// In fr, this message translates to:
  /// **'Application dessinée en {size}'**
  String screenDrawn(String size);

  /// No description provided for @screenOfTv.
  ///
  /// In fr, this message translates to:
  /// **'Écran : {panel} · système : {system} · {abi}'**
  String screenOfTv(String panel, String system, String abi);

  /// No description provided for @legal.
  ///
  /// In fr, this message translates to:
  /// **'Mentions légales'**
  String get legal;

  /// No description provided for @legalText.
  ///
  /// In fr, this message translates to:
  /// **'IPTV Reader est un lecteur multimédia. Il ne fournit, ne vend et n’héberge aucun contenu, abonnement ou liste de chaînes. Vous êtes responsable des sources que vous y ajoutez et de leur légalité.'**
  String get legalText;

  /// No description provided for @licenses.
  ///
  /// In fr, this message translates to:
  /// **'Licences'**
  String get licenses;

  /// No description provided for @version.
  ///
  /// In fr, this message translates to:
  /// **'Version {version}'**
  String version(String version);

  /// No description provided for @parentalControl.
  ///
  /// In fr, this message translates to:
  /// **'Contrôle parental'**
  String get parentalControl;

  /// No description provided for @setPin.
  ///
  /// In fr, this message translates to:
  /// **'Définir un code PIN'**
  String get setPin;

  /// No description provided for @changePin.
  ///
  /// In fr, this message translates to:
  /// **'Changer le code PIN'**
  String get changePin;

  /// No description provided for @removePin.
  ///
  /// In fr, this message translates to:
  /// **'Supprimer le code PIN'**
  String get removePin;

  /// No description provided for @enterPin.
  ///
  /// In fr, this message translates to:
  /// **'Saisissez le code PIN'**
  String get enterPin;

  /// No description provided for @newPin.
  ///
  /// In fr, this message translates to:
  /// **'Nouveau code PIN (4 chiffres)'**
  String get newPin;

  /// No description provided for @confirmPin.
  ///
  /// In fr, this message translates to:
  /// **'Confirmez le code PIN'**
  String get confirmPin;

  /// No description provided for @pinMismatch.
  ///
  /// In fr, this message translates to:
  /// **'Les deux codes ne correspondent pas.'**
  String get pinMismatch;

  /// No description provided for @pinWrong.
  ///
  /// In fr, this message translates to:
  /// **'{attempts, plural, =1{Code incorrect. Encore 1 essai.} other{Code incorrect. Encore {attempts} essais.}}'**
  String pinWrong(int attempts);

  /// No description provided for @pinBlocked.
  ///
  /// In fr, this message translates to:
  /// **'Trop d’essais. Réessayez dans {minutes} min.'**
  String pinBlocked(int minutes);

  /// No description provided for @forgotPin.
  ///
  /// In fr, this message translates to:
  /// **'Code oublié ?'**
  String get forgotPin;

  /// No description provided for @forgotPinHelp.
  ///
  /// In fr, this message translates to:
  /// **'Saisissez le mot de passe ou le lien M3U de l’un de vos comptes pour supprimer le code.'**
  String get forgotPinHelp;

  /// No description provided for @resetPin.
  ///
  /// In fr, this message translates to:
  /// **'Réinitialiser'**
  String get resetPin;

  /// No description provided for @resetFailed.
  ///
  /// In fr, this message translates to:
  /// **'Ce mot de passe ne correspond à aucun compte.'**
  String get resetFailed;

  /// No description provided for @pinRemoved.
  ///
  /// In fr, this message translates to:
  /// **'Code PIN supprimé'**
  String get pinRemoved;

  /// No description provided for @pinSaved.
  ///
  /// In fr, this message translates to:
  /// **'Code PIN enregistré'**
  String get pinSaved;

  /// No description provided for @unlockContent.
  ///
  /// In fr, this message translates to:
  /// **'Déverrouiller les contenus'**
  String get unlockContent;

  /// No description provided for @lockAgain.
  ///
  /// In fr, this message translates to:
  /// **'Reverrouiller les contenus'**
  String get lockAgain;

  /// No description provided for @contentUnlocked.
  ///
  /// In fr, this message translates to:
  /// **'Contenus déverrouillés jusqu’à la fermeture de l’application'**
  String get contentUnlocked;

  /// No description provided for @manageCategories.
  ///
  /// In fr, this message translates to:
  /// **'Catégories masquées et verrouillées'**
  String get manageCategories;

  /// No description provided for @hiddenLabel.
  ///
  /// In fr, this message translates to:
  /// **'Masquée'**
  String get hiddenLabel;

  /// No description provided for @lockedLabel.
  ///
  /// In fr, this message translates to:
  /// **'Verrouillée'**
  String get lockedLabel;

  /// No description provided for @pinNeededFirst.
  ///
  /// In fr, this message translates to:
  /// **'Définissez d’abord un code PIN pour verrouiller des contenus.'**
  String get pinNeededFirst;

  /// No description provided for @lockedCategory.
  ///
  /// In fr, this message translates to:
  /// **'Catégorie verrouillée'**
  String get lockedCategory;

  /// No description provided for @digitKey.
  ///
  /// In fr, this message translates to:
  /// **'Chiffre {digit}'**
  String digitKey(int digit);

  /// No description provided for @eraseKey.
  ///
  /// In fr, this message translates to:
  /// **'Effacer'**
  String get eraseKey;

  /// No description provided for @whoIsWatching.
  ///
  /// In fr, this message translates to:
  /// **'Qui regarde ?'**
  String get whoIsWatching;

  /// No description provided for @addProfile.
  ///
  /// In fr, this message translates to:
  /// **'Ajouter un profil'**
  String get addProfile;

  /// No description provided for @editProfile.
  ///
  /// In fr, this message translates to:
  /// **'Modifier le profil'**
  String get editProfile;

  /// No description provided for @deleteProfile.
  ///
  /// In fr, this message translates to:
  /// **'Supprimer le profil'**
  String get deleteProfile;

  /// No description provided for @deleteProfileConfirm.
  ///
  /// In fr, this message translates to:
  /// **'Supprimer le profil « {name} », ses favoris et son historique ?'**
  String deleteProfileConfirm(String name);

  /// No description provided for @profileName.
  ///
  /// In fr, this message translates to:
  /// **'Nom du profil'**
  String get profileName;

  /// No description provided for @avatar.
  ///
  /// In fr, this message translates to:
  /// **'Avatar'**
  String get avatar;

  /// No description provided for @profiles.
  ///
  /// In fr, this message translates to:
  /// **'Profils'**
  String get profiles;

  /// No description provided for @switchProfile.
  ///
  /// In fr, this message translates to:
  /// **'Changer de profil'**
  String get switchProfile;

  /// No description provided for @programmeInfo.
  ///
  /// In fr, this message translates to:
  /// **'Programme'**
  String get programmeInfo;

  /// No description provided for @seasonCount.
  ///
  /// In fr, this message translates to:
  /// **'{count, plural, =1{1 saison} other{{count} saisons}}'**
  String seasonCount(int count);

  /// No description provided for @episodeNumber.
  ///
  /// In fr, this message translates to:
  /// **'Épisode {number}'**
  String episodeNumber(int number);

  /// No description provided for @general.
  ///
  /// In fr, this message translates to:
  /// **'Général'**
  String get general;

  /// No description provided for @readLegal.
  ///
  /// In fr, this message translates to:
  /// **'Lire les mentions légales'**
  String get readLegal;

  /// No description provided for @searchResultCount.
  ///
  /// In fr, this message translates to:
  /// **'{count, plural, =1{1 résultat} other{{count} résultats}}'**
  String searchResultCount(int count);

  /// No description provided for @chooseCategory.
  ///
  /// In fr, this message translates to:
  /// **'Choisir une catégorie'**
  String get chooseCategory;

  /// No description provided for @filterCategories.
  ///
  /// In fr, this message translates to:
  /// **'Filtrer les catégories'**
  String get filterCategories;

  /// No description provided for @allTags.
  ///
  /// In fr, this message translates to:
  /// **'Toutes'**
  String get allTags;

  /// No description provided for @linkedDevices.
  ///
  /// In fr, this message translates to:
  /// **'Appareils liés'**
  String get linkedDevices;

  /// No description provided for @linkWithPhone.
  ///
  /// In fr, this message translates to:
  /// **'Se connecter avec le téléphone'**
  String get linkWithPhone;

  /// No description provided for @linkScan.
  ///
  /// In fr, this message translates to:
  /// **'Scanner le QR code d’un PC ou d’une télé'**
  String get linkScan;

  /// No description provided for @linkExplain.
  ///
  /// In fr, this message translates to:
  /// **'Comptes, profils, favoris et reprise partagés entre vos appareils'**
  String get linkExplain;

  /// No description provided for @linkActive.
  ///
  /// In fr, this message translates to:
  /// **'Lié, se synchronise quand le téléphone est sur le même Wi-Fi'**
  String get linkActive;

  /// No description provided for @linkRemove.
  ///
  /// In fr, this message translates to:
  /// **'Délier'**
  String get linkRemove;

  /// No description provided for @linkRemoveConfirm.
  ///
  /// In fr, this message translates to:
  /// **'Délier « {name} » ? Les données déjà partagées restent sur les deux appareils.'**
  String linkRemoveConfirm(String name);

  /// No description provided for @linkStep1.
  ///
  /// In fr, this message translates to:
  /// **'Ouvrez IPTV Reader sur votre téléphone, connecté au même Wi-Fi.'**
  String get linkStep1;

  /// No description provided for @linkStep2.
  ///
  /// In fr, this message translates to:
  /// **'Allez dans Réglages > Appareils liés > Scanner le QR code.'**
  String get linkStep2;

  /// No description provided for @linkStep3.
  ///
  /// In fr, this message translates to:
  /// **'Visez ce code : vos comptes et favoris arrivent ici.'**
  String get linkStep3;

  /// No description provided for @linkFirewall.
  ///
  /// In fr, this message translates to:
  /// **'Si Windows demande une autorisation réseau, choisissez Autoriser.'**
  String get linkFirewall;

  /// No description provided for @linkValidFor.
  ///
  /// In fr, this message translates to:
  /// **'Code valable encore {time}'**
  String linkValidFor(String time);

  /// No description provided for @linkExpired.
  ///
  /// In fr, this message translates to:
  /// **'Ce code a expiré.'**
  String get linkExpired;

  /// No description provided for @linkNewCode.
  ///
  /// In fr, this message translates to:
  /// **'Nouveau code'**
  String get linkNewCode;

  /// No description provided for @linkDone.
  ///
  /// In fr, this message translates to:
  /// **'« {name} » est lié'**
  String linkDone(String name);

  /// No description provided for @linkDoneDetail.
  ///
  /// In fr, this message translates to:
  /// **'Les chaînes se chargent en arrière-plan.'**
  String get linkDoneDetail;

  /// No description provided for @linkScanTitle.
  ///
  /// In fr, this message translates to:
  /// **'Scanner le QR code'**
  String get linkScanTitle;

  /// No description provided for @linkScanHint.
  ///
  /// In fr, this message translates to:
  /// **'Visez le QR code affiché par IPTV Reader sur le PC ou la télé.'**
  String get linkScanHint;

  /// No description provided for @linkConfirm.
  ///
  /// In fr, this message translates to:
  /// **'Lier « {name} » ? Vos comptes IPTV, avec leurs mots de passe, seront partagés avec cet appareil.'**
  String linkConfirm(String name);

  /// No description provided for @linkConfirmAction.
  ///
  /// In fr, this message translates to:
  /// **'Lier'**
  String get linkConfirmAction;

  /// No description provided for @linkInProgress.
  ///
  /// In fr, this message translates to:
  /// **'Liaison en cours…'**
  String get linkInProgress;

  /// No description provided for @linkErrorUnreachable.
  ///
  /// In fr, this message translates to:
  /// **'Appareil introuvable. Vérifiez que les deux appareils sont sur le même Wi-Fi et que le pare-feu autorise IPTV Reader.'**
  String get linkErrorUnreachable;

  /// No description provided for @linkErrorInvalid.
  ///
  /// In fr, this message translates to:
  /// **'La liaison a échoué. Affichez un nouveau code et réessayez.'**
  String get linkErrorInvalid;

  /// No description provided for @linkNoNetwork.
  ///
  /// In fr, this message translates to:
  /// **'Aucun réseau local. Connectez cet appareil au Wi-Fi ou au câble réseau.'**
  String get linkNoNetwork;

  /// No description provided for @linkCameraDenied.
  ///
  /// In fr, this message translates to:
  /// **'L’appareil photo n’est pas disponible. Autorisez-le pour IPTV Reader dans les réglages du téléphone.'**
  String get linkCameraDenied;

  /// No description provided for @linkCodeFound.
  ///
  /// In fr, this message translates to:
  /// **'QR code détecté'**
  String get linkCodeFound;

  /// No description provided for @linkCodeForeign.
  ///
  /// In fr, this message translates to:
  /// **'Ce QR code ne vient pas d’IPTV Reader.'**
  String get linkCodeForeign;

  /// No description provided for @nowPlaying.
  ///
  /// In fr, this message translates to:
  /// **'En cours de lecture'**
  String get nowPlaying;

  /// No description provided for @closePlayer.
  ///
  /// In fr, this message translates to:
  /// **'Fermer le lecteur'**
  String get closePlayer;

  /// No description provided for @fullscreen.
  ///
  /// In fr, this message translates to:
  /// **'Plein écran'**
  String get fullscreen;

  /// No description provided for @exitFullscreen.
  ///
  /// In fr, this message translates to:
  /// **'Quitter le plein écran'**
  String get exitFullscreen;

  /// No description provided for @playbackSpeed.
  ///
  /// In fr, this message translates to:
  /// **'Vitesse de lecture'**
  String get playbackSpeed;

  /// No description provided for @episodes.
  ///
  /// In fr, this message translates to:
  /// **'Épisodes'**
  String get episodes;

  /// No description provided for @gridView.
  ///
  /// In fr, this message translates to:
  /// **'Affichage en grille'**
  String get gridView;

  /// No description provided for @listView.
  ///
  /// In fr, this message translates to:
  /// **'Affichage en liste'**
  String get listView;

  /// No description provided for @previousEpisode.
  ///
  /// In fr, this message translates to:
  /// **'Épisode précédent'**
  String get previousEpisode;

  /// No description provided for @nextEpisode.
  ///
  /// In fr, this message translates to:
  /// **'Épisode suivant'**
  String get nextEpisode;

  /// No description provided for @nextChannel.
  ///
  /// In fr, this message translates to:
  /// **'Chaîne suivante'**
  String get nextChannel;

  /// No description provided for @louder.
  ///
  /// In fr, this message translates to:
  /// **'Renforcer le son'**
  String get louder;

  /// No description provided for @mute.
  ///
  /// In fr, this message translates to:
  /// **'Couper le son'**
  String get mute;

  /// No description provided for @unmute.
  ///
  /// In fr, this message translates to:
  /// **'Rétablir le son'**
  String get unmute;

  /// No description provided for @everywhere.
  ///
  /// In fr, this message translates to:
  /// **'Tout'**
  String get everywhere;

  /// No description provided for @back.
  ///
  /// In fr, this message translates to:
  /// **'Retour'**
  String get back;

  /// No description provided for @chooseChannel.
  ///
  /// In fr, this message translates to:
  /// **'Choisissez une chaîne'**
  String get chooseChannel;

  /// No description provided for @movieCategories.
  ///
  /// In fr, this message translates to:
  /// **'Catégories de films'**
  String get movieCategories;

  /// No description provided for @seriesCategories.
  ///
  /// In fr, this message translates to:
  /// **'Catégories de séries'**
  String get seriesCategories;

  /// No description provided for @liveCategories.
  ///
  /// In fr, this message translates to:
  /// **'Catégories de chaînes'**
  String get liveCategories;

  /// No description provided for @episodeCount.
  ///
  /// In fr, this message translates to:
  /// **'{count, plural, =1{1 épisode} other{{count} épisodes}}'**
  String episodeCount(int count);

  /// No description provided for @multiView.
  ///
  /// In fr, this message translates to:
  /// **'Multi-écran'**
  String get multiView;

  /// No description provided for @addChannel.
  ///
  /// In fr, this message translates to:
  /// **'Ajouter une chaîne'**
  String get addChannel;

  /// No description provided for @searchChannel.
  ///
  /// In fr, this message translates to:
  /// **'Rechercher une chaîne'**
  String get searchChannel;

  /// No description provided for @changeChannel.
  ///
  /// In fr, this message translates to:
  /// **'Changer de chaîne'**
  String get changeChannel;

  /// No description provided for @enlarge.
  ///
  /// In fr, this message translates to:
  /// **'Agrandir'**
  String get enlarge;

  /// No description provided for @showAllScreens.
  ///
  /// In fr, this message translates to:
  /// **'Revenir à tous les écrans'**
  String get showAllScreens;

  /// No description provided for @removeScreen.
  ///
  /// In fr, this message translates to:
  /// **'Retirer cet écran'**
  String get removeScreen;

  /// No description provided for @lighterQuality.
  ///
  /// In fr, this message translates to:
  /// **'Passer en qualité légère'**
  String get lighterQuality;

  /// No description provided for @multiLimit.
  ///
  /// In fr, this message translates to:
  /// **'{count, plural, =1{Votre abonnement annonce une seule lecture à la fois. Vous pouvez essayer d’en ajouter, mais le fournisseur risque de tout couper, y compris la chaîne en cours.} other{Votre abonnement annonce {count} lectures à la fois. Au-delà, le fournisseur risque de tout couper, y compris les chaînes en cours.}}'**
  String multiLimit(int count);

  /// No description provided for @tryAnyway.
  ///
  /// In fr, this message translates to:
  /// **'Essayer quand même'**
  String get tryAnyway;

  /// No description provided for @download.
  ///
  /// In fr, this message translates to:
  /// **'Télécharger'**
  String get download;

  /// No description provided for @downloads.
  ///
  /// In fr, this message translates to:
  /// **'Téléchargements'**
  String get downloads;

  /// No description provided for @downloadNotice.
  ///
  /// In fr, this message translates to:
  /// **'Vous ne pouvez télécharger que ce que votre fournisseur vous autorise à conserver. Les fichiers restent dans l’application, pour les regarder sans connexion.'**
  String get downloadNotice;

  /// No description provided for @downloadAdded.
  ///
  /// In fr, this message translates to:
  /// **'Ajouté aux téléchargements'**
  String get downloadAdded;

  /// No description provided for @downloadQueued.
  ///
  /// In fr, this message translates to:
  /// **'En attente'**
  String get downloadQueued;

  /// No description provided for @downloadHeld.
  ///
  /// In fr, this message translates to:
  /// **'Reprend après la lecture en cours'**
  String get downloadHeld;

  /// No description provided for @downloadRunning.
  ///
  /// In fr, this message translates to:
  /// **'Téléchargement…'**
  String get downloadRunning;

  /// No description provided for @downloadPercent.
  ///
  /// In fr, this message translates to:
  /// **'Téléchargement {percent} %'**
  String downloadPercent(int percent);

  /// No description provided for @downloadPaused.
  ///
  /// In fr, this message translates to:
  /// **'En pause'**
  String get downloadPaused;

  /// No description provided for @downloadDone.
  ///
  /// In fr, this message translates to:
  /// **'Téléchargé'**
  String get downloadDone;

  /// No description provided for @downloadRefused.
  ///
  /// In fr, this message translates to:
  /// **'Le fournisseur refuse le téléchargement.'**
  String get downloadRefused;

  /// No description provided for @downloadNoSpace.
  ///
  /// In fr, this message translates to:
  /// **'Espace insuffisant sur l’appareil.'**
  String get downloadNoSpace;

  /// No description provided for @downloadNotAFile.
  ///
  /// In fr, this message translates to:
  /// **'Ce contenu ne peut pas être téléchargé.'**
  String get downloadNotAFile;

  /// No description provided for @downloadMissing.
  ///
  /// In fr, this message translates to:
  /// **'Fichier introuvable.'**
  String get downloadMissing;

  /// No description provided for @downloadCut.
  ///
  /// In fr, this message translates to:
  /// **'Connexion interrompue.'**
  String get downloadCut;

  /// No description provided for @downloadPause.
  ///
  /// In fr, this message translates to:
  /// **'Mettre en pause'**
  String get downloadPause;

  /// No description provided for @downloadResume.
  ///
  /// In fr, this message translates to:
  /// **'Reprendre le téléchargement'**
  String get downloadResume;

  /// No description provided for @downloadCancel.
  ///
  /// In fr, this message translates to:
  /// **'Annuler le téléchargement'**
  String get downloadCancel;

  /// No description provided for @downloadDelete.
  ///
  /// In fr, this message translates to:
  /// **'Supprimer le fichier'**
  String get downloadDelete;

  /// No description provided for @downloadDeleteConfirm.
  ///
  /// In fr, this message translates to:
  /// **'Supprimer « {title} » de cet appareil ?'**
  String downloadDeleteConfirm(String title);

  /// No description provided for @emptyDownloads.
  ///
  /// In fr, this message translates to:
  /// **'Aucun téléchargement. Ouvrez un film ou un épisode pour le garder sur cet appareil.'**
  String get emptyDownloads;

  /// No description provided for @downloadUsed.
  ///
  /// In fr, this message translates to:
  /// **'{used} utilisés'**
  String downloadUsed(String used);

  /// No description provided for @downloadSpace.
  ///
  /// In fr, this message translates to:
  /// **'{used} utilisés, {free} libres sur l’appareil'**
  String downloadSpace(String used, String free);

  /// No description provided for @sizeGb.
  ///
  /// In fr, this message translates to:
  /// **'{value} Go'**
  String sizeGb(double value);

  /// No description provided for @sizeMb.
  ///
  /// In fr, this message translates to:
  /// **'{value} Mo'**
  String sizeMb(int value);

  /// No description provided for @reminders.
  ///
  /// In fr, this message translates to:
  /// **'Rappels'**
  String get reminders;

  /// No description provided for @reminderSet.
  ///
  /// In fr, this message translates to:
  /// **'Me le rappeler'**
  String get reminderSet;

  /// No description provided for @reminderRemove.
  ///
  /// In fr, this message translates to:
  /// **'Retirer le rappel'**
  String get reminderRemove;

  /// No description provided for @reminderAdded.
  ///
  /// In fr, this message translates to:
  /// **'Vous serez prévenu au début du programme'**
  String get reminderAdded;

  /// No description provided for @reminderRemoved.
  ///
  /// In fr, this message translates to:
  /// **'Rappel retiré'**
  String get reminderRemoved;

  /// No description provided for @reminderNoNotification.
  ///
  /// In fr, this message translates to:
  /// **'Rappel ajouté, visible seulement si l’application est ouverte : les notifications sont désactivées.'**
  String get reminderNoNotification;

  /// No description provided for @reminderDue.
  ///
  /// In fr, this message translates to:
  /// **'« {title} » commence'**
  String reminderDue(String title);

  /// No description provided for @watch.
  ///
  /// In fr, this message translates to:
  /// **'Regarder'**
  String get watch;

  /// No description provided for @pip.
  ///
  /// In fr, this message translates to:
  /// **'Image dans l’image'**
  String get pip;

  /// No description provided for @pipLeave.
  ///
  /// In fr, this message translates to:
  /// **'Revenir à la fenêtre normale'**
  String get pipLeave;

  /// No description provided for @pipUnavailable.
  ///
  /// In fr, this message translates to:
  /// **'L’image dans l’image n’est pas disponible sur cet appareil.'**
  String get pipUnavailable;

  /// No description provided for @record.
  ///
  /// In fr, this message translates to:
  /// **'Enregistrer'**
  String get record;

  /// No description provided for @recordStop.
  ///
  /// In fr, this message translates to:
  /// **'Arrêter l’enregistrement'**
  String get recordStop;

  /// No description provided for @recordSaved.
  ///
  /// In fr, this message translates to:
  /// **'Enregistrement : {path}'**
  String recordSaved(String path);

  /// No description provided for @recordUnsupported.
  ///
  /// In fr, this message translates to:
  /// **'Cette chaîne ne peut pas être enregistrée.'**
  String get recordUnsupported;

  /// No description provided for @recordCut.
  ///
  /// In fr, this message translates to:
  /// **'La chaîne s’est interrompue, l’enregistrement est arrêté.'**
  String get recordCut;

  /// No description provided for @recordDisk.
  ///
  /// In fr, this message translates to:
  /// **'Impossible d’écrire dans le dossier d’enregistrement.'**
  String get recordDisk;

  /// No description provided for @recordFolder.
  ///
  /// In fr, this message translates to:
  /// **'Dossier des enregistrements'**
  String get recordFolder;

  /// No description provided for @hideChannel.
  ///
  /// In fr, this message translates to:
  /// **'Masquer la chaîne'**
  String get hideChannel;

  /// No description provided for @channelHidden.
  ///
  /// In fr, this message translates to:
  /// **'Chaîne masquée. Pour la retrouver : Réglages > Contrôle parental.'**
  String get channelHidden;

  /// No description provided for @hiddenChannels.
  ///
  /// In fr, this message translates to:
  /// **'Chaînes masquées'**
  String get hiddenChannels;

  /// No description provided for @noHiddenChannels.
  ///
  /// In fr, this message translates to:
  /// **'Aucune chaîne masquée'**
  String get noHiddenChannels;

  /// No description provided for @showAgain.
  ///
  /// In fr, this message translates to:
  /// **'Réafficher'**
  String get showAgain;

  /// No description provided for @editAccountTitle.
  ///
  /// In fr, this message translates to:
  /// **'Modifier le compte'**
  String get editAccountTitle;

  /// No description provided for @accountFromFile.
  ///
  /// In fr, this message translates to:
  /// **'Cette liste vient d’un fichier de cet appareil. Ouvrez de nouveau le fichier pour l’actualiser.'**
  String get accountFromFile;

  /// No description provided for @fileOpening.
  ///
  /// In fr, this message translates to:
  /// **'Ajout de la liste…'**
  String get fileOpening;

  /// No description provided for @fileAdded.
  ///
  /// In fr, this message translates to:
  /// **'Liste ajoutée'**
  String get fileAdded;

  /// No description provided for @alwaysOnTop.
  ///
  /// In fr, this message translates to:
  /// **'Toujours au premier plan'**
  String get alwaysOnTop;

  /// No description provided for @clearCache.
  ///
  /// In fr, this message translates to:
  /// **'Vider le cache des images'**
  String get clearCache;

  /// No description provided for @cacheSize.
  ///
  /// In fr, this message translates to:
  /// **'{size} utilisés'**
  String cacheSize(String size);

  /// No description provided for @cacheCleared.
  ///
  /// In fr, this message translates to:
  /// **'Cache vidé'**
  String get cacheCleared;

  /// No description provided for @buffer.
  ///
  /// In fr, this message translates to:
  /// **'Mémoire tampon'**
  String get buffer;

  /// No description provided for @bufferNormal.
  ///
  /// In fr, this message translates to:
  /// **'Normale'**
  String get bufferNormal;

  /// No description provided for @bufferLow.
  ///
  /// In fr, this message translates to:
  /// **'Réduite, démarre plus vite'**
  String get bufferLow;

  /// No description provided for @bufferHigh.
  ///
  /// In fr, this message translates to:
  /// **'Grande, pour une connexion irrégulière'**
  String get bufferHigh;

  /// No description provided for @preferredAudio.
  ///
  /// In fr, this message translates to:
  /// **'Langue audio préférée'**
  String get preferredAudio;

  /// No description provided for @preferredSubtitles.
  ///
  /// In fr, this message translates to:
  /// **'Sous-titres préférés'**
  String get preferredSubtitles;

  /// No description provided for @languageOfStream.
  ///
  /// In fr, this message translates to:
  /// **'Celle du flux'**
  String get languageOfStream;

  /// No description provided for @tvPointer.
  ///
  /// In fr, this message translates to:
  /// **'Souris à l’écran'**
  String get tvPointer;

  /// No description provided for @tvPointerHint.
  ///
  /// In fr, this message translates to:
  /// **'Les flèches de la télécommande déplacent un pointeur, OK clique.'**
  String get tvPointerHint;

  /// No description provided for @tvPointerStart.
  ///
  /// In fr, this message translates to:
  /// **'Utiliser une souris à l’écran'**
  String get tvPointerStart;

  /// No description provided for @tvPointerStop.
  ///
  /// In fr, this message translates to:
  /// **'Revenir aux flèches'**
  String get tvPointerStop;

  /// No description provided for @tvPointerOn.
  ///
  /// In fr, this message translates to:
  /// **'Les flèches déplacent la souris, OK clique, un bord fait défiler.\nTouche Menu ou bouton souris pour revenir aux flèches.'**
  String get tvPointerOn;

  /// No description provided for @catalogFailed.
  ///
  /// In fr, this message translates to:
  /// **'Le catalogue n’a pas pu être chargé.'**
  String get catalogFailed;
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
      <String>['en', 'fr'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AppLocalizationsEn();
    case 'fr':
      return AppLocalizationsFr();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
