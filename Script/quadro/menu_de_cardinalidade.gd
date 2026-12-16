extends CanvasLayer
## Menu radial da cardinalidade: duplo clique na caixa da cardinalidade de uma linha
## (quadro.gd) abre as quatro opções saindo da caixa, com o resto da tela escurecido
## e a caixa no foco (foco.gdshader). As opções ficam em X em volta da caixa, como
## uma tabela: à esquerda as de mínimo 0, à direita as de mínimo 1; em cima as de
## máximo 1, embaixo as de máximo N. A atual vem com a borda amarela.
##
##   (0,1) nenhum ou um        (1,1) exatamente um
##                  [ caixa ]
##   (0,N) nenhum ou muitos    (1,N) um ou muitos
##
## Clicar numa opção a escolhe (ela volta para a caixa e a caixa troca); clicar fora,
## o botão direito ou Esc fecham sem mudar. O mouse em cima acende a opção de rosa (o
## rosa dos post-its, "vai receber") e a aumenta um pouco. Perto da beira da tela, o X
## vai para o lado que cabe, sem nunca cobrir a caixa. As molduras, cores e fontes são
## as da caixa da cardinalidade (linha.gd), no pixel de arte de 2 px.

signal escolhida(cardinalidade: String)
signal fechado

const Linha = preload("res://Script/quadro/linha.gd")
const Molduras = preload("res://Script/jogo/molduras.gd")
const FOCO := preload("res://Script/quadro/foco.gdshader")
const FONTE_DA_CARDINALIDADE := preload("res://assets/fontes/PressStart2P-Regular.ttf")

const TELA := Vector2(1920, 1080)
const MARGEM_DA_TELA := 24.0
const TAMANHO_DA_OPCAO := Vector2(208, 88)
## Distância do centro da caixa ao centro de cada opção (em X).
const AFASTAMENTO := Vector2(200, 116)
## Onde cada opção fica (em unidades de AFASTAMENTO) e o que ela quer dizer.
const OPCOES := {
	"(0,1)": [Vector2(-1, -1), "nenhum ou um"],
	"(1,1)": [Vector2(1, -1), "exatamente um"],
	"(0,N)": [Vector2(-1, 1), "nenhum ou muitos"],
	"(1,N)": [Vector2(1, 1), "um ou muitos"],
}
const COR_DA_LEGENDA := Color(0.85, 0.88, 1.0)
const COR_DO_RAIO := Color(0.56, 0.69, 1.0)
const ABRIR := 0.26     # segundos das opções saindo da caixa
const ESCALONAR := 0.04 # uma opção depois da outra
const FECHAR := 0.16

var _caixa := Rect2()       # a caixa da cardinalidade, em px da tela
var _raio_do_furo := 0.0    # o círculo aceso em volta da caixa
var _centro_do_anel := Vector2.ZERO
var _atual := ""
var _botoes := {}           # cardinalidade -> Button
var _tweens_do_mouse := {}  # Button -> Tween do crescer/encolher com o mouse
var _escuro: ColorRect
var _raios: Control
var _fechando := false
## As opções já chegaram ao lugar. Antes disso elas não pegam o mouse (passariam
## por baixo dele saindo da caixa e ficariam "acesas" sem o mouse ter ido até elas)
## e o clique fora não fecha o menu.
var _aberto := false


## Abre em volta de `caixa` (a caixa da cardinalidade na tela) com `atual` marcada.
func abrir(caixa: Rect2, atual: String) -> void:
	layer = 20  # acima do HUD do quadro (menus laterais e botões)
	_caixa = caixa
	_atual = atual
	_raio_do_furo = caixa.size.length() / 2.0 + 18.0
	_centro_do_anel = _centro_das_opcoes(caixa.get_center())

	_escuro = ColorRect.new()
	_escuro.name = "Escuro"
	_escuro.size = TELA
	_escuro.mouse_filter = Control.MOUSE_FILTER_STOP
	var material := ShaderMaterial.new()
	material.shader = FOCO
	material.set_shader_parameter("centro", caixa.get_center())
	material.set_shader_parameter("raio", TELA.length())
	material.set_shader_parameter("forca", 0.0)
	_escuro.material = material
	_escuro.gui_input.connect(_clique_fora)
	add_child(_escuro)

	_raios = Control.new()
	_raios.name = "Raios"
	_raios.size = TELA
	_raios.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_raios.draw.connect(_desenhar_raios)
	add_child(_raios)

	for cardinalidade in OPCOES:
		var botao := _opcao(cardinalidade)
		_botoes[cardinalidade] = botao
		add_child(botao)

	# O furo aceso fecha na caixa enquanto a tela escurece; as opções saem da caixa.
	var raio_final := _raio_do_furo
	var tween := create_tween().set_parallel(true)
	tween.tween_property(material, "shader_parameter/forca", 1.0, 0.2).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(material, "shader_parameter/raio", raio_final, 0.3).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	var i := 0
	for cardinalidade in OPCOES:
		var botao: Button = _botoes[cardinalidade]
		botao.position = caixa.get_center() - botao.size / 2
		botao.scale = Vector2(0.2, 0.2)
		botao.modulate.a = 0.0
		var atraso := ESCALONAR * i
		tween.tween_property(botao, "position", _lugar_da_opcao(cardinalidade), ABRIR).set_delay(atraso) \
				.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tween.tween_property(botao, "scale", Vector2.ONE, ABRIR).set_delay(atraso) \
				.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tween.tween_property(botao, "modulate:a", 1.0, ABRIR * 0.6).set_delay(atraso)
		i += 1
	tween.chain().tween_callback(_terminar_de_abrir)


