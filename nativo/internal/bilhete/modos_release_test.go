//go:build !dev

package bilhete

import (
	"maps"
	"testing"
	"time"
)

// O release exige o par da Confidata, que emite os dois bilhetes em produção desde 2026-12-14, e
// segue no `classico` para o uShield, que emite só o ES256. Os casos do contrato com exatamente
// estes modos dão o resultado da referência também com o mapa do release.
func TestModosDoReleaseExigemOParDaConfidata(t *testing.T) {
	esperado := map[string]Modo{"confidata": ModoHibrido, "ushield": ModoClassico}
	if !maps.Equal(ModosDoPrograma, esperado) {
		t.Fatalf("modos do release: %v, esperado %v", ModosDoPrograma, esperado)
	}
	chaves := chavesDasFixtures(t)
	casos := map[string]bool{
		"hibrido-com-o-par-valido":               true,
		"hibrido-so-o-bilhete":                   true,
		"hibrido-so-o-pq":                        true,
		"ushield-classico-com-confidata-hibrido": true,
	}
	vistos := 0
	for _, c := range casosDoParDasFixtures(t) {
		if !casos[c.Nome] {
			continue
		}
		vistos++
		if !maps.Equal(c.Entrada.Modos, esperado) {
			t.Fatalf("%s: o caso mudou de modos (%v)", c.Nome, c.Entrada.Modos)
		}
		r := ConferirPar(Par{Bilhete: c.Bilhete, BilhetePq: c.BilhetePq}, chaves, Entrada{
			Origem:            c.Entrada.Origem,
			Digest:            c.Entrada.Digest,
			CertificadoSha256: c.Entrada.CertificadoSha256,
			Agora:             time.Unix(c.Entrada.Agora, 0),
		}, ModosDoPrograma)
		if r.OK != c.Esperado.OK || (!r.OK && string(r.Etapa) != c.Esperado.Etapa) {
			t.Fatalf("%s: ok=%v etapa=%s, esperado ok=%v etapa=%s", c.Nome, r.OK, r.Etapa, c.Esperado.OK, c.Esperado.Etapa)
		}
	}
	if vistos != len(casos) {
		t.Fatalf("achei %d de %d casos do contrato", vistos, len(casos))
	}
}
