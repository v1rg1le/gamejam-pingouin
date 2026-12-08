# [CATAPULTE 2.4] Outil (hors jeu) : python3 tools/catapulte/make_level.py
# Réécrit src/levels/catapult/catapultes.json (niveau « Catapultes ») et un
# aperçu plan_catapultes.png à côté de ce fichier (pas livré dans le jeu).
# Construit le niveau de test « Catapultes » (format des niveaux dessinés) en
# simulant les vols avec la physique du jeu (gravité 800 px/s², air k·v²).
# Sortie : src/levels/catapult/catapultes.json + aperçu PNG.
import json, math, sys
from PIL import Image, ImageDraw

G = 800.0
K = 800.0 * math.sin(math.radians(10)) / 2000.0 ** 2   # Player.drag_coefficient()
SEAT_UP = 30.0
BOT = 9000.0          # fond commun des îles (y)
import os
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "src", "levels", "catapult", "catapultes.json")

objects = []
pieces = []           # pour l'aperçu
trajs = []
marks = []


def dirv(a):
    return (math.cos(math.radians(a)), -math.sin(math.radians(a)))


def normal(a):
    d = dirv(a)
    n = (d[1], -d[0])
    if d[0] < -0.001 or (abs(d[0]) <= 0.001 and d[1] > 0):
        n = (-n[0], -n[1])
    return n


def fly(p, v, tmax=12.0, dt=1 / 240):
    out = [(0.0, p, v)]
    x, y = p; vx, vy = v; t = 0.0
    while t < tmax:
        s = math.hypot(vx, vy)
        ax = -K * s * vx
        ay = G - K * s * vy
        vx += ax * dt; vy += ay * dt
        x += vx * dt; y += vy * dt; t += dt
        out.append((t, (x, y), (vx, vy)))
    return out


def piece(poly, hook=True, rock=False, bg=False, name=""):
    xs = [q[0] for q in poly]; ys = [q[1] for q in poly]
    x0, y0 = min(xs), min(ys)
    pts = []
    for q in poly:
        pts += [round(q[0] - x0, 1), round(q[1] - y0, 1)]
    p = {"pts": pts, "hook": hook}
    if rock: p["rock"] = True
    if bg: p["bg"] = True
    objects.append({"t": "piece", "x": round(x0, 1), "y": round(y0, 1), "r": 0.0, "s": 1.0, "p": p})
    pieces.append((poly, rock, bg))


def obj(t, x, y, **p):
    objects.append({"t": t, "x": round(x, 1), "y": round(y, 1), "r": 0.0, "s": p.pop("s", 1.0), "p": p})


def catapult(x, y, kind, angle, length, speed, catch=64.0, start=False):
    obj("catapult", x, y, kind=kind, angle=float(angle), length=float(length), speed=float(speed), catch=float(catch), start=start)
    d = dirv(angle); n = normal(angle)
    end = (x + d[0] * length, y + d[1] * length)
    seat = (end[0] + n[0] * SEAT_UP + d[0] * 6, end[1] + n[1] * SEAT_UP + d[1] * 6)
    return end, seat, (d[0] * speed, d[1] * speed)


def rail_support(x, y, angle, length, depth=26):
    """Rampe de glace sous un rail (le rail repose dessus) : triangle jusqu'au sol y."""
    d = dirv(angle); n = normal(angle)
    a = (x - n[0] * depth, y - n[1] * depth)
    b = (x + d[0] * length - n[0] * depth, y + d[1] * length - n[1] * depth)
    return a, b


