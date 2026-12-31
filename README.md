# IPTV Reader

Lecteur IPTV (comptes Xtream Codes et listes M3U) écrit en Flutter.

Plateformes ciblées pour le moment : **Android (téléphone et Android TV)** et **Windows**.
iPhone et iPad sont reportés à plus tard.

La version V1 couvre le direct avec son guide et ses rappels, les films et les séries, les téléchargements hors ligne,
l'enregistrement du direct (Windows), la fenêtre flottante, les profils, le contrôle parental, le multi-écran et la
liaison par QR code entre appareils.

Sur Android TV, tout se fait à la télécommande. Un pointeur de souris, déplacé avec les flèches, est aussi disponible :
la touche Menu ou le bouton souris de la barre du haut l'affiche et le masque, OK clique.

Le cahier des charges complet est dans [docs/CAHIER_DES_CHARGES.md](docs/CAHIER_DES_CHARGES.md).

## Prérequis

- Flutter 3.50 (canal stable)
- Android SDK 37, NDK 28.2, JDK 17 ou plus récent
- Visual Studio avec la charge « Développement Desktop en C++ » pour Windows

## Commandes

```sh
flutter pub get
flutter test
flutter run -d windows
flutter run -d <id-appareil-android>
```

Après une modification des tables (`lib/data/db/tables.dart`) ou des textes (`lib/l10n/*.arb`), regénérer le code :

```sh
dart run build_runner build
flutter gen-l10n
```

À chaque push, GitHub Actions lance l'analyse, les tests (80 % de couverture au moins sur les analyseurs M3U et Xtream)
et les compilations Android, Windows et du site : [.github/workflows/ci.yml](.github/workflows/ci.yml).

## Installateur Windows

Avec [Inno Setup 6](https://jrsoftware.org/isinfo.php), depuis PowerShell :

```powershell
flutter build windows --release
ISCC /DAppVersion=1.1.0 "/DCrtDir=<Visual Studio>\VC\Redist\MSVC\<version>\x64\Microsoft.VC142.CRT" windows\installer\iptv_reader.iss
```

Le résultat est dans `build\installer`.

## APK Android

```sh
flutter build apk --release --split-per-abi --target-platform android-arm,android-arm64
```

La signature vient de `android/key.properties` (`storeFile`, `storePassword`, `keyAlias`, `keyPassword`), qui n'est
jamais dans le dépôt. Sans ce fichier, l'APK est signé avec la clé de test : ne pas le publier, il ne pourrait pas
mettre à jour l'application installée. Pour vérifier : `apksigner verify --print-certs` doit afficher `CN=IPTV Reader`.

## Site de présentation

Le site (Angular, pages statiques) est dans [site/](site/README.md).
