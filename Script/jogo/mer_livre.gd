extends RefCounted
## MER livre: o jogador monta qualquer diagrama no quadro, digitando os nomes (sem
## banco de palavras, sem cliente e sem correção). Este script guarda os MERs, lê
## e escreve o formato de arquivo deles e diz ao quadro que ele está no modo livre.
##
## Formato (o mesmo para o save e para o arquivo exportado ou compartilhado):
##   {
##     "formato": "data-keeper-mer",
##     "versao": 1,
##     "nome": "Biblioteca",
##     "salvo_em": "2026-11-17 18:00:00",
##     "diagrama": {
##       "entidades":       {"E1": {"nome": "livro", "posicao": {"x": 416, "y": 288}, "cp": false, "fraca": false}},
##       "atributos":       {"A1": {"nome": "ISBN", "posicao": {...}, "cp": true, "parcial": false,
##                                  "derivado": false, "multivalorado": false}},
##       "relacionamentos": {"R1": {"nome": "empresta", "posicao": {...}, "identificador": false}},
##       "especializacoes": {"S1": {"nome": "", "posicao": {...}, "completude": "t", "disjuncao": "x"}},
##       "unioes":          {"U1": {"nome": "", "posicao": {...}}},
##       "agregacoes":      {"G1": {"nome": "empréstimo", "posicao": {...}}},
##       "conexoes": [{"de": "R1", "para": "E1", "cardinalidade": "(1,N)", "papel": ""}]
##     }
##   }
## O "diagrama" é o estado do quadro (quadro.gd, estado_do_diagrama()): cada bloco
## com o nome, a posição no quadro e as marcas (cp = chave, parcial = chave parcial,
## fraca, identificador, derivado, multivalorado; completude t/p e disjuncao x/c no
## triângulo); cada ligação com a cardinalidade (mínimo, máximo) e o papel. Guia:
## MER_LIVRE.md, na raiz do projeto.

const FORMATO := "data-keeper-mer"
const VERSAO := 1
const PASTA := "user://mer_livre/"
const TIPOS := ["entidades", "atributos", "relacionamentos", "especializacoes", "unioes", "agregacoes"]
const CARDINALIDADES := ["", "(1,1)", "(0,1)", "(1,N)", "(0,N)"]
const MAXIMO_DE_BLOCOS := 400
const MAXIMO_DO_NOME := 40  # o que cabe no menor bloco (atributo) em 3 linhas da fonte 16
const CENA_DA_LISTA := "res://Cenas/telas/mer_livre.tscn"

## O quadro está no modo livre (quadro.gd lê isto ao abrir).
static var ativo := false
## O MER aberto: o nome e o arquivo dele em PASTA ("" = ainda não salvo).
static var nome_atual := ""
static var arquivo_atual := ""
## O diagrama que o quadro deve montar ao abrir.
static var diagrama_atual := {}


# --- Abrir e salvar ------------------------------------------------------------------

## Começa um MER novo com esse nome e já o grava (vazio) na lista.
static func novo(nome: String) -> void:
	nome_atual = limpar_nome(nome)
	arquivo_atual = ""
	diagrama_atual = {}
	ativo = true
	salvar_atual({})


## Abre um MER da lista (o nome do arquivo em PASTA).
static func abrir(arquivo: String) -> String:
	var lido := ler_arquivo(PASTA + arquivo)
	if lido.has("erro"):
		return lido.erro
	nome_atual = lido.nome
	arquivo_atual = arquivo
	diagrama_atual = lido.diagrama
	ativo = true
	return ""


## Grava o MER aberto com este diagrama. Devolve "" ou o erro.
static func salvar_atual(diagrama: Dictionary) -> String:
	DirAccess.make_dir_recursive_absolute(PASTA)
	if arquivo_atual == "":
		arquivo_atual = _arquivo_livre(nome_atual)
	diagrama_atual = diagrama
	return escrever_arquivo(PASTA + arquivo_atual, nome_atual, diagrama)


