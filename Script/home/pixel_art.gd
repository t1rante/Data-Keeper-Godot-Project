extends RefCounted
## Pixel art desenhada em código: o coração do carinho. (O protagonista é o sprite da
## caminhada, com a skin por shader, e a Isha tem sprite próprio.) Cada desenho
## é uma lista de linhas; cada letra é a cor de um pixel e "." é transparente.

const TINTA := Color("1a1030")  # contorno

const CORACAO := [
	".11.11.",
	"1221221",
	"1222221",
	".12221.",
	"..121..",
	"...1...",
]
const PALETA_DO_CORACAO := {"1": Color("c0307f"), "2": Color("ff74d7")}


## Desenha `linhas` em `alvo` (um CanvasItem, dentro do _draw dele) a partir de
## `origem`, cada pixel com `escala` x `escala`.
static func desenhar(alvo: CanvasItem, linhas: Array, paleta: Dictionary, origem: Vector2, escala: float) -> void:
	for y in linhas.size():
		var linha: String = linhas[y]
		for x in linha.length():
			var cor = paleta.get(linha[x])
			if cor != null:
				alvo.draw_rect(Rect2(origem + Vector2(x, y) * escala, Vector2(escala, escala)), cor)


static func tamanho(linhas: Array, escala: float) -> Vector2:
	return Vector2(linhas[0].length(), linhas.size()) * escala


## Item comprado (ainda sem arte): bloco na cor do catálogo, com o nome escrito.
## Os itens do piso (`translucido`) deixam o chão aparecer. Usado no quarto
## (home.gd) e no escritório (itens_do_escritorio.gd).
static func bloco_do_item(tela: CanvasItem, item: Dictionary, onde: Rect2, translucido := false) -> void:
	var cor := Color(item.get("cor", "#b07cff"))
	if translucido:
		cor = Color(cor, 0.55)
	var borda := clampf(minf(onde.size.x, onde.size.y) / 24.0, 2.0, 5.0)
	tela.draw_rect(onde, cor)
	tela.draw_rect(Rect2(onde.position.x, onde.end.y - borda * 2, onde.size.x, borda * 2), Color(cor.darkened(0.3), cor.a))
	tela.draw_rect(onde, TINTA, false, borda)
	var fonte := ThemeDB.get_project_theme().default_font if ThemeDB.get_project_theme() else ThemeDB.fallback_font
	var tamanho := int(clampf(onde.size.y / 4.0, 12.0, 20.0))
	var texto := Color("1a1030") if cor.get_luminance() > 0.35 else Color("f2eeff")
	tela.draw_multiline_string(fonte, onde.position + Vector2(borda + 2, borda + tamanho + 2), str(item.nome),
			HORIZONTAL_ALIGNMENT_CENTER, onde.size.x - borda * 2 - 4, tamanho, -1, texto)
