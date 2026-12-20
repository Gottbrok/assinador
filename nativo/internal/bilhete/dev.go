//go:build dev

package bilhete

import (
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"io/fs"
	"os"
	"path/filepath"
	"slices"
	"strings"

	"github.com/Gottbrok/assinador/nativo/internal/origem"
)

// ModosDoPrograma no build de DESENVOLVIMENTO: os dois emissores em `classico`. O `host-teste` e o
// Confidata local emitem só o ES256, e o build `dev` nunca vai a release (regra 14 do CLAUDE.md). O
// `bilhetePq` presente continua conferido, e o inválido recusado.
var ModosDoPrograma = map[string]Modo{
	"confidata": ModoClassico,
	"ushield":   ModoClassico,
}

// ArquivoDeChavesDev é onde o desenvolvedor põe a chave PÚBLICA gerada no console LOCAL (do
// Confidata ou do ushield) ou pela ferramenta `host-teste`. Nenhuma chave privada de
// desenvolvimento fica no repositório.
const ArquivoDeChavesDev = "confidata-assinador/chaves-dev.json"

// jwksDeTeste são as chaves de TESTE das fixtures (`protocolo/fixtures/bilhete/chaves.json`),
// cujas privadas qualquer um recalcula a partir de semente pública. O arquivo de desenvolvimento
// tem a MESMA forma daquele: copiá-lo para cá faria o programa aceitar bilhete forjado por
// qualquer pessoa, para `localhost` e para `https://*.confidata.app`. Por isso toda entrada com
// uma destas coordenadas, ou com kid que comece por `teste`, é recusada (LEIAME das fixtures).
// `dev_test.go` confere esta lista contra a fixture.
var jwksDeTeste = []string{
	"eRreN-j9xszMP0m6HAXD-AqkXYMOiDVQk4wlqgyRdJE",
	"7QUIMJHnjw74prpGn9Ue7rH6-PQfjpA5HkNIcwQ-QrQ",
	"da0-9jsJFcKqQjeo8S8rA1Jg2MeXV6VJBMt_KfQUI4w",
	"D7j5_eCVRPIdeVwt6osZ33bZVFKflhP_9DnmSAOwWTU",
	"qBX8vzzAkN1vpcEHFfjUpu-T80-gTx-NqmqHswaT1nE",
	"Aq4xvoa3hTWKqY2MkTrRHnVJs8YB8q684jKa6Oh8_80",
}