## Os MERs salvos, do mais recente para o mais antigo: {arquivo, nome, salvo_em, blocos}.
static func listar() -> Array:
	var lista := []
	if not DirAccess.dir_exists_absolute(PASTA):
		return lista
	for arquivo in DirAccess.get_files_at(PASTA):
		if not arquivo.ends_with(".json"):
			continue
		var lido := ler_arquivo(PASTA + arquivo)
		if lido.has("erro"):
			continue
		var blocos := 0
		for tipo in TIPOS:
			blocos += lido.diagrama.get(tipo, {}).size()
		lista.append({"arquivo": arquivo, "nome": lido.nome, "salvo_em": lido.salvo_em, "blocos": blocos})
	lista.sort_custom(func(a, b): return a.salvo_em > b.salvo_em)
	return lista


static func apagar(arquivo: String) -> void:
	if arquivo.get_file() == arquivo and FileAccess.file_exists(PASTA + arquivo):
		DirAccess.remove_absolute(PASTA + arquivo)


## Traz para a lista um MER de fora (um .json no formato acima, de outro jogador).
## Devolve {"arquivo"} ou {"erro"}.
static func importar(caminho: String) -> Dictionary:
	var lido := ler_arquivo(caminho)
	if lido.has("erro"):
		return lido
	DirAccess.make_dir_recursive_absolute(PASTA)
	var arquivo := _arquivo_livre(lido.nome)
	var erro := escrever_arquivo(PASTA + arquivo, lido.nome, lido.diagrama)
	return {"erro": erro} if erro != "" else {"arquivo": arquivo}


# --- O formato -------------------------------------------------------------------------

static func documento(nome: String, diagrama: Dictionary) -> Dictionary:
	return {
		"formato": FORMATO,
		"versao": VERSAO,
		"nome": nome,
		"salvo_em": Time.get_datetime_string_from_system(false, true),
		"diagrama": diagrama_limpo(diagrama),
	}


## Grava o MER num arquivo (o save da lista ou um .json exportado). Devolve "" ou o erro.
static func escrever_arquivo(caminho: String, nome: String, diagrama: Dictionary) -> String:
	var arquivo := FileAccess.open(caminho, FileAccess.WRITE)
	if arquivo == null:
		return "Não foi possível gravar em %s (%s)." % [caminho, error_string(FileAccess.get_open_error())]
	arquivo.store_string(JSON.stringify(documento(nome, diagrama), "\t"))
	return ""


## Lê um arquivo no formato. Devolve {"nome", "salvo_em", "diagrama"} ou {"erro"}.
static func ler_arquivo(caminho: String) -> Dictionary:
	if not FileAccess.file_exists(caminho):
		return {"erro": "Arquivo não encontrado: %s" % caminho}
	return ler_texto(FileAccess.get_file_as_string(caminho))


static func ler_texto(texto: String) -> Dictionary:
	var json := JSON.new()
	if json.parse(texto) != OK or not json.data is Dictionary:
		return {"erro": "O arquivo não é um JSON válido."}
	var dados: Dictionary = json.data
	if dados.get("formato") != FORMATO:
		return {"erro": "O arquivo não é um MER do Data-Keeper (falta \"formato\": \"%s\")." % FORMATO}
	if not (dados.get("versao") is float or dados.get("versao") is int) or int(dados.versao) > VERSAO:
		return {"erro": "Este MER é de uma versão mais nova do jogo."}
	if not dados.get("diagrama") is Dictionary:
		return {"erro": "O arquivo não tem o \"diagrama\"."}
	var erro := validar(dados.diagrama)
	if erro != "":
		return {"erro": erro}
	return {
		"nome": limpar_nome(str(dados.get("nome", ""))),
		"salvo_em": str(dados.get("salvo_em", "")),
		"diagrama": diagrama_limpo(dados.diagrama),
	}


