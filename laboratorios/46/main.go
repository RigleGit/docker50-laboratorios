package main

import (
	"fmt"
	"os"
)

// Saludo devuelve el mensaje de bienvenida para un nombre.
func Saludo(nombre string) string {
	if nombre == "" {
		nombre = "mundo"
	}
	return "Hola, " + nombre + "!"
}

func main() {
	nombre := ""
	if len(os.Args) > 1 {
		nombre = os.Args[1]
	}
	fmt.Println(Saludo(nombre))
}
