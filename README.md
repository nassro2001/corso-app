# CORSO

Plateforme de commande de transport de marchandises par camion en Côte d'Ivoire : une appli client, une appli transporteur (CORSO Partner), un back-office et une API.

Le périmètre du MVP est celui du document de cadrage v2 signé par le client.

## Structure du dépôt

| Dossier | Contenu |
| --- | --- |
| `backend/` | API NestJS (TypeScript), monolithe modulaire, PostgreSQL |
| `mobile/client_app/` | Appli client Flutter (Android et iOS) |
| `mobile/driver_app/` | Appli transporteur Flutter (Android) |
| `mobile/packages/corso_core/` | Code Dart partagé : modèles, client API, thème |
| `docker-compose.yml` | PostgreSQL + API pour le développement local |
| `.gitlab-ci.yml` | Lint, tests et build à chaque push |
| `corso.code-workspace` | Espace de travail VS Code : une racine par projet |

## Ouvrir dans VS Code

Ouvrir `corso.code-workspace` (Fichier › Ouvrir l'espace de travail à partir d'un fichier…). Chaque projet apparaît comme une racine séparée (backend, client_app, driver_app, corso_core, racine du dépôt) avec ses propres réglages et outils : Prettier + oxlint pour le backend, Dart/Flutter pour les applis. VS Code propose d'installer les extensions recommandées à la première ouverture.

On peut aussi ouvrir un seul dossier (par exemple `backend/` ou `mobile/client_app/`) : ses réglages sont dans son propre `.vscode/`.

## Architecture du serveur

Une seule application, découpée en 8 modules dans `backend/src/modules/` :
identity, carriers, courses, pricing, matching, payments, notifications, backoffice.

Trois règles permettent de sortir plus tard un module en microservice sans tout réécrire :

1. **Un module n'importe un autre module que par son `index.ts`** (son API publique). Le test `backend/test/architecture.spec.ts` fait échouer la CI sinon.
2. **Chaque module a son propre schéma PostgreSQL** (`backend/migrations/`) et ne lit jamais les tables d'un autre.
3. **Les modules communiquent par événements** via `DomainEventBus` (`backend/src/shared/events/`). L'implémentation actuelle est en mémoire ; elle sera remplacée par Amazon SQS/SNS si besoin.

## Première installation (une seule fois)

Deux éléments générés ne sont pas encore dans le dépôt : le fichier de verrouillage npm et les dossiers natifs Android/iOS des applis. Depuis la racine du dépôt :

```bash
npm install -g npm@11      # npm 10 plante sur ce projet
(cd backend && npm install)
./mobile/bootstrap.sh      # régénère android/ et ios/ sans toucher au code Dart
git add backend/package-lock.json mobile && git commit -m "Ajoute le lockfile npm et les dossiers natifs" && git push
```

## Documentation des API

Chaque route est décrite dans [docs/api](docs/api/README.md) : collection Postman prête à l'emploi et description OpenAPI. Serveur lancé en développement : <http://localhost:3001/api/docs>.

## Démarrer en local

Serveur :

```bash
docker compose up -d db mailpit   # base + fausse boîte mail
cd backend
cp .env.example .env
npm ci
npm run db:migrate         # lit backend/.env
npm run db:seed:dev        # transporteurs fictifs autour d'Abidjan (local seulement)
npm run start:dev          # http://localhost:3001/api/health (lit aussi backend/.env)
npm test                   # tests unitaires + règle d'architecture
npm run test:e2e           # nécessite la base
```

Applis mobiles (Flutter 3.47 ou plus) :

```bash
cd mobile/client_app       # ou mobile/driver_app
flutter pub get
flutter run --dart-define=API_BASE_URL=http://10.0.2.2:3001/api
flutter test
```

Les e-mails envoyés par le serveur en développement (codes de connexion) arrivent dans Mailpit, une fausse boîte mail locale : <http://localhost:8025>. Rien ne part sur Internet.

`10.0.2.2` est l'adresse de votre machine vue depuis l'émulateur Android. L'appli client se connecte au vrai serveur (lancez-le d'abord) : le code de connexion s'affiche dans le terminal du serveur tant que les SMS Orange ne sont pas configurés.

Démonstration sans serveur (faux services, code `123456`) : `flutter run --dart-define=CORSO_DEMO=true`.

Sécurité réseau : la version de production n'accepte que HTTPS (refusé au démarrage sinon, et `usesCleartextTraffic=false` sur Android). Le HTTP vers `10.0.2.2` / `localhost` n'est autorisé que dans la version de développement.

## À faire avant la production

- Construire l'appli transporteur (tarifs, disponibilité, confirmation des courses) : sans transporteurs inscrits, il n'y a pas d'offres.
- Ajouter le déploiement sur AWS (étape `deploy` de la CI) une fois l'infrastructure créée.
- Remplacer les icônes et les couleurs par celles de la charte CORSO.
