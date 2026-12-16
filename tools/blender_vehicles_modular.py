"""Blender 5.3. Car dimensions and pivots in Godot coordinates (front = -Z)."""
from dataclasses import dataclass
from math import cos, sin, pi
import sys
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parent))
import bmesh
import bpy
from mathutils import Vector
from blender_common import (clear_scene, export_glb, finalize_bmesh, make_mat,
                            new_mesh_obj, bm_add_beveled_box, bm_add_box, bm_add_cyl)


@dataclass(frozen=True)
class Profile:
    width: float  # half width
    end: float    # end of shell, before bumper
    track: float  # half track
    radius: float
    front: float
    rear: float
    sill: float
    belt: float
    roof: float
    windshield: float
    roof_start: float
    pillar: float
    rear_door: float
    roof_end: float
    back: float
    paint: tuple


CARS = {
    "2109": Profile(.85,1.94,.78,.34,-1.25,1.25,.285,.88,1.45,-.84,-.36,.15,1.00,1.18,1.86,(.62,.65,.63)),
    "sedan": Profile(.89,2.095,.82,.35,-1.30,1.30,.29,.94,1.49,-.91,-.33,.16,1.04,.84,1.48,(.29,.032,.043)),
    "dps": Profile(.89,2.095,.82,.35,-1.32,1.32,.29,.94,1.49,-.91,-.33,.16,1.04,.84,1.48,(.8,.85,.9)),
    "suv": Profile(.99,2.32,.88,.41,-1.45,1.45,.36,1.115,1.84,-.99,-.51,.1,1.21,1.88,2.265,(.028,.036,.055)),
    "gazelle": Profile(1.015,2.45,.92,.39,-1.55,1.50,.36,1.18,2.01,-1.94,-1.59,-.60,0,-.5,-.46,(.82,.79,.69)),
    "omon": Profile(1.10,2.61,1.02,.48,-1.65,1.65,.465,1.30,2.12,-1.15,-.84,.13,0,2.42,2.57,(.028,.039,.055)),
}
PAINT, TRIM, GLASS, HEAD, TAIL, SEAT, CHROME, STRIPE, PLATE, LEFT, RIGHT, RUBBER = range(12)


def xyz(v):
    return Vector((v[0], -v[2], v[1]))


class Part:
    """Build in one shared space. Convert to hinge-local vertices exactly once."""
    def __init__(self, name, mats, pivot=(0,0,0)):
        self.obj = new_mesh_obj(name, mats, xyz(pivot))
        self.bm = bmesh.new()

    def box(self, center, size, mat=PAINT, bevel=.008, angle=0):
        bm_add_beveled_box(self.bm, xyz(center), (size[0],size[2],size[1]),
                           bevel, mat, (angle,0,0))

    def solid(self, a, b, mat=PAINT):
        # Opposite rings in matching winding, including trapezoids and arch segments.
        bm = self.bm
        rings = [[bm.verts.new(xyz(v)) for v in ring] for ring in (a,b)]
        for ring in rings:
            bm.faces.new(ring).material_index = mat
        p,q = rings
        for i in range(len(p)):
            bm.faces.new([p[i-1],p[i],q[i],q[i-1]]).material_index = mat

    def side(self, s, w, poly, mat=PAINT, depth=.044, inset=lambda y: 0):
        self.solid(*[[(s*(x-inset(y)),y,z) for z,y in poly]
                     for x in (w,w-depth)],mat)

    def finish(self, parent=None, grid=False):
        bm = self.bm
        if grid:
            # Give long panels intermediate vertices for local dents.
            edges = [e for e in bm.edges if e.calc_length() > .39]
            if edges:
                bmesh.ops.subdivide_edges(bm, edges=edges, cuts=3, use_grid_fill=True)
        bmesh.ops.translate(bm, vec=-self.obj.location, verts=list(bm.verts))
        finalize_bmesh(self.obj,bm)
        if parent:
            self.obj.parent = parent.obj
            self.obj.location -= parent.obj.location
        return self