// pubsDeTeste são as chaves ML-DSA-65 de TESTE das fixtures (o `pub` da JWK `AKP`), pela mesma razão de
// `jwksDeTeste`. `dev_test.go` confere esta lista contra a fixture.
var pubsDeTeste = []string{
	"7XTsfmdyd5QhovNqjzjbbIU_kIqL8wJJVtIbLiohq65tfXAFzBEXIWXChpt5nByx3ya38IqjRwFMDmvx-NgQy6VtH690VaTDTnTFAKgGs_J6BetfCQGVuEos8MxA3c2ulGc-YRoD7bSa4dUjQS10Gvo4nsDyL2jW0wkKQEY9cppiJTX3T9UQWO6N1QOyrfh_qGgZr3kOakoK3qmcoALiHI9565-QddYf-HNBDaKxnQsCof9wuTY2hdQW6CI4fKBkBkeYCVFujSnOV4_yGY9GWIKiAwqe7Ty0x95ccjFEFiZenPUrGbJpoxC8Zp7CtgE41f6MoNAgCbiwWse4hO5E8AKyRVunGJf37f0p7kNKU38icDbFhS-WRiFu2tIxmeqSzMTVDb999h614MKG6Npq5BQLG7kd_9r3r86EthsPwdPnZmBMc0D-qzCSdaLs3LRhhF3DFSYyXvr9nnwM1r1UlerDUKlRXOucFPYjhJP1P4OljvmnEUOvjtMG-kKDhlJM0vZBResDRwqZemFg1RjY5YSbfwf87UCTf7AQTZTp3KQ6PxQZ6_6AX78IrPP-dSlxnEFu8vRQiRFY7njCEg9bqORniZ1XZyIqm3At-NhSzOsW1VbLHCSqoBfd_aywOnyl11z5k8Xl7crxdneG6NPhPYZUfXEO7Yos8EdqFAYwgGeXYHR2Xp4kALi5ZkX8T_YXPnZB9zUdWtguVJcaXG68cgqJ6GpQE5OasQV--wg5eY7oZlSf2sTJ0keeaGqKUoCSwkGCf4qyYNryc7uUqEplb5CED6E30NI03gSnj2RC663BrkxNiA1szaADe-5zFKeee_plxCbkt5n5hFOEqdm7mrPeMGsdYEOYi9_FoCi15sJaNqDx1lGDRPf4evStE5vdApARaUR45iHpLkYqbY97XNriKEAwcb-v0Gftwg4tk8wNNQPABhxEsWqjei1JfOOoiGa7ZFo4wWRaYDaCwUC8ODqESIIMlZBiHhRcUvZxrUo7JcydAxrGK_nHYFIJW_16ejjRzCf7cceAziBj3ecBdV4RU8_2OBVS9kPjtvw-aetZmPJWL--xts18X5O4gwu7jC5c_J-sN-As_2aMu7EjmU7UTZbjXIMYU48iQGW4u2p16hXJbKegbCr0bYj2_TlWZKZm8VgdIwErc1oHWQlsFLB4hylmxm90-zC0KXyW6tOTJWQTKQ7esMGG6k7JgdLHvGrgD8FgnvKKJUKeuyUNKndxkmn6vGARhJRC9zUjACJXuvQDUL3TeEDJ0kTy44FjokpPUsPUz9IPC36BGrARJU5bgavihulXQjMljOuzTP9lkHQ3uu_-tCWGQxWTNkykmNomVGFwnVhNAtLSkIYY7FTJrhh-C_nQRe_pXk9BExc66whhhR8Afg45-GQTvxryquO9d0DwK5FKej1sWQgnCb_JeJyFTVsRiq-4PYlbXJh02tT0NMX16BlAcm4QX2vETWG9DYh1ubmuxnXapdAR0rV62v3q08ldlFJ4MYsJkD-QH4QZcHlYAW3CjEtVzmaF1TVazGsJHFdJIGMSoFja9aViSZYXATn2fXv9yCqGR3eBnGciJB5axw9xKx0QCynLaxAiC-gFnmL-jB54l8Bb1pajSpW9hkwqKFnFkzG8t-Rua19Xt2_bZgf1EloDLshAt4cLh8YCK3bCExeYDyhKyCeKrL2szm5n4z_mO0nyeXMmpPSrmPbAv3PwHfLKM9cZ5Gppru8fiE5fM-nTw4le4sWXsWSrR5mKluWcj-AIPcxiYKu4ie31WtyZgYd83yPX7xaKRqDI5RjdU7k5aj0tOYbYFTRwmzh9aWy9-4f1sCO6nM7VIBR1-qXlZbwhirChGZA9AyhjKoj0to-0SmLLn1t155qABBj_zQ9jgdrTKNPMZ4F7S2I7sDN7lbsxX9SoKR1CMpkkq7ziA5bZs6D50vMA4h-WHLw1Zgk_FOr236yTPA3wGJEefafLvvc0KrJssitePsn8YaxNqv2ajw1gjhePCke2XDqpOfnAFdwuW9dRXp_PA03noFo3KT1x51dqrX7xLmSzNuBAld16AD1qEoLYZ1Vo1aFLyvR6OankU8vl4G4xj7WMvUtCXT3NzOxIweF3dyg6TDaCRA_peCuPP9RdCBti1dmUj7OXTPxfEtGGOo25vPiUBtt8KnauNVW3ttUxtzbj0gNUoK9HZ0YoC_8sYrZ55M13dZY8Ksufs49y2ZCJdSSAqwpUOtxaYPZ4FVt7D1qymdsBVumcJy93aru6scBEhnV6MnijMLFAP2cSWdjKDR1LmbShdAIqrO0uI8OtriEoILwh5HxBQd6zOG73eOuEin8xXqiJLZ3ZvQODsQ78pJsP9TmLyPx9erI_15w-mHtr7UlUMh5QlKEFsQFpJHONFZ-YGEu9CjixdQo7zCNz3OVjpO8JS9RKiFx82KSJOgwcTmffxz9EQEY50Ur0TZBjmH2GDgKQV1C-N0iUADFyh0Dk34zIUCP1qbrNaxmuqRFC1Lw9d0TR1onrktJVINl9i51hQO4z9wFi7N438nyZR2av5Xsw-Rn0U8qQjh3ZVq5Td9QoYa7y9-6fPCHmG09Aioy5LBHMVJuPoCc",
	"vBfY6Dnwh6YNOGMndO8IsVKMvn6GPmctLlCpUsy75REAUvAJwQrqnBrVFlt5qXzQ1nMNVvrH8Y9oDZbn_GFqUT9UB5vZ87-0jbpyHkd82p17TnTa6Z9qeulIrNuJdz8blFEwRgncNozD4QkDAit8vIelAEYRgp0GuFj6VZNM4pjB88kSv-upiyUj7KIbZAJ1n_OLaeXYf56UIM_G_F9BRnJn7-JHkay6lQTQeFp4EcaMQlvW4wh5aYSHRQJUuaJyVicHnhot59mrDM1trqnzjJVBOLR-rP0cAUKXLIvA8if7QooNXpML1Kpyb9Xklw-TMa7ExVGy_2b7vLRilxZA9Y8mdn_6G4uy5QVlTFxqCsBFg8ID9OQfQj6LmBySUCZCAuqv3KeI0x5G-J5pA1hAqGyyxkUrAcu5K78KlYGAjOsYUMBIUaknGOiHg1Js1ghc_oJdtR2ORtcgfFiqCJANcRGsn-Jn5kXZKgNj9rJWOTPIms8MW-hYCK_TEugLQQMhrbDTjiyKlMmifeCz9i2CMvPhu_vdF_4jE5u_Fzj_JaJ-Cc83I44c_bwlJ97U45tY12CmIXW8QteoQMmDwe_abZE3ecYj5BER1pRuQPr7sNbQxKbz8hJoOUqnLL5Csa2PuTYHasUetaaH3WagAk5J1yNtsmSBSN8XuaqJQOt_lrMBEItuNEDM205CGXerIjx396Pxpa1sUaWpRjcYHFPw4H3sv1arhj1bXopsnN0VfLC267fFC2V2UdJmAX6BZP2CSyYTJByeL_LZTtZjOA2qHRcbskekfpojHXWhb_nCYEVl0skxJW46pI0MCg_fdVHsmYjxfveng5XBH_zhRvvcDewjJIh-1kpBardOD8lA-0_G0rxFmGhRxAO9x7m4t79__GDe1N_hB3cvtYRg1SD5Od6qdrehAm_NDUccIxPX5DKQEfSV-bC2HZZ8vlNnfHaFRGRDmv3mpAaIrBfeJvN8I64P4hBzRbZgeqW8kqXHncEDPyQVbd6BdncIjaIRrF9T27Si1bSrhWWKSvjome2ppjpqUkQHMDapwM-sB8GM5fgfkMBH7lHgH1xbufnm5tg8117cMe9YRfTWcr96wbF1RDpe0gCjCndmA_515Xgq9uarcYWRmBHoWNxWtkuskAWAf6-Yeuq0S_a6M7pHu2cE78jaDUtDUF-naHbl1LMgAJasYKIYGLimwfr-9hJFaczcyipM8b-TQd6luINO48Or9mO5Vihkj56OB3CYzvnVcY7wJ0aN8rpspU-hX35-Q_b6R7Ty9nWOlZjiWwS-L82zln9qfS_GyX-9m6kj4zUtOhFGT4fhpRDAZ2VswtyUDLtmbLHUcgsFpo9-26gzp-CbVSOMz_O4Q3QVKsnbo-JDS7dCeJ2HOUeqaG4ayteP8OK-mYdV5iLNwz-NByDcZM0AuWt-T8dMialvzFCnrdhH8FEzndUrsdi9VHyVqlExl_53LsmeAASDnYRiqxfNOiz0BgDLJHBbs7y2wC1P0G0IPjbBWG0O-i-1ge7HVrBQwnMqpUfzij-m0UVv6Z_yc6HDyBUL8pTCNTg6fRA61syVajeEjFU94CDf9Z80Ava3cy_lT7Q-fXtCtEXvecfq7rKNOktMy2IB-gzU8QDgPXiqtFlbJi0Cd0pc8CE5IQabcHGvzUfnXwIbQI9SktjuzcPuzqBouY4kUY0kMbCwZ7tkn1A1qf795AuwtraLgoDM0IeYkgxpgbtc9zWifcF1pN21agVSE4QjyoN1Ae7qVzfre0yluW3K9djlh0Tf3ETvophcPMhn22RZ5zftpq7c89qWJYjsRV6fzjhJDVvM9iRJ1JtbOrmBcW-DyoNFw1hVIq9P-CKR8L8Jt9TTnOSFL9WkOAolbKLgp_fVW5dA_2Aky_fO4NCFnIBDDKqD5I3eTC1hAAWszgBboDBXa8le1CKehuK8Wy2QYsoyy0paOB_1M7ewCkplSY-DJDtf38tyH33hWCx5GhU2DtOEfKOsYKSnoNCfhvldPRSIrW8tToaan8IRATqBczKv1X5Cw_2f9ZKRCq1uPQG59XWy7bftlYZt3KmaNAq4VPK4EKqy7NyIixOvCGacXxRrmzJB_yWef9W3lEjm8mJrHP31k1yWCgmcz4QKo4qXtS5sJuMAQgmEQB2L-JzUs29U30H-S8birQS_qXdodwaM1_loPkhlAR5wGtPdNNl5IB6Synd2sk97JUotUCWPcIxo0z-jiOjcolCafTePd7CJwbo_AoHaPg-9YsTj4hpqtkHzeEhgSSsZX-EZveYWTlzdfoB3-OyOKQtUJId9FsRUf0oCuEEO1HWF-fiFFzcAzgWqVKexUWupQxbg45qWFeLWXld7YPv6gfl35W1rskw0ynq-yIchV94xo0YZqa3rBzSEghs-jcbbtuP2ltLNIIuHUWSw7AIpPGXBEq1_FS7Vr1M1KC2UNpUIAhyrthS2lfCDbrLoLFDQrpe1wch6R7kY4cX7oQIieeaXZhv_MQhT5svSrXAN5dlZlIRU61KHBglRZo8Q4O0h6iKr4DUA-jANNl1k2qRWjDy7lRdiMFgkSWwpnyeSArtJ_uyITy6_ubf73rdHE9vIIko",
	"d99_stwYPsfO0IoiBeJdirCgf6v8AmHht3VXdMCugsJe-eCYT2GsmFr8-4s7UmXcAxmcw3pGfgYwtERHa87mpS3tupJNbA7MulR5qaZ3KEdiwDjy_aUPAEiPE7GK1gOgZOj6wNmj6JtJls_oPFRIKxxr7mjcbMorMAD1RKSVDq-uS7hHBjPou-0oznyuK5t0tEZgq-9ILgW_t4Bm5XjH2SjTqt-mcPQzpR48AkKCMdH-kjfdLa4hZcnzbNirbDREbJz5FLDj4mAvLyF8FvSE5qhsB_VBr-iA0bf2rw6IXl5Y1O_jC50oHqPEr1NCNGv9wf6uYcAY6y7fULp8U9UcCtKPZd_Xde6_nfVLHkv_Y-tMQg_fjOi0OK1a3zaVe0kkGejQm7E6wqet_jIGVJRqTSuX5eF5BzHspxroUFv1Yhsha6Je8y639JmtXfaHEYiNU_SnCIYwys7-a46uqjlM9TK3P4-Iq3kXTzW-e_61DEqlSi2HeAIgX0_ha6qivQZsPq7CheWCv5h2gNmZu-jEIbCAhvcBvU64CzzjN_cSJNqgZ--pBysI-5fzkSrsc7SH45qUjcIGeAoIdp9mcUu3zM9-AolHPN0Bf5WO039Z1GJvJ8i-A-x4UIJfS_n6Y0rQCYLmCg834Of6lGYdheR4tyCKPaN5YjduPF5edWv9mm-bUWJXtgfSUurlhj_yh5BXz5PS3OGO-0llTLrLy_Wwmo8iFjgbATkDrVsfAg1iPXKLaXgCQ_6BdSjk_TQK2ZFvJsT-YVGN45LRTH99Q3MQVPNmGn5L6H06ImC3ige6L5wth42NqYKQr4c6fm1Lo2mpry_h0G5RvJq6Myk3aTpCN8t3UwCqC3S9dfCCKRwuxzKoFCOBPDIvcgK0oPOz20Qu0MbSF20vEuMOfseehP59Ve_0w6GY3Vps_onX4UcuoBZeqJTsjI3IfmBsCM4oIMWI-d3DQiJVXWMc0cmekMyGc9XTaHcxw4m4ams-pKqm6GxK-BWO534ZOe_cW_j0qmZDzadC0LUutSiFAt9cK2WYNkirAfa_43Iuto2fRltPrSfaAI1AwEvGFyTrlPsnPw4u4VtW7Njw_itqMuR9sc9ciPEXZYwPpmGrIiJhIE52Jhzjwptwm-kKuzlB4HtqN0PgdJmvhk0zkLw1hfqKmWJ0tcLgK0E2Ag1BZ2PnqnTwZXM1RCx2tqL7dL82-aDUrNchpHD48grXXQW6aecYPr4jkHx2LK7r0-7ENf4KIKpKoQ30qoADHM_m-0ogiywCHpAZD9qmAUGpgAAWv4duPxMSjcSGREO9An7lPMmGE1fUYOVILmckEubjyK7ccwB8P35tH9isjGJKyV5-xLRuO1CtU-UiQaXPE2_n1YoZwrmcvPicp4fkLrrVj3oFIM6y_V4_deEB37HnZlcVhBNZOL3UxLOOtHgEnVA_lxoM_BLae3V0WO79DtXq1QzWsr_ExW4fqrKCUZptOH2WIK7lfkQgNCyKBGGa0IWvalJ6uslYOUJbdK94Y-KKkVo6EWDdRTmSqSPP_N7lTemRKpq5vVvuwRp_2urSu3yYEOtcd3jpxyybtpTk2zkxDL84vWSgo5goKteXlVGlSeF8E7ppN8_XzN2kfPx5lBUoIXbd01wZTXjMFGUfJXKBDuzw2djQvzmlgXGcFxLc0SVWx5sn0zs6t47tYTXSw_Z0ITxdo-2QPwG1MJdFZRA2Yw42pWL92sQRySP15E0mRVRJho9tIhEESSABfa2du_cf_XciloHV6ZGRFit7qQqNO_d9w0X74SRlHN4cWew3EdmA1bSidQwKiUPgFzYo1Z42uzWvUhQSvSxGFpBwA3uQXTuhK7h59t4rGBKCLnV_-zbg3g8pxj5alCW9T6bOgrhQtSSjRpflN8YPdZs_C6mu7kfZZQ6l_adNIKYs4KruFQt2bZDlnYHoSPhSlDCTNJZ0J6_FQ_NB5zxOQKlKP9UnA4dGF-M-R9Nsgwh1bbMLT4DJV5B0S8qqqc43GzMYwIxtGTHugkEG0J0evhVk5uJsKRZ5knY9iELMvVk2UQNxcuz7TDMH0N4ebvTujxS4XcB_oJE3Bhg88rUIanvKiDFGWMhnYTQHwlMNMNto0xFTQddgGJUUmpsE8qJbxwNDmS6q8nuvQJe8nw57hKzI6Tc2QMwa9ck4DtQ039QI-AFUNMpKabvGxVO5gpR-u88B2L3Gh0IzqR9WfNV7OU66Ky5STZd8lBoemtojoDpn_FYQJrf6DHIDW88LXiyyKrtIZfCmexAg9ob1wstk6AOX_75HJm7RifA6zU2haraCWWBl-5wj-mimJHLIt-bIrk3bim2pljZ-nei5SugLnEMi97Qv6mo6i5MXrBhnZ82St0mx8gIkKclMrdlI1shmS_7diS2M58DOxvE0OGU_egThVfdp_lE2UY-oJRmHuVjtc9rev57g7c1pKyxFDMxrd-46RFhS7uqE6jYY6YAPXTji3uS8-hgjP62pIGkM7T4RHf5DtwUmoO1lB5GUbH9HrxHZ8L6Ww97HZkiwTyZLm-X320GFs0SfXPF2iuwyqGdQ_fuFPFzDJ3xHNS6rHwq8P6OfHhCc2qaMAFHd75I",
}

