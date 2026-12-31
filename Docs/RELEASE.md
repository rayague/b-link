# Publier B-Link

## 1. Vérifier

La CI (`.github/workflows/ci.yml`) rejoue tout à chaque pull request vers
`main` : analyse, tests de l'app, des Cloud Functions, de la page surprise et
des règles de sécurité. Rien ne se publie tant qu'elle n'est pas verte.

## 2. Mettre en ligne Firebase

```bash
scripts/deploy_prod.sh b-link-3b2d5
```

Règles, index, Storage, Cloud Functions (Node 22) et site partent ensemble,
**avant** l'app qui en dépend. Forfait Blaze obligatoire. Un nouvel index met
quelques minutes à se construire.

## 3. APK de test (GitHub)

1. Augmenter `version` dans `pubspec.yaml` (`1.0.0+2` : le nombre après le `+`
   doit toujours grandir).
2. `flutter build apk --release`
3. Créer une Release GitHub (préversion) avec l'APK et son empreinte SHA-256.

Sans `android/key.properties`, l'APK est signé avec la clé de développement :
bon pour tester, refusé par le Play Store. Il faudra le désinstaller avant
d'installer la version du Play Store.

## 4. Play Store

1. Créer la clé de publication ([Android.md](Android.md)). Elle ne va jamais
   dans le dépôt.
2. Ajouter ses empreintes SHA-1 et SHA-256 dans Firebase, puis celles de la
   clé de signature Google Play : sans elles, la connexion Google échoue.
3. `flutter build appbundle --release`, ou pousser une étiquette `v…` : le
   workflow `release.yml` construit l'AAB (signé si les secrets
   `ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS`
   et `ANDROID_KEY_PASSWORD` existent).
4. Envoyer l'AAB dans la Play Console.

## 5. Page de connexion Google

Google affiche le nom de l'app réglé dans Google Cloud : **Google Auth
Platform → Branding**. Tant qu'il n'est pas rempli puis validé par Google, la
page peut montrer `b-link-3b2d5.firebaseapp.com` à la place de « B-Link ».

## iOS

Voir [iOS.md](iOS.md).
