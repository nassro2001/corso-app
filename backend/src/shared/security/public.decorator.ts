import { SetMetadata } from '@nestjs/common';

export const IS_PUBLIC = 'corso:isPublic';

/**
 * Route accessible sans être connecté. Toutes les autres routes de l'API
 * exigent une session (garde globale du module Identity).
 */
export const Public = () => SetMetadata(IS_PUBLIC, true);
