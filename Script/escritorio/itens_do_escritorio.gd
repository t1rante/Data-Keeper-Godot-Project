extends Node2D
## Itens comprados para o escritório (tipo "escritorio" no catálogo): ainda sem
## arte, cada um é um bloco com o nome, no lugar dele sobre o fundo do escritório
## (assets/fundos/Escritorio_dentro2.png, 672x222).
##
## O fundo aparece em dois lugares: atrás das conversas, onde o Dialogic estica a
## imagem até cobrir a tela (dialogos.gd põe este nó lá), e na caminhada
## escritorio_2, um Sprite2D esticado (o nó está na cena). Este nó fica por cima
## do fundo e converte o lugar de cada item, em pixels da imagem, para onde a
## imagem está na tela.

const Jogo = preload("res://Script/jogo/jogo.gd")
const Catalogo = preload("res://Script/jogo/catalogo.gd")
const PixelArt = preload("res://Script/home/pixel_art.gd")

const FUNDO := "res://assets/fundos/Escritorio_dentro2.png"
## Lugares em pixels da imagem do escritório. Todos ficam na faixa que aparece nas
## conversas (x 139 a 533: o Dialogic corta as pontas) e acima dos retratos: as
## paredes dos dois lados da janela, o peitoril e as duas pontas da mesa.
const LUGARES_DO_ESCRITORIO := {
	"escritorio_parede": Rect2(150, 22, 74, 62),
	"escritorio_parede_dir": Rect2(416, 24, 48, 44),
	"escritorio_janela": Rect2(250, 76, 36, 20),
	"escritorio_mesa": Rect2(280, 92, 44, 22),
	"escritorio_mesa_dir": Rect2(404, 92, 46, 22),
}
## De trás para a frente.
const ORDEM := ["escritorio_parede", "escritorio_parede_dir", "escritorio_janela", "escritorio_mesa",
		"escritorio_mesa_dir"]

## O nó que mostra a imagem do escritório (na cena da caminhada).
@export var caminho_do_fundo: NodePath
## TextureRect (conversa) ou Sprite2D (caminhada).
var fundo: CanvasItem


func _ready() -> void:
	if fundo == null and not caminho_do_fundo.is_empty():
		fundo = get_node_or_null(caminho_do_fundo)
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST


## Põe os itens sobre `imagem` (o fundo do escritório numa conversa), uma vez só.
static func colocar(imagem: TextureRect) -> void:
	var pai := imagem.get_parent()
	if pai == null or pai.has_node("ItensDoEscritorio"):
		return
	var itens: Node2D = load("res://Script/escritorio/itens_do_escritorio.gd").new()
	itens.name = "ItensDoEscritorio"
	itens.fundo = imagem
	pai.add_child(itens)
	pai.move_child(itens, imagem.get_index() + 1)


func _process(_delta: float) -> void:
	queue_redraw()  # o fundo pode mudar de tamanho ou a câmera andar


func _draw() -> void:
	if not is_instance_valid(fundo):
		return
	for lugar in ORDEM:
		var id: String = Jogo.equipados.get(lugar, "")
		if id != "" and not Catalogo.item(id).is_empty():
			PixelArt.bloco_do_item(self, Catalogo.item(id), _na_tela(LUGARES_DO_ESCRITORIO[lugar]))


## Retângulo em pixels da imagem -> coordenadas deste nó.
func _na_tela(lugar: Rect2) -> Rect2:
	var a := _ponto(lugar.position)
	var b := _ponto(lugar.end)
	return Rect2(a, b - a)


func _ponto(p: Vector2) -> Vector2:
	var no_fundo := p
	if fundo is TextureRect:
		# STRETCH_KEEP_ASPECT_COVERED: escala que cobre o retângulo, centralizada.
		var imagem := fundo as TextureRect
		var tamanho := Vector2(imagem.texture.get_size())
		var escala := maxf(imagem.size.x / tamanho.x, imagem.size.y / tamanho.y)
		no_fundo = (imagem.size - tamanho * escala) / 2.0 + p * escala
	elif fundo is Sprite2D:
		var sprite := fundo as Sprite2D
		var tamanho := Vector2(sprite.texture.get_size())
		no_fundo = p + sprite.offset - (tamanho / 2.0 if sprite.centered else Vector2.ZERO)
	return get_global_transform().affine_inverse() * (fundo.get_global_transform() * no_fundo)