def landing_hill(traj, y_land, flat_len, pre=0.32, drop=170.0, radius=1400.0, max_deg=62.0):
    """Pente d'atterrissage sous la fin du vol, puis replat.
    Renvoie (ligne du dessus, point d'atterrissage, y du replat)."""
    i = next(k for k in range(1, len(traj)) if traj[k][1][1] >= y_land and traj[k][2][1] > 0)
    tL, L, vL = traj[i]
    top = []
    # avant le point d'atterrissage : sous la trajectoire, de plus en plus près
    for k in range(i, -1, -1):
        if traj[k][0] < tL - pre:
            break
    k0 = k
    for j in range(k0, i, 6):
        s = (traj[j][0] - (tL - pre)) / pre
        off = drop * (1 - s) ** 1.5 + 8
        top.append((traj[j][1][0], traj[j][1][1] + off))
    top.append((L[0], L[1] + 8))
    ang = min(math.degrees(math.atan2(vL[1], vL[0])), max_deg)
    # arc de cercle du cap de chute jusqu'au plat
    a = math.radians(ang)
    cx, cy = top[-1]
    steps = 24
    # centre de l'arc : au-dessus de la pente, à `radius`
    ox = cx - math.sin(a) * radius * -1
    px_, py_ = cx, cy
    for s in range(1, steps + 1):
        aa = a * (1 - s / steps)
        px_ += math.cos(aa) * radius * (a / steps)
        py_ += math.sin(aa) * radius * (a / steps)
        top.append((px_, py_))
    fy = py_
    top.append((px_ + flat_len, fy))
    return top, L, fy


def island(top, bottom=BOT, **kw):
    poly = list(top) + [(top[-1][0], bottom), (top[0][0], bottom)]
    piece(poly, **kw)


def first_landing(traj, island_top):
    """Premier point du vol qui touche une ligne (pour vérifier)."""
    return None


# ===========================================================================
#  PARTIE 1 : le grand lancer, puis 3 luges d'affilée
# ===========================================================================
# plateforme de départ
island([(-900, 0), (420, 0)])
obj("start", 40, -40, speed=0.0)
# tour inclinée à 65° (le rail repose sur sa face)
L0 = 760.0; A0 = 65.0; V0 = 2800.0
a, b = rail_support(0, 0, A0, L0)
d0 = dirv(A0)
piece([(a[0] - 30, 0), a, b, (b[0] + 170, b[1] + 60), (b[0] + 260, 0)])
end, seat, vel = catapult(0, 0, "rail", A0, L0, V0, start=True)
tr = fly(seat, vel, 14)
trajs.append(tr)
top, Lp, fy = landing_hill(tr, seat[1] + 900, 900)
island(top)
marks.append(("1 grand lancer", seat))
print("partie 1 : sommet du vol", min(p[1][1] for p in tr), "atterrissage", Lp, "temps", next(t for t, p, v in tr if p[0] >= Lp[0]))

# trois luges sur rail à 38°, une pente entre chaque
A1, L1, V1 = 38.0, 420.0, 2300.0
x_flat_end = top[-1][0]
for k in range(3):
    rx = x_flat_end - L1 * math.cos(math.radians(A1)) - 120
    ry = fy
    obj("checkpoint", rx - 400, ry - 60, speed=500.0)
    a, b = rail_support(rx, ry, A1, L1)
    piece([(a[0], ry), b, (b[0] + 60, b[1] + 40), (b[0] + 60, ry)])
    end, seat, vel = catapult(rx, ry, "rail", A1, L1, V1)
    tr = fly(seat, vel, 8)
    trajs.append(tr)
    marks.append((f"luge {k + 1}", (rx, ry)))
    if k < 2:
        top, Lp, fy = landing_hill(tr, seat[1] + 300, 700, pre=0.28, drop=150, radius=1100, max_deg=55)
        island(top)
        x_flat_end = top[-1][0]
    else:
        last_tr = tr
        last_seat = seat

