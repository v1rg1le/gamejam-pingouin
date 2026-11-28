# Nettoyage des sons de Léo (avant le calage de volume d'integrate.py) :
#  1) passe-haut : le bruit de la pièce (room_tone_Sophie) est surtout du grave < 200 Hz
#  2) débruitage spectral doux avec le profil du room tone (plancher -20 dB : pas d'effet « robot »)
#  3) chute : son qui s'éloigne (fondu + aigus qui baissent), comme le « waaah » du jeu
import os, soundfile as sf, numpy as np, scipy.signal as ss
SR=48000
_x,_=sf.read(os.path.join(os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__)))),'sons_leo','room_tone_Sophie.flac')); _n=_x.mean(axis=1)
NP=1024
_,_,Zn=ss.stft(_n,SR,nperseg=NP); NOISE=np.abs(Zn).mean(axis=1,keepdims=True)
def highpass(m,fc):
    sos=ss.butter(4,fc,'highpass',fs=SR,output='sos'); return ss.sosfiltfilt(sos,m)
def denoise(m,over=1.6,floor=0.1):
    _,_,Z=ss.stft(m,SR,nperseg=NP); A=np.abs(Z)
    g=np.clip(1-over*NOISE/(A+1e-12),floor,1.0)
    g=ss.uniform_filter1d(g,5,axis=1) if hasattr(ss,'uniform_filter1d') else __import__('scipy.ndimage',fromlist=['x']).uniform_filter1d(g,5,axis=1)
    _,y=ss.istft(Z*g,SR,nperseg=NP); return y[:len(m)]
def away(m):
    n=len(m); t=np.linspace(0,1,n)
    env=np.where(t<0.35,1.0,np.exp(-(t-0.35)/0.65*3.2))      # ~ -28 dB à la fin
    # aigus qui baissent : mélange entre le son et une version filtrée
    sos=ss.butter(2,1200,'lowpass',fs=SR,output='sos'); lp=ss.sosfiltfilt(sos,m)
    mix=np.clip((t-0.25)/0.75,0,1)
    return (m*(1-mix)+lp*mix)*env
HP={'atterrissage':45,'chute':80,'glisse_boucle':60,'glisse_rapide_boucle':60}
def clean(name,m,loop=False):
    m=highpass(m,HP.get(name,100))
    m=denoise(m,over=1.2 if loop else 1.6,floor=0.25 if loop else 0.1)
    if name=='chute': m=away(m)
    return m
def floor_db(m):
    fr=int(SR*0.02); n=len(m)//fr; r=np.sqrt((m[:n*fr].reshape(n,fr)**2).mean(axis=1)+1e-12)
    return 20*np.log10(np.percentile(r,10)/r.max())
