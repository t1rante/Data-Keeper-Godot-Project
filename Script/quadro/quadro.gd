extends Node2D
## Quadro do minigame: o jogador monta o diagrama ER sobre a planta azul
## (Cenas/quadro/quadro.tscn). O quadro sempre começa vazio. Na borda direita há três
## menus, cada um com a sua aba [<], uma embaixo da outra: "Blocos" (post-its),
## "Palavras" (banco de palavras: os nomes dos blocos) e "Conversa" (o log da
## conversa com o cliente, para reler o pedido).
##
## A fase (gabarito, banco e conversa) é a do dia (Jogo.fase_atual), ou a de
## `fase`, se preenchida no Inspetor para testar o quadro sozinho (F6).
##
## Os menus laterais (UI/MenusLaterais, ver menu_lateral.gd) e os botões só
## aparecem quando a planta está na tela, ou seja, fora do diálogo do cliente.
## Falas por cima da planta (o tutorial, por exemplo) ligam `fala_por_cima`.
##
## Controles (também escritos no post-it de dicas, que a tecla H esconde):
##   clique num post-it ............. cria um bloco daquele tipo
##   arrastar um bloco .............. move o bloco
##   palavra do banco até um bloco .. dá o nome ao bloco (ninguém digita)
##   palavra do banco até uma linha . papel da entidade (linha entidade—losango)
##   clique no bloco ................ seleciona (borda amarela); selecionar um
##                                    segundo bloco liga os dois. Ligar de novo
##                                    uma entidade ao mesmo losango faz a segunda
##                                    linha do autorrelacionamento (no máximo 2)
##   bloco selecionado + tecla ...... Delete apaga; C chave, P chave parcial, D, M
##                                    (atributo), F (entidade/relacionamento),
##                                    T total/parcial e X exclusiva/compartilhada
##                                    (especialização) mudam o tipo
##   roda do mouse .................. zoom no ponto do mouse (o HUD não muda)
##   arrastar o fundo azul ........... move a vista (botão do meio: em qualquer lugar)
##   tecla 0 ......................... enquadra o diagrama todo
##
## Zoom e arrasto são de uma Camera2D (nó Camera): ela mexe na planta e no
## diagrama; o HUD (UI, um CanvasLayer: menus laterais e botões) fica do mesmo
## tamanho. A planta é desenhada por shader (planta.gdshader) e continua além da
## tela. As posições dos blocos (e do save) são do quadro, não da tela.
##   clique numa linha .............. seleciona; Delete apaga
##   clique direito numa linha ...... cardinalidade (1,1) -> (0,1) -> (1,N) -> (0,N)
##   duplo clique na caixa dela ..... menu radial com as quatro (menu_de_cardinalidade.gd)
##   Esc ou clique no vazio ......... desfaz a seleção
## Verificar abre a tela de verificação (Cenas/telas/tela_de_verificacao.tscn) por
## cima do quadro. Enquanto ela ou o diálogo do cliente está na tela, o quadro
## não responde. O diagrama fica em Jogo.diagrama a cada mudança: o save feito no
## menu de opções (botão Opções) guarda o quadro no meio da fase, e ao carregar
## esse save o quadro é remontado. ENTREGAR na verificação termina a fase.

## MER livre (mer_livre.gd, MerLivre.ativo): o mesmo quadro sem cliente, sem banco
## de palavras e sem Verificar. O jogador digita os nomes (o campo abre ao criar o
## bloco, ou com duplo clique ou Enter num bloco ou numa linha entidade—losango, para
## o papel), e os botões são Salvar, Exportar PNG, Exportar JSON e Sair. O diagrama
## vai para o MER livre, nunca para o save da história (Jogo.diagrama).

## Avisos para quem acompanha o jogador no quadro (o tutorial, por exemplo).
signal bloco_criado(bloco: Node2D)
signal bloco_nomeado(bloco: Node2D)
signal blocos_ligados(a: Node2D, b: Node2D)
## Uma tecla de marca (C, P, D, M, F, T, X) mudou o bloco; `marca` é o nome dela em bloco.gd.
signal bloco_marcado(bloco: Node2D, marca: String)
## O clique direito trocou a cardinalidade de uma linha.
signal cardinalidade_trocada(linha: Line2D)
## O jogador acabou de escolher a cardinalidade de uma linha: um clique na caixa
## que não virou duplo clique (avisa depois de ESPERA_DO_DUPLO_CLIQUE), o clique
## direito, ou uma escolha no menu radial (mesmo igual à de antes), já com o menu
## fechado. O menu fechado sem escolha não avisa. É o que o tutorial da Ana espera
## (o cardinalidade_trocada sai na hora, a cada troca, inclusive a desfeita).
signal cardinalidade_definida(linha: Line2D)
## Uma palavra virou o papel de uma linha (entidade—losango).
signal papel_definido(linha: Line2D)
signal verificado(resultado: Dictionary)

const Verificador = preload("res://Script/correcao/verificador.gd")
const Jogo = preload("res://Script/jogo/jogo.gd")
const Fases = preload("res://Script/jogo/fases.gd")
const Fluxo = preload("res://Script/jogo/fluxo.gd")
const MENU_DE_OPCOES = preload("res://Cenas/ui/menu_de_opcoes.tscn")
const TutorialDoQuadro = preload("res://Script/quadro/tutorial_do_quadro.gd")
const Musica = preload("res://Script/jogo/musica.gd")
const Molduras = preload("res://Script/jogo/molduras.gd")
const MerLivre = preload("res://Script/jogo/mer_livre.gd")
const MenuDeCardinalidade = preload("res://Script/quadro/menu_de_cardinalidade.gd")
## Dicas do MER livre no lugar das do banco de palavras.
const DICAS_DE_DIGITAR := ["• [b]Duplo clique[/b] ou [b]Enter[/b] no bloco: escreve o nome",
		"• Na linha entidade—losango, o mesmo escreve o [b]papel[/b]"]
const SEGUNDOS_DO_AVISO := 4.0
## Quanto o quadro espera, depois de um clique na caixa da cardinalidade, para ver
## se ele vira duplo clique (menu radial) antes de avisar cardinalidade_definida.
const ESPERA_DO_DUPLO_CLIQUE := 0.5

const CENAS_DOS_BLOCOS := {
	"entidades": preload("res://Cenas/quadro/blocos/entidade.tscn"),
	"relacionamentos": preload("res://Cenas/quadro/blocos/relacionamento.tscn"),
	"atributos": preload("res://Cenas/quadro/blocos/atributo.tscn"),
	"especializacoes": preload("res://Cenas/quadro/blocos/especializacao.tscn"),
	"unioes": preload("res://Cenas/quadro/blocos/uniao.tscn"),
	"agregacoes": preload("res://Cenas/quadro/blocos/agregacao.tscn"),
}
const PREFIXOS_DOS_IDS := {
	"entidades": "Entidade_",
	"relacionamentos": "Relacionamento_",
	"atributos": "Atributo_",
	"especializacoes": "Especializacao_",
	"unioes": "Uniao_",
	"agregacoes": "Agregacao_",
}
const CENA_LINHA = preload("res://Cenas/quadro/linha.tscn")
const TELA_DE_VERIFICACAO = preload("res://Cenas/telas/tela_de_verificacao.tscn")

