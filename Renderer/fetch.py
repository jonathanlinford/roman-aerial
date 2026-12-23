import concurrent.futures as cf, os, subprocess, time
from pathlib import Path
# STScI Deep Zoom, with one-pixel overlaps. Download the six detail regions.
specs = [
         (17,131,249,40,28),(17,209,143,40,28),
         (16,55,117,40,28),(16,95,64,40,28)]
for cx,cy in [(37376,74240),(31360,54784),(44288,54400),(67328,32512)]:
    for level,step in [(16,512),(17,256)]:
        specs.append((level,round(cx/step)-20,round(cy/step)-14,40,28))
base = 'https://stsci-opo.org/STScI-01M8S7KHFSSGZG3Y26GBBRKDS8/manifest_files'
def fetch(item):
    level,x,y = item
    f=Path(f'tiles/{level}/{x}_{y}.jpg')
    if f.exists():return
    for i in range(4):
        part = f.with_suffix('.part')
        ret = subprocess.run(['curl','-fsSL','--max-time','25',f'{base}/{level}/{f.name}','-o',str(part)])
        if ret.returncode==0 and part.stat().st_size>500 and part.read_bytes()[:2]==b'\xff\xd8':
            os.replace(part,f)
            return
        time.sleep(2**i)
    raise RuntimeError(str(f))
with cf.ThreadPoolExecutor(max_workers=6) as pool:
    for level,x0,y0,n,m in specs:
        print('Region',level,x0,y0,flush=True)
        jobs=[(level,x,y) for y in range(y0,y0+m) for x in range(x0,x0+n)]
        for i,_ in enumerate(pool.map(fetch,jobs)):
            if i%200==199: print(i+1,len(jobs),flush=True)
