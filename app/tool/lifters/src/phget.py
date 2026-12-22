import json,urllib.request,sys,concurrent.futures as cf,os
def g(u): return urllib.request.urlopen(urllib.request.Request(u,headers={'User-Agent':'Mozilla/5.0'}),timeout=60).read()
def one(a):
    d=json.loads(g('https://api.polyhaven.com/files/'+a)); o=[]
    for k,s in(('Diffuse','c'),('Rough','r'),('nor_gl','n')):
        u=d[k]['2k']['jpg']['url']; f=f'dl/phtex/{a}_{s}.jpg'
        if not os.path.exists(f): open(f,'wb').write(g(u))
        o.append(os.path.getsize(f)//1000)
    return a,o
with cf.ThreadPoolExecutor(6) as e: print(*e.map(one,sys.argv[1:]),sep='\n')
