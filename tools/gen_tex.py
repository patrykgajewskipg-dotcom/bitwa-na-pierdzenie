import numpy as np, cv2
N=1024; rng=np.random.default_rng(7)
def tile_noise(n,cells,seed):
    r=np.random.default_rng(seed); g=r.random((cells,cells)).astype(np.float32)
    g=np.tile(g,(3,3)); big=cv2.resize(g,(n*3,n*3),interpolation=cv2.INTER_CUBIC)
    return big[n:2*n,n:2*n]
def fbm(n,base,oct,seed,pers=0.5):
    s=np.zeros((n,n),np.float32); a=1; t=0
    for o in range(oct):
        s+=a*tile_noise(n,base*2**o,seed+o); t+=a; a*=pers
    return s/t
def normal_from_h(h,strength):
    h=np.pad(h,2,mode="wrap")
    gx=cv2.Sobel(h,cv2.CV_32F,1,0,ksize=3); gy=cv2.Sobel(h,cv2.CV_32F,0,1,ksize=3)
    nx=-gx*strength; ny=-gy*strength; nz=np.ones_like(h); l=np.sqrt(nx*nx+ny*ny+nz*nz)
    n=np.stack([nz/l, -ny/l, nx/l],-1)  # BGR order: B=z, G=y, R=x  (OpenGL style y up -> flip)
    return ((n[2:-2,2:-2]*0.5+0.5)*255).astype(np.uint8)
def save(name,img): cv2.imwrite(f'game/textures/{name}',img,[cv2.IMWRITE_JPEG_QUALITY,90] if name.endswith('jpg') else [])
# --- marble checker tiles (2x2 tiles per texture)
y,x=np.mgrid[0:N,0:N].astype(np.float32)/N
turb=fbm(N,4,6,1)
def marble(seed,base,vein,dark):
    t=fbm(N,3,6,seed)
    v=np.abs(np.sin((x*3+y*5+t*6)*np.pi))**0.25
    v2=np.abs(np.sin((x*7-y*2+fbm(N,5,5,seed+20)*5)*np.pi))**0.12
    m=np.clip(v*0.6+v2*0.4,0,1)
    col=np.array(base,np.float32)*(0.9+0.1*fbm(N,8,4,seed+40))[...,None]
    veinc=np.array(vein,np.float32)
    k=(1-m)[...,None]
    return col*(1-k)+veinc*k
w=marble(3,(235,236,240),(120,125,135),False)   # BGR
b=marble(9,(28,26,25),(170,175,180),True)
tile=((x*2).astype(int)+(y*2).astype(int))%2
alb=np.where(tile[...,None]==0,w,b)
# grout
gu=np.minimum(np.abs(((x*2)%1)-0.0),np.abs(((x*2)%1)-1.0)); gv=np.minimum(np.abs(((y*2)%1)),np.abs(((y*2)%1)-1))
g=np.minimum(gu,gv); grout=np.clip(1-g/0.004,0,1)
alb=alb*(1-grout[...,None])+np.array([150,155,160])*grout[...,None]
save('marble_albedo.jpg',np.clip(alb,0,255).astype(np.uint8))
h=-grout*1.0+fbm(N,32,3,50)*0.02
save('marble_normal.png',normal_from_h(h.astype(np.float32),6))
rough=(0.12+0.5*grout+0.08*fbm(N,16,4,60))*255   # ORM: R=AO G=rough B=metal
orm=np.stack([np.zeros_like(rough), rough, np.full_like(rough,255*(1-0.15*grout))],-1)  # BGR -> B=metal0,G=rough,R=AO
save('marble_orm.png',np.clip(orm,0,255).astype(np.uint8))
# --- plaster / damask wall
p=fbm(N,16,6,70)
pat=(np.sin(x*2*np.pi*8)*np.sin(y*2*np.pi*8))
dam=np.clip((np.abs(np.sin(x*np.pi*8+np.cos(y*np.pi*16)*0.8))<0.12)*1.0,0,1)
dam=cv2.GaussianBlur(dam.astype(np.float32),(0,0),2)
base=np.array([58,40,110],np.float32)  # deep burgundy BGR
alb=base*(0.85+0.3*p)[...,None]+np.array([8,22,34])*dam[...,None]
save('wall_albedo.jpg',np.clip(alb,0,255).astype(np.uint8))
save('wall_normal.png',normal_from_h((p*0.6+dam*0.4).astype(np.float32),3))
r=(0.75-0.35*dam)*255; orm=np.stack([np.zeros_like(r),r,np.full_like(r,255)],-1); save('wall_orm.png',orm.astype(np.uint8))
# --- tablecloth linen weave
wx=np.sin(x*2*np.pi*160); wy=np.sin(y*2*np.pi*160)
weave=np.where(((x*160).astype(int)+(y*160).astype(int))%2==0,wx,wy)*0.5+0.5
fn=fbm(N,24,4,90)
alb=np.array([238,242,245],np.float32)*(0.92+0.06*weave+0.04*fn)[...,None]
save('linen_albedo.jpg',np.clip(alb,0,255).astype(np.uint8))
save('linen_normal.png',normal_from_h((weave*0.5+fn).astype(np.float32),4))
# --- grungy concrete/stone for kitchen counter etc
c=fbm(N,6,8,110)
alb=np.array([150,152,155],np.float32)*(0.7+0.5*c)[...,None]
save('concrete_albedo.jpg',np.clip(alb,0,255).astype(np.uint8))
save('concrete_normal.png',normal_from_h(c.astype(np.float32),5))
print('ok')
