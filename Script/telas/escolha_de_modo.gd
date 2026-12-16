extends Control
## Escolha do modo (Cenas/telas/escolha_de_modo.tscn), aberta pelo START da tela de
## título: a história principal (os 17 dias, pela escolha de arquivo), o MER livre
## (montar qualquer diagrama, mer_livre.tscn) e o modo infinito, que ainda não
## existe (botão desligado, "em breve"). Esc ou VOLTAR voltam ao título.

const Molduras = preload("res://Script/jogo/molduras.gd")
const Fluxo = preload("res://Script/jogo/fluxo.gd")
const Musica = preload("res://Script/jogo/musica.gd")
const MerLivre = preload("res://Script/jogo/mer_livre.gd")

const FONTE := preload("res://assets/fontes/04B_19.ttf")
const COR_DO_CARTAO := Color(0.06666667, 0.02745098, 0.1764706, 1)
const COR_DO_TITULO := Color(0.4862745, 0.60784316, 1, 1)
## Os modos, na ordem do menu: [nome do botão, texto, cena ("" = em breve)].
const MODOS := [
	["HISTORIA PRINCIPAL", "Os 17 dias de trabalho: cada cliente pede um banco de dados e você monta o MER.",
			Fluxo.CENA_ARQUIVOS],
	["MER LIVRE", "Monte qualquer MER, digitando os nomes. Salve para continuar depois, exporte em PNG ou JSON e abra o MER de outra pessoa.",
			MerLivre.CENA_DA_LISTA],
	["MODO INFINITO", "Em breve.", ""],
]


func _ready() -> void:
	Molduras.pixelizar(self)
	Musica.tocar(Musica.MENU)
	MerLivre.ativo = false
	%Voltar.pressed.connect(voltar)
	for modo in MODOS:
		%Modos.add_child(_cartao(modo))


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		voltar()


func voltar() -> void:
	get_tree().change_scene_to_file(Fluxo.CENA_TITULO)


func escolher(cena: String) -> void:
	get_tree().change_scene_to_file(cena)


func _cartao(modo: Array) -> PanelContainer:
	var cartao := PanelContainer.new()
	cartao.name = str(modo[0]).replace(" ", "_")
	var estilo := StyleBoxFlat.new()
	estilo.bg_color = COR_DO_CARTAO
	estilo.set_content_margin_all(30)
	estilo.border_color = Color(0.3150174, 0.44430792, 1, 1)
	estilo.set_border_width_all(6)
	estilo.border_width_bottom = 14
	Molduras.aplicar(cartao, "panel", estilo)
	cartao.custom_minimum_size = Vector2(1500, 200)
	var linha := HBoxContainer.new()
	linha.add_theme_constant_override("separation", 40)
	cartao.add_child(linha)
	var botao := Button.new()
	botao.name = "Botao"
	botao.text = modo[0] if modo[2] != "" else modo[0] + " (EM BREVE)"
	botao.disabled = modo[2] == ""
	botao.custom_minimum_size = Vector2(560, 0)
	botao.focus_mode = Control.FOCUS_NONE
	botao.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if not botao.disabled else Control.CURSOR_FORBIDDEN
	botao.tooltip_text = "Ainda não está pronto" if botao.disabled else ""
	botao.add_theme_font_override("font", FONTE)
	botao.add_theme_font_size_override("font_size", 34)
	botao.add_theme_color_override("font_color", COR_DO_TITULO)
	botao.add_theme_color_override("font_hover_color", Color(0.95, 0.95, 0.95))
	botao.add_theme_color_override("font_disabled_color", Color(COR_DO_TITULO, 0.35))
	for estado in [["normal", Color(0.16, 0.12, 0.36)], ["hover", Color(0.3150174, 0.44430792, 1)],
			["pressed", Color(0.2, 0.3, 0.8)], ["disabled", Color(0.16, 0.12, 0.36, 0.5)]]:
		var fundo := StyleBoxFlat.new()
		fundo.bg_color = estado[1]
		fundo.content_margin_left = 27
		fundo.content_margin_right = 27
		fundo.content_margin_top = 13
		fundo.content_margin_bottom = 10
		Molduras.aplicar(botao, estado[0], fundo)
	if not botao.disabled:
		botao.pressed.connect(escolher.bind(modo[2]))
	linha.add_child(botao)
	var texto := Label.new()
	texto.text = modo[1]
	texto.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	texto.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	texto.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	texto.add_theme_font_size_override("font_size", 24)
	texto.add_theme_color_override("font_color", Color(0.91, 0.93, 1, 0.55 if botao.disabled else 1.0))
	linha.add_child(texto)
	return cartao
