import numpy as np, cv2
exec(open('gen_tex.py').read().split('# --- marble checker')[0])
y,x=np.mgrid[0:N,0:N].astype(np.float32)/N
def grout_mask(n,width):
    gx=np.minimum((x*n)%1,1-(x*n)%1); gy=np.minimum((y*n)%1,1-(y*n)%1)
    return np.clip(1-np.minimum(gx,gy)/width,0,1)
# --- wall tiles: mint ceramic 8x8 per texture, slight per-tile variation, grime toward bottom handled in-game
g=grout_mask(8,0.035)
tid=((x*8).astype(int)*13+(y*8).astype(int)*7)%17/17.0
base=np.array([205,222,196],np.float32)*(0.95+0.06*tid)[...,None]*(0.97+0.04*fbm(N,32,3,5))[...,None]
grime=fbm(N,6,5,8)
alb=base*(1-g[...,None])+np.array([120,130,128],np.float32)*g[...,None]
alb*= (1-0.12*np.clip(grime-0.5,0,1))[...,None]
save('tile_wall_albedo.jpg',np.clip(alb,0,255).astype(np.uint8))
bevel=cv2.GaussianBlur(g.astype(np.float32),(0,0),2.5)
save('tile_wall_normal.png',normal_from_h((-bevel+fbm(N,64,2,9)*0.03).astype(np.float32),5))
r=(0.08+0.6*g+0.15*np.clip(grime-0.5,0,1))*255; save('tile_wall_orm.png',np.stack([np.zeros_like(r),r,np.full_like(r,255)],-1).astype(np.uint8))
# --- floor tiles: small grey/anthracite 16x16 with dirt
g=grout_mask(16,0.05)
tid=((x*16).astype(int)*31+(y*16).astype(int)*17)%23/23.0
dirt=fbm(N,5,6,20)
base=np.array([92,95,98],np.float32)*(0.85+0.25*tid)[...,None]
alb=base*(1-g[...,None])+np.array([55,60,62],np.float32)*g[...,None]
alb*=(0.8+0.3*dirt)[...,None]
alb+=np.array([0,20,40],np.float32)*np.clip(dirt-0.6,0,1)[...,None]*2   # yellowish stains (BGR)
save('tile_floor_albedo.jpg',np.clip(alb,0,255).astype(np.uint8))
save('tile_floor_normal.png',normal_from_h((-cv2.GaussianBlur(g.astype(np.float32),(0,0),1.5)+fbm(N,48,3,21)*0.05).astype(np.float32),5))
r=(0.25+0.5*g+0.25*(1-dirt))*255; save('tile_floor_orm.png',np.stack([np.zeros_like(r),np.clip(r,0,255),np.full_like(r,255)],-1).astype(np.uint8))
# --- supermarket vinyl: light speckled 2x2 big tiles
g=grout_mask(2,0.006)
spk=(np.random.default_rng(3).random((N,N))>0.985).astype(np.float32)
spk=cv2.GaussianBlur(spk,(0,0),0.7)
tid=((x*2).astype(int)+(y*2).astype(int))%2
base=np.where(tid[...,None]==0,np.array([214,218,220],np.float32),np.array([196,204,210],np.float32))
alb=base*(0.95+0.08*fbm(N,12,4,30))[...,None]-spk[...,None]*np.array([90,90,80])
alb=alb*(1-g[...,None])+np.array([150,150,150])*g[...,None]
save('vinyl_albedo.jpg',np.clip(alb,0,255).astype(np.uint8))
save('vinyl_normal.png',normal_from_h((-g*0.6+fbm(N,64,2,31)*0.04).astype(np.float32),4))
# --- brushed metal normal
br=cv2.GaussianBlur(np.random.default_rng(5).random((N,N)).astype(np.float32),(0,0),sigmaX=12,sigmaY=0.6)
save('brushed_normal.png',normal_from_h(br,6))
# --- product label atlas: 4x4 cells
labels=[("FASOLA",(40,90,200)),("GROCH",(40,160,60)),("KAPUSTA",(60,150,120)),("CEBULA",(80,120,210)),
        ("BOB XXL",(30,60,150)),("SOCZEWICA",(40,120,200)),("MLEKO",(220,160,60)),("JAJA",(140,200,230)),
        ("CHILI",(30,30,200)),("KALAFIOR",(200,220,220)),("BROKUL",(50,140,40)),("GAZ-COLA",(30,30,160)),
        ("SER",(60,200,240)),("BIGOS",(30,80,140)),("RZODKIEW",(120,60,200)),("CHRUPKI",(40,180,230))]
A=np.zeros((1024,1024,3),np.uint8)
for i,(t,c) in enumerate(labels):
    cx,cy=(i%4)*256,(i//4)*256
    cell=np.full((256,256,3),c,np.uint8)
    cv2.rectangle(cell,(0,150),(256,256),tuple(int(v*0.55) for v in c),-1)
    cv2.rectangle(cell,(0,140),(256,152),(255,255,255),-1)
    cv2.circle(cell,(128,80),46,(255,255,255),-1)
    cv2.circle(cell,(128,80),38,tuple(int(255-v*0.3) for v in c),-1)
    fs=1.25 if len(t)<=6 else 0.95 if len(t)<=8 else 0.8
    (tw,th),_=cv2.getTextSize(t,cv2.FONT_HERSHEY_DUPLEX,fs,3)
    cv2.putText(cell,t,((256-tw)//2,212),cv2.FONT_HERSHEY_DUPLEX,fs,(255,255,255),3,cv2.LINE_AA)
    cv2.putText(cell,"PROMOCJA",(78,240),cv2.FONT_HERSHEY_SIMPLEX,0.5,(200,240,255),1,cv2.LINE_AA)
    A[cy:cy+256,cx:cx+256]=cell
cv2.imwrite('game/textures/labels_atlas.jpg',A,[cv2.IMWRITE_JPEG_QUALITY,88])
# --- watermelon stripes
s=(np.sin((x*14+np.sin(y*12)*0.15)*np.pi*2)>0.2).astype(np.float32)
s=cv2.GaussianBlur(s,(0,0),3)
alb=np.array([40,120,40],np.float32)*(1-s[...,None])+np.array([30,70,20],np.float32)*s[...,None]
save('melon_albedo.jpg',cv2.resize(np.clip(alb,0,255).astype(np.uint8),(256,256)))
# --- toilet sign / poster
P=np.full((256,512,3),(40,40,200),np.uint8)
cv2.putText(P,"WC",(170,170),cv2.FONT_HERSHEY_DUPLEX,4.0,(255,255,255),10,cv2.LINE_AA)
cv2.imwrite('game/textures/sign_wc.jpg',P)
P=np.full((256,1024,3),(30,180,240),np.uint8)
cv2.putText(P,"SUPER SAM",(90,170),cv2.FONT_HERSHEY_DUPLEX,3.6,(30,30,200),12,cv2.LINE_AA)
cv2.putText(P,"SUPER SAM",(90,170),cv2.FONT_HERSHEY_DUPLEX,3.6,(255,255,255),4,cv2.LINE_AA)
cv2.imwrite('game/textures/sign_market.jpg',P)
print('ok')