## "" se o diagrama está no formato; senão, o primeiro problema.
static func validar(diagrama: Dictionary) -> String:
	var ids := {}
	for tipo in diagrama:
		if tipo != "conexoes" and not tipo in TIPOS:
			return "Tipo de bloco desconhecido: \"%s\"." % tipo
	for tipo in TIPOS:
		var blocos = diagrama.get(tipo, {})
		if not blocos is Dictionary:
			return "\"%s\" precisa ser um objeto {id: bloco}." % tipo
		for id in blocos:
			var bloco = blocos[id]
			if not bloco is Dictionary:
				return "O bloco %s não é um objeto." % id
			var posicao = bloco.get("posicao")
			if not posicao is Dictionary or not _numero(posicao.get("x")) or not _numero(posicao.get("y")):
				return "O bloco %s não tem a posição (posicao: {x, y})." % id
			if ids.has(str(id)):
				return "O id %s aparece duas vezes." % id
			ids[str(id)] = true
	if ids.size() > MAXIMO_DE_BLOCOS:
		return "O MER tem mais de %d blocos." % MAXIMO_DE_BLOCOS
	var conexoes = diagrama.get("conexoes", [])
	if not conexoes is Array:
		return "\"conexoes\" precisa ser uma lista."
	for conexao in conexoes:
		if not conexao is Dictionary:
			return "Uma ligação não é um objeto."
		for ponta in ["de", "para"]:
			if not ids.has(str(conexao.get(ponta, ""))):
				return "Uma ligação aponta para um bloco que não existe: %s." % conexao.get(ponta, "?")
		if not str(conexao.get("cardinalidade", "")) in CARDINALIDADES:
			return "Cardinalidade inválida: %s (use (1,1), (0,1), (1,N) ou (0,N))." % conexao.get("cardinalidade")
	return ""


## Só os campos do formato, com os tipos certos (o que vem de fora não leva lixo).
static func diagrama_limpo(diagrama: Dictionary) -> Dictionary:
	var limpo := {"conexoes": []}
	for tipo in TIPOS:
		limpo[tipo] = {}
		var blocos = diagrama.get(tipo, {})
		for id in (blocos if blocos is Dictionary else {}):
			var bloco: Dictionary = blocos[id]
			var novo := {"nome": limpar_nome(str(bloco.get("nome", ""))),
					"posicao": {"x": float(bloco.posicao.x), "y": float(bloco.posicao.y)}}
			match tipo:
				"entidades":
					novo["cp"] = bloco.get("cp", false) == true
					novo["fraca"] = bloco.get("fraca", false) == true
				"atributos":
					for marca in ["cp", "parcial", "derivado", "multivalorado"]:
						novo[marca] = bloco.get(marca, false) == true
				"relacionamentos":
					novo["identificador"] = bloco.get("identificador", false) == true
				"especializacoes":
					novo["completude"] = str(bloco.get("completude", "")) if str(bloco.get("completude", "")) in ["t", "p"] else ""
					novo["disjuncao"] = str(bloco.get("disjuncao", "")) if str(bloco.get("disjuncao", "")) in ["x", "c"] else ""
			limpo[tipo][str(id)] = novo
	var conexoes = diagrama.get("conexoes", [])
	for conexao in (conexoes if conexoes is Array else []):
		var nova := {"de": str(conexao.get("de", "")), "para": str(conexao.get("para", "")),
				"cardinalidade": str(conexao.get("cardinalidade", ""))}
		if str(conexao.get("papel", "")) != "":
			nova["papel"] = limpar_nome(str(conexao.papel))
		limpo.conexoes.append(nova)
	return limpo


static func limpar_nome(texto: String) -> String:
	return texto.strip_edges().replace("\n", " ").left(MAXIMO_DO_NOME)


## Nome de arquivo para um MER: o nome sem acento nem espaço, sem repetir os que já existem.
static func nome_de_arquivo(nome: String) -> String:
	var base := ""
	var sem_acento := {"á": "a", "à": "a", "â": "a", "ã": "a", "é": "e", "ê": "e", "í": "i", "ó": "o", "ô": "o",
			"õ": "o", "ú": "u", "ç": "c"}
	for letra in nome.to_lower():
		letra = sem_acento.get(letra, letra)
		if (letra >= "a" and letra <= "z") or (letra >= "0" and letra <= "9"):
			base += letra
		elif not base.ends_with("-"):
			base += "-"
	base = base.trim_prefix("-").trim_suffix("-").left(40)
	return base if base != "" else "mer"


static func _arquivo_livre(nome: String) -> String:
	var base := nome_de_arquivo(nome)
	var arquivo := base + ".json"
	var n := 2
	while FileAccess.file_exists(PASTA + arquivo):
		arquivo = "%s-%d.json" % [base, n]
		n += 1
	return arquivo


static func _numero(valor) -> bool:
	return valor is float or valor is int