## Parte da tela onde os blocos novos aparecem, com todos os menus fechados (a
## faixa da direita fica livre para as abas). Menus abertos tiram a parte deles.
const AREA_DA_PLANTA := Rect2(32, 32, 1856, 1016)
## Até onde o quadro vai (posições do quadro): os blocos e a vista ficam aqui dentro.
const LIMITES_DO_QUADRO := Rect2(-1624, -976, 4400, 2600)
const ZOOM_MINIMO := 0.35
const ZOOM_MAXIMO := 2.0
## Cada passo da roda do mouse multiplica (ou divide) o zoom por isto.
const PASSO_DO_ZOOM := 1.12
## Distância mínima entre um bloco e um menu lateral aberto.
const FOLGA_DOS_MENUS := 32.0
## Blocos novos vão para o primeiro espaço livre da planta, procurando a partir
## do canto de cima à direita, em colunas desta largura e altura (em tiles de 32).
const GRADE_DE_CRIACAO := Vector2(192, 128)
## Quanto o mouse precisa andar, com o botão apertado, para virar arrasto.
const LIMIAR_DE_ARRASTO := 8.0

## Tecla -> marca que ela liga/desliga no bloco selecionado (ver bloco.gd).
const TECLAS_DAS_MARCAS := {KEY_C: "chave", KEY_P: "parcial", KEY_D: "derivado", KEY_M: "multivalorado",
		KEY_F: "fraca", KEY_T: "completude", KEY_X: "disjuncao"}
## Linhas entre a mesma entidade e o mesmo losango: 2 no autorrelacionamento.
const MAXIMO_DE_LINHAS_ENTRE_DOIS := 2
## A pixel art é feita em tiles de 32x32 e os blocos têm tamanho múltiplo de 32:
## o canto de cima à esquerda de cada bloco encaixa na grade da planta.
const TILE := 32.0
## Linhas do post-it de dicas: [texto, o que precisa já ter sido ensinado ("" =
## desde o dia 1)]. Como os post-its, a dica de um conceito só aparece a partir do
## dia em que a Ana o ensina (Fases.BLOCO_ENSINADO_EM e CONCEITO_ENSINADO_EM).
const DICAS := [
	["[b]DICAS[/b]  [color=#8a7443](H esconde · roda rola)[/color]", ""],
	["• [b]Post-it[/b] cria · [b]arrastar[/b] move", ""],
	["• [b]Palavras[/b]: arraste até o bloco", ""],
	["• Palavra na linha entidade—losango: o [b]papel[/b]", "papel"],
	["• [b]Clique[/b] seleciona; dois se ligam", ""],
	["• Ligar de novo a entidade ao losango: [b]autorrelacionamento[/b]", "papel"],
	["• [b]Roda[/b] zoom · [b]arrastar o fundo[/b] move · [b]0[/b] enquadra", ""],
	["[b]Bloco selecionado[/b]", ""],
	["• [b]Del[/b] apaga · [b]Esc[/b] desmarca", ""],
	["• [b]C[/b] chave", ""],
	["• [b]P[/b] chave parcial (entidade fraca)", "fraca"],
	["• [b]P[/b] também na agregação identificada pelas entidades", "chave_da_agregacao"],
	["• [b]D[/b] derivado · [b]M[/b] multivalorado", "atributos_especiais"],
	["• [b]F[/b] entidade fraca / identificador", "fraca"],
	["• [b]T[/b] total/parcial · [b]X[/b] exclusiva/compartilhada (triângulo)", "especializacoes"],
	["[b]Linhas[/b]", ""],
	["• Clique seleciona · [b]Del[/b] apaga", ""],
	["• Clique na caixa ou botão direito: troca o máximo (1 ou N)", "-minimo"],
	["• Clique na caixa ou botão direito: (1,1) (0,1) (1,N) (0,N) = (mínimo, máximo)", "minimo"],
	["• [b]Duplo clique[/b] na caixa: escolha num menu", ""],
]

## Post-it (nome do nó em %PostIts) -> tipo de bloco que ele cria.
const POST_ITS := {"Entidade": "entidades", "Relacionamento": "relacionamentos", "Atributo": "atributos",
		"Especializacao": "especializacoes", "Uniao": "unioes", "Agregacao": "agregacoes"}

## Fase deste quadro (pasta em fases/); vazio = a do dia (Jogo.fase_atual).
@export var fase := ""
## Força o tutorial da fase ao abrir o quadro (para testar no editor). No jogo, o
## tutorial começa sozinho no dia em que a fase tem tutorial.dtl (Jogo.tutorial_pendente).
@export var com_tutorial := false

## Uma fala está na tela, mas a planta continua à mostra (menus visíveis).
var fala_por_cima := false

var _arquivos: Dictionary  # a fase: nome, conversa, gabarito, palavras (fases.gd)
var _ultimo_resultado := {}
var _pecas: Node2D
var _linhas: Node2D
var _interface: CanvasLayer
var _menus: Control
var _dicas_abertas: Control
var _dicas_fechadas: Control
var _banco: Control
var _tela_de_verificacao: CanvasLayer = null
var _alvo_da_palavra: Node2D = null  # bloco ou linha que vai receber a palavra
var _linha_em_foco: Line2D = null  # linha embaixo do mouse (a caixa da cardinalidade acende)

var contadores := {}  # tipo -> último número usado nos ids
var selecionado: Node2D = null
var linha_selecionada: Line2D = null

# Clique em andamento sobre um bloco.
var _alvo_do_clique: Node2D = null
var _menu_de_cardinalidade: CanvasLayer = null  # menu radial aberto (duplo clique na caixa)
## O último clique na caixa da cardinalidade: {linha, antes}. O duplo clique desfaz
## esse primeiro clique (que já tinha trocado o número) e abre o menu radial.
var _troca_do_clique := {}
## Conta os cliques na caixa: um aviso de cardinalidade_definida que ficou para
## depois só sai se nenhum clique novo (nem o menu) veio antes dele.
var _cliques_na_caixa := 0
var _escolha_do_menu: Line2D = null  # linha escolhida no menu radial que ainda está fechando
var _editor_de_nome: LineEdit = null  # MER livre: o campo onde o jogador digita o nome
var _alvo_do_editor: Node2D = null
var _aviso: Label = null  # MER livre: mensagem curta (salvo, exportado...)
var _tempo_do_aviso := 0.0
var _inicio_do_clique := Vector2.ZERO
var _deslocamento := Vector2.ZERO
var _arrastando := false

