-- Module Pricing : devis à prix fixe. Le prix est calculé et gardé par le
-- serveur ; la commande (étape suivante) référence le devis, jamais un prix
-- envoyé par l'appli.

CREATE TABLE pricing.quotes (
  id           uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id      uuid NOT NULL,              -- compte client (module identity)
  from_lat     double precision NOT NULL,
  from_lng     double precision NOT NULL,
  to_lat       double precision NOT NULL,
  to_lng       double precision NOT NULL,
  distance_m   integer NOT NULL CHECK (distance_m >= 0),
  duration_s   integer NOT NULL CHECK (duration_s >= 0),
  route_source text NOT NULL CHECK (route_source IN ('google', 'estimation')),
  handlers     smallint NOT NULL CHECK (handlers BETWEEN 0 AND 4),
  urgent       boolean NOT NULL,
  -- Prix par catégorie, en FCFA : {"TRUCK_3_5T": {"price": 38500, "commission": 4620}, …}
  prices       jsonb NOT NULL,
  created_at   timestamptz NOT NULL DEFAULT now(),
  expires_at   timestamptz NOT NULL
);
CREATE INDEX quotes_user_idx ON pricing.quotes (user_id, created_at DESC);
