"""Original beveled lettering and the foundry's 16x16 FPGA wall tile."""
from PIL import Image, ImageDraw

font = {
    '0':'0e11131519110e','1':'040c140404041f','2':'1e01010e10101f',
    '3':'1e01010e01011e','4':'1212121f020202','5':'1f10101e01011e',
    '6':'0f10101e11110e','7':'1f010204080808','8':'0e11110e11110e',
    '9':'0e11110f01011e','A':'0e11111f111111','B':'1e11111e11111e',
    'C':'0f10101010100f','D':'1e11111111111e','E':'1f10101e10101f',
    'F':'1f10101e101010','G':'0f10101711110f','H':'1111111f111111',
    'I':'1f04040404041f','J':'0702020212120c','K':'11121418141211',
    'L':'1010101010101f','M':'111b1515111111','N':'11191515131111',
    'O':'0e11111111110e','P':'1e11111e101010','Q':'0e11111115120d',
    'R':'1e11111e141211','S':'0f10100e01011e','T':'1f040404040404',
    'U':'1111111111110e','V':'11111111110a04','W':'1111111515150a',
    'X':'11110a040a1111','Y':'11110a04040404','Z':'1f01020408101f',
    '/':'01020204080810',' ':'00000000000000',
}
def lettering(img,text,x,y,w,h,ink=255,fade=182,slant=4):
    d=ImageDraw.Draw(img)
    for shadow in (True,False):
        for i,ch in enumerate(text):
            for j,row in enumerate(bytes.fromhex(font[ch])):
                for z in range(h):
                    dy=j*h+z
                    color=5 if shadow else (ink if j<4 else fade)
                    for b in range(5):
                        if row&(16>>b):
                            left=x+(6*i+b)*w+(7*h-dy)//slant
                            yy=y+dy+(2 if shadow else 0)
                            d.line((left,yy,left+w-1,yy),color)

def hud():
    im=Image.new('L',(640,60),5)
    d=ImageDraw.Draw(im)
    for x,right,t,c in [(0,108,'VITAL',127),(112,289,'MAG / STORE',252),(293,387,'BOTS',237),(391,639,'',127)]:
        d.polygon([(x,0),(right,0),(right-11,59),(x,59)],fill=37)
        d.line((x+5,1,right-2,1),74)
        d.line((right-1,0,right-12,59),110,width=2)
        d.polygon([(x+6,19),(right-10,19),(right-17,55),(x+6,55)],fill=4)
        lettering(im,t,x+12,6,2,1,c,c)
    lettering(im,'/',189,29,2,3,110,74)
    lettering(im,'/7',335,28,3,3,146,110)
    for x in range(397,468,9):
        d.line((x,14,x+5,5),240,width=4)
    lettering(im,'FOUNDRY',478,6,2,1,218,182)
    return im

def title(word):
    im=Image.new('L',(366,55),5)
    d=ImageDraw.Draw(im)
    w=11 if word=='SLAG' else 6
    x=(366-(len(word)*6-1)*w-11)//2
    for i in range(0,32,8):
        d.line((i,49,i+10,5),164,width=4)
        d.line((322+i,49,332+i,5),164,width=4)
    lettering(im,word,x,7,w,6,252,232)
    for y in (8,9,10):
        for i in range(x,366-x):
            if im.getpixel((i,y))==252:im.putpixel((i,y),255)
    return im

def digits():
    for i in range(10):
        im=Image.new('L',(24,30),0)
        lettering(im,str(i),1,0,3,4,255,183)
        yield im

def wall():
    # Zero takes the per-face tint. Grooves and corner fasteners are baked.
    pixels=[
        '1111111111111111','1233333333333321','1320000200000231','1304000200004031',
        '1300000200000031','1200000200300021','1200200100000021','1200000100000021',
        '1200000100020021','1200000200000021','1200300200000021','1300000200000031',
        '1304000200004031','1320000200000231','1222222222222221','1111111111111111',
    ]
    return [[0,5,37,110,182][int(t)] for row in pixels for t in row]
