extends Control
## Tela Home (Cenas/home/home.tscn): o protagonista em casa. É onde o dia
## começa e termina.
##   computador ... loja de móveis, decoração e skins (loja_do_computador.gd)
##   Isha ......... a gatinha: carinho
##   porta ........ IR TRABALHAR (manhã): caminhada -> cliente -> quadro
##   cama ......... dormir (noite, ou quando não há mais clientes)
##   MENU / Esc ... menu de opções (salvar, sair)
##
## O quarto é assets/fundos/Casa_dentro.png (o mesmo da caminhada), em pixel art
## sem decoração: os enfeites são itens da loja. Os itens comprados ainda não têm
## arte: aparecem como blocos com o nome, no lugar deles no quarto (LUGARES). O protagonista é o sprite da caminhada vestido com a skin
## (skins.gd), a Isha tem sprite provisório (assets/personagens/isha.png) e o
## computador e os itens comprados são desenhados em código (pixel_art.gd).

const Jogo = preload("res://Script/jogo/jogo.gd")
const Molduras = preload("res://Script/jogo/molduras.gd")
const Fases = preload("res://Script/jogo/fases.gd")
const Fluxo = preload("res://Script/jogo/fluxo.gd")
const Catalogo = preload("res://Script/jogo/catalogo.gd")
const PixelArt = preload("res://Script/home/pixel_art.gd")
const Skins = preload("res://Script/jogo/skins.gd")
const Sons = preload("res://Script/jogo/sons.gd")
const LOJA = preload("res://Cenas/home/loja_do_computador.tscn")
const MENU_DE_OPCOES = preload("res://Cenas/ui/menu_de_opcoes.tscn")

const COR_DO_DESTAQUE := Color(1.0, 0.84, 0.0)
## Onde fica cada item comprado no quarto (coordenadas da tela; o quarto é o
## Casa_dentro.png ampliado 5x a partir de (-75, 100)). Cada retângulo cobre o
## lugar do item no quarto em perspectiva: a estante no canto do fundo, o pôster
## na parede entre o guarda-roupa e a cama, a planta no piso ao lado do
## guarda-roupa, o sofá ou a poltrona à direita da cama, o tapete no centro do
## piso com a mesa de centro em cima, a caminha embaixo da Isha, um quadro na
## parede sobre o criado-mudo, o instrumento no piso entre o protagonista e a
## cama, e as coisinhas da mesa na ponta livre dela (o computador fica na outra).
const LUGARES := {
	"chao": Rect2(250, 575, 660, 175),
	"parede": Rect2(1140, 195, 205, 120),
	"quadro": Rect2(600, 220, 135, 125),
	"estante": Rect2(455, 245, 120, 290),
	"canto": Rect2(1140, 375, 115, 175),
	"sala": Rect2(1665, 375, 250, 220),
	"mesa_do_quarto": Rect2(55, 400, 105, 85),
	"centro": Rect2(490, 540, 295, 145),
	"instrumento": Rect2(1060, 600, 150, 260),
	"gato": Rect2(390, 710, 325, 195),
}
## De trás para a frente (o tapete primeiro); o computador vem por último.
const ORDEM_DOS_LUGARES := ["chao", "parede", "quadro", "estante", "canto", "sala", "mesa_do_quarto", "centro",
		"instrumento", "gato"]
## O computador da loja não é item comprado: tem arte, uma camada do tamanho do
## quarto que vai sobre ele no mesmo lugar e escala (fica na mesa, em perspectiva).
const ARTE_DO_COMPUTADOR := preload("res://assets/casa/computador.png")
const DURACAO_DA_DICA := 4.0
## Quanto tempo a Isha fica de olhos fechados depois do carinho.
const DURACAO_DO_RONRONAR := 1.6

var _destaque := Rect2()
var _coracoes := []  # {"posicao", "vida"}
var _tempo_da_dica := 0.0
var _tempo_do_ronronar := 0.0


