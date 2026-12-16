extends RefCounted
## Correção do diagrama do jogador contra UM modelo do gabarito. O verificador
## (verificador.gd) corrige contra o modelo principal e contra cada alternativa,
## e fica com a melhor nota.
##
## 1. Casar: decide qual bloco do jogador corresponde a cada item do modelo.
##    - Entidades casam pelo nome. O nome vem arrastado do banco de palavras,
##      então a comparação é exata: vale o nome do gabarito ou um dos sinônimos
##      dele, com as mesmas letras, acentos e maiúsculas. As que sobram casam
##      pelo papel no diagrama: mesmos atributos e ligações com as entidades já
##      casadas (a palavra "vendedor" no lugar de "cliente").
##    - Relacionamentos casam pelas entidades que ligam; o nome só desempata.
##      Assim três "possui" no mesmo modelo não se confundem.
##    - Agregações casam pelo relacionamento que envolvem; especializações,
##      pelas entidades que ligam.
##    - Atributos casam pelo nome dentro do dono certo; os que sobram, pelo nome
##      em qualquer lugar do quadro (para dizer que estão no lugar errado).
## 2. Pontuar: cada requisito do modelo vale pontos (pesos em verificador.gd);
##    acerto parcial vale parte deles.
## 3. Chaves: toda entidade precisa de chave (a fraca, de chave parcial), e a
##    agregação segue o tipo de chave do gabarito (_pontuar_chave_da_agregacao). A
##    chave marcada vale, a não ser que dê para provar que ela NÃO identifica
##    (ver _porque_nao_identifica()): o corretor não precisa provar que pode.
## 4. Sobras: blocos além do modelo e ligações que a notação não permite viram
##    penalidade, somada ao total de pontos possíveis.
## Cada ponto perdido e cada penalidade vira uma linha em `perdas` com o motivo;
## a soma dessas linhas é exatamente o que falta para 100%.

const TIPOS := ["entidades", "relacionamentos", "atributos", "especializacoes", "unioes", "agregacoes"]
const NOME_DO_TIPO := {
	"entidades": "entidade", "relacionamentos": "relacionamento", "atributos": "atributo",
	"especializacoes": "especialização", "unioes": "união", "agregacoes": "agregação",
}
const FORMA_DO_TIPO := {
	"entidades": "retângulo", "relacionamentos": "losango", "atributos": "elipse",
	"especializacoes": "triângulo", "unioes": "círculo com U", "agregacoes": "caixa de agregação",
}
const TIPOS_FEMININOS := ["entidades", "especializacoes", "unioes", "agregacoes"]
## Marcações de atributo: campo no gabarito -> [campo no save, nome, como marcar no jogo].
## As chaves (C e P) não estão aqui: quem corrige é _pontuar_chaves().
const MARCAS_DE_ATRIBUTO := {
	"derivado": ["derivado", "derivado", "contorno tracejado: selecione e tecle D"],
	"multivalorado": ["multivalorado", "multivalorado", "contorno duplo: selecione e tecle M"],
}
## Blocos que podem ser donos de atributo (além de outro atributo, no composto).
const DONOS_DE_ATRIBUTO := ["entidades", "relacionamentos", "agregacoes"]
## Letras da especialização (notação do Heuser). As do Elmasri (d/o) também valem
## num gabarito ou save antigo: d = exclusiva, o = compartilhada.
const LETRAS_DA_COMPLETUDE := {"t": true, "p": false}
const LETRAS_DA_DISJUNCAO := {"x": true, "c": false, "d": true, "o": false}

var pesos: Dictionary
var regras: Dictionary

# Modelo do gabarito, organizado por _ler_modelo(). Cada item é um Dictionary
# com "chave", "tipo", "nome", "aceitos" (nome + sinônimos) e "dados" (o JSON).
var itens := {}  # chave -> item
var entidades := []
var relacionamentos := []
var especializacoes := []
var unioes := []
var agregacoes := []
var atributos := []  # todos, inclusive os de relacionamento e os componentes

# Diagrama do jogador.
var blocos := {}    # id -> {"id", "tipo", "nome", "dados"}
var vizinhos := {}  # id -> {id do vizinho: cardinalidade da primeira ligação}
## Todas as linhas entre dois blocos (no autorrelacionamento são duas):
## chave da ligação -> [{"cardinalidade", "papel"}].
var linhas_do_par := {}
var ids := []       # em ordem natural, para a correção ser sempre a mesma
## Atributos do jogador aceitos como chave (C ou P): não contam como "a mais".
var chaves_aceitas := {}

# Correspondência entre os dois.
var par := {}         # chave do item -> id do bloco
var como_casou := {}  # chave do item -> "nome", "papel", "ligacoes" ou "fora_do_lugar"
var usado := {}       # id do bloco -> chave do item, ou "explicado" (citado numa mensagem)
var ligacao_explicada := {}  # chave da ligação -> true: já pontuada ou citada

# Resultado.
var categorias := {}  # categoria -> {"total", "obtido", "penalidade"}
var perdas := []      # {"categoria", "pontos", "mensagem"}
var avisos := []      # observações que não descontam


func _init(pesos_da_correcao: Dictionary, regras_da_correcao: Dictionary):
	pesos = pesos_da_correcao
	regras = regras_da_correcao


func corrigir(diagrama: Dictionary, modelo: Dictionary) -> Dictionary:
	_ler_jogador(diagrama)
	_ler_modelo(modelo)

	# Relacionamentos que ligam uma agregação casam depois dela.
	var com_agregacao := relacionamentos.filter(func(r): return _liga_agregacao(r))
	_casar_entidades()
	_casar_relacionamentos(relacionamentos.filter(func(r): return r not in com_agregacao))
	_casar_agregacoes()
	_casar_relacionamentos(com_agregacao)
	_casar_especializacoes()
	_casar_unioes()
	_casar_atributos()

	_pontuar_entidades()
	_pontuar_agregacoes()  # antes dos relacionamentos: explica a ligação com o envolvido
	_pontuar_relacionamentos()
	_pontuar_atributos()
	_pontuar_especializacoes()
	_pontuar_unioes()
	_pontuar_chaves()  # antes das sobras: atributo aceito como chave não é "a mais"
	_pontuar_sobras()
	_pontuar_notacao()
	return _resultado()


# --- Leitura ------------------------------------------------------------------

func _ler_jogador(diagrama: Dictionary) -> void:
	for tipo in TIPOS:
		var grupo = diagrama.get(tipo, {})
		if not grupo is Dictionary:
			continue
		for id in grupo:
			var dados: Dictionary = grupo[id] if grupo[id] is Dictionary else {}
			var nome := str(dados.get("nome", "")).strip_edges()
			if tipo == "agregacoes" and nome == "Agregação":
				nome = ""  # nome que o bloco recebe quando o jogador não escreve nada
			blocos[str(id)] = {"id": str(id), "tipo": tipo, "nome": nome, "dados": dados}
			vizinhos[str(id)] = {}
	var conexoes = diagrama.get("conexoes", [])
	for conexao in (conexoes if conexoes is Array else []):
		if not conexao is Dictionary:
			continue
		var de := str(conexao.get("de", ""))
		var para := str(conexao.get("para", ""))
		if de != para and blocos.has(de) and blocos.has(para):
			var cardinalidade := str(conexao.get("cardinalidade", ""))
			if not vizinhos[de].has(para):
				vizinhos[de][para] = cardinalidade
				vizinhos[para][de] = cardinalidade
			linhas_do_par.get_or_add(_chave_da_ligacao(de, para), []).append(
					{"cardinalidade": cardinalidade, "papel": str(conexao.get("papel", "")).strip_edges()})
	ids = blocos.keys()
	ids.sort_custom(func(a, b): return a.naturalnocasecmp_to(b) < 0)


func _ler_modelo(modelo: Dictionary) -> void:
	for dados in _dicionarios(modelo, "entidades"):
		_nova_entidade(dados)
	for dados in _dicionarios(modelo, "agregacoes"):
		var item := _novo_item("agregacoes", dados, agregacoes)
		item["relacionamento"] = _nome_de(dados.get("relacionamento"))
		item["atributos"] = _ler_atributos(item, dados.get("atributos", []))
		item["completos"] = _atributos_completos(dados)
		# Como a agregação é identificada: "entidades" (pelas chaves das entidades que
		# ela junta), "propria" (um atributo dela, com C) ou "composta" (um atributo
		# dela, com P, junto com as chaves das entidades). Vazio: não confere.
		item["tipo_de_chave"] = str(dados.get("chave", ""))
	for dados in _dicionarios(modelo, "relacionamentos"):
		var item := _novo_item("relacionamentos", dados, relacionamentos)
		item["nome_livre"] = dados.get("nomeLivre", false) == true
		item["identificador"] = dados.get("identificador", false) == true
		item["participantes"] = _participantes(dados)
		item["atributos"] = _ler_atributos(item, dados.get("atributosRelacionamento", dados.get("atributos", [])))
		item["completos"] = _atributos_completos(dados)
	for dados in _dicionarios(modelo, "especializacoes"):
		var item := _novo_item("especializacoes", dados, especializacoes)
		item["pai"] = _nome_de(dados.get("entidadePai"))
		item["filhas"] = _dicionarios(dados, "entidadesFilhas").map(func(f): return _nome_de(f)) \
				.filter(func(nome): return nome != "")
		# Restrições: true/false ou ausente (não conta). O rótulo antigo ("d", "t,x")
		# vira restrição; outro texto continua sendo um nome a conferir.
		var restricoes := _restricoes_do_rotulo(item.nome)
		if not restricoes.is_empty():
			item.nome = ""
			item.aceitos = [""]
		item["total"] = dados.total if dados.get("total") is bool else restricoes.get("total")
		item["exclusiva"] = dados.exclusiva if dados.get("exclusiva") is bool else restricoes.get("exclusiva")
	for dados in _dicionarios(modelo, "unioes"):
		var item := _novo_item("unioes", dados, unioes)
		item["categoria"] = _nome_de(dados.get("categoria"))
		item["superclasses"] = _dicionarios(dados, "superclasses").map(func(s): return _nome_de(s)) \
				.filter(func(nome): return nome != "")

	# Entidade citada num relacionamento, numa especialização ou numa união é
	# entidade do modelo, mesmo que o gabarito não a declare.
	for item in relacionamentos:
		for ponta in item.participantes:
			_garantir_entidade(ponta.nome)
	for item in especializacoes:
		for nome in [item.pai] + item.filhas:
			_garantir_entidade(nome)
	for item in unioes:
		for nome in [item.categoria] + item.superclasses:
			_garantir_entidade(nome)


