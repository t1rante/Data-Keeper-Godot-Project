extends Control
## Lista do MER livre (Cenas/telas/mer_livre.tscn), aberta pelo menu de modos: os
## MERs salvos (mer_livre.gd), cada um com ABRIR e APAGAR (APAGAR pede um segundo
## clique); NOVO MER pede o nome e abre o quadro vazio; ABRIR JSON traz um MER de
## fora (um .json no formato do jogo, de outro jogador) para a lista e o abre.
## Esc ou VOLTAR voltam ao menu de modos.

const Molduras = preload("res://Script/jogo/molduras.gd")
const Fluxo = preload("res://Script/jogo/fluxo.gd")
const Musica = preload("res://Script/jogo/musica.gd")
const MerLivre = preload("res://Script/jogo/mer_livre.gd")

const FONTE := preload("res://assets/fontes/04B_19.ttf")
const COR_DO_CARTAO := Color(0.06666667, 0.02745098, 0.1764706, 1)
const COR_DO_TITULO := Color(0.4862745, 0.60784316, 1, 1)

var _confirmando := ""  # MER esperando o segundo clique em APAGAR
var _nome: LineEdit


func _ready() -> void:
	Molduras.pixelizar(self)
	Musica.tocar(Musica.MENU)
	MerLivre.ativo = false
	%Voltar.pressed.connect(voltar)
	_nome = LineEdit.new()
	_nome.name = "NomeDoNovo"
	_nome.placeholder_text = "Nome do novo MER"
	_nome.max_length = MerLivre.MAXIMO_DO_NOME
	_nome.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_nome.add_theme_font_size_override("font_size", 28)
	_nome.text_submitted.connect(func(_texto): criar())
	%Topo.add_child(_nome)
	var novo := _botao("NOVO MER")
	novo.name = "Novo"
	novo.pressed.connect(criar)
	%Topo.add_child(novo)
	var abrir_json := _botao("ABRIR JSON")
	abrir_json.name = "AbrirJson"
	abrir_json.tooltip_text = "Abrir um MER salvo em arquivo (.json do Data-Keeper)"
	abrir_json.pressed.connect(pedir_arquivo)
	%Topo.add_child(abrir_json)
	montar()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		voltar()


func voltar() -> void:
	get_tree().change_scene_to_file(Fluxo.CENA_MODOS)


func montar() -> void:
	for cartao in %Lista.get_children():
		cartao.queue_free()
	var lista := MerLivre.listar()
	if lista.is_empty():
		var vazio := _rotulo("Nenhum MER salvo ainda. Dê um nome e aperte NOVO MER.", 24, Color(0.06666667, 0.02745098, 0.1764706))
		%Lista.add_child(vazio)
	for resumo in lista:
		%Lista.add_child(_cartao(resumo))


## NOVO MER: o nome digitado (ou "Sem nome") e o quadro vazio.
func criar() -> void:
	var nome := MerLivre.limpar_nome(_nome.text)
	MerLivre.novo(nome if nome != "" else "Sem nome")
	_ir_para_o_quadro()


func abrir(arquivo: String) -> void:
	var erro := MerLivre.abrir(arquivo)
	if erro != "":
		%Aviso.text = erro
		return
	_ir_para_o_quadro()


func apagar(arquivo: String) -> void:
	if _confirmando != arquivo:
		_confirmando = arquivo
		montar()
		return
	_confirmando = ""
	MerLivre.apagar(arquivo)
	%Aviso.text = "MER apagado."
	montar()


## ABRIR JSON: a janela de arquivos do sistema; o arquivo escolhido entra na lista e abre.
func pedir_arquivo() -> void:
	var dialogo := FileDialog.new()
	dialogo.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	dialogo.access = FileDialog.ACCESS_FILESYSTEM
	dialogo.use_native_dialog = true
	dialogo.title = "Abrir um MER (.json)"
	dialogo.filters = PackedStringArray(["*.json ; MER do Data-Keeper"])
	dialogo.current_dir = OS.get_system_dir(OS.SYSTEM_DIR_DOCUMENTS)
	dialogo.file_selected.connect(func(caminho: String):
		dialogo.queue_free()
		importar(caminho))
	dialogo.canceled.connect(dialogo.queue_free)
	add_child(dialogo)
	dialogo.popup_centered_ratio(0.7)


