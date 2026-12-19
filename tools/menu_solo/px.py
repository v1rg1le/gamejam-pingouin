# Petit outil de pixel art dans le style des décors de Pinpouin (igloo, glaçons).
from PIL import Image, ImageDraw
import random
OUT=(43,58,89,255); D=(68,162,190,255); M=(102,180,210,255); L=(158,208,238,255)
H=(223,243,254,255); SNOW=(248,253,255,255); DEEP=(18,26,50,255); DEEP2=(32,44,78,255)
GLOW=(170,240,255,255); GLOW2=(110,210,240,255); GOLD=(255,214,77,255); GOLD2=(214,150,40,255)
T=(0,0,0,0)
class Px:
    def __init__(s,w=64,h=64,seed=1):
        s.im=Image.new('RGBA',(w,h),T); s.d=ImageDraw.Draw(s.im); s.r=random.Random(seed); s.w=w; s.h=h
        s.ice=Image.new('L',(w,h),0); s.di=ImageDraw.Draw(s.ice)   # masque « glace à texturer »
    def poly(s,pts,c,ice=True):
        s.d.polygon(pts,fill=c)
        if ice: s.di.polygon(pts,fill=255)
        else: s.di.polygon(pts,fill=0)
    def rect(s,x0,y0,x1,y1,c,ice=True):
        s.d.rectangle((x0,y0,x1,y1),fill=c); s.di.rectangle((x0,y0,x1,y1),fill=255 if ice else 0)
    def ell(s,b,c,ice=True):
        s.d.ellipse(b,fill=c); s.di.ellipse(b,fill=255 if ice else 0)
    def px(s,x,y,c):
        if 0<=x<s.w and 0<=y<s.h: s.im.putpixel((x,y),c)
    def get(s,x,y):
        if 0<=x<s.w and 0<=y<s.h: return s.im.getpixel((x,y))
        return T
    def texture(s):
        # glace : stries verticales claires / foncées comme ice_1.png
        p=s.im.load(); m=s.ice.load()
        cols={}
        for x in range(s.w):
            cols[x]=s.r.choice([M,M,M,L,D])
        for y in range(s.h):
            for x in range(s.w):
                if m[x,y]==255 and p[x,y]==M:
                    c=cols[x]
                    if s.r.random()<0.06: c=s.r.choice([L,D,M])
                    p[x,y]=c
        # bord gauche clair, bord droit foncé (lumière venant de gauche)
        for y in range(s.h):
            for x in range(s.w):
                if m[x,y]==255 and p[x,y][3]:
                    if x>0 and p[x-1,y][3]==0: p[x,y]=H
                    elif x<s.w-1 and p[x+1,y][3]==0: p[x,y]=D
    def snow(s,drip=0.45):
        p=s.im.load(); m=s.ice.load(); new=[]
        for y in range(1,s.h):
            for x in range(s.w):
                if p[x,y][3] and p[x,y-1][3]==0 and p[x,y] not in (DEEP,DEEP2,GLOW,GLOW2):
                    new.append((x,y))
        for x,y in new:
            p[x,y]=SNOW
            if y+1<s.h and p[x,y+1][3] and p[x,y+1] not in (DEEP,DEEP2,GLOW,GLOW2): p[x,y+1]=H
            if s.r.random()<drip:
                n=s.r.choice([1,2,2,3])
                for k in range(2,2+n):
                    if y+k<s.h and p[x,y+k][3] and p[x,y+k] not in (DEEP,GLOW): p[x,y+k]=H
    def outline(s):
        p=s.im.load(); add=[]
        for y in range(s.h):
            for x in range(s.w):
                if p[x,y][3]==0:
                    for dx,dy in ((1,0),(-1,0),(0,1),(0,-1)):
                        xx,yy=x+dx,y+dy
                        if 0<=xx<s.w and 0<=yy<s.h and p[xx,yy][3] and p[xx,yy]!=OUT:
                            add.append((x,y)); break
        for q in add: p[q]=OUT
    def ground(s,y0,x0=2,x1=None):
        x1=s.w-3 if x1 is None else x1
        s.d.rectangle((x0,y0,x1,y0+1),fill=SNOW)
        for x in range(x0,x1+1):
            if s.r.random()<0.3: s.px(x,y0-1,SNOW)
        s.d.line((x0+1,y0+2,x1-1,y0+2),fill=H)
    def big(s,k): return s.im.resize((s.w*k,s.h*k),Image.NEAREST)
