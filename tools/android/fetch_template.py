"""Download only the Android parts of the Godot 4.8 export templates.

Usage: python3 fetch_template.py ~/.local/share/godot/export_templates/4.8.stable
"""
import urllib.request,zipfile,io,os,sys
U="https://github.com/godotengine/godot-builds/releases/download/4.8-stable/Godot_v4.8-stable_export_templates.tpz"
class R(io.RawIOBase):
    def __init__(s): s.n=int(urllib.request.urlopen(urllib.request.Request(U,method='HEAD')).headers['Content-Length']); s.p=0
    def seekable(s): return True
    def readable(s): return True
    def tell(s): return s.p
    def seek(s,o,w=0): s.p=o if w==0 else (s.p+o if w==1 else s.n+o); return s.p
    def readinto(s,b):
        if s.p>=s.n: return 0
        e=min(s.p+len(b),s.n)-1; d=urllib.request.urlopen(urllib.request.Request(U,headers={'Range':f'bytes={s.p}-{e}'})).read(); b[:len(d)]=d; s.p+=len(d); return len(d)
z=zipfile.ZipFile(io.BufferedReader(R(),8<<20)); O=sys.argv[1]; os.makedirs(O,exist_ok=True)
for n in z.namelist():
    if n in('templates/version.txt','templates/android_release.apk','templates/android_debug.apk'):
        with z.open(n) as f,open(O+'/'+os.path.basename(n),'wb') as g:
            while (c:=f.read(4<<20)): g.write(c)
        print(n,os.path.getsize(O+'/'+os.path.basename(n)))