## "t,x" -> {"total": true, "exclusiva": true}; texto que não é feito dessas
## letras -> {} (é um nome).
static func _restricoes_do_rotulo(rotulo: String) -> Dictionary:
	var letras := rotulo.to_lower().replace(",", " ").replace("/", " ").split(" ", false)
	if letras.is_empty():
		return {}
	var restricoes := {}
	for letra in letras:
		if LETRAS_DA_COMPLETUDE.has(letra):
			restricoes["total"] = LETRAS_DA_COMPLETUDE[letra]
		elif LETRAS_DA_DISJUNCAO.has(letra):
			restricoes["exclusiva"] = LETRAS_DA_DISJUNCAO[letra]
		else:
			return {}
	return restricoes


func _novo_item(tipo: String, dados: Dictionary, lista: Array) -> Dictionary:
	var nome := str(dados.get("nome", "")).strip_edges()
	var aceitos := [nome]
	var sinonimos = dados.get("sinonimos", [])
	for sinonimo in (sinonimos if sinonimos is Array else []):
		aceitos.append(str(sinonimo).strip_edges())
	var item := {"chave": "%s%d" % [tipo, itens.size()], "tipo": tipo, "nome": nome, "aceitos": aceitos, "dados": dados}
	itens[item.chave] = item
	lista.append(item)
	return item


func _nova_entidade(dados: Dictionary) -> Dictionary:
	var item := _novo_item("entidades", dados, entidades)
	item["fraca"] = dados.get("fraca", false) == true
	item["atributos"] = _ler_atributos(item, dados.get("atributos", []))
	item["completos"] = _atributos_completos(dados)
	return item


func _garantir_entidade(nome: String) -> void:
	if nome != "" and _item_pelo_nome(nome, entidades + agregacoes).is_empty():
		_nova_entidade({"nome": nome})


## Atributos de um dono; os componentes de um atributo composto ficam em
## "atributos" do próprio atributo. `atributos` recebe cada um antes dos componentes.
func _ler_atributos(dono: Dictionary, lista) -> Array:
	var lidos := []
	for dados in (lista if lista is Array else []):
		if not dados is Dictionary:
			continue
		var item := _novo_item("atributos", dados, atributos)
		item["dono"] = dono.chave
		item["opcional"] = dados.get("opcional", false) == true
		var marcas := {}
		for marca in MARCAS_DE_ATRIBUTO:
			var valor = dados.get(marca, false)
			# true = exigida; false = proibida; "opcional" = tanto faz
			marcas[marca] = "opcional" if str(valor) == "opcional" else valor == true
		item["marcas"] = marcas
		# Chave: true = o gabarito garante que identifica; false = garante que não
		# identifica (marcar desconta); ausente = o corretor tenta provar que não.
		item["garante_chave"] = dados.chavePrimaria if dados.get("chavePrimaria") is bool else null
		item["garante_parcial"] = dados.chaveParcial if dados.get("chaveParcial") is bool else null
		item["atributos"] = _ler_atributos(item, dados.get("componentes", []))
		lidos.append(item)
	return lidos


func _atributos_completos(dados: Dictionary) -> bool:
	return dados.get("atributosCompletos", regras.atributosExtras == "penalizar") == true


func _participantes(dados: Dictionary) -> Array:
	var fonte = dados.get("participantes")
	if not fonte is Array:
		fonte = [dados.get("entidadeOrigem"), dados.get("entidadeDestino")]
	var lista := []
	for ponta in fonte:
		var nome := _nome_de(ponta)
		if nome != "":
			var cardinalidade := str(ponta.get("cardinalidade", "")) if ponta is Dictionary else ""
			var papel := str(ponta.get("papel", "")).strip_edges() if ponta is Dictionary else ""
			lista.append({"nome": nome, "cardinalidade": cardinalidade, "papel": papel})
	return lista


func _liga_agregacao(relacionamento: Dictionary) -> bool:
	return relacionamento.participantes.any(func(p): return not _item_pelo_nome(p.nome, agregacoes).is_empty())


static func _dicionarios(dados: Dictionary, chave: String) -> Array:
	var lista = dados.get(chave, [])
	return lista.filter(func(x): return x is Dictionary) if lista is Array else []


static func _nome_de(referencia) -> String:
	if referencia is Dictionary:
		return str(referencia.get("nome", "")).strip_edges()
	if referencia is String:
		return referencia.strip_edges()
	return ""


# --- Consultas --------------------------------------------------------------------

## Item de `lista` com esse nome (ou sinônimo, ou "id" do gabarito).
func _item_pelo_nome(nome: String, lista: Array) -> Dictionary:
	if nome == "":
		return {}
	for item in lista:
		if str(item.dados.get("id", "")) == nome or nome in item.aceitos:
			return item
	return {}


## Bloco do jogador que corresponde à entidade (ou agregação) do modelo com esse nome.
func _bloco_de(nome: String) -> String:
	var item := _item_pelo_nome(nome, entidades + agregacoes)
	return par.get(item.chave, "") if not item.is_empty() else ""


## O bloco tem o nome do item (ou um dos sinônimos), exatamente?
func _mesmo_nome(id: String, item: Dictionary) -> bool:
	return blocos[id].nome != "" and blocos[id].nome in item.aceitos


func _livres(tipo: String) -> Array:
	return ids.filter(func(id): return blocos[id].tipo == tipo and not usado.has(id))


func _vizinhos_do_tipo(id: String, tipos: Array) -> Array:
	return ids.filter(func(v): return vizinhos[id].has(v) and blocos[v].tipo in tipos)


## Os dois blocos estão ligados, direto ou por um relacionamento/especialização/união?
func _ligados(a: String, b: String) -> bool:
	if vizinhos[a].has(b):
		return true
	for meio in vizinhos[a]:
		if blocos[meio].tipo in ["relacionamentos", "especializacoes", "unioes"] and vizinhos[meio].has(b):
			return true
	return false


## Linhas do jogador entre os dois blocos (vazio se não estão ligados).
func _linhas_entre(a: String, b: String) -> Array:
	return linhas_do_par.get(_chave_da_ligacao(a, b), [])


## Entidades (e agregações) que aparecem junto com `item` em algum
## relacionamento, especialização ou união do modelo.
func _vizinhas_no_modelo(item: Dictionary) -> Array:
	var grupos := []
	for relacionamento in relacionamentos:
		grupos.append(relacionamento.participantes.map(func(p): return p.nome))
	for especializacao in especializacoes:
		grupos.append([especializacao.pai] + especializacao.filhas)
	for uniao in unioes:
		grupos.append([uniao.categoria] + uniao.superclasses)
	var vizinhas := {}
	for grupo in grupos:
		var membros: Array = grupo.map(func(nome): return _item_pelo_nome(nome, entidades + agregacoes)) \
				.filter(func(m): return not m.is_empty())
		if membros.any(func(m): return m.chave == item.chave):
			for membro in membros:
				if membro.chave != item.chave:
					vizinhas[membro.chave] = membro
	return vizinhas.values()


static func _chave_da_ligacao(a: String, b: String) -> String:
	return a + "|" + b if a < b else b + "|" + a


# --- Casamento -----------------------------------------------------------------

func _casar(item: Dictionary, id: String, como: String) -> void:
	par[item.chave] = id
	como_casou[item.chave] = como
	usado[id] = item.chave


## `candidatos`: [nota, item, id]. Casa do mais parecido para o menos parecido;
## cada item e cada bloco ficam com um par só.
func _casar_em_ordem(candidatos: Array, como: String) -> void:
	candidatos.sort_custom(_vem_antes)
	for candidato in candidatos:
		var item: Dictionary = candidato[1]
		var id: String = candidato[2]
		if not par.has(item.chave) and not usado.has(id):
			_casar(item, id, como)


func _vem_antes(a: Array, b: Array) -> bool:
	if a[0] != b[0]:
		return a[0] > b[0]
	if a[1].chave != b[1].chave:
		return a[1].chave.naturalnocasecmp_to(b[1].chave) < 0
	return a[2].naturalnocasecmp_to(b[2]) < 0


func _casar_entidades() -> void:
	var candidatos := []
	for item in entidades:
		for id in _livres("entidades"):
			if _mesmo_nome(id, item):
				candidatos.append([1.0, item, id])
	_casar_em_ordem(candidatos, "nome")

	# As que sobraram casam pelo papel, uma por vez: cada par novo é pista para os próximos.
	while true:
		var melhor := []
		for item in entidades:
			if par.has(item.chave):
				continue
			for id in _livres("entidades"):
				var papel := _papel(item, id)
				if papel[0] >= 1 and papel[1] >= float(regras.limiarPapel):
					var candidato := [papel[1], item, id]
					if melhor.is_empty() or _vem_antes(candidato, melhor):
						melhor = candidato
		if melhor.is_empty():
			break
		_casar(melhor[1], melhor[2], "papel")