func _ready() -> void:
	Molduras.pixelizar(self)  # molduras dos menus em pixel art (molduras.gd)
	%Desenhos.draw.connect(_desenhar)
	%Efeitos.draw.connect(_desenhar_efeitos)
	for par in [[%Computador, "Computador: comprar móveis, decoração e skins"],
			[%Gato, "Isha, a gatinha: clique para fazer carinho"],
			[%Cama, "Cama: dormir até o dia seguinte"]]:
		par[0].mouse_entered.connect(_ao_passar.bind(par[0], par[1]))
		par[0].mouse_exited.connect(_ao_sair.bind(par[0]))
	%Computador.pressed.connect(abrir_loja)
	_botao_no_computador()
	%Gato.pressed.connect(fazer_carinho)
	%Cama.pressed.connect(dormir)
	%Porta.pressed.connect(ir_trabalhar)
	%Menu.pressed.connect(abrir_opcoes)
	atualizar()
	_mostrar_o_dia()


func _process(delta: float) -> void:
	if not _coracoes.is_empty():
		for coracao in _coracoes:
			coracao.posicao.y -= 40.0 * delta
			coracao.vida -= delta
		_coracoes = _coracoes.filter(func(c): return c.vida > 0.0)
		%Efeitos.queue_redraw()
	if _tempo_do_ronronar > 0.0:
		_tempo_do_ronronar -= delta
		%Isha.frame = 1 if _tempo_do_ronronar > 0.0 else 0  # olhos fechados
	if _tempo_da_dica > 0.0:
		_tempo_da_dica -= delta
		if _tempo_da_dica <= 0.0:
			%Dica.text = _dica_do_momento()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		abrir_opcoes()


## Redesenha o quarto e o topo com o estado do jogo (depois de comprar, por exemplo).
func atualizar() -> void:
	%Dia.text = "DIA %d" % Jogo.dia
	%Momento.text = "MANHÃ" if Jogo.momento == Jogo.MANHA else "NOITE"
	%Dinheiro.text = Jogo.reais(Jogo.centavos)
	Skins.aplicar(%Protagonista)
	%Noite.visible = Jogo.momento == Jogo.NOITE
	%Porta.disabled = not Jogo.pode_trabalhar()
	%Porta.tooltip_text = "Ir trabalhar: o cliente do dia espera" if Jogo.pode_trabalhar() else _dica_do_momento()
	if _tempo_da_dica <= 0.0:
		%Dica.text = _dica_do_momento()
	%Desenhos.queue_redraw()
	%Efeitos.queue_redraw()


func _dica_do_momento() -> String:
	var fase := Jogo.fase_do_dia()
	if Jogo.momento == Jogo.NOITE:
		var hoje := ""
		for id in Jogo.fases_feitas:
			if int(Jogo.fases_feitas[id].get("dia", 0)) == Jogo.dia:
				hoje = " Hoje você recebeu %s." % Jogo.reais(int(Jogo.fases_feitas[id].pago))
		return "Dia de trabalho concluído.%s Hora de descansar: clique na cama." % hoje
	if fase == "":
		return "Nenhum cliente novo por enquanto. Aproveite a casa ou durma até amanhã."
	return "Hoje %s precisa de um banco de dados. Vá trabalhar pela porta." % Fases.dados(fase).cliente


func _dizer(texto: String) -> void:
	%Dica.text = texto
	_tempo_da_dica = DURACAO_DA_DICA


# --- Ações --------------------------------------------------------------------

func abrir_loja() -> void:
	if has_node("Loja"):
		return
	var loja := LOJA.instantiate()
	loja.name = "Loja"
	loja.fechou.connect(atualizar)
	add_child(loja)


## Carinho na Isha: ela mia (um miado sorteado; o botão dela não faz o tlin, tem
## metadata sem_som na cena), fecha os olhos e sobem corações.
func fazer_carinho() -> void:
	var primeiro := Jogo.fazer_carinho()
	Sons.tocar_miado()
	_tempo_do_ronronar = DURACAO_DO_RONRONAR
	var cabeca: Vector2 = %Isha.position + Vector2(53, -70)
	for i in 3:
		_coracoes.append({"posicao": cabeca + Vector2(randf_range(-26, 18), randf_range(-6, 6)), "vida": 1.2 + i * 0.25})
	_dizer("Rrrrr... a Isha ficou feliz!" if primeiro else "A Isha adora carinho. (%d carinhos até hoje)" % Jogo.carinhos)


