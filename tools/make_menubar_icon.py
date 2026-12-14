from PIL import Image, ImageDraw, ImageFont
import sys, math
def jstem():
    f=ImageFont.truetype("/usr/share/fonts/opentype/inter/Inter-Bold.otf", 400)
    j=Image.new("L",(500,700),0); d=ImageDraw.Draw(j); d.text((100,50),"j",font=f,fill=255)
    bb=j.getbbox(); px=j.load(); y=bb[1]
    while any(px[x,y] for x in range(bb[0],bb[2])): y+=1
    while not any(px[x,y] for x in range(bb[0],bb[2])): y+=1
    return j.crop((bb[0],y,bb[2],bb[3]))
def make(scale):
    W,H=22,18; S=8*scale
    img=Image.new("RGBA",(W*S,H*S),(0,0,0,0)); d=ImageDraw.Draw(img)
    st=jstem(); top=6.2*S; h=H*S-top; w=st.width*h/st.height
    st=st.resize((int(w),int(h)),Image.LANCZOS)
    x=int(3.0*S); img.paste((0,0,0,255),(x,int(top)),st)
    def spark(cx,cy,r,k):
        pts=[(cx+(r if i%2==0 else r*k)*math.cos(math.pi/4*i-math.pi/2),cy+(r if i%2==0 else r*k)*math.sin(math.pi/4*i-math.pi/2)) for i in range(8)]
        d.polygon(pts,fill=(0,0,0,255))
    stem_cx = x + w - 2.0*S
    spark(stem_cx+0.4*S, 2.9*S, 2.9*S, 0.27)
    spark(stem_cx+5.0*S, 1.6*S, 1.5*S, 0.3)
    return img.resize((W*scale,H*scale),Image.LANCZOS)
out=sys.argv[1]
make(1).save(out+"/menubar.png"); make(2).save(out+"/menubar@2x.png")
for sc,name in ((1,"p1"),(2,"p2")):
    im=make(sc); big=im.resize((im.width*(12//sc),im.height*(12//sc)),Image.NEAREST)
    bg=Image.new("RGBA",big.size,(236,236,236,255)); bg.alpha_composite(big); bg.save(f"/tmp/mbi/{name}.png")
# real-size dark menubar preview
bar=Image.new("RGBA",(200,48),(30,30,30,255)); im=make(2)
inv=Image.new("RGBA",im.size,(255,255,255,0)); inv.putalpha(im.getchannel("A")); bar.alpha_composite(inv,(80,6)); bar.save("/tmp/mbi/bar.png")
