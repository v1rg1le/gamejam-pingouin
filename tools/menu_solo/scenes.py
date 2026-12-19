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
#  4 images à la main : mêmes noms, même format (Niveaux 320 × 180, Créations 240 × 180, Glisse libre 320 × 180, dojo 272 × 108).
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

# ---------------------------------------------------------------- GLACE DES NIVEAUX
# [2.33] « la glace des plateformes des boutons Niveaux, Glisse libre et
# Créations dans le même genre que la glace des vrais niveaux » (équipe,
# 19/12) : on reprend le style IceStyle du jeu (src/autoload/IceStyle.gd) :
#   - corps bleu ICE_BODY uni avec de grandes facettes très discrètes
#     (comme le shader ice_body : ± 2,5 % de luminosité, fines fissures claires) ;
#   - fin contour ICE_RIM sur les flancs et dessous ;
#   - dessus : les rangées de l'image ice_surface.png (liseré, neige blanche,
#     couche claire qui s'efface), à demi-échelle comme Pinpouin.
ICE_BODY=(133,186,227); ICE_RIM=(69,120,179)
SURF=[(-1,(76,128,186,255)),(0,(248,253,255,255)),(1,(235,245,254,255)),(2,(235,245,254,255)),
      (3,(214,231,249,255)),(4,(170,208,238,230)),(5,(206,238,252,140)),(6,(206,238,252,56))]
