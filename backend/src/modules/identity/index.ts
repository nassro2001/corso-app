// API publique du module : les autres modules n'importent que ce fichier.
export { IdentityModule } from './identity.module.js';
export { CurrentUser } from './auth.guard.js';
export type { AccessClaims, Role } from './tokens.js';
export { AccountDeletion } from './account-deletion.js';
export type {
  AccountDeletionStep,
  DeletionBlocker,
} from './account-deletion.js';