## Quanto o bloco `id` faz o papel da entidade `item`: atributos com os mesmos
## nomes e ligações com as mesmas entidades (só contam as já casadas).
## Devolve [acertos, fração].
func _papel(item: Dictionary, id: String) -> Array:
	var esperados := 0
	var acertos := 0
	var atributos_do_bloco := _vizinhos_do_tipo(id, ["atributos"])
	for atributo in item.atributos:
		esperados += 1
		if atributos_do_bloco.any(func(a): return _mesmo_nome(a, atributo)):
			acertos += 1
	for outra in _vizinhas_no_modelo(item):
		var bloco: String = par.get(outra.chave, "")
		if bloco != "":
			esperados += 1
			if _ligados(id, bloco):
				acertos += 1
	return [acertos, float(acertos) / esperados if esperados > 0 else 0.0]


func _casar_relacionamentos(lista: Array) -> void:
	var candidatos := []
	for item in lista:
		var pontas: Array = item.participantes.map(func(p): return _bloco_de(p.nome))
		for id in _livres("relacionamentos"):
			var ligadas := pontas.filter(func(b): return b != "" and vizinhos[id].has(b)).size()
			var nome := 1.0 if _mesmo_nome(id, item) else 0.0
			if ligadas > 0 or nome > 0.0:
				candidatos.append([float(ligadas) / maxi(pontas.size(), 1) + 0.5 * nome, item, id])
	_casar_em_ordem(candidatos, "ligacoes")


func _casar_agregacoes() -> void:
	var candidatos := []
	for item in agregacoes:
		var interno := _bloco_do_relacionamento(item.relacionamento)
		for id in _livres("agregacoes"):
			var nota := 1.0 if interno != "" and vizinhos[id].has(interno) else 0.0
			if _mesmo_nome(id, item):
				nota += 0.5
			candidatos.append([nota, item, id])
	_casar_em_ordem(candidatos, "ligacoes")


func _bloco_do_relacionamento(referencia: String) -> String:
	var item := _item_pelo_nome(referencia, relacionamentos)
	return par.get(item.chave, "") if not item.is_empty() else ""


func _casar_especializacoes() -> void:
	var candidatos := []
	for item in especializacoes:
		var membros: Array = ([item.pai] + item.filhas).map(func(nome): return _bloco_de(nome))
		for id in _livres("especializacoes"):
			var ligadas := membros.filter(func(b): return b != "" and vizinhos[id].has(b)).size()
			var nota := float(ligadas) / maxi(membros.size(), 1)
			if _mesmo_nome(id, item):
				nota += 0.5
			candidatos.append([nota, item, id])
	_casar_em_ordem(candidatos, "ligacoes")


func _casar_unioes() -> void:
	var candidatos := []
	for item in unioes:
		var membros: Array = ([item.categoria] + item.superclasses).map(func(nome): return _bloco_de(nome))
		for id in _livres("unioes"):
			var ligadas := membros.filter(func(b): return b != "" and vizinhos[id].has(b)).size()
			candidatos.append([float(ligadas) / maxi(membros.size(), 1), item, id])
	_casar_em_ordem(candidatos, "ligacoes")


func _casar_atributos() -> void:
	_casar_atributos_no_dono()
	# Os que não estão no dono certo: pelo nome, em qualquer lugar do quadro.
	var candidatos := []
	for atributo in atributos:
		if par.has(atributo.chave):
			continue
		for id in _livres("atributos"):
			if _mesmo_nome(id, atributo):
				candidatos.append([1.0, atributo, id])
	_casar_em_ordem(candidatos, "fora_do_lugar")
	# Componentes de um atributo composto que estava fora do lugar.
	_casar_atributos_no_dono()


func _casar_atributos_no_dono() -> void:
	# Um atributo composto aparece em `atributos` antes dos componentes, então
	# casa antes de virar dono deles.
	for dono in entidades + relacionamentos + agregacoes + atributos:
		var candidatos := []
		for atributo in dono.atributos:
			if par.has(atributo.chave):
				continue
			for id in _atributos_do_dono(dono):
				if not usado.has(id) and _mesmo_nome(id, atributo):
					candidatos.append([1.0, atributo, id])
		_casar_em_ordem(candidatos, "nome")


## Blocos de atributo ligados ao dono no quadro. A agregação e o relacionamento de
## dentro dela são a mesma coisa para os atributos: vale pendurar em qualquer um.
func _atributos_do_dono(dono: Dictionary) -> Array:
	var id_dono: String = par.get(dono.chave, "")
	if id_dono == "":
		return []
	var lista := _vizinhos_do_tipo(id_dono, ["atributos"])
	var parceiro := _parceiro_da_agregacao(dono)
	if parceiro != "":
		for id in _vizinhos_do_tipo(parceiro, ["atributos"]):
			if not id in lista:
				lista.append(id)
	return lista


## O bloco que faz par com o dono: o relacionamento de dentro da agregação, ou a
## agregação que embrulha o relacionamento. Vazio se não há.
func _parceiro_da_agregacao(dono: Dictionary) -> String:
	match dono.tipo:
		"agregacoes":
			return _bloco_do_relacionamento(dono.relacionamento)
		"relacionamentos":
			var agregacao := _agregacao_de(dono)
			return par.get(agregacao.chave, "") if not agregacao.is_empty() else ""
	return ""


## A agregação do modelo que embrulha o relacionamento `item` ({} se nenhuma).
func _agregacao_de(item: Dictionary) -> Dictionary:
	for agregacao in agregacoes:
		var dentro := _item_pelo_nome(agregacao.relacionamento, relacionamentos)
		if not dentro.is_empty() and dentro.chave == item.chave:
			return agregacao
	return {}


# --- Pontuação ----------------------------------------------------------------

func _peso(nome: String) -> float:
	return float(pesos.get(nome, 0.0))


func _somar(categoria: String, total: float, obtido: float) -> void:
	var placar: Dictionary = categorias.get_or_add(categoria, {"total": 0.0, "obtido": 0.0, "penalidade": 0.0})
	placar.total += total
	placar.obtido += obtido


func _perder(categoria: String, pontos: float, motivo: String) -> void:
	if pontos > 0.000001:
		perdas.append({"categoria": categoria, "pontos": pontos, "mensagem": motivo})


## Requisito que vale `peso`, do qual o jogador cumpriu a `fracao`.
func _requisito(categoria: String, peso: float, fracao: float, motivo: String) -> void:
	_somar(categoria, peso, peso * fracao)
	_perder(categoria, peso * (1.0 - fracao), motivo)


func _penalizar(categoria: String, peso: float, motivo: String) -> void:
	var placar: Dictionary = categorias.get_or_add(categoria, {"total": 0.0, "obtido": 0.0, "penalidade": 0.0})
	placar.penalidade += peso
	_perder(categoria, peso, motivo)


func _pontuar_entidades() -> void:
	var peso := _peso("entidade")
	for item in entidades:
		var id: String = par.get(item.chave, "")
		var nome := _q(item.nome)
		if id == "":
			_somar("Entidades", peso, 0.0)
			var pontos := peso
			var detalhe := ""
			if item.fraca:
				_somar("Marcações", _peso("marcacao"), 0.0)
				pontos += _peso("marcacao")
				detalhe = " (entidade fraca)"
			if _precisa_de_chave(item):
				_somar("Chaves", _peso("chave"), 0.0)
				pontos += _peso("chave")
			_perder("Entidades", pontos, "Falta a entidade %s%s.%s" % [nome, detalhe, _confusao(item)])
			continue

		var desenhada: String = blocos[id].nome
		if como_casou[item.chave] == "papel":
			var quem := "Uma entidade sem nome" if desenhada == "" else "A entidade %s" % _q(desenhada)
			var motivo := "%s faz o papel de %s (mesmas ligações e atributos): arraste a palavra %s até ela." % [quem, nome, nome]
			_requisito("Entidades", peso, float(regras.creditoPorPapel), motivo)
		else:
			_requisito("Entidades", peso, 1.0, "")

		var marcada: bool = blocos[id].dados.get("fraca", false) == true
		var rotulo := _q(desenhada if desenhada != "" else item.nome)
		if item.fraca:
			_requisito("Marcações", _peso("marcacao"), 1.0 if marcada else 0.0,
					"A entidade %s é fraca (só existe ligada a outra): selecione e tecle F para o contorno duplo." % rotulo)
		elif marcada:
			_penalizar("Marcações", _peso("marcacao"), "A entidade %s está marcada como fraca, mas não é." % rotulo)


func _pontuar_relacionamentos() -> void:
	for item in relacionamentos:
		var id: String = par.get(item.chave, "")
		var entre := _lista_txt(item.participantes.map(func(p): return p.nome))
		if id == "":
			_pontuar_relacionamento_ausente(item, entre)
			continue
		var rotulo := _rotulo(id, item)

		if not item.nome_livre:
			var desenhado: String = blocos[id].nome
			var certo := _mesmo_nome(id, item)
			var motivo := ""
			if desenhado == "":
				motivo = "O relacionamento entre %s está sem nome; o esperado é %s." % [entre, _q(item.nome)]
			elif not certo:
				motivo = "O relacionamento entre %s se chama %s, mas o esperado é %s." % [entre, _q(desenhado), _q(item.nome)]
			_requisito("Relacionamentos", _peso("relacionamento"), 1.0 if certo else 0.0, motivo)

		_pontuar_pontas(item, id, rotulo)

		var identificador: bool = blocos[id].dados.get("identificador", false) == true
		if item.identificador:
			_requisito("Marcações", _peso("marcacao"), 1.0 if identificador else 0.0,
					"O %s liga uma entidade fraca à dona dela: selecione e tecle F para marcá-lo como identificador (contorno duplo)." % rotulo)
		elif identificador:
			_penalizar("Marcações", _peso("marcacao"), "O %s está marcado como identificador, mas nenhuma entidade fraca depende dele." % rotulo)


