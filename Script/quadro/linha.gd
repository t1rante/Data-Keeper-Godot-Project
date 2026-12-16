extends Line2D
## Ligação entre dois blocos. Na ligação de uma entidade com um relacionamento
## (ou uma agregação), a cardinalidade (min,max) fica escrita perto da ponta da
## entidade, e o papel dela (vindo do banco de palavras), no meio da linha.
## O quadro (quadro.gd) cuida dos cliques; a linha só se desenha.
## Ligações com atributo, especialização ou união não têm cardinalidade na
## notação ER, então nelas o número não aparece nem muda.
##
## A cardinalidade fica numa caixa pixel (fonte Press Start 2P) que também é
## clicável: o clique esquerdo ou direito nela troca o número, e ela acende com o
## mouse em cima. O duplo clique nela abre o menu radial com as quatro
## (menu_de_cardinalidade.gd, aberto pelo quadro). As distâncias do clique são em pixels da tela, então continuam
## fáceis de acertar com qualquer zoom.
##
## No autorrelacionamento a mesma entidade se liga duas vezes ao losango: as
## linhas entre os mesmos dois blocos viram curvas, uma para cada lado, para as
## duas aparecerem (e cada uma ter o seu papel).

const COR_NORMAL := Color.WHITE
const COR_SELECIONADA := Color(1.0, 0.84, 0.0)
const COR_ALVO := Color(1.0, 0.45, 0.84)  # rosa dos post-its: vai receber a palavra
## Até quantos pixels da tela longe do traço o clique ainda pega a linha.
const DISTANCIA_DO_CLIQUE := 20.0
## Folga, em pixels da tela, em volta da caixa da cardinalidade.
const FOLGA_DA_CAIXA := 12.0
const FONTE_DA_CARDINALIDADE := preload("res://assets/fontes/PressStart2P-Regular.ttf")
const TRACO_PIXEL := preload("res://Script/quadro/traco_pixel.gdshader")
const Molduras = preload("res://Script/jogo/molduras.gd")
## Traço em pixel art: miolo de 2 pixels de arte (4 px) com contorno escuro de 1
## pixel de arte (2 px) de cada lado, recortado em pixels de 2 px pelo shader.
const ESPESSURA := 4.0
const CONTORNO := 2.0
const FAIXA := 16.0
const COR_DA_CAIXA := Color(0.0666667, 0.027451, 0.188235)
const COR_DA_BORDA_DA_CAIXA := Color(0.56, 0.69, 1.0)
const COR_DA_CAIXA_EM_FOCO := Color(1.0, 0.84, 0.0)
## Clique direito troca na ordem: primeiro as de máximo 1, depois as de máximo N.
## O primeiro número é o mínimo (0 = pode não ter nenhum; 1 = tem pelo menos um).
const CARDINALIDADES := ["(1,1)", "(0,1)", "(1,N)", "(0,N)"]
## Saves de antes do (min,max) guardavam só o máximo.
const CARDINALIDADES_ANTIGAS := {"1": "(1,1)", "N": "(1,N)", "M": "(1,N)"}
const TIPOS_SEM_CARDINALIDADE := ["atributos", "especializacoes", "unioes"]
## Blocos que, ligados a uma entidade, dão papel à linha.
const TIPOS_COM_PAPEL := ["relacionamentos"]
## Quanto o meio de cada curva se afasta da reta, quando há mais de uma linha
## entre os mesmos dois blocos.
const AFASTAMENTO_DAS_PARALELAS := 46.0
const PONTOS_DA_CURVA := 18

var target1: Node2D = null
var target2: Node2D = null
var cardinalidade: String = CARDINALIDADES[0]
var papel := ""
var selecionada := false:
	set(valor):
		selecionada = valor
		_atualizar_cor()
## Uma palavra do banco está sendo arrastada por cima (vai virar o papel).
var alvo := false:
	set(valor):
		alvo = valor
		_atualizar_cor()
## O mouse está em cima da linha ou da caixa (quadro.gd): a caixa acende.
var em_foco := false:
	set(valor):
		em_foco = valor
		_atualizar_caixa()

var _rotulo: Label
var _rotulo_do_papel: Label
var _caixa: StyleBoxFlat


func _ready():
	# O traço é recortado em pixels de arte de 2 px pelo shader (traco_pixel.gdshader).
	width = FAIXA
	antialiased = false
	joint_mode = Line2D.LINE_JOINT_SHARP
	texture_mode = Line2D.LINE_TEXTURE_STRETCH  # o shader precisa do UV de um lado ao outro
	material = ShaderMaterial.new()
	material.shader = TRACO_PIXEL
	material.set_shader_parameter("espessura", ESPESSURA)
	material.set_shader_parameter("faixa", FAIXA)
	material.set_shader_parameter("contorno", CONTORNO)
	_atualizar_cor()

	_rotulo = _novo_rotulo("LabelCardinalidade", 16, Color.WHITE)
	_rotulo.add_theme_font_override("font", FONTE_DA_CARDINALIDADE)
	_rotulo.remove_theme_constant_override("outline_size")
	_rotulo.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_rotulo.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_rotulo.custom_minimum_size = Vector2(96, 32)  # 3 x 1 tiles
	_caixa = StyleBoxFlat.new()
	_caixa.bg_color = COR_DA_CAIXA
	_caixa.set_border_width_all(4)  # 2 pixels de arte, como o contorno dos blocos
	_caixa.set_corner_radius_all(2)
	_caixa.corner_detail = 1
	_caixa.anti_aliasing = false
	_caixa.set_content_margin_all(8)
	_atualizar_caixa()
	_rotulo_do_papel = _novo_rotulo("LabelPapel", 20, Color(1.0, 0.95, 0.6))