func _terminar_de_abrir() -> void:
	if _fechando:
		return
	_aberto = true
	for botao in _botoes.values():
		botao.mouse_filter = Control.MOUSE_FILTER_STOP


## Fecha sem mudar nada (clique fora, botão direito, Esc).
func cancelar() -> void:
	if _fechando:
		return
	_fechando = true
	for botao in _botoes.values():
		_recolher(botao, 0.0)
	_apagar_o_escuro(0.0)


## Escolhe `cardinalidade`: a opção volta para a caixa e só então avisa o quadro.
func escolher(cardinalidade: String) -> void:
	if _fechando or not _botoes.has(cardinalidade):
		return
	_fechando = true
	var escolhido: Button = _botoes[cardinalidade]
	escolhido.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Continua acesa (rosa) enquanto volta para a caixa, mesmo sem o mouse em cima.
	escolhido.add_theme_stylebox_override("normal", escolhido.get_theme_stylebox("hover"))
	for botao in _botoes.values():
		if botao != escolhido:
			_recolher(botao, 0.0)
	var tween := create_tween()
	tween.tween_property(escolhido, "scale", Vector2(1.15, 1.15), 0.07).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(escolhido, "position", _caixa.get_center() - escolhido.size / 2, FECHAR) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.parallel().tween_property(escolhido, "scale", Vector2(0.3, 0.3), FECHAR).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.parallel().tween_property(escolhido, "modulate:a", 0.0, FECHAR).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.tween_callback(func(): escolhida.emit(cardinalidade))
	_apagar_o_escuro(0.12)


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		cancelar()


func _process(_delta: float) -> void:
	_raios.queue_redraw()


func _clique_fora(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed \
			and event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE]:
		_escuro.accept_event()
		if _aberto:
			cancelar()


## A opção volta para a caixa, encolhendo e sumindo.
func _recolher(botao: Button, atraso: float) -> void:
	botao.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tween := create_tween().set_parallel(true)
	var destino := botao.position.lerp(_caixa.get_center() - botao.size / 2, 0.7)
	tween.tween_property(botao, "position", destino, FECHAR).set_delay(atraso).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.tween_property(botao, "scale", Vector2(0.4, 0.4), FECHAR).set_delay(atraso).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.tween_property(botao, "modulate:a", 0.0, FECHAR).set_delay(atraso)


## A tela clareia e o furo abre; no fim, o menu sai.
func _apagar_o_escuro(atraso: float) -> void:
	var material: ShaderMaterial = _escuro.material
	_escuro.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tween := create_tween().set_parallel(true)
	tween.tween_property(material, "shader_parameter/forca", 0.0, 0.22).set_delay(atraso).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.tween_property(material, "shader_parameter/raio", TELA.length() * 0.5, 0.22).set_delay(atraso) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.chain().tween_callback(func():
		fechado.emit()
		queue_free())


func _opcao(cardinalidade: String) -> Button:
	var atual := cardinalidade == _atual
	var botao := Button.new()
	botao.name = "Opcao" + cardinalidade.replace("(", "").replace(")", "").replace(",", "")
	botao.size = TAMANHO_DA_OPCAO
	botao.custom_minimum_size = TAMANHO_DA_OPCAO
	botao.pivot_offset = TAMANHO_DA_OPCAO / 2
	botao.focus_mode = Control.FOCUS_NONE
	botao.mouse_filter = Control.MOUSE_FILTER_IGNORE  # até chegar ao lugar (_terminar_de_abrir)
	botao.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var borda: Color = Linha.COR_DA_CAIXA_EM_FOCO if atual else Linha.COR_DA_BORDA_DA_CAIXA
	var larguras := Vector4i(4, 4, 4, 4)
	botao.add_theme_stylebox_override("normal", Molduras.moldura(Linha.COR_DA_CAIXA, borda, larguras))
	botao.add_theme_stylebox_override("hover", Molduras.moldura(Linha.COR_DA_CAIXA.lightened(0.18), Linha.COR_ALVO, larguras))
	botao.add_theme_stylebox_override("pressed", Molduras.moldura(Linha.COR_DA_CAIXA.lightened(0.1), Linha.COR_ALVO, larguras, -1))
	botao.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var coluna := VBoxContainer.new()
	coluna.name = "Coluna"
	coluna.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	coluna.alignment = BoxContainer.ALIGNMENT_CENTER
	coluna.add_theme_constant_override("separation", 6)
	coluna.mouse_filter = Control.MOUSE_FILTER_IGNORE
	botao.add_child(coluna)
	var numero := _rotulo(cardinalidade, 24, Linha.COR_DA_CAIXA_EM_FOCO if atual else Color.WHITE)
	numero.name = "Cardinalidade"
	numero.add_theme_font_override("font", FONTE_DA_CARDINALIDADE)
	coluna.add_child(numero)
	var legenda := _rotulo(OPCOES[cardinalidade][1], 18, COR_DA_LEGENDA)
	legenda.name = "Legenda"
	coluna.add_child(legenda)
	botao.pressed.connect(escolher.bind(cardinalidade))
	botao.mouse_entered.connect(_crescer.bind(botao, 1.08))
	botao.mouse_exited.connect(_crescer.bind(botao, 1.0))
	return botao


