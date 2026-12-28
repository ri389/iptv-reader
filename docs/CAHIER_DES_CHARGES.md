# Lecteur IPTV : analyse et cahier des charges

27 déc. 2026 · @Daril

L’application lit les chaînes, films et séries d’un compte IPTV que l’utilisateur possède déjà, par lien M3U ou par compte Xtream Codes. Elle tourne sur Android, iPhone, iPad, Android TV et PC Windows avec une seule base de code Flutter.

## 1. Contexte et objectifs

Un abonné IPTV reçoit un lien M3U ou des identifiants Xtream Codes, mais aucun lecteur. Il lui faut une application qui range des milliers de chaînes et les lance vite, sur le téléphone, la télé et le PC.

Le projet vise quatre objectifs :

1. **Simplicité** : du premier lancement à la première chaîne lue en moins de 2 minutes, saisie du compte comprise.
2. **Rapidité** : un catalogue de 50 000 entrées reste fluide, et la recherche répond pendant la frappe.
3. **Fiabilité** : une coupure réseau ou un flux mort ne bloque jamais l’application.
4. **Une seule expérience** : les mêmes écrans partout, pensés d’abord pour la télécommande.

## 2. Périmètre

L’application est un lecteur : elle ne fournit, ne vend et n’héberge aucun contenu.

| Inclus | Exclu |
| --- | --- |
| Lecture du direct, des films, des séries et du replay | Vente ou fourniture d’abonnements et de listes |
| Connexion par lien M3U, fichier M3U et compte Xtream Codes | Hébergement ou retransmission de flux |
| Guide des programmes (EPG) au format Xtream et XMLTV | Contournement de DRM ou de protections |
| Plusieurs comptes et plusieurs profils sur un appareil | Partage d’identifiants entre utilisateurs |
| Android, iPhone, iPad, Android TV, PC Windows | Autres systèmes de télé (Tizen, webOS, tvOS), macOS et Linux |

### Utilisateurs

| Profil | Appareil principal | Ce qu’il attend |
| --- | --- | --- |
| Spectateur au salon | Android TV et télécommande | Zapper vite, sans saisir de texte |
| Spectateur mobile | Téléphone, réseau variable | Reprendre un film, limiter les données consommées |
| Utilisateur PC | Clavier et souris | Fenêtre redimensionnable, raccourcis clavier |
| Gestionnaire du foyer | N’importe lequel | Ajouter les comptes, régler le contrôle parental |
| Enfant | Télé ou téléphone | Voir seulement les contenus autorisés |

## 3. Architecture

Trois couches séparent la récupération des données, leur stockage et l’affichage. Ajouter un nouveau type de compte ne touche que la couche des sources.

*Diagram: L’interface ne parle qu’à la base locale, jamais aux sources (Architecture · 3 couches, un lecteur)*

3\. Interface Flutter · Mobile · Android, iPhone, iPad · Android TV · télécommande · PC Windows · clavier et souris\
2\. Base locale (Drift, SQLite) · Catalogue : chaînes, films, séries, épisodes, guide · Usage : profils, favoris, historique, reprise, réglages\
1\. Sources : une implémentation par type de compte · Xtream Codes · API JSON · M3U · lien ou fichier · XMLTV · guide des chaînes\
Lecteur vidéo · media\_kit (libmpv)\
Serveur IPTV · du fournisseur\
lit, observe, écrit l’usage\
synchronise en arrière-plan\
lance\
HTTP\
flux vidéo

### Choix techniques

