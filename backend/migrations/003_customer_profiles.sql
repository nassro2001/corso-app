-- Module Identity : profil du client (renseigné à la première connexion).

CREATE TABLE identity.customer_profiles (
  user_id      uuid PRIMARY KEY REFERENCES identity.users (id) ON DELETE CASCADE,
  first_name   text NOT NULL CHECK (char_length(first_name) BETWEEN 1 AND 50),
  last_name    text NOT NULL CHECK (char_length(last_name) BETWEEN 1 AND 50),
  type         text NOT NULL CHECK (type IN ('INDIVIDUAL', 'BUSINESS')),
  company_name text CHECK (char_length(company_name) BETWEEN 2 AND 100),
  created_at   timestamptz NOT NULL DEFAULT now(),
  updated_at   timestamptz NOT NULL DEFAULT now(),
  -- Une entreprise a un nom ; un particulier n'en a pas.
  CHECK ((type = 'BUSINESS') = (company_name IS NOT NULL))
);
