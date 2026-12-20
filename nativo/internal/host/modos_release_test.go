//go:build !dev

package host

import (
	"context"
	"testing"
)

// No release, sem `Modos` no host vale o do build: a Confidata exige o par, então o bilhete ES256
// sozinho dela para na etapa `modo`, nas duas operações, sem chegar ao provedor.
func TestReleaseRecusaOBilheteSoClassicoDaConfidata(t *testing.T) {
	c := novoCenario(t, true)
	c.host.Modos = nil
	digest := resumo("documento")
	for _, op := range []string{"conferir", "assinar"} {
		dados := map[string]string{"ref": c.ref, "digest": digest, "bilhete": c.emitir(t, digest, c.ref, nil)}
		if op == "assinar" {
			dados["pin"] = "1234"
		}
		r := c.host.atender(context.Background(), pedido(t, op, origemDaPagina, dados))
		if r.OK || r.Erro == nil || r.Erro.Codigo != "bilhete-invalido" || r.Erro.Detalhe != "etapa modo" {
			t.Fatalf("%s: %+v", op, r)
		}
	}
	if c.provedor.listou != 0 || c.provedor.assinou != 0 {
		t.Fatalf("bilhete recusado chegou ao provedor: listou %d, assinou %d", c.provedor.listou, c.provedor.assinou)
	}
}
