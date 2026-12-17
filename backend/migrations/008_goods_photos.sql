-- Photos de la marchandise, ajoutées par le client dans « Votre demande »
-- puis visibles dans le suivi (et plus tard par le transporteur).
-- Envoyées AVANT la commande (course_id NULL), puis rattachées à la course.
-- Stockées en base pour l'instant (≤ 2 Mo chacune, 4 par course au plus) ;
-- à déplacer vers un stockage de fichiers (S3) avant la mise en production.

CREATE TABLE courses.goods_photos (
  id           uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  owner_id     uuid NOT NULL,              -- compte client (module identity)
  course_id    uuid REFERENCES courses.courses (id) ON DELETE CASCADE,
  content_type text NOT NULL CHECK (content_type IN ('image/jpeg', 'image/png', 'image/webp')),
  bytes        bytea NOT NULL,
  created_at   timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX goods_photos_course_idx ON courses.goods_photos (course_id, created_at);
CREATE INDEX goods_photos_pending_idx ON courses.goods_photos (owner_id, created_at)
  WHERE course_id IS NULL;
