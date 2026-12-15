-- Suppression de compte (exigée par l'App Store). Le compte n'est pas effacé
-- de la table : il passe à « deleted », sans numéro ni e-mail, pour que les
-- courses passées (montants, dates, transporteur) restent en comptabilité.
-- Le même numéro peut ensuite créer un compte neuf.

ALTER TABLE identity.users
  DROP CONSTRAINT users_status_check,
  ADD CONSTRAINT users_status_check
    CHECK (status IN ('active', 'suspended', 'deleted')),
  DROP CONSTRAINT users_check,
  ADD CONSTRAINT users_contact_check
    CHECK (status = 'deleted' OR phone IS NOT NULL OR email IS NOT NULL),
  ADD COLUMN deleted_at timestamptz;
