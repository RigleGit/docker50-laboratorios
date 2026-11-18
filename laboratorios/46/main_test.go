package main

import "testing"

func TestSaludo(t *testing.T) {
	casos := []struct {
		nombre   string
		esperado string
	}{
		{"Ana", "Hola, Ana!"},
		{"", "Hola, mundo!"},
	}
	for _, c := range casos {
		if obtenido := Saludo(c.nombre); obtenido != c.esperado {
			t.Errorf("Saludo(%q) = %q, esperaba %q", c.nombre, obtenido, c.esperado)
		}
	}
}