# Vista: câmera e arrasto do fundo em andamento.
var _camera: Camera2D
var _movendo_vista := false
var _vista_no_inicio := Vector2.ZERO   # posição da câmera quando o arrasto começou
var _tela_no_inicio := Vector2.ZERO    # posição do mouse (tela) quando o arrasto começou


func _ready():
	if not has_node("Diagrama"):
		# Este script só funciona como raiz de Cenas/quadro/quadro.tscn. Se ele for
		# carregado em outro lugar (como o antigo autoload "GameManager"), fica
		# parado em vez de quebrar o jogo.
		push_warning("quadro.gd é o script do quadro (Cenas/quadro/quadro.tscn); remova o autoload GameManager em Projeto > Configurações do Projeto > Globais > Autoload.")
		set_process(false)
		set_process_unhandled_input(false)
		return

	Molduras.pixelizar(self)  # molduras dos menus em pixel art (molduras.gd)
	_pecas = $Diagrama/Pecas
	_linhas = $Diagrama/Linhas
	_interface = $UI
	_menus = %MenusLaterais
	_dicas_abertas = %DicasAbertas
	_dicas_fechadas = %DicasFechadas
	_banco = %BancoDePalavras
	_camera = $Camera
	vista_padrao()
	if MerLivre.ativo:
		_preparar_mer_livre()
	else:
		if fase != "":
			Jogo.fase_atual = fase
		elif Jogo.fase_atual == "":
			Jogo.fase_atual = Jogo.fase_do_dia()
		_arquivos = Fases.dados(Jogo.fase_atual)
		_banco.carregar(_arquivos.palavras, _arquivos.gabarito)
		%LogDaConversa.carregar(_arquivos.conversa)
	Dialogic.timeline_ended.connect(_ao_terminar_conversa)
	_banco.palavra_arrastada.connect(_ao_arrastar_palavra)
	_banco.palavra_solta.connect(_ao_soltar_palavra)

	# O quadro começa vazio, mesmo que alguém deixe blocos na cena pelo editor, ou
	# com o diagrama do save feito no meio desta fase.
	for filho in _pecas.get_children() + _linhas.get_children():
		filho.free()
	var inicial: Dictionary = MerLivre.diagrama_atual if MerLivre.ativo else Jogo.diagrama
	if not inicial.is_empty():
		carregar_diagrama(inicial)
	_diagrama_mudou()

	for post_it in %PostIts.get_children():
		post_it.pivot_offset = post_it.size / 2
		post_it.mouse_entered.connect(func(): post_it.scale = Vector2.ONE if post_it.disabled else Vector2(1.05, 1.05))
		post_it.mouse_exited.connect(func(): post_it.scale = Vector2.ONE)
	_travar_post_its()
	_escrever_dicas()
	_atualizar_interface()
	if not MerLivre.ativo and (com_tutorial or Jogo.tutorial_pendente):
		Jogo.tutorial_pendente = false
		comecar_tutorial()
	if not _dialogo_ativo():
		Musica.tocar(Musica.MENU)  # por enquanto, a mesma música do menu enquanto monta o MER


func _process(delta):
	_atualizar_interface()
	if _aviso and _tempo_do_aviso > 0.0:
		_tempo_do_aviso -= delta
		_aviso.visible = _tempo_do_aviso > 0.0


func _exit_tree():
	Input.set_default_cursor_shape(Input.CURSOR_ARROW)


## MER livre: fechar a janela do jogo salva o MER (como o botão Sair).
func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and MerLivre.ativo:
		_fechar_editor(true)
		MerLivre.salvar_atual(estado_do_diagrama())


# --- Post-its e botões (sinais ligados na cena) -----------------------------------

func criar_bloco(tipo: String):
	if _bloqueado() or not Fases.bloco_liberado(tipo, _arquivos.id):
		return
	var bloco = CENAS_DOS_BLOCOS[tipo].instantiate()
	bloco.id_objeto = _novo_id(tipo)
	var lugar := _no_tile(_lugar_livre(bloco.tamanho), bloco.tamanho)
	_pecas.add_child(bloco)
	bloco.global_position = lugar
	bloco.alterado.connect(_diagrama_mudou)
	_diagrama_mudou()
	bloco_criado.emit(bloco)
	if MerLivre.ativo and bloco.aceita_nome():
		editar_nome.call_deferred(bloco)


## O post-it de dicas só com o que a fase já ensinou (DICAS). "-conceito" = só
## antes do dia que o ensina (a versão simples daquela dica).
func _escrever_dicas() -> void:
	var linhas := []
	for dica in DICAS:
		var conceito: String = dica[1]
		var antes := conceito.begins_with("-")
		var liberado := conceito == "" or Fases.bloco_liberado(conceito.trim_prefix("-"), _arquivos.id)
		if liberado != antes:
			linhas.append(dica[0])
	if MerLivre.ativo:  # sem banco de palavras: digita
		linhas = linhas.filter(func(linha): return not "Palavra" in linha)
		for i in DICAS_DE_DIGITAR.size():
			linhas.insert(2 + i, DICAS_DE_DIGITAR[i])
	%DicasAbertas.get_node("Texto").text = "\n".join(linhas)


## Post-its de conceito que a fase ainda não ensinou ficam cinza, com cadeado, e
## não criam bloco (Fases.BLOCO_ENSINADO_EM). O tooltip diz o dia em que libera.
func _travar_post_its() -> void:
	for nome in POST_ITS:
		var post_it: TextureButton = %PostIts.get_node_or_null(nome)
		if post_it == null:
			continue
		var tipo: String = POST_ITS[nome]
		var liberado := Fases.bloco_liberado(tipo, _arquivos.id)
		post_it.disabled = not liberado
		post_it.modulate = Color.WHITE if liberado else Color(0.5, 0.52, 0.6, 0.9)
		post_it.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if liberado else Control.CURSOR_FORBIDDEN
		if not post_it.has_meta("dica"):
			post_it.set_meta("dica", post_it.tooltip_text)
		post_it.tooltip_text = post_it.get_meta("dica") if liberado \
				else "Travado: a Ana ensina isso no dia %d." % Fases.dia_que_ensina(tipo)
		var cadeado := post_it.get_node_or_null("Cadeado")
		if cadeado:
			cadeado.visible = not liberado