func _pontuar_relacionamento_ausente(item: Dictionary, entre: String) -> void:
	var pontos := 0.0
	if not item.nome_livre:
		_somar("Relacionamentos", _peso("relacionamento"), 0.0)
		pontos += _peso("relacionamento")
	for ponta in item.participantes:
		pontos += _ponta_perdida(ponta)
	if item.identificador:
		_somar("Marcações", _peso("marcacao"), 0.0)
		pontos += _peso("marcacao")
	var motivo := ("Falta um relacionamento entre %s." % entre) if item.nome_livre \
			else ("Falta o relacionamento %s entre %s." % [_q(item.nome), entre])
	_perder("Relacionamentos", pontos, motivo + _ligacao_direta(item) + _confusao(item))


## Pontos de uma ponta do relacionamento que o jogador não desenhou: a ligação,
## o máximo, o mínimo e o papel que o gabarito pede (somados ao total).
func _ponta_perdida(ponta: Dictionary) -> float:
	var pontos := _peso("participacao")
	_somar("Relacionamentos", _peso("participacao"), 0.0)
	if _classe(ponta.cardinalidade) != "":
		_somar("Cardinalidades", _peso("cardinalidade"), 0.0)
		pontos += _peso("cardinalidade")
	if _minimo(ponta.cardinalidade) != "":
		_somar("Cardinalidades", _peso("minimo"), 0.0)
		pontos += _peso("minimo")
	if ponta.papel != "":
		_somar("Relacionamentos", _peso("papel"), 0.0)
		pontos += _peso("papel")
	return pontos


## Participação de cada entidade no relacionamento, a cardinalidade (máximo e
## mínimo) e o papel de cada ponta. Cada ponta fica com uma linha do jogador: no
## autorrelacionamento a mesma entidade aparece em duas pontas e precisa de duas
## linhas, e qual linha é qual ponta se decide pelo papel e pela cardinalidade.
func _pontuar_pontas(item: Dictionary, id: String, rotulo: String) -> void:
	var por_bloco := {}  # bloco -> pontas do modelo que caem nele
	var ternario_explicado := false
	for ponta in item.participantes:
		var bloco := _bloco_de(ponta.nome)
		if bloco == "" or not vizinhos[id].has(bloco):
			var motivo := "O %s não está ligado a %s" % [rotulo, _q(ponta.nome)]
			if bloco == "":
				var de_agregacao := not _item_pelo_nome(ponta.nome, agregacoes).is_empty()
				motivo += " (essa %s não está no quadro)" % ("agregação" if de_agregacao else "entidade")
			motivo += "."
			# Relacionamento de três ou mais: diz uma vez que é um losango só.
			if item.participantes.size() >= 3 and not ternario_explicado:
				ternario_explicado = true
				motivo += (" Ele é ternário: um losango só, ligado em %s ao mesmo tempo. Losangos de dois em dois "
						+ "perdem quem estava junto com quem.") % _lista_txt(item.participantes.map(func(p): return p.nome))
			_perder("Relacionamentos", _ponta_perdida(ponta), motivo)
		else:
			por_bloco.get_or_add(bloco, []).append(ponta)

	var erradas := []
	var minimos := []
	for bloco in por_bloco:
		var pontas: Array = por_bloco[bloco]
		var linhas := _linhas_entre(id, bloco)
		ligacao_explicada[_chave_da_ligacao(id, bloco)] = true
		var escolhidas := _escolher_linhas(pontas, linhas)
		var sem_linha := []
		for i in pontas.size():
			var ponta: Dictionary = pontas[i]
			if escolhidas[i] == null:
				sem_linha.append(ponta)
				continue
			var linha: Dictionary = escolhidas[i]
			_somar("Relacionamentos", _peso("participacao"), _peso("participacao"))
			var esperada := _classe(ponta.cardinalidade)
			if esperada != "":
				var certa := _classe(linha.cardinalidade) == esperada
				_somar("Cardinalidades", _peso("cardinalidade"), _peso("cardinalidade") if certa else 0.0)
				if not certa:
					erradas.append({"ponta": _nome_da_ponta(ponta), "desenhada": linha.cardinalidade, "esperada": esperada})
			var minimo := _minimo(ponta.cardinalidade)
			if minimo != "":
				var certo := _minimo(linha.cardinalidade) == minimo
				_somar("Cardinalidades", _peso("minimo"), _peso("minimo") if certo else 0.0)
				if not certo:
					minimos.append({"ponta": ponta, "desenhada": linha.cardinalidade, "esperado": minimo})
			if ponta.papel != "":
				var desenhado: String = linha.papel
				var motivo := ("No %s, a linha de %s está sem papel; ela é a ponta %s (arraste a palavra %s até a linha)."
						% [rotulo, _q(ponta.nome), _q(ponta.papel), _q(ponta.papel)]) if desenhado == "" \
						else ("No %s, a linha de %s tem o papel %s, mas deveria ser %s." % [rotulo, _q(ponta.nome), _q(desenhado), _q(ponta.papel)])
				_requisito("Relacionamentos", _peso("papel"), 1.0 if desenhado == ponta.papel else 0.0, motivo)
		if not sem_linha.is_empty():
			var pontos := 0.0
			for ponta in sem_linha:
				pontos += _ponta_perdida(ponta)
			var papeis := pontas.map(func(p): return p.papel).filter(func(p): return p != "")
			_perder("Relacionamentos", pontos, ("O %s liga a entidade %s a ela mesma (autorrelacionamento): ligue %s ao losango %d vezes, "
					+ "uma linha para cada papel%s. Para ligar de novo, selecione a entidade e clique no losango outra vez.")
					% [rotulo, _q(blocos[bloco].nome), _q(blocos[bloco].nome), pontas.size(),
					(" (%s)" % _lista_txt(papeis)) if not papeis.is_empty() else ""])
		for extra in linhas.size() - pontas.size():
			_penalizar("Itens a mais", _peso("extra"), ("A entidade %s está ligada %d vezes ao %s. Duas linhas entre a mesma entidade e o losango "
					+ "só no autorrelacionamento, quando a entidade aparece nas duas pontas.") % [_nome_txt(bloco), linhas.size(), rotulo])
	_explicar_cardinalidades(rotulo, item.participantes.size(), erradas)
	_explicar_minimos(item, rotulo, minimos)

	# Ligação com uma entidade do modelo que não participa deste relacionamento.
	# (Ligação com um bloco a mais não conta aqui: o bloco já é penalizado.)
	for outro in _vizinhos_do_tipo(id, ["entidades", "agregacoes"]):
		var ligacao := _chave_da_ligacao(id, outro)
		if usado.has(outro) and not ligacao_explicada.has(ligacao):
			ligacao_explicada[ligacao] = true
			_penalizar("Itens a mais", _peso("extra"), "O %s também está ligado a %s, que não participa dele." % [rotulo, _q(blocos[outro].nome)])


## Escolhe, para cada ponta do modelo, uma das linhas do jogador entre o losango
## e a entidade (null se faltou linha): a combinação que mais acerta papel,
## máximo e mínimo. São no máximo 2 ou 3 linhas, então dá para testar todas.
func _escolher_linhas(pontas: Array, linhas: Array) -> Array:
	var melhor := {"nota": -1.0, "escolha": []}
	_testar_escolhas(pontas, linhas, [], {}, melhor)
	return melhor.escolha


func _testar_escolhas(pontas: Array, linhas: Array, escolha: Array, usadas: Dictionary, melhor: Dictionary) -> void:
	if escolha.size() == pontas.size():
		var nota := 0.0
		for i in pontas.size():
			if escolha[i] != null:
				nota += 8.0 + _parecenca(pontas[i], escolha[i])
		if nota > melhor.nota:
			melhor.nota = nota
			melhor.escolha = escolha.duplicate()
		return
	var sobrou := false
	for j in linhas.size():
		if not usadas.has(j):
			sobrou = true
			usadas[j] = true
			_testar_escolhas(pontas, linhas, escolha + [linhas[j]], usadas, melhor)
			usadas.erase(j)
	if not sobrou or linhas.size() < pontas.size():
		_testar_escolhas(pontas, linhas, escolha + [null], usadas, melhor)


static func _parecenca(ponta: Dictionary, linha: Dictionary) -> float:
	var nota := 0.0
	if ponta.papel != "" and linha.papel == ponta.papel:
		nota += 4.0
	if _classe(ponta.cardinalidade) != "" and _classe(linha.cardinalidade) == _classe(ponta.cardinalidade):
		nota += 2.0
	if _minimo(ponta.cardinalidade) != "" and _minimo(linha.cardinalidade) == _minimo(ponta.cardinalidade):
		nota += 1.0
	return nota


## 'funcionário', ou 'funcionário' (supervisor) quando a ponta tem papel.
static func _nome_da_ponta(ponta: Dictionary) -> String:
	return _q(ponta.nome) + ((" (%s)" % ponta.papel) if ponta.papel != "" else "")


func _explicar_cardinalidades(rotulo: String, quantas_pontas: int, erradas: Array) -> void:
	var peso := _peso("cardinalidade")
	if quantas_pontas == 2 and erradas.size() == 2 \
			and _classe(erradas[0].desenhada) == erradas[1].esperada \
			and _classe(erradas[1].desenhada) == erradas[0].esperada:
		_perder("Cardinalidades", 2 * peso, ("As cardinalidades do %s estão invertidas: do lado de %s o máximo é %s e do lado de %s é %s. "
				+ "Lembre: o número perto de cada entidade diz quantas dela se ligam a uma da outra ponta.")
				% [rotulo, erradas[0].ponta, _mostrar(erradas[0].esperada), erradas[1].ponta, _mostrar(erradas[1].esperada)])
		return
	for errada in erradas:
		var desenhada: String = errada.desenhada if errada.desenhada != "" else "sem número"
		_perder("Cardinalidades", peso, "No %s, do lado de %s a cardinalidade está %s, mas o máximo deveria ser %s."
				% [rotulo, errada.ponta, desenhada, _mostrar(errada.esperada)])


