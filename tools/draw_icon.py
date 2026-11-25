# Vẽ thân máy ảnh giống hệt IntroView (đơn vị: point, thân 240pt)
import cairo, math, sys, os
INK=(0.08,0.08,0.09); GOLD=(0.74,0.56,0.10)
OPEN=0.42

def rrect(c,x,y,w,h,r):
    c.new_sub_path()
    c.arc(x+w-r,y+r,r,-math.pi/2,0); c.arc(x+w-r,y+h-r,r,0,math.pi/2)
    c.arc(x+r,y+h-r,r,math.pi/2,math.pi); c.arc(x+r,y+r,r,math.pi,1.5*math.pi); c.close_path()

def lens(c,cx,cy,size,open_):
    R=size/2
    # vòng ngoài kim loại bạc
    g=cairo.LinearGradient(cx,cy-R,cx,cy+R); g.add_color_stop_rgb(0,.94,.94,.95); g.add_color_stop_rgb(1,.60,.60,.62)
    c.set_source(g); c.arc(cx,cy,R,0,2*math.pi); c.fill()
    c.set_source_rgba(0,0,0,.18); c.set_line_width(1); c.arc(cx,cy,R-0.5,0,2*math.pi); c.stroke()
    # khía nhuyễn trên vòng bạc
    c.set_source_rgba(.45,.45,.47,.9); c.set_line_width(size*0.04)
    c.set_dash([size*0.012,size*0.012]); c.arc(cx,cy,R-size*7/150,0,2*math.pi); c.stroke(); c.set_dash([])
    c.set_source_rgb(*GOLD); c.set_line_width(2); c.arc(cx,cy,R-size*15/150,0,2*math.pi); c.stroke()
    c.set_source_rgb(*INK); c.arc(cx,cy,R-size*18/150,0,2*math.pi); c.fill()
    rg=R-size*25/150
    c.save(); c.arc(cx,cy,rg,0,2*math.pi); c.clip()
    x0,y0=cx-rg,cy-rg; w=2*rg
    gx,gy=x0+0.4*w,y0+0.35*w
    g=cairo.RadialGradient(gx,gy,2,gx,gy,size*0.4)
    g.add_color_stop_rgb(0,.32,.28,.48); g.add_color_stop_rgb(1,.05,.06,.12)
    c.set_source(g); c.paint()
    for d,ox,oy,a in [(size*0.09,-size*0.1,-size*0.11,.55),(size*0.04,size*0.08,size*0.09,.25)]:
        hg=cairo.RadialGradient(cx+ox,cy+oy,0,cx+ox,cy+oy,d/2+1.5)
        hg.add_color_stop_rgba(0,1,1,1,a); hg.add_color_stop_rgba(0.7,1,1,1,a*0.8); hg.add_color_stop_rgba(1,1,1,1,0)
        c.set_source(hg); c.arc(cx+ox,cy+oy,d/2+1.5,0,2*math.pi); c.fill()
    maxR=math.hypot(w,w)/2*1.25; r=open_*maxR; rot=(1-open_)*math.pi*0.6
    v=[(cx+math.cos(rot+i/7*2*math.pi)*r, cy+math.sin(rot+i/7*2*math.pi)*r) for i in range(7)]
    c.set_fill_rule(cairo.FILL_RULE_EVEN_ODD)
    c.rectangle(x0-2,y0-2,w+4,w+4); c.move_to(*v[0]); [c.line_to(*p) for p in v[1:]]; c.close_path()
    lg=cairo.LinearGradient(x0,y0,x0+w,y0+w)
    lg.add_color_stop_rgb(0,.07,.07,.07); lg.add_color_stop_rgb(.5,.16,.16,.16); lg.add_color_stop_rgb(1,.07,.07,.07)
    c.set_source(lg); c.fill()
    c.set_fill_rule(cairo.FILL_RULE_WINDING)
    c.set_source_rgba(1,1,1,.12); c.set_line_width(1)
    for i in range(7):
        a=v[i]; p=v[i-1]; dx,dy=a[0]-p[0],a[1]-p[1]; L=math.hypot(dx,dy) or 1
        c.move_to(*a); c.line_to(a[0]+dx/L*w*2,a[1]+dy/L*w*2)
    c.stroke(); c.restore()
    c.set_source_rgb(0,0,0); c.set_line_width(3); c.arc(cx,cy,rg,0,2*math.pi); c.stroke()

def body(c,x,y,S,rounded=True,shadow=False):
    k=S/240
    if shadow:
        for i in range(24,0,-1):
            c.set_source_rgba(0,0,0,0.12/24*1.6*(1-i/25))
            rrect(c,x-i*k*0.5,y+12*k-i*k*0.5+ i*k*0.2,S+i*k,S+i*k,54*k+i*k*0.5); c.fill()
    c.save(); c.translate(x,y); c.scale(k,k)
    if rounded: rrect(c,0,0,240,240,54)
    else: c.rectangle(0,0,240,240)
    c.clip()
    g=cairo.LinearGradient(0,0,0,240); g.add_color_stop_rgb(0,1,1,1); g.add_color_stop_rgb(1,.93,.93,.93)
    c.set_source(g); c.paint()
    # tấm kim loại xám phía trên
    pg=cairo.LinearGradient(0,0,0,78); pg.add_color_stop_rgb(0,.88,.88,.89); pg.add_color_stop_rgb(1,.78,.78,.80)
    c.set_source(pg); c.rectangle(0,0,240,78); c.fill()
    c.set_source_rgba(0,0,0,.15); c.set_line_width(1.5); c.move_to(0,78); c.line_to(240,78); c.stroke()
    # cửa sổ ngắm
    rrect(c,26,24,44,28,7); vg=cairo.LinearGradient(26,24,70,52); vg.add_color_stop_rgb(0,.38,.40,.50); vg.add_color_stop_rgb(1,.10,.11,.16)
    c.set_source(vg); c.fill_preserve(); c.set_source_rgb(*INK); c.set_line_width(2.5); c.stroke()
    # nút chụp vàng kim
    bg=cairo.RadialGradient(196,35,1,200,40,15); bg.add_color_stop_rgb(0,.96,.85,.50); bg.add_color_stop_rgb(1,*GOLD)
    c.set_source(bg); c.arc(200,40,15,0,2*math.pi); c.fill()
    c.set_source_rgba(0,0,0,.25); c.set_line_width(1.5); c.arc(200,40,15,0,2*math.pi); c.stroke()
    lens(c,120,148,150,OPEN)
    c.restore()

def icon(path):
    s=cairo.ImageSurface(cairo.FORMAT_RGB24,1024,1024); c=cairo.Context(s)
    body(c,0,0,1024,rounded=False); s.write_to_png(path)

def launch(path,scale):
    W=int(320*scale); s=cairo.ImageSurface(cairo.FORMAT_ARGB32,W,W); c=cairo.Context(s)
    c.scale(scale,scale); body(c,40,40,240,shadow=True); s.write_to_png(path)

out=sys.argv[1]
icon(os.path.join(out,'icon.png')); launch(os.path.join(out,'launch@2x.png'),2); launch(os.path.join(out,'launch@3x.png'),3)