def mount(name, pos):
    obj = bpy.data.objects.new(name, None)
    bpy.context.collection.objects.link(obj)
    obj.location = xyz(pos)


def build_car(key):
    clear_scene()
    c = CARS[key]
    van, armor, suv = key=="gazelle", key=="omon", key=="suv"
    notch = key in ("sedan","dps")
    police = armor or key=="dps"
    mats = [
        make_mat("Paint",c.paint,.31,.38), make_mat("Trim",(.022,.026,.032),.54),
        make_mat("Glass",(.10,.23,.31),.13,.15,alpha=.54),
        make_mat("Headlight",(.88,.9,.82),.19,.28),
        make_mat("Taillight",(.56,.009,.006),.22,.21),
        make_mat("Interior",(.062,.075,.09),.87),
        make_mat("Chrome",(.49,.54,.59),.24,.78),
        make_mat("Accent",(.012,.14,.56),.35,.2),
        make_mat("Plate",(.91,.91,.89),.5),
        make_mat("IndicatorL",(.96,.27,.008),.25), make_mat("IndicatorR",(.96,.27,.008),.25),
        make_mat("Rubber",(.008,.010,.014),.78)]
    w,e,r,lo,h,top = c.width,c.end,c.radius,c.sill,c.belt,c.roof
    f,a,b,d,v,k = c.windshield,c.roof_start,c.pillar,c.rear_door,c.roof_end,c.back
    taper = .065 if van or armor else (.108 if suv else .135)
    def inset(y):
        return max(0,(y-h)/(top-h))*taper
    body = Part("Body",mats)
    body.box((0,lo+.045,0),(2*w-.61,.11,e*2-.08),TRIM,.025)
    body.box((0,top,(a+v)/2),(2*(w-taper)+.036,.084,v-a+.095),PAINT,.032)
    body.box((0,h-.135,f+.165),(w*1.8,.225,.32),SEAT,.036)
    body.box((0,lo+.13,(f+b)/2),(.27,.20,b-f),TRIM,.035)
    for sz in ([b-.15] if van else [b-.15,b+.62]):
        for s in (-1,1):
            x=s*w*.446
            body.box((x,lo+.18,sz),(.52,.175,.48),SEAT,.055)
            body.box((x,lo+.435,sz+.2),(.51,.55,.135),SEAT,.04,.14)
            body.box((x,lo+.765,sz+.235),(.28,.155,.105),TRIM,.034)
    swx,swz = -w*.446,f+.45
    wheel = Part("SteeringWheel",mats,(swx,h,swz))
    for i in range(16):
        t=i*pi/8
        center = xyz((swx+.157*sin(t),h+.157*cos(t),swz))
        bm_add_beveled_box(wheel.bm, center, (.066,.025,.027), .004, TRIM, (0,t,0))
    wheel.box((swx,h,swz),(.3,.042,.034),TRIM)
    wheel.box((swx,h,swz),(.114,.1,.064),SEAT,.018)
    wheel.finish()
    body.box((swx,h-.023,swz-.105),(.081,.095,.23),TRIM)

    def screen(part,z0,z1,y0,y1,mat):
        part.solid(*[[(-w+inset(y0)+.025,y0,z0+j),(w-inset(y0)-.025,y0,z0+j),
                      (w-inset(y1)-.025,y1,z1+j),(-w+inset(y1)+.025,y1,z1+j)]
                     for j in (-.012,.012)],mat)
    screen(body,f,a,h-.025,top,GLASS)
    if notch:
        screen(body,k,v,h,top,GLASS)
    if van:
        body.box((0,1.19,k), (2*w-.04,1.61,.075),PAINT)
        body.box((0,2.35,(e+k)/2),(2*w+.035,.1,e-k),TRIM,.028)
        body.box((0,.63,(e+k)/2),(2*w-.61,.125,e-k),TRIM,.018)
        body.box((0,1.56,k+.045),(2*w-.016,1.58,.075),PAINT,.016)
    if suv:
        for s in (-1,1):
            for z in (a+.24,v-.24):
                body.box((s*.735,top+.077,z),(.066,.09,.13),TRIM)
            body.box((s*.735,top+.122,(a+v)/2),(.061,.048,v-a-.25),CHROME)

    # Each lower panel ends exactly at the arch profile. In particular the
    # rear doors and the cab doors over the van's front wheels have cutouts.
    arch_r = r+.071
    arch = []
    for axle in (c.front,c.rear):
        arch += [(axle+arch_r*cos(t),r+arch_r*sin(t)) for t in [pi-i*pi/12 for i in range(13)]]
    def edge(z):
        for i in range(0,len(arch),13):
            for j in range(i,i+12):
                z0,y0 = arch[j]
                z1,y1 = arch[j+1]
                if z0 <= z <= z1:
                    return y0+(y1-y0)*(z-z0)/(z1-z0)
        return lo

    for s,side in [(-1,"L"),(1,"R")]:
        def panel(part,z0,z1,cap,outer=w):
            cuts = [z0]+[z for z,y in arch if z0<z<z1]+[z1]
            for u,t in zip(cuts,cuts[1:]):
                y0,y1 = edge(u),edge(t)
                if t-u < .0001: continue
                part.side(s,outer,[(u,y0),(t,y1),(t,cap(t)),(u,cap(u))])
                if max(y0,y1)>lo+.002 and abs(t-u)<.17:
                    part.side(s,outer+.012,[(u,y0),(t,y1),(t,y1+.029),(u,y0+.029)],TRIM,.069)
        def band(part,z0,z1,y,thick,mat,outer=w+.009):
            part.box((s*outer,y,(z0+z1)/2),(.017,thick,z1-z0),mat,.004)
        def window(part,z0,z1,zt0,zt1):
            def line(t):
                return (z0+(zt0-z0)*t,z1+(zt1-z1)*t,h+(top-h)*t)
            def strip(l,r,p,q,mat,outer):
                u,t,y=line(p)
                i,j,Y=line(q)
                part.side(s,outer,[(u+l,y),(t-r,y),(j-r,Y),(i+l,Y)],mat,.024,inset)
            strip(.026,.026,.045,.95,GLASS,w-.022)
            strip(0,0,0,.052,TRIM,w)
            strip(0,0,.94,1,TRIM,w)
            for x0,x1 in [(z0,zt0),(z1-.036,zt1-.036)]:
                part.side(s,w,[(x0,h),(x0+.036,h),(x1+.036,top),(x1,top)],TRIM,.036,inset)
        for axle,name in [(c.front,"F"),(c.rear,"R")]:
            mount("Hub_"+name+side,(s*c.track,r,axle))
            body.box((s*(w-.29),r+.15,axle),(.06,.54,arch_r*2),RUBBER)
        body.box((s*(w-.06),lo+.012,(c.front+c.rear)/2),(.125,.075,c.rear-c.front-2*arch_r),TRIM,.015)
        if suv or armor:
            body.box((s*w,lo-.035,0),(.21,.068,c.rear-c.front-2*arch_r),CHROME,.016)
        nose = h-(.105 if not van else .195)
        cap = lambda z: nose+(h-nose)*(z+e)/(f+e)
        panel(body,-e,f,cap)
        body.solid(*[[(s*x,cap(z)-dy,z) for z,dy in [(-e,0),(f,0),(f,.055),(-e,.055)]]
                     for x in (w-.016,w-.143)])
        body.side(s,w-.006,[(f-.024,h-.024),(f+.051,h),(a+.052,top),(a-.037,top)],PAINT,.07,inset)
        if d:
            body.side(s,w-.02,[(b-.04,lo),(b+.04,lo),(b+.04,top),(b-.04,top)],TRIM,.065,inset)
        doors=[("F",f,b,a+.047,b)]
        if d:
            doors.append(("R",b,d,b,min(d,v-.085)))
        for name,z0,z1,zt0,zt1 in doors:
            door=Part("Door_"+name+side,mats,(s*w,lo,z0))
            panel(door,z0+.006,z1-.006,lambda z:h)
            window(door,z0+.008,z1-.008,zt0+.008,zt1-.008)
            band(door,z0+.01,z1-.01,h-.033,.024,CHROME if suv else TRIM)
            band(door,z0+.012,z1-.012,h-.192,.035,TRIM)
            if police: band(door,z0+.008,z1-.008,h-.112,.115,STRIPE)
            door.box((s*(w+.026),h-.092,z1-.144),(.045,.037,.154),TRIM,.01)
            door.box((s*(w+.048),h-.086,z1-.144),(.019,.02,.119),CHROME,.006)
            if name=="F":
                door.box((s*(w+.06),h+.037,z0+.175),(.164,.044,.069),TRIM)
                door.box((s*(w+.164),h+.082,z0+.175),(.174,.112,.102),TRIM,.027)
                door.box((s*(w+.165),h+.083,z0+.228),(.137,.079,.009),CHROME)
            door.finish(grid=True)
        zstart=d or b
        if van:
            panel(body,b,e,lambda z:.915)
            body.box((s*(w-.021),1.632,(k+e)/2),(.066,1.434,e-k),PAINT,.012)
            band(body,k,e,1.49,.14,STRIPE,w+.018)
            for z in [k+.035,e-.035]:
                body.box((s*(w+.018),1.565,z),(.042,1.593,.067),CHROME)
            for j in range(1,8):
                body.box((s*(w+.014),1.96,k+j*(e-k)/8),(.014,.667,.027),CHROME)
        else:
            panel(body,zstart,e,lambda z:h)
            if police: band(body,zstart,e,h-.11,.113,STRIPE)
            if armor:
                body.box((s*(w-.056),(top+h)/2,(b+e)/2),(.111,top-h,e-b),PAINT)
                for z in (.64,1.42,2.17):
                    body.box((s*w,h+.33,z),(.03,.312,.54),TRIM)
                    body.box((s*(w+.017),h+.33,z),(.011,.231,.455),GLASS)
            else:
                end_top = min(d,v-.085)
                if v-end_top>.31:
                    window(body,d,k-.056,end_top,v-.056)
                else:
                    body.side(s,w,[(d,h),(k,h),(v,top),(end_top,top)],PAINT,.075,inset)
                body.side(s,w,[(k-.062,h),(k+.022,h),(v+.038,top),(v-.062,top)],PAINT,.078,inset)


    # Separate hood with two creases following the slope of the fenders.
    hood = Part("Hood",mats,(0,h,f))
    def hood_strip(x0,x1,z0,z1,offset,depth,mat):
        hood.solid(*[[(x,cap(z)+dy,z) for z,dy in [(z0,offset),(z1,offset),
                         (z1,offset-depth),(z0,offset-depth)]] for x in (x0,x1)],mat)
    hood_strip(-w+.151,w-.151,-e+.026,f-.012,0,.057,PAINT)
    for s in (-1,1):
        x=s*w*.57
        hood_strip(x-.014,x+.014,-e+.137,f-.072,.009,.014,PAINT)
    for j in range(7):
        x=(j-3)*.07
        hood_strip(x-.023,x+.023,f-.103,f-.042,.004,.012,TRIM)
    hood.finish(grid=True)
    engine = Part("EngineBay",mats,(0,lo+.09,(f-e)/2))
    engine.box((0,(lo+nose)/2,(f-e)/2),(2*w-.53,nose-lo-.18,e+f-.12),TRIM,.04)
    engine.box((0,nose-.114,(f-e)/2),(.56,.092,(e+f)*.62),CHROME,.023)
    for i in range(-2,3):
        engine.box((i*.089,nose-.065,(f-e)/2),(.026,.015,(e+f)*.48),TRIM)
    engine.finish()
    if van or armor:
        bottom = .78 if van else .83
        ceiling = 2.34 if van else top-.039
        for s,side in [(-1,"L"),(1,"R")]:
            trunk=Part("Trunk_"+side,mats,(s*w,bottom,e))
            trunk.box((s*w*.49,(bottom+ceiling)/2,e),(w*.967,ceiling-bottom,.077),PAINT,.019)
            for y in (bottom+.17,ceiling-.17):
                trunk.box((s*(w-.075),y,e+.048),(.156,.063,.034),TRIM)
            trunk.box((s*.19,(bottom+ceiling)/2,e+.047),(.036,ceiling-bottom-.103,.026),CHROME)
            trunk.box((s*.19,bottom+.4,e+.081),(.15,.047,.05),TRIM)
            if armor: trunk.box((s*.52,top-.33,e+.04),(.52,.32,.034),TRIM)
            trunk.finish(grid=True)
    else:
        trunk=Part("Trunk",mats,(0,h,k) if notch else (0,top,v))
        if notch:
            trunk.box((0,h-.043,(k+e)/2),(2*w-.103,.085,e-k-.01),PAINT,.018)
        else:
            screen(trunk,k,v,h,top-.013,GLASS)
            for z,y,width in [(k,h,w),(v,top-.035,w-taper)]:
                trunk.box((0,y,z),(2*width-.122,.065,.067),TRIM)
            trunk.box((0,h-.032,(k+e)/2),(2*w-.094,.064,e-k+.02),PAINT)
        trunk.box((0,h-.103,e), (w*1.07,.19,.075),PAINT,.015)
        trunk.box((0,h-.098,e+.041),(.32,.034,.024),CHROME)
        trunk.finish(grid=True)
        if not police:
            y,z = (h,e-.125) if notch else (top,v-.045)
            spoiler=Part("Spoiler",mats,(0,y,z))
            for s in (-1,1):
                spoiler.box((s*w*.55,y+.054,z),(.054,.125,.095),TRIM)
            spoiler.box((0,y+.116,z+.024),(w*1.62,.054,.157),PAINT,.018)
            spoiler.finish(trunk)
    for end,height in [(-1,nose),(1,.79 if van else (.84 if armor else h))]:
        front=end<0
        y = height-.129
        # The rear center belongs to the lid, not the fixed tail panel.
        if front:
            body.box((0,(height+lo)/2,-e+.049),(w*2-.019,height-lo,.112),PAINT,.022)
            body.box((0,lo+.123,-e-.019),(1.2,.152,.036),RUBBER,.01)
            for x in (-.43,-.14,.14,.43):
                body.box((x,lo+.123,-e-.043),(.022,.151,.02),CHROME)
            body.box((0,y,-e-.023),(w*1.095,.221,.044),TRIM,.015)
            for j in range(3 if not armor else 6):
                if armor:
                    body.box(((j-2.5)*.165,y,-e-.048),(.027,.195,.02),CHROME)
                else:
                    body.box((0,y+(j-1)*.059,-e-.048),(w*1.03,.013,.019),CHROME)
            body.box((0,y,-e-.067),(.11,.072,.032),CHROME,.01)
        else:
            body.box((0,(lo+height-.18)/2,e-.068),(w*2-.026,height-lo-.18,.14),PAINT,.018)
            bm_add_cyl(body.bm,xyz((w*.62,lo-.021,e-.056)),.046,.046,.33,12,CHROME,(pi/2,0,0))
            bm_add_cyl(body.bm,xyz((w*.62,lo-.021,e+.11)),.035,.035,.01,12,RUBBER,(pi/2,0,0))
            for s in (-1,1):
                body.box((s*w*.767,y,e-.047),(w*.46,.257,.117),PAINT,.015)
        for s in (-1,1):
            x=s*w*.756
            body.box((x,y,end*(e+.018)),(w*.405,.171,.071),RUBBER,.014)
            body.box((x-s*.03,y,end*(e+.057)),(w*.297,.131,.031),HEAD if front else TAIL,.009)
            body.box((x+s*(w*.155),y,end*(e+.058)),(.059,.127,.032),LEFT if s<0 else RIGHT)
            body.box((x-s*.039,y,end*(e+.074)),(.012,.13,.009),CHROME if front else TRIM)
        by = max(lo+.092, height-.356)
        bumper=Part("Bumper_F" if front else "Bumper_R",mats,(0,by,end*e))
        bumper.box((0,by,end*e),(2*w+.035,.238,.297),TRIM if key=="2109" or armor else PAINT,.044)
        for s in (-1,1):
            bumper.box((s*(w+.008),by,end*(e-.094)),(.064,.207,.335),
                       TRIM if key=="2109" or armor else PAINT,.019)
            bumper.box((s*(w+.043),by-.033,end*(e-.095)),(.013,.05,.289),TRIM,.005)
        bumper.box((0,by-.033,end*(e+.145)),(w*1.941,.081,.037),TRIM,.01)
        bumper.box((0,by+.019,end*(e+.17)),(.548,.13,.032),RUBBER)
        bumper.box((0,by+.02,end*(e+.19)),(.508,.098,.012),PLATE)
        for i in range(7):
            bumper.box((-.192+i*.061,by+.02,end*(e+.198)),(.031,.055,.006),TRIM,0)
        for s in (-1,1):
            bumper.box((s*w*.73,by-.035,end*(e+.167)),(.148,.058,.018),HEAD if front else TAIL)
        if armor and front:
            for x in (-.59,.59):
                bumper.box((x,by+.119,-e-.186),(.067,.414,.079),TRIM)
            bumper.box((0,by+.291,-e-.201),(1.54,.064,.076),CHROME)
        bumper.finish(grid=True)
    if police:
        z = (a+v)/2 if not armor else -.31
        bar=Part("Lightbar",mats,(0,top+.085,z))
        bar.box((0,top+.075,z),(1.255,.072,.266),TRIM,.016)
        bar.box((0,top+.138,z),(.32,.065,.213),CHROME)
        bar.finish()
        for s,name,color in [(-1,"RedLamp",(.9,.008,.003)),(1,"BlueLamp",(.008,.08,.91))]:
            lamp=Part(name,[make_mat(name+"Lens",color,.18)],(s*.39,top+.168,z))
            lamp.box((s*.39,top+.168,z),(.44,.12,.221),0,.032)
            lamp.finish(bar)
    body.finish(grid=True)
    export_glb("veh_"+key+".glb")


def build_wheel():
    clear_scene()
    wheel=Part("Wheel",[make_mat("Tire",(.012,.014,.017),.84),
                         make_mat("Rim",(.45,.5,.55),.3,.7),
                         make_mat("Hub",(.081,.091,.11),.5,.51)])
    def cylinder(x,r,depth,mat,segments=14,y=0,z=0):
        bm_add_cyl(wheel.bm,(x,y,z),r,r,depth,segments,mat,(0,pi/2,0))
    cylinder(0,.35,.185,0,14)
    cylinder(0,.225,.215,1,14)
    cylinder(0,.075,.235,2,10)
    for i in range(5):
        t=i*2.0*pi/5.0
        bm_add_box(wheel.bm,(0,.135*cos(t),.135*sin(t)),(.225,.14,.042),1,(t,0,0))
    wheel.finish()
    export_glb("veh_wheel.glb")


if __name__ == "__main__":
    build_wheel()
    for model in CARS:
        build_car(model)

