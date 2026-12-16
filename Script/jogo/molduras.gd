extends RefCounted
## Molduras em pixel art para os menus, modais, botões e caixas do jogo.
##
## As cenas continuam descrevendo cada moldura com um StyleBoxFlat (cor do fundo,
## cor e espessura da borda, margens do conteúdo), que é fácil de ajustar no
## editor. Quando a cena abre, `pixelizar(raiz)` troca cada StyleBoxFlat por uma
## moldura desenhada pixel a pixel com essas cores, no pixel de arte do jogo (2 x 2
## px da tela, o mesmo do quadro):
##
##   contorno escuro de 1 pixel de arte, com a quina recortada;
##   a borda da cena (na espessura dela, arredondada para pixels de arte);
##   1 pixel de luz em cima e à esquerda e 1 de sombra embaixo e à direita
##   (no botão apertado, ao contrário: parece afundado);
##   o fundo.
##
## A imagem tem o tamanho de um tile (32 x 32) ou de alguns, e vira um
## StyleBoxTexture de 9 partes: as quinas ficam do tamanho certo e o resto estica,
## sem borrar (o controle com moldura usa filtro "nearest"). Caixa montada em
## código usa `aplicar()` (ou `moldura()`, sem StyleBoxFlat). Quando a arte final
## chegar, uma textura pronta pode substituir a gerada no mesmo StyleBoxTexture.

const PIXEL := 2  # pixel de arte, em px da tela
const TILE := 32
## Estilos de barra fina (trilho e preenchimento do volume): ficam lisos.
const ESTILOS_DE_BARRA := ["slider", "grabber_area", "grabber_area_highlight", "background", "fill"]

static var _texturas := {}
static var _tema_pronto := false


## Troca, em `raiz` e em tudo dentro dela, os StyleBoxFlat dos theme overrides por
## molduras pixel (e prepara o tema do projeto, uma vez).
static func pixelizar(raiz: Node) -> void:
	pixelizar_tema()
	if raiz is Control:
		_pixelizar_controle(raiz)
	for filho in raiz.find_children("*", "Control", true, false):
		_pixelizar_controle(filho)


## Os estilos do tema do projeto (botão padrão, dica do mouse) também viram pixel.
static func pixelizar_tema() -> void:
	if _tema_pronto:
		return
	_tema_pronto = true
	var tema := ThemeDB.get_project_theme()
	if tema != null:
		_pixelizar_um_tema(tema)


static func _pixelizar_um_tema(tema: Theme) -> void:
	if tema.has_meta("pixelizado"):
		return
	tema.set_meta("pixelizado", true)
	for tipo in tema.get_stylebox_type_list():
		for nome in tema.get_stylebox_list(tipo):
			var estilo := tema.get_stylebox(nome, tipo)
			if estilo is StyleBoxFlat and not nome in ESTILOS_DE_BARRA:
				tema.set_stylebox(nome, tipo, converter(estilo, nome == "pressed"))


## Põe em `controle` a moldura pixel de `estilo` (no theme override `parte`), sem
## filtro suave. Para as caixas montadas em código.
static func aplicar(controle: Control, parte: String, estilo: StyleBoxFlat) -> void:
	controle.add_theme_stylebox_override(parte, converter(estilo, parte == "pressed"))
	controle.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST


static func _pixelizar_controle(controle: Control) -> void:
	if controle.theme != null:
		_pixelizar_um_tema(controle.theme)
	# Sem filtro suave: com a janela menor que Full HD, a moldura esticada não
	# borra a beirada de 2 px. Só nos controles que desenham moldura (imagens de
	# fundo e retratos ficam como estão).
	if controle is BaseButton or controle is Panel or controle is PanelContainer or controle is LineEdit:
		controle.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	for propriedade in controle.get_property_list():
		var nome: String = propriedade.name
		if not nome.begins_with("theme_override_styles/"):
			continue
		var estilo = controle.get(nome)
		var parte := nome.trim_prefix("theme_override_styles/")
		if estilo is StyleBoxFlat and not parte in ESTILOS_DE_BARRA:
			controle.set(nome, converter(estilo, parte == "pressed"))
			controle.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST


## A moldura pixel que corresponde a um StyleBoxFlat (as margens do conteúdo dele
## continuam valendo). A imagem fica guardada por cor; o StyleBoxTexture é novo.
static func converter(estilo: StyleBoxFlat, afundado := false) -> StyleBoxTexture:
	var larguras := Vector4i(estilo.border_width_left, estilo.border_width_top, estilo.border_width_right, estilo.border_width_bottom)
	var tem_borda := larguras != Vector4i.ZERO
	return moldura(estilo.bg_color, estilo.border_color if tem_borda else Color(0, 0, 0, 0), larguras,
			-1 if afundado else 1, Vector4(estilo.content_margin_left, estilo.content_margin_top, estilo.content_margin_right, estilo.content_margin_bottom))


