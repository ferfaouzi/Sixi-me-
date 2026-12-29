<p align="center"><img src="assets/images/logo.png" width="120" alt="شعار أنا المنشّط الصغير"></p>

# أنا المنشّط الصغير – Le Petit Animateur 2027

تطبيق أندرويد يعمل دون إنترنت لتنشيط حصص **التواصل الشفوي** بالعربية (15 دقيقة) في السنة السادسة ابتدائي بتونس.

Application Android hors ligne pour animer les séances de **communication orale** en arabe (15 minutes), 6ᵉ année primaire, Tunisie.

> المواضيع الـ155 والبطاقات والشبكات **مقترحات تربوية وليست وثائق رسمية** لوزارة التربية.
> Les 155 sujets, fiches et grilles sont des **propositions pédagogiques, non des documents officiels**.

| | العربية | Français |
|---|---|---|
| دليل المعلّم(ة) / Guide enseignant | [docs/guide_enseignant_ar.md](docs/guide_enseignant_ar.md) | [docs/guide_enseignant_fr.md](docs/guide_enseignant_fr.md) |
| دليل التلميذ / Guide élève | [docs/guide_eleve_ar.md](docs/guide_eleve_ar.md) | [docs/guide_eleve_fr.md](docs/guide_eleve_fr.md) |
| تقرير الاختبارات / Rapport de tests | [docs/rapport_tests.md](docs/rapport_tests.md) | |

## تنزيل التطبيق / Récupérer l'APK

1. [صفحة Actions](../../actions/workflows/android.yml) ← آخر عملية ناجحة ✓. / Page **Actions**, dernière exécution réussie ✓.
2. أسفل الصفحة، **Artifacts** ← `petit-animateur-apk` (يتطلّب حساب GitHub). / En bas, **Artifacts** → `petit-animateur-apk` (compte GitHub requis).
3. فكّ ضغط الملفّ وثبّت `petit-animateur-release.apk`. / Décompressez puis installez `petit-animateur-release.apk`.
4. يطلب أندرويد السماح بـ«تثبيت تطبيقات غير معروفة». / Android demande d'autoriser « Installer des applis inconnues ».

Android 7.0 (API 24) ou plus récent. `petit-animateur-debug.apk` sert uniquement au développement.

⚠️ **Avant toute mise à jour, faites une sauvegarde** (الإعدادات ← نسخة احتياطية). Sans clé de signature à vous, chaque compilation GitHub utilise une clé temporaire différente : Android refuse alors la mise à jour et il faut désinstaller, donc perdre les données, avant de réinstaller. La section suivante règle ce point définitivement.

## Signer avec votre propre clé / التوقيع

À faire une seule fois, puis conserver le fichier et les mots de passe en lieu sûr : sans eux, plus aucune mise à jour possible.

```bash
keytool -genkeypair -v -keystore release.jks -alias petitanimateur -keyalg RSA -keysize 4096 -validity 10000
base64 -w0 release.jks   # valeur du secret KEYSTORE_BASE64 (macOS : base64 -i release.jks)
```

**Sur GitHub** : *Settings → Secrets and variables → Actions*, créer `KEYSTORE_BASE64`, `KEYSTORE_PASSWORD`, `KEY_ALIAS` (`petitanimateur`), `KEY_PASSWORD`.

**Sur votre ordinateur** : placer `release.jks` dans `android/` et créer `android/key.properties` :

```properties
storeFile=release.jks
storePassword=…
keyAlias=petitanimateur
keyPassword=…
```

Ces fichiers sont exclus du dépôt par `.gitignore`. Ne les publiez jamais : ce dépôt est public.

## Compiler

Flutter 3.50.4, JDK 21, Android SDK 37.

```bash
flutter pub get
flutter test                       # logique, scénarios, écrans, PDF
flutter build apk --release        # build/app/outputs/flutter-apk/app-release.apk
flutter build appbundle --release  # pour Google Play, avec votre clé
flutter test integration_test      # avec un appareil ou un émulateur branché
```

`SHOTS=dossier flutter test test/screens_test.dart` enregistre les captures ; `PDFS=dossier flutter test test/pdf_test.dart` enregistre les documents imprimables.

## Organisation du code

| Dossier | Contenu |
|---|---|
| `assets/topics/` | Les 155 fiches, un fichier texte par catégorie (A à I) |
| `assets/images/art/` | Illustrations |
| `lib/database/` | Schéma SQLite et migrations |
| `lib/data/` | Accès aux données, lecture des fiches, CSV/Excel, sauvegarde |
| `lib/features/` | Un dossier par fonction : séance, chronomètre, animateur, participants, classes, évaluation, PDF… |
| `test/`, `integration_test/` | Tests |
| `tool/` | Régénération des illustrations, essai de l'APK sur émulateur |
| `exemples/` | Liste d'élèves fictifs à importer |

Pour corriger une fiche : modifier le fichier dans `assets/topics/`, augmenter `libraryVersion` dans `lib/data/library.dart`, compiler. Dans l'application, on peut aussi dupliquer une fiche et modifier la copie.

## Vie privée

Ni compte, ni publicité, ni statistiques. L'APK release n'a **pas la permission Internet**. Le micro n'est demandé qu'à l'entraînement vocal et rien n'est enregistré. La reconnaissance vocale dépend du moteur installé sur l'appareil ; elle est réglée sur « appareil uniquement ». Voir les limites dans le [rapport de tests](docs/rapport_tests.md).

## Crédits

Illustrations : [Fluent Emoji](https://github.com/microsoft/fluentui-emoji) (MIT). Polices : Tajawal et Lalezar (SIL OFL 1.1, textes dans `assets/fonts/`).
