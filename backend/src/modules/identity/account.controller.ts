import {
  ConflictException,
  Controller,
  Delete,
  ForbiddenException,
  HttpCode,
  Inject,
} from '@nestjs/common';
import {
  ApiBearerAuth,
  ApiConflictResponse,
  ApiForbiddenResponse,
  ApiNoContentResponse,
  ApiOperation,
  ApiTags,
  ApiUnauthorizedResponse,
} from '@nestjs/swagger';
import { AccountDeletion } from './account-deletion.js';
import { CurrentUser } from './auth.guard.js';
import { ErrorResponse } from './auth.dto.js';
import { IdentityRepository } from './identity.repository.js';
import type { AccessClaims } from './tokens.js';

@ApiTags('Compte')
@ApiBearerAuth()
@Controller('moi')
export class AccountController {
  constructor(
    @Inject(IdentityRepository) private readonly repo: IdentityRepository,
    @Inject(AccountDeletion) private readonly deletion: AccountDeletion,
  ) {}

  @Delete()
  @HttpCode(204)
  @ApiOperation({
    summary: 'Supprimer mon compte',
    description:
      "Définitif. Efface le profil, le numéro ou l'e-mail, les codes et toutes les " +
      'sessions (tous les appareils sont déconnectés). Les commandes en attente ' +
      "d'un transporteur sont annulées. Les courses passées restent pour la " +
      'comptabilité (montants, dates, transporteur), adresses effacées et ' +
      'positions arrondies à environ 1 km. Le même numéro peut ensuite créer un ' +
      "compte neuf. Refusé (409 COURSE_EN_COURS) tant qu'une course est acceptée, " +
      'en route, chargée, livrée sans être clôturée, ou en litige.',
  })
  @ApiNoContentResponse({ description: 'Compte supprimé.' })
  @ApiUnauthorizedResponse({
    type: ErrorResponse,
    description: 'NON_AUTHENTIFIE.',
  })
  @ApiForbiddenResponse({
    type: ErrorResponse,
    description:
      'RESERVE_AUX_CLIENTS (les transporteurs passent par le support).',
  })
  @ApiConflictResponse({
    type: ErrorResponse,
    description: "COURSE_EN_COURS : une course doit d'abord se terminer.",
  })
  async remove(@CurrentUser() user: AccessClaims): Promise<void> {
    if (user.role !== 'client') {
      throw new ForbiddenException({
        error: 'RESERVE_AUX_CLIENTS',
        message:
          "Seul un compte client peut être supprimé depuis l'appli. Contactez le support.",
      });
    }
    const blocker = await this.deletion.firstBlocker(user.userId);
    if (blocker) throw new ConflictException(blocker);
    await this.deletion.eraseEverywhere(user.userId);
    await this.repo.eraseUser(user.userId);
  }
}