## Mínimo errado: diz o que o número quer dizer. Perto da entidade E, o mínimo
## é quantas E, no mínimo, cada ocorrência da outra ponta tem: 1 = toda outra
## tem pelo menos uma E (participação total da outra); 0 = pode não ter nenhuma.
func _explicar_minimos(item: Dictionary, rotulo: String, minimos: Array) -> void:
	for errado in minimos:
		var ponta: Dictionary = errado.ponta
		var desenhado := _minimo(errado.desenhada)
		var mensagem := "No %s, do lado de %s o mínimo está %s, mas deveria ser %s" \
				% [rotulo, _nome_da_ponta(ponta), desenhado if desenhado != "" else "sem número (use (min,max), como (0,N))", errado.esperado]
		var outras: Array = item.participantes.filter(func(p): return p != ponta)
		if outras.size() == 1:
			var outra := _nome_da_ponta(outras[0])
			if errado.esperado == "1":
				mensagem += ": todo %s tem pelo menos um %s (participação total de %s)" % [outra, _nome_da_ponta(ponta), outra]
			else:
				mensagem += ": um %s pode não ter nenhum %s (participação parcial de %s)" % [outra, _nome_da_ponta(ponta), outra]
		_perder("Cardinalidades", _peso("minimo"), mensagem + ".")


## Você ligou as entidades direto, sem o losango? (só para explicar a falta)
func _ligacao_direta(item: Dictionary) -> String:
	var pontas: Array = item.participantes.map(func(p): return _bloco_de(p.nome))
	for i in pontas.size():
		for j in range(i + 1, pontas.size()):
			var a: String = pontas[i]
			var b: String = pontas[j]
			if a != "" and b != "" and vizinhos[a].has(b):
				ligacao_explicada[_chave_da_ligacao(a, b)] = true
				return " Você ligou %s direto em %s: a ligação precisa passar por um relacionamento (losango)." \
						% [_nome_txt(a), _nome_txt(b)]
	return ""


func _pontuar_atributos() -> void:
	var peso := _peso("atributo")
	for atributo in atributos:
		if atributo.opcional:
			continue
		var id: String = par.get(atributo.chave, "")
		var exigidas: Array = MARCAS_DE_ATRIBUTO.keys().filter(func(m): return atributo.marcas[m] is bool and atributo.marcas[m])
		if id == "":
			_somar("Atributos", peso, 0.0)
			for marca in exigidas:
				_somar("Marcações", _peso("marcacao"), 0.0)
			var tipo := " ".join(["atributo"] + exigidas.map(func(m): return MARCAS_DE_ATRIBUTO[m][1]))
			_perder("Atributos", peso + exigidas.size() * _peso("marcacao"),
					"Falta o %s %s %s.%s" % [tipo, _q(atributo.nome), _do_dono(atributo), _confusao(atributo)])
			continue

		if como_casou[atributo.chave] == "fora_do_lugar":
			_requisito("Atributos", peso, float(regras.creditoForaDoLugar), _fora_do_lugar(atributo, id))
		else:
			ligacao_explicada[_chave_da_ligacao(id, par[atributo.dono])] = true
			_requisito("Atributos", peso, 1.0, "")
		_pontuar_marcas(atributo, id)


func _fora_do_lugar(atributo: Dictionary, id: String) -> String:
	var donos := _donos_no_quadro(id)
	for dono in donos:
		ligacao_explicada[_chave_da_ligacao(id, dono)] = true
	var nome := _q(blocos[id].nome)
	if donos.is_empty():
		return "O atributo %s está solto: ligue-o %s." % [nome, _ao_dono(atributo)]
	# Só ligado a outros atributos, mas o gabarito põe o atributo direto numa
	# entidade ou relacionamento: o jogador encadeou atributos, e na notação
	# isso quer dizer atributo composto.
	if blocos[donos[0]].tipo == "atributos" and itens[atributo.dono].tipo != "atributos":
		return ("O atributo %s está ligado ao atributo %s. Ligar um atributo em outro quer dizer que ele é parte "
				+ "de um atributo composto (como 'rua' dentro de 'endereço'); ligue %s direto %s.") \
				% [nome, _nome_txt(_atributo_de_cima(id)), nome, _ao_dono(atributo)]
	return "O atributo %s está ligado a %s, mas é atributo %s." \
			% [nome, _lista_txt(donos.map(func(d): return blocos[d].nome)), _do_dono(atributo)]


## Numa cadeia de atributos, o vizinho de `id` mais perto de uma entidade ou
## relacionamento (o "de cima"). Sem caminho até um deles, o primeiro vizinho.
func _atributo_de_cima(id: String) -> String:
	var candidatos := _vizinhos_do_tipo(id, ["atributos"])
	var melhor: String = candidatos[0]
	var menor := INF
	for vizinho in candidatos:
		var passos := _passos_ate_um_dono(vizinho, id)
		if passos < menor:
			menor = passos
			melhor = vizinho
	return melhor


## Quantos atributos há entre `inicio` e a entidade (ou relacionamento) mais
## próxima, andando só por atributos e sem passar por `evitar`.
func _passos_ate_um_dono(inicio: String, evitar: String) -> float:
	var visitados := {inicio: true, evitar: true}
	var fila := [[inicio, 0]]
	while not fila.is_empty():
		var atual: Array = fila.pop_front()
		if not _vizinhos_do_tipo(atual[0], DONOS_DE_ATRIBUTO).is_empty():
			return atual[1]
		for proximo in _vizinhos_do_tipo(atual[0], ["atributos"]):
			if not visitados.has(proximo):
				visitados[proximo] = true
				fila.append([proximo, atual[1] + 1])
	return INF


func _pontuar_marcas(atributo: Dictionary, id: String) -> void:
	var dados: Dictionary = blocos[id].dados
	var nome := _q(blocos[id].nome)
	for marca in MARCAS_DE_ATRIBUTO:
		var esperada = atributo.marcas[marca]
		if not esperada is bool:
			continue  # "opcional": tanto faz
		var campo: String = MARCAS_DE_ATRIBUTO[marca][0]
		var como: String = MARCAS_DE_ATRIBUTO[marca][1]
		var marcada: bool = dados.get(campo, false) == true
		if esperada:
			_requisito("Marcações", _peso("marcacao"), 1.0 if marcada else 0.0, "O atributo %s %s deveria ser %s (%s)."
					% [nome, _do_dono(atributo), como, MARCAS_DE_ATRIBUTO[marca][2]])
		elif marcada:
			_penalizar("Marcações", _peso("marcacao"), "O atributo %s %s está marcado como %s, mas não é."
					% [nome, _do_dono(atributo), como])


func _pontuar_especializacoes() -> void:
	var peso := _peso("especializacao")
	for item in especializacoes:
		var id: String = par.get(item.chave, "")
		var membros: Array = [item.pai] + item.filhas
		var descricao := "de %s em %s" % [_q(item.pai), _lista_txt(item.filhas)]
		var com_rotulo: bool = item.nome != ""
		var restricoes := (0 if item.total == null else 1) + (0 if item.exclusiva == null else 1)
		if id == "":
			var pontos := peso * (membros.size() + (1 if com_rotulo else 0) + restricoes)
			_somar("Especializações", pontos, 0.0)
			var trocada := _desenhada_no_lugar("unioes", membros,
					" Você desenhou uma união (círculo com U) ligando %s. União é quando a entidade é uma coisa OU outra, sem nada em comum; aqui %s e as filhas são o mesmo tipo de coisa, com dados e chave em comum: é especialização (triângulo)."
					% ["%s", _q(item.pai)])
			_perder("Especializações", pontos, "Falta a especialização %s: um triângulo ligado a %s.%s"
					% [descricao, _lista_txt(membros), trocada if trocada != "" else _confusao(item)])
			continue

		for nome in membros:
			var bloco := _bloco_de(nome)
			var ligada: bool = bloco != "" and vizinhos[id].has(bloco)
			if ligada:
				ligacao_explicada[_chave_da_ligacao(id, bloco)] = true
			_requisito("Especializações", peso, 1.0 if ligada else 0.0, "A especialização %s não está ligada a %s%s."
					% [descricao, _q(nome), "" if bloco != "" else " (essa entidade não está no quadro)"])
		if com_rotulo:
			_requisito("Especializações", peso, 1.0 if _mesmo_nome(id, item) else 0.0,
					"A especialização %s deveria ter %s no triângulo." % [descricao, _q(item.nome)])
		var desenhadas := _restricoes_do_bloco(id)
		var filhas := _lista_txt(item.filhas).replace(" e ", " ou ")
		if item.total != null:
			var explicacao := ("total (t): todo %s é também %s" % [_q(item.pai), filhas]) if item.total \
					else ("parcial (p): pode existir %s que não é %s" % [_q(item.pai), filhas])
			_requisito("Especializações", peso, 1.0 if desenhadas.get("total") == item.total else 0.0,
					"A especialização %s é %s. Selecione o triângulo e tecle T até aparecer %s."
					% [descricao, explicacao, "t" if item.total else "p"])
		if item.exclusiva != null:
			var explicacao := ("exclusiva (x): um %s não pode ser %s ao mesmo tempo" % [_q(item.pai), _lista_txt(item.filhas)]) if item.exclusiva \
					else ("compartilhada (c): um %s pode ser %s ao mesmo tempo" % [_q(item.pai), _lista_txt(item.filhas)])
			_requisito("Especializações", peso, 1.0 if desenhadas.get("exclusiva") == item.exclusiva else 0.0,
					"A especialização %s é %s. Selecione o triângulo e tecle X até aparecer %s."
					% [descricao, explicacao, "x" if item.exclusiva else "c"])
		for outro in _vizinhos_do_tipo(id, ["entidades"]):
			var ligacao := _chave_da_ligacao(id, outro)
			if usado.has(outro) and not ligacao_explicada.has(ligacao):
				ligacao_explicada[ligacao] = true
				_penalizar("Itens a mais", _peso("extra"), "A especialização %s também está ligada a %s, que não faz parte dela."
						% [descricao, _q(blocos[outro].nome)])


