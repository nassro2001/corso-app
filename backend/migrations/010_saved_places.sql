-- Adresses enregistrées par le client (« Maison », « Entrepôt Yopougon »),
-- proposées en tête au chargement et à la livraison. Gérées dans Compte.
CREATE TABLE pricing.saved_places (
  id          uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id     uuid NOT NULL,               -- compte (module identity)
  label       text NOT NULL,               -- nom donné par le client
  name        text NOT NULL,               -- adresse
  area        text NOT NULL DEFAULT '',
  lat         double precision NOT NULL,
  lng         double precision NOT NULL,
  created_at  timestamptz NOT NULL DEFAULT now(),
  updated_at  timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX saved_places_user_idx ON pricing.saved_places (user_id, created_at);
