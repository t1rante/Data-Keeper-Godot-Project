extends Node2D
## Bloco do diagrama ER: entidade, relacionamento, atributo, especialização,
## união ou agregação (cenas em Cenas/). Quem trata o mouse e o teclado é o quadro
## (quadro.gd); o bloco guarda o próprio estado e se desenha. O nome vem
## do banco de palavras: o quadro chama definir_nome() quando o jogador solta
## uma palavra em cima do bloco.
##
## Notação desenhada por cima da forma:
##   selecionado ...................................... borda amarela por fora
##   palavra sendo arrastada por cima ................. borda rosa por fora
##   entidade fraca / relacionamento identificador ... contorno duplo
##   atributo multivalorado ........................... contorno duplo
##   atributo derivado ................................ contorno tracejado
##   atributo chave primária .......................... nome sublinhado
##   atributo chave parcial (da entidade fraca) ....... nome sublinhado tracejado
## Tudo em pixel: a forma é pixel art em tiles de 32x32 (ferramentas/gerar_pixel_art.py,
## contorno de 4 px) e as marcas são linhas sem antialiasing, com espessura inteira.
##   especialização ................................... letras t/p (total/parcial) e x/c
##                                                       (exclusiva/compartilhada); "?" = ainda não marcou
##   união (categoria) ................................ círculo com U
## Especialização e união não têm nome: não recebem palavra do banco.

## O nome mudou (o quadro grava o save).
signal alterado

enum Formato { RETANGULO, LOSANGO, ELIPSE, TRIANGULO }

const COR_SELECAO := Color(1.0, 0.84, 0.0)
const COR_ALVO := Color(1.0, 0.45, 0.84)  # rosa dos post-its
const COR_TRACO := Color(0.08, 0.08, 0.1)
const COR_SEM_NOME := Color(0, 0, 0, 0.35)
const SEM_NOME := "nome"
const FOLGA_DO_CLIQUE := 6.0  # a borda aceita cliques um pouco para fora do desenho
## Tamanhos da fonte pixel (a do tema), do maior para o menor: o nome usa o maior
## que couber na área do nome, quebrando em linhas se precisar (no MER livre o
## jogador digita nomes longos: palavra que não cabe também é quebrada).
const TAMANHOS_DA_FONTE := [24, 16]
## As quebras do AUTOWRAP_WORD_SMART do Label, para medir o texto como ele desenha.
const QUEBRAS_DO_ROTULO := TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND | TextServer.BREAK_ADAPTIVE
## Recuo do contorno duplo: fica por dentro do contorno de 4 px da pixel art, com um
## vão branco entre os dois (o losango, de lados inclinados, precisa de mais).
const RECUO_DA_BORDA_DUPLA := {Formato.RETANGULO: 10.0, Formato.LOSANGO: 13.0, Formato.ELIPSE: 10.0, Formato.TRIANGULO: 12.0}
const TRACO_PIXEL := preload("res://Script/quadro/traco_pixel.gdshader")
## Folga da faixa do Line2D em volta do traço (o shader recorta em pixels de 2 px).
const FOLGA_DA_FAIXA := 8.0

## Marcas que cada tipo de bloco aceita: nome curto (usado pelo quadro) -> propriedade.
const MARCAS_POR_TIPO := {
	"atributos": {"chave": "chave_primaria", "parcial": "chave_parcial", "derivado": "derivado", "multivalorado": "multivalorado"},
	"entidades": {"fraca": "entidade_fraca"},
	"relacionamentos": {"fraca": "relacionamento_identificador"},
	"especializacoes": {"completude": "completude", "disjuncao": "disjuncao"},
}
## Marcas que não são liga/desliga: cada tecla passa para a próxima letra.
const CICLOS_DAS_MARCAS := {"completude": ["t", "p"], "disjuncao": ["x", "c"]}
## Uma chave exclui a outra: o atributo é chave da entidade forte (C) ou chave
## parcial da fraca (P).
const MARCAS_QUE_SE_EXCLUEM := {"chave_primaria": "chave_parcial", "chave_parcial": "chave_primaria"}
## Letras antigas no nome do triângulo (save de antes das restrições) -> restrição.
const LETRAS_ANTIGAS := {"t": ["completude", "t"], "p": ["completude", "p"], "x": ["disjuncao", "x"],
		"c": ["disjuncao", "c"], "d": ["disjuncao", "x"], "o": ["disjuncao", "c"]}