## Triângulo no lugar da união, ou círculo no lugar do triângulo: um bloco do
## `tipo` que sobrou, ligado a pelo menos duas das entidades `membros`. Ele fica
## explicado (não volta como "a mais") e a frase `explicacao` recebe as
## entidades no %s. Vazio se não há.
func _desenhada_no_lugar(tipo: String, membros: Array, explicacao: String) -> String:
	var dos_membros: Array = membros.map(func(nome): return _bloco_de(nome)).filter(func(b): return b != "")
	for id in _livres(tipo):
		var ligadas := dos_membros.filter(func(b): return vizinhos[id].has(b))
		if ligadas.size() >= 2:
			usado[id] = "explicado"
			for outro in vizinhos[id]:
				ligacao_explicada[_chave_da_ligacao(id, outro)] = true
			return explicacao % _lista_txt(ligadas.map(func(b): return blocos[b].nome))
	return ""


## Restrições que o jogador pôs no triângulo: {"total": bool, "exclusiva": bool}
## (só as que marcou). Save antigo com letras no nome ("d", "t,x") também vale.
func _restricoes_do_bloco(id: String) -> Dictionary:
	var dados: Dictionary = blocos[id].dados
	var restricoes := _restricoes_do_rotulo(blocos[id].nome)
	var completude := str(dados.get("completude", ""))
	var disjuncao := str(dados.get("disjuncao", ""))
	if LETRAS_DA_COMPLETUDE.has(completude):
		restricoes["total"] = LETRAS_DA_COMPLETUDE[completude]
	if LETRAS_DA_DISJUNCAO.has(disjuncao):
		restricoes["exclusiva"] = LETRAS_DA_DISJUNCAO[disjuncao]
	return restricoes


func _pontuar_unioes() -> void:
	var peso := _peso("uniao")
	for item in unioes:
		var id: String = par.get(item.chave, "")
		var membros: Array = [item.categoria] + item.superclasses
		var descricao := "%s, que junta %s" % [_q(item.categoria), _lista_txt(item.superclasses)]
		if id == "":
			_somar("Uniões", peso * membros.size(), 0.0)
			var trocada := _desenhada_no_lugar("especializacoes", membros,
					" Você desenhou uma especialização (triângulo) ligando %s. Especialização é quando as filhas são tipos de uma entidade, com dados e chave em comum; aqui %s não têm nada em comum: é união (círculo com U)."
					% ["%s", _lista_txt(item.superclasses)])
			_perder("Uniões", peso * membros.size(), ("Falta a união (categoria) %s: um círculo com U ligado a %s. "
					+ "Cada %s é um de %s, que não têm uma entidade em comum.%s")
					% [descricao, _lista_txt(membros), _q(item.categoria), _lista_txt(item.superclasses).replace(" e ", " ou "),
					trocada if trocada != "" else _confusao(item)])
			continue
		for nome in membros:
			var bloco := _bloco_de(nome)
			var ligada: bool = bloco != "" and vizinhos[id].has(bloco)
			if ligada:
				ligacao_explicada[_chave_da_ligacao(id, bloco)] = true
			_requisito("Uniões", peso, 1.0 if ligada else 0.0, "A união %s, não está ligada a %s%s."
					% [descricao, _q(nome), "" if bloco != "" else " (essa entidade não está no quadro)"])
		for outro in _vizinhos_do_tipo(id, ["entidades"]):
			var ligacao := _chave_da_ligacao(id, outro)
			if usado.has(outro) and not ligacao_explicada.has(ligacao):
				ligacao_explicada[ligacao] = true
				_penalizar("Itens a mais", _peso("extra"), "A união %s, também está ligada a %s, que não faz parte dela."
						% [descricao, _q(blocos[outro].nome)])


func _pontuar_agregacoes() -> void:
	var peso := _peso("agregacao")
	for item in agregacoes:
		var id: String = par.get(item.chave, "")
		var relacionamento := _item_pelo_nome(item.relacionamento, relacionamentos)
		var envolvido := _q(relacionamento.nome if not relacionamento.is_empty() else item.relacionamento)
		var nome := (" " + _q(item.nome)) if item.nome != "" else ""
		if id == "":
			var pontos := 2 * peso
			_somar("Agregações", 2 * peso, 0.0)
			if item.tipo_de_chave in ["propria", "composta"]:
				_somar("Chaves", _peso("chave"), 0.0)  # sem a agregação, falta também a chave dela
				pontos += _peso("chave")
			_perder("Agregações", pontos, "Falta a agregação%s envolvendo o relacionamento %s." % [nome, envolvido])
			continue
		_requisito("Agregações", peso, 1.0, "")
		var interno: String = par.get(relacionamento.chave, "") if not relacionamento.is_empty() else ""
		var ligada: bool = interno != "" and vizinhos[id].has(interno)
		if ligada:
			ligacao_explicada[_chave_da_ligacao(id, interno)] = true
		_requisito("Agregações", peso, 1.0 if ligada else 0.0,
				"A agregação%s não está ligada ao relacionamento %s, que ela envolve." % [nome, envolvido])


## Toda entidade precisa de chave, menos as que herdam a chave de outra: as
## filhas de uma especialização e a categoria de uma união.
func _precisa_de_chave(item: Dictionary) -> bool:
	var herdam := []
	for especializacao in especializacoes:
		herdam.append_array(especializacao.filhas)
	for uniao in unioes:
		herdam.append(uniao.categoria)
	return not herdam.any(func(nome): return _item_pelo_nome(nome, entidades).get("chave", "") == item.chave)


## Chaves das entidades. A entidade forte precisa de pelo menos um atributo
## marcado com C (chave: sublinhado) e a fraca, com P (chave parcial: sublinhado
## tracejado). O corretor não exige uma chave certa: aceita a que o jogador
## marcou, a não ser que consiga provar que ela não identifica
## (_porque_nao_identifica()). Provar que não serve desconta; não conseguir
## provar nada não desconta.
func _pontuar_chaves() -> void:
	var peso := _peso("chave")
	for item in entidades:
		var id: String = par.get(item.chave, "")
		if id == "":
			continue  # a falta da entidade já levou o ponto da chave
		var marcadas := _vizinhos_do_tipo(id, ["atributos"]).filter(func(a): return _marca_de_chave(a) != "")
		var composta := marcadas.filter(func(a): return _marca_de_chave(a) == "chave").size() >= 2
		var aceitas := []
		var motivos := []
		for atributo in marcadas:
			var motivo := _porque_nao_identifica(atributo, item, composta)
			if motivo == "":
				aceitas.append(atributo)
				chaves_aceitas[atributo] = true
			else:
				motivos.append(motivo)
		var rotulo := _q(blocos[id].nome if blocos[id].nome != "" else item.nome)

		if not _precisa_de_chave(item):
			for motivo in motivos:
				_penalizar("Chaves", peso, motivo)
			if not aceitas.is_empty():
				avisos.append("A entidade %s herda a chave da entidade de cima (especialização ou união); não precisa de chave própria." % rotulo)
			continue
		if not aceitas.is_empty():
			_requisito("Chaves", peso, 1.0, "")
			for motivo in motivos:
				_penalizar("Chaves", peso, motivo)
			continue
		# Sem chave que sirva: um ponto só, com o porquê de cada marcada.
		var exemplo := _exemplo_de_chave(item)
		var mensagem := ""
		if item.fraca:
			mensagem = ("A entidade fraca %s precisa de uma chave parcial: o atributo que, junto com a chave da entidade dona, "
					+ "identifica cada %s%s. Selecione o atributo e tecle P (o nome fica sublinhado com tracejado).") % [rotulo, rotulo, exemplo]
		else:
			mensagem = ("A entidade %s precisa de uma chave: um atributo que identifique cada %s, sem repetir%s. "
					+ "Ligue o atributo nela, selecione e tecle C (o nome fica sublinhado).") % [rotulo, rotulo, exemplo]
		if not motivos.is_empty():
			mensagem = " ".join(motivos) + " " + mensagem
		_requisito("Chaves", peso, 0.0, mensagem)

	for item in agregacoes:
		_pontuar_chave_da_agregacao(item)

	# Atributo de relacionamento não é chave: quem identifica são as entidades. (O
	# do relacionamento embrulhado por uma agregação com tipo de chave segue a regra
	# da agregação.)
	var de_agregacao := {}
	for item in agregacoes:
		if item.tipo_de_chave != "":
			var dentro := _bloco_do_relacionamento(item.relacionamento)
			if dentro != "":
				de_agregacao[dentro] = true
	for id in ids:
		if blocos[id].tipo != "atributos" or _marca_de_chave(id) == "":
			continue
		var donos := _vizinhos_do_tipo(id, ["relacionamentos"]).filter(func(d): return not de_agregacao.has(d))
		if not donos.is_empty():
			_penalizar("Chaves", peso, "%s está marcado como chave, mas é atributo do relacionamento %s: relacionamento não tem chave própria (quem identifica são as entidades que ele liga)."
					% [_nome_txt(id), _nome_txt(donos[0])])


