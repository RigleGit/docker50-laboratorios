FROM golang:1.27.4-alpine3.24 AS test
WORKDIR /src
COPY go.mod ./
COPY main.go main_test.go ./
RUN go test -v ./...

FROM test AS build
RUN CGO_ENABLED=0 go build -o /saludo .

FROM gcr.io/distroless/static-debian13:nonroot
COPY --from=build /saludo /saludo
ENTRYPOINT ["/saludo"]
