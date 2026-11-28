# Prépare les sons de Léo choisis par l'équipe pour assets/sfx :
#  - noms du jeu (atterissage -> atterrissage, ui_clic.wav -> ui_clic_01…)
#  - mono 44,1 kHz 16 bits, même volume perçu que le son provisoire remplacé
#  - silence de tête coupé, petits fondus (pas de clic), pic max -1 dBFS
#  - boucles : les 2 prises enchaînées en fondu + raccord fin -> début en fondu
import soundfile as sf, numpy as np, glob, os, sys
sys.path.insert(0,os.path.dirname(os.path.abspath(__file__))); import clean as C   # nettoyage (passe-haut, débruitage, chute qui s'éloigne)
R=os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))+'/'
P=R+'assets/sfx_provisoire/'; L=R+'sons_leo/'
D=R+'assets/sfx/'; os.makedirs(D,exist_ok=True); SR=44100
def load(f, name=None, loop=False):
    x,sr=sf.read(f,always_2d=True); m=x.mean(axis=1)
    if name: m=C.clean(name,m,loop)   # seulement pour les sons de Léo (48 kHz)
    if sr!=SR: n=int(len(m)*SR/sr); m=np.interp(np.linspace(0,len(m)-1,n),np.arange(len(m)),m)
    return m
def act_rms(m):
    fr=int(SR*0.02); n=max(len(m)//fr,1); r=np.sqrt((m[:n*fr].reshape(n,fr)**2).mean(axis=1)+1e-12)
    return np.sqrt((r[r>r.max()*0.1]**2).mean())
def target(name):
    fs=sorted(glob.glob(P+name+'_0*.wav')) or [P+name+'.wav']
    return np.mean([act_rms(load(f)) for f in fs])
def trim(m):
    fr=int(SR*0.005); env=np.array([np.abs(m[i:i+fr]).max() for i in range(0,len(m),fr)])
    on=np.nonzero(env>env.max()*0.03)[0]; s=max(on[0]*fr-int(SR*0.01),0); tl=np.nonzero(env>env.max()*0.003)[0]
    e=tl[-1]*fr+int(SR*0.06)               # fin : on coupe le silence de queue (garde 60 ms)
    m=m[s:min(e,len(m))].copy(); k=int(SR*0.003); m[:k]*=np.linspace(0,1,k); k=min(int(SR*0.06),len(m)//3); m[-k:]*=np.linspace(1,0,k); return m
def xfade_join(a,b,t=0.4):
    k=int(SR*t); w=np.linspace(0,1,k); return np.concatenate([a[:-k], a[-k:]*np.sqrt(1-w)+b[:k]*np.sqrt(w), b[k:]])
def make_loop(parts,t=0.6):
    m=parts[0]
    for p in parts[1:]: m=xfade_join(m,p)
    k=int(SR*t); w=np.linspace(0,1,k)
    head=m[:k]*np.sqrt(w)+m[-k:]*np.sqrt(1-w)   # la fin se fond dans le début
    return np.concatenate([head, m[k:-k]])
# [1.94 bis] gain en plus sur certains sons (choix de l'équipe à l'écoute), avec
# un limiteur doux (tanh) : plus fort sans saturer.
# grappin_accroche : +4 dB par rapport à la 1.94 (le « gling » du lancer le couvrait ; le lancer est
# aussi baissé de 3 dB dans HookingInAirState).
EXTRA_DB={'grappin_accroche':2.7}   # = +4 dB par rapport à la 1.94 (où le pic plafonnait déjà le son 1,3 dB sous sa cible)
def louder(m,target):
    # limiteur doux : y = 0,89·tanh(d·m/pic) ; on cherche la « pression » d qui
    # donne le volume voulu (le pic reste sous 0,89, soit -1 dB)
    pk=np.abs(m).max()
    lo,hi=0.05,40.0
    for _ in range(40):
        d=(lo+hi)/2; y=0.89*np.tanh(d*m/pk)
        if act_rms(y)<target: lo=d
        else: hi=d
    return 0.89*np.tanh(lo*m/pk)

def save(m,path,tgt):
    m=m*(tgt/act_rms(m)); pk=np.abs(m).max()
    if pk>0.89: m*=0.89/pk
    sf.write(path,m,SR,subtype='PCM_16'); return 20*np.log10(act_rms(m)/tgt)
# sons courts : nom du jeu -> fichiers de Léo
short={'atterrissage':['atterissage_01','atterissage_02','atterissage_03','atterissage_04'],
'chute':['chute_01','chute_02'],'figure_whoosh':['figure_whoosh_01','figure_whoosh_02'],
'figure_ok':['figure_ok_01','figure_ok_02'],'vrille':['vrille_01','vrille_02'],
'grappin_lancer':['grappin_lancer_01','grappin_lancer_02'],
'grappin_accroche':['grappin_accroche_01','grappin_accroche_02'],   # le 03 = doublon du 01
'decompte_bip':['decompte_bip_01'],'decompte_go':['decompte_go_01','decompte_go_02','decompte_go_03'],
'arrivee':['arrivee_01'],'maitre_clin':['maitre_clin_01'],'ui_clic':['ui_clic','ui_clic_02']}
for name,fl in short.items():
    tg=target(name)
    for i,f in enumerate(fl,1):
        m=trim(load(L+f+'.flac',name))
        if name in EXTRA_DB: m=louder(m,tg*10**(EXTRA_DB[name]/20))
        e=save(m,f'{D}{name}_{i:02d}.wav',tg*10**(EXTRA_DB.get(name,0.0)/20))
        print(f'{name}_{i:02d}  <- {f}  écart volume {e:+.1f} dB')
# [1.94] sons ajoutés au jeu (choix de l'équipe du 28/11) : nom du jeu -> (son
# provisoire dont on prend le volume, fichiers de Léo). Les sauts 3 et 4 de Léo
# sont des voix : ils complètent les « hop ».
extra={'voix_hop':('saut',['voix_hop_01','voix_hop_02','voix_hop_03','voix_hop_04','voix_hop_05','saut_03','saut_04']),
'voix_aie':('chute',['voix_aie_01','voix_aie_02','voix_aie_03','voix_aie_04']),
'voix_joie':('record',['voix_joie_01','voix_joie_02','voix_joie_03','voix_joie_04']),
'grappin_tirer':('grappin_lancer',['grappin_tirer_01','grappin_tirer_02']),
'grappin_rate':('grappin_lacher',['grappin_rate_01','grappin_rate_02']),
'glace_craquement':('atterrissage',['glace_craquement_01']),
'freinage':('boost',['freinage_01']),
'titre_start':('record',['titre_start_01'])}
for name,(ref,fl) in extra.items():
    tg=target(ref)
    for i,f in enumerate(fl,1):
        e=save(trim(load(L+f+'.flac',name)),f'{D}{name}_{i:02d}.wav',tg)
        print(f'{name}_{i:02d}  <- {f}  (volume de {ref})')
for name in ['glisse_boucle','glisse_rapide_boucle']:
    parts=[load(f,name,True) for f in sorted(glob.glob(L+name+'_0*.flac'))]
    m=make_loop(parts); save(m,D+name+'.wav',target(name))
    print(name, f'{len(m)/SR:.1f} s', 'raccord', abs(m[-1]-m[0]))