func definir_alvos(a: Node2D, b: Node2D):
	target1 = a
	target2 = b
	_atualizar()


func _process(_delta):
	if is_instance_valid(target1) and is_instance_valid(target2):
		_atualizar()
	else:
		queue_free()  # um dos blocos foi apagado


## Liga exatamente estes dois blocos (em qualquer ordem)?
func liga(a: Node2D, b: Node2D) -> bool:
	return (target1 == a and target2 == b) or (target1 == b and target2 == a)


## O ponto (global) está em cima da linha (ou da curva), ou da caixa da cardinalidade?
func perto(ponto: Vector2) -> bool:
	if no_rotulo(ponto):
		return true
	var local := to_local(ponto)
	var distancia := DISTANCIA_DO_CLIQUE / _escala_na_tela()
	for i in points.size() - 1:
		if local.distance_to(Geometry2D.get_closest_point_to_segment(local, points[i], points[i + 1])) < distancia:
			return true
	return false


## O ponto (global) está na caixa da cardinalidade, com a folga em volta?
func no_rotulo(ponto: Vector2) -> bool:
	if _rotulo == null or not _rotulo.visible:
		return false
	return Rect2(_rotulo.position, _rotulo.size).grow(FOLGA_DA_CAIXA / _escala_na_tela()).has_point(to_local(ponto))


## Quantos pixels da tela vale um pixel do quadro agora (o zoom da câmera).
func _escala_na_tela() -> float:
	return maxf(get_global_transform_with_canvas().get_scale().x, 0.01)


## A caixa da cardinalidade em px da tela, com o zoom e a vista de agora (o menu
## radial, menu_de_cardinalidade.gd, abre em volta dela).
func caixa_na_tela() -> Rect2:
	var xform := _rotulo.get_global_transform_with_canvas()
	return Rect2(xform.origin, _rotulo.size * xform.get_scale())


