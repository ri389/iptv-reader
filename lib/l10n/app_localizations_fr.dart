// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for French (`fr`).
class AppLocalizationsFr extends AppLocalizations {
  AppLocalizationsFr([String locale = 'fr']) : super(locale);

  @override
  String get appTitle => 'IPTV Reader';

  @override
  String get welcomeTitle => 'Bienvenue';

  @override
  String get welcomeSubtitle =>
      'Ajoutez le compte IPTV que vous possédez déjà.';

  @override
  String get addAccountTitle => 'Ajouter un compte';

  @override
  String get tabXtream => 'Xtream Codes';

  @override
  String get tabM3u => 'Lien M3U';

  @override
  String get fieldAccountName => 'Nom du compte (facultatif)';

  @override
  String get fieldServer => 'Adresse du serveur';

  @override
  String get fieldServerHint => 'http://exemple.com:8080';

  @override
  String get fieldUsername => 'Identifiant';

  @override
  String get fieldPassword => 'Mot de passe';

  @override
  String get fieldM3uUrl => 'Lien M3U ou M3U8';

  @override
  String get fieldUserAgent => 'User-Agent (facultatif)';

  @override
  String get fieldRequired => 'Champ obligatoire';

  @override
  String get connect => 'Se connecter';

  @override
  String get checking => 'Vérification…';

  @override
  String importing(int percent) {
    return 'Import du catalogue… $percent %';
  }

  @override
  String get httpWarning =>
      'Connexion non chiffrée (HTTP) : vos identifiants circulent en clair sur le réseau.';

  @override
  String get xtreamDetected =>
      'Ce lien vient d’un serveur Xtream. Le mode Xtream est plus complet (fiches, guide, état du compte).';

  @override
  String get useXtream => 'Utiliser Xtream';

  @override
  String get keepM3u => 'Garder M3U';

  @override
  String get legalNotice =>
      'IPTV Reader est un lecteur : il ne fournit, ne vend et n’héberge aucun contenu.';

  @override
  String get errorInvalidCredentials =>
      'Identifiant ou mot de passe incorrect.';

  @override
  String get errorUnreachable =>
      'Serveur injoignable. Vérifiez l’adresse et votre connexion.';

  @override
  String get errorExpired => 'Ce compte a expiré ou est désactivé.';

  @override
  String get errorInvalidList =>
      'Cette adresse ne renvoie pas une liste M3U valide.';

  @override
  String get errorTimeout => 'Le serveur met trop de temps à répondre.';

  @override
  String errorUnknownCode(String code) {
    return 'Une erreur inattendue est survenue ($code).';
  }

  @override
  String get errorUnknown => 'Une erreur inattendue est survenue.';

  @override
  String get navHome => 'Accueil';

  @override
  String get navLive => 'Direct';

  @override
  String get navMovies => 'Films';

  @override
  String get navSeries => 'Séries';

  @override
  String get navSearch => 'Recherche';

  @override
  String get navSettings => 'Réglages';

  @override
  String get continueWatching => 'Reprendre';

  @override
  String get recentChannels => 'Dernières chaînes';

  @override
  String get favorites => 'Favoris';

  @override
  String get recentMovies => 'Films ajoutés récemment';

  @override
  String get recentSeries => 'Séries ajoutées récemment';

  @override
  String get catalogLoading => 'Votre catalogue se charge…';

  @override
  String get homeEmpty =>
      'Rien à reprendre pour l\'instant. Choisissez une chaîne ou un film pour commencer.';

  @override
  String syncing(int percent) {
    return 'Actualisation… $percent %';
  }

  @override
  String get syncFailed =>
      'L’actualisation a échoué. L’ancien catalogue est conservé.';