func _rotulo(texto: String, tamanho: int, cor: Color) -> Label:
	var rotulo := Label.new()
	rotulo.text = texto
	rotulo.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	rotulo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rotulo.add_theme_font_size_override("font_size", tamanho)
	rotulo.add_theme_color_override("font_color", cor)
	return rotulo


## Passar o mouse aumenta a opção um pouco (e tira, ao sair).
func _crescer(botao: Button, escala: float) -> void:
	if _fechando:
		return
	var anterior: Tween = _tweens_do_mouse.get(botao)
	if anterior and anterior.is_valid():
		anterior.kill()
	var tween := create_tween()
	tween.tween_property(botao, "scale", Vector2(escala, escala), 0.09).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_tweens_do_mouse[botao] = tween


## Pontinhos de pixel da caixa até cada opção (crescem com elas ao abrir).
func _desenhar_raios() -> void:
	var de := _caixa.get_center()
	for botao in _botoes.values():
		var alpha: float = botao.modulate.a
		if alpha <= 0.01:
			continue
		var ate: Vector2 = botao.position + botao.size / 2
		var direcao := (ate - de).normalized()
		var comeco := de + direcao * (_raio_do_furo + 8.0)  # do anel do foco...
		var meia: Vector2 = botao.size / 2.0 * botao.scale  # ...até a beira da opção
		var ate_a_beira := minf(meia.x / maxf(absf(direcao.x), 0.001), meia.y / maxf(absf(direcao.y), 0.001))
		var fim := ate - direcao * (ate_a_beira + 6.0)
		var total := comeco.distance_to(fim)
		if (fim - comeco).dot(direcao) <= 0.0:
			continue
		var cor := Color(COR_DO_RAIO, 0.8 * alpha)
		var passo := 12.0
		var d := 0.0
		while d <= total:
			var ponto := (comeco + direcao * d).snapped(Vector2(2, 2))
			_raios.draw_rect(Rect2(ponto - Vector2(2, 2), Vector2(4, 4)), cor)
			d += passo


func _lugar_da_opcao(cardinalidade: String) -> Vector2:
	var direcao: Vector2 = OPCOES[cardinalidade][0]
	return (_centro_do_anel + direcao * AFASTAMENTO - TAMANHO_DA_OPCAO / 2).round()


## O centro do X das opções: a própria caixa; se alguma opção sair da tela, o X é
## empurrado para dentro; se assim ele cobrir a caixa, vai inteiro para um lado (o
## primeiro que cabe: direita, esquerda, embaixo, em cima e as diagonais).
func _centro_das_opcoes(caixa: Vector2) -> Vector2:
	var alcance := AFASTAMENTO + TAMANHO_DA_OPCAO / 2 + Vector2(MARGEM_DA_TELA, MARGEM_DA_TELA)
	var candidatos := [caixa, caixa.clamp(alcance, TELA - alcance)]
	var de_lado := AFASTAMENTO + TAMANHO_DA_OPCAO / 2 + Vector2.ONE * (_raio_do_furo + 16.0)
	for direcao in [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1),
			Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:
		candidatos.append(caixa + direcao * de_lado)
	for centro in candidatos:
		if _opcoes_cabem(centro) and not _opcoes_cobrem(centro, caixa):
			return centro
	return candidatos[1]


func _opcoes_cabem(centro: Vector2) -> bool:
	var tela := Rect2(Vector2.ZERO, TELA).grow(-MARGEM_DA_TELA)
	for cardinalidade in OPCOES:
		if not tela.encloses(Rect2(centro + OPCOES[cardinalidade][0] * AFASTAMENTO - TAMANHO_DA_OPCAO / 2, TAMANHO_DA_OPCAO)):
			return false
	return true


## Alguma opção entraria no círculo aceso em volta da caixa?
func _opcoes_cobrem(centro: Vector2, caixa: Vector2) -> bool:
	for cardinalidade in OPCOES:
		var opcao := Rect2(centro + OPCOES[cardinalidade][0] * AFASTAMENTO - TAMANHO_DA_OPCAO / 2, TAMANHO_DA_OPCAO)
		var mais_perto := caixa.clamp(opcao.position, opcao.end)
		if mais_perto.distance_to(caixa) < _raio_do_furo + 8.0:
			return true
	return false
