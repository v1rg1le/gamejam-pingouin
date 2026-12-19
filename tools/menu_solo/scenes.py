# =============================================================================
#  [MENU SOLO 2.32] Dessin des images des 4 tuiles du menu Solo
# -----------------------------------------------------------------------------
#  Maquettes « 13-… » validées par l'équipe (19/12) : disposition B (Niveaux
#  en grand), dojo de glace en plan serré de nuit, aucune vidéo.
#  Pixel art dessiné par programme avec la palette des décors du jeu
#  (igloo, glaçons) et les vrais sprites (Pinpouin, l'arche d'arrivée),
#  réduits pour rester petits face au décor.
#  Lancer depuis la racine du projet :  python3 tools/menu_solo/scenes.py
#  (écrit sprites/ui/menu_solo/solo_*.png). Lorem peut aussi redessiner ces
#  4 images à la main : mêmes noms, même format (Niveaux et Créations 240 × 180, Glisse libre 320 × 180, dojo 272 × 108).
# =============================================================================
import sys, os, math, random
ICI=os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0,ICI)
RACINE=os.path.normpath(os.path.join(ICI,'..','..'))
from px import *
from PIL import Image, ImageDraw
SP=os.path.join(RACINE,'sprites')+'/'
W,HH=320,180
def small(name,s,flip=False):
    im=Image.open(SP+'pingouin/'+name).convert('RGBA'); im=im.crop(im.getbbox())
    k=s/max(im.size); im=im.resize((max(1,round(im.width*k)),max(1,round(im.height*k))),Image.BOX)
    p=im.load()
    for y in range(im.height):
        for x in range(im.width):
            r,g,b,a=p[x,y]; p[x,y]=(r,g,b,255) if a>110 else (0,0,0,0)
    return im.transpose(Image.FLIP_LEFT_RIGHT) if flip else im
def put(base,im,x,yb): base.alpha_composite(im,(int(x-im.width/2),int(yb-im.height)))
PAL={'nuit':dict(top=(12,18,38),bot=(40,62,104),far=(78,110,156),far2=(104,140,186),sea=(22,36,66),sea2=(36,56,92),stars=True,
                 cl=(150,196,230),cm=(104,160,206),cd=(62,108,160),cs=(36,64,108)),
     'jour':dict(top=(150,178,206),bot=(214,228,240),far=(176,204,226),far2=(196,218,236),sea=(96,140,176),sea2=(130,170,200),stars=False,
                 cl=(226,242,252),cm=(176,214,238),cd=(130,180,214),cs=(92,140,184))}
def sky(pal,W=W):
    im=Image.new('RGBA',(W,HH)); d=ImageDraw.Draw(im)
    for y in range(HH):
        t=y/(HH-1); d.line((0,y,W,y),fill=tuple(int(pal['top'][i]*(1-t)+pal['bot'][i]*t) for i in range(3))+(255,))
    if pal['stars']:
        r=random.Random(3)
        for _ in range(70):
            x,y=r.randrange(W),r.randrange(110); im.putpixel((x,y),(210,230,255,255) if r.random()<.3 else (150,180,230,255))
    else:
        r=random.Random(3)
        for _ in range(40):
            x,y=r.randrange(W),r.randrange(HH); im.putpixel((x,y),(255,255,255,255))
    return im
def layer(): 
    s=Px(W,HH,5); return s
def facet(s,pts,c): s.d.polygon(pts,fill=c+(255,))
def cliffs_snow(s,drip=0.5):
    s.snow(drip)