  @override
  String expiresInDays(int days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: 'Votre abonnement expire dans $days jours',
      one: 'Votre abonnement expire demain',
      zero: 'Votre abonnement expire aujourd’hui',
    );
    return '$_temp0';
  }

  @override
  String get accountExpired => 'Votre abonnement a expiré.';

  @override
  String get seeAll => 'Tout voir';

  @override
  String get favoritesAndHistory => 'Favoris et historique';

  @override
  String get categories => 'Catégories';

  @override
  String get noChannels => 'Aucune chaîne dans cette catégorie';

  @override
  String get noContent => 'Aucun contenu dans cette catégorie';

  @override
  String get noEpg => 'Pas de programme disponible';

  @override
  String get upNext => 'À suivre';

  @override
  String get liveBadge => 'DIRECT';

  @override
  String replayDays(int days) {
    return 'Replay $days j';
  }

  @override
  String get play => 'Lire';

  @override
  String resumeAt(String time) {
    return 'Reprendre à $time';
  }

  @override
  String get restart => 'Recommencer';

  @override
  String get addFavorite => 'Ajouter aux favoris';

  @override
  String get removeFavorite => 'Retirer des favoris';

  @override
  String get favoriteAdded => 'Ajouté aux favoris';

  @override
  String get favoriteRemoved => 'Retiré des favoris';

  @override
  String get markWatched => 'Marquer comme vu';

  @override
  String get markUnwatched => 'Marquer comme non vu';

  @override
  String season(int number) {
    return 'Saison $number';
  }

  @override
  String episodeCode(int season, int episode) {
    return 'S$season É$episode';
  }

  @override
  String playEpisode(int season, int episode) {
    return 'Lire S$season É$episode';
  }

  @override
  String resumeEpisode(int season, int episode) {
    return 'Reprendre S$season É$episode';
  }

  @override
  String get cast => 'Distribution';

  @override
  String get director => 'Réalisation';

  @override
  String get genre => 'Genre';

  @override
  String durationMinutes(int minutes) {
    return '$minutes min';
  }

  @override
  String get loadFailed => 'Impossible de charger les informations.';

  @override
  String get noEpisodes => 'Aucun épisode disponible';

  @override
  String get errorStreamDead => 'Ce flux ne répond pas.';

  @override
  String get errorAccessDenied => 'Accès refusé par le serveur.';

  @override
  String get errorTooManyConnections =>
      'Trop de connexions simultanées sur ce compte.';

  @override
  String get errorNoNetwork => 'Pas de connexion réseau.';

  @override
  String reconnecting(int attempt, int max) {
    return 'Reconnexion… ($attempt/$max)';
  }

  @override
  String get retry => 'Réessayer';

  @override
  String tryVariant(String name) {
    return 'Essayer $name';
  }

  @override
  String nextEpisodeIn(int seconds) {
    return 'Épisode suivant dans $seconds s';
  }

  @override
  String get playNow => 'Lire maintenant';

  @override
  String get cancel => 'Annuler';

  @override
  String get close => 'Fermer';

  @override
  String get audioTrack => 'Audio';

  @override
  String get subtitles => 'Sous-titres';

  @override
  String get tracksOff => 'Désactivés';

  @override
  String trackNumber(int number) {
    return 'Piste $number';
  }

  @override
  String get aspectRatio => 'Format d’image';

  @override
  String get aspectFit => 'Adapté';

  @override
  String get aspectFill => 'Rempli';

  @override
  String get aspectStretch => 'Étiré';

  @override
  String get aspect169 => '16:9';

  @override
  String get aspect43 => '4:3';

  @override
  String get openExternal => 'Lecteur externe';

  @override
  String get externalUnavailable =>
      'Aucun lecteur externe n’a pu ouvrir ce flux.';

  @override
  String get channelList => 'Chaînes';

  @override
  String get pause => 'Pause';

  @override
  String get back10 => 'Reculer de 10 s';

  @override
  String get forward10 => 'Avancer de 10 s';

  @override
  String get previousChannel => 'Chaîne précédente';

  @override
  String get mobileDataWarning =>
      'Vous êtes sur le réseau mobile. La lecture peut consommer beaucoup de données.';

  @override
  String get continueAnyway => 'Continuer';

  @override
  String get searchHint => 'Chaînes, films, séries…';

  @override
  String get searchMinChars => 'Tapez au moins 2 caractères';

  @override
  String get searchNoResult => 'Aucun résultat';

  @override
  String get channels => 'Chaînes';

  @override
  String get movies => 'Films';

  @override
  String get series => 'Séries';

  @override
  String get accounts => 'Comptes';

  @override
  String get addAccount => 'Ajouter un compte';

  @override
  String get refresh => 'Actualiser';

  @override
  String lastSync(String date) {
    return 'Dernière actualisation : $date';
  }

  @override
  String get never => 'jamais';

  @override
  String get editAccount => 'Modifier';

  @override
  String get save => 'Enregistrer';

  @override
  String get deleteAccount => 'Supprimer le compte';

  @override
  String deleteAccountConfirm(String name) {
    return 'Supprimer « $name » et tout son catalogue ?';
  }

  @override
  String get delete => 'Supprimer';

  @override
  String expiresOn(String date) {
    return 'Expire le $date';
  }

  @override
  String get noExpiry => 'Sans date d’expiration';

  @override
  String connections(String active, String max) {
    return 'Connexions : $active sur $max';
  }

  @override
  String accountStatus(String status) {
    return 'Statut : $status';
  }

  @override
  String skippedEntries(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count entrées invalides ignorées',
      one: '1 entrée invalide ignorée',
    );
    return '$_temp0';
  }

  @override
  String get activeAccount => 'Compte actif';

  @override
  String get switchAccount => 'Utiliser ce compte';

  @override
  String get autoRefresh => 'Actualisation automatique';

  @override
  String everyHours(int hours) {
    return 'Toutes les $hours h';
  }

  @override
  String get disabled => 'Désactivée';

  @override
  String get language => 'Langue';

  @override
  String get languageSystem => 'Langue du système';

  @override
  String get theme => 'Thème';

  @override
  String get themeDark => 'Sombre';

  @override
  String get themeLight => 'Clair';

  @override
  String get playback => 'Lecture';

  @override
  String get dataSaver => 'Économie de données';

  @override
  String get dataSaverHint =>
      'Affiches et chaînes plus légères, pour une connexion lente';

  @override
  String get slowConnection => 'Connexion lente. Passer en :';

  @override
  String get hardwareDecoding => 'Décodage matériel';

  @override
  String get warnMobileData => 'Avertir avant de lire en réseau mobile';

  @override
  String get history => 'Historique';

  @override
  String get emptyHistory => 'Rien de regardé pour l’instant';

  @override
  String get emptyFavorites =>
      'Aucun favori. Appui long sur un élément pour l’ajouter.';

  @override
  String get clearHistory => 'Effacer l’historique';

  @override
  String get clearHistoryConfirm => 'Effacer tout l’historique de ce profil ?';

  @override
  String get removeEntry => 'Retirer';

  @override
  String get about => 'À propos';

  @override
  String get legal => 'Mentions légales';

  @override
  String get legalText =>
      'IPTV Reader est un lecteur multimédia. Il ne fournit, ne vend et n’héberge aucun contenu, abonnement ou liste de chaînes. Vous êtes responsable des sources que vous y ajoutez et de leur légalité.';

  @override
  String get licenses => 'Licences';

  @override
  String version(String version) {
    return 'Version $version';
  }

  @override
  String get parentalControl => 'Contrôle parental';

  @override
  String get setPin => 'Définir un code PIN';

  @override
  String get changePin => 'Changer le code PIN';

  @override
  String get removePin => 'Supprimer le code PIN';

  @override
  String get enterPin => 'Saisissez le code PIN';

  @override
  String get newPin => 'Nouveau code PIN (4 chiffres)';

  @override
  String get confirmPin => 'Confirmez le code PIN';

  @override
  String get pinMismatch => 'Les deux codes ne correspondent pas.';

  @override
  String pinWrong(int attempts) {
    String _temp0 = intl.Intl.pluralLogic(
      attempts,
      locale: localeName,
      other: 'Code incorrect. Encore $attempts essais.',
      one: 'Code incorrect. Encore 1 essai.',
    );
    return '$_temp0';
  }

  @override
  String pinBlocked(int minutes) {
    return 'Trop d’essais. Réessayez dans $minutes min.';
  }

  @override
  String get forgotPin => 'Code oublié ?';

  @override
  String get forgotPinHelp =>
      'Saisissez le mot de passe ou le lien M3U de l’un de vos comptes pour supprimer le code.';

  @override
  String get resetPin => 'Réinitialiser';

  @override
  String get resetFailed => 'Ce mot de passe ne correspond à aucun compte.';

  @override
  String get pinRemoved => 'Code PIN supprimé';

  @override
  String get pinSaved => 'Code PIN enregistré';

  @override
  String get unlockContent => 'Déverrouiller les contenus';

  @override
  String get lockAgain => 'Reverrouiller les contenus';

  @override
  String get contentUnlocked =>
      'Contenus déverrouillés jusqu’à la fermeture de l’application';

  @override
  String get manageCategories => 'Catégories masquées et verrouillées';

  @override
  String get hiddenLabel => 'Masquée';

  @override
  String get lockedLabel => 'Verrouillée';

  @override
  String get pinNeededFirst =>
      'Définissez d’abord un code PIN pour verrouiller des contenus.';

  @override
  String get lockedCategory => 'Catégorie verrouillée';

  @override
  String digitKey(int digit) {
    return 'Chiffre $digit';
  }

  @override
  String get eraseKey => 'Effacer';

  @override
  String get whoIsWatching => 'Qui regarde ?';

  @override
  String get addProfile => 'Ajouter un profil';

  @override
  String get editProfile => 'Modifier le profil';

  @override
  String get deleteProfile => 'Supprimer le profil';

  @override
  String deleteProfileConfirm(String name) {
    return 'Supprimer le profil « $name », ses favoris et son historique ?';
  }

  @override
  String get profileName => 'Nom du profil';

  @override
  String get avatar => 'Avatar';

  @override
  String get profiles => 'Profils';

  @override
  String get switchProfile => 'Changer de profil';

  @override
  String get programmeInfo => 'Programme';

  @override
  String seasonCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count saisons',
      one: '1 saison',
    );
    return '$_temp0';
  }

  @override
  String episodeNumber(int number) {
    return 'Épisode $number';
  }

  @override
  String get general => 'Général';

  @override
  String get readLegal => 'Lire les mentions légales';

  @override
  String searchResultCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count résultats',
      one: '1 résultat',
    );
    return '$_temp0';
  }

  @override
  String get chooseCategory => 'Choisir une catégorie';

  @override
  String get filterCategories => 'Filtrer les catégories';

  @override
  String get allTags => 'Toutes';

  @override
  String get linkedDevices => 'Appareils liés';

  @override
  String get linkWithPhone => 'Se connecter avec le téléphone';

  @override
  String get linkScan => 'Scanner le QR code d’un PC ou d’une télé';

  @override
  String get linkExplain =>
      'Comptes, profils, favoris et reprise partagés entre vos appareils';

  @override
  String get linkActive =>
      'Lié, se synchronise quand le téléphone est sur le même Wi-Fi';

  @override
  String get linkRemove => 'Délier';

  @override
  String linkRemoveConfirm(String name) {
    return 'Délier « $name » ? Les données déjà partagées restent sur les deux appareils.';
  }

  @override
  String get linkStep1 =>
      'Ouvrez IPTV Reader sur votre téléphone, connecté au même Wi-Fi.';

  @override
  String get linkStep2 =>
      'Allez dans Réglages > Appareils liés > Scanner le QR code.';

  @override
  String get linkStep3 =>
      'Visez ce code : vos comptes et favoris arrivent ici.';

  @override
  String get linkFirewall =>
      'Si Windows demande une autorisation réseau, choisissez Autoriser.';

  @override
  String linkValidFor(String time) {
    return 'Code valable encore $time';
  }

  @override
  String get linkExpired => 'Ce code a expiré.';

  @override
  String get linkNewCode => 'Nouveau code';

  @override
  String linkDone(String name) {
    return '« $name » est lié';
  }

  @override
  String get linkDoneDetail => 'Les chaînes se chargent en arrière-plan.';

  @override
  String get linkScanTitle => 'Scanner le QR code';

  @override
  String get linkScanHint =>
      'Visez le QR code affiché par IPTV Reader sur le PC ou la télé.';

  @override
  String linkConfirm(String name) {
    return 'Lier « $name » ? Vos comptes IPTV, avec leurs mots de passe, seront partagés avec cet appareil.';
  }

  @override
  String get linkConfirmAction => 'Lier';

  @override
  String get linkInProgress => 'Liaison en cours…';

  @override
  String get linkErrorUnreachable =>
      'Appareil introuvable. Vérifiez que les deux appareils sont sur le même Wi-Fi et que le pare-feu autorise IPTV Reader.';

  @override
  String get linkErrorInvalid =>
      'La liaison a échoué. Affichez un nouveau code et réessayez.';

  @override
  String get linkNoNetwork =>
      'Aucun réseau local. Connectez cet appareil au Wi-Fi ou au câble réseau.';

  @override
  String get linkCameraDenied =>
      'L’appareil photo n’est pas disponible. Autorisez-le pour IPTV Reader dans les réglages du téléphone.';

  @override
  String get linkCodeFound => 'QR code détecté';

  @override
  String get linkCodeForeign => 'Ce QR code ne vient pas d’IPTV Reader.';

  @override
  String get nowPlaying => 'En cours de lecture';

  @override
  String get closePlayer => 'Fermer le lecteur';

  @override
  String get fullscreen => 'Plein écran';

  @override
  String get exitFullscreen => 'Quitter le plein écran';

  @override
  String get playbackSpeed => 'Vitesse de lecture';

  @override
  String get episodes => 'Épisodes';

  @override
  String get gridView => 'Affichage en grille';

  @override
  String get listView => 'Affichage en liste';

  @override
  String get previousEpisode => 'Épisode précédent';

  @override
  String get nextEpisode => 'Épisode suivant';

  @override
  String get nextChannel => 'Chaîne suivante';

  @override
  String get mute => 'Couper le son';

  @override
  String get unmute => 'Rétablir le son';

  @override
  String get everywhere => 'Tout';

  @override
  String get back => 'Retour';

  @override
  String get chooseChannel => 'Choisissez une chaîne';

  @override
  String get movieCategories => 'Catégories de films';

  @override
  String get seriesCategories => 'Catégories de séries';

  @override
  String get liveCategories => 'Catégories de chaînes';

  @override
  String episodeCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count épisodes',
      one: '1 épisode',
    );
    return '$_temp0';
  }

  @override
  String get multiView => 'Multi-écran';

  @override
  String get addChannel => 'Ajouter une chaîne';

  @override
  String get searchChannel => 'Rechercher une chaîne';

  @override
  String get changeChannel => 'Changer de chaîne';

  @override
  String get enlarge => 'Agrandir';

  @override
  String get showAllScreens => 'Revenir à tous les écrans';

  @override
  String get removeScreen => 'Retirer cet écran';

  @override
  String get lighterQuality => 'Passer en qualité légère';

  @override
  String multiLimit(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          'Votre abonnement annonce $count lectures à la fois. Au-delà, le fournisseur risque de tout couper, y compris les chaînes en cours.',
      one: 'Votre abonnement annonce une seule lecture à la fois. Vous pouvez essayer d’en ajouter, mais le fournisseur risque de tout couper, y compris la chaîne en cours.',
    );
    return '$_temp0';
  }

  @override
  String get tryAnyway => 'Essayer quand même';
}
