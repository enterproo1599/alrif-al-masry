# -*- coding: utf-8 -*-
"""
build_kmz.py  -  يولّد Minya_Roads.kmz من ملف DXF + sections.csv
التشغيل:   python build_kmz.py  [--dxf path.dxf] [--csv sections.csv] [--out Minya_Roads.kmz]
لا يحتاج أي مكتبة خارجية (Python 3.8+ فقط).
لتحديث الحالة: عدّل sections.csv (سطر لكل قطاع مستلم) وشغّل السكريبت تاني.
"""
import sys, re, csv, math, zlib, struct, zipfile, argparse, collections, datetime
from xml.sax.saxutils import escape

# ============ إعدادات قابلة للتعديل ============
CONFIG = dict(
    project   = "مشروع مزرعتك - غرب غرب المنيا",
    client    = "شركة الريف المصري للتنمية",
    consultant= "الاستشاري - المكتب الفني",
    utm_zone  = 36,            # افتراض: UTM 36N (WGS84) - غيّره لو الإحداثيات مختلفة
    company_radio = True,      # True = شركة واحدة فقط تظهر في كل مرة (radioFolder)
    lod_px_per_label = 70,     # كل ما تزوّد الرقم الاستيشنات تظهر أبعد (أقل تزاحم)
    station_steps = [1000, 500, 100],   # أنواع الاستيشنات (متر)
    first_step_always = True,  # بداية ونهاية كل طريق تظهر دايماً
)
# طبقات التنفيذ: (كود، اسم، لون KML aabbggrr، عرض الخط)
LAYERS = [("form","الفرمة (Subgrade)","ff0080ff",5),
          ("g1","زلطية أولى (Layer 1)","ff00d7ff",5),
          ("g2","زلطية ثانية (Layer 2)","ff00b050",6)]
BASE_COLOR = "99aaaaaa"
COMPANIES = ["الخليج","الأندلس","فادماك","ام تي ناشيونال","الفرماوي"]
COMP_COLOR = {"الخليج":"ff3c14dc","الأندلس":"ffe16941","فادماك":"ff1e90ff","ام تي ناشيونال":"ffcd3278","الفرماوي":"ff32cd9a"}

# ربط اسم الطريق في الشات -> مسارات الـ DXF (C-ROAD بالترتيب داخل الملف)
# (رقم المسار, إزاحة الاستيشن, الطول المتوقع تقريباً للتحقق)
ROAD_MAP = {
 "MR2":[(0,0,3048)],"MR3":[(1,0,3048)],"MR4":[(2,0,3048)],"MR6":[(3,0,4921)],
 "SR1":[(4,0,3048)],"SR2":[(5,0,3048)],"SR3":[(6,0,3048)],"SR4":[(7,0,3048)],"SR5":[(8,0,4062)],
 "SR7":[(9,0,4921)],"SR8":[(10,0,4921)],"SR9":[(11,0,4921)],"SR10":[(12,0,4921)],"SR11":[(13,0,4921)],
 "SR12":[(14,0,1958)],"SR13":[(15,0,1958)],"SR14":[(16,0,1014)],
 "MR7":[(17,0,2032)],"MR8":[(18,0,4064)],"MR9":[(19,0,4064)],"MR11":[(20,0,3048)],"MR13":[(21,0,3920)],"MR10":[(22,0,3048)],
 "SR15":[(23,0,2032)],"SR16":[(24,0,4064)],"SR17":[(25,0,3048)],"SR18":[(26,0,3048)],"SR19":[(27,0,3048)],
 "SR20":[(28,0,1960)],"SR21":[(29,0,1960)],"SR22":[(30,0,4900)],"SR23":[(31,0,4900)],
 "SR24":[(32,0,3920)],"SR25":[(33,0,3920)],"SR26":[(34,0,3920)],"SR27":[(35,0,3920)],
 "SR6 LINK 2":[(36,0,2940)],"SR6 LINK 3":[(37,0,978)],"SR6 LINK 1":[(56,0,983)],
 "MR1":[(38,0,4863),(40,4947,2993)],
 "MR5":[(47,0,3046)],"MR5 LINK 2":[(41,0,961),(43,1045,1850),(45,2979,961)],
 "MR12":[(53,0,1958)],"MR12 LINK 1":[(50,0,2887),(52,2971,2993)],
 "MR9 LINK 1":[(49,0,1016)],"MR1 LINK 2":[(46,0,1014)],
}

