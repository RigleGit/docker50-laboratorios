FROM golang:1.27.4-alpine3.24 AS compilar
WORKDIR /src
COPY app/go.mod app/main.go ./
RUN CGO_ENABLED=0 go build -ldflags="-s -w" -o /servidor .

FROM gcr.io/distroless/static-debian13:nonroot
COPY --from=compilar /servidor /servidor
EXPOSE 8080
ENTRYPOINT ["/servidor"]
