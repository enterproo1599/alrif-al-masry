#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""يبني app/assets/js/data.js من الملفات الأصلية (HTML + KML + PDF + CSV)."""
import json, re, os, csv, collections, xml.etree.ElementTree as ET

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
UP = os.path.join(ROOT, 'uploads')
OUT = os.path.join(ROOT, 'app', 'assets', 'js', 'data.js')
os.makedirs(os.path.dirname(OUT), exist_ok=True)

html = open(os.path.join(UP, 'Minya_Roads_App.html'), encoding='utf-8').read()
base = json.loads(re.search(r'const BASE=(\{.*?\});\s*\n', html, re.S).group(1))

# ---- KML inventory ----
ns = {'k': 'http://www.opengis.net/kml/2.2'}
kml_path = os.path.join(UP, 'ALL ROAD KMZ.kml')
tree = ET.parse(kml_path)
root = tree.getroot()
placemarks = root.findall('.//k:Placemark', ns)
folders = root.findall('.//k:Folder', ns)
aligns = []
for pm in placemarks:
    nm = pm.findtext('k:name', namespaces=ns) or ''
    if 'AECC_ALIGNMENT' not in nm:
        continue
    desc = pm.findtext('k:description', namespaces=ns) or ''
    m = re.search(r'Name</td>\s*<td>([^<]*)</td>', desc)
    l = re.search(r'Overall Length</td>\s*<td>([^<]*)</td>', desc)
    aligns.append({'kml': nm, 'road': (m.group(1).upper() if m else ''), 'length': (l.group(1) if l else '')})

kml_info = {
    'file': 'ALL ROAD KMZ.kml',
    'bytes': os.path.getsize(kml_path),
    'placemarks': len(placemarks),
    'folders': len(folders),
    'alignments': len(aligns),
    'alignmentList': aligns,
    'docName': (root.find('k:Document/k:name', ns).text if root.find('k:Document/k:name', ns) is not None else ''),
}

# ---- CSV integrity ----
rows = list(csv.DictReader(open(os.path.join(UP, 'sections.csv'), encoding='utf-8-sig')))
companies = collections.Counter(r['company'].strip() for r in rows)
layers = collections.Counter(r['layer'].strip() for r in rows)
unmapped = sorted(set(r['road'].strip().upper() for r in rows) - set(base['roads']))
csv_info = {
    'rows': len(rows),
    'companies': dict(companies),
    'layers': dict(layers),
    'unmapped': unmapped,
    'minDate': min(r['date'].strip() for r in rows if r['date'].strip()),
    'maxDate': max(r['date'].strip() for r in rows if r['date'].strip()),
    'roads': len(set(r['road'].strip().upper() for r in rows)),
}

# ---- PDF text ----
pdf_text = {}
for name in os.listdir(UP):
    if name.lower().endswith('.pdf.txt'):
        key = name[:-4]
        pdf_text[key] = open(os.path.join(UP, name), encoding='utf-8').read()[:12000]

sources = [
    {'id': 'main-pdf', 'name': 'موقف تنفيذي — الشبكة الرئيسية', 'file': 'Copy of موقف تنفيذي  الريف مشروع مزراعتك في مصر1-9.pdf', 'asset': 'sources/main.pdf', 'type': 'pdf', 'desc': '7 شركات — 153.5 كم — حتى 23/11/2026'},
    {'id': 'center-pdf', 'name': 'موقف تنفيذي — المجمع الخدمي', 'file': 'موقف تنفيذي  الريف مشروع المجمع الخدمي بمنطقة غرب غرب المنيا.pdf', 'asset': 'sources/center.pdf', 'type': 'pdf', 'desc': '3 شركات — 6.73 كم — حتى 23/11/2026'},
    {'id': 'basins-pdf', 'name': 'موقف تنفيذي — الأحواض', 'file': 'موقف تنفيذي  الريف   الاحواض-6.pdf', 'asset': 'sources/basins.pdf', 'type': 'pdf', 'desc': '4 شركات — 32 حوضًا — حتى 05/11/2026'},
    {'id': 'sections-csv', 'name': 'sections.csv', 'file': 'sections.csv', 'asset': 'sources/sections.csv', 'type': 'csv', 'desc': '778 سطر استلام — المصدر الرسمي للقطاعات'},
    {'id': 'all-kml', 'name': 'ALL ROAD KMZ.kml', 'file': 'ALL ROAD KMZ.kml', 'asset': 'sources/all_roads.kml', 'type': 'kml', 'desc': 'تصدير Civil 3D — 6,895 عنصرًا — 18 محورًا'},
    {'id': 'build-py', 'name': 'build_kmz.py', 'file': 'build_kmz.py', 'asset': 'sources/build_kmz.py', 'type': 'py', 'desc': 'مولّد KMZ الأصلي (UTM 36N → WGS84)'},
    {'id': 'html', 'name': 'Minya_Roads_App.html', 'file': 'Minya_Roads_App.html', 'asset': 'sources/original.html', 'type': 'html', 'desc': 'الواجهة الأصلية والبيانات المدمجة'},
]

meta = {
    'appName': 'مدقات غرب غرب المنيا',
    'project': 'مشروع مزرعتك في مصر — غرب غرب المنيا',
    'client': 'شركة الريف المصري للتنمية',
    'consultant': 'المكتب الفني — الاستشاري',
    'version': '1.0.0',
    'built': '2026-12-03',
    'kml': kml_info,
    'csv': csv_info,
    'sources': sources,
    'pdfText': pdf_text,
}

js = '/* data.js — مُولَّد آليًا من الملفات الأصلية. لا تعدّله يدويًا. */\n'
js += 'window.BASE = ' + json.dumps(base, ensure_ascii=False, separators=(',', ':')) + ';\n'
js += 'window.APP_META = ' + json.dumps(meta, ensure_ascii=False, indent=1) + ';\n'
open(OUT, 'w', encoding='utf-8').write(js)
print('WROTE', OUT, os.path.getsize(OUT), 'bytes')
print('roads', len(base['roads']), 'secs', len(base['secs']), 'companies', len(base['comps']))
print('kml', kml_info['placemarks'], 'placemarks /', kml_info['folders'], 'folders /', kml_info['alignments'], 'alignments')
print('unmapped', csv_info['unmapped'])
