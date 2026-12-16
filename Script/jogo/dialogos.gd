extends RefCounted
## Conversas do Dialogic no jogo: o nome do jogador, as perguntas feitas ao
## cliente e o registro do que foi dito (o log da conversa no quadro).
##
## Um dia de trabalho é uma conversa só: o momento no escritório com o Bruno e a
## Ana (fases/<id>/escritorio.dtl, opcional) e, emendada nele, a conversa com o
## cliente (fases/<id>/conversa.dtl). Os dois textos viram uma timeline aqui;
## entre eles vai o sinal INICIO_DO_CLIENTE, e só o que vem depois dele entra no
## log (Jogo.conversa): as falas que o jogador viu e as escolhas que ele fez.
## Pergunta que ele não fez não aparece no log.
##
## Variáveis do Dialogic usadas nos .dtl (declaradas em project.godot,
## dialogic/variables):
##   {nome} ............... como o jogador quer ser chamado (Jogo.nome)
##   {perguntou.p1} a p8 .. false no começo de cada conversa; as escolhas de
##                          pergunta marcam true para sumir do menu
## Guia de escrita: fases/COMO_ESCREVER_CONVERSAS.md.

const Jogo = preload("res://Script/jogo/jogo.gd")
const Fases = preload("res://Script/jogo/fases.gd")
const Skins = preload("res://Script/jogo/skins.gd")
const Molduras = preload("res://Script/jogo/molduras.gd")
const ItensDoEscritorio = preload("res://Script/escritorio/itens_do_escritorio.gd")

const INICIO_DO_CLIENTE := "inicio_da_conversa_com_o_cliente"
const PERGUNTAS := 8
const PERSONAGEM_DO_JOGADOR := "Player"

static var _ligado := false
static var _gravando := false

## O jogo é feito em Full HD (1920x1080, tiles de 32x32). O layout padrão do
## Dialogic (addon) vem com medidas pensadas para uma tela menor: quando ele é
## criado, estas propriedades dele recebem os valores em Full HD. O addon não muda.
const LAYOUT_EM_FULL_HD := {
	"global_font_size": 30,
}
const CAMADAS_EM_FULL_HD := {
	"text_size": 26,
	"box_size": Vector2(928, 192),           # 29 x 6 tiles
	"box_margin_bottom": 32,
	"name_label_custom_font_size": 26,
	"next_indicator_size": Vector2(32, 32),
	"next_indicator_position_offset": Vector2(-40, -40),
	"boxes_v_separation": 16,
	"font_size_custom": 28,
	# Molduras pixel, como as dos menus e modais do jogo (assets/dialogo/), sem a
	# tinta preta que o addon aplica por cima.
	"box_panel": "res://assets/interface/dialogo/caixa_de_texto.tres",
	"box_color_use_global": false,
	"box_color_custom": Color.WHITE,
	"name_label_box_panel": "res://assets/interface/dialogo/caixa_do_nome.tres",
	"name_label_box_use_global_color": false,
	"name_label_box_modulate": Color.WHITE,
	"boxes_stylebox_normal": "res://assets/interface/dialogo/escolha.tres",
	"boxes_stylebox_hovered": "res://assets/interface/dialogo/escolha_em_foco.tres",
	"boxes_stylebox_focused": "res://assets/interface/dialogo/escolha_em_foco.tres",
}


## Antes de qualquer conversa: o nome do jogador, as perguntas zeradas, o
## retrato com a skin e o registro ligado. Pode chamar quantas vezes quiser.
static func preparar() -> void:
	var dialogic = _dialogic()
	if dialogic == null:
		return
	dialogic.VAR.set_variable("nome", Jogo.nome_nos_dialogos())
	for i in range(1, PERGUNTAS + 1):
		dialogic.VAR.set_variable("perguntou.p%d" % i, false)
	Skins.acompanhar_retratos()
	if not _ligado:
		_ligado = true
		dialogic.Text.about_to_show_text.connect(func(info: Dictionary): _ouvir_fala(info))
		dialogic.Choices.choice_selected.connect(func(info: Dictionary): _ouvir_escolha(info))
		dialogic.signal_event.connect(func(argumento): _ouvir_sinal(argumento))
		dialogic.timeline_ended.connect(func(): _gravando = false)
		dialogic.Styles.style_changed.connect(func(_info: Dictionary): _layout_em_full_hd())
		dialogic.Backgrounds.background_changed.connect(func(_info: Dictionary): _fundos_em_pixel())
	_layout_em_full_hd()


## Passa o layout do Dialogic (se já existe) para as medidas de Full HD, uma vez.
static func _layout_em_full_hd() -> void:
	var dialogic = _dialogic()
	var layout: Node = dialogic.Styles.get_layout_node() if dialogic else null
	if not is_instance_valid(layout) or layout.has_meta("full_hd"):
		return
	layout.set_meta("full_hd", true)
	_aplicar(layout, LAYOUT_EM_FULL_HD)
	if layout.has_method("get_layers"):
		for camada in layout.get_layers():
			_aplicar(camada, CAMADAS_EM_FULL_HD)
	Molduras.pixelizar(layout)  # caixa de texto, nome e escolhas em pixel art


