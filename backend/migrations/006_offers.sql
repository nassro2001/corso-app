-- Nouveau modèle (synthèse du gérant, décembre 2026) : CORSO n'impose plus de
-- prix. Chaque transporteur enregistre SES tarifs ; le client compare les
-- offres et en choisit une. L'ancienne table pricing.quotes n'est plus
-- alimentée, mais gardée : d'anciennes commandes y font référence.

-- --- Transporteurs et leurs tarifs ------------------------------------------
CREATE TABLE carriers.carriers (
  id           uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id      uuid UNIQUE,                -- compte (module identity)
  display_name text NOT NULL CHECK (char_length(display_name) BETWEEN 2 AND 80),
  short_name   text NOT NULL CHECK (char_length(short_name) BETWEEN 1 AND 40),
  -- Seuls les transporteurs vérifiés par l'admin apparaissent dans les offres.
  status       text NOT NULL DEFAULT 'pending'
               CHECK (status IN ('pending', 'approved', 'suspended')),
  available    boolean NOT NULL DEFAULT false,
  lat          double precision,           -- dernière position connue
  lng          double precision,
  rating       numeric(2, 1) CHECK (rating BETWEEN 1 AND 5),  -- NULL : pas encore noté
  trips        integer NOT NULL DEFAULT 0 CHECK (trips >= 0),
  -- Transporteur fictif de développement (npm run db:seed:dev).
  is_demo      boolean NOT NULL DEFAULT false,
  created_at   timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX carriers_open_idx ON carriers.carriers (lat, lng)
  WHERE status = 'approved' AND available;

CREATE TABLE carriers.tariffs (
  carrier_id          uuid NOT NULL REFERENCES carriers.carriers (id) ON DELETE CASCADE,
  vehicle             text NOT NULL CHECK (vehicle IN
                        ('TRICYCLE', 'PICKUP', 'VAN', 'TRUCK_3_5T', 'TRUCK_5T', 'TRUCK_10T')),
  base_fare           integer NOT NULL CHECK (base_fare >= 0),            -- FCFA
  per_km              integer NOT NULL CHECK (per_km >= 0),
  handling_per_person integer NOT NULL DEFAULT 0 CHECK (handling_per_person >= 0),
  waiting_per_15min   integer NOT NULL DEFAULT 0 CHECK (waiting_per_15min >= 0),
  updated_at          timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (carrier_id, vehicle)
);

-- --- Réglages CORSO (une seule ligne), modifiables par l'admin --------------
CREATE TABLE pricing.settings (
  only_row             boolean PRIMARY KEY DEFAULT true CHECK (only_row),
  commission_rate      numeric(4, 3) NOT NULL CHECK (commission_rate BETWEEN 0 AND 0.5),
  free_waiting_minutes integer NOT NULL CHECK (free_waiting_minutes >= 0),
  rounding_step        integer NOT NULL CHECK (rounding_step > 0),
  updated_at           timestamptz NOT NULL DEFAULT now()
);
INSERT INTO pricing.settings (commission_rate, free_waiting_minutes, rounding_step)
VALUES (0.10, 30, 500);

-- --- Demandes et offres -------------------------------------------------------
CREATE TABLE pricing.offer_requests (
  id              uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id         uuid NOT NULL,            -- compte client (module identity)
  from_lat        double precision NOT NULL,
  from_lng        double precision NOT NULL,
  to_lat          double precision NOT NULL,
  to_lng          double precision NOT NULL,
  goods           text NOT NULL CHECK (goods IN
                    ('FURNITURE', 'MATERIALS', 'FOOD', 'PARCELS', 'APPLIANCES', 'OTHER')),
  vehicle         text NOT NULL,            -- plus petit véhicule qui convient
  handlers        smallint NOT NULL CHECK (handlers BETWEEN 0 AND 4),
  scheduled_at    timestamptz,              -- NULL : dès que possible
  distance_m      integer NOT NULL CHECK (distance_m >= 0),
  duration_s      integer NOT NULL CHECK (duration_s >= 0),
  route_source    text NOT NULL CHECK (route_source IN ('google', 'estimation')),
  created_at      timestamptz NOT NULL DEFAULT now(),
  expires_at      timestamptz NOT NULL,
  -- Une demande ne donne qu'une commande.
  chosen_offer_id uuid,
  used_at         timestamptz
);
CREATE INDEX offer_requests_user_idx ON pricing.offer_requests (user_id, created_at DESC);

CREATE TABLE pricing.offers (
  id                uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  request_id        uuid NOT NULL REFERENCES pricing.offer_requests (id) ON DELETE CASCADE,
  carrier_id        uuid NOT NULL,          -- transporteur (module carriers)
  carrier_name      text NOT NULL,
  vehicle           text NOT NULL,
  transport         integer NOT NULL CHECK (transport >= 0),
  handling          integer NOT NULL CHECK (handling >= 0),
  waiting_per_15min integer NOT NULL CHECK (waiting_per_15min >= 0),
  price             integer NOT NULL CHECK (price > 0 AND price = transport + handling),
  commission        integer NOT NULL CHECK (commission >= 0),
  UNIQUE (request_id, carrier_id)
);

-- --- Commandes : nées d'une offre, plus d'un devis CORSO --------------------
ALTER TABLE courses.courses
  ALTER COLUMN quote_id DROP NOT NULL,
  ADD COLUMN offer_id     uuid UNIQUE,
  ADD COLUMN carrier_id   uuid,
  ADD COLUMN carrier_name text,
  ADD COLUMN goods        text,
  ADD CONSTRAINT courses_origin_check
    CHECK (quote_id IS NOT NULL
           OR (offer_id IS NOT NULL AND carrier_id IS NOT NULL
               AND carrier_name IS NOT NULL AND goods IS NOT NULL));