| Besoin | Choix | Raison |
| --- | --- | --- |
| Application | Flutter, Dart | Une base de code pour mobile, Android TV et PC |
| Lecture vidéo | [media\_kit](https://pub.dev/documentation/media_kit/latest/) 1.2.6 | Lit HLS et MPEG-TS, décode sur le GPU, gère pistes audio, sous-titres et en-têtes HTTP |
| Base locale | Drift (SQLite) | Requêtes typées et observables, recherche plein texte. Isar est écarté : l’original [n’est plus maintenu](https://pub.dev/documentation/isar_db/latest/) |
| Gestion d’état | Riverpod (proposé) | Se branche bien sur des requêtes observables |
| Réseau | Dio (proposé) | Délais, annulation et nouvelles tentatives |
| Identifiants | flutter\_secure\_storage (proposé) | Stockage chiffré par le système |
| Traitements lourds | Isolates Dart | L’analyse M3U et XMLTV ne gèle pas l’écran |

## 4. Besoins fonctionnels

Le recensement compte 129 fonctions : 83 en V1, 30 en V2 et 16 en V3. La colonne Version fixe la priorité : V1 pour une application utilisable au quotidien, V2 pour le confort, V3 pour les fonctions avancées.

### 4.1 Comptes et connexion

| ID | Fonction | Règle | Version |
| --- | --- | --- | --- |
| CPT-01 | Se connecter avec un compte Xtream Codes | Adresse du serveur, identifiant, mot de passe ; vérification avant enregistrement | V1 |
| CPT-02 | Se connecter avec un lien M3U ou M3U8 | HTTP et HTTPS acceptés, redirections suivies | V1 |
| CPT-03 | Importer un fichier M3U local | Sélecteur de fichiers sur mobile et PC | V2 |
| CPT-04 | Reconnaître un lien M3U issu d’un serveur Xtream | Propose de passer en mode Xtream, plus complet | V2 |
| CPT-05 | Enregistrer plusieurs comptes | Nom libre par compte, bascule en 2 actions maximum | V1 |
| CPT-06 | Modifier ou supprimer un compte | La suppression efface son catalogue, après confirmation | V1 |
| CPT-07 | Afficher l’état du compte | Statut, date d’expiration, connexions actives et maximales (Xtream) | V1 |
| CPT-08 | Alerter avant l’expiration | Message 7 jours puis 1 jour avant | V1 |
| CPT-09 | Expliquer l’échec de connexion | Distingue mauvais identifiants, serveur injoignable, compte expiré, liste invalide | V1 |
| CPT-10 | Ajouter un compte sur la télé depuis le téléphone | QR code affiché sur la télé, saisie sur le téléphone, même réseau local | V1 |
| CPT-11 | Définir un User-Agent et un Referer par compte | Certains serveurs les exigent | V2 |
| CPT-12 | Fusionner plusieurs comptes dans une seule vue | Chaque entrée garde l’étiquette de son compte | V3 |

### 4.2 Synchronisation du catalogue

| ID | Fonction | Règle | Version |
| --- | --- | --- | --- |
| SYN-01 | Télécharger et analyser le catalogue en arrière-plan | L’écran reste utilisable, la progression est visible | V1 |
| SYN-02 | Afficher les premières chaînes sans attendre la fin | Écriture en base par lots | V1 |
| SYN-03 | Ouvrir l’application sur le catalogue en cache | Aucun téléchargement bloquant au démarrage | V1 |
| SYN-04 | Actualiser à la main | Action présente sur l’écran du compte | V1 |
| SYN-05 | Actualiser automatiquement | Toutes les 24 h par défaut, réglable | V1 |
| SYN-06 | Mettre à jour sans perdre l’usage | Favoris, historique et reprise survivent à l’actualisation | V1 |
| SYN-07 | Tolérer une liste mal formée | Les lignes invalides sont ignorées et comptées | V1 |
| SYN-08 | Reconnaître direct, films et séries dans un M3U | D’après le groupe, l’extension et le motif S01E02 | V2 |
| SYN-09 | Conserver l’ancien catalogue si la mise à jour échoue | Remplacement seulement après une analyse réussie | V1 |

### 4.3 Accueil

| ID | Fonction | Règle | Version |
| --- | --- | --- | --- |
| ACC-01 | Reprendre la lecture | Films et épisodes commencés, le plus récent en premier | V1 |
| ACC-02 | Retrouver les dernières chaînes regardées | 10 entrées | V1 |
| ACC-03 | Accéder aux favoris | Rangée dédiée, absente si elle est vide | V1 |
| ACC-04 | Voir les ajouts récents | Films et séries, d’après la date d’ajout Xtream | V1 |
| ACC-05 | Voir ce qui passe maintenant | Programmes en cours sur les chaînes favorites | V2 |
| ACC-06 | Choisir et ordonner les rangées | Réglage par profil | V3 |

### 4.4 Chaînes en direct

| ID | Fonction | Règle | Version |
| --- | --- | --- | --- |
| DIR-01 | Parcourir les chaînes par catégorie | Logo, numéro, nom, programme en cours | V1 |
| DIR-02 | Lancer une chaîne en une action | Un appui sur OK, un clic ou un toucher | V1 |
| DIR-03 | Zapper sans quitter la vidéo | Haut et bas sur la télécommande, glissement sur mobile | V1 |
| DIR-04 | Ouvrir la liste des chaînes par-dessus la vidéo | La lecture continue | V1 |
| DIR-05 | Revenir à la chaîne précédente | Une seule action | V1 |
| DIR-06 | Composer un numéro de chaîne | Pavé numérique de la télécommande ou du clavier | V2 |
| DIR-07 | Trier les chaînes | Ordre du fournisseur, alphabétique, numéro | V2 |
| DIR-08 | Masquer des catégories ou des chaînes | Par profil, réversible dans les réglages | V1 |
| DIR-09 | Regrouper les variantes d’une chaîne | SD, HD, FHD et 4K sous une seule entrée | V1 |
| DIR-10 | Basculer sur une variante si le flux est mort | Proposé à l’utilisateur, jamais imposé | V1 |
| DIR-11 | Prévisualiser la chaîne ciblée | Vignette vidéo muette, désactivée par défaut car elle occupe une connexion du compte | V2 |
| DIR-12 | Écouter les radios | Lecture audio seule, y compris écran éteint sur mobile | V3 |

### 4.5 Guide des programmes et replay

| ID | Fonction | Règle | Version |
| --- | --- | --- | --- |
| EPG-01 | Afficher le programme en cours et le suivant | Titre, horaires, barre d’avancement | V1 |
| EPG-02 | Récupérer le guide Xtream | Chargé par chaîne, à la demande | V1 |
| EPG-03 | Lire un guide XMLTV | Adresse trouvée dans le M3U ou saisie ; fichiers compressés en gzip acceptés | V2 |
| EPG-04 | Afficher la grille complète | Chaînes en lignes, heures en colonnes, navigation à la télécommande | V2 |
| EPG-05 | Lire la fiche d’un programme | Résumé, durée, catégorie | V1 |
| EPG-06 | Associer un guide à une chaîne à la main | Quand l’identifiant de la chaîne manque ou est faux | V3 |
| EPG-07 | Corriger le décalage horaire | De -12 h à +14 h, par compte | V2 |
| EPG-08 | Programmer un rappel | Notification au début du programme | V1 |
| EPG-09 | Purger les programmes passés | Au-delà de la durée de replay de la chaîne | V2 |
| RPL-01 | Signaler les chaînes avec replay | Icône et nombre de jours disponibles | V2 |
| RPL-02 | Lancer un programme passé depuis le guide | Selon l’archive fournie par le serveur | V2 |
| RPL-03 | Reprendre au début le programme en cours | Si la chaîne a une archive | V3 |

### 4.6 Films

| ID | Fonction | Règle | Version |
| --- | --- | --- | --- |
| FIL-01 | Parcourir les films par catégorie | Grille d’affiches, chargement progressif | V1 |
| FIL-02 | Consulter la fiche d’un film | Affiche, résumé, durée, année, genre, distribution, note si fournie | V1 |
| FIL-03 | Lire un film et reprendre où l’on s’est arrêté | Choix entre reprendre et recommencer | V1 |
| FIL-04 | Trier et filtrer | Date d’ajout, titre, année, note, genre | V2 |
| FIL-05 | Marquer comme vu ou non vu | Automatique au-delà de 90 % de la durée | V1 |
| FIL-06 | Ouvrir la bande-annonce | Quand le serveur la fournit | V3 |
| FIL-07 | Compléter les fiches vides avec TMDB | Clé d’API requise, désactivable | V3 |

### 4.7 Séries

| ID | Fonction | Règle | Version |
| --- | --- | --- | --- |
| SER-01 | Parcourir les séries par catégorie | Même présentation que les films | V1 |
| SER-02 | Consulter la fiche d’une série | Saisons et épisodes chargés à l’ouverture | V1 |
| SER-03 | Reprendre au bon épisode | Le bouton principal vise l’épisode en cours ou le suivant | V1 |
| SER-04 | Enchaîner l’épisode suivant | Compte à rebours de 10 s, annulable | V1 |
| SER-05 | Suivre les épisodes vus | Marque par épisode, avancement par saison | V1 |
| SER-06 | Signaler les nouveaux épisodes | Pour les séries en favori, après actualisation | V3 |

### 4.8 Lecteur vidéo

| ID | Fonction | Règle | Version |
| --- | --- | --- | --- |
| LEC-01 | Lire HLS, MPEG-TS, MP4 et MKV | Décodage matériel, repli logiciel automatique | V1 |
| LEC-02 | Mettre en pause, avancer, reculer | Pas de 10 s, accéléré si la touche reste enfoncée | V1 |
| LEC-03 | Choisir la piste audio et les sous-titres | Langue préférée mémorisée par profil | V1 |
| LEC-04 | Changer le format d’image | Adapté, rempli, étiré, 16:9, 4:3 | V1 |
| LEC-05 | Reconnecter automatiquement après une coupure | 5 essais espacés, puis un message et un bouton Réessayer | V1 |
| LEC-06 | Afficher des erreurs utiles | Flux mort, accès refusé, trop de connexions, réseau absent | V1 |
| LEC-07 | Masquer les commandes après 4 s | Elles réapparaissent à la première action | V1 |
| LEC-08 | Garder l’écran allumé pendant la lecture | Veille rétablie dès la pause | V1 |
| LEC-09 | Régler volume et luminosité au geste | Mobile seulement | V1 |
| LEC-10 | Passer en image dans l’image | Mobile et PC ; sur télé, uniquement sur action explicite | V1 |
| LEC-11 | Régler la taille du tampon | Faible, normal, élevé | V2 |
| LEC-12 | Personnaliser les sous-titres | Taille, couleur, fond, décalage | V2 |
| LEC-13 | Charger un fichier de sous-titres | SRT et WebVTT, films et séries | V3 |
| LEC-14 | Changer la vitesse de lecture | De 0,5 à 2, hors direct | V2 |
| LEC-15 | Verrouiller l’écran tactile | Mobile seulement | V2 |
| LEC-16 | Afficher les informations du flux | Résolution, codec, débit, images par seconde | V2 |
| LEC-17 | Programmer l’arrêt | 15, 30, 60, 90 minutes ou fin du programme | V2 |
| LEC-18 | Diffuser vers un téléviseur | Chromecast, et AirPlay sur iPhone et iPad | V3 |
| LEC-19 | Ouvrir dans un lecteur externe | VLC ou MX Player s’ils sont installés | V1 |
| LEC-20 | Regarder plusieurs chaînes à la fois | 2 à 4 flux, selon les connexions du compte | V3 |
| LEC-21 | Libérer la connexion à la sortie | Le flux est fermé dès que l’on quitte le lecteur | V1 |

### 4.9 Recherche

| ID | Fonction | Règle | Version |
| --- | --- | --- | --- |
| RCH-01 | Chercher partout à la fois | Résultats groupés : chaînes, films, séries | V1 |
| RCH-02 | Afficher les résultats pendant la frappe | Dès 2 caractères, sans tenir compte des accents ni de la casse | V1 |
| RCH-03 | Retrouver les recherches récentes | 10 dernières, effaçables | V2 |
| RCH-04 | Chercher à la voix | Télé et mobile | V2 |
| RCH-05 | Chercher dans le guide | Programmes à venir et disponibles en replay | V3 |

### 4.10 Favoris et historique

| ID | Fonction | Règle | Version |
| --- | --- | --- | --- |
| FAV-01 | Ajouter ou retirer un favori | Appui long sur OK, clic droit ou bouton ; effet immédiat | V1 |
| FAV-02 | Consulter les favoris par type | Chaînes, films, séries | V1 |
| FAV-03 | Réordonner les chaînes favorites | L’ordre sert aussi au zapping | V2 |
| FAV-04 | Créer des listes personnelles | Exemple : Sport, Enfants | V3 |
| HIS-01 | Consulter l’historique | Par date, avec l’avancement | V1 |
| HIS-02 | Effacer une entrée ou tout l’historique | Confirmation pour tout effacer | V1 |

### 4.11 Profils et contrôle parental

| ID | Fonction | Règle | Version |
| --- | --- | --- | --- |
| PRO-01 | Créer plusieurs profils | Nom et avatar ; favoris, historique et réglages séparés | V1 |
| PRO-02 | Choisir le profil au démarrage | Écran sauté s’il n’y a qu’un profil | V1 |
| PRO-03 | Créer un profil enfant | Seules les catégories autorisées sont visibles | V2 |
| PAR-01 | Définir un code PIN à 4 chiffres | Demandé pour les réglages et les contenus verrouillés | V1 |
| PAR-02 | Verrouiller des catégories | Catégories adultes détectées et verrouillées par défaut | V1 |
| PAR-03 | Exclure les contenus verrouillés de la recherche et de l’accueil | Tant que le PIN n’est pas saisi | V1 |
| PAR-04 | Bloquer après 5 codes faux | Attente de 5 minutes | V1 |
| PAR-05 | Réinitialiser un PIN oublié | En ressaisissant le mot de passe ou le lien du compte | V1 |

### 4.12 Téléchargement et enregistrement

| ID | Fonction | Règle | Version |
| --- | --- | --- | --- |
| TEL-01 | Télécharger un film ou un épisode | Android et PC, pas sur iPhone (section 5.8), si le fournisseur l’autorise | V1 |
| TEL-02 | Gérer la file de téléchargement | Pause, reprise, annulation, espace restant | V1 |
| TEL-03 | Lire hors connexion | Contenus téléchargés seulement | V1 |
| ENR-01 | Enregistrer le direct | PC d’abord, dossier au choix | V1 |
| ENR-02 | Programmer un enregistrement depuis le guide | L’application doit rester ouverte | V3 |

### 4.13 Réglages, sauvegarde et assistance

| ID | Fonction | Règle | Version |
| --- | --- | --- | --- |
| REG-01 | Choisir la langue | Français et anglais au lancement | V1 |
| REG-02 | Choisir le thème | Sombre par défaut, clair en option | V1 |
| REG-03 | Régler la lecture | Décodage matériel, tampon, langues préférées | V1 |
| REG-04 | Limiter la consommation de données | Avertit avant de lire en réseau mobile | V1 |
| REG-05 | Vider le cache | Affiche la taille occupée | V1 |
| REG-06 | Lancer la dernière chaîne au démarrage | Désactivé par défaut | V2 |
| REG-07 | Exporter et importer la configuration | Fichier chiffré par mot de passe | V2 |
| REG-08 | Synchroniser entre appareils | Favoris, reprise et profils ; exige un serveur | V3 |
| REG-09 | Tester la connexion | Débit et temps de réponse du serveur | V2 |
| REG-10 | Envoyer un rapport de diagnostic | Sur action de l’utilisateur, identifiants masqués | V2 |
| REG-11 | Signaler une mise à jour de l’application | Hors magasins d’applications | V2 |
| REG-12 | Afficher les mentions légales et les licences | Rappelle que l’application ne fournit aucun contenu | V1 |

### 4.14 Fonctions propres à chaque plateforme

| ID | Plateforme | Fonction | Version |
| --- | --- | --- | --- |
| PLT-01 | Android TV | Navigation complète à la télécommande, sans touche Menu | V1 |
| PLT-02 | Android TV | Bannière et icône dans le lanceur | V1 |
| PLT-03 | Android TV | Rangée « Continuer à regarder » de l’accueil du téléviseur | V1 |
| PLT-04 | Mobile | Rotation, plein écran, gestes | V1 |
| PLT-05 | Mobile | Commandes sur l’écran verrouillé pour l’audio | V3 |
| PLT-06 | PC | Raccourcis clavier : Espace, F, M, flèches, Échap | V1 |
| PLT-07 | PC | Fenêtre redimensionnable, toujours au premier plan en option | V1 |
| PLT-08 | PC | Ouverture d’un fichier .m3u par double-clic | V1 |

## 5. Besoins non fonctionnels

Les valeurs ci-dessous sont des cibles proposées, à vérifier sur un boîtier Android TV d’entrée de gamme (2 Go de mémoire).

### 5.1 Performance

| ID | Exigence | Cible |
| --- | --- | --- |
| PER-01 | Démarrage à froid jusqu’à l’accueil | Moins de 3 s sur télé, 2 s sur mobile et PC |
| PER-02 | Lancement d’une chaîne | Première image en moins de 3 s si le serveur répond normalement |
| PER-03 | Réaction à une action | Retour visuel en moins de 100 ms, résultat en moins de 400 ms |
| PER-04 | Recherche | Moins de 200 ms sur 50 000 entrées |
| PER-05 | Première synchronisation | 50 000 entrées en moins de 60 s, hors temps de téléchargement |
| PER-06 | Défilement des listes | 60 images par seconde, affichage virtualisé |
| PER-07 | Mémoire hors lecture | Moins de 250 Mo sur télé |
| PER-08 | Images | Cache disque plafonné à 200 Mo, logos réduits à leur taille d’affichage |

### 5.2 Fiabilité

| ID | Exigence | Cible |
| --- | --- | --- |
| FIA-01 | Stabilité | 99,5 % de sessions sans plantage |
| FIA-02 | Coupure réseau | Le catalogue reste consultable, la lecture reprend seule au retour |
| FIA-03 | Réponse inattendue du serveur | Champ manquant ou mauvais type : l’entrée est ignorée, jamais de plantage |
| FIA-04 | Lecture longue | 8 h de direct sans fuite de mémoire |
| FIA-05 | Position de reprise | Enregistrée toutes les 10 s et à la sortie |
| FIA-06 | Mise à jour de l’application | Migration de la base sans perte de comptes ni de favoris |

### 5.3 Sécurité et vie privée

| ID | Exigence | Règle |
| --- | --- | --- |
| SEC-01 | Identifiants et liens M3U | Chiffrés sur l’appareil ; un lien M3U contient souvent le mot de passe |
| SEC-02 | Journaux et rapports | Identifiants, mots de passe et adresses de flux masqués |
| SEC-03 | Serveurs en HTTP | Acceptés, avec un avertissement à l’ajout du compte |
| SEC-04 | Collecte de données | Aucune par défaut ; statistiques anonymes sur accord explicite |
| SEC-05 | Code PIN | Stocké sous forme de hachage salé |
| SEC-06 | Ajout par QR code | Session à usage unique, valable 5 minutes, réseau local seulement |

### 5.4 Ergonomie et accessibilité

| ID | Exigence | Règle |
| --- | --- | --- |
| ERG-01 | Focus toujours visible | L’élément ciblé grandit et prend un contour lumineux |
| ERG-02 | Taille des cibles | 48 dp minimum sur mobile, davantage sur télé |
| ERG-03 | Lisibilité à 3 mètres | Texte de 16 sp minimum sur télé, contraste de 4,5:1 |
| ERG-04 | Peu de choix à la fois | 5 à 6 entrées au menu principal |
| ERG-05 | Animations | Entrées glissées, fondu flouté entre icônes ; aucune sur le zapping |
| ERG-06 | Fenêtres modales | Arrière-plan assombri ou flouté |
| ERG-07 | Animations réduites | Respecte le réglage du système |
| ERG-08 | Lecteurs d’écran | Libellé sur chaque commande (TalkBack, VoiceOver, Narrateur) |

### 5.5 Compatibilité

| ID | Plateforme | Cible |
| --- | --- | --- |
| COM-01 | Android mobile et télé | À partir d’Android 7 (API 24), architectures 32 et 64 bits |
| COM-02 | PC | Windows 10 et 11 ; Linux et macOS hors périmètre pour le moment |
| COM-03 | iPhone et iPad | À partir d’iOS 15 et iPadOS 15, minimum de [Flutter 3.50](https://docs.flutter.dev/reference/supported-platforms) |
| COM-04 | Vidéo | H.264 et HEVC partout, AV1 selon l’appareil |
| COM-05 | Audio | AAC, MP3, AC-3, E-AC-3 |

### 5.6 Maintenabilité

| ID | Exigence | Règle |
| --- | --- | --- |
| MAI-01 | Couches étanches | L’interface n’importe jamais le code des sources |
| MAI-02 | Tests | 80 % de couverture sur les analyseurs M3U, Xtream et XMLTV |
| MAI-03 | Jeux d’essai | Listes réelles anonymisées, dont des listes mal formées |
| MAI-04 | Intégration continue | Analyse, tests et compilation Android, iOS et Windows à chaque push |
| MAI-05 | Traductions | Aucun texte écrit en dur dans les écrans |

### 5.7 Exigences de Google Play pour Android TV

Ces points sont [obligatoires pour publier](https://developer.android.com/docs/quality-guidelines/tv-app-quality) l’application sur les téléviseurs (page mise à jour le 2 décembre 2026).

| Point | Exigence |
| --- | --- |
| Architectures | 32 et 64 bits, pages mémoire de 16 Ko, depuis le 1er août 2026 |
| Version Android minimale | API 31 ou inférieure |
| Format de livraison | Android App Bundle |
| Lanceur | Bannière de 320 × 180 px avec le nom de l’application, icône d’au moins 160 × 160 px |
| Navigation | Tout est accessible à la croix directionnelle, sans touche Menu |
| Touche OK pendant la lecture | Met en pause, puis reprend |
| Gauche et droite pendant la lecture | Recule et avance. En direct, où l’on ne peut pas avancer, ces touches ouvrent la liste et le programme : point à surveiller lors de la vérification |
| Sortie de l’application | La vidéo se met en pause |
| Écran tactile | Déclaré non requis dans le manifeste |
| Vérification par Google | Fournir un compte de test qui donne accès à toute l’application |

### 5.8 Exigences d’Apple pour iPhone et iPad

La publication passe par les [règles de l’App Store](https://developer.apple.com/app-store/review/guidelines/) (page mise à jour le 16 octobre 2026). Les deux premières sont le vrai risque pour un lecteur IPTV.

| Règle | Point | Conséquence pour le projet |
| --- | --- | --- |
| 5.2.2 | Accès au contenu d’un service tiers | Apple peut demander la preuve que ce service l’autorise |
| 5.2.3 | Enregistrement de médias tiers | Interdit sans accord explicite de la source : TEL-01 à TEL-03, ENR-01 et ENR-02 sont exclus de la version iPhone |
| 2.1 | Vérification de l’application | Fournir un compte de démonstration actif |
| 5.1.1 | Vie privée | Lien vers la politique de confidentialité dans la fiche et dans l’application |
| 2.4.1 | iPad | L’application iPhone doit aussi fonctionner sur iPad autant que possible |
| 2.5.4 | Lecture en arrière-plan | Réservée à l’audio et aux usages prévus par iOS |
| 2.3.9 | Captures d’écran | Seulement des affiches et logos dont on a les droits |

Les serveurs IPTV en HTTP demandent en plus une [exception de sécurité réseau](https://pub.dev/documentation/media_kit/latest/) dans la configuration iOS.

## 6. Écrans et navigation

Chaque écran est conçu et testé à la télécommande avant d’être adapté au tactile et à la souris.

| Écran | Contenu | Accès |
| --- | --- | --- |
| Bienvenue et ajout de compte | Choix Xtream ou M3U, saisie, vérification | Premier lancement, réglages |
| Choix du profil | Avatars, ajout d’un profil | Démarrage, si plusieurs profils |
| Accueil | Reprise, dernières chaînes, favoris | Menu principal |
| Direct | Catégories, chaînes, programme en cours | Menu principal |
| Guide | Grille des programmes | Menu principal, écran Direct |
| Films | Catégories, grille d’affiches | Menu principal |
| Séries | Catégories, grille d’affiches | Menu principal |
| Fiche film ou série | Détails, lecture, saisons et épisodes | Films, Séries, Recherche |
| Lecteur | Vidéo, commandes, liste des chaînes superposée | Tout contenu lisible |
| Recherche | Champ, résultats groupés | Menu principal |
| Favoris et historique | Listes par type | Accueil |
| Réglages | Comptes, lecture, contrôle parental, à propos | Menu principal |

### Touches de la télécommande

| Touche | Dans les menus | Direct | Film, épisode ou replay |
| --- | --- | --- | --- |
| OK | Ouvrir | Pause ou lecture, affiche les commandes | Pause ou lecture, affiche les commandes |
| OK, appui long | Favori et options | Favori et options | Pistes audio et sous-titres |
| Haut, bas | Se déplacer | Chaîne suivante, précédente | Afficher les commandes |
| Gauche | Se déplacer, ouvrir le menu au bord | Ouvrir la liste des chaînes | Reculer de 10 s |
| Droite | Se déplacer | Afficher le programme en cours | Avancer de 10 s |
| Retour | Écran précédent | Fermer la surcouche, puis quitter le lecteur | Fermer la surcouche, puis quitter le lecteur |

Deux règles valent partout. Le retour sur un écran replace le focus sur l’élément quitté. Depuis l’accueil, la touche Retour sort de l’application.

## 7. Données

Le catalogue peut être effacé et reconstruit ; les données d’usage ne doivent jamais être perdues. Les deux familles sont donc séparées dans la base.

| Objet | Famille | Champs principaux |
| --- | --- | --- |
| Compte | Usage | nom, type, serveur, référence des identifiants chiffrés, expiration, connexions maximales, dernière synchronisation |
| Profil | Usage | nom, avatar, enfant ou non, langues préférées |
| Catégorie | Catalogue | compte, type, nom, ordre, verrouillée, masquée |
| Chaîne | Catalogue | compte, identifiant externe, nom, numéro, logo, catégorie, identifiant du guide, jours de replay |
| Film | Catalogue | compte, identifiant externe, titre, affiche, année, note, durée, résumé, extension, date d’ajout |
| Série | Catalogue | compte, identifiant externe, titre, affiche, résumé, genre |
| Épisode | Catalogue | série, saison, numéro, titre, durée, extension |
| Programme | Catalogue | identifiant du guide, titre, début, fin, résumé |
| Favori | Usage | profil, type, clé stable, ordre |
| Progression | Usage | profil, clé stable, position, durée, vu, date |
| Réglage | Usage | profil, clé, valeur |

**Clé stable** : elle associe le compte et l’identifiant Xtream. Pour un M3U, qui n’a pas d’identifiant fiable, elle combine `tvg-id`, le nom et le groupe. C’est elle qui conserve les favoris après une actualisation.

**Adresses de flux** : elles sont recomposées au moment de la lecture pour Xtream, et chiffrées en base pour M3U.

**Masquage et verrouillage** : ces choix sont conservés avec les données d’usage, puis réappliqués aux catégories après chaque actualisation.

## 8. Lots de réalisation

Le premier lot vérifie le point le plus risqué, la lecture sur un vrai boîtier Android TV, avant tout travail d’interface. Les lots 1 à 6 livrent la V1.

| Lot | Contenu | Terminé quand |
| --- | --- | --- |
| 1. Preuve de lecture | Projet Flutter, media\_kit, un flux HLS et un flux TS | Les deux flux tournent 30 min sur télé, Android, iPhone et PC |
| 2. Sources et base | Analyseurs Xtream et M3U, base Drift, synchronisation | 50 000 entrées importées sans figer l’écran |
| 3. Navigation télé | Focus, menu, listes et grilles virtualisées | Tous les écrans se parcourent à la télécommande |
| 4. Direct | Catégories, zapping, programme en cours, erreurs, reconnexion | Une soirée de télé sans intervention |
| 5. Films et séries | Fiches, reprise, épisode suivant, recherche, favoris | La reprise retombe à moins de 10 s de la position quittée |
| 6. Finition V1 | Profils, contrôle parental, réglages, ajout par QR code, rappels, téléchargement, enregistrement du direct, adaptation Android, iPhone, iPad et PC | Toute la recette de la section 9 est validée |
| 7. V2 | Guide complet, replay, profil enfant, confort du lecteur | Les fonctions V2 sont validées |
| 8. V3 | Enregistrement programmé, Chromecast et AirPlay, multi-écran, synchronisation entre appareils | Les fonctions V3 retenues sont validées |

## 9. Risques et recette

### Risques

| Risque | Conséquence | Réponse |
| --- | --- | --- |
| Boîtier télé trop faible pour media\_kit | Saccades en HD ou 4K | Le mesurer au lot 1 ; prévoir ExoPlayer sur Android en solution de repli |
| Bibliothèques vidéo non conformes (32 bits, 16 Ko) | Refus sur Google Play | Contrôler les fichiers natifs dès le lot 1 |
| Focus mal géré dans Flutter | Navigation télé pénible | Composants de focus communs, testés avant les écrans |
| Refus ou retrait des magasins d’applications | Pas de distribution officielle | Aucun contenu ni lien fourni, captures neutres, distribution directe en APK et installateur |
| Serveurs Xtream aux réponses différentes | Erreurs d’analyse | Lecture tolérante, tests sur plusieurs fournisseurs |
| Limite de connexions du compte | Lecture refusée | Fermer le flux précédent avant d’ouvrir le suivant |
| Contenus illicites chez certains fournisseurs | Risque juridique et d’image | Conditions d’utilisation claires, aucune liste recommandée |
| Refus sur l’App Store | Pas de version iPhone publique | Compte de démonstration avec des flux libres de droits ; soumettre une première version tôt, dès le lot 4 |

### Recette de la V1

- [ ] Ajouter un compte Xtream et un lien M3U sur chaque plateforme
- [ ] Saisir de mauvais identifiants et obtenir un message qui nomme la cause
- [ ] Importer 50 000 entrées en continuant à naviguer
- [ ] Rouvrir l’application sans réseau et consulter le catalogue
- [ ] Parcourir toute l’application avec la seule croix directionnelle, OK et Retour
- [ ] Zapper sur 20 chaînes de suite sans plantage ni connexion restée ouverte
- [ ] Couper le réseau 30 s pendant le direct et voir la lecture reprendre seule
- [ ] Quitter un film à mi-parcours et le reprendre au bon endroit
- [ ] Finir un épisode et voir le suivant se lancer
- [ ] Actualiser le compte et retrouver ses favoris et son historique
- [ ] Chercher un titre d’une catégorie verrouillée sans le voir apparaître
- [ ] Changer la langue audio et les sous-titres pendant la lecture
- [ ] Lire le direct 8 h sans plantage

## 10. Questions ouvertes

Les trois premières réponses changent le lot 1.

- [ ] Quel Mac, ou quel service de compilation en ligne, servira à la version iPhone ? Compiler pour iOS exige Xcode, donc macOS.
- [ ] Quel boîtier ou téléviseur Android TV et quel iPhone serviront aux tests ?
- [ ] Quels flux libres de droits composeront le compte de démonstration remis à Google et Apple ? L’abonnement personnel OPLI TV est proposé pour les tests de développement ; ses droits de diffusion restent à vérifier.
- [ ] Qui ouvre le compte développeur Apple, nécessaire pour publier sur l’App Store ?
- [ ] L’application est-elle personnelle, gratuite et publique, ou payante ?
- [ ] Android et Windows passent-ils par les magasins d’applications, par téléchargement direct, ou les deux ?
- [ ] Quel nom et quelle identité visuelle ?
- [ ] Faut-il un serveur pour la synchronisation entre appareils, ou l’export de fichier suffit-il ?