# ============ قراءة DXF (بدون مكتبات) ============
def _pairs(path):
    with open(path,'r',encoding='utf-8',errors='replace',newline='') as f:
        while True:
            a=f.readline()
            if not a: return
            b=f.readline()
            try: yield int(a.strip()), b.rstrip('\r\n')
            except ValueError: continue
def read_alignments(path, layer="C-ROAD"):
    """يرجع قائمة مسارات (LWPOLYLINE على layer C-ROAD) كنقاط (E,N) مع تقسيم الأقواس."""
    out=[]; sec=None; cur=None; nxt=False
    def flush():
        if cur and cur['t']=='LWPOLYLINE' and cur.get(8)==layer: out.append(cur)
    for c,v in _pairs(path):
        if c==0:
            flush(); cur=None
            if v=='SECTION': nxt=True
            elif v=='ENDSEC': sec=None
            elif sec=='ENTITIES': cur={'t':v,'pts':[],'flag':0}
        elif nxt and c==2: sec=v; nxt=False
        elif cur is not None:
            if c==8: cur[8]=v
            elif c==70: cur['flag']=int(v)
            elif c==10: cur['pts'].append([float(v),0.0,0.0])
            elif c==20 and cur['pts']: cur['pts'][-1][1]=float(v)
            elif c==42 and cur['pts']: cur['pts'][-1][2]=float(v)
    flush()
    return [_sample(a['pts'],a['flag']&1) for a in out]
def _sample(pts,closed,step=3.0):
    res=[]; n=len(pts)
    for i in range(n if closed else n-1):
        x1,y1,b=pts[i]; x2,y2,_=pts[(i+1)%n]
        if i==0: res.append((x1,y1))
        if abs(b)<1e-9: res.append((x2,y2)); continue
        d=math.hypot(x2-x1,y2-y1); th=4*math.atan(b); R=d/(2*math.sin(th/2))
        mx,my=(x1+x2)/2,(y1+y2)/2; h=R*math.cos(th/2); nx,ny=-(y2-y1)/d,(x2-x1)/d
        cx,cy=mx-nx*h,my-ny*h; a1=math.atan2(y1-cy,x1-cx); k=max(2,int(abs(R*th)/step))
        for j in range(1,k+1):
            a=a1+th*j/k; res.append((cx+abs(R)*math.cos(a),cy+abs(R)*math.sin(a)))
        res[-1]=(x2,y2)
    return res

# ============ UTM -> WGS84 ============
def utm_to_ll(E,N,zone):
    a=6378137.0; f=1/298.257223563; k0=0.9996; e2=f*(2-f); ep2=e2/(1-e2)
    x=E-500000.0; M=N/k0; mu=M/(a*(1-e2/4-3*e2**2/64-5*e2**3/256))
    e1=(1-math.sqrt(1-e2))/(1+math.sqrt(1-e2))
    p=(mu+(3*e1/2-27*e1**3/32)*math.sin(2*mu)+(21*e1**2/16-55*e1**4/32)*math.sin(4*mu)
       +(151*e1**3/96)*math.sin(6*mu)+(1097*e1**4/512)*math.sin(8*mu))
    s,c,t=math.sin(p),math.cos(p),math.tan(p)
    N1=a/math.sqrt(1-e2*s*s); T1=t*t; C1=ep2*c*c; R1=a*(1-e2)/(1-e2*s*s)**1.5; D=x/(N1*k0)
    lat=p-(N1*t/R1)*(D*D/2-(5+3*T1+10*C1-4*C1*C1-9*ep2)*D**4/24+(61+90*T1+298*C1+45*T1*T1-252*ep2-3*C1*C1)*D**6/720)
    lon=(D-(1+2*T1+C1)*D**3/6+(5-2*C1+28*T1-3*C1*C1+8*ep2+24*T1*T1)*D**5/120)/c
    return math.degrees((zone*6-183)*math.pi/180+lon), math.degrees(lat)

