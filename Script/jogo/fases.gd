extends RefCounted
## Fases do jogo: um cliente por dia, na ordem de ORDEM. Cada fase é uma pasta
## em fases/ com os mesmos quatro arquivos (ver fases/LEIA-ME.md):
##   fase.json ....... nome, quem é o cliente e quanto ele paga (R$ por 100%)
##   conversa.dtl .... a conversa com o cliente (timeline do Dialogic)
##   gabarito.json ... a resposta certa (fases/COMO_ESCREVER_GABARITOS.md)
##   palavras.json ... o banco de palavras (fases/COMO_CRIAR_BANCOS_DE_PALAVRAS.md)
## Opcionais:
##   escritorio.dtl .. o momento com o Bruno e a Ana antes do cliente
##   tutorial.dtl .... as explicações da Ana no quadro (tutorial_do_quadro.gd)
## Fase nova: a pasta e o nome dela em ORDEM. Os testes conferem os arquivos.

const PASTA := "res://fases/"
## Ordem dos dias: no dia 1 vem o primeiro cliente, e assim por diante.
## As fases dos dias 1 a 13 ensinam os elementos do MER, um por vez; as dos dias
## 14 a 17 são de prática, misturando o que foi ensinado (sem conceito novo).
##   1 loja de roupas .... entidade, atributo, chave, relacionamento e máximo (1, N)
##   2 biblioteca ........ N para N e atributo de relacionamento
##   3 condomínio ........ mínimo da cardinalidade (participação) e 1 para 1
##   4 academia .......... atributo composto, multivalorado e derivado
##   5 pet shop .......... entidade fraca, relacionamento identificador e chave parcial
##   6 startup ........... autorrelacionamento e papéis
##   7 autoescola ........ relacionamento ternário
##   8 imobiliária ....... especialização total e exclusiva (disjunta)
##   9 escola de dança ... especialização parcial e compartilhada (sobreposta)
##  10 oficina ........... união (categoria)
##  11 produtora ......... agregação identificada pelas entidades
##  12 congresso ......... agregação com chave própria (C)
##  13 locadora .......... agregação com chave das entidades + atributo (P)
##  14 clínica ........... prática: entidade ou relacionamento
##  15 hotel ............. prática: N:N, mínimo, composto, multivalorado, derivado
##  16 hospital .......... prática: especialização, autorrelacionamento, entidade fraca
##  17 transportadora .... prática: ternário, agregação e união
const ORDEM := ["loja_de_roupa", "biblioteca", "condominio", "academia", "pet_shop", "startup", "autoescola",
		"imobiliaria", "escola_de_danca", "oficina", "produtora", "congresso", "locadora",
		"clinica", "hotel", "hospital", "transportadora"]

## Post-its de conceito que ainda não foi ensinado ficam travados no quadro até a
## fase que ensina o conceito. Os que não estão aqui valem desde o dia 1.
const BLOCO_ENSINADO_EM := {
	"especializacoes": "imobiliaria",
	"unioes": "oficina",
	"agregacoes": "produtora",
}
## Conceitos que não são post-it, mas também só aparecem nas dicas do quadro a
## partir do dia em que a Ana os ensina (quadro.gd, DICAS).
const CONCEITO_ENSINADO_EM := {
	"minimo": "condominio",
	"atributos_especiais": "academia",
	"fraca": "pet_shop",
	"papel": "startup",
	"chave_da_agregacao": "locadora",
}


## O post-it desse tipo de bloco (ou o conceito, de CONCEITO_ENSINADO_EM) já pode
## ser usado na fase `id`? Fase fora da ordem (um teste no editor, por exemplo)
## libera tudo.
static func bloco_liberado(tipo: String, id: String) -> bool:
	var atual := ORDEM.find(id)
	return atual < 0 or atual >= dia_que_ensina(tipo) - 1


## Dia (1, 2, 3...) em que o conceito do bloco é ensinado.
static func dia_que_ensina(tipo: String) -> int:
	return ORDEM.find(BLOCO_ENSINADO_EM.get(tipo, CONCEITO_ENSINADO_EM.get(tipo, ORDEM[0]))) + 1


static func existe(id: String) -> bool:
	return id in ORDEM


## Tudo de uma fase: {"id", "nome", "cliente", "pagamento", "conversa",
## "gabarito", "palavras", "escritorio", "tutorial"}. Fase desconhecida vira a
## primeira. "escritorio" e "tutorial" são opcionais: "" se a pasta não tem.
static func dados(id: String) -> Dictionary:
	if not existe(id):
		id = ORDEM[0]
	var pasta := PASTA + id + "/"
	var info = JSON.parse_string(FileAccess.get_file_as_string(pasta + "fase.json")) \
			if FileAccess.file_exists(pasta + "fase.json") else null
	if not info is Dictionary:
		info = {}
	return {
		"id": id,
		"nome": str(info.get("nome", id)),
		"cliente": str(info.get("cliente", "o cliente")),
		"pagamento": float(info.get("pagamento", 100.0)),
		"conversa": pasta + "conversa.dtl",
		"gabarito": pasta + "gabarito.json",
		"palavras": pasta + "palavras.json",
		"escritorio": _se_existir(pasta + "escritorio.dtl"),
		"tutorial": _se_existir(pasta + "tutorial.dtl"),
	}


static func _se_existir(caminho: String) -> String:
	return caminho if FileAccess.file_exists(caminho) else ""
