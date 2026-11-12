-- Module Identity : comptes, codes de connexion (OTP) et sessions.
-- Les codes et les jetons de renouvellement ne sont JAMAIS stockés en clair.

CREATE TABLE identity.users (
  id            uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  phone         text UNIQUE,                 -- E.164 : +2250708123456
  email         text UNIQUE,                 -- en minuscules
  role          text NOT NULL DEFAULT 'client'
                CHECK (role IN ('client', 'carrier', 'operator', 'admin')),
  status        text NOT NULL DEFAULT 'active'
                CHECK (status IN ('active', 'suspended')),
  created_at    timestamptz NOT NULL DEFAULT now(),
  last_login_at timestamptz,
  CHECK (phone IS NOT NULL OR email IS NOT NULL)
);

CREATE TABLE identity.otp_challenges (
  id           uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  channel      text NOT NULL CHECK (channel IN ('sms', 'email')),
  destination  text NOT NULL,                -- numéro E.164 ou e-mail normalisé
  code_hash    text NOT NULL,                -- HMAC-SHA256(poivre, destination:code)
  attempts     int  NOT NULL DEFAULT 0,
  expires_at   timestamptz NOT NULL,
  consumed_at  timestamptz,
  created_at   timestamptz NOT NULL DEFAULT now(),
  ip           text
);
CREATE INDEX otp_challenges_destination_idx
  ON identity.otp_challenges (destination, created_at DESC);

CREATE TABLE identity.sessions (
  id                    uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id               uuid NOT NULL REFERENCES identity.users (id),
  refresh_hash          text NOT NULL UNIQUE,  -- SHA-256 du jeton actuel
  previous_refresh_hash text UNIQUE,           -- jeton précédent : sa réutilisation = vol
  device_name           text,
  user_agent            text,
  ip                    text,
  created_at            timestamptz NOT NULL DEFAULT now(),
  last_used_at          timestamptz NOT NULL DEFAULT now(),
  expires_at            timestamptz NOT NULL,
  revoked_at            timestamptz,
  revoked_reason        text
);
CREATE INDEX sessions_user_idx ON identity.sessions (user_id) WHERE revoked_at IS NULL;
