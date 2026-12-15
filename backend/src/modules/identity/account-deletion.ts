import { Injectable } from '@nestjs/common';

/** Ce qui empêche de supprimer le compte maintenant (code d'erreur + message). */
export interface DeletionBlocker {
  error: string;
  message: string;
}

/**
 * Part d'un module dans la suppression d'un compte. Chaque module garde la
 * main sur ses propres tables : Identity ne lit jamais celles des autres.
 */
export interface AccountDeletionStep {
  /** Raison de refuser la suppression maintenant, ou null. */
  blocker(userId: string): Promise<DeletionBlocker | null>;
  /** Efface ou anonymise les données personnelles du module. */
  erase(userId: string): Promise<void>;
}

/** Les modules s'y inscrivent au démarrage (onModuleInit). */
@Injectable()
export class AccountDeletion {
  private readonly steps: AccountDeletionStep[] = [];

  register(step: AccountDeletionStep): void {
    this.steps.push(step);
  }

  async firstBlocker(userId: string): Promise<DeletionBlocker | null> {
    for (const step of this.steps) {
      const blocker = await step.blocker(userId);
      if (blocker) return blocker;
    }
    return null;
  }

  async eraseEverywhere(userId: string): Promise<void> {
    for (const step of this.steps) await step.erase(userId);
  }
}