# ===========================================================================
#  PARTIE 2 : la caverne
# ===========================================================================
# pente d'arrivée devant l'entrée, puis sol de la galerie 1
top, Lp, fy = landing_hill(last_tr, last_seat[1] + 300, 200, pre=0.28, drop=150, radius=1100, max_deg=55)
EX = top[-1][0]; EY = fy           # entrée de la caverne (sol de la galerie 1)
GH = 520.0                         # hauteur de la galerie 1
F1 = 1900.0                        # longueur du sol 1 (jusqu'au puits)
PIT = 560.0                        # largeur du puits
F2Y = EY + 70.0                    # sol de la galerie 2 (un peu plus bas)
F2 = 3300.0                        # longueur du sol 2 (jusqu'à la cheminée)
TH = 330.0                         # hauteur du tunnel bas (galerie 2)
SH = 620.0                         # largeur de la cheminée
MTOP = EY - 2300.0                 # sommet de la montagne
cave_x1 = EX + F1                  # bord du puits
cave_x2 = cave_x1 + PIT            # début du sol 2
sh_x0 = cave_x2 + F2               # cheminée : de sh_x0 à sh_x0 + SH
sh_x1 = sh_x0 + SH
right_end = sh_x1 + 1500.0
# sol 1 (avec la pente d'arrivée devant, en glace) puis roche
island(top + [(cave_x1, EY)], rock=False)
# sol 2 + fond de la cheminée (roche)
island([(cave_x2, F2Y), (sh_x1, F2Y)], rock=True, hook=False)
# masse de roche au-dessus des galeries (gauche de la cheminée)
roof = [(EX - 300, EY - GH - 260), (EX - 300, EY - GH), (cave_x2 + 200, EY - GH), (cave_x2 + 200, F2Y - TH),
        (sh_x0, F2Y - TH), (sh_x0, MTOP + 250), (sh_x0 - 900, MTOP), (EX + 600, MTOP + 500), (EX - 300, EY - GH - 260)]
piece(roof, rock=True, hook=False)
# roche à droite de la cheminée (paroi + flanc droit de la montagne)
rightm = [(sh_x1, F2Y), (sh_x1, MTOP + 120), (sh_x1 + 700, MTOP + 400), (right_end, EY + 600), (right_end, BOT), (sh_x1, BOT)]
piece(rightm, rock=True, hook=False)
# fonds de galerie (décor)
piece([(EX, EY - GH), (cave_x2 + 200, EY - GH), (cave_x2 + 200, F2Y - TH), (sh_x0, F2Y - TH), (sh_x0, MTOP + 250),
       (sh_x1, MTOP + 120), (sh_x1, F2Y), (cave_x2, F2Y), (cave_x2, EY + 1400), (cave_x1, EY + 1400), (cave_x1, EY), (EX, EY)], bg=True)
# a) luge libre : roule, freine au bord du puits, Pinpouin sort vers l'avant
obj("checkpoint", EX + 150, EY - 60, speed=600.0)
catapult(EX + 420, EY, "free", 0, F1 - 420 + 40, 2300.0)
marks.append(("luge libre (puits)", (EX + 420, EY)))
# b) catapulte à plat dans le tunnel bas, prises au plafond
obj("checkpoint", cave_x2 + 260, F2Y - 60, speed=500.0)
fx = cave_x2 + 600
catapult(fx, F2Y, "rail", 0, 500, 2600.0)   # le rail est posé sur le sol (pas de marche)
for hx in range(int(fx + 1000), int(sh_x0 - 500), 520):
    obj("egg", hx, F2Y - TH + 70, style=2, s=0.6)
marks.append(("catapulte à plat", (fx, F2Y)))
# c) cheminée : catapulte presque verticale (82°), sortie par le haut
obj("checkpoint", sh_x0 - 500, F2Y - 60, speed=500.0)
cx0 = sh_x0 + 150
A2, L2, V2 = 82.0, 1500.0, 2900.0
a, b = rail_support(cx0, F2Y, A2, L2)
piece([(a[0] - 10, F2Y), a, b, (b[0] + 40, b[1]), (b[0] + 40, F2Y)], rock=True, hook=False)
end, seat, vel = catapult(cx0, F2Y, "rail", A2, L2, V2)
tr = fly(seat, vel, 12)
trajs.append(tr)
marks.append(("cheminée", (cx0, F2Y)))
apex = min(tr, key=lambda q: q[1][1])
print("cheminée : sortie", seat, "sommet", apex[1], "t", apex[0])

