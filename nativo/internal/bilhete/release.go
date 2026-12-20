//go:build !dev

package bilhete

// No build de release não existe chave de desenvolvimento: nem o caminho do arquivo local entra no
// binário (a catraca de `release_test.go` confere os bytes do executável).
func chavesDeDesenvolvimento([]Chave) ([]Chave, []string) {
	return nil, nil
}

// ModosDoPrograma são os modos com que ESTE release confere cada emissor (PQ-F7). Mudar um modo é um
// release novo, e o emissor passa a `hibrido` aqui só depois de o servidor dele emitir os dois
// bilhetes em produção (o servidor vira primeiro, e o programa que exige os dois vem depois). A
// Confidata emite os dois desde 2026-12-14 (`CRIPTO_MODO_BILHETE_DO_ASSINADOR` em `hibrido` no
// Console de Segurança, que recusa emitir sem a chave ML-DSA-65 ativa); o uShield emite só o ES256.
// 🚫 Voltar o Console da Confidata a `classico` com este release no ar: ele recusaria todo bilhete dela.
var ModosDoPrograma = map[string]Modo{
	"confidata": ModoHibrido,
	"ushield":   ModoClassico,
}