# ============ مسار + استيشنات ============
class Road:
    def __init__(s,rid,parts,aligns):
        s.id=rid; s.parts=[]; s.warn=[]
        for idx,off,exp in parts:
            p=aligns[idx]; cum=[0.0]
            for i in range(len(p)-1): cum.append(cum[-1]+math.hypot(p[i+1][0]-p[i][0],p[i+1][1]-p[i][1]))
            if abs(cum[-1]-exp)>25: s.warn.append(f"{rid}: طول المسار {idx} = {cum[-1]:.0f} م (المتوقع {exp}) - راجع ROAD_MAP")
            s.parts.append(dict(p=p,cum=cum,off=off,end=off+cum[-1]))
        s.start=s.parts[0]['off']; s.end=s.parts[-1]['end']; s.length=sum(q['cum'][-1] for q in s.parts)
    def point(s,st):
        for q in s.parts:
            if q['off']-0.5<=st<=q['end']+0.5:
                d=min(max(st-q['off'],0),q['cum'][-1]); return _at(q,d)
        return None
    def slice(s,a,b):
        pts=[]
        for q in s.parts:
            lo,hi=max(a,q['off']),min(b,q['end'])
            if hi<=lo: continue
            d1,d2=lo-q['off'],hi-q['off']; pts.append(_at(q,d1))
            for i,c in enumerate(q['cum']):
                if d1<c<d2: pts.append(q['p'][i])
            pts.append(_at(q,d2))
        return pts
def _at(q,d):
    cum=q['cum']; lo,hi=0,len(cum)-1
    while hi-lo>1:
        m=(lo+hi)//2
        if cum[m]<=d: lo=m
        else: hi=m
    seg=cum[hi]-cum[lo] or 1.0; t=(d-cum[lo])/seg; (x1,y1),(x2,y2)=q['p'][lo],q['p'][hi]
    return (x1+t*(x2-x1),y1+t*(y2-y1))

def parse_st(s):
    m=re.match(r'\s*(\d+)\+(\d+(?:\.\d+)?)\s*$',s); return int(m.group(1))*1000+float(m.group(2))
def fmt_st(v): v=round(v); return f"{v//1000}+{v%1000:03d}"
def merge(iv):
    out=[]
    for a,b in sorted(iv):
        if out and a<=out[-1][1]: out[-1][1]=max(out[-1][1],b)
        else: out.append([a,b])
    return out

# ============ أيقونات PNG مولّدة ============
def png_circle(rgb,size=16):
    rows=[]; c=(size-1)/2
    for y in range(size):
        r=bytearray([0])
        for x in range(size):
            d=math.hypot(x-c,y-c)
            a=255 if d<=size/2-1 else (int(255*max(0,size/2-d)) if d<size/2 else 0)
            col=(255,255,255) if d>size/2-3 else rgb
            r+=bytes([col[0],col[1],col[2],a])
        rows.append(bytes(r))
    raw=b''.join(rows)
    def ch(t,d): return struct.pack('>I',len(d))+t+d+struct.pack('>I',zlib.crc32(t+d)&0xffffffff)
    return b'\x89PNG\r\n\x1a\n'+ch(b'IHDR',struct.pack('>IIBBBBB',size,size,8,6,0,0,0))+ch(b'IDAT',zlib.compress(raw))+ch(b'IEND',b'')
ICONS={"st_major":(255,255,255),"st_mid":(255,215,0),"st_minor":(180,180,180),"project":(220,20,60)}