# ===========================================================================
#  PARTIE 3 : grappin, luge libre, grand vide, échelle, arrivée
# ===========================================================================
# prises au sommet du vol (bonus : le vol tombe de lui-même sur la plateforme)
obj("egg", apex[1][0] + 260, apex[1][1] - 160, style=1)
obj("egg", apex[1][0] + 620, apex[1][1] - 260, style=4)
# plateforme haute : le vol de la cheminée y retombe
P1y = apex[1][1] + 900
i = next(k for k in range(len(tr)) if tr[k][1][1] >= P1y and tr[k][2][1] > 0)
land = tr[i][1]
p1x0 = land[0] - 500
p1_top = [(p1x0, P1y), (land[0] + 700, P1y)]
# pente de la luge libre
sx = land[0] + 700
# pente arrondie : du plat à 36° sur un arc (rayon 1400), puis droite
slope = []
R = 4000.0; amax = math.radians(30); qx, qy = sx, P1y
for k in range(1, 13):
    aa = amax * k / 12
    qx += math.cos(aa) * R * amax / 12; qy += math.sin(aa) * R * amax / 12
    slope.append((qx, qy))
for k in range(1, 5):
    slope.append((qx + 180 * k * math.cos(amax), qy + 180 * k * math.sin(amax)))
edge = slope[-1]
island(p1_top + slope + [(edge[0] + 30, edge[1])], bottom=edge[1] + 900)
obj("checkpoint", land[0] + 150, P1y - 60, speed=300.0)
catapult(land[0] + 420, P1y, "free", 0, 2400, 2700.0)
marks.append(("luge libre (pente)", (land[0] + 420, P1y)))
# vol au-dessus du grand vide (sortie au bord, vers l'avant) : approx 2 500 px/s, cap -15°
tr2 = fly((edge[0] + 20, edge[1] - 30), (2500 * math.cos(math.radians(-25)), -2500 * math.sin(math.radians(-25))), 6)
trajs.append(tr2)
top, Lp, fy = landing_hill(tr2, edge[1] + 700, 700, pre=0.3, drop=160, radius=1300, max_deg=55)
island(top)
# échelle de catapultes : A (60°) au bout du replat, B (118°) et C (55°) en l'air
obj("checkpoint", top[-1][0] - 650, fy - 60, speed=500.0)
ax = top[-1][0] - 300
A3, L3, V3 = 60.0, 450.0, 2300.0
a, b = rail_support(ax, fy, A3, L3)
piece([(a[0], fy), b, (b[0] + 40, b[1] + 30), (b[0] + 40, fy)])
endA, seatA, velA = catapult(ax, fy, "rail", A3, L3, V3)
trA = fly(seatA, velA, 6)
trajs.append(trA)
marks.append(("échelle A", (ax, fy)))
# B : sur le vol de A, un peu avant le sommet
apA = min(trA, key=lambda q: q[1][1])
iB = next(k for k in range(len(trA)) if trA[k][0] >= apA[0] - 0.12)
pB = trA[iB][1]
A4, L4, V4 = 118.0, 420.0, 2300.0
nB = normal(A4)
bx, by = pB[0] - nB[0] * SEAT_UP, pB[1] - nB[1] * SEAT_UP   # le siège passe par le vol
a, b = rail_support(bx, by, A4, L4)
piece([(a[0] + 40, a[1] + 10), a, b, (b[0] + 30, b[1] + 50)], hook=True)
endB, seatB, velB = catapult(bx, by, "rail", A4, L4, V4, catch=180.0)
trB = fly(seatB, velB, 6)
trajs.append(trB)
marks.append(("échelle B", (bx, by)))
apB = min(trB, key=lambda q: q[1][1])
iC = next(k for k in range(len(trB)) if trB[k][0] >= apB[0] - 0.1)
pC = trB[iC][1]
A5, L5, V5 = 55.0, 480.0, 2500.0
nC = normal(A5)
cx, cy = pC[0] - nC[0] * SEAT_UP, pC[1] - nC[1] * SEAT_UP
a, b = rail_support(cx, cy, A5, L5)
piece([(a[0] - 30, a[1] + 40), a, b, (b[0] - 20, b[1] + 60)], hook=True)
endC, seatC, velC = catapult(cx, cy, "rail", A5, L5, V5, catch=180.0)
trC = fly(seatC, velC, 8)
trajs.append(trC)
marks.append(("échelle C", (cx, cy)))
# prise de secours entre A et B
obj("egg", (pB[0] + ax) / 2 + 200, pB[1] - 350, style=3)
# sommet d'arrivée : on retombe sur sa pente, puis replat avec l'arrivée
top, Lp, fy = landing_hill(trC, seatC[1] + 250, 1300, pre=0.3, drop=160, radius=1300, max_deg=50)
island(top)
fin_x = top[-1][0] - 700
obj("finish", fin_x, fy - 20)
obj("podium", fin_x + 120, fy)
half_pipe = [round(top[-1][0], 1), round(fy + 518.0, 1)]   # (6 px plus bas : pas de rebord) le deck gauche du HalfPipe est 512 px au-dessus de son origine
marks.append(("arrivée", (fin_x, fy)))

