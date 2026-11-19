FROM nginx:1-alpine
HEALTHCHECK --interval=2s --timeout=2s --retries=2 \
  CMD wget -qO- http://127.0.0.1/ >/dev/null