## Traz o MER de `caminho` para a lista e abre. Devolve "" ou o erro (também no aviso).
func importar(caminho: String) -> String:
	var resultado := MerLivre.importar(caminho)
	if resultado.has("erro"):
		%Aviso.text = "Não deu para abrir: " + resultado.erro
		return resultado.erro
	abrir(resultado.arquivo)
	return ""


func _ir_para_o_quadro() -> void:
	get_tree().change_scene_to_file(Fluxo.CENA_QUADRO)


func _cartao(resumo: Dictionary) -> PanelContainer:
	var cartao := PanelContainer.new()
	cartao.name = resumo.arquivo.get_basename().replace("-", "_")
	var estilo := StyleBoxFlat.new()
	estilo.bg_color = COR_DO_CARTAO
	estilo.set_content_margin_all(24)
	estilo.border_color = Color(0.3150174, 0.44430792, 1, 1)
	estilo.set_border_width_all(6)
	estilo.border_width_bottom = 12
	Molduras.aplicar(cartao, "panel", estilo)
	var linha := HBoxContainer.new()
	linha.add_theme_constant_override("separation", 24)
	cartao.add_child(linha)
	var coluna := VBoxContainer.new()
	coluna.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	linha.add_child(coluna)
	coluna.add_child(_rotulo(resumo.nome, 28, Color(0.98, 0.98, 1)))
	var blocos := "%d bloco%s" % [resumo.blocos, "" if resumo.blocos == 1 else "s"]
	coluna.add_child(_rotulo("%s   Salvo em %s" % [blocos, _data(resumo.salvo_em)], 18, Color(0.85, 0.88, 1, 0.7)))
	var abrir_botao := _botao("ABRIR")
	abrir_botao.name = "Abrir"
	abrir_botao.pressed.connect(abrir.bind(resumo.arquivo))
	linha.add_child(abrir_botao)
	var apagar_botao := _botao("CONFIRMAR?" if _confirmando == resumo.arquivo else "APAGAR")
	apagar_botao.name = "Apagar"
	apagar_botao.add_theme_color_override("font_color", Color("ff74d7"))
	apagar_botao.tooltip_text = "Apagar este MER (clique de novo para confirmar)"
	apagar_botao.pressed.connect(apagar.bind(resumo.arquivo))
	linha.add_child(apagar_botao)
	return cartao


func _botao(texto: String) -> Button:
	var botao := Button.new()
	botao.text = texto
	botao.focus_mode = Control.FOCUS_NONE
	botao.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	botao.add_theme_font_override("font", FONTE)
	botao.add_theme_font_size_override("font_size", 30)
	botao.add_theme_color_override("font_color", COR_DO_TITULO)
	botao.add_theme_color_override("font_hover_color", Color(0.95, 0.95, 0.95))
	for estado in [["normal", Color(0.16, 0.12, 0.36)], ["hover", Color(0.3150174, 0.44430792, 1)], ["pressed", Color(0.2, 0.3, 0.8)]]:
		var fundo := StyleBoxFlat.new()
		fundo.bg_color = estado[1]
		fundo.content_margin_left = 27
		fundo.content_margin_right = 27
		fundo.content_margin_top = 13
		fundo.content_margin_bottom = 10
		Molduras.aplicar(botao, estado[0], fundo)
	return botao


func _rotulo(texto: String, tamanho: int, cor: Color) -> Label:
	var rotulo := Label.new()
	rotulo.text = texto
	rotulo.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rotulo.add_theme_font_size_override("font_size", tamanho)
	rotulo.add_theme_color_override("font_color", cor)
	return rotulo


## "2026-11-17T18:00:00" ou "2026-11-17 18:00:00" -> "17/11/2026 às 18:00".
static func _data(texto: String) -> String:
	var partes := texto.replace("T", " ").split(" ")
	if partes.size() < 2 or partes[0].count("-") != 2:
		return texto
	var data := partes[0].split("-")
	return "%s/%s/%s às %s" % [data[2], data[1], data[0], partes[1].left(5)]