## A caixa dá um pulinho (a cardinalidade escolhida no menu radial chegou nela).
func pulsar_caixa() -> void:
	_rotulo.pivot_offset = _rotulo.size / 2
	_rotulo.scale = Vector2(1.3, 1.3)
	create_tween().tween_property(_rotulo, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func tem_cardinalidade() -> bool:
	return target1.tipo_objeto not in TIPOS_SEM_CARDINALIDADE \
			and target2.tipo_objeto not in TIPOS_SEM_CARDINALIDADE


## Ligação de uma entidade com um relacionamento: aceita papel.
func aceita_papel() -> bool:
	var tipos := [target1.tipo_objeto, target2.tipo_objeto]
	return "entidades" in tipos and tipos.any(func(t): return t in TIPOS_COM_PAPEL)


## Põe o papel (palavra do banco). Devolve false se esta linha não tem papel.
func definir_papel(texto: String) -> bool:
	if not aceita_papel():
		return false
	papel = texto
	_atualizar()
	return true


## Lê a cardinalidade de um save, inclusive dos antigos ("1", "N", "M").
func definir_cardinalidade(texto: String) -> void:
	texto = CARDINALIDADES_ANTIGAS.get(texto, texto)
	cardinalidade = texto if texto in CARDINALIDADES else CARDINALIDADES[0]
	_atualizar()


## Troca (1,1) -> (0,1) -> (1,N) -> (0,N) -> (1,1); `passo` -1 volta. Devolve
## false se a ligação não tem cardinalidade.
func alternar_cardinalidade(passo := 1) -> bool:
	if not tem_cardinalidade():
		return false
	cardinalidade = CARDINALIDADES[posmod(CARDINALIDADES.find(cardinalidade) + passo, CARDINALIDADES.size())]
	_atualizar()
	return true


func dados() -> Dictionary:
	var d := {"de": target1.id_objeto, "para": target2.id_objeto, "cardinalidade": cardinalidade}
	if papel != "":
		d["papel"] = papel
	return d


func _atualizar_cor() -> void:
	default_color = COR_ALVO if alvo else (COR_SELECIONADA if selecionada else COR_NORMAL)
	_atualizar_caixa()


func _atualizar_caixa() -> void:
	if _caixa == null:
		return
	var acesa := em_foco or selecionada
	_caixa.border_color = COR_DA_CAIXA_EM_FOCO if acesa else COR_DA_BORDA_DA_CAIXA
	_caixa.bg_color = COR_DA_CAIXA.lightened(0.15) if em_foco else COR_DA_CAIXA
	# A caixa é uma moldura pixel (molduras.gd) com as cores de _caixa.
	Molduras.aplicar(_rotulo, "normal", _caixa)


## Quanto o meio desta linha se afasta da reta entre os blocos: 0 se ela é a
## única entre os dois; com duas, uma vai para cada lado.
func _afastamento() -> float:
	if get_parent() == null:
		return 0.0
	var irmas := get_parent().get_children().filter(func(l): return not l.is_queued_for_deletion() and l.has_method("liga") and l.liga(target1, target2))
	if irmas.size() < 2:
		return 0.0
	return (irmas.find(self) - (irmas.size() - 1) / 2.0) * 2.0 * AFASTAMENTO_DAS_PARALELAS


## Liga as bordas dos dois blocos (reta, ou curva quando há outra linha entre
## os mesmos dois) e põe a cardinalidade perto da ponta que toca a entidade (ou
## da segunda ponta, se nenhuma ou as duas forem entidades) e o papel no meio.
func _atualizar():
	if not (is_instance_valid(target1) and is_instance_valid(target2)):
		return
	var centro1 := target1.global_position
	var centro2 := target2.global_position
	var desvio := _afastamento()
	var lado_da_curva := Vector2.ZERO
	if is_zero_approx(desvio):
		points = PackedVector2Array([to_local(target1.ponto_da_borda(centro2)), to_local(target2.ponto_da_borda(centro1))])
	else:
		# O lado da curva vem da ordem fixa dos dois blocos (e não de qual é o
		# target1), para as duas linhas nunca caírem do mesmo lado.
		var primeiro := target1 if target1.get_instance_id() < target2.get_instance_id() else target2
		var segundo := target2 if primeiro == target1 else target1
		var direcao := (segundo.global_position - primeiro.global_position).normalized()
		var normal := Vector2(-direcao.y, direcao.x)
		lado_da_curva = normal * signf(desvio)
		var controle := (centro1 + centro2) / 2 + normal * desvio * 2.0
		var a: Vector2 = target1.ponto_da_borda(controle)
		var b: Vector2 = target2.ponto_da_borda(controle)
		var curva := PackedVector2Array()
		for i in PONTOS_DA_CURVA + 1:
			var t := float(i) / PONTOS_DA_CURVA
			curva.append(to_local((1 - t) * (1 - t) * a + 2 * (1 - t) * t * controle + t * t * b))
		points = curva

	var perto_do_comeco: bool = target1.tipo_objeto == "entidades" and target2.tipo_objeto != "entidades"
	var ponta := points[0] if perto_do_comeco else points[points.size() - 1]
	var seguinte := points[1] if perto_do_comeco else points[points.size() - 2]
	var direcao_da_ponta := (seguinte - ponta).normalized() if ponta != seguinte else Vector2.RIGHT
	var lado := Vector2(-direcao_da_ponta.y, direcao_da_ponta.x)

	_rotulo.visible = tem_cardinalidade()
	_rotulo.text = cardinalidade
	_rotulo.reset_size()
	# Afasta a caixa da linha o bastante para ela não encostar no traço; posição
	# inteira, para a caixa pixel não borrar.
	var ao_longo := 10.0 + _meia_extensao(_rotulo.size, direcao_da_ponta)
	var de_lado := 4.0 + _meia_extensao(_rotulo.size, lado)
	_rotulo.position = (ponta + direcao_da_ponta * ao_longo + lado * de_lado - _rotulo.size / 2).round()

	_rotulo_do_papel.visible = papel != "" and aceita_papel()
	_rotulo_do_papel.text = papel
	_rotulo_do_papel.reset_size()
	var meio := points[points.size() / 2] if points.size() > 2 else (points[0] + points[1]) / 2
	var fora := lado_da_curva if lado_da_curva != Vector2.ZERO else -lado
	_rotulo_do_papel.position = (meio + fora * (4.0 + _meia_extensao(_rotulo_do_papel.size, fora)) - _rotulo_do_papel.size / 2).round()


## Metade do tamanho da caixa `tamanho` medida na direção `direcao`.
static func _meia_extensao(tamanho: Vector2, direcao: Vector2) -> float:
	return absf(direcao.x) * tamanho.x / 2 + absf(direcao.y) * tamanho.y / 2


func _novo_rotulo(nome: String, tamanho_da_fonte: int, cor: Color) -> Label:
	var rotulo := Label.new()
	rotulo.name = nome
	rotulo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rotulo.add_theme_font_size_override("font_size", tamanho_da_fonte)
	rotulo.add_theme_color_override("font_color", cor)
	rotulo.add_theme_color_override("font_outline_color", Color(0.05, 0.12, 0.35))
	rotulo.add_theme_constant_override("outline_size", 8)
	add_child(rotulo)
	return rotulo