# ---------------------------------------------------------------- DOJO
def scene_dojo(mode='nuit',students=True):
    pal=PAL[mode]; img=sky(pal)
    # horizon : banquises tabulaires lointaines + mer
    far=layer()
    facet(far,[(200,108),(214,96),(270,95),(282,108)],pal['far2'])
    facet(far,[(262,110),(272,100),(320,98),(320,110)],pal['far'])
    facet(far,[(150,112),(160,104),(200,104),(206,112)],pal['far'])
    far.d.rectangle((140,110,319,179),fill=pal['sea']+(255,))
    r=random.Random(8)
    for _ in range(26):
        x=r.randrange(170,318); y=r.randrange(114,176); w=r.randrange(3,14)
        far.d.rectangle((x,y,x+w,y),fill=pal['sea2']+(255,))
    for (x,y,w) in ((230,150,26),(286,132,18),(190,168,22),(262,170,30)):
        far.d.rectangle((x,y,x+w,y+2),fill=pal['cl']+(255,)); far.d.rectangle((x+1,y+3,x+w-1,y+3),fill=pal['cd']+(255,))
    img.alpha_composite(far.im)
    # grand iceberg derrière le dojo
    mid=layer()
    facet(mid,[(96,112),(104,52),(118,36),(176,34),(190,46),(196,112)],pal['cm'])
    facet(mid,[(104,52),(118,36),(150,35),(140,60),(112,70)],pal['cl'])
    facet(mid,[(176,34),(190,46),(196,112),(178,112),(182,60)],pal['cd'])
    facet(mid,[(140,60),(150,35),(160,35),(156,80),(144,112),(130,112)],pal['cm'])
    facet(mid,[(184,62),(200,56),(226,60),(236,112),(196,112)],pal['cd'])
    facet(mid,[(200,56),(214,52),(226,60),(212,70)],pal['cm'])
    mid.snow(0.55); mid.outline()
    img.alpha_composite(mid.im)
    # falaise de gauche (premier plan)
    fg=layer()
    facet(fg,[(0,0),(46,0),(60,30),(52,70),(70,118),(40,150),(0,160)],pal['cm'])
    facet(fg,[(0,0),(30,0),(36,40),(20,80),(0,90)],pal['cl'])
    facet(fg,[(46,0),(60,30),(52,70),(40,60),(44,24)],pal['cd'])
    facet(fg,[(52,70),(70,118),(40,150),(46,110)],pal['cs'])
    for k in range(6):
        x=34+k*4; fg.d.line((x,30+k*3,x+1,44+k*3),fill=pal['cl']+(255,))
    # terrasse haute (le dojo est posé dessus)
    facet(fg,[(34,112),(196,112),(196,128),(34,128)],pal['cm'])
    fg.d.rectangle((34,112,196,114),fill=pal['cl']+(255,))
    for x in range(36,196,7): fg.d.line((x,116,x,126),fill=pal['cd']+(255,))
    # marches taillées vers la plate-forme basse
    for i in range(7):
        x0=158+i*4; y0=113+i*4
        fg.d.rectangle((x0,y0,x0+16,y0+3),fill=pal['cl']+(255,)); fg.d.rectangle((x0,y0+3,x0+16,y0+3),fill=pal['cd']+(255,))
    # plate-forme basse (entraînement)
    facet(fg,[(84,140),(270,140),(262,166),(92,166)],pal['cm'])
    fg.d.rectangle((84,140,270,142),fill=pal['cl']+(255,))
    for x in range(90,264,6): fg.d.line((x,145,x,160+((x//6)%3)*2),fill=pal['cd']+(255,))
    # glace lisse : reflets sur la plate-forme
    for x in range(100,250,22): fg.d.line((x,141,x+8,141),fill=SNOW)
    # congère au premier plan
    facet(fg,[(0,160),(40,150),(90,166),(130,180),(0,180)],pal['cl'])
    fg.snow(0.4); fg.outline()
    img.alpha_composite(fg.im)
    # ---- le dojo (glace + neige tassée, aucun bois)
    dj=Px(W,HH,9)
    d=dj.d
    ICE_W=(186,224,244,255); ICE_G=(128,180,216,255); ICE_P=(92,150,196,255)
    d.rectangle((52,104,150,112),fill=pal['cl']+(255,))          # socle / véranda
    d.rectangle((52,104,150,105),fill=SNOW)
    d.rectangle((62,80,140,104),fill=ICE_W)                        # murs de glace translucide
    for x in range(62,141,8): d.line((x,80,x,104),fill=ICE_G)      # « shoji » de glace
    for y in (87,95): d.line((62,y,140,y),fill=ICE_G)
    for x in (62,93,109,140): d.rectangle((x,80,x+1,104),fill=ICE_P)
    d.rectangle((95,86,108,104),fill=DEEP)                          # porte
    d.rectangle((97,92,106,104),fill=(60,120,150,255)); d.rectangle((99,95,104,104),fill=GLOW)
    for wx in (70,118,128): d.rectangle((wx,89,wx+5,93),fill=(240,214,140,255))   # fenêtres éclairées
    d.rectangle((78,89,83,93),fill=(240,214,140,255))
    # toit à larges avant-toits relevés (tuiles de neige tassée)
    ROOF=(150,190,225,255); ROOF_D=(110,150,196,255)
    d.polygon([(44,72),(52,79),(150,79),(158,72),(148,74),(138,62),(66,62),(56,74)],fill=ROOF)
    d.polygon([(66,62),(74,52),(130,52),(138,62)],fill=ROOF)
    d.polygon([(70,50),(76,53),(128,53),(134,50),(128,50),(124,46),(80,46),(76,50)],fill=ROOF)
    for y in range(64,79,3): d.line((54,y,150,y),fill=ROOF_D)
    for y in range(54,62,3): d.line((70,y,134,y),fill=ROOF_D)
    d.rectangle((96,40,99,46),fill=ROOF)                              # épi de faîtage
    # lanterne de glace éclairée
    d.line((154,78,154,82),fill=ICE_P); d.rectangle((152,83,156,89),fill=(255,214,120,255)); d.rectangle((153,84,155,88),fill=(255,240,190,255))
    dj.snow(0.5); dj.outline()
    img.alpha_composite(dj.im)
    # halo de la lanterne et de la porte
    gl=Image.new('RGBA',(W,HH),(0,0,0,0)); g=ImageDraw.Draw(gl)
    for r_,a in ((9,40),(6,60)):
        g.ellipse((154-r_,86-r_,154+r_,86+r_),fill=(255,214,120,a))
    img.alpha_composite(gl)
    # ---- torii de glace sur la plate-forme basse
    to=Px(W,HH,11); t=to.d
    for x in (108,128): t.rectangle((x,116,x+3,140),fill=pal['cl']+(255,))
    t.rectangle((104,122,135,124),fill=pal['cl']+(255,))
    t.polygon([(99,112),(103,116),(136,116),(140,112),(134,113),(105,113)],fill=pal['cl']+(255,))
    to.snow(0.5); to.outline(); img.alpha_composite(to.im)
    # ---- pingouins : le Maître et Pinpouin devant le dojo, les élèves sur la glace
    put(img,small('Ninja-Chinstrap_idle.png',17),122,112)
    put(img,small('Ninja-Chinstrap_idle.png',15,True),136,112)
    if students:
        for name,x,fl in (('tricks/etoile_ninja.png',160,False),('Ninja-Chinstrap_idle.png',176,True),('anim214/toupie_3.png',196,False),
                          ('Ninja-Chinstrap_fly.png',220,False),('Ninja-Chinstrap_idle.png',238,False),('feet/back_foot_1.png',254,True)):
            im=small(name,13,fl)
            yb=141 if 'etoile' not in name and 'fly' not in name else 128
            put(img,im,x,yb)
    return img
# ---------------------------------------------------------------- NIVEAUX
def ice_ground(s,f,x0,x1,pal=None):  # [2.32] s.w donne la largeur
    for x in range(x0,x1):
        y=int(round(f(x))); s.rect(x,y,x,HH-1,M)
def scene_niveaux():
    # [2.32] 240 × 180 (au lieu de 320) : Pinpouin et l'arche restent au
    # centre, même quand la tuile est presque carrée (écran 16:9)
    w=240
    img=sky(PAL['nuit'],w)
    s=Px(w,HH,21)
    f=lambda x: 96 if x<34 else (96+(x-34)*0.36 if x<150 else 96+116*0.36)
    ice_ground(s,f,0,w)
    s.texture(); s.snow(0.4); s.outline(); img.alpha_composite(s.im)
    a=Image.open(SP+'levels/decoration/arche_background.png').convert('RGBA'); b=Image.open(SP+'levels/decoration/arche_foreground.png').convert('RGBA')
    k=0.62
    for im in (a,b):
        im2=im.resize((int(192*k),int(192*k)),Image.BOX)
        p=im2.load()
        for y in range(im2.height):
            for x in range(im2.width):
                r,g,bb,al=p[x,y]; p[x,y]=(r,g,bb,255) if al>110 else (0,0,0,0)
        img.alpha_composite(im2,(118,int(f(170))-int(180*k)))
    sl=small('Ninja-Chinstrap_slide.png',34)
    sl=sl.rotate(-20,resample=Image.NEAREST,expand=True)
    put(img,sl,78,int(f(78))+4)
    d=ImageDraw.Draw(img)
    for y,l in ((0,10),(5,14),(10,8)): d.line((36,104+y,36+l,104+y),fill=H)
    return img
# ---------------------------------------------------------------- GLISSE LIBRE
def scene_libre():
    img=sky(PAL['nuit'])
    s=Px(W,HH,23)
    R=112; cx=160; by=164
    def f(x):
        dx=x-cx
        if abs(dx)<=40: return by
        u=abs(dx)-40
        if u<R: return by-(R-math.sqrt(max(0,R*R-u*u)))
        return by-R
    ice_ground(s,f,0,W)
    s.texture(); s.snow(0.35); s.outline(); img.alpha_composite(s.im)
    d=ImageDraw.Draw(img)
    for t in range(0,40,2):
        x=48+t*2.6; y=56-math.sin(t/40*math.pi)*26
        d.point((int(x),int(y)),fill=H)
    put(img,small('tricks/etoile_ninja.png',30),168,52)
    return img
# ---------------------------------------------------------------- CRÉATIONS
def scene_creations():
    # [2.32] 240 × 180 : la barre d'outils et le terrain tiennent au centre
    w=240
    img=Image.new('RGBA',(w,HH),(16,22,40,255)); d=ImageDraw.Draw(img)
    for x in range(0,w,12): d.line((x,0,x,HH),fill=(28,38,62,255))
    for y in range(0,HH,12): d.line((0,y,w,y),fill=(28,38,62,255))
    pts=[(46,104),(82,104),(112,126),(150,126),(176,112),(232,112)]
    s=Px(w,HH,31)
    def f(x):
        for (x0,y0),(x1,y1) in zip(pts,pts[1:]):
            if x0<=x<=x1: return y0+(y1-y0)*(x-x0)/(x1-x0)
        return None
    for x in range(46,232):
        y=f(x); s.rect(x,int(y),x,int(y)+22,M)
    s.rect(114,74,139,82,M)                 # plateforme flottante
    s.texture(); s.snow(0.3); s.outline(); img.alpha_composite(s.im)
    for (x,y) in pts:
        d.rectangle((x-3,y-3,x+3,y+3),fill=SNOW,outline=OUT)
    bx,by_=168,70                            # bloc à poser (pointillés) + curseur
    for k in range(0,26,3):
        for (x,y) in ((bx+k,by_),(bx+k,by_+10),(bx,by_+min(k,10)),(bx+25,by_+min(k,10))): d.point((x,y),fill=GLOW)
    cur=[(186,79),(186,93),(190,89),(193,96),(196,95),(193,88),(198,88)]
    d.polygon(cur,fill=SNOW,outline=OUT)
    d.line((54,104,54,84),fill=SNOW); d.polygon([(55,84),(66,88),(55,92)],fill=(120,220,140,255))
    put(img,small('Ninja-Chinstrap_idle.png',16),70,104)
    a=Image.open(SP+'levels/decoration/arche_foreground.png').convert('RGBA').resize((44,44),Image.BOX)
    p=a.load()
    for y in range(44):
        for x in range(44):
            r,g,b,al=p[x,y]; p[x,y]=(r,g,b,255) if al>110 else (0,0,0,0)
    img.alpha_composite(a,(196,112-42))
    d.rounded_rectangle((8,34,32,154),6,fill=(43,58,89,255),outline=(90,110,150,255))
    for i in range(5):
        y=40+i*23; sel=i==1
        d.rounded_rectangle((12,y,28,y+16),4,fill=(255,216,74,255) if sel else (30,42,68,255))
        c=(23,25,47,255) if sel else (200,220,240,255)
        if i==0: d.line((15,y+12,19,y+6,23,y+9,26,y+4),fill=c)
        if i==1: d.rectangle((15,y+5,25,y+11),outline=c)
        if i==2: d.ellipse((16,y+4,24,y+12),outline=c)
        if i==3: d.polygon([(15,y+5),(21,y+8),(15,y+11)],fill=c); d.polygon([(20,y+5),(26,y+8),(20,y+11)],fill=c)
        if i==4: d.line((17,y+13,17,y+3),fill=c); d.polygon([(18,y+3),(25,y+5),(18,y+8)],fill=c)
    return img
if __name__=='__main__':
    # Images des 4 tuiles du menu Solo (2.32), taille native : le jeu les
    # agrandit en « pixels nets » (filtre au plus proche).
    out=os.path.join(RACINE,'sprites','ui','menu_solo')
    os.makedirs(out,exist_ok=True)
    scene_niveaux().save(os.path.join(out,'solo_niveaux.png'))
    scene_libre().save(os.path.join(out,'solo_libre.png'))
    scene_creations().save(os.path.join(out,'solo_creations.png'))
    # DOJO : « plan serré » de nuit choisi par l'équipe (19/12) : recadré sur
    # le dojo, le torii et les élèves
    scene_dojo('nuit').crop((8,44,280,152)).save(os.path.join(out,'solo_dojo.png'))
    print('ok', out)
