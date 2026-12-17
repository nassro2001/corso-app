-- Demandes de devis : chargement particulier (déménagement, plusieurs trajets,
-- machine lourde…) que les offres immédiates ne couvrent pas. Le client décrit
-- son besoin ; les transporteurs répondront avec un prix (appli transporteur,
-- à venir). OPEN : en attente de réponses ; CANCELLED : retirée par le client ;
-- CLOSED : un devis a été accepté ou la demande a expiré.

CREATE TABLE courses.quote_requests (
  id            uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  client_id     uuid NOT NULL,             -- compte client (module identity)
  status        text NOT NULL DEFAULT 'OPEN'
                CHECK (status IN ('OPEN', 'CANCELLED', 'CLOSED')),
  pickup_label  text NOT NULL,
  pickup_lat    double precision NOT NULL,
  pickup_lng    double precision NOT NULL,
  dropoff_name  text NOT NULL,
  dropoff_area  text NOT NULL DEFAULT '',
  dropoff_lat   double precision NOT NULL,
  dropoff_lng   double precision NOT NULL,
  goods         text NOT NULL,
  vehicle       text,                      -- NULL : le client ne sait pas
  trips         integer NOT NULL DEFAULT 1 CHECK (trips BETWEEN 1 AND 20),
  handlers      integer NOT NULL DEFAULT 0 CHECK (handlers BETWEEN 0 AND 10),
  scheduled_at  timestamptz,               -- NULL : dès que possible
  description   text NOT NULL,
  created_at    timestamptz NOT NULL DEFAULT now(),
  updated_at    timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX quote_requests_client_idx
  ON courses.quote_requests (client_id, created_at DESC);

-- Les photos de la marchandise peuvent aussi accompagner une demande de devis.
ALTER TABLE courses.goods_photos
  ADD COLUMN quote_request_id uuid
  REFERENCES courses.quote_requests (id) ON DELETE CASCADE;
CREATE INDEX goods_photos_quote_idx
  ON courses.goods_photos (quote_request_id, created_at);

-- « En attente » : rattachée ni à une course ni à un devis.
DROP INDEX courses.goods_photos_pending_idx;
CREATE INDEX goods_photos_pending_idx ON courses.goods_photos (owner_id, created_at)
  WHERE course_id IS NULL AND quote_request_id IS NULL;
