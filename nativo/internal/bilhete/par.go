package bilhete

import "strings"

// Modo diz o que basta para um EMISSOR (PQ-F7 do plano de criptografia pós-quântica do Confidata):
// `classico` exige o `bilhete` ES256; `hibrido`, os dois; `pos-quantico`, o `bilhetePq`. O modo é
// configuração do PROGRAMA (`ModosDoPrograma`), nunca do bilhete: um bilhete não escolhe com que
// rigor é conferido.
type Modo string

const (
	ModoClassico    Modo = "classico"
	ModoHibrido     Modo = "hibrido"
	ModoPosQuantico Modo = "pos-quantico"
)

// ModosDoPrograma são os modos com que ESTE release confere cada emissor. Mudar um modo é um release
// novo: o emissor passa a `hibrido` aqui só depois de emitir os dois bilhetes em produção (o
// servidor vira primeiro, e o programa que exige as duas vem depois).
var ModosDoPrograma = map[string]Modo{
	"confidata": ModoClassico,
	"ushield":   ModoClassico,
}

// Par são os dois bilhetes que a extensão repassa. `nil` é ausente; texto vazio é presente (e
// inválido na forma).
type Par struct {
	Bilhete   *string
	BilhetePq *string
}

// ConferirPar confere o par na ordem do contrato e para na primeira falha. Nunca entra em pânico.
//
//  1. Cada JWS PRESENTE passa pela sua conferência inteira (o `bilhete` primeiro); o presente e
//     inválido recusa com a etapa dele, em qualquer modo.
//  2. `par`: os dois válidos têm o MESMO segmento de carga e chaves do mesmo emissor e ambiente.
//  3. `modo`: o modo do emissor (o da chave que conferiu) diz o que basta. Emissor sem modo
//     configurado não basta nunca (falha fechada). Sem nenhum dos dois, `forma`.
func ConferirPar(par Par, chaves []Chave, e Entrada, modos map[string]Modo) (resultado Resultado) {
	defer func() {
		if recover() != nil {
			resultado = recusa(EtapaForma)
		}
	}()
	if par.Bilhete == nil && par.BilhetePq == nil {
		return recusa(EtapaForma)
	}
	var classico, pq *Resultado
	if par.Bilhete != nil {
		r := Conferir(*par.Bilhete, chaves, e)
		if !r.OK {
			return r
		}
		classico = &r
	}
	if par.BilhetePq != nil {
		r := ConferirPq(*par.BilhetePq, chaves, e)
		if !r.OK {
			return r
		}
		pq = &r
	}
	if classico != nil && pq != nil {
		if cargaDe(*par.Bilhete) != cargaDe(*par.BilhetePq) {
			return recusa(EtapaPar)
		}
		if classico.Chave.Emissor != pq.Chave.Emissor || classico.Chave.Ambiente != pq.Chave.Ambiente {
			return recusa(EtapaPar)
		}
	}
	valido := classico
	if valido == nil {
		valido = pq
	}
	basta := false
	switch modos[valido.Chave.Emissor] {
	case ModoClassico:
		basta = classico != nil
	case ModoHibrido:
		basta = classico != nil && pq != nil
	case ModoPosQuantico:
		basta = pq != nil
	}
	if !basta {
		return recusa(EtapaModo)
	}
	saida := *valido
	if pq != nil {
		chavePq := pq.Chave
		saida.ChavePq = &chavePq
	}
	return saida
}

func cargaDe(jws string) string {
	partes := strings.Split(jws, ".")
	if len(partes) != 3 {
		return ""
	}
	return partes[1]
}