## Chave da agregação, pelo tipo que o gabarito diz:
##   "entidades" ... a agregação é identificada pelas chaves das entidades que ela
##                   junta: nenhum atributo dela é chave (marcar desconta);
##   "propria" ..... um atributo dela identifica sozinho: C (como a de entidade);
##   "composta" .... um atributo dela identifica junto com as chaves das entidades:
##                   P (chave parcial, como a da entidade fraca).
## As provas de que não serve são as mesmas (derivado, multivalorado, gabarito e,
## na chave própria sozinha, a lista de palavras que se repetem). Sem chave que
## sirva, um ponto só, com o porquê de cada marcada.
func _pontuar_chave_da_agregacao(item: Dictionary) -> void:
	var tipo: String = item.tipo_de_chave
	var id: String = par.get(item.chave, "")
	if tipo == "" or id == "":
		return  # sem regra, ou a falta da agregação já levou o ponto
	var peso := _peso("chave")
	var rotulo := _q(blocos[id].nome if blocos[id].nome != "" else item.nome)
	var dentro := _item_pelo_nome(item.relacionamento, relacionamentos)
	var entidades_de_dentro := _lista_txt(dentro.participantes.map(func(p): return p.nome)) if not dentro.is_empty() else "as entidades"
	var marcadas := _atributos_do_dono(item).filter(func(a): return _marca_de_chave(a) != "")
	if tipo == "entidades":
		for atributo in marcadas:
			_penalizar("Chaves", peso, ("%s está marcado como chave, mas a agregação %s já é identificada pelas chaves de %s, "
					+ "as entidades que ela junta: ela não precisa de chave própria.") % [_nome_txt(atributo), rotulo, entidades_de_dentro])
		return
	var marca_certa := "chave" if tipo == "propria" else "parcial"
	var aceitas := []
	var motivos := []
	for atributo in marcadas:
		var motivo := _porque_nao_identifica_na_agregacao(atributo, item, marca_certa, marcadas.size() >= 2, rotulo, entidades_de_dentro)
		if motivo == "":
			aceitas.append(atributo)
			chaves_aceitas[atributo] = true
		else:
			motivos.append(motivo)
	if not aceitas.is_empty():
		_requisito("Chaves", peso, 1.0, "")
		for motivo in motivos:
			_penalizar("Chaves", peso, motivo)
		return
	var exemplo := ""
	for atributo in item.atributos:
		if (tipo == "propria" and atributo.garante_chave == true) or (tipo == "composta" and atributo.garante_parcial == true):
			exemplo = " (por exemplo, %s)" % _q(atributo.nome)
			break
	var mensagem := ("A agregação %s tem chave própria: um atributo dela identifica cada %s sozinho%s. "
			+ "Ligue o atributo na agregação, selecione e tecle C (o nome fica sublinhado).") % [rotulo, rotulo, exemplo] if tipo == "propria" \
			else ("A agregação %s é identificada pelas chaves de %s junto com um atributo dela%s, porque só as chaves das entidades "
			+ "se repetem. Ligue o atributo na agregação, selecione e tecle P (sublinhado tracejado).") % [rotulo, entidades_de_dentro, exemplo]
	if not motivos.is_empty():
		mensagem = " ".join(motivos) + " " + mensagem
	_requisito("Chaves", peso, 0.0, mensagem)


## Por que o atributo `id`, marcado como chave na agregação, não serve. A marca
## certa é C (chave própria) ou P (composta com as chaves das entidades).
func _porque_nao_identifica_na_agregacao(id: String, item: Dictionary, marca_certa: String, composta: bool,
		rotulo: String, entidades_de_dentro: String) -> String:
	var marca := _marca_de_chave(id)
	var nome := _nome_txt(id)
	if marca != marca_certa:
		if marca_certa == "chave":
			return "%s está marcado como chave parcial (P), mas sozinho já identifica cada %s: é chave (C)." % [nome, rotulo]
		return ("%s está marcado como chave (C), mas sozinho não identifica cada %s: ele só identifica junto com as chaves "
				+ "de %s. Isso é chave parcial (tecla P).") % [nome, rotulo, entidades_de_dentro]
	var dados: Dictionary = blocos[id].dados
	if dados.get("derivado", false) == true:
		return "%s é derivado (calculado a partir de outros dados): não serve de chave." % nome
	if dados.get("multivalorado", false) == true:
		return "%s é multivalorado (guarda vários valores): não serve de chave." % nome
	var repete := "%s não serve de chave: o mesmo valor em %s aparece em mais de um registro de %s." % [nome, nome, rotulo]
	var do_gabarito := _atributo_do_gabarito(id, item)
	if not do_gabarito.is_empty():
		var garantia = do_gabarito.garante_chave if marca_certa == "chave" else do_gabarito.garante_parcial
		if garantia == true:
			return ""
		if garantia == false:
			return repete
	if marca_certa == "chave" and not composta and _palavra_que_repete(blocos[id].nome):
		return repete
	return ""


## "chave" (C), "parcial" (P) ou "".
func _marca_de_chave(id: String) -> String:
	var dados: Dictionary = blocos[id].dados
	if dados.get("cp", false) == true:
		return "chave"
	if dados.get("parcial", false) == true:
		return "parcial"
	return ""


## Por que o atributo `id`, marcado como chave da entidade `item`, NÃO pode ser
## chave. Vazio quando não dá para provar (aí a chave é aceita). As provas, da
## mais forte para a mais fraca:
##   1. a notação: chave parcial só em entidade fraca e entidade fraca sem chave
##      própria; atributo derivado ou multivalorado não identifica;
##   2. o gabarito: "chavePrimaria" (ou "chaveParcial") true garante que serve,
##      false garante que não serve;
##   3. a lista de palavras que se repetem (dados/chaves.json, "naoIdentificam"):
##      "nome", "cor", "preço"... Ela não vale para chave composta (nome + data
##      de nascimento pode identificar) nem para chave parcial (o nome do
##      dependente identifica dentro do funcionário).
func _porque_nao_identifica(id: String, item: Dictionary, composta: bool) -> String:
	var marca := _marca_de_chave(id)
	var dados: Dictionary = blocos[id].dados
	var nome := _nome_txt(id)
	var entidade := _q(item.nome)
	if marca == "parcial" and not item.fraca:
		return "%s está marcado como chave parcial (P), mas só entidade fraca tem chave parcial; em %s, a chave é marcada com C." % [nome, entidade]
	if marca == "chave" and item.fraca:
		return ("%s está marcado como chave (C), mas %s é uma entidade fraca: ela não tem chave própria. "
				+ "A chave dela é parcial (tecla P) e só identifica junto com a entidade dona.") % [nome, entidade]
	if dados.get("derivado", false) == true:
		return "%s é derivado (calculado a partir de outros dados): não serve de chave." % nome
	if dados.get("multivalorado", false) == true:
		return "%s é multivalorado (guarda vários valores): não serve de chave." % nome
	var repete := "%s não serve de chave: mais de um %s pode ter o mesmo valor em %s." % [nome, entidade, nome]
	var do_gabarito := _atributo_do_gabarito(id, item)
	if not do_gabarito.is_empty():
		var garantia = do_gabarito.garante_chave
		if marca == "parcial" and do_gabarito.garante_parcial != null:
			garantia = do_gabarito.garante_parcial
		if garantia == true:
			return ""
		if garantia == false:
			return repete
	if marca == "chave" and not composta and _palavra_que_repete(blocos[id].nome):
		return repete
	return ""


## O atributo do gabarito que o bloco `id` é, se estiver no dono certo (`item`).
func _atributo_do_gabarito(id: String, item: Dictionary) -> Dictionary:
	var atributo: Dictionary = itens.get(usado.get(id, ""), {})
	if atributo.is_empty() or atributo.tipo != "atributos" or atributo.dono != item.chave:
		return {}
	return atributo


func _palavra_que_repete(texto: String) -> bool:
	var palavra := texto.strip_edges().to_lower()
	if palavra == "":
		return false
	for repetida in regras.get("naoIdentificam", []):
		if palavra == str(repetida).to_lower():
			return true
	for comeco in regras.get("naoIdentificamComeco", []):
		var prefixo := str(comeco).to_lower()
		if palavra == prefixo or palavra.begins_with(prefixo + " "):
			return true
	return false


## " (por exemplo, 'matrícula')", com a chave que o gabarito garante; sem ela, a
## dica das fichas de identificador do banco de palavras.
func _exemplo_de_chave(item: Dictionary) -> String:
	for atributo in item.atributos:
		if (item.fraca and atributo.garante_parcial == true) or atributo.garante_chave == true:
			return " (por exemplo, %s)" % _q(atributo.nome)
	if item.fraca:
		return ""
	return "; as fichas de identificador (ID) do banco de palavras servem para isso"


## Blocos que o jogador desenhou além do modelo.
func _pontuar_sobras() -> void:
	for id in ids:
		if usado.has(id):
			continue
		if blocos[id].tipo == "atributos":
			_sobra_de_atributo(id)
		else:
			_penalizar("Itens a mais", _peso("extra"), _motivo_da_sobra(id))


func _motivo_da_sobra(id: String) -> String:
	var bloco: Dictionary = blocos[id]
	var tipo: String = NOME_DO_TIPO[bloco.tipo]
	var feminino: bool = bloco.tipo in TIPOS_FEMININOS
	var ligado_a := _lista_txt(_vizinhos_do_tipo(id, ["entidades", "agregacoes"]).map(func(v): return blocos[v].nome))
	if bloco.tipo in ["especializacoes", "unioes", "agregacoes"] and (bloco.nome == "" or bloco.tipo != "agregacoes"):
		return "Há uma %s a mais no quadro%s." % [tipo, (" (ligada a %s)" % ligado_a) if ligado_a != "" else ""]
	if bloco.nome == "":
		return "Há %s %s sem nome sobrando no quadro." % ["uma" if feminino else "um", tipo]
	for item in itens.values():
		if item.tipo == bloco.tipo and par.has(item.chave) and _mesmo_nome(id, item):
			return "%s %s %s aparece repetid%s: apague a cópia." \
					% ["A" if feminino else "O", tipo, _q(bloco.nome), "a" if feminino else "o"]
	var onde := (" (ligado a %s)" % ligado_a) if bloco.tipo == "relacionamentos" and ligado_a != "" else ""
	return "%s %s %s%s não faz parte do modelo esperado." % ["A" if feminino else "O", tipo, _q(bloco.nome), onde]


