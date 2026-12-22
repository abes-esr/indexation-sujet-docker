FROM ollama/ollama:latest

# Copie du Modelfile contenant les consignes obligatoires (politique de dev Abes)
# et du script de démarrage qui réapplique automatiquement le modèle dédié.
COPY Modelfile.abes-dev /etc/ollama/Modelfile.abes-dev
COPY entrypoint.sh /usr/local/bin/ollama-entrypoint.sh

# Normalise les fins de ligne en LF (utile si le build est lancé depuis Windows)
# et rend le script exécutable.
RUN sed -i 's/\r$//' /usr/local/bin/ollama-entrypoint.sh && \
    chmod +x /usr/local/bin/ollama-entrypoint.sh

ENTRYPOINT ["/usr/local/bin/ollama-entrypoint.sh"]
