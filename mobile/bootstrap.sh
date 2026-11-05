#!/usr/bin/env sh
# Régénère les dossiers natifs (android/, ios/) des applis sans toucher à lib/ ni test/.
set -e
cd "$(dirname "$0")"
(cd client_app && flutter create --org ci.corso --project-name corso_client --platforms android,ios .)
(cd driver_app && flutter create --org ci.corso --project-name corso_driver --platforms android .)
for dir in packages/corso_core client_app driver_app; do (cd "$dir" && flutter pub get); done
