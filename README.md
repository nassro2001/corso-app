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

## Démarrer en local

Serveur :

```bash
docker compose up -d db
cd backend
cp .env.example .env
npm ci
DATABASE_URL=postgres://corso:corso@localhost:5432/corso npm run db:migrate
npm run start:dev          # http://localhost:3000/api/health
npm test                   # tests unitaires + règle d'architecture
npm run test:e2e           # nécessite la base
```

Applis mobiles (Flutter 3.47 ou plus) :

```bash
cd mobile/client_app       # ou mobile/driver_app
flutter pub get
flutter run --dart-define=API_BASE_URL=http://10.0.2.2:3000/api
flutter test
```

`10.0.2.2` est l'adresse de votre machine vue depuis l'émulateur Android.

## À faire avant la production

- Remplacer les tarifs d'exemple de `backend/src/modules/pricing/tariff.repository.ts` par la grille du client.
- Ajouter le déploiement sur AWS (étape `deploy` de la CI) une fois l'infrastructure créée.
- Remplacer les icônes et les couleurs par celles de la charte CORSO.