func dormir() -> void:
	if not Jogo.pode_dormir():
		_dizer("Ainda é de manhã: o cliente de hoje está esperando. Vá trabalhar pela porta.")
		return
	%Cama.disabled = true
	var cortina := create_tween()
	cortina.tween_property(%Cortina, "color:a", 1.0, 0.7)
	cortina.tween_callback(func(): Fluxo.dormir())


func ir_trabalhar() -> void:
	if Jogo.pode_trabalhar():
		Fluxo.ir_trabalhar()


func abrir_opcoes() -> void:
	if has_node("Loja") or has_node("MenuDeOpcoes"):
		return
	var menu := MENU_DE_OPCOES.instantiate()
	menu.name = "MenuDeOpcoes"
	menu.lugar_do_save = "home"
	add_child(menu)


## Onde o save do menu de opções retoma o jogo.
func lugar_do_save() -> String:
	return "home"


func _mostrar_o_dia() -> void:
	%Anuncio.texto = "DIA %d" % Jogo.dia
	%Anuncio.position = (size - %Anuncio.size) / 2  # o tamanho vem do texto
	%Anuncio.visible = Jogo.momento == Jogo.MANHA
	%Cortina.color.a = 1.0
	var entrada := create_tween()
	entrada.tween_property(%Cortina, "color:a", 0.0, 0.6)
	if %Anuncio.visible:
		entrada.tween_interval(0.9)
		entrada.tween_property(%Anuncio, "modulate:a", 0.0, 0.5)
		entrada.tween_callback(func(): %Anuncio.visible = false)


func _ao_passar(alvo: Control, dica: String) -> void:
	_destaque = Rect2(alvo.position, alvo.size)
	%Efeitos.queue_redraw()
	if _tempo_da_dica <= 0.0:
		%Dica.text = dica


func _ao_sair(alvo: Control) -> void:
	if _destaque == Rect2(alvo.position, alvo.size):
		_destaque = Rect2()
		%Efeitos.queue_redraw()
	if _tempo_da_dica <= 0.0:
		%Dica.text = _dica_do_momento()


# --- Desenho provisório -------------------------------------------------------

func _desenhar() -> void:
	var tela: Control = %Desenhos
	# Itens comprados, de trás para a frente, cada um no seu lugar.
	for lugar in ORDEM_DOS_LUGARES:
		var id: String = Jogo.equipados.get(lugar, "")
		if id != "" and not Catalogo.item(id).is_empty():
			PixelArt.bloco_do_item(tela, Catalogo.item(id), LUGARES[lugar], lugar == "chao")
	tela.draw_texture_rect(ARTE_DO_COMPUTADOR, _retangulo_do_quarto(), false)


## Onde o quarto (Casa_dentro.png) aparece na tela; as camadas dos itens vão no mesmo lugar.
func _retangulo_do_quarto() -> Rect2:
	return Rect2($Quarto.position, $Quarto.size)


## O botão do computador cobre o desenho dele (a parte não transparente da camada).
func _botao_no_computador() -> void:
	var computador: Texture2D = ARTE_DO_COMPUTADOR
	var usado := computador.get_image().get_used_rect()
	var quarto := _retangulo_do_quarto()
	var escala := quarto.size.x / computador.get_width()
	%Computador.position = quarto.position + Vector2(usado.position) * escala
	%Computador.size = Vector2(usado.size) * escala


## Por cima da noite: corações do carinho e o destaque do que está sob o mouse.
func _desenhar_efeitos() -> void:
	var tela: Control = %Efeitos
	for coracao in _coracoes:
		var transparencia := clampf(coracao.vida, 0.0, 1.0)
		var paleta := {}
		for letra in PixelArt.PALETA_DO_CORACAO:
			paleta[letra] = Color(PixelArt.PALETA_DO_CORACAO[letra], transparencia)
		PixelArt.desenhar(tela, PixelArt.CORACAO, paleta, coracao.posicao, 7.0)
	if _destaque.has_area():
		tela.draw_rect(_destaque.grow(4), COR_DO_DESTAQUE, false, 3.0)
