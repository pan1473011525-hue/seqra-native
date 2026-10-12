#!/usr/bin/env python3
"""Inspect saved NSIS and ZIP payloads against the exact cross-build output."""
from pathlib import Path
import argparse, hashlib, json, struct, subprocess, tempfile, zipfile

parser=argparse.ArgumentParser()
parser.add_argument('--build-root',type=Path,required=True)
parser.add_argument('--seven-zip',type=Path,required=True)
args=parser.parse_args()
root=Path(__file__).resolve().parents[2]
app=root/'windows-tauri'
version=json.loads((app/'package.json').read_text())['version']
output=root/'docs/verification'/f'Seqra-Windows-{version}'
packages=root/'安装包'
portable=packages/f'Seqra-{version}-windows-portable'
installer=packages/f'Seqra-{version}-windows-installer.exe'
archive=Path(str(portable)+'.zip')
mirror=args.build_root/'windows-tauri'
def digest(path): return hashlib.sha256(path.read_bytes()).hexdigest()
def same(a,b):
    assert a.is_file() and b.is_file(),f'Missing payload: {a} / {b}'
    assert digest(a)==digest(b),f'Payload mismatch: {a} / {b}'
def pe(path):
    content=path.read_bytes(); offset=struct.unpack_from('<I',content,0x3c)[0]
    assert content[offset:offset+4]==b'PE\0\0',f'Not PE: {path}'
    machine=struct.unpack_from('<H',content,offset+4)[0]
    optional=offset+24;magic=struct.unpack_from('<H',content,optional)[0]
    directory=optional+(112 if magic==0x20b else 96)
    certificate,size=struct.unpack_from('<II',content,directory+8*4)
    return {'machine':hex(machine),'authenticode':bool(certificate and size)}
files=sorted(p for p in portable.rglob('*') if p.is_file())
for p in files:
    name=p.relative_to(portable).as_posix()
    assert not ('/server/data/' in name or p.suffix.lower() in {'.sqlite','.sqlite3','.pem','.key','.p12'}),f'Protected data: {name}'
with zipfile.ZipFile(archive) as z:
    assert z.testzip() is None,'ZIP CRC failed'
    assert len(z.namelist())==len(files),'ZIP has extra or missing entries'
    for p in files:
        name=p.relative_to(portable.parent).as_posix()
        assert hashlib.sha256(z.read(name)).hexdigest()==digest(p),f'ZIP payload mismatch: {name}'
exe=portable/'Seqra.exe'
same(exe,mirror/'src-tauri/target/x86_64-pc-windows-msvc/release/seqra-windows-tauri.exe')
assert pe(exe)['machine']=='0x8664'
with tempfile.TemporaryDirectory(prefix='seqra-nsis-verification-') as temporary:
    extracted=Path(temporary)
    tested=subprocess.run([str(args.seven_zip),'t',str(installer)],capture_output=True,text=True,check=True)
    unpacked=subprocess.run([str(args.seven_zip),'x','-y',str(installer),f'-o{extracted}'],capture_output=True,text=True,check=True)
    (output/'installer-extraction.log').write_text(tested.stdout+'\n'+unpacked.stdout)
    installer_app_sha256=digest(extracted/'seqra-windows-tauri.exe')
    for p in files:
        relative=p.relative_to(portable)
        target=Path('seqra-windows-tauri.exe') if relative.as_posix()=='Seqra.exe' else relative
        if relative.as_posix()=='Seqra.exe':
            # Tauri intentionally patches only the bundle-kind marker for NSIS.
            # Accept exactly that three-byte difference, no other binary change.
            unpacked_app=(extracted/target).read_bytes(); portable_app=p.read_bytes()
            marker=b'__TAURI_BUNDLE_TYPE_VAR_'
            assert portable_app.count(marker+b'UNK')==1 and unpacked_app.count(marker+b'NSS')==1
            assert portable_app.replace(marker+b'UNK',marker+b'NSS',1)==unpacked_app,'Unexpected installer application difference'
        else: same(p,extracted/target)
matched=[]
source_files=[p for base in [app/'src',app/'src-tauri/src'] for p in base.rglob('*') if p.is_file()]
source_files += [app/p for p in ['package.json','package-lock.json','src-tauri/Cargo.toml','src-tauri/Cargo.lock','src-tauri/tauri.conf.json']]
for p in source_files:
    relative=p.relative_to(app);same(p,mirror/relative);matched.append(str(relative))
for p in (app/'dist').rglob('*'):
    if p.is_file(): same(p,mirror/'dist'/p.relative_to(app/'dist'))
server_matches=[]
for p in [*(root/'server/src').rglob('*.js'),root/'server/package.json',root/'server/package-lock.json']:
    relative=p.relative_to(root/'server');same(p,portable/'resources/lan-server/server'/relative);server_matches.append(str(relative))
node=portable/'resources/lan-server/node/node.exe'
sqlite=portable/'resources/lan-server/server/node_modules/better-sqlite3/build/Release/better_sqlite3.node'
assert pe(node)['machine']==pe(sqlite)['machine']=='0x8664'
report={'date':'2026-10-12','version':version,'artifacts':[{'path':str(p),'bytes':p.stat().st_size,'sha256':digest(p)} for p in [installer,archive]],'portable_zip_crc':'PASS','portable_file_count':len(files),'portable_app':{**pe(exe),'sha256':digest(exe)},'installer_app_sha256':installer_app_sha256,'node':{**pe(node),'sha256':digest(node)},'sqlite':{**pe(sqlite),'sha256':digest(sqlite)},'nsis':pe(installer),'nsis_payload_extraction':'PASS: all resources match SHA-256; application differs only at Tauri bundle-kind marker UNK vs NSS (3 bytes)','protected_data_files':[],'source_build_mirror_matches':matched,'server_source_payload_matches':server_matches,'dist_matches_local_verified_build':True,'runtime_manifest':json.loads((app/'scripts/windows-runtime.json').read_text()),'windows_execution':'NOT TESTED','signing':'UNSIGNED application and installer'}
(output/'package-verification.json').write_text(json.dumps(report,ensure_ascii=False,indent=2)+'\n')
(output/'SHA256SUMS').write_text(''.join(f'{digest(p)}  {p.name}\n' for p in [installer,archive,exe]))
print(json.dumps({'verified_files':len(files),'source_files':len(matched),'server_files':len(server_matches),'artifacts':report['artifacts']},ensure_ascii=False,indent=2))
