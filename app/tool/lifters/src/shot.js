// node shot.js out.png who:lift:u[:camx,camy,camz:lookx,looky,lookz] ...   -> contact sheet frames
const { chromium } = require('playwright'); const http = require('http'), fs = require('fs'), path = require('path');
const root = process.env.SITE || 'viewer'; const T = { '.html': 'text/html', '.js': 'text/javascript', '.glb': 'model/gltf-binary', '.webp': 'image/webp', '.hdr': 'application/octet-stream' };
(async () => {
  const srv = http.createServer((q, r) => { const f = path.join(root, q.url === '/' ? 'index.html' : q.url.split('?')[0]); fs.readFile(f, (e, d) => { if (e) { r.writeHead(404); r.end(); } else { r.writeHead(200, { 'content-type': T[path.extname(f)] || 'application/octet-stream' }); r.end(d); } }); }).listen(0);
  const b = await chromium.launch({ args: ['--use-gl=angle', '--use-angle=swiftshader', '--enable-unsafe-swiftshader', '--ignore-gpu-blocklist'] });
  const [W, H] = (process.env.VP || '900x900').split('x').map(Number); const p = await b.newPage({ viewport: { width: W, height: H }, deviceScaleFactor: +(process.env.DPR || 1), ignoreHTTPSErrors: true });
  p.on('console', m => { if (m.type() === 'error' || process.env.LOG) console.log('[page]', m.text().slice(0, 600)); }); p.on('pageerror', e => console.log('[err]', e.message));
  await p.goto(`http://localhost:${srv.address().port}/`); 
  await p.waitForFunction(() => window.__lab?.ready(), null, { timeout: 90000 }); await p.evaluate(() => { window.__hold = true; });
  const dir = process.argv[2]; fs.mkdirSync(dir, { recursive: true }); let i = 0;
  if (!process.env.UI) await p.addStyleTag({ content: 'header,footer{display:none!important}' });
  for (const a of process.argv.slice(3)) { if (a.startsWith('js=')) { await p.evaluate(a.slice(3)); continue; } const [w, l, u, c, k] = a.split(':'); const t = Date.now(); await p.evaluate(([w, l, u, c, k]) => __lab.at(w, l, u, c, k), [w, l, +u, c && c.split(',').map(Number), k && k.split(',').map(Number)]); await p.screenshot({ path: `${dir}/${String(i++).padStart(2, '0')}.png` }); if (process.env.TIME) console.log(a, Date.now() - t, 'ms'); }
  await b.close(); srv.close();
})().catch(e => { console.error(e); process.exit(1); });