## Corrige o diagrama e abre a tela de verificação por cima do quadro.
func verificar_vitoria():
	if _bloqueado():
		return
	_diagrama_mudou()
	var resultado := Verificador.avaliar_arquivo(estado_do_diagrama(), _arquivos.gabarito)
	print(Verificador.relatorio(resultado))
	_selecionar_bloco(null)
	_selecionar_linha(null)
	Input.set_default_cursor_shape(Input.CURSOR_ARROW)
	_tela_de_verificacao = TELA_DE_VERIFICACAO.instantiate()
	add_child(_tela_de_verificacao)
	_tela_de_verificacao.voltar.connect(_fechar_verificacao)
	_tela_de_verificacao.entregar.connect(_entregar)
	_ultimo_resultado = resultado
	var pagamento := Jogo.pagamento(_arquivos.id, resultado.get("porcentagem", 0.0))
	_tela_de_verificacao.mostrar(resultado, Jogo.reais(pagamento))
	verificado.emit(resultado)


func _fechar_verificacao():
	if _tela_de_verificacao:
		_tela_de_verificacao.queue_free()
		_tela_de_verificacao = null


func alternar_dicas():
	_dicas_abertas.visible = not _dicas_abertas.visible
	_dicas_fechadas.visible = not _dicas_abertas.visible


## Começa o tutorial da fase (fases/<id>/tutorial.dtl) depois da conversa com o
## cliente, se ela ainda estiver na tela. Fase sem tutorial usa o do dia 1.
func comecar_tutorial():
	var caminho: String = _arquivos.tutorial if _arquivos.tutorial != "" else Fases.dados(Fases.ORDEM[0]).tutorial
	if caminho == "":
		return
	var tutorial := TutorialDoQuadro.new()
	add_child(tutorial)
	tutorial.comecar(self, caminho)


## A conversa do dia acabou: o log passa a mostrar o que foi dito, e a música
## começa (por enquanto, a mesma do menu) enquanto o jogador monta o MER.
func _ao_terminar_conversa():
	if MerLivre.ativo:
		return
	%LogDaConversa.carregar(_arquivos.conversa)
	Musica.tocar(Musica.MENU)


## Menus e botões só aparecem com a planta na tela (o diálogo cobre a planta).
func _atualizar_interface():
	var mostrar := not _dialogo_ativo() or fala_por_cima
	if _interface.visible != mostrar:
		_interface.visible = mostrar


## ENTREGAR na tela de verificação: o cliente paga pela nota e o dia de trabalho acaba.
func _entregar() -> void:
	Fluxo.entregar_fase(_ultimo_resultado.get("porcentagem", 0.0))


## Botão Opções: menu de pausa com Salvar (o save guarda o quadro como está).
func abrir_opcoes() -> void:
	if _bloqueado() or has_node("MenuDeOpcoes"):
		return
	_selecionar_bloco(null)
	_selecionar_linha(null)
	var menu := MENU_DE_OPCOES.instantiate()
	menu.name = "MenuDeOpcoes"
	menu.lugar_do_save = "quadro"
	add_child(menu)


# --- Mouse e teclado no quadro -----------------------------------------------------

func _unhandled_input(event: InputEvent):
	if _bloqueado():
		return
	if _editor_de_nome and event is InputEventMouseButton and event.pressed:
		_fechar_editor(true)  # clicar fora do campo confirma o nome
		get_viewport().set_input_as_handled()
		return
	if event is InputEventMouse:
		var ponto: Vector2 = get_canvas_transform().affine_inverse() * event.position
		var duplo_clique: bool = event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT \
				and event.pressed and event.double_click
		if duplo_clique and _bloco_em(ponto) == null:
			# Duplo clique na caixa da cardinalidade: o menu radial com as quatro.
			var na_caixa := _linha_em(ponto)
			if na_caixa and na_caixa.no_rotulo(ponto) and na_caixa.tem_cardinalidade():
				_desfazer_o_clique_na_caixa(na_caixa)
				abrir_menu_de_cardinalidade(na_caixa)
				return
		if MerLivre.ativo and duplo_clique:
			# Duplo clique escreve o nome do bloco ou o papel da linha (fora da caixa
			# da cardinalidade, que abre o menu radial).
			var alvo: Node2D = _bloco_em(ponto)
			if alvo == null:
				var linha := _linha_em(ponto)
				alvo = linha if linha and not linha.no_rotulo(ponto) else null
			if alvo:
				editar_nome(alvo)
				return
		if event is InputEventMouseButton:
			match event.button_index:
				MOUSE_BUTTON_LEFT:
					if event.pressed:
						_apertar(ponto, event.position)
					else:
						_soltar()
				MOUSE_BUTTON_RIGHT:
					if event.pressed:
						_clique_direito(ponto, event.shift_pressed)
				MOUSE_BUTTON_MIDDLE:
					if event.pressed:
						_comecar_a_mover_a_vista(event.position)
					else:
						_parar_de_mover_a_vista()
				MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN:
					if event.pressed:
						var passos: float = event.factor if event.factor > 0.0 else 1.0
						var fator := pow(PASSO_DO_ZOOM, passos)
						dar_zoom(fator if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / fator, event.position)
		elif event is InputEventMouseMotion:
			if _movendo_vista:
				_mover_a_vista_ate(event.position)
			else:
				_mover(ponto)
	elif event is InputEventPanGesture:  # touchpad: dois dedos arrastam
		mover_vista(-event.delta * 12.0)
	elif event is InputEventMagnifyGesture:  # touchpad: pinça dá zoom
		dar_zoom(event.factor, event.position)
	elif event is InputEventKey and event.pressed and not event.echo:
		_tecla(event.keycode)


func _apertar(ponto: Vector2, na_tela: Vector2):
	var bloco := _bloco_em(ponto)
	if bloco:
		_alvo_do_clique = bloco
		_inicio_do_clique = ponto
		_deslocamento = bloco.global_position - ponto
		_arrastando = false
		return

	var linha := _linha_em(ponto)
	_selecionar_bloco(null)
	_selecionar_linha(linha)  # clique no vazio desmarca tudo
	_troca_do_clique = {}
	var antes: String = linha.cardinalidade if linha else ""
	if linha and linha.no_rotulo(ponto) and linha.alternar_cardinalidade():
		_troca_do_clique = {"linha": linha, "antes": antes}
		_diagrama_mudou()  # clique na caixa da cardinalidade troca o número
		cardinalidade_trocada.emit(linha)
		_cliques_na_caixa += 1
		get_tree().create_timer(ESPERA_DO_DUPLO_CLIQUE).timeout.connect(
				_avisar_cardinalidade_definida.bind(linha, _cliques_na_caixa))
	if linha == null:
		_comecar_a_mover_a_vista(na_tela)  # segurar no fundo azul arrasta a vista


func _mover(ponto: Vector2):
	if _alvo_do_clique == null:
		_atualizar_cursor(ponto)
		return
	if not _arrastando and ponto.distance_to(_inicio_do_clique) > LIMIAR_DE_ARRASTO:
		_arrastando = true
		_alvo_do_clique.move_to_front()
	if _arrastando:
		var bloco := _alvo_do_clique
		bloco.global_position = _no_tile(_dentro_da_area(ponto + _deslocamento, bloco), bloco.tamanho)


