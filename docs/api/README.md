# Documentation des API CORSO

Deux fichiers, à importer dans Postman (ou Insomnia, Bruno, Hoppscotch…) :

| Fichier | Contenu |
| --- | --- |
| `CORSO.postman_collection.json` | Collection prête à l'emploi : requêtes dans l'ordre, exemples de réponses (succès et erreurs), jetons enregistrés automatiquement après la connexion. |
| `openapi.json` | Description complète au format OpenAPI 3 (standard) : chaque URL, chaque champ, chaque réponse. Générée depuis le code du serveur, donc toujours à jour. |

Avec le serveur lancé en développement, la même documentation est consultable et testable dans le navigateur : <http://localhost:3001/api/docs>.

## Tester la connexion dans Postman

1. Démarrer la base et le serveur : `docker compose up -d db`, puis dans `backend/` : `npm run start:dev`.
2. Postman › **Import** › choisir `docs/api/CORSO.postman_collection.json`.
3. Ouvrir **1. Demander un code** › **Send**. En développement, le code apparaît dans le terminal du serveur :
   `WARN [Messages (dev)] SMS pour +225 07 •• •• 56 : CORSO : votre code de connexion est 482913…`
4. Recopier ce code dans les variables de la collection (onglet **Variables**, `code`).
5. **2. Vérifier le code** : les jetons sont enregistrés automatiquement. Les requêtes suivantes (**3. Mon compte**, **Profil**, **5. Déconnexion**) les utilisent.

Variables de la collection : `baseUrl` (par défaut `http://localhost:3001/api`), `phone`, `code`, `accessToken`, `refreshToken`.

## Les routes

| Méthode | URL | Connexion requise | Rôle |
| --- | --- | --- | --- |
| GET | `/api/health` | non | État du serveur et de la base |
| POST | `/api/auth/otp/demande` | non | Envoyer un code par SMS ou e-mail |
| POST | `/api/auth/otp/verification` | non | Vérifier le code, créer le compte si besoin, ouvrir une session |
| POST | `/api/auth/renouveler` | non (jeton de renouvellement) | Nouvelle paire de jetons (rotation) |
| POST | `/api/auth/deconnexion` | oui | Révoquer la session de cet appareil |
| GET | `/api/moi` | oui | Mon compte (avec `profileComplete`) |
| GET | `/api/moi/profil` | oui (client) | Mon profil ; 404 `PROFIL_ABSENT` s'il n'est pas encore renseigné |
| PUT | `/api/moi/profil` | oui (client) | Créer ou modifier mon profil (prénom, nom, particulier ou entreprise) |
| DELETE | `/api/moi` | oui (client) | Supprimer mon compte (définitif) ; 409 `COURSE_EN_COURS` si une course est en cours |
| GET | `/api/lieux?q=…&session=…` | oui | Rechercher une adresse (Google Places, relayé par le serveur) |
| GET | `/api/lieux/:id?session=…` | oui | Adresse complète et coordonnées GPS d’une suggestion |
| GET | `/api/lieux/adresse?lat=…&lng=…` | oui | Adresse d’un point choisi sur la carte (géocodage inverse) ; 404 `ADRESSE_INTROUVABLE`, 400 `HORS_ZONE` |
| GET | `/api/itineraire?fromLat=…&fromLng=…&toLat=…&toLng=…` | oui | Trajet réel pour la carte : distance, durée avec trafic, minutes de bouchons, tracé (`polyline`) ; estimation sans Google ; 400 `HORS_ZONE` |
| GET | `/api/adresses` | oui | Mes adresses enregistrées |
| POST | `/api/adresses` | oui | Enregistrer une adresse (nom, adresse, position) ; 20 au plus |
| PATCH | `/api/adresses/:id` | oui | Renommer une adresse enregistrée |
| DELETE | `/api/adresses/:id` | oui | Supprimer une adresse enregistrée |
| POST | `/api/offres` | oui (client) | Offres des transporteurs disponibles, chacun à son prix ; valables 15 min |
| POST | `/api/photos` | oui (client) | Envoyer une photo de la marchandise (image brute, 2 Mo max) ; renvoie son `id` |
| GET | `/api/photos/:id` | oui (client) | Voir une de mes photos (404 pour celle d’un autre client) |
| POST | `/api/courses` | oui (client) | Commander l’offre choisie (aucun paiement à la commande) ; `photoIds` facultatif (4 max) |
| GET | `/api/courses` | oui (client) | Mes commandes (50 dernières) |
| GET | `/api/courses/:id` | oui (client) | Une commande (404 pour celle d’un autre client) |
| POST | `/api/courses/:id/annulation` | oui (client) | Annuler jusqu’au chargement |
| POST | `/api/devis` | oui (client) | Demander un devis (chargement particulier, plusieurs trajets) ; 5 demandes ouvertes au plus |
| GET | `/api/devis` | oui (client) | Mes demandes de devis (50 dernières) |
| POST | `/api/devis/:id/annulation` | oui (client) | Retirer une demande encore ouverte |

Les erreurs ont toujours la même forme : `{ "statusCode", "error", "message" }`. Le champ `error` est un code stable (`CODE_INVALIDE`, `TROP_DE_DEMANDES`, `SESSION_INVALIDE`…) que l'appli utilise pour afficher le bon message.

## Sécurité

**Contre l'interception :**
- En production, HTTPS uniquement : toute requête en HTTP clair est refusée (`HTTPS_OBLIGATOIRE`).
- En-tête HSTS : une fois venu, l'appareil refuse toute connexion non chiffrée pendant 2 ans.
- Dans l'appli, épinglage du certificat en production : un faux certificat, même installé sur le téléphone, ne permet pas de lire le trafic.
- Aucun secret dans les URL : codes et jetons passent uniquement dans le corps de la requête ou l'en-tête `Authorization`.
- `Cache-Control: no-store` : aucune réponse ne reste dans un cache intermédiaire.

