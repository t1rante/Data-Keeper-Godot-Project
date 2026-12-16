extends RefCounted
## Exporta um diagrama do quadro como imagem PNG, inteiro e legível, sem depender
## do zoom nem da parte do quadro que está na tela: o diagrama é montado de novo
## (quadro.gd, montar_diagrama) num SubViewport do tamanho dele, mais uma margem.
## A imagem sai no dobro do quadro (cada pixel vira 2 x 2, sem borrar: os nomes de
## 24 px ficam com 48 px), ou em 1:1 se o dobro passar de LADO_MAXIMO. O fundo é o
## azul da planta, sem a grade.

const Quadro = preload("res://Script/quadro/quadro.gd")

const MARGEM := 64.0
const COR_DO_FUNDO := Color(0.114, 0.588, 0.996)
const LADO_MAXIMO := 8192  # px (o quadro tem 4400 x 2600 no máximo)


## Grava em `caminho` a imagem do diagrama `dados` (formato de estado_do_diagrama()).
## `arvore` é a árvore do jogo (o viewport precisa estar nela para desenhar).
## Devolve OK ou o erro. Use com await.
static func exportar(arvore: SceneTree, dados: Dictionary, caminho: String) -> Error:
	var imagem := await imagem_do_diagrama(arvore, dados)
	if imagem == null:
		return ERR_INVALID_DATA
	return imagem.save_png(caminho)


static func imagem_do_diagrama(arvore: SceneTree, dados: Dictionary) -> Image:
	var viewport := SubViewport.new()
	viewport.transparent_bg = false
	viewport.disable_3d = true
	viewport.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	viewport.size = Vector2i(16, 16)
	var fundo := ColorRect.new()
	fundo.color = COR_DO_FUNDO
	viewport.add_child(fundo)
	var diagrama := Node2D.new()
	viewport.add_child(diagrama)
	var linhas := Node2D.new()
	var pecas := Node2D.new()
	diagrama.add_child(linhas)
	diagrama.add_child(pecas)
	arvore.root.add_child(viewport)
	var por_id := Quadro.montar_diagrama(dados, pecas, linhas)
	if por_id.is_empty():
		viewport.queue_free()
		return null
	# A caixa de todos os blocos (as linhas e as caixas da cardinalidade ficam entre eles).
	var caixa := Rect2()
	for bloco in por_id.values():
		var area := Rect2(bloco.global_position - bloco.tamanho / 2, bloco.tamanho)
		caixa = area if caixa.size == Vector2.ZERO else caixa.merge(area)
	caixa = caixa.grow(MARGEM)
	var escala := 2.0 if maxf(caixa.size.x, caixa.size.y) * 2.0 <= LADO_MAXIMO else 1.0
	var tamanho := Vector2i((caixa.size * escala).ceil()).min(Vector2i(LADO_MAXIMO, LADO_MAXIMO))
	viewport.size = tamanho
	fundo.size = Vector2(tamanho)
	diagrama.scale = Vector2(escala, escala)
	diagrama.position = -caixa.position * escala
	# Alguns quadros: as linhas se ajustam aos blocos no _process e depois tudo desenha.
	for i in 3:
		await arvore.process_frame
	await RenderingServer.frame_post_draw
	var imagem := viewport.get_texture().get_image()
	viewport.queue_free()
	return imagem