func _soltar():
	_parar_de_mover_a_vista()
	var bloco := _alvo_do_clique
	if bloco == null:
		return
	_alvo_do_clique = null
	if _arrastando:
		_arrastando = false
		_diagrama_mudou()
	else:
		_clicar_no_bloco(bloco)


## Seleciona o bloco; se já havia outro selecionado, liga os dois.
func _clicar_no_bloco(bloco: Node2D):
	_selecionar_linha(null)
	if selecionado == null:
		_selecionar_bloco(bloco)
	elif selecionado == bloco:
		_selecionar_bloco(null)
	else:
		var primeiro := selecionado
		_selecionar_bloco(null)
		_ligar(primeiro, bloco)


func _clique_direito(ponto: Vector2, para_tras := false):
	if _bloco_em(ponto):
		return
	var linha := _linha_em(ponto)
	if linha and linha.alternar_cardinalidade(-1 if para_tras else 1):
		_diagrama_mudou()
		cardinalidade_trocada.emit(linha)
		cardinalidade_definida.emit(linha)


func _tecla(tecla: Key):
	match tecla:
		KEY_ESCAPE:
			_selecionar_bloco(null)
			_selecionar_linha(null)
		KEY_H:
			alternar_dicas()
		KEY_0, KEY_KP_0:
			enquadrar()
		KEY_DELETE, KEY_BACKSPACE:
			_apagar_selecao()
		KEY_ENTER, KEY_KP_ENTER, KEY_F2:
			if MerLivre.ativo:
				editar_nome(selecionado if selecionado else linha_selecionada)
		_:
			if tecla in TECLAS_DAS_MARCAS and selecionado and selecionado.alternar_marca(TECLAS_DAS_MARCAS[tecla]):
				_diagrama_mudou()
				bloco_marcado.emit(selecionado, TECLAS_DAS_MARCAS[tecla])


func _atualizar_cursor(ponto: Vector2):
	var cursor := Input.CURSOR_ARROW
	var linha: Line2D = null
	if _bloco_em(ponto):
		cursor = Input.CURSOR_POINTING_HAND
	else:
		linha = _linha_em(ponto)
		if linha:
			cursor = Input.CURSOR_POINTING_HAND
	_focar_linha(linha)
	Input.set_default_cursor_shape(cursor)


## A caixa da cardinalidade da linha embaixo do mouse acende (dá para clicar nela).
func _focar_linha(linha: Line2D) -> void:
	if linha == _linha_em_foco:
		return
	if is_instance_valid(_linha_em_foco):
		_linha_em_foco.em_foco = false
	_linha_em_foco = linha
	if linha:
		linha.em_foco = true


# --- Ações ------------------------------------------------------------------------

## Liga os dois blocos. Se já estavam ligados, seleciona a linha; a não ser
## que sejam uma entidade e um relacionamento com uma linha só: aí faz a
## segunda, a do autorrelacionamento (funcionário supervisiona funcionário).
func _ligar(a: Node2D, b: Node2D):
	var existentes := _linhas_vivas().filter(func(l): return l.liga(a, b))
	var tipos := [a.tipo_objeto, b.tipo_objeto]
	var autorrelacionamento := "entidades" in tipos and "relacionamentos" in tipos
	if not existentes.is_empty() and not (autorrelacionamento and existentes.size() < MAXIMO_DE_LINHAS_ENTRE_DOIS):
		_selecionar_linha(existentes[0])  # já estavam ligados
		return
	var nova_linha = CENA_LINHA.instantiate()
	_linhas.add_child(nova_linha)
	nova_linha.definir_alvos(a, b)
	_diagrama_mudou()
	blocos_ligados.emit(a, b)


func _apagar_selecao():
	if selecionado:
		var bloco := selecionado
		_selecionar_bloco(null)
		for linha in _linhas_vivas():
			if linha.target1 == bloco or linha.target2 == bloco:
				linha.queue_free()
		bloco.queue_free()
		_diagrama_mudou()
	elif linha_selecionada:
		var linha := linha_selecionada
		_selecionar_linha(null)
		linha.queue_free()
		_diagrama_mudou()


func _selecionar_bloco(bloco: Node2D):
	if is_instance_valid(selecionado):
		selecionado.selecionado = false
	selecionado = bloco
	if bloco:
		bloco.selecionado = true


func _selecionar_linha(linha: Line2D):
	if is_instance_valid(linha_selecionada):
		linha_selecionada.selecionada = false
	linha_selecionada = linha
	if linha:
		linha.selecionada = true


# --- Banco de palavras ------------------------------------------------------------

## Destaca (em rosa) o bloco ou a linha que vai receber a palavra.
func _ao_arrastar_palavra(_palavra: String, posicao: Vector2):
	_marcar_alvo(_alvo_da_palavra_em(_no_quadro(posicao)))


func _ao_soltar_palavra(palavra: String, posicao: Vector2):
	_marcar_alvo(null)
	var alvo := _alvo_da_palavra_em(_no_quadro(posicao))
	if alvo == null or _bloqueado():
		return
	if alvo is Line2D:
		alvo.definir_papel(palavra)
		_diagrama_mudou()
		papel_definido.emit(alvo)
	else:
		alvo.definir_nome(palavra)  # o bloco avisa (alterado) e o save é gravado
		bloco_nomeado.emit(alvo)


## Quem recebe a palavra solta neste ponto: o bloco que tem nome (o triângulo e
## a união não têm) ou, fora dos blocos, a linha entidade—relacionamento (papel).
func _alvo_da_palavra_em(ponto: Vector2) -> Node2D:
	var bloco := _bloco_em(ponto)
	if bloco:
		return bloco if bloco.aceita_nome() else null
	var linha := _linha_em(ponto)
	return linha if linha and linha.aceita_papel() else null


func _marcar_alvo(alvo: Node2D):
	if is_instance_valid(_alvo_da_palavra):
		_alvo_da_palavra.alvo = false
	_alvo_da_palavra = alvo
	if alvo:
		alvo.alvo = true


## Posição na tela (eventos de mouse da interface) -> posição no quadro.
func _no_quadro(posicao_na_tela: Vector2) -> Vector2:
	return get_canvas_transform().affine_inverse() * posicao_na_tela


# --- Consultas ----------------------------------------------------------------------

func _dialogo_ativo() -> bool:
	return Dialogic.current_timeline != null


## O quadro não responde com o diálogo, a tela de verificação, o menu de opções ou o
## menu radial da cardinalidade na frente.
func _bloqueado() -> bool:
	return _dialogo_ativo() or _tela_de_verificacao != null or has_node("MenuDeOpcoes") \
			or is_instance_valid(_menu_de_cardinalidade)


# --- Menu radial da cardinalidade (menu_de_cardinalidade.gd) ---------------------------