const TIPOS_SEM_NOME := ["especializacoes", "unioes"]

@export var tipo_objeto := "entidades"
@export var formato := Formato.RETANGULO
## Tamanho da forma na tela; a textura de Forma é esticada para ele.
@export var tamanho := Vector2(150, 80)
## Caixa onde o nome aparece.
@export var tamanho_nome := Vector2(110, 28)
@export var centro_nome := Vector2.ZERO
## Desenha a forma de cabeça para baixo (a especialização é um triângulo invertido).
@export var virar_forma := false

var id_objeto := ""
var nome := ""
var chave_primaria := false
var chave_parcial := false
var derivado := false
var multivalorado := false
var entidade_fraca := false
var relacionamento_identificador := false
## Especialização: "t"/"p" e "x"/"c"; vazio = não marcou.
var completude := ""
var disjuncao := ""
var selecionado := false:
	set(valor):
		selecionado = valor
		_atualizar_visual()
## Uma palavra do banco está sendo arrastada por cima do bloco.
var alvo := false:
	set(valor):
		alvo = valor
		_atualizar_visual()

var _contorno: PackedVector2Array
var _area_de_clique: PackedVector2Array
var _rotulo: Label
var _destaque: Line2D
var _dupla: Line2D
var _cobertura: Line2D
var _tracejado: Line2D
var _sublinhado: Line2D
var _sublinhado_parcial: Line2D


func _ready():
	_ajustar_forma()
	_contorno = _poligono(0.0)
	_area_de_clique = _poligono(FOLGA_DO_CLIQUE)

	_cobertura = _nova_linha(_poligono(-2.0), Color.WHITE, 6.0)   # esconde o contorno da pixel art
	_tracejado = _nova_linha(_poligono(-2.0), COR_TRACO, 4.0)
	_tracejar(_tracejado)
	_dupla = _nova_linha(_poligono(-RECUO_DA_BORDA_DUPLA[formato]), COR_TRACO, 4.0)
	_destaque = _nova_linha(_poligono(6.0), COR_SELECAO, 4.0)
	_rotulo = _novo_rotulo()
	_sublinhado = _nova_linha(PackedVector2Array(), COR_TRACO, 2.0)
	_sublinhado.closed = false
	_sublinhado_parcial = _nova_linha(PackedVector2Array(), COR_TRACO, 2.0)
	_sublinhado_parcial.closed = false
	_tracejar(_sublinhado_parcial, 6)
	_atualizar_rotulo()
	_atualizar_visual()


# --- Perguntas do quadro --------------------------------------------------------

## O ponto (em coordenadas globais) cai sobre o bloco, borda incluída?
func contem(ponto: Vector2) -> bool:
	return Geometry2D.is_point_in_polygon(to_local(ponto), _area_de_clique)


## Onde a reta do centro do bloco até `alvo` cruza a borda (para as linhas
## começarem na borda, e não no meio do bloco).
func ponto_da_borda(alvo: Vector2) -> Vector2:
	var destino := to_local(alvo)
	var melhor := Vector2.ZERO
	var menor := INF
	for i in _contorno.size():
		var cruzamento = Geometry2D.segment_intersects_segment(
				Vector2.ZERO, destino, _contorno[i], _contorno[(i + 1) % _contorno.size()])
		if cruzamento != null and cruzamento.length() < menor:
			melhor = cruzamento
			menor = cruzamento.length()
	return to_global(melhor)


## Dados gravados no save (mesmo formato que o verificador lê).
func dados() -> Dictionary:
	var d := {"nome": nome, "posicao": {"x": global_position.x, "y": global_position.y}}
	match tipo_objeto:
		"entidades":
			d["cp"] = chave_primaria
			d["fraca"] = entidade_fraca
		"atributos":
			d["cp"] = chave_primaria
			d["parcial"] = chave_parcial
			d["derivado"] = derivado
			d["multivalorado"] = multivalorado
		"relacionamentos":
			d["identificador"] = relacionamento_identificador
		"especializacoes":
			d["completude"] = completude
			d["disjuncao"] = disjuncao
		"agregacoes":
			d["nome"] = nome if nome != "" else "Agregação"
			d["relacionamento_envolvido"] = ""
	return d


# --- Marcas (teclas C, P, D, M, F, T e X no quadro) --------------------------------

