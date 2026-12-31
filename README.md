# IPTV Reader

Lecteur IPTV (comptes Xtream Codes et listes M3U) écrit en Flutter.

Plateformes ciblées pour le moment : **Android (téléphone et Android TV)** et **Windows**.
iPhone et iPad sont reportés à plus tard.

Le cahier des charges complet est dans [docs/CAHIER_DES_CHARGES.md](docs/CAHIER_DES_CHARGES.md).

## Prérequis

- Flutter 3.50 (canal stable)
- Android SDK 36, NDK 28.2, JDK 17 ou plus récent
- Visual Studio avec la charge « Développement Desktop en C++ » pour Windows

## Commandes

```sh
flutter pub get
flutter test
flutter run -d windows
flutter run -d <id-appareil-android>
```

## Installateur Windows

Avec [Inno Setup 6](https://jrsoftware.org/isinfo.php), depuis PowerShell :

```powershell
flutter build windows --release
ISCC /DAppVersion=1.0.0 "/DCrtDir=<Visual Studio>\VC\Redist\MSVC\<version>\x64\Microsoft.VC142.CRT" windows\installer\iptv_reader.iss
```

Le résultat est dans `build\installer`.

## Site de présentation

Le site (Angular, pages statiques) est dans [site/](site/README.md).