**Codes de connexion :**
- Codes à 6 chiffres tirés au hasard (générateur cryptographique), valables 10 min, à usage unique.
- 5 essais maximum, puis il faut en redemander un.
- Jamais stockés en clair : empreinte HMAC-SHA256 avec un secret du serveur, comparée à temps constant.
- Limites : 1 code toutes les 30 s et 5 par heure pour un même numéro, 10 demandes de code et 30 vérifications par 15 min pour une même adresse IP.
- La réponse est identique que le compte existe ou non : on ne peut pas deviner qui est inscrit.

**Sessions :**
- Jeton d'accès : JWT signé ES256, 15 min.
- Jeton de renouvellement : 256 bits aléatoires, stocké seulement haché, 30 jours prolongés à chaque usage.
- Rotation à chaque renouvellement ; réutiliser un ancien jeton révoque toute la session.
- Chaque requête vérifie aussi que la session est toujours active en base : une déconnexion ou une suspension prend effet immédiatement.
- Toutes les routes sont protégées par défaut ; seules celles marquées `@Public()` ne le sont pas.

**Divers :**
- Corps de requête limité à 20 ko ; tout champ inconnu est refusé.
- En-têtes de sécurité (helmet).
- Les journaux masquent les numéros (`+225 07 •• •• 56`) et ne contiennent jamais un code, sauf le faux SMS du mode développement.

## Offres et transporteurs

CORSO n'impose pas de prix : chaque transporteur a ses tarifs (`carriers.tariffs` : base, kilomètre, manutentionnaire, attente). `POST /api/offres` calcule le prix de chacun et n'envoie à l'appli ni la commission, ni la position du transporteur. Les réglages de CORSO (commission de 10 %, attente gratuite, arrondi) sont dans la table `pricing.settings`.

En attendant l'appli transporteur, `npm run db:seed:dev` (dans `backend/`) crée 6 transporteurs **fictifs** autour d'Abidjan, dans la base locale seulement.

## Google Maps (itinéraires des offres)

Sans clé, le serveur estime la distance (vol d'oiseau × 1,4, environ 3,2 min par km en ville) : tout fonctionne gratuitement en développement, et la réponse indique `routeSource: "estimation"`. Avec `GOOGLE_MAPS_API_KEY` dans `backend/.env` (clé restreinte à « Routes API »), la distance et la durée viennent de Google Routes (`routeSource: "google"`), avec repli sur l'estimation si Google ne répond pas. Les itinéraires sont gardés 10 min : changer le nombre de manutentionnaires ne refait pas payer d'appel à Google.

La recherche d'adresse (`/api/lieux`) passe aussi par le serveur : la clé Google n'est jamais dans l'appli. Sans clé, elle répond 503 `RECHERCHE_INDISPONIBLE`. L'appli envoie un jeton de session (le même pour la recherche et le choix du lieu) pour que Google facture la recherche entière et non chaque frappe. Le point choisi sur la carte (`/api/lieux/adresse`) utilise la Geocoding API de Google : elle doit être activée sur la même clé. Les tests automatiques n'appellent jamais Google (clé retirée dans `vitest.config.e2e.ts`).

Le trajet affiché sur la carte (`/api/itineraire`) et celui des offres viennent du même appel Google Routes (trafic du moment, palier « Pro »), gardé 10 min en cache : afficher le trajet puis demander les offres ne coûte qu'un appel. Le tracé (`polyline`) et la durée sans trafic sont des champs de base, sans surcoût. Le trafic en couleur sur la carte vient de la couche trafic gratuite du SDK Google Maps de l'appli. Demander le trafic portion par portion à Routes (`TRAFFIC_ON_POLYLINE`) ferait passer chaque appel au palier « Enterprise », plus cher : ce n'est volontairement pas utilisé.

La carte de l'appli Android a sa propre clé, restreinte à l'appli : dans `mobile/client_app/android/local.properties`, ligne `MAPS_API_KEY=…` (fichier jamais commité).

## E-mails

En développement, les e-mails partent vers **Mailpit** (`docker compose up -d mailpit`), une fausse boîte mail locale : ils se lisent sur <http://localhost:8025>, avec leur vraie mise en page. Réglages dans `backend/.env` : `EMAIL_PROVIDER=smtp`, `SMTP_HOST=localhost`, `SMTP_PORT=1025`. Avec `EMAIL_PROVIDER=console`, le code s'affiche dans le terminal du serveur comme pour les SMS.

En production, renseigner le serveur SMTP du fournisseur choisi (`SMTP_HOST`, `SMTP_PORT`, `SMTP_SECURE`, `SMTP_USER`, `SMTP_PASSWORD`, `EMAIL_FROM`) ; le serveur refuse de démarrer avec `EMAIL_PROVIDER=console`.

## SMS Orange

Pour envoyer de vrais SMS, renseigner dans `backend/.env` (en production : dans le coffre de secrets) :

```
SMS_PROVIDER=orange
ORANGE_SMS_CLIENT_ID=…
ORANGE_SMS_CLIENT_SECRET=…
ORANGE_SMS_SENDER_NUMBER=+225…
ORANGE_SMS_SENDER_NAME=CORSO
```

Ces identifiants viennent de l'espace Orange Developer (offre SMS Côte d'Ivoire). En production, le serveur refuse de démarrer sans fournisseur SMS réel et sans clés de signature.

## Mettre à jour cette documentation

Après avoir modifié une route, dans `backend/` :

```
npm run docs:openapi
```

Cela régénère `openapi.json`. La collection Postman se met à jour à la main, ou en réimportant `openapi.json` dans Postman.