## Abre o menu radial em volta da caixa da cardinalidade de `linha`.
func abrir_menu_de_cardinalidade(linha: Line2D) -> void:
	if _bloqueado() or linha == null or not linha.tem_cardinalidade():
		return
	_selecionar_bloco(null)
	_selecionar_linha(linha)
	_cliques_na_caixa += 1  # o clique de antes não avisa mais: quem avisa é o menu
	_escolha_do_menu = null
	var menu: CanvasLayer = MenuDeCardinalidade.new()
	menu.name = "MenuDeCardinalidade"
	add_child(menu)
	menu.abrir(linha.caixa_na_tela(), linha.cardinalidade)
	menu.escolhida.connect(_escolher_cardinalidade.bind(linha))
	menu.fechado.connect(_ao_fechar_o_menu)
	_menu_de_cardinalidade = menu
	Input.set_default_cursor_shape(Input.CURSOR_ARROW)


func _escolher_cardinalidade(cardinalidade: String, linha: Line2D) -> void:
	if not is_instance_valid(linha):
		return
	_escolha_do_menu = linha
	linha.pulsar_caixa()
	if cardinalidade == linha.cardinalidade:
		return
	linha.definir_cardinalidade(cardinalidade)
	_diagrama_mudou()
	cardinalidade_trocada.emit(linha)


## O menu terminou de fechar: com escolha, a cardinalidade está definida.
func _ao_fechar_o_menu() -> void:
	var linha := _escolha_do_menu
	_escolha_do_menu = null
	if is_instance_valid(linha):
		cardinalidade_definida.emit(linha)


## Um clique na caixa que não virou duplo clique: avisa (se nada veio depois dele).
func _avisar_cardinalidade_definida(linha: Line2D, clique: int) -> void:
	if clique == _cliques_na_caixa and is_instance_valid(linha) and not is_instance_valid(_menu_de_cardinalidade):
		cardinalidade_definida.emit(linha)


## O primeiro clique do duplo clique já tinha trocado o número: volta ao de antes.
func _desfazer_o_clique_na_caixa(linha: Line2D) -> void:
	if _troca_do_clique.get("linha") == linha:
		linha.definir_cardinalidade(_troca_do_clique.antes)
		_diagrama_mudou()
		cardinalidade_trocada.emit(linha)
	_troca_do_clique = {}


func _blocos_vivos() -> Array:
	return _pecas.get_children().filter(func(b): return not b.is_queued_for_deletion())


func _linhas_vivas() -> Array:
	return _linhas.get_children().filter(func(l):
		return not l.is_queued_for_deletion() \
				and is_instance_valid(l.target1) and not l.target1.is_queued_for_deletion() \
				and is_instance_valid(l.target2) and not l.target2.is_queued_for_deletion())


## Bloco mais de cima que contém o ponto.
func _bloco_em(ponto: Vector2) -> Node2D:
	var blocos := _blocos_vivos()
	blocos.reverse()
	for bloco in blocos:
		if bloco.contem(ponto):
			return bloco
	return null


## Linha no ponto. A caixa da cardinalidade vem antes do traço: perto de uma
## entidade passam várias linhas, e a caixa clicada é a da linha certa.
func _linha_em(ponto: Vector2) -> Line2D:
	var linhas := _linhas_vivas()
	for linha in linhas:
		if linha.no_rotulo(ponto):
			return linha
	for linha in linhas:
		if linha.perto(ponto):
			return linha
	return null


## Parte do quadro que está à vista e livre para blocos novos (em posições do
## quadro): a área da tela menos os menus abertos, passada pelo zoom e pelo arrasto.
func area_dos_blocos() -> Rect2:
	var na_tela := _area_livre_na_tela()
	var inversa := get_canvas_transform().affine_inverse()
	var inicio: Vector2 = inversa * na_tela.position
	var fim: Vector2 = inversa * na_tela.end
	return Rect2(inicio, fim - inicio)


## A área da tela menos os menus laterais abertos.
func _area_livre_na_tela() -> Rect2:
	var area := AREA_DA_PLANTA
	for menu in _menus.get_children():
		var coberta: Rect2 = menu.area_ocupada()
		if not coberta.has_area():
			continue
		var fim := area.end
		if menu.lado == MenuLateral.Lado.DIREITA:
			fim.x = minf(fim.x, coberta.position.x - FOLGA_DOS_MENUS)
		else:
			area.position.x = maxf(area.position.x, coberta.end.x + FOLGA_DOS_MENUS)
		area.end = fim
	return area


## Posição dentro dos limites do quadro (o bloco pode ir para fora da tela: a
## vista acompanha com zoom e arrasto).
func _dentro_da_area(posicao: Vector2, bloco: Node2D) -> Vector2:
	var metade: Vector2 = bloco.tamanho / 2
	return posicao.clamp(LIMITES_DO_QUADRO.position + metade, LIMITES_DO_QUADRO.end - metade)


# --- Vista: zoom e arrasto ----------------------------------------------------------

## Zoom em volta de `na_tela` (posição do mouse): o que está embaixo dele fica no lugar.
func dar_zoom(fator: float, na_tela: Vector2) -> void:
	var embaixo_do_mouse := _no_quadro(na_tela)
	var zoom := clampf(_camera.zoom.x * fator, ZOOM_MINIMO, ZOOM_MAXIMO)
	_camera.zoom = Vector2(zoom, zoom)
	_camera.position = embaixo_do_mouse - (na_tela - _centro_da_tela()) / zoom
	_limitar_a_vista()


## Arrasta a vista `na_tela` pixels da tela (o fundo segue o mouse).
func mover_vista(na_tela: Vector2) -> void:
	_camera.position -= na_tela / _camera.zoom.x
	_limitar_a_vista()


## Zoom 1 e a vista no lugar de sempre (como o quadro abre).
func vista_padrao() -> void:
	_camera.zoom = Vector2.ONE
	_camera.position = _centro_da_tela()
	_limitar_a_vista()


## Enquadra todos os blocos (sem passar de zoom 1); sem blocos, a vista de sempre.
func enquadrar() -> void:
	var blocos := _blocos_vivos()
	if blocos.is_empty():
		vista_padrao()
		return
	var caixa := Rect2(blocos[0].global_position, Vector2.ZERO)
	for bloco in blocos:
		caixa = caixa.merge(Rect2(bloco.global_position - bloco.tamanho / 2, bloco.tamanho))
	var livre := _area_livre_na_tela()
	var cabe := minf(livre.size.x / (caixa.size.x + 80.0), livre.size.y / (caixa.size.y + 80.0))
	var zoom := clampf(minf(cabe, 1.0), ZOOM_MINIMO, ZOOM_MAXIMO)
	_camera.zoom = Vector2(zoom, zoom)
	# o centro da caixa vai para o centro da área livre (os menus abertos ficam de fora)
	_camera.position = caixa.get_center() - (livre.get_center() - _centro_da_tela()) / zoom
	_limitar_a_vista()


