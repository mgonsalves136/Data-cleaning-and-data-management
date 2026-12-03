"""Package the project without R histories, credentials, caches or installed libraries.
Run from any directory: python scripts/package_project.py
"""
from pathlib import Path
import ast,hashlib,json,zipfile
root=Path(__file__).resolve().parents[1]
skip={'.Rlibrary','.Rproj.user','__pycache__','.git'}
manifest=[]
for p in sorted(root.rglob('*')):
    if not p.is_file() or skip.intersection(p.relative_to(root).parts) or p.name in {'.Rhistory','.RData','.Renviron','delivery_manifest.json'} or p.suffix in {'.pyc','.log'}:continue
    if p.suffix=='.py':ast.parse(p.read_text(encoding='utf-8'))
    manifest.append({'path':p.relative_to(root).as_posix(),'bytes':p.stat().st_size,'sha256':hashlib.sha256(p.read_bytes()).hexdigest()})
for source in json.loads((root/'results/source_manifest.json').read_text(encoding='utf-8')):
    assert hashlib.sha256((root/'source'/source['file']).read_bytes()).hexdigest()==source['sha256']
assert (root/'source/cleaned_data_complete.csv').read_bytes()==(root/'data/cleaned_data_complete.csv').read_bytes()
tests=json.loads((root/'results/test_results.json').read_text());assert tests and all(tests.values())
(root/'results/delivery_manifest.json').write_text(json.dumps(manifest,indent=2),encoding='utf-8')
dest=root.parent/'Group16_RShiny_teamdata_2026-11-27.zip'
with zipfile.ZipFile(dest,'w',compression=zipfile.ZIP_DEFLATED,compresslevel=6) as z:
    for item in manifest:z.write(root/item['path'],root.name+'/'+item['path'])
    z.write(root/'results/delivery_manifest.json',root.name+'/results/delivery_manifest.json')
with zipfile.ZipFile(dest) as z:
    assert z.testzip() is None
    assert not any(x.endswith('.Rhistory') for x in z.namelist())
print('Archive:',dest,'\nFiles:',len(manifest)+1,'\nSize MiB:',round(dest.stat().st_size/1024**2,2),'\nR checks passed:',len(tests))
