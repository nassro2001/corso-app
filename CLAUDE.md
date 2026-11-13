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

## Autres règles

- Répondre à mehdi en français.
- Un écran validé dans le canevas de design est codé tout de suite, sans
  attendre de demande explicite.
- L'API tourne sur le port 3001 (le port 3000 est pris par un autre projet).
