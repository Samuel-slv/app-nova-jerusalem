import io, cairosvg
from PIL import Image, ImageDraw, ImageFont
AZUL=(8,67,122); SERIF="/usr/share/fonts/truetype/liberation/LiberationSerif-Bold.ttf"
def emblema(h):
    png=cairosvg.svg2png(url='emblema.svg', output_height=int(h))
    return Image.open(io.BytesIO(png)).convert('RGBA')
def texto_espacado(d, cx, y, txt, font, fill, esp):
    ws=[d.textlength(c, font=font) for c in txt]; tot=sum(ws)+esp*(len(txt)-1); x=cx-tot/2
    for c,w in zip(txt,ws):
        d.text((x,y), c, font=font, fill=fill, anchor='ls'); x+=w+esp
def compor(N, bg, escala_area=1.0):
    img=Image.new('RGBA',(N,N),bg); d=ImageDraw.Draw(img)
    A=N*escala_area; top=(N-A)/2
    f1=ImageFont.truetype(SERIF,int(A*0.155)); f2=ImageFont.truetype(SERIF,int(A*0.115))
    texto_espacado(d, N/2, top+A*0.255, "NOVA", f1, AZUL, A*0.012)
    texto_espacado(d, N/2, top+A*0.395, "JERUSALÉM", f2, AZUL, A*0.006)
    d.line([(N/2-A*0.18, top+A*0.445),(N/2+A*0.18, top+A*0.445)], fill=AZUL, width=max(2,int(A*0.006)))
    e=emblema(A*0.40); img.alpha_composite(e,(int(N/2-e.width/2), int(top+A*0.49)))
    return img
compor(1024,(255,255,255,255)).convert('RGB').save('icone.png')
compor(1024,(0,0,0,0),0.62).save('icone_frente.png')
compor(512,(0,0,0,0),1.05).save('logo.png')
# prévia sobre o cabeçalho escuro e como ícone redondo
p=Image.new('RGB',(1100,420),(20,20,20)); ic=Image.open('icone.png').resize((300,300))
m=Image.new('L',(300,300),0); ImageDraw.Draw(m).ellipse([0,0,299,299],fill=255); p.paste(ic,(40,60),m)
p.paste(ic.resize((96,96)),(380,160)); p.paste(ic.resize((48,48)),(510,184))
fr=Image.new('RGBA',(300,300),(255,255,255,255)); fr.alpha_composite(Image.open('icone_frente.png').resize((300,300)))
m2=Image.new('L',(300,300),0); ImageDraw.Draw(m2).rounded_rectangle([0,0,299,299],80,fill=255); p.paste(fr.convert('RGB'),(600,60),m2)
lg=Image.open('logo.png').resize((140,140)); bx=Image.new('RGBA',(150,150),(255,255,255,255)); bx.alpha_composite(lg,(5,5)); p.paste(bx.convert('RGB'),(930,135))
p.save('previa.png')