type entradaDeChave struct {
	Kid      string `json:"kid"`
	Iss      string `json:"iss"`
	Ambiente string `json:"ambiente"`
	Jwk      struct {
		Kty string `json:"kty"`
		Crv string `json:"crv,omitempty"`
		X   string `json:"x,omitempty"`
		Y   string `json:"y,omitempty"`
		Alg string `json:"alg,omitempty"`
		Pub string `json:"pub,omitempty"`
	} `json:"jwk"`
}

func chavesDeDesenvolvimento(pinadas []Chave) ([]Chave, []string) {
	dir, err := os.UserConfigDir()
	if err != nil {
		return nil, []string{"chaves dev: sem diretório de configuração"}
	}
	return lerChavesDev(filepath.Join(dir, ArquivoDeChavesDev), pinadas)
}

func lerChavesDev(caminho string, pinadas []Chave) ([]Chave, []string) {
	f, err := os.Open(caminho)
	if errors.Is(err, fs.ErrNotExist) {
		return nil, nil
	}
	if err != nil {
		return nil, []string{"chaves dev: " + err.Error()}
	}
	defer f.Close()
	bruto, err := io.ReadAll(io.LimitReader(f, 64*1024+1))
	if err != nil || len(bruto) > 64*1024 {
		return nil, []string{"chaves dev: arquivo ilegível ou acima de 64 KiB"}
	}
	dec := json.NewDecoder(strings.NewReader(string(bruto)))
	dec.DisallowUnknownFields()
	var entradas []entradaDeChave
	if err := dec.Decode(&entradas); err != nil || dec.More() {
		return nil, []string{"chaves dev: o arquivo não é uma lista de chaves"}
	}
	var chaves []Chave
	var avisos []string
	recusar := func(kid, motivo string) {
		avisos = append(avisos, fmt.Sprintf("chaves dev: %q recusada: %s", kid, motivo))
	}
	for _, e := range entradas {
		switch {
		case e.Ambiente != origem.AmbienteDev:
			recusar(e.Kid, "o arquivo local só aceita chave de ambiente dev")
		case strings.HasPrefix(e.Kid, "teste"):
			recusar(e.Kid, "kid de teste (as privadas das chaves de teste são públicas)")
		case slices.Contains(jwksDeTeste, e.Jwk.X) || slices.Contains(jwksDeTeste, e.Jwk.Y):
			recusar(e.Kid, "é uma chave de teste das fixtures (a privada é pública)")
		case slices.Contains(pubsDeTeste, e.Jwk.Pub) && e.Jwk.Pub != "":
			recusar(e.Kid, "é uma chave ML-DSA de teste das fixtures (a privada é pública)")
		case !(e.Jwk.Kty == "EC" && e.Jwk.Crv == "P-256") && !(e.Jwk.Kty == "AKP" && e.Jwk.Alg == AlgoritmoPq):
			recusar(e.Kid, "a JWK não é EC P-256 nem AKP ML-DSA-65")
		case slices.ContainsFunc(append(slices.Clone(pinadas), chaves...), func(c Chave) bool { return c.Kid == e.Kid }):
			recusar(e.Kid, "kid repetido")
		default:
			var c Chave
			var err error
			if e.Jwk.Kty == "AKP" {
				c, err = ChaveDeJwkPq(e.Kid, e.Iss, e.Ambiente, e.Jwk.Pub)
			} else {
				c, err = ChaveDeJwk(e.Kid, e.Iss, e.Ambiente, e.Jwk.X, e.Jwk.Y)
			}
			if err != nil {
				recusar(e.Kid, err.Error())
				continue
			}
			chaves = append(chaves, c)
		}
	}
	return chaves, avisos
}