## Liga/desliga uma marca ("chave", "parcial", "derivado", "multivalorado" ou
## "fraca") ou passa para a próxima letra ("completude": t/p, "disjuncao": x/c).
## Devolve false se este tipo de bloco não tem essa marca.
func alternar_marca(marca: String) -> bool:
	var propriedade = MARCAS_POR_TIPO.get(tipo_objeto, {}).get(marca)
	if propriedade == null:
		return false
	if CICLOS_DAS_MARCAS.has(marca):
		var letras: Array = CICLOS_DAS_MARCAS[marca]
		set(propriedade, letras[(letras.find(get(propriedade)) + 1) % letras.size()])
		_atualizar_rotulo()
	else:
		set(propriedade, not get(propriedade))
		if get(propriedade) and MARCAS_QUE_SE_EXCLUEM.has(propriedade):
			set(MARCAS_QUE_SE_EXCLUEM[propriedade], false)
	_atualizar_visual()
	return true


## Especialização e união não recebem palavra do banco.
func aceita_nome() -> bool:
	return tipo_objeto not in TIPOS_SEM_NOME


# --- Nome (vem do banco de palavras) ----------------------------------------------

## Volta ao estado de um save (bloco.dados()), sem avisar o quadro.
func restaurar(dados: Dictionary):
	nome = str(dados.get("nome", ""))
	if tipo_objeto == "agregacoes" and nome == "Agregação":
		nome = ""  # nome que dados() põe quando o jogador não deu nenhum
	match tipo_objeto:
		"entidades":
			entidade_fraca = dados.get("fraca", false) == true
		"atributos":
			chave_primaria = dados.get("cp", false) == true
			chave_parcial = dados.get("parcial", false) == true and not chave_primaria
			derivado = dados.get("derivado", false) == true
			multivalorado = dados.get("multivalorado", false) == true
		"relacionamentos":
			relacionamento_identificador = dados.get("identificador", false) == true
		"especializacoes":
			completude = str(dados.get("completude", ""))
			disjuncao = str(dados.get("disjuncao", ""))
			# Save antigo: as letras ficavam no nome do triângulo ("d", "t,x").
			for letra in nome.to_lower().replace(",", " ").split(" ", false):
				if LETRAS_ANTIGAS.has(letra):
					set(LETRAS_ANTIGAS[letra][0], LETRAS_ANTIGAS[letra][1])
			nome = ""
		"unioes":
			nome = ""
	if is_node_ready():
		_atualizar_rotulo()
		_atualizar_visual()


func definir_nome(texto: String):
	if texto == nome or not aceita_nome():
		return
	nome = texto
	_atualizar_rotulo()
	alterado.emit()


# --- Desenho -------------------------------------------------------------------

func _atualizar_visual():
	if _destaque == null:
		return  # ainda não entrou na árvore
	_destaque.visible = selecionado or alvo
	_destaque.default_color = COR_ALVO if alvo else COR_SELECAO
	_dupla.visible = entidade_fraca or relacionamento_identificador or multivalorado
	_cobertura.visible = derivado
	_tracejado.visible = derivado
	_sublinhado.visible = chave_primaria
	_sublinhado_parcial.visible = chave_parcial


## Põe o nome na caixa: nome longo diminui a letra e, se ainda não couber,
## quebra em duas linhas. O sublinhado da chave acompanha o texto.
func _atualizar_rotulo():
	var vazio := nome == ""
	var texto := SEM_NOME if vazio else nome
	match tipo_objeto:
		"especializacoes":
			vazio = completude == "" and disjuncao == ""
			texto = "%s,%s" % [completude if completude != "" else "?", disjuncao if disjuncao != "" else "?"]
		"unioes":
			vazio = false
			texto = "U"
	# O maior tamanho da fonte pixel em que o nome, quebrado na largura da área do
	# nome, cabe na altura dela (sem caber em nenhum, o menor, passando da área).
	var fonte := _rotulo.get_theme_font("font")
	var tamanho_da_fonte: int = TAMANHOS_DA_FONTE[-1]
	var medida := Vector2.ZERO
	for tamanho in TAMANHOS_DA_FONTE:
		tamanho_da_fonte = tamanho
		medida = fonte.get_multiline_string_size(texto, HORIZONTAL_ALIGNMENT_CENTER, tamanho_nome.x, tamanho, -1, QUEBRAS_DO_ROTULO)
		if medida.y <= tamanho_nome.y + 2 and medida.x <= tamanho_nome.x:
			break

	_rotulo.text = texto
	_rotulo.add_theme_font_size_override("font_size", tamanho_da_fonte)
	_rotulo.add_theme_color_override("font_color", COR_SEM_NOME if vazio else COR_TRACO)
	var altura_do_texto := medida.y
	_rotulo.size = Vector2(tamanho_nome.x, maxf(tamanho_nome.y, altura_do_texto))
	_rotulo.position = centro_nome - _rotulo.size / 2

	var largura := minf(medida.x, tamanho_nome.x)
	var y := centro_nome.y + altura_do_texto / 2 + 1.0
	_sublinhado.points = PackedVector2Array([Vector2(roundf(centro_nome.x - largura / 2), roundf(y)), Vector2(roundf(centro_nome.x + largura / 2), roundf(y))])
	_sublinhado_parcial.points = _sublinhado.points