def _cells(w,h,size,seed):
    r=random.Random(seed); pts=[]
    for gy in range(-1,h//size+2):
        for gx in range(-1,w//size+2):
            pts.append(((gx+r.random())*size*1.4,(gy+r.random())*size*0.8,(r.random()-0.5)*2))
    return pts
def real_ice(img,top,x0,x1,bottom=None,seed=1,size=46):
    W_,H_=img.size; px=img.load()
    cells=_cells(W_,H_,size,seed)
    def shade(x,y):
        q=(x//2*2,y//2*2); best=1e9; sec=1e9; v=0
        for cx,cy,sv in cells:
            d=(q[0]-cx)**2+(q[1]-cy)**2
            if d<best: sec=best; best=d; v=sv
            elif d<sec: sec=d
        crack=(math.sqrt(sec)-math.sqrt(best))<1.6
        k=1+0.05*v+(0.05 if crack else 0)
        return tuple(min(255,int(c*k)) for c in ICE_BODY)+(255,)
    tops={}
    for x in range(max(0,x0),min(W_,x1)):
        y0=int(round(top(x))); yb=H_ if bottom is None else int(round(bottom(x)))
        tops[x]=y0
        for y in range(max(0,y0),min(H_,yb)):
            px[x,y]=shade(x,y)
        if bottom is not None and 0<=yb<H_: px[x,yb]=ICE_RIM+(255,)
    # flancs : fin contour
    for x in (max(0,x0),min(W_,x1)-1):
        if x in tops:
            yb=H_ if bottom is None else int(round(bottom(x)))
            for y in range(max(0,tops[x]),min(H_,yb)): px[x,y]=ICE_RIM+(255,)
    # dessus : neige (mélange avec l'alpha de chaque rangée)
    for x,y0 in tops.items():
        prev=tops.get(x-1,y0)
        for yy in range(min(prev,y0),max(prev,y0)+1):   # pentes : pas de trou dans la neige
            for dy,c in SURF[:2]:
                if 0<=yy+dy<H_: px[x,yy+dy]=c
        for dy,c in SURF:
            y=y0+dy
            if 0<=y<H_:
                a=c[3]/255; o=px[x,y]
                px[x,y]=tuple(int(c[i]*a+o[i]*(1-a)) for i in range(3))+(255,)
def far_glacier(img,pal,seed=4):
    # silhouettes lointaines (glacier de nuit), pour donner de la profondeur
    d=ImageDraw.Draw(img); r=random.Random(seed); W_,H_=img.size
    for layer,(base,col) in enumerate(((112,pal['far']),(128,pal['far2']))):
        pts=[(0,H_)]; x=0
        while x<=W_+20:
            pts.append((x,base-r.randrange(0,26 if layer==0 else 14))); x+=r.randrange(10,24)
        pts.append((W_,H_)); d.polygon(pts,fill=col+(255,))
def catmull(pts,steps=24):
    out=[]
    P=[pts[0]]+pts+[pts[-1]]
    for i in range(1,len(P)-2):
        p0,p1,p2,p3=P[i-1],P[i],P[i+1],P[i+2]
        for k in range(steps):
            t=k/steps; t2=t*t; t3=t2*t
            out.append(tuple(0.5*((2*p1[j])+(-p0[j]+p2[j])*t+(2*p0[j]-5*p1[j]+4*p2[j]-p3[j])*t2+(-p0[j]+3*p1[j]-3*p2[j]+p3[j])*t3) for j in range(2)))
    out.append(pts[-1]); return out
def curve_fn(pts):
    c=sorted(catmull(pts),key=lambda p:p[0])
    def f(x):
        for (x0,y0),(x1,y1) in zip(c,c[1:]):
            if x0<=x<=x1: return y0 if x1==x0 else y0+(y1-y0)*(x-x0)/(x1-x0)
        return c[0][1] if x<c[0][0] else c[-1][1]
    return f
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
def _shrink(path,k,rot=0):
    im=Image.open(SP+path).convert('RGBA'); im=im.crop(im.getbbox())
    im=im.resize((max(1,round(im.width*k)),max(1,round(im.height*k))),Image.BOX)
    p=im.load()
    for y in range(im.height):
        for x in range(im.width):
            r,g,b,a=p[x,y]; p[x,y]=(r,g,b,255) if a>110 else (0,0,0,0)
    return im.rotate(rot,resample=Image.NEAREST,expand=True) if rot else im
def ice_block(img,cx,cy,w,h,seed=1):
    """[2.35] Bloc-prise du grappin comme en jeu (IceStyle._reshape_fish) :
    rocher de glace à 8-11 côtés, dessus irrégulier (rentré de 0 à 18 %),
    dessous et côtés presque droits ; glace des niveaux, neige dessus.
    Renvoie le point le plus bas (là où le grappin accroche)."""
    r=random.Random(seed); n=r.randint(8,11); st=r.random()*math.tau; pts=[]
    for k in range(n):
        a=st+(k+r.uniform(-0.3,0.3))*math.tau/n; dx,dy=math.cos(a),math.sin(a)
        ins=r.uniform(0.82,1.0) if dy<-0.2 else r.uniform(0.96,1.0)
        pts.append((a%math.tau,(cx+dx*w/2*ins, cy+dy*h/2*ins)))
    pts.sort(); poly=[p for _,p in pts]
    m=Image.new('L',img.size,0); ImageDraw.Draw(m).polygon(poly,fill=255)
    mp=m.load(); px=img.load(); W_,H_=img.size
    cells=_cells(W_,H_,22,seed)
    def shade(x,y):
        best=1e9; sec=1e9; v=0
        for ccx,ccy,sv in cells:
            dd=(x-ccx)**2+(y-ccy)**2
            if dd<best: sec=best; best=dd; v=sv
            elif dd<sec: sec=dd
        k=1+0.05*v+(0.05 if (math.sqrt(sec)-math.sqrt(best))<1.4 else 0)
        return tuple(min(255,int(c*k)) for c in ICE_BODY)+(255,)
    x0,x1=int(cx-w/2)-2,int(cx+w/2)+3; y0,y1=int(cy-h/2)-2,int(cy+h/2)+3
    for y in range(max(0,y0),min(H_,y1)):
        for x in range(max(0,x0),min(W_,x1)):
            if mp[x,y]:
                edge=any(not (0<=x+a<W_ and 0<=y+b<H_ and mp[x+a,y+b]) for a,b in ((1,0),(-1,0),(0,1),(0,-1)))
                px[x,y]=(ICE_RIM+(255,)) if edge else shade(x,y)
    for x in range(max(0,x0),min(W_,x1)):
        top=None
        for y in range(max(0,y0),min(H_,y1)):
            if mp[x,y]: top=y; break
        if top is None: continue
        for dy,c in SURF[1:6]:
            y=top+dy
            if 0<=y<H_ and mp[x,y]:
                a=c[3]/255; o=px[x,y]; px[x,y]=tuple(int(c[i]*a+o[i]*(1-a)) for i in range(3))+(255,)
    lo=max(poly,key=lambda p:p[1]); return (int(lo[0]),int(lo[1]))
def scene_niveaux():
    # [2.35] Version « 1. L'accroche en plein saut » choisie par l'équipe (19/12,
    # planche 15) : même ciel de nuit que GLISSE LIBRE ; Pinpouin à gauche qui
    # vient de quitter un tremplin et d'accrocher au grappin le bloc de glace
    # habituel, au-dessus du vide ; la réception à droite.
    #   avant (2.34) : vrai fond des niveaux + rubans de glace + saut
    img=sky(PAL['nuit']); far_glacier(img,PAL['nuit']); d=ImageDraw.Draw(img)
    f1=curve_fn([(-10,102),(10,118),(48,120),(70,108)]); real_ice(img,f1,0,71,seed=1,size=40)
    f2=curve_fn([(236,138),(276,146),(326,142),(340,150)]); real_ice(img,f2,236,W,seed=2,size=40)
    a=ice_block(img,170,44,62,40,3)
    for t in range(0,20,2):          # le saut depuis le tremplin, en pointillés
        u=t/20; d.point((int(70+u*40),int(108-math.sin(u*math.pi*0.8)*24)),fill=H)
    # la chaîne et le crochet du grappin, du bloc jusqu'à Pinpouin
    pos=(112,92)
    link=_shrink('actors/grapin/link_redraw.png',0.42)
    n=max(1,int(math.hypot(pos[0]-a[0],pos[1]-a[1])/4))
    l=link.rotate(-math.degrees(math.atan2(pos[1]-a[1],pos[0]-a[0]))+90,resample=Image.NEAREST,expand=True)
    for k in range(n+1):
        x=a[0]+(pos[0]-a[0])*k/n; y=a[1]+(pos[1]-a[1])*k/n
        img.alpha_composite(l,(int(x-l.width/2),int(y-l.height/2)))
    hk=_shrink('actors/grapin/hook_redraw.png',0.42); img.alpha_composite(hk,(a[0]-hk.width//2,a[1]-hk.height//2))
    p=small('Ninja-Chinstrap_fly.png',24).rotate(-35,resample=Image.NEAREST,expand=True)
    put(img,p,pos[0],pos[1]+p.height//2)
    return img
# ---------------------------------------------------------------- GLISSE LIBRE
def scene_libre():
    # [2.33] half-pipe dans la glace des vrais niveaux
    img=sky(PAL['nuit']); far_glacier(img,PAL['nuit'])
    R=112; cx=160; by=164
    def f(x):
        dx=x-cx
        if abs(dx)<=40: return by
        u=abs(dx)-40
        if u<R: return by-(R-math.sqrt(max(0,R*R-u*u)))
        return by-R
    real_ice(img,f,0,W,seed=9,size=60)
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
    # [2.33] le terrain passe en douceur par les poignées (comme le créateur),
    # dans la glace des vrais niveaux
    f=curve_fn(pts)
    real_ice(img,f,46,232,bottom=lambda x: f(x)+24,seed=11,size=30)
    fp=lambda x: 74
    real_ice(img,fp,114,140,bottom=lambda x: 82,seed=12,size=20)   # plateforme flottante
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
# ---------------------------------------------------------------- AVALANCHE
def scene_avalanche():
    # [AVALANCHE 2.39] 240 × 180 : une pente de glace qui descend vers la
    # droite, l'avalanche qui déboule à gauche (rouleau de neige + poudre) et
    # trois Pinpouin qui fuient devant (le plus en danger juste au bord).
    w=240
    img=sky(PAL['nuit'],W=w); far_glacier(img,PAL['nuit'],seed=6)
    f=curve_fn([(-20,70),(60,92),(140,118),(200,132),(260,146)])
    real_ice(img,f,0,w,seed=13,size=40)
    d=ImageDraw.Draw(img); r=random.Random(21)
    # le corps de l'avalanche (derrière son front, à gauche)
    body=[(0,10)]
    for x in range(0,92,4):
        body.append((x,int(f(x)-62+6*math.sin(x*0.25))))
    body+= [(92,int(f(92))),(0,int(f(0)))]
    d.polygon(body,fill=(206,222,248,255))
    # le rouleau : boules de neige au front
    for i in range(22):
        rr=r.randint(7,15); x=r.randint(48,98); y=int(f(x))-r.randint(6,58)
        d.ellipse((x-rr,y-rr,x+rr,y+rr),fill=(248,252,255,255) if i%3 else (214,228,250,255))
    # la poudre projetée devant
    for i in range(46):
        x=r.randint(96,150); y=int(f(x))-r.randint(8,70); a=r.randint(1,3)
        d.ellipse((x-a,y-a,x+a,y+a),fill=(238,246,255,255))
    # trois Pinpouin qui fuient (de profil, en glisse), de plus en plus loin
    for x,sz in ((118,15),(160,16),(205,17)):
        p=small('Ninja-Chinstrap_slide.png',sz)
        ang=-math.degrees(math.atan2(f(x+6)-f(x-6),12))
        p=p.rotate(ang,resample=Image.NEAREST,expand=True)
        put(img,p,x,int(f(x))+2)
    return img
if __name__=='__main__':
    # Images des 4 tuiles du menu Solo (2.32), taille native : le jeu les
    # agrandit en « pixels nets » (filtre au plus proche).
    out=os.path.join(RACINE,'sprites','ui','menu_solo')
    os.makedirs(out,exist_ok=True)
    scene_niveaux().save(os.path.join(out,'solo_niveaux.png'))
    scene_libre().save(os.path.join(out,'solo_libre.png'))
    scene_creations().save(os.path.join(out,'solo_creations.png'))
    scene_avalanche().save(os.path.join(out,'solo_avalanche.png'))   # [AVALANCHE 2.39]
    # DOJO : « plan serré » de nuit choisi par l'équipe (19/12) : recadré sur
    # le dojo, le torii et les élèves
    scene_dojo('nuit').crop((8,44,280,152)).save(os.path.join(out,'solo_dojo.png'))
    print('ok', out)
