package main

import (
	"database/sql"
	"encoding/json"
	"log"
	"net/http"
	"os"
	"strings"

	_ "github.com/jackc/pgx/v5/stdlib"
)

type nota struct {
	ID    int    `json:"id"`
	Texto string `json:"texto"`
}

func main() {
	// Modo "salud": lo usa el healthcheck de Compose, porque la imagen no tiene shell ni curl.
	if len(os.Args) > 1 && os.Args[1] == "salud" {
		resp, err := http.Get("http://127.0.0.1:8080/salud")
		if err != nil || resp.StatusCode != http.StatusOK {
			os.Exit(1)
		}
		return
	}

	// La contraseña llega como archivo (secreto de Compose), no como variable de entorno.
	clave, err := os.ReadFile(os.Getenv("DB_PASSWORD_FILE"))
	if err != nil {
		log.Fatal(err)
	}
	dsn := os.Getenv("DB_DSN") + " password=" + strings.TrimSpace(string(clave))
	db, err := sql.Open("pgx", dsn)
	if err != nil {
		log.Fatal(err)
	}

	http.HandleFunc("GET /salud", func(w http.ResponseWriter, r *http.Request) {
		if err := db.Ping(); err != nil {
			http.Error(w, err.Error(), http.StatusServiceUnavailable)
		}
	})

	http.HandleFunc("GET /api/notas", func(w http.ResponseWriter, r *http.Request) {
		filas, err := db.Query("SELECT id, texto FROM notas ORDER BY id")
		if err != nil {
			http.Error(w, err.Error(), http.StatusInternalServerError)
			return
		}
		defer filas.Close()
		notas := []nota{}
		for filas.Next() {
			var n nota
			if err := filas.Scan(&n.ID, &n.Texto); err != nil {
				http.Error(w, err.Error(), http.StatusInternalServerError)
				return
			}
			notas = append(notas, n)
		}
		w.Header().Set("Content-Type", "application/json")
		json.NewEncoder(w).Encode(notas)
	})

	http.HandleFunc("POST /api/notas", func(w http.ResponseWriter, r *http.Request) {
		var n nota
		r.Body = http.MaxBytesReader(w, r.Body, 1<<16)
		if err := json.NewDecoder(r.Body).Decode(&n); err != nil || n.Texto == "" {
			http.Error(w, `{"error":"falta el campo texto"}`, http.StatusBadRequest)
			return
		}
		err := db.QueryRow("INSERT INTO notas (texto) VALUES ($1) RETURNING id", n.Texto).Scan(&n.ID)
		if err != nil {
			http.Error(w, err.Error(), http.StatusInternalServerError)
			return
		}
		w.Header().Set("Content-Type", "application/json")
		w.WriteHeader(http.StatusCreated)
		json.NewEncoder(w).Encode(n)
	})

	log.Println("API escuchando en :8080")
	log.Fatal(http.ListenAndServe(":8080", nil))
}