## Moldura pixel: `fundo`, `borda` (transparente = sem borda) com `larguras` em px
## (esquerda, cima, direita, baixo), `relevo` 1 (saltado), -1 (afundado) ou 0
## (liso). `margens` < 0 = as da própria moldura.
static func moldura(fundo: Color, borda := Color(0, 0, 0, 0), larguras := Vector4i.ZERO, relevo := 1,
		margens := Vector4(-1, -1, -1, -1)) -> StyleBoxTexture:
	var bordas := _bordas_em_pixels(borda, larguras)
	var chave := "%s|%s|%s|%d" % [fundo.to_html(), borda.to_html(), bordas, relevo]
	var textura: ImageTexture = _texturas.get(chave)
	if textura == null:
		textura = ImageTexture.create_from_image(_desenhar(fundo, borda, bordas, relevo))
		_texturas[chave] = textura
	var estilo := StyleBoxTexture.new()
	estilo.texture = textura
	var lados := [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]
	for i in 4:
		estilo.set_texture_margin(lados[i], (_moldura_em_pixels(bordas, i, relevo)) * PIXEL)
		if margens[i] >= 0.0:
			estilo.set_content_margin(lados[i], margens[i])
	return estilo


## Espessura da borda de cada lado, em pixels de arte (0 se não tem borda).
static func _bordas_em_pixels(borda: Color, larguras: Vector4i) -> Vector4i:
	if borda.a <= 0.0:
		return Vector4i.ZERO
	var r := Vector4i.ZERO
	for i in 4:
		r[i] = 0 if larguras[i] <= 0 else maxi(1, roundi(float(larguras[i]) / PIXEL))
	return r


## Pixels de arte da beirada até o fundo, num lado: contorno + borda + luz/sombra.
static func _moldura_em_pixels(bordas: Vector4i, lado: int, relevo: int) -> int:
	return 1 + bordas[lado] + (1 if relevo != 0 else 0)


static func _desenhar(fundo: Color, borda: Color, bordas: Vector4i, relevo: int) -> Image:
	var m := [0, 0, 0, 0]
	for i in 4:
		m[i] = _moldura_em_pixels(bordas, i, relevo)
	# Tamanho em pixels de arte: um tile (16 x 16) ou o múltiplo de tile que caiba.
	var lado_do_tile := TILE / PIXEL
	var largura := maxi(lado_do_tile, ceili(float(m[0] + m[2] + 2) / lado_do_tile) * lado_do_tile)
	var altura := maxi(lado_do_tile, ceili(float(m[1] + m[3] + 2) / lado_do_tile) * lado_do_tile)
	var img := Image.create(largura * PIXEL, altura * PIXEL, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var a := fundo.a
	var contorno := Color(fundo.darkened(0.75), a) if fundo.v > 0.2 else Color(0.02, 0.01, 0.06, a)
	var luz := Color(fundo.lightened(0.22), a)
	var sombra := Color(fundo.darkened(0.35), a)
	if relevo < 0:
		var troca := luz
		luz = sombra
		sombra = troca
	# contorno, sem os 4 pixels das quinas
	_retangulo(img, 0, 0, largura, altura, contorno)
	for canto in [Vector2i(0, 0), Vector2i(largura - 1, 0), Vector2i(0, altura - 1), Vector2i(largura - 1, altura - 1)]:
		_retangulo(img, canto.x, canto.y, 1, 1, Color(0, 0, 0, 0))
	# borda (cada lado na sua espessura)
	var x0 := 1
	var y0 := 1
	var x1 := largura - 1
	var y1 := altura - 1
	if bordas != Vector4i.ZERO:
		_retangulo(img, x0, y0, x1 - x0, y1 - y0, Color(borda, borda.a * a))
		x0 += bordas.x
		y0 += bordas.y
		x1 -= bordas.z
		y1 -= bordas.w
	# fundo com luz e sombra
	_retangulo(img, x0, y0, x1 - x0, y1 - y0, Color(fundo, a))
	if relevo != 0:
		_retangulo(img, x0, y0, x1 - x0, 1, luz)
		_retangulo(img, x0, y0, 1, y1 - y0, luz)
		_retangulo(img, x0, y1 - 1, x1 - x0, 1, sombra)
		_retangulo(img, x1 - 1, y0, 1, y1 - y0, sombra)
	return img


## Retângulo em pixels de arte.
static func _retangulo(img: Image, x: int, y: int, w: int, h: int, cor: Color) -> void:
	if w > 0 and h > 0:
		img.fill_rect(Rect2i(x * PIXEL, y * PIXEL, w * PIXEL, h * PIXEL), cor)
