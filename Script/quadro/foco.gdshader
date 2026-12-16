shader_type canvas_item;
// Escurece a tela em volta de um ponto (o menu de cardinalidade, menu_de_cardinalidade.gd):
// um furo aceso no ponto, uma faixa de meia-luz e o resto escuro. É luz de pixel art:
// em degraus de pixel de arte (2 px), sem degradê liso, com um anel fino na beira do
// furo. As medidas são em px do jogo (1920 x 1080); o ColorRect cobre a tela toda.

uniform vec2 centro = vec2(960.0, 540.0);
uniform float raio = 64.0;          // o furo aceso
uniform float faixa = 18.0;         // a meia-luz em volta
uniform float forca : hint_range(0.0, 1.0) = 1.0;   // 0 = sem escurecer (animação)
uniform float escuro : hint_range(0.0, 1.0) = 0.66;
uniform vec4 cor : source_color = vec4(0.027, 0.012, 0.086, 1.0);
uniform vec4 cor_do_anel : source_color = vec4(0.56, 0.69, 1.0, 0.55);
uniform float pixel = 2.0;

varying vec2 local;

void vertex() {
	local = VERTEX;
}

void fragment() {
	vec2 p = (floor(local / pixel) + 0.5) * pixel;
	float d = length(p - centro);
	float sombra = d < raio ? 0.0 : (d < raio + faixa ? 0.45 : 1.0);
	vec4 escurecido = vec4(cor.rgb, escuro * forca * sombra);
	// anel de 1 pixel de arte na beira do furo
	float no_anel = step(raio, d) * step(d, raio + pixel);
	COLOR = mix(escurecido, vec4(cor_do_anel.rgb, cor_do_anel.a * forca), no_anel);
}
