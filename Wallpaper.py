"""Install this local movie in the current user's Aerials list, or undo the install."""
import datetime, json, os, plistlib, shutil, subprocess, sys, tempfile
from pathlib import Path
import platform
root=Path(__file__).resolve().parent
wall=Path.home()/'Library/Application Support/com.apple.wallpaper'
base=wall/'aerials'
catalog=base/'manifest/entries.json'
store=wall/'Store/Index.plist'
built=Path('/System/Library/ExtensionKit/Extensions/WallpaperAerialsExtension.appex/Contents/Resources/entries.json')
movie=root/'Renderer/Roman-30.mov'
poster=root/'Renderer/Preview.png'
asset='DA871FEC-5E97-4103-8F7C-C21AD0606233'
group='E61FCEE5-ABEE-4635-A4E0-D0B722F2F4DD'
sub='397610E9-29C2-4C94-A80C-388777305AF5'
name='Roman • Galactic Center'
back=wall.parent/'Roman Aerial'/'Original wallpaper'
files=[(movie,base/'videos'/f'{asset}.mov'),(poster,base/'thumbnails'/f'{asset}.png'),(poster,base/'thumbnails'/f'{sub}.png')]
def atom(path,data):
    with tempfile.NamedTemporaryFile(dir=path.parent,delete=False) as out:
        out.write(data)
        os.fchmod(out.fileno(),path.stat().st_mode & 0o777)
    os.replace(out.name,path)
def refresh():
    for process in ('WallpaperAerialsExtension','WallpaperAgent'):
        subprocess.run(['/usr/bin/pkill','-U',str(os.getuid()),'-x',process],check=False)
def our_choice(content):
    for choice in content['Choices']:
        if choice['Provider']=='com.apple.wallpaper.choice.aerials' and choice.get('Configuration'):
            if plistlib.loads(choice['Configuration']).get('assetID')==asset: return True
    return False
def tagged(path):
    result=subprocess.run(['/usr/bin/xattr','-p','SourceURL',path],capture_output=True,text=True)
    return result.stdout.strip()
def put(source,target):
    if target.exists() and tagged(target)!=source.as_uri():
        raise RuntimeError('Unexpected file '+str(target))
    tmp=target.with_name('.'+target.name+'.roman')
    subprocess.run(['/bin/cp','-c',source,tmp],check=True)
    subprocess.run(['/usr/bin/xattr','-w','SourceURL',source.as_uri(),tmp],check=True)
    subprocess.run(['/usr/bin/xattr','-w','LastETag','"'+str(source.stat().st_mtime_ns)+'"',tmp],check=True)
    tmp.chmod(0o600)
    os.replace(tmp,target)
def dump(obj):
    return plistlib.dumps(obj,fmt=plistlib.FMT_BINARY,sort_keys=False)
def main():
    if platform.system() != 'Darwin' or platform.mac_ver()[0].split('.')[0] != '27':
        raise SystemExit('The installer needs macOS 27. You can still open the movie in QuickTime.')
    mode=sys.argv[1]
    if mode not in ('install','restore'): raise ValueError(mode)
    original=catalog.read_bytes()
    old=store.read_bytes()
    data=json.loads(original)
    prefs=plistlib.loads(old)
    if mode == 'restore' and not (back/store.name).is_file():
        raise SystemExit('I couldn’t find your previous wallpaper settings.')
    if any(prefs.get(k) for k in ('Spaces','Displays')) or any(prefs[k]['Type']!='linked' for k in ('AllSpacesAndDisplays','SystemDefault')):
        raise RuntimeError('I left your settings alone. Use the same linked wallpaper and screen saver on every display and Space first.')
    if mode=='install':
        if not movie.exists() or not poster.exists(): raise RuntimeError('Missing movie or thumbnail')
        if not all(our_choice(prefs[k]['Linked']['Content']) for k in ('AllSpacesAndDisplays','SystemDefault')):
            # Each new installation gets its own snapshot of the current choice.
            # Reapplying while Roman is active must preserve the original choice.
            if any(our_choice(prefs[k]['Linked']['Content']) for k in ('AllSpacesAndDisplays','SystemDefault')):
                raise RuntimeError('Only one linked choice uses Roman. Restore before reinstalling.')
            if back.exists():
                os.replace(back, back.with_name('Saved '+datetime.datetime.now().strftime('%Y%m%d-%H%M%S-%f')))
            back.mkdir(mode=0o700,parents=True)
            shutil.copy2(catalog,back/catalog.name)
            shutil.copy2(store,back/store.name)
        if not (back/catalog.name).exists() or not (back/store.name).exists(): raise RuntimeError('Incomplete backup')
        for source,target in files: put(source,target)
    if mode == 'restore' and not any(our_choice(prefs[k]['Linked']['Content']) for k in ('AllSpacesAndDisplays','SystemDefault')) and not any(a['id']==asset for a in data['assets']):
        raise SystemExit('Roman is no longer installed.')
    data['assets']=[a for a in data['assets'] if a['id']!=asset]
    data['categories']=[a for a in data['categories'] if a['id']!=group]
    if mode=='install':
        data['version']=max(data['version'],json.loads(built.read_bytes())['version'])
        item=dict(id=asset,accessibilityLabel=name,localizedNameKey=name,
            categories=[group],subcategories=[sub],includeInShuffle=False,
            pointsOfInterest={},preferredOrder=0,shotID='ROMAN_GALACTIC_CENTER',
            previewImage=poster.as_uri(),showInTopLevel=True)
        item['url-4K-SDR-240FPS']=movie.as_uri()
        data['assets'].append(item)
        section=dict(id=sub,localizedDescriptionKey=name,localizedNameKey=name,
            preferredOrder=0,previewImage=poster.as_uri(),representativeAssetID=asset)
        data['categories'].append(dict(section,id=group,localizedNameKey='Roman Space Telescope',
            preferredOrder=6,subcategories=[section]))
        for key in ('AllSpacesAndDisplays','SystemDefault'):
            linked=prefs[key]['Linked']
            linked['Content']['Choices']=[dict(Provider='com.apple.wallpaper.choice.aerials',Files=[],
                Configuration=dump(dict(assetID=asset)))]
            linked['LastUse']=linked['LastSet']=datetime.datetime.now(datetime.timezone.utc).replace(tzinfo=None)
        newcatalog=json.dumps(data,ensure_ascii=False,indent=2).encode()
    else:
        before=plistlib.loads((back/store.name).read_bytes())
        for key in ('AllSpacesAndDisplays','SystemDefault'):
            if our_choice(prefs.get(key,{}).get('Linked',{}).get('Content',{'Choices':[]})): prefs[key]=before[key]
        previous=(back/catalog.name).read_bytes()
        prior=json.loads(previous)
        newcatalog=previous if dict(data,version=prior['version'])==prior else json.dumps(data,indent=2).encode()
    if catalog.read_bytes()!=original or store.read_bytes()!=old: raise RuntimeError('Settings changed during update')
    atom(catalog,newcatalog)
    try: atom(store,dump(prefs))
    except BaseException:
        atom(catalog,original)
        raise
    refresh()
    if mode=='restore':
        for source,target in files:
            if target.exists() and tagged(target)==source.as_uri(): target.unlink()
    print('Asked macOS to use Roman.' if mode == 'install' else 'Removed Roman from your wallpaper choices.')
    print('Your previous settings are in', back)
if __name__=='__main__': main()