## As camadas do Dialogic aplicam os painéis delas depois de criadas (e de novo
## quando o estilo muda): a cada fala, o que voltou a ser liso vira pixel art de novo.
## A conversão fica guardada (molduras.gd), então isso custa pouco.
static func _molduras_do_layout() -> void:
	var dialogic = _dialogic()
	var layout: Node = dialogic.Styles.get_layout_node() if dialogic else null
	if is_instance_valid(layout):
		Molduras.pixelizar(layout)
	_fundos_em_pixel()


## Os fundos (Sprites/Fundo/) são pixel art: o Dialogic desenha cada um num
## SubViewport com o filtro padrão do projeto (suave), que borra os pixels ao
## ampliar. Aqui o viewport do fundo passa a "nearest" (só ele: os retratos, que
## são reduzidos, continuam suaves). Chamado a cada troca de fundo e a cada fala.
static func _fundos_em_pixel() -> void:
	var dialogic = _dialogic()
	if dialogic == null or not dialogic.is_inside_tree():
		return
	for suporte in dialogic.get_tree().get_nodes_in_group("dialogic_background_holders"):
		for viewport in suporte.find_children("*", "SubViewport", true, false):
			viewport.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
		# O fundo do escritório mostra os itens comprados para ele (itens_do_escritorio.gd).
		for imagem in suporte.find_children("*", "TextureRect", true, false):
			if imagem.texture and imagem.texture.resource_path == ItensDoEscritorio.FUNDO:
				ItensDoEscritorio.colocar(imagem)


static func _aplicar(no: Node, valores: Dictionary) -> void:
	var mudou := false
	for propriedade in valores:
		if propriedade in no:
			no.set(propriedade, valores[propriedade])
			mudou = true
	if mudou and no.has_method("apply_export_overrides"):
		no.apply_export_overrides()


## Começa o dia de trabalho da fase `id`: escritório e cliente, emendados.
static func comecar_dia(id: String) -> void:
	var dialogic = _dialogic()
	if dialogic == null:
		return
	preparar()
	dialogic.start(timeline_do_dia(Fases.dados(id)))


## A timeline do dia: escritorio.dtl (se houver), o sinal de início do cliente e
## conversa.dtl. Os rótulos (label) dos dois arquivos precisam ter nomes diferentes.
static func timeline_do_dia(fase: Dictionary) -> DialogicTimeline:
	var texto := ""
	if fase.escritorio != "":
		texto += FileAccess.get_file_as_string(fase.escritorio).strip_edges() + "\n"
	texto += "[signal arg=\"%s\"]\n" % INICIO_DO_CLIENTE
	texto += FileAccess.get_file_as_string(fase.conversa)
	var timeline := DialogicTimeline.new()
	timeline.from_text(texto)
	return timeline


static func _ouvir_sinal(argumento) -> void:
	if str(argumento) == INICIO_DO_CLIENTE:
		_gravando = true
		Jogo.conversa = []


static func _ouvir_fala(info: Dictionary) -> void:
	_molduras_do_layout()
	if not _gravando:
		return
	var texto := str(info.get("text", "")).strip_edges()
	if texto == "":
		return
	var quem := ""
	var cor := Color(0.16, 0.14, 0.1)
	var personagem = info.get("character")
	if personagem != null:
		quem = _dialogic().VAR.parse_variables(personagem.get_display_name_translated())
		cor = personagem.color
	var ultima: Dictionary = Jogo.conversa.back() if not Jogo.conversa.is_empty() else {}
	if info.get("append", false) and ultima.get("quem", null) == quem and not ultima.get("escolha", false):
		ultima.texto += " " + texto  # continuação da mesma fala ([n+])
		return
	Jogo.conversa.append({"quem": quem, "cor": cor.to_html(false), "texto": texto})


static func _ouvir_escolha(info: Dictionary) -> void:
	if not _gravando:
		return
	var cor := Color(0.08, 0.19, 0.95)
	var jogador = DialogicResourceUtil.get_character_resource(PERSONAGEM_DO_JOGADOR)
	if jogador != null:
		cor = jogador.color
	Jogo.conversa.append({
		"quem": Jogo.nome_nos_dialogos(),
		"cor": cor.to_html(false),
		"texto": _dialogic().VAR.parse_variables(str(info.get("text", ""))),
		"escolha": true,
	})


## Pela árvore, e não pelo nome do autoload: assim este script compila em
## qualquer contexto (os testes o carregam antes dos autoloads existirem).
static func _dialogic():
	return (Engine.get_main_loop() as SceneTree).root.get_node_or_null("Dialogic")
