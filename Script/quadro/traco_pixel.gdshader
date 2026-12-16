// Traço em pixel art, para as linhas do quadro (ligações em linha.gd e marcas dos
// blocos em bloco.gd). O quadro usa um "pixel de arte" de 2x2 px (o mesmo da pixel
// art dos blocos e das fontes): o Line2D desenha uma faixa um pouco mais larga que o
// traço, e este shader acende só os pixels de arte cujo centro cai dentro do traço.
// Assim a linha inclinada vira uma escadinha de pixels presa à grade do quadro (ela
// acompanha o zoom e o arrasto, como os blocos), em vez de uma linha lisa. Com
// `contorno`, o miolo ganha uma beirada escura dos dois lados, como o contorno dos
// blocos.
//
// O Line2D precisa de texture_mode diferente de "none" (para ter UV.y de um lado ao
// outro da faixa) e de width = `faixa`. A textura, se houver (o tracejado), continua
// valendo.
shader_type canvas_item;

uniform float pixel = 2.0;      // pixel de arte, em px do quadro
uniform float espessura = 4.0;  // espessura do traço, em px do quadro
uniform float faixa = 12.0;     // a largura (width) do Line2D, em px do quadro
uniform float contorno = 0.0;   // contorno escuro de cada lado do traço, em px do quadro (0 = sem)
uniform vec4 cor_do_contorno : source_color = vec4(0.078, 0.063, 0.094, 1.0);

varying vec2 no_quadro;

void vertex() {
	no_quadro = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
}

void fragment() {
	// Distância, com sinal, do fragmento até o eixo do traço (px do quadro).
	float d = (UV.y - 0.5) * faixa;
	// Quanto essa distância muda por px do quadro, em x e em y (a normal do traço).
	vec2 por_px = vec2(dFdx(no_quadro.x), dFdy(no_quadro.y));
	vec2 normal = vec2(dFdx(d), dFdy(d)) / max(abs(por_px), vec2(0.0001)) * sign(por_px);
	// A mesma distância, medida no centro do pixel de arte deste fragmento.
	vec2 centro = (floor(no_quadro / pixel) + 0.5) * pixel;
	float no_centro = d + dot(centro - no_quadro, normal);
	float distancia = abs(no_centro);
	if (distancia > espessura * 0.5 + contorno) {
		discard;
	}
	vec4 cor = COLOR * texture(TEXTURE, UV);
	if (distancia > espessura * 0.5) {
		// contorno: escuro, mas segue a transparência do traço (tracejado)
		cor = vec4(cor_do_contorno.rgb, cor_do_contorno.a * cor.a);
	}
	COLOR = cor;
}
