FROM alpine:3.24.4
LABEL dl50.lab="16" \
      org.opencontainers.image.title="Aplicación sin root"
RUN addgroup -S app && adduser -S -G app app
WORKDIR /app
COPY --chown=app:app hola.sh .
USER app
CMD ["sh", "hola.sh"]
