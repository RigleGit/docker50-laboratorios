FROM nginx:1.30.6-alpine
HEALTHCHECK --interval=2s --timeout=2s --retries=2 \
  CMD wget -qO- http://127.0.0.1/ >/dev/null