# ============ توليد KML ============
def main():
    ap=argparse.ArgumentParser(); ap.add_argument('--dxf',default='ACAD-CIVIL_154_KM_ALRIF_ALMASRY_PART1__2_29-6-2026.dxf')
    ap.add_argument('--csv',default='sections.csv'); ap.add_argument('--out',default='Minya_Roads.kmz'); a=ap.parse_args()
    Z=CONFIG['utm_zone']
    print('قراءة DXF ...'); aligns=read_alignments(a.dxf); print(len(aligns),'مسار')
    roads={rid:Road(rid,parts,aligns) for rid,parts in ROAD_MAP.items()}
    for r in roads.values():
        for w in r.warn: print('تحذير:',w)
    # قراءة القطاعات
    secs=[]; unmapped=collections.Counter()
    for row in csv.DictReader(open(a.csv,encoding='utf-8-sig')):
        rid=row['road'].strip().upper()
        if rid not in roads: unmapped[rid]+=1; continue
        secs.append(dict(co=row['company'].strip(),road=rid,layer=row['layer'].strip(),a=parse_st(row['from']),b=parse_st(row['to']),
                         date=row['date'].strip(),note=row.get('note','').strip()))
    if unmapped: print('طرق في الـ CSV مالهاش مسار DXF (مش هتظهر):',dict(unmapped))
    ll=lambda xy: utm_to_ll(xy[0],xy[1],Z)
    def coords(pts): return ' '.join('%.7f,%.7f,0'%ll(p) for p in pts)
    LN={c:n for c,n,_,_ in LAYERS}
    byroad=collections.defaultdict(list)
    for s in secs: byroad[s['road']].append(s)
    def cover(rid,layer,co=None):
        return merge([(s['a'],s['b']) for s in byroad[rid] if s['layer']==layer and (co is None or s['co']==co)])
    def pct(rid,layer):
        r=roads[rid]; return 100*sum(min(b,r.end)-max(a,r.start) for a,b in cover(rid,layer) if b>r.start and a<r.end)/max(r.end-r.start,1)
    def table(rows,head):
        h=''.join(f'<th style="background:#333;color:#fff;padding:3px 6px">{escape(x)}</th>' for x in head)
        b=''.join('<tr>'+''.join(f'<td style="padding:2px 6px;border-bottom:1px solid #ddd">{escape(str(x))}</td>' for x in r)+'</tr>' for r in rows)
        return f'<table style="border-collapse:collapse;font-size:12px"><tr>{h}</tr>{b}</table>'
    def balloon(title,body): return f'<![CDATA[<div dir="rtl" style="font-family:Tahoma,Arial;min-width:300px"><h3 style="margin:0 0 6px">{escape(title)}</h3>{body}</div>]]>'
    K=[]; A=K.append
    A('<?xml version="1.0" encoding="UTF-8"?>\n<kml xmlns="http://www.opengis.net/kml/2.2"><Document>')
    A(f'<name>{escape(CONFIG["project"])}</name><open>1</open>')
    for code,name,col,w in LAYERS: A(f'<Style id="L_{code}"><LineStyle><color>{col}</color><width>{w}</width></LineStyle></Style>')
    A(f'<Style id="L_base"><LineStyle><color>{BASE_COLOR}</color><width>3</width></LineStyle></Style>')
    for k in ICONS:
        sc={'st_major':0.7,'st_mid':0.55,'st_minor':0.4,'project':1.0}[k]
        A(f'<Style id="{k}"><IconStyle><scale>{sc}</scale><Icon><href>files/{k}.png</href></Icon></IconStyle><LabelStyle><scale>{0.8 if k!="st_minor" else 0.65}</scale></LabelStyle><BalloonStyle><text>$[description]</text></BalloonStyle></Style>')
    A('<Style id="folder_radio"><ListStyle><listItemType>radioFolder</listItemType></ListStyle></Style>')
    today=datetime.date.today().strftime('%d/%m/%Y')
    totkm=sum(r.length for r in roads.values())/1000
    # --- معلومات المشروع
    allpts=[ll(p) for r in roads.values() for q in r.parts for p in q['p'][::50]]
    cx=sum(p[0] for p in allpts)/len(allpts); cy=sum(p[1] for p in allpts)/len(allpts)
    leg=table([[n,'لون الخط'] for _,n,_,_ in LAYERS],['الطبقة','ملاحظة'])
    comp_rows=[]
    for co in COMPANIES:
        L=[s for s in secs if s['co']==co]
        comp_rows.append([co,len({s['road'] for s in L}),len(L),'%.1f كم'%(sum(b-a for l,_ in [(0,0)] for a,b in [(0,0)])/1000) if False else ''])
    prog=[]
    for code,name,_,_ in LAYERS:
        done=sum(sum(b-a for a,b in cover(rid,code)) for rid in roads); tot=sum(r.end-r.start for r in roads.values())
        prog.append([name,'%.1f كم'%(done/1000),'%.1f%%'%(100*done/tot)])
    body=(f'<b>العميل:</b> {escape(CONFIG["client"])}<br><b>الاستشاري:</b> {escape(CONFIG["consultant"])}<br>'
          f'<b>طول الطرق المرسومة (من DXF):</b> {totkm:.1f} كم - <b>عدد الطرق المربوطة:</b> {len(roads)}<br><b>تاريخ التوليد:</b> {today}<br><br>'
          +table(prog,['الطبقة','المستلم','نسبة من الطول'])+'<br><small>نسب الإنجاز محسوبة على الطرق المربوطة فقط ومن الاستلامات المسجلة في sections.csv</small>')
    A(f'<Folder><name>ℹ معلومات المشروع</name><Placemark><name>{escape(CONFIG["project"])}</name><styleUrl>#project</styleUrl><description>{balloon(CONFIG["project"],body)}</description><Point><coordinates>{cx:.6f},{cy:.6f},0</coordinates></Point></Placemark></Folder>')
    def road_balloon(rid):
        r=roads[rid]; cos=sorted({s['co'] for s in byroad[rid]})
        rows=[[n,'%.0f%%'%pct(rid,c),'; '.join(f'{fmt_st(x)}→{fmt_st(y)}' for x,y in cover(rid,c)) or '-'] for c,n,_,_ in LAYERS]
        return balloon(f'الطريق {rid}',f'<b>البداية:</b> {fmt_st(r.start)} &nbsp; <b>النهاية:</b> {fmt_st(r.end)} &nbsp; <b>الطول:</b> {r.length:.0f} م<br><b>الشركات:</b> {escape("، ".join(cos) or "غير محدد")}<br><br>'+table(rows,['الطبقة','النسبة','المغطى']))
    # --- الشبكة المرجعية
    A('<Folder><name>الشبكة الكاملة (مرجع)</name><open>0</open>')
    for rid in sorted(roads,key=lambda x:(x[:2]!='MR',int(re.search(r'\d+',x).group()),x)):
        r=roads[rid]
        for q in r.parts:
            A(f'<Placemark><name>{escape(rid)}</name><styleUrl>#L_base</styleUrl><description>{road_balloon(rid)}</description><LineString><tessellate>1</tessellate><coordinates>{coords(q["p"])}</coordinates></LineString></Placemark>')
    A('</Folder>')
    # --- الشركات
    A('<Folder><name>الشركات</name><open>1</open>'+('<styleUrl>#folder_radio</styleUrl>' if CONFIG['company_radio'] else '')+'')
    for co in COMPANIES:
        cr=sorted({s['road'] for s in secs if s['co']==co},key=lambda x:(x[:2]!='MR',int(re.search(r'\d+',x).group()),x))
        A(f'<Folder><name>{escape(co)} ({len(cr)} طريق)</name><visibility>{1 if co==COMPANIES[0] or not CONFIG["company_radio"] else 0}</visibility>')
        for rid in cr:
            A(f'<Folder><name>{escape(rid)}</name><visibility>1</visibility>')
            for code,name,_,_ in LAYERS:
                L=sorted([s for s in secs if s['co']==co and s['road']==rid and s['layer']==code],key=lambda s:(s['a'],s['b']))
                if not L: continue
                A(f'<Folder><name>{escape(name)} ({len(L)})</name>')
                for s in L:
                    pts=roads[rid].slice(s['a'],s['b'])
                    if len(pts)<2: continue
                    rows=[['الشركة',co],['الطريق',rid],['الطبقة',name],['من استيشن',fmt_st(s['a'])],['إلى استيشن',fmt_st(s['b'])],['الطول',f"{s['b']-s['a']:.0f} م"],['تاريخ الاستلام',s['date']],['ملاحظات',s['note'] or '-']]
                    d=balloon(f'{rid} | {name}',table(rows,['البند','القيمة']))
                    A(f'<Placemark><name>{fmt_st(s["a"])} → {fmt_st(s["b"])}</name><styleUrl>#L_{code}</styleUrl><description>{d}</description><ExtendedData><Data name="company"><value>{escape(co)}</value></Data><Data name="road"><value>{rid}</value></Data><Data name="layer"><value>{code}</value></Data><Data name="from"><value>{fmt_st(s["a"])}</value></Data><Data name="to"><value>{fmt_st(s["b"])}</value></Data><Data name="date"><value>{s["date"]}</value></Data></ExtendedData><LineString><tessellate>1</tessellate><coordinates>{coords(pts)}</coordinates></LineString></Placemark>')
                A('</Folder>')
            A('</Folder>')
        A('</Folder>')
    A('</Folder>')
    # --- الاستيشنات (LOD)
    A('<Folder><name>الاستيشنات (تظهر حسب الزووم)</name><open>0</open>')
    for rid in sorted(roads,key=lambda x:(x[:2]!='MR',int(re.search(r'\d+',x).group()),x)):
        r=roads[rid]; box=[ll(p) for q in r.parts for p in q['p'][::10]]
        n,s_,e,w=max(p[1] for p in box)+1e-4,min(p[1] for p in box)-1e-4,max(p[0] for p in box)+1e-4,min(p[0] for p in box)-1e-4
        A(f'<Folder><name>{escape(rid)}</name>')
        for step in CONFIG['station_steps']:
            lod=int(CONFIG['lod_px_per_label']*r.length/step)
            A(f'<Folder><name>كل {step} م</name><Region><LatLonAltBox><north>{n:.6f}</north><south>{s_:.6f}</south><east>{e:.6f}</east><west>{w:.6f}</west></LatLonAltBox><Lod><minLodPixels>{lod}</minLodPixels><maxLodPixels>-1</maxLodPixels></Lod></Region>')
            st=math.ceil(r.start/step)*step
            while st<=r.end+0.1:
                if not any(st%b==0 for b in CONFIG['station_steps'] if b>step):
                    xy=r.point(st)
                    if xy:
                        lon,lat=ll(xy); sty='st_major' if step>=1000 else ('st_mid' if step>=500 else 'st_minor')
                        rows=[['الطريق',rid],['الاستيشن',fmt_st(st)],['Lon / Lat',f'{lon:.6f} / {lat:.6f}']]
                        for code,name,_,_ in LAYERS:
                            hit=[s for s in byroad[rid] if s['layer']==code and s['a']<=st<=s['b']]
                            rows.append([name,('مستلم - '+hit[-1]['co']+' - '+hit[-1]['date']) if hit else 'لم يُستلم'])
                        A(f'<Placemark><name>{fmt_st(st)}</name><styleUrl>#{sty}</styleUrl><description>{balloon(rid+" @ "+fmt_st(st),table(rows,["البند","القيمة"]))}</description><Point><coordinates>{lon:.7f},{lat:.7f},0</coordinates></Point></Placemark>')
                st+=step
            A('</Folder>')
        if CONFIG['first_step_always']:
            for st,lab in ((r.start,'بداية'),(r.end,'نهاية')):
                xy=r.point(st)
                if xy:
                    lon,lat=ll(xy); A(f'<Placemark><name>{rid} {lab} {fmt_st(st)}</name><styleUrl>#st_major</styleUrl><Point><coordinates>{lon:.7f},{lat:.7f},0</coordinates></Point></Placemark>')
        A('</Folder>')
    A('</Folder></Document></kml>')
    with zipfile.ZipFile(a.out,'w',zipfile.ZIP_DEFLATED) as z:
        z.writestr('doc.kml','\n'.join(K).encode('utf-8'))
        for k,rgb in ICONS.items(): z.writestr(f'files/{k}.png',png_circle(rgb))
    print('تم:',a.out,'| قطاعات:',len(secs))
if __name__=='__main__': main()