func zoom_atual() -> float:
	return _camera.zoom.x


func _comecar_a_mover_a_vista(na_tela: Vector2) -> void:
	_movendo_vista = true
	_tela_no_inicio = na_tela
	_vista_no_inicio = _camera.position
	Input.set_default_cursor_shape(Input.CURSOR_DRAG)


func _mover_a_vista_ate(na_tela: Vector2) -> void:
	_camera.position = _vista_no_inicio - (na_tela - _tela_no_inicio) / _camera.zoom.x
	_limitar_a_vista()


func _parar_de_mover_a_vista() -> void:
	if _movendo_vista:
		_movendo_vista = false
		Input.set_default_cursor_shape(Input.CURSOR_ARROW)


func _limitar_a_vista() -> void:
	_camera.position = _camera.position.clamp(LIMITES_DO_QUADRO.position, LIMITES_DO_QUADRO.end)
	_camera.force_update_scroll()  # as contas de posição (cliques, palavras) já valem neste quadro


func _centro_da_tela() -> Vector2:
	return get_viewport().get_visible_rect().size / 2


## Primeiro lugar da grade de criação onde um bloco desse tamanho não encosta
## em nenhum outro; se a planta estiver cheia, o canto de cima à direita.
func _lugar_livre(tamanho: Vector2) -> Vector2:
	var area := area_dos_blocos()
	var ocupados := _blocos_vivos().map(func(b): return Rect2(b.global_position - b.tamanho / 2, b.tamanho).grow(12))
	var inicio := area.end - tamanho / 2
	var x := inicio.x
	while x >= area.position.x + tamanho.x / 2:
		var y := area.position.y + tamanho.y / 2 + 8
		while y <= area.end.y - tamanho.y / 2:
			var lugar := Rect2(Vector2(x, y) - tamanho / 2, tamanho)
			if not ocupados.any(func(r): return r.intersects(lugar)):
				return Vector2(x, y)
			y += GRADE_DE_CRIACAO.y
		x -= GRADE_DE_CRIACAO.x
	return Vector2(inicio.x, area.position.y + tamanho.y / 2 + 8)


## Centro do bloco com o canto de cima à esquerda encaixado na grade de tiles.
func _no_tile(centro: Vector2, tamanho: Vector2) -> Vector2:
	return (centro - tamanho / 2).snapped(Vector2(TILE, TILE)) + tamanho / 2


func _novo_id(tipo: String) -> String:
	var usados := _blocos_vivos().map(func(b): return b.id_objeto)
	var numero: int = contadores.get(tipo, 0)
	var id := ""
	while id == "" or id in usados:
		numero += 1
		id = PREFIXOS_DOS_IDS[tipo] + str(numero)
	contadores[tipo] = numero
	return id


# --- Save ---------------------------------------------------------------------------

func estado_do_diagrama() -> Dictionary:
	var estado := {
		"entidades": {},
		"atributos": {},
		"relacionamentos": {},
		"especializacoes": {},
		"unioes": {},
		"agregacoes": {},
		"conexoes": [],
	}
	for bloco in _blocos_vivos():
		estado[bloco.tipo_objeto][bloco.id_objeto] = bloco.dados()
	for linha in _linhas_vivas():
		estado["conexoes"].append(linha.dados())
	return estado


## Remonta um diagrama no formato de estado_do_diagrama() (o do save).
func carregar_diagrama(dados: Dictionary) -> void:
	var por_id := montar_diagrama(dados, _pecas, _linhas)
	for bloco in por_id.values():
		bloco.alterado.connect(_diagrama_mudou)
	# Diagrama grande (algum bloco fora da vista de sempre): já abre enquadrado.
	var vista := area_dos_blocos()
	if por_id.values().any(func(b): return not vista.encloses(Rect2(b.global_position - b.tamanho / 2, b.tamanho))):
		enquadrar()


## Instancia os blocos e as linhas de `dados` (formato de estado_do_diagrama()) em
## `pecas` e `linhas`. Usado pelo quadro e pela exportação em PNG (exportar_png.gd),
## que monta uma cópia do diagrama fora da tela. Devolve {id: bloco}.
static func montar_diagrama(dados: Dictionary, pecas: Node, linhas: Node) -> Dictionary:
	var por_id := {}
	for tipo in CENAS_DOS_BLOCOS:
		var blocos = dados.get(tipo, {})
		for id in (blocos if blocos is Dictionary else {}):
			var bloco = CENAS_DOS_BLOCOS[tipo].instantiate()
			bloco.id_objeto = str(id)
			pecas.add_child(bloco)
			var posicao = blocos[id].get("posicao", {})
			bloco.global_position = Vector2(float(posicao.get("x", 0)), float(posicao.get("y", 0)))
			bloco.restaurar(blocos[id])
			por_id[str(id)] = bloco
	for conexao in dados.get("conexoes", []):
		var a = por_id.get(str(conexao.get("de", "")))
		var b = por_id.get(str(conexao.get("para", "")))
		if a and b:
			var linha = CENA_LINHA.instantiate()
			linhas.add_child(linha)
			linha.definir_alvos(a, b)
			linha.definir_cardinalidade(str(conexao.get("cardinalidade", "")))
			if str(conexao.get("papel", "")) != "":
				linha.definir_papel(str(conexao.papel))
	return por_id


## Onde o save do menu de opções retoma o jogo.
func lugar_do_save() -> String:
	return "quadro"


## Toda mudança no quadro passa por aqui: o diagrama fica em Jogo.diagrama (vai
## para o save) e o banco marca as palavras usadas.
func _diagrama_mudou():
	if MerLivre.ativo:
		MerLivre.diagrama_atual = estado_do_diagrama()
		return
	Jogo.diagrama = estado_do_diagrama()
	if _banco:
		_banco.atualizar_usos(_blocos_vivos().map(func(b): return b.nome) + _linhas_vivas().map(func(l): return l.papel))


# --- MER livre ------------------------------------------------------------------------

