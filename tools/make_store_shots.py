"""
플레이 스토어 스크린샷과 그래픽 이미지를 만든다. 저장소 루트에서 python tools/make_store_shots.py (Pillow 필요)

입력  tools/store-screens/NN-<이름>.png   앱 화면. 지어낸 기록만 쓴다. 개인 기록이 든 폰 캡처는 넣지 않는다
출력  store-listing/ko-KR/ 의 screenshots, screenshots-tablet, feature-graphic.png
"""
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont
ROOT=Path(__file__).resolve().parent.parent
SCREENS=ROOT/'tools/store-screens'
OUT=ROOT/'store-listing/ko-KR'
SEA,DEEP,SAND,INK,AQUA,W='#0B6FAE','#07507F','#FFDFA6','#12314A','#DDF1F7','#FFFFFF'
F=lambda n: ImageFont.truetype(str(ROOT/'assets/fonts/DoHyeon-Regular.ttf'),n)
def mask(size,r):
    k=4; m=Image.new('L',(size[0]*k,size[1]*k),0); ImageDraw.Draw(m).rounded_rectangle([0,0,size[0]*k-1,size[1]*k-1],r*k,fill=255); return m.resize(size,Image.LANCZOS)
def slide(bg,fg,body,lines,src,size):
    w,h=size; im=Image.new('RGB',size,bg); d=ImageDraw.Draw(im); s=Image.open(SCREENS/f'{src}.png').convert('RGB')
    ph=1400; pw=round(s.width*ph/s.height); x=(w-pw)//2; y=440; b=12
    left=x-b
    for i,l in enumerate(lines): d.text((left,150+i*122),l,font=F(112),fill=fg,anchor='lm')
    im.paste(Image.new('RGB',(pw+2*b,ph+2*b),body),(x-b,y-b),mask((pw+2*b,ph+2*b),66)); im.paste(s.resize((pw,ph),Image.LANCZOS),(x,y),mask((pw,ph),54)); return im
S=[(SAND,INK,INK,['남은 연차,','티켓으로 한눈에'],'01-home'),
   (SEA,W,INK,['날짜만 고르면','연차 등록 끝'],'02-add'),
   (AQUA,INK,INK,['언제 썼는지','월별로 정리'],'03-past'),
   (SAND,INK,INK,['구글 캘린더와','바로 연결돼요'],'04-detail'),
   (SEA,W,INK,['사라지기 전에','미리 알려드려요'],'05-settings')]
for k,size in (('screenshots',(1080,1920)),('screenshots-tablet',(1200,1920))):
    (OUT/k).mkdir(parents=True,exist_ok=True)
    for i,a in enumerate(S,1): slide(*a,size).save(OUT/k/f'{i:02}.png',optimize=True)
def ticket(w,h,r,fill=None,line=None,lw=0,k=4):
    m=Image.new('L',(w*k,h*k),255); d=ImageDraw.Draw(m)
    for cx in(0,w*k):
        for cy in(0,h*k): d.ellipse([cx-r*k,cy-r*k,cx+r*k,cy+r*k],fill=0)
    if line:
        from PIL import ImageFilter,ImageChops
        pad=Image.new('L',(w*k+40,h*k+40),0); pad.paste(m,(20,20)); inner=pad
        for _ in range(lw): inner=inner.filter(ImageFilter.MinFilter(2*k+1 if k%2==0 else 2*k+1))
        m=ImageChops.subtract(pad,inner).crop((20,20,20+w*k,20+h*k))
    return m.resize((w,h),Image.LANCZOS),(line or fill)
g=Image.new('RGB',(1024,500),SEA); d=ImageDraw.Draw(g)
ic=Image.open(ROOT/'assets/images/app_icon.png').convert('RGB').resize((84,84),Image.LANCZOS); g.paste(ic,(56,54),mask((84,84),20))
d.text((160,97),'연차매니저',font=F(46),fill=W,anchor='lm')
for i,l in enumerate(['연차, 이제','몇 개 남았는지','바로 보여요']): d.text((56,216+i*84),l,font=F(76),fill=W,anchor='lm')
# 홈의 티켓을 크게. 오른쪽으로 이어진다
rows=[[('u',1,'6.5'),('u',.5,'7.10'),('u',1,'8.10~')],[('u',.5,'9.4'),('p',1,'12.30~'),('p',1,'')],[('l',1,''),('l',1,''),('l',1,'')],[('l',1,''),('l',.5,''),('l',1,''),('l',1,'')]]
U,HH,G=190,112,10
for r,row in enumerate(rows):
    x=592; y=11+r*(HH+G)
    for st,sz,t in row:
        w=round(U*sz)-G; m,c=ticket(w,HH,13,fill={'u':DEEP,'l':SAND}.get(st),line=W if st=='p' else None,lw=3 if st=='p' else 0)
        g.paste(Image.new('RGB',m.size,c),(x,y),m)
        if t: d.text((x+w/2,y+HH/2),t,font=F(36),fill=W,anchor='mm')
        x+=w+G
g.save(OUT/'feature-graphic.png',optimize=True)
