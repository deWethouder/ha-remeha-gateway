"""Build both packages reproducibly with the Python standard library."""
from pathlib import Path
import hashlib,json,re,zipfile
ROOT=Path(__file__).resolve().parents[1]
OUT=ROOT/'dist'
HA=ROOT/'custom_components/remeha_gateway'
APP=ROOT/'tasmota'
def archive(name,entries,method):
    with zipfile.ZipFile(OUT/name,'w') as z:
        for path,filename in sorted(entries):
            item=zipfile.ZipInfo(filename,date_time=(2026,1,1,0,0,0))
            item.compress_type=method
            item.external_attr=0o100644<<16
            z.writestr(item,path.read_bytes())
    with zipfile.ZipFile(OUT/name) as z:
        assert z.testzip() is None
        return z.namelist()
def build():
    OUT.mkdir(exist_ok=True)
    manifest=json.loads((HA/'manifest.json').read_text())
    assert manifest['domain']==HA.name
    assert json.loads((ROOT/'hacs.json').read_text())['filename']=='remeha_gateway.zip'
    ha=[]
    for p in HA.rglob('*'):
        if not p.is_file() or '__pycache__' in p.parts:continue
        assert p.suffix in ('.py','.png','.js','.css','.json','.svg')
        if p.suffix=='.py':compile(p.read_text(),p.name,'exec')
        if p.suffix=='.json':json.loads(p.read_text())
        ha.append((p,p.relative_to(HA).as_posix()))
    assert 'manifest.json' in archive('remeha_gateway.zip',ha,zipfile.ZIP_DEFLATED)
    app=[(APP/n,n) for n in ('autoexec.be','home.html','settings.html','monitor.html','hardware.html')]
    text=(APP/'autoexec.be').read_text()
    assert 'Remeha.tapp#' in text and 'remeha.pub' in text and not re.search(r'[a-fA-F0-9]{100}',text)
    archive('Remeha.tapp',app,zipfile.ZIP_STORED)
    archive('Remeha-Gateway.zip',[(p,'custom_components/remeha_gateway/'+n) for p,n in ha]+[(OUT/'Remeha.tapp','Remeha.tapp'),(APP/'autoexec.be','tasmota/autoexec.be')]+[(p,p.name) for p in ROOT.glob('README*.md')]+[(p,'docs/'+p.name) for p in (ROOT/'docs').glob('*') if p.suffix in ('.md','.svg','.png','.webp','.jpg')],zipfile.ZIP_DEFLATED)
    lines=[hashlib.sha256((OUT/n).read_bytes()).hexdigest()+'  '+n for n in ('remeha_gateway.zip','Remeha.tapp','Remeha-Gateway.zip')]
    (OUT/'SHA256SUMS.txt').write_text('\n'.join(lines)+'\n')
    print(manifest['name'],manifest['version'],len(ha),'files')
if __name__=='__main__':build()