func _sobra_de_atributo(id: String) -> void:
	if chaves_aceitas.has(id):
		return  # a chave que o jogador criou (o "id" do banco, por exemplo) não está sobrando
	var nome := _q(blocos[id].nome)
	var donos := _donos_no_quadro(id)
	if donos.is_empty():
		_penalizar("Notação", _peso("notacao"), "O atributo %s está solto: todo atributo fica ligado a uma entidade, a um relacionamento ou a outro atributo."
				% _nome_txt(id))
		return
	var dono: Dictionary = itens.get(usado.get(donos[0], ""), {})
	if dono.is_empty() or not dono.has("atributos"):
		return  # o dono é um bloco a mais e já foi penalizado
	if blocos[id].nome == "":
		_penalizar("Itens a mais", _peso("extra"), "Há um atributo sem nome %s." % _em(dono))
		return
	for atributo in dono.atributos:
		if par.has(atributo.chave) and _mesmo_nome(id, atributo):
			_penalizar("Itens a mais", _peso("extra"), "O atributo %s aparece repetido %s: apague a cópia." % [nome, _em(dono)])
			return
	if dono.get("completos", false):
		_penalizar("Itens a mais", _peso("extra"), "O atributo %s %s não faz parte do modelo esperado." % [nome, _em(dono)])
	else:
		avisos.append("O atributo %s %s não está no gabarito; não desconta." % [nome, _em(dono)])


## Ligações que a notação do MER não permite (as que ainda não entraram em
## nenhuma mensagem).
func _pontuar_notacao() -> void:
	for id in ids:
		for outro in vizinhos[id]:
			var ligacao := _chave_da_ligacao(id, outro)
			if id > outro or ligacao_explicada.has(ligacao):
				continue
			var problema := _problema_da_ligacao(id, outro)
			if problema != "":
				ligacao_explicada[ligacao] = true
				_penalizar("Notação", _peso("notacao"), problema)
	for id in ids:
		if blocos[id].tipo != "atributos":
			continue
		var donos := _vizinhos_do_tipo(id, DONOS_DE_ATRIBUTO)
		var novas := donos.filter(func(d): return not ligacao_explicada.has(_chave_da_ligacao(id, d)))
		if donos.size() >= 2 and not novas.is_empty():
			for dono in donos:
				ligacao_explicada[_chave_da_ligacao(id, dono)] = true
			_penalizar("Notação", _peso("notacao"), "O atributo %s está ligado a %s: cada atributo pertence a um bloco só."
					% [_nome_txt(id), _lista_txt(donos.map(func(d): return blocos[d].nome))])


func _problema_da_ligacao(a: String, b: String) -> String:
	var tipo_a: String = blocos[a].tipo
	var tipo_b: String = blocos[b].tipo
	if tipo_a == "entidades" and tipo_b == "entidades":
		return "As entidades %s e %s estão ligadas direto: entre duas entidades vai um relacionamento (losango)." % [_nome_txt(a), _nome_txt(b)]
	if tipo_a == "relacionamentos" and tipo_b == "relacionamentos":
		return "Os relacionamentos %s e %s estão ligados direto: relacionamento liga entidades (ou uma agregação)." % [_nome_txt(a), _nome_txt(b)]
	if tipo_a == "agregacoes" and tipo_b == "agregacoes":
		return "As agregações %s e %s estão ligadas direto." % [_nome_txt(a), _nome_txt(b)]
	for tipo in ["especializacoes", "unioes"]:
		if tipo in [tipo_a, tipo_b]:
			var outro := b if tipo_a == tipo else a
			if blocos[outro].tipo != "entidades":
				return "A %s só se liga a entidades, mas está ligada ao %s %s." % [NOME_DO_TIPO[tipo], NOME_DO_TIPO[blocos[outro].tipo], _nome_txt(outro)]
	return ""


## Procura um bloco de outro tipo com o nome do item que faltou ('cor' desenhado
## como entidade, por exemplo). Devolve a frase que explica, ou "".
func _confusao(item: Dictionary) -> String:
	for id in ids:
		if usado.has(id) or blocos[id].tipo == item.tipo or not _mesmo_nome(id, item):
			continue
		usado[id] = "explicado"
		for outro in vizinhos[id]:
			ligacao_explicada[_chave_da_ligacao(id, outro)] = true
		var tipo: String = blocos[id].tipo
		return " %s foi desenhado como %s (%s), mas é %s (%s)." % [_q(blocos[id].nome),
				NOME_DO_TIPO[tipo], FORMA_DO_TIPO[tipo], NOME_DO_TIPO[item.tipo], FORMA_DO_TIPO[item.tipo]]
	return ""


func _resultado() -> Dictionary:
	var total := 0.0
	var obtido := 0.0
	var penalidade := 0.0
	for placar in categorias.values():
		total += placar.total
		obtido += placar.obtido
		penalidade += placar.penalidade
	var base := total + penalidade
	return {
		"porcentagem": 100.0 * obtido / base if base > 0.0 else 0.0,
		"obtido": obtido,
		"total": total,
		"penalidade": penalidade,
		"categorias": categorias,
		"perdas": perdas,
		"avisos": avisos,
	}


# --- Texto das mensagens -----------------------------------------------------------

static func _q(texto) -> String:
	return "'%s'" % texto


func _nome_txt(id: String) -> String:
	return _q(blocos[id].nome) if blocos[id].nome != "" else "(sem nome)"


## 'a', 'b' e 'c'
static func _lista_txt(nomes: Array) -> String:
	var partes := PackedStringArray()
	for nome in nomes:
		partes.append(_q(nome))
	if partes.size() <= 1:
		return "".join(partes)
	return ", ".join(partes.slice(0, partes.size() - 1)) + " e " + partes[partes.size() - 1]


## Como o relacionamento do jogador aparece nas mensagens: "relacionamento 'faz'".
func _rotulo(id: String, item: Dictionary) -> String:
	var desenhado: String = blocos[id].nome
	if desenhado != "":
		return "relacionamento %s" % _q(desenhado)
	return "relacionamento sem nome (o %s)" % _q(item.nome)


## 'possui', ou 'possui' (entre 'livro' e 'gênero') quando o modelo tem outro 'possui'.
func _nome_do_relacionamento(item: Dictionary) -> String:
	var homonimos := relacionamentos.filter(func(r): return r.nome == item.nome)
	if homonimos.size() < 2:
		return _q(item.nome)
	return "%s (entre %s)" % [_q(item.nome), _lista_txt(item.participantes.map(func(p): return p.nome))]


func _do_dono(atributo: Dictionary) -> String:
	var dono: Dictionary = itens[atributo.dono]
	match dono.tipo:
		"relacionamentos":
			return "do relacionamento %s" % _nome_do_relacionamento(dono)
		"atributos":
			return "do atributo composto %s" % _q(dono.nome)
	return "de %s" % _q(dono.nome)


func _ao_dono(atributo: Dictionary) -> String:
	var dono: Dictionary = itens[atributo.dono]
	match dono.tipo:
		"relacionamentos":
			return "ao relacionamento %s" % _nome_do_relacionamento(dono)
		"atributos":
			return "ao atributo %s" % _q(dono.nome)
		"agregacoes":
			return "à agregação %s" % _q(dono.nome)
	return "à entidade %s" % _q(dono.nome)


func _em(dono: Dictionary) -> String:
	match dono.tipo:
		"relacionamentos":
			return "no relacionamento %s" % _nome_do_relacionamento(dono)
		"atributos":
			return "no atributo %s" % _q(dono.nome)
	return "em %s" % _q(dono.nome)


## Blocos a que o atributo está ligado como dono (o atributo pai, se for componente).
func _donos_no_quadro(id: String) -> Array:
	var donos := _vizinhos_do_tipo(id, DONOS_DE_ATRIBUTO)
	return donos if not donos.is_empty() else _vizinhos_do_tipo(id, ["atributos"])


## "1" ou "N" (muitos); vazio se o gabarito não diz. Aceita também (min,max) e min..max.
static func _classe(cardinalidade) -> String:
	var texto := str(cardinalidade).strip_edges().to_upper().replace(" ", "").trim_prefix("(").trim_suffix(")")
	for separador in [",", ".."]:
		if texto.contains(separador):
			var partes := texto.split(separador)
			texto = partes[partes.size() - 1]
	if texto == "1":
		return "1"
	if texto in ["N", "M", "*", "MUITOS"] or (texto.is_valid_int() and texto.to_int() > 1):
		return "N"
	return ""


## Mínimo da cardinalidade: "0", "1" ou vazio quando não diz (o "1" e o "N"
## sozinhos são só o máximo). Lê (min,max) e min..max.
static func _minimo(cardinalidade) -> String:
	var texto := str(cardinalidade).strip_edges().to_upper().replace(" ", "").trim_prefix("(").trim_suffix(")")
	for separador in [",", ".."]:
		if texto.contains(separador):
			var primeiro := texto.split(separador)[0]
			if primeiro == "0":
				return "0"
			if primeiro.is_valid_int() and primeiro.to_int() >= 1:
				return "1"
			return ""
	return ""


static func _mostrar(classe: String) -> String:
	return "N (muitos)" if classe == "N" else classe
