// =============================================================================
//  carte.gdshader — [MENUS 2.1] image d'une carte de niveau
// -----------------------------------------------------------------------------
//  Utilisé par LevelCard.gd (cartes des grilles de niveaux, du hub Solo, de
//  « Mes niveaux », du salon multijoueur…). Un seul petit shader fait trois
//  choses que l'on ne peut pas faire simplement avec un TextureRect :
//   1. « couvrir » la carte avec l'image (comme object-fit: cover en CSS) :
//      l'image garde ses proportions et elle est rognée sur les bords, quelle
//      que soit la forme de la carte (large, carrée…) ;
//   2. coins arrondis (rayon `radius`, en pixels de la carte), sans crénelage ;
//   3. un dégradé sombre en bas de la carte, pour que le NOM du niveau (écrit
//      par-dessus en blanc) se lise toujours, quelle que soit l'image.
//  `dim` assombrit toute l'image (carte grisée : niveau verrouillé, choix non
//  disponible).
// =============================================================================
shader_type canvas_item;

uniform vec2 size = vec2(400.0, 300.0);      // taille de la carte (pixels)
uniform vec2 tex_size = vec2(640.0, 360.0);  // taille de l'image
uniform float radius = 18.0;                 // rayon des coins
uniform float dim = 0.0;                     // 0 = normal, 1 = très sombre
uniform float shade = 0.85;                  // force du dégradé du bas
// [VIGNETTES 2.17] 1 = « contain » au lieu de « cover » : l'image entière est
// montrée (plans « profil complet » : on ne doit pas rogner le départ ni
// l'arrivée) et les bandes vides prennent le dégradé nuit des plans.
uniform float contain = 0.0;

void fragment() {
	// 1. « cover » : part de l'image visible dans chaque direction (<= 1)
	float k = max(size.x / tex_size.x, size.y / tex_size.y);
	if (contain > 0.5) {
		k = min(size.x / tex_size.x, size.y / tex_size.y);
	}
	vec2 shown = size / (tex_size * k);
	vec2 uv = (UV - 0.5) * shown + 0.5;
	vec4 c = texture(TEXTURE, clamp(uv, vec2(0.0), vec2(1.0)));
	if (contain > 0.5 && (uv.x < 0.0 || uv.x > 1.0 || uv.y < 0.0 || uv.y > 1.0)) {
		// bande vide : même dégradé nuit que le fond des plans
		c = vec4(mix(vec3(0.10, 0.14, 0.27), vec3(0.20, 0.28, 0.46), UV.y), 1.0);
	}
	// 3. dégradé sombre sur les 45 % du bas (bleu nuit, comme les menus)
	float t = clamp((UV.y - 0.55) / 0.45, 0.0, 1.0);
	c.rgb = mix(c.rgb, vec3(0.047, 0.063, 0.118), pow(t, 1.4) * shade);
	c.rgb = mix(c.rgb, vec3(0.08, 0.10, 0.17), dim * 0.7);
	// 2. coins arrondis : distance au coin le plus proche
	vec2 p = UV * size;
	vec2 q = min(p, size - p);
	float a = 1.0;
	if (q.x < radius && q.y < radius) {
		a = 1.0 - smoothstep(radius - 1.0, radius + 0.5, length(vec2(radius) - q));
	}
	COLOR = vec4(c.rgb, c.a * a);
}