## Estica a parte desenhada da textura (region_rect) para ocupar `tamanho`.
func _ajustar_forma():
	var forma: Sprite2D = $Forma
	var desenho: Vector2 = forma.region_rect.size if forma.region_enabled else forma.texture.get_size()
	forma.centered = true
	forma.position = Vector2.ZERO
	forma.scale = tamanho / desenho
	forma.flip_v = virar_forma


## Contorno da forma, afastado `margem` pixels para fora (ou para dentro, se negativo).
func _poligono(margem: float) -> PackedVector2Array:
	var m := tamanho / 2
	var base := PackedVector2Array()
	match formato:
		Formato.RETANGULO:
			base = PackedVector2Array([Vector2(-m.x, -m.y), Vector2(m.x, -m.y), Vector2(m.x, m.y), Vector2(-m.x, m.y)])
		Formato.LOSANGO:
			base = PackedVector2Array([Vector2(0, -m.y), Vector2(m.x, 0), Vector2(0, m.y), Vector2(-m.x, 0)])
		Formato.TRIANGULO:
			var y := -1.0 if virar_forma else 1.0
			base = PackedVector2Array([Vector2(0, -m.y * y), Vector2(m.x, m.y * y), Vector2(-m.x, m.y * y)])
		Formato.ELIPSE:
			for i in 48:
				var angulo := TAU * i / 48
				base.append(Vector2(cos(angulo) * m.x, sin(angulo) * m.y))
	if margem == 0.0:
		return base
	var juncao := Geometry2D.JOIN_ROUND if formato == Formato.ELIPSE else Geometry2D.JOIN_MITER
	var resultado := Geometry2D.offset_polygon(base, margem, juncao)
	return resultado[0] if not resultado.is_empty() else base


## Linha de marca, recortada em pixels de arte pelo shader do traço: `largura` é a
## espessura que aparece; a faixa do Line2D é um pouco maior.
func _nova_linha(pontos: PackedVector2Array, cor: Color, largura: float) -> Line2D:
	var linha := Line2D.new()
	linha.points = pontos
	linha.closed = true
	linha.width = largura + FOLGA_DA_FAIXA
	linha.texture_mode = Line2D.LINE_TEXTURE_STRETCH
	linha.material = ShaderMaterial.new()
	linha.material.shader = TRACO_PIXEL
	linha.material.set_shader_parameter("espessura", largura)
	linha.material.set_shader_parameter("faixa", linha.width)
	linha.default_color = cor
	linha.joint_mode = Line2D.LINE_JOINT_SHARP
	linha.antialiased = false  # pixel: borda dura
	linha.visible = false
	add_child(linha)
	return linha


## Tracejado de `traco` px aceso e `traco` px apagado. No modo "tile", o Line2D
## repete a textura a cada (largura da faixa x proporção da textura): com a altura
## igual à largura da faixa, o período fica 2 x traco px.
func _tracejar(linha: Line2D, traco := 8):
	var altura := maxi(int(linha.width), 2)
	var img := Image.create(traco * 2, altura, false, Image.FORMAT_RGBA8)
	img.fill(Color.TRANSPARENT)
	img.fill_rect(Rect2i(0, 0, traco, altura), Color.WHITE)
	linha.texture = ImageTexture.create_from_image(img)
	linha.texture_mode = Line2D.LINE_TEXTURE_TILE
	linha.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED


func _novo_rotulo() -> Label:
	var rotulo := Label.new()
	rotulo.name = "Nome"
	rotulo.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	rotulo.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	rotulo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Sempre com quebra: sem ela, a largura mínima do Label é a do texto numa linha
	# e o nome comprido passava da forma em vez de quebrar.
	rotulo.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(rotulo)
	return rotulo
