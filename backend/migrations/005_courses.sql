-- Module Courses : les commandes. Une course naît d'un devis (module
-- Pricing) : son prix est celui du devis, jamais un prix envoyé par l'appli.
-- Aucun paiement à la commande : le client paie au chargement (séquestre).

-- Un devis ne sert qu'à une seule commande.
ALTER TABLE pricing.quotes ADD COLUMN used_at timestamptz;

CREATE TABLE courses.courses (
  id               uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  client_id        uuid NOT NULL,            -- compte client (module identity)
  quote_id         uuid NOT NULL UNIQUE,     -- devis (module pricing)
  vehicle          text NOT NULL CHECK (vehicle IN
                     ('TRICYCLE', 'PICKUP', 'VAN', 'TRUCK_3_5T', 'TRUCK_5T', 'TRUCK_10T')),
  price            integer NOT NULL CHECK (price > 0),        -- FCFA, payé par le client
  commission       integer NOT NULL CHECK (commission >= 0),  -- FCFA, part CORSO
  handlers         smallint NOT NULL CHECK (handlers BETWEEN 0 AND 4),
  pickup_label     text NOT NULL CHECK (char_length(pickup_label) BETWEEN 1 AND 120),
  pickup_lat       double precision NOT NULL,
  pickup_lng       double precision NOT NULL,
  dropoff_name     text NOT NULL CHECK (char_length(dropoff_name) BETWEEN 1 AND 120),
  dropoff_area     text NOT NULL DEFAULT '' CHECK (char_length(dropoff_area) <= 120),
  dropoff_landmark text NOT NULL DEFAULT '' CHECK (char_length(dropoff_landmark) <= 120),
  dropoff_lat      double precision NOT NULL,
  dropoff_lng      double precision NOT NULL,
  distance_m       integer NOT NULL,
  duration_s       integer NOT NULL,
  scheduled_at     timestamptz,              -- NULL : dès que possible
  -- Code à 4 chiffres que le destinataire donne au chauffeur à la livraison :
  -- il libère le paiement. Visible seulement par le client.
  delivery_code    char(4) NOT NULL,
  status           text NOT NULL CHECK (status IN
                     ('CREATED', 'SEARCHING', 'ACCEPTED', 'EN_ROUTE', 'ARRIVED_AT_PICKUP',
                      'LOADED', 'DELIVERED', 'CLOSED', 'CANCELLED', 'DISPUTED')),
  cancel_reason    text CHECK (char_length(cancel_reason) <= 200),
  created_at       timestamptz NOT NULL DEFAULT now(),
  updated_at       timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX courses_client_idx ON courses.courses (client_id, created_at DESC);
CREATE INDEX courses_status_idx ON courses.courses (status) WHERE status = 'SEARCHING';

-- Historique des statuts (qui, quand) : utile au support et aux litiges.
CREATE TABLE courses.status_history (
  id         bigserial PRIMARY KEY,
  course_id  uuid NOT NULL REFERENCES courses.courses (id) ON DELETE CASCADE,
  status     text NOT NULL,
  actor      text NOT NULL CHECK (actor IN ('client', 'carrier', 'operator', 'system')),
  note       text,
  at         timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX status_history_course_idx ON courses.status_history (course_id, at);
