#!/bin/sh
# Point d'entrée personnalisé pour le conteneur Ollama (indexation-sujet-llm).
# Démarre le serveur Ollama, puis crée/met à jour le modèle dédié Abes (ex: qwen4-abes)
# à partir du Modelfile monté ou embarqué dans l'image, sans jamais bloquer le serveur
# si le modèle de base n'est pas encore téléchargé dans le volume persistant.

set -eu

BASE_MODEL="${OLLAMA_ABES_BASE_MODEL:-ministral-3:14b}"
TARGET_MODEL="${OLLAMA_ABES_MODEL:-ministral-3-14b-abes}"
AUTO_PULL="${OLLAMA_ABES_AUTO_PULL:-false}"
CONTEXT_LENGTH="${OLLAMA_CONTEXT_LENGTH:-32768}"
MODELFILE_SRC="/etc/ollama/Modelfile.abes-dev"
MODELFILE_TMP="/tmp/Modelfile.abes-dev.generated"

# Relaye proprement les signaux d'arrêt Docker (SIGTERM/SIGINT) au serveur Ollama.
cleanup() {
  if [ -n "${OLLAMA_PID:-}" ]; then
    kill -TERM "$OLLAMA_PID" 2>/dev/null || true
    wait "$OLLAMA_PID" 2>/dev/null || true
  fi
}

# Attend que l'API locale d'Ollama soit prête à répondre aux commandes CLI.
wait_for_ollama() {
  attempts=0
  max_attempts=60
  while [ "$attempts" -lt "$max_attempts" ]; do
    if ollama list >/dev/null 2>&1; then
      return 0
    fi
    attempts=$((attempts + 1))
    sleep 1
  done
  echo "[ollama-entrypoint] ERREUR : Ollama n'a pas répondu dans le délai imparti." >&2
  return 1
}

# Vérifie si un modèle donné (avec ou sans tag :latest) est présent localement.
model_exists() {
  model_name="$1"
  ollama list 2>/dev/null | awk 'NR>1 {print $1}' | grep -Eq "^${model_name}(:latest)?$"
}

# Génère le Modelfile effectif en injectant BASE_MODEL dans la directive FROM,
# puis crée ou met à jour le modèle cible dans Ollama.
sync_abes_model() {
  if [ ! -f "$MODELFILE_SRC" ]; then
    echo "[ollama-entrypoint] Modelfile introuvable ($MODELFILE_SRC), synchronisation ignorée." >&2
    return 0
  fi

  if ! model_exists "$BASE_MODEL"; then
    if [ "$AUTO_PULL" = "true" ]; then
      echo "[ollama-entrypoint] Modèle de base '$BASE_MODEL' absent, téléchargement en cours..."
      if ! ollama pull "$BASE_MODEL"; then
        echo "[ollama-entrypoint] AVERTISSEMENT : échec du pull de '$BASE_MODEL'. Modèle '$TARGET_MODEL' non créé." >&2
        return 0
      fi
    else
      echo "[ollama-entrypoint] Modèle de base '$BASE_MODEL' absent du volume /root/.ollama."
      echo "[ollama-entrypoint] Modèle '$TARGET_MODEL' ignoré pour ne pas bloquer Ollama (puller '$BASE_MODEL' puis relancer le conteneur)."
      return 0
    fi
  fi

  # Remplace la directive FROM et num_ctx par les valeurs configurées en environnement.
  sed -e "s|^FROM .*|FROM ${BASE_MODEL}|" \
      -e "s|^PARAMETER num_ctx .*|PARAMETER num_ctx ${CONTEXT_LENGTH}|" \
      "$MODELFILE_SRC" > "$MODELFILE_TMP"

  echo "[ollama-entrypoint] Application des consignes Abes : création/mise à jour de '$TARGET_MODEL' depuis '$BASE_MODEL'..."
  if ollama create "$TARGET_MODEL" -f "$MODELFILE_TMP"; then
    echo "[ollama-entrypoint] Modèle '$TARGET_MODEL' prêt."
  else
    echo "[ollama-entrypoint] AVERTISSEMENT : échec de 'ollama create $TARGET_MODEL'." >&2
  fi
  rm -f "$MODELFILE_TMP"
}

trap cleanup INT TERM

# Lance le serveur Ollama en arrière-plan afin de pouvoir exécuter ollama create.
ollama serve &
OLLAMA_PID=$!

if wait_for_ollama; then
  sync_abes_model
fi

# Garde le processus principal Ollama au premier plan.
wait "$OLLAMA_PID"
