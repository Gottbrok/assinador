package main

import (
	"bytes"
	"encoding/json"
	"os"
	"os/exec"
	"path/filepath"
	"runtime"
	"testing"
)

// construir compila o programa com as tags pedidas num diretório temporário. No Windows o nome leva
// `.exe`: sem ele, o `CreateProcess` procura `assinador.exe` e não acha o programa.
func construir(t *testing.T, tags string) string {
	t.Helper()
	goBin, err := exec.LookPath("go")
	if err != nil {
		t.Fatal("o teste compila o programa e precisa do `go` no PATH")
	}
	nome := "assinador"
	if runtime.GOOS == "windows" {
		nome += ".exe"
	}
	saida := filepath.Join(t.TempDir(), nome)
	args := []string{"build", "-o", saida}
	if tags != "" {
		args = append(args, "-tags", tags)
	}
	cmd := exec.Command(goBin, append(args, ".")...)
	if out, err := cmd.CombinedOutput(); err != nil {
		t.Fatalf("go build %s: %v\n%s", tags, err, out)
	}
	return saida
}

// A catraca da regra 5 do CLAUDE.md: o binário de RELEASE não leva chave de teste, nem o
// carregador das chaves de desenvolvimento, nem o apoio de teste do SoftHSM ou do Windows. O de desenvolvimento
// leva o carregador (prova de que a busca por bytes enxerga o que procura).
func TestReleaseSemChaveDevNemTeste(t *testing.T) {
	if testing.Short() {
		t.Skip("compila o programa duas vezes")
	}
	bruto, err := os.ReadFile(filepath.Join("..", "..", "..", "protocolo", "fixtures", "bilhete", "chaves.json"))
	if err != nil {
		t.Fatal(err)
	}
	var chaves []struct {
		Kid string `json:"kid"`
		Jwk struct {
			X   string `json:"x"`
			Y   string `json:"y"`
			Pub string `json:"pub"`
		} `json:"jwk"`
	}
	if err := json.Unmarshal(bruto, &chaves); err != nil {
		t.Fatal(err)
	}
	proibidos := []string{
		"confidata-assinador/chaves-dev.json",
		"github.com/Gottbrok/assinador/nativo/internal/softhsmteste",
		"github.com/Gottbrok/assinador/nativo/internal/windowsteste",
		"build de DESENVOLVIMENTO",
	}
	for _, c := range chaves {
		// A ES256 pelas coordenadas, a ML-DSA-65 (PQ-F7) pelo `pub`: nenhuma chave de teste vai ao release.
		for _, parte := range []string{c.Jwk.X, c.Jwk.Y, c.Jwk.Pub} {
			if parte != "" {
				proibidos = append(proibidos, parte)
			}
		}
	}
	// Nem o ID da extensão de desenvolvimento, que qualquer um reproduz com a chave pública.
	var extensaoDev struct {
		IDChrome string `json:"idChrome"`
	}
	brutoDaExtensao, err := os.ReadFile(filepath.Join("..", "..", "..", "protocolo", "extensao-dev.json"))
	if err != nil || json.Unmarshal(brutoDaExtensao, &extensaoDev) != nil || extensaoDev.IDChrome == "" {
		t.Fatalf("protocolo/extensao-dev.json ilegível: %v", err)
	}
	proibidos = append(proibidos, extensaoDev.IDChrome)

	release, err := os.ReadFile(construir(t, ""))
	if err != nil {
		t.Fatal(err)
	}
	for _, p := range proibidos {
		if bytes.Contains(release, []byte(p)) {
			t.Errorf("o binário de release contém %q", p)
		}
	}
	dev, err := os.ReadFile(construir(t, "dev"))
	if err != nil {
		t.Fatal(err)
	}
	if !bytes.Contains(dev, []byte("confidata-assinador/chaves-dev.json")) {
		t.Fatal("o binário dev não tem o carregador: a busca por bytes não prova nada")
	}
}