## Troca o que é da história (banco, conversa, Verificar, Opções) pelos botões do
## MER livre e mostra o nome do MER no alto.
func _preparar_mer_livre() -> void:
	_arquivos = {"id": ""}  # fora da ordem dos dias: todos os post-its liberados
	_menus.get_node("Palavras").visible = false
	_menus.get_node("Conversa").visible = false
	var botoes: HBoxContainer = $UI/Botoes
	var modelo: Button = botoes.get_node("Verificar")
	for acao in [["Salvar", "Guardar este MER para continuar depois", salvar_mer_livre],
			["Exportar PNG", "Salvar a imagem do diagrama inteiro", pedir_exportacao.bind("png")],
			["Exportar JSON", "Salvar o MER num arquivo para abrir em outro jogo", pedir_exportacao.bind("json")],
			["Sair", "Salvar e voltar à lista de MERs", sair_do_mer_livre]]:
		var botao: Button = modelo.duplicate(Node.DUPLICATE_GROUPS | Node.DUPLICATE_SCRIPTS)  # sem os sinais
		botao.name = str(acao[0]).replace(" ", "")
		botao.text = acao[0]
		botao.tooltip_text = acao[1]
		botao.pressed.connect(acao[2])
		botoes.add_child(botao)
	modelo.visible = false
	botoes.get_node("Opcoes").visible = false
	botoes.offset_left = botoes.offset_right - botoes.get_combined_minimum_size().x
	var titulo := Label.new()
	titulo.name = "NomeDoMer"
	titulo.text = "MER LIVRE: " + MerLivre.nome_atual
	titulo.position = Vector2(48, 40)
	titulo.add_theme_font_size_override("font_size", 28)
	titulo.add_theme_color_override("font_color", Color(1, 1, 1))
	titulo.add_theme_color_override("font_shadow_color", Color(0.04, 0.02, 0.12, 0.85))
	titulo.add_theme_constant_override("shadow_offset_x", 2)
	titulo.add_theme_constant_override("shadow_offset_y", 2)
	_interface.add_child(titulo)
	_aviso = titulo.duplicate()
	_aviso.name = "Aviso"
	_aviso.position = Vector2(48, 1000)
	_aviso.add_theme_font_size_override("font_size", 22)
	_aviso.visible = false
	_interface.add_child(_aviso)


## Abre o campo de texto em cima de `alvo` (bloco com nome ou linha com papel).
func editar_nome(alvo: Node2D) -> void:
	if not MerLivre.ativo or alvo == null or not is_instance_valid(alvo):
		return
	var e_linha := alvo is Line2D
	if (e_linha and not alvo.aceita_papel()) or (not e_linha and not alvo.aceita_nome()):
		return
	_fechar_editor(true)
	var editor := LineEdit.new()
	editor.name = "EditorDeNome"
	editor.text = alvo.papel if e_linha else alvo.nome
	editor.placeholder_text = "papel" if e_linha else "nome"
	editor.max_length = MerLivre.MAXIMO_DO_NOME
	editor.alignment = HORIZONTAL_ALIGNMENT_CENTER
	editor.custom_minimum_size = Vector2(320, 0)
	editor.add_theme_font_size_override("font_size", 24)
	_interface.add_child(editor)
	editor.reset_size()
	var centro: Vector2 = alvo.global_position
	if e_linha:
		var pontos: PackedVector2Array = alvo.points
		centro = alvo.to_global(pontos[pontos.size() / 2] if pontos.size() > 2 else (pontos[0] + pontos[1]) / 2)
	editor.position = (get_canvas_transform() * centro - editor.size / 2).round()
	editor.text_submitted.connect(func(_texto): _fechar_editor(true))
	editor.focus_exited.connect(func(): _fechar_editor(true))
	editor.gui_input.connect(func(evento: InputEvent):
		if evento is InputEventKey and evento.pressed and evento.keycode == KEY_ESCAPE:
			get_viewport().set_input_as_handled()
			_fechar_editor(false))
	_editor_de_nome = editor
	_alvo_do_editor = alvo
	editor.grab_focus()
	editor.select_all()


## Fecha o campo; com `aplicar`, o texto vira o nome do bloco (ou o papel da linha).
func _fechar_editor(aplicar: bool) -> void:
	if _editor_de_nome == null:
		return
	var editor := _editor_de_nome
	var alvo := _alvo_do_editor
	_editor_de_nome = null
	_alvo_do_editor = null
	if aplicar and is_instance_valid(alvo):
		var texto := MerLivre.limpar_nome(editor.text)
		if alvo is Line2D:
			alvo.definir_papel(texto)
			_diagrama_mudou()
			papel_definido.emit(alvo)
		else:
			alvo.definir_nome(texto)  # o bloco avisa (alterado)
			bloco_nomeado.emit(alvo)
	editor.queue_free()


func salvar_mer_livre() -> void:
	_fechar_editor(true)
	var erro := MerLivre.salvar_atual(estado_do_diagrama())
	_avisar("MER salvo." if erro == "" else erro)


## Pergunta onde gravar (a janela de arquivos do sistema) e exporta.
func pedir_exportacao(tipo: String) -> void:
	_fechar_editor(true)
	if _blocos_vivos().is_empty():
		_avisar("Nada para exportar: o MER está vazio.")
		return
	var dialogo := FileDialog.new()
	dialogo.file_mode = FileDialog.FILE_MODE_SAVE_FILE
	dialogo.access = FileDialog.ACCESS_FILESYSTEM
	dialogo.use_native_dialog = true
	dialogo.title = "Exportar o MER como imagem" if tipo == "png" else "Exportar o MER como arquivo"
	dialogo.filters = PackedStringArray(["*.png ; Imagem PNG"] if tipo == "png" else ["*.json ; MER do Data-Keeper"])
	dialogo.current_dir = OS.get_system_dir(OS.SYSTEM_DIR_DOCUMENTS)
	dialogo.current_file = MerLivre.nome_de_arquivo(MerLivre.nome_atual) + "." + tipo
	dialogo.file_selected.connect(func(caminho: String):
		dialogo.queue_free()
		exportar(tipo, caminho))
	dialogo.canceled.connect(dialogo.queue_free)
	_interface.add_child(dialogo)
	dialogo.popup_centered_ratio(0.7)


## Exporta o MER em `caminho`: "png" (a imagem do diagrama inteiro) ou "json" (o
## formato de mer_livre.gd). Use com await. Devolve OK ou o erro.
func exportar(tipo: String, caminho: String) -> Error:
	if caminho.get_extension().to_lower() != tipo:
		caminho += "." + tipo
	var erro := OK
	if tipo == "png":
		erro = await load("res://Script/quadro/exportar_png.gd").exportar(get_tree(), estado_do_diagrama(), caminho)
	else:
		erro = OK if MerLivre.escrever_arquivo(caminho, MerLivre.nome_atual, estado_do_diagrama()) == "" else FAILED
	_avisar(("Exportado em " + ProjectSettings.globalize_path(caminho)) if erro == OK
			else "Não deu para exportar (%s)." % error_string(erro))
	return erro


## Salva e volta à lista de MERs livres.
func sair_do_mer_livre() -> void:
	salvar_mer_livre()
	MerLivre.ativo = false
	get_tree().change_scene_to_file(MerLivre.CENA_DA_LISTA)


func _avisar(texto: String) -> void:
	if _aviso:
		_aviso.text = texto
		_aviso.visible = true
		_tempo_do_aviso = SEGUNDOS_DO_AVISO
