# Règles du projet CORSO

## Documentation des API : toujours à jour, partout

Dès qu'une route de l'API est ajoutée, modifiée ou supprimée (URL, méthode,
corps, réponses, codes d'erreur, authentification), dans la même modification :

1. Mettre à jour les décorateurs OpenAPI du contrôleur (`@ApiOperation`,
   `@ApiBody`, réponses avec exemples).
2. Régénérer `docs/api/openapi.json` : dans `backend/`, `npm run docs:openapi`.
3. Mettre à jour `docs/api/CORSO.postman_collection.json` (requête, exemples
   de réponses succès et erreurs, scripts qui enregistrent les jetons).
4. Mettre à jour la collection **« CORSO API »** dans Postman, via le
   connecteur Postman : ajouter, modifier ou supprimer la requête
   correspondante pour qu'elle reflète exactement l'API.
5. Mettre à jour le tableau des routes de `docs/api/README.md`.

Une modification d'API n'est pas terminée tant que ces cinq points ne sont
pas faits. Si le connecteur Postman n'est pas disponible dans la session,
le dire explicitement à mehdi : la collection Postman est alors en retard.

## Design des interfaces : skill « apple-design »

Toute nouvelle interface (ou refonte d'écran) de l'appli client et de
l'appli transporteur suit le skill `.claude/skills/apple-design` (Human
Interface Guidelines d'Apple) pour être conforme à iOS :

- avant de coder un écran, charger les fiches indiquées par le skill
  (accessibilité, mise en page, typographie, couleur, `designing-for-ios`,
  `cross-platform` pour Flutter, puis celles des composants à l'écran) ;
- après l'avoir codé, faire la revue du skill (5 angles) et corriger les
  points Critiques et Élevés avant de le présenter à mehdi ;
- garder l'identité CORSO (orange, bleu nuit, Saira/Manrope) dans les
  couleurs, les titres et quelques moments forts ; navigation et contrôles
  suivent les conventions de la plateforme ;
- tailles minimales : cibles tactiles de 44 × 44 pt, texte courant à
  17 pt, contraste 4,5:1 pour le texte normal.

## Autres règles

- Répondre à mehdi en français.
- Un écran validé dans le canevas de design est codé tout de suite, sans
  attendre de demande explicite.
- L'API tourne sur le port 3001 (le port 3000 est pris par un autre projet).
