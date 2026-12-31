# B-Link

**Retrouvez les personnes nées le même jour que vous, et n'oubliez plus
jamais l'anniversaire de vos proches.**

Application mobile **Flutter** (Android, iOS) avec **Firebase**. Interface en
français et en anglais, thèmes clair et sombre.

**[Télécharger l'APK de test (Android)](https://github.com/rayague/b-link/releases)** ·
[Site](https://b-link-3b2d5.web.app) ·
[Confidentialité](https://b-link-3b2d5.web.app/privacy)

<p>
  <img src="Docs/screenshots/home_light.png" width="200" alt="Accueil">
  <img src="Docs/screenshots/constellation_dark.png" width="200" alt="Constellation">
  <img src="Docs/screenshots/my_day_light.png" width="200" alt="Mon jour">
  <img src="Docs/screenshots/detail_today_light.png" width="200" alt="Fiche d'un contact">
</p>

## Sommaire

- [Fonctionnalités](#fonctionnalités)
- [Captures d'écran](#captures-décran)
- [État du projet](#état-du-projet)
- [Démarrer](#démarrer)
- [Tests](#tests)
- [Déploiement](#déploiement)
- [Architecture](#architecture)
- [Documentation](#documentation)

## Fonctionnalités

### Vos proches

| | |
|---|---|
| **Surprise** | Un lien qui s'ouvre **sans installer l'app**, en **vraie 3D** : un cadeau à ouvrir, votre message lu au fil du défilement parmi les lanternes, le prénom écrit dans le ciel, des bougies à souffler (au doigt ou au micro) et un feu d'artifice. Le contenu est dans le lien : rien n'est enregistré. |
| **Avatars 3D** | 33 visages animés, 5 couleurs de peau, 8 fonds, pour soi, pour ses proches et pour signer une surprise. Un avatar est un simple code, jamais une image envoyée. |
| **Rappels** | Notification à l'heure choisie, du jour même à un mois avant, et une relance le soir si rien n'a été envoyé. |
| **Widget** | Le prochain anniversaire sur l'écran d'accueil Android, juste même sans ouvrir l'app. |
| **Souhaité / oublié** | Noté après chaque envoi ; les oublis des trois derniers jours restent rattrapables. |
| **Idées cadeaux** | Notées au fil de l'année sur la fiche de chacun. |
| **Import du carnet** | Les contacts qui ont un anniversaire sont cochés d'office ; une date se donne en un geste aux autres. |
| **Messages** | Composés à partir de phrases écrites à la main, selon la relation (ami, mère, conjoint…), avec leurs émojis. L'ordre est mémorisé dans le compte : plus de 17 000 combinaisons par relation avant qu'un message revienne. |
| **B-Link partout** (Android) | Un message reçu parle d'anniversaire, un contact est ajouté au carnet : B-Link propose de le noter en un geste. Aussi depuis un texte sélectionné ou partagé, les réglages rapides, l'icône et le widget. Désactivé par défaut ; tout est analysé sur le téléphone. |
| **Envoi** | Message modifiable, directement sur **WhatsApp**, en copie, ou en **carte image** à partager. |
| **Carnet du téléphone** | La fiche d'un contact s'enregistre dans les contacts du téléphone en un geste. |

### Vos jumeaux d'anniversaire

| | |
|---|---|
| **Même jour** | Un **globe 3D vivant** montre où sont vos jumeaux d'anniversaire : on le tourne du doigt, on touche un visage pour voir le pays. Le jour et la nuit y sont ceux de l'instant présent. Seuls ceux qui affichent leur pays y figurent. Annuaire volontaire des personnes nées le même jour (ou la même semaine, le même mois), dans le monde, sur un continent, dans n'importe quel pays ou dans votre ville. |
| **Aujourd'hui dans le monde** | Les membres dont c'est l'anniversaire ; on leur envoie un **vœu** parmi 30 messages, jamais un qu'ils ont déjà reçu. |
| **Mur de vœux** | Le jour J, tous les vœux reçus de vos jumeaux, avec une notification à chaque nouveau vœu. |
| **Mon jour** | Ce que votre date a d'unique, les **personnalités nées le même jour** (Wikipédia), une carte à partager. |
| **Votre signe** | Un portrait détaillé : vos dons, l'amour, l'amitié, le travail, vos affinités. |
| **Constellation** | Chaque jour de l'année est une étoile, d'autant plus brillante que des membres y sont nés : jours les plus fêtés, homonymes, prénoms les plus portés. |
| **Rencontres** | Votre **cercle d'anniversaire** en relief (même jour, même semaine, même mois), dans votre ville, votre pays ou **en ligne**. Des idées prêtes à lancer, une notification quand une rencontre s'organise près de vous, le choix « ouvert à tous » ou « 18 ans et plus », et un rappel de sécurité avant chaque inscription. |

### Thème sombre

La Terre tourne lentement derrière chaque écran, éclairée comme elle l'est à
cet instant : la nuit, les villes, un mince croissant de jour. Une seule image
est calculée pour toute l'app, 30 fois par seconde au plus ; elle s'arrête
quand l'app est masquée, si le téléphone demande moins d'animations, ou s'il
peine à suivre.

<p>
  <img src="Docs/screenshots/home_dark.png" width="200" alt="Accueil, thème sombre">
  <img src="Docs/screenshots/auth_dark.png" width="200" alt="Connexion">
  <img src="Docs/screenshots/import_dark.png" width="200" alt="Import des contacts">
</p>

### Confiance

- Profil **privé par défaut** ; chaque information publique est choisie une à
  une ; annuaire réservé aux **16 ans et plus**.
- Connexion **Google uniquement** : aucun mot de passe à retenir ni à voler ;
  les règles de la base refusent tout autre type de compte.
- Chacun choisit de quelles rencontres être prévenu (même jour, même semaine,
  même mois, dans sa ville ou en ligne).
- Signalement et blocage ; masquage automatique après 3 signalements
  distincts ; écran de modération pour les admins.
- Statistiques d'utilisation **seulement avec consentement**, jamais reliées
  au compte.
- Suppression du compte depuis l'app ou depuis le site.

## Captures d'écran

**La surprise, telle que le proche la vit dans son navigateur :**

| Le cadeau | Le message | Son prénom dans le ciel | Les bougies | La fête |
|---|---|---|---|---|
| <img src="Docs/screenshots/surprise_web_gift.jpg" width="150"> | <img src="Docs/screenshots/surprise_web_message.jpg" width="150"> | <img src="Docs/screenshots/surprise_web_sky.jpg" width="150"> | <img src="Docs/screenshots/surprise_web_cake.jpg" width="150"> | <img src="Docs/screenshots/surprise_web_party.jpg" width="150"> |

**La présentation, un seul monde en 3D traversé du doigt, et B-Link partout :**

| Rappels | Jumeaux | Messages | Partout dans le téléphone |
|---|---|---|---|
| <img src="Docs/screenshots/onboarding_light.jpg" width="170"> | <img src="Docs/screenshots/onboarding_globe.jpg" width="170"> | <img src="Docs/screenshots/onboarding_gift.jpg" width="170"> | <img src="Docs/screenshots/everywhere_light.jpg" width="170"> |

| Composer une surprise | Choisir un avatar |
|---|---|
| <img src="Docs/screenshots/surprise_light.png" width="170"> | <img src="Docs/screenshots/avatar_picker_light.png" width="170"> |

| Accueil (sombre) | Prochain anniversaire | Contacts | Profil |
|---|---|---|---|
| <img src="Docs/screenshots/home_dark.png" width="180"> | <img src="Docs/screenshots/home_next_light.png" width="180"> | <img src="Docs/screenshots/list_light.png" width="180"> | <img src="Docs/screenshots/profile_dark.png" width="180"> |

| Même jour : le globe | Un pays touché |
|:---:|:---:|
| <img src="Docs/screenshots/same_day_globe.jpg" width="200" alt="Globe des jumeaux d'anniversaire"> | <img src="Docs/screenshots/same_day_country.jpg" width="200" alt="Personnes du pays touché"> |

| Votre signe | Même jour : où chercher | Date de naissance | Réglages |
|---|---|---|---|
| <img src="Docs/screenshots/zodiac_dark.png" width="180"> | <img src="Docs/screenshots/same_day_area_light.png" width="180"> | <img src="Docs/screenshots/birth_picker_light.png" width="180"> | <img src="Docs/screenshots/settings_bottom_light.png" width="180"> |

Captures générées par le banc de tests, avec des données d'exemple.

## État du projet

| Élément | État |
|---|---|
| Application Android | ✅ Compile en release, connexion Google configurée (clé de développement) |
| Règles Firestore et Storage, index | ✅ Déployés |
| Cloud Functions (10) | ✅ Déployées, nettoyage automatique des images activé |
| Site (accueil, **surprises**, confidentialité, suppression de compte) | ✅ En ligne : <https://b-link-3b2d5.web.app>. Reste à indiquer le nom de l'éditeur et une adresse de contact |
| Clé de publication Android | ⏳ À créer, puis ses empreintes à ajouter dans Firebase |
| Google Play | ⏳ Ajouter l'empreinte de la clé de signature Google Play dans Firebase |
| iOS | ⏳ Mac requis, `GoogleService-Info.plist`, connexion Apple (exigée par l'App Store), clé APNs |
| Tests sur de vrais téléphones | ⏳ À faire |

## Démarrer

Prérequis :

- Flutter 3.47 (Dart 3.13)
- JDK 17 pour les builds Android (Android Gradle Plugin 9.1)
- Node 22, JDK 21 et `firebase-tools` pour les Cloud Functions et les émulateurs

```bash
flutter pub get
flutter run
```

Construire un APK de test (signé avec la clé de développement tant qu'aucune
clé de publication n'est configurée) :

```bash
flutter build apk --release
```

## Tests

| Quoi | Commande |
|---|---|
| Analyse et tests de l'app | `flutter analyze` puis `flutter test` |
| Code Android (dates et noms dans les messages, widget) | `cd android && ./gradlew :app:testDebugUnitTest` |
| Cloud Functions | `cd functions && npm ci && npm test` |
| Page surprise (sources dans `web/surprise`) | `cd web && npm ci && npm test && npm run build`, puis `node tools/check.mjs` (parcours complet dans Chrome) |
| Règles Firestore et Storage (émulateur, JDK 21) | `cd test_rules && npm ci && npm test` |
| Tests de fumée sur un appareil branché | `flutter test integration_test` |

## Déploiement

```bash
scripts/deploy_prod.sh b-link-3b2d5
```

Le script vérifie d'abord les règles sur l'émulateur, puis déploie règles,
index, Storage, Functions et site. À savoir :

- forfait **Blaze** obligatoire (Storage, Cloud Functions, tâche planifiée) ;
- les règles Storage lisent Firestore : le compte de service de Storage doit
  avoir le rôle `firebaserules.firestoreServiceAgent` (la CLI le propose lors
  d'un déploiement interactif) ;
- règles, index, Functions et app vont ensemble ;
- le premier `super_admin` se crée hors de l'app (console ou script Admin
  SDK), les suivants avec la fonction `grantAdmin`. Aucun identifiant dans le
  dépôt.

## Architecture

### Données (Firestore)

| Collection | Rôle |
|---|---|
| `users/{uid}` | Profil complet, **privé**. Sous-collections `contacts`, `blocks`, `devices` (jetons push). |
| `public_profiles/{uid}` | Projection publique : seulement les champs que la personne montre. |
| `wishes/{uid}/received/{expéditeur}_{année}` | Vœux reçus : message prédéfini, un par expéditeur et par an, lisibles par le seul destinataire. |
| `wishes/{uid}` | Numéros des messages déjà reçus dans l'année, écrit par le serveur. |
| `events/{id}` (+ `attendees`) | Rencontres d'un même cercle d'anniversaire ; `private/access` : lien d'appel, réservé aux inscrits. |
| `reports/{id}`, `moderation/{uid}` | Signalements et décisions de modération. |
| `app_stats/constellation` | Agrégats anonymes : naissances par jour, prénoms et noms portés par au moins 3 profils. |
| `admins/{uid}` | Rôles admin, créés côté serveur. |

Règles de sécurité : [`firestore.rules`](firestore.rules) et
[`storage.rules`](storage.rules).

### Cloud Functions

[`functions/index.js`](functions/index.js) (Node 22) : nettoyage complet à la
suppression d'un compte, masquage par signalements, notifications « nouveau
jumeau », « vœu reçu » et « rencontre organisée », recalcul de la constellation toutes les 6 heures.

### Application (`lib/`)

| Dossier | Contenu |
|---|---|
| `theme/` | Système de design : grille de 4, rayons, typographie, couleurs du logo, verre dépoli. |
| `widgets/ui/` | Composants communs : `AppScaffold`, `GlassCard`, feuilles, badges, champs. |
| `screens/` | Écrans : accueil, contacts, Même jour, Mon jour, constellation, vœux, profil… |
| `services/` | Firestore, SQLite, rappels, carnet du téléphone, Wikipédia, vœux. |
| `providers/` | État : profil, contacts, langue, thème, authentification. |
| `l10n/` | Textes français et anglais. |

Le code Android natif (`android/app/src/main/kotlin`) porte le widget et
**B-Link partout** : lecture des messages (`BirthdayText`, `MessageSpotter`),
nouveaux contacts (`NewContactWatcher`), feuille d'ajout (`QuickAddActivity`).

Les images 3D de la présentation sont rendues depuis le monde de la page
surprise : `cd web && node tools/onboarding.mjs`.

## Documentation

- [Rappels en arrière-plan](Docs/BackgroundReminders.md)
- [Build Android et signature](Docs/Android.md)
- [iOS](Docs/iOS.md)
- [Publication](Docs/RELEASE.md)

## Crédits

- Globe de « Même jour » : images de la Terre de la NASA (Blue Marble,
  Black Marble), fournies avec
  [three-globe](https://github.com/vasturiano/three-globe) (MIT).
- Visages des avatars et émojis 3D : [Fluent Emoji](https://github.com/microsoft/fluentui-emoji)
  de Microsoft, licence MIT ([texte](assets/avatars/LICENSE.txt)).
- Globe de la présentation et position des pays : [Natural Earth](https://www.naturalearthdata.com),
  domaine public.
- Page surprise : [three.js](https://threejs.org) (MIT) et
  [GSAP](https://gsap.com) (licence standard gratuite) ; police
  [Young Serif](https://github.com/noirblancrouge/YoungSerif) (OFL).
