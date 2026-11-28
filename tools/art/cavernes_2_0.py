# =============================================================================
#  cavernes_2_0.py — [HABILLAGE DES CAVERNES 2.0] deux tuiles pixel art
# -----------------------------------------------------------------------------
#  Feuille de route « habillage pixel art des cavernes (roche des montagnes,
#  glace des galeries) », fait en 2.0. Tout est calculé ici (sinus entiers pour
#  que les tuiles se répètent sans couture, palette fixe) : rien de récupéré.
#
#  Sorties (1 pixel d'art = 6 px en jeu, comme tuile_glace.png de L'Œuf) :
#   - sprites/levels/cave/roche_montagne.png (48 × 48) : roche bleu ardoise des
#     montagnes creusées (strates en biais, fissures sombres, givre clair en
#     haut des strates) ;
#   - sprites/levels/cave/glace_galerie.png (48 × 96) : glace des galeries,
#     plus profonde que l'ancien voile (rideaux verticaux, cristaux en biais,
#     petites bulles) ; posée avec la transparence du voile (on voit le décor).
#  Les anciennes images (tuile_glace.png…) sont gardées : l'option
#  « Plateformes en glace » coupée remet le rendu d'avant.
#  Usage : python3 tools/art/cavernes_2_0.py   (depuis la racine du projet)
# =============================================================================
import math, os
import numpy as np
from PIL import Image

OUT = "sprites/levels/cave"
os.makedirs(OUT, exist_ok=True)
rng = np.random.default_rng(2000)


def tile_noise(w, h, terms):
    """Somme de sinus aux fréquences ENTIÈRES (la tuile se raccorde sur ses bords)."""
    y, x = np.mgrid[0:h, 0:w]
    v = np.zeros((h, w))
    for kx, ky, amp, ph in terms:
        v += amp * np.sin(2 * math.pi * (kx * x / w + ky * y / h) + ph)
    return v


# ------------------------------------------------------------------ roche
W = H = 48
PAL_ROCK = [(38, 52, 74), (52, 70, 98), (66, 88, 120), (84, 110, 146), (150, 186, 214)]
v = tile_noise(W, H, [(1, 2, 1.0, 0.3), (2, 3, 0.6, 1.1), (3, -1, 0.35, 2.0), (5, 4, 0.2, 0.7)])
# strates en biais : bandes qui suivent y - 0,25 x (fréquences entières)
strata = np.sin(2 * math.pi * (4 * np.mgrid[0:H, 0:W][0] / H - 1 * np.mgrid[0:H, 0:W][1] / W))
val = v * 0.55 + strata * 0.6
idx = np.digitize(val, [-0.75, -0.15, 0.45])          # 0..3 : sombre -> clair
img = np.zeros((H, W, 4), np.uint8)
for i in range(4):
    img[idx == i, :3] = PAL_ROCK[i]
img[..., 3] = 255
# givre : un pixel clair au-dessus de chaque passage sombre -> clair des strates
up = np.roll(strata, 1, axis=0)
frost = (strata > 0.85) & (up <= 0.85) & (v > 0.35)   # givre seulement par endroits (des traits continus faisaient « pluie »)
img[frost, :3] = PAL_ROCK[4]
# fissures : quelques petits zigzags sombres (positions fixes, raccord modulo)
for (cx, cy, n) in [(7, 9, 7), (30, 20, 9), (18, 38, 6), (41, 41, 5)]:
    x, y = cx, cy
    for _ in range(n):
        img[y % H, x % W, :3] = (24, 34, 50)
        x += 1
        y += int(rng.integers(-1, 2))
Image.fromarray(img, "RGBA").save(os.path.join(OUT, "roche_montagne.png"))

# ------------------------------------------------------------------ glace des galeries
W, H = 48, 96
PAL_ICE = [(70, 132, 178), (92, 156, 200), (120, 182, 222), (158, 208, 238), (214, 240, 252)]
y, x = np.mgrid[0:H, 0:W]
# rideaux verticaux (varient surtout en x), lente vague en y
curt = tile_noise(W, H, [(3, 0, 1.0, 0.2), (5, 1, 0.5, 1.7), (7, 0, 0.3, 0.9), (1, 2, 0.35, 2.4)])
idx = np.digitize(curt, [-0.8, -0.1, 0.6])
img = np.zeros((H, W, 4), np.uint8)
for i in range(4):
    img[idx == i, :3] = PAL_ICE[i]
img[..., 3] = 255
# cristaux : petits traits clairs en biais (4 à 7 px), raccord modulo
for (cx, cy, n) in [(5, 10, 6), (22, 30, 5), (37, 52, 7), (12, 70, 5), (30, 84, 6), (44, 18, 4)]:
    for k in range(n):
        img[(cy - k) % H, (cx + k) % W, :3] = PAL_ICE[4]
        if k % 2 == 0:
            img[(cy - k + 1) % H, (cx + k) % W, :3] = PAL_ICE[3]
# bulles : un pixel clair entouré d'un anneau plus sombre
for (bx, by) in [(9, 44), (27, 6), (40, 70), (17, 88), (33, 38)]:
    for dx, dy in [(-1, 0), (1, 0), (0, -1), (0, 1)]:
        img[(by + dy) % H, (bx + dx) % W, :3] = PAL_ICE[0]
    img[by, bx, :3] = PAL_ICE[4]
Image.fromarray(img, "RGBA").save(os.path.join(OUT, "glace_galerie.png"))
print("ok :", OUT)
