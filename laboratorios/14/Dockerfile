FROM alpine:3.24.4
ARG VERSION=1.0
ENV SALUDO=Hola
RUN echo "$VERSION" > /version.txt
CMD ["sh", "-c", "echo $SALUDO, versión $(cat /version.txt); echo VERSION=${VERSION:-no definida}"]
