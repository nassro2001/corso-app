import {
  Body,
  Controller,
  ForbiddenException,
  Get,
  Inject,
  NotFoundException,
  Put,
} from '@nestjs/common';
import {
  ApiBadRequestResponse,
  ApiBearerAuth,
  ApiBody,
  ApiForbiddenResponse,
  ApiNotFoundResponse,
  ApiOkResponse,
  ApiOperation,
  ApiTags,
  ApiUnauthorizedResponse,
} from '@nestjs/swagger';
import { CurrentUser } from './auth.guard.js';
import { ErrorResponse, parseBody } from './auth.dto.js';
import { IdentityRepository, type ProfileRow } from './identity.repository.js';
import { ProfileBody, ProfileResponse, profileSchema } from './profile.dto.js';
import type { AccessClaims } from './tokens.js';

function toResponse(row: ProfileRow): ProfileResponse {
  return {
    firstName: row.first_name,
    lastName: row.last_name,
    type: row.type,
    companyName: row.company_name,
    updatedAt: row.updated_at.toISOString(),
  };
}

/** Seuls les clients ont ce profil (les transporteurs auront le leur). */
function requireClient(user: AccessClaims): void {
  if (user.role !== 'client') {
    throw new ForbiddenException({
      error: 'RESERVE_AUX_CLIENTS',
      message: 'Ce profil est réservé aux comptes clients.',
    });
  }
}

@ApiTags('Compte')
@ApiBearerAuth()
@Controller('moi/profil')
export class ProfileController {
  constructor(
    @Inject(IdentityRepository) private readonly repo: IdentityRepository,
  ) {}

  @Get()
  @ApiOperation({
    summary: 'Mon profil',
    description:
      "Profil du client connecté. 404 PROFIL_ABSENT tant qu'il ne l'a pas renseigné (l'appli ouvre alors l'écran Profil).",
  })
  @ApiOkResponse({ type: ProfileResponse })
  @ApiNotFoundResponse({ type: ErrorResponse, description: 'PROFIL_ABSENT.' })
  @ApiUnauthorizedResponse({
    type: ErrorResponse,
    description: 'NON_AUTHENTIFIE.',
  })
  @ApiForbiddenResponse({
    type: ErrorResponse,
    description: 'RESERVE_AUX_CLIENTS.',
  })
  async get(@CurrentUser() user: AccessClaims): Promise<ProfileResponse> {
    requireClient(user);
    const row = await this.repo.findProfile(user.userId);
    if (!row) {
      throw new NotFoundException({
        error: 'PROFIL_ABSENT',
        message: "Le profil n'est pas encore renseigné.",
      });
    }
    return toResponse(row);
  }

  @Put()
  @ApiOperation({
    summary: 'Enregistrer mon profil',
    description:
      'Crée le profil à la première connexion, puis le remplace à chaque modification. ' +
      'Les espaces en trop sont retirés.',
  })
  @ApiBody({ type: ProfileBody })
  @ApiOkResponse({ type: ProfileResponse, description: 'Profil enregistré.' })
  @ApiBadRequestResponse({
    type: ErrorResponse,
    description: 'REQUETE_INVALIDE (détail champ par champ dans « details »).',
  })
  @ApiUnauthorizedResponse({
    type: ErrorResponse,
    description: 'NON_AUTHENTIFIE.',
  })
  @ApiForbiddenResponse({
    type: ErrorResponse,
    description: 'RESERVE_AUX_CLIENTS.',
  })
  async save(
    @CurrentUser() user: AccessClaims,
    @Body() body: unknown,
  ): Promise<ProfileResponse> {
    requireClient(user);
    const input = parseBody(profileSchema, body);
    return toResponse(await this.repo.saveProfile(user.userId, input));
  }
}