data = {
    "version": 2, "name": "Catapultes", "author": "Pinpouin", "order": 99,
    "auto_hooks": False, "hooks": [], "strokes": [], "objects": objects,
    "rules": {"runout": False}, "ambiance": {}, "gold_time": 0.0,
    "half_pipe": half_pipe,
}
json.dump(data, open(OUT, "w"), ensure_ascii=False, indent=None)
print("objets", len(objects), "arrivée", fin_x, fy, "half-pipe", half_pipe)

# --- aperçu -----------------------------------------------------------------
allpts = [q for p, _, _ in pieces for q in p if q[1] < BOT - 1] + [q[1] for t in trajs for q in t]
minx = min(q[0] for q in allpts) - 400; maxx = max(q[0] for q in allpts) + 400
miny = min(q[1] for q in allpts) - 400; maxy = max(q[1] for q in allpts if q[1] < BOT - 1) + 800
sc = 3600 / (maxx - minx)
W, H = 3600, int((maxy - miny) * sc) + 20
im = Image.new("RGB", (W, H), (60, 76, 110))
d = ImageDraw.Draw(im)
T = lambda q: ((q[0] - minx) * sc, (q[1] - miny) * sc)
for poly, rock, bg in pieces:
    pts = [T((q[0], min(q[1], maxy))) for q in poly]
    if bg:
        d.polygon(pts, fill=(90, 120, 150))
for poly, rock, bg in pieces:
    if bg: continue
    pts = [T((q[0], min(q[1], maxy))) for q in poly]
    d.polygon(pts, fill=(70, 82, 100) if rock else (130, 186, 220), outline=(20, 30, 50))
for t in trajs:
    d.line([T(q[1]) for q in t if miny - 2000 < q[1][1] < maxy], fill=(255, 255, 255), width=2)
for o in objects:
    if o["t"] == "catapult":
        p = o["p"]; dd = dirv(p["angle"])
        q0 = T((o["x"], o["y"])); q1 = T((o["x"] + dd[0] * p["length"], o["y"] + dd[1] * p["length"]))
        d.line([q0, q1], fill=(255, 200, 40), width=5)
    if o["t"] == "egg":
        q = T((o["x"], o["y"])); d.ellipse([q[0] - 5, q[1] - 6, q[0] + 5, q[1] + 6], fill=(255, 240, 200))
    if o["t"] in ("checkpoint", "finish", "start"):
        q = T((o["x"], o["y"])); d.rectangle([q[0] - 3, q[1] - 8, q[0] + 3, q[1]], fill=(255, 80, 80) if o["t"] != "finish" else (80, 255, 80))
for name, q in marks:
    qq = T(q); d.text((qq[0], qq[1] + 10), name, fill=(255, 255, 0))
im.save(os.path.join(os.path.dirname(os.path.abspath(__file__)), "plan_catapultes.png"))
print("aperçu", W, H)
