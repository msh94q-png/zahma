// node tool/icon/serve.js  -> http://127.0.0.1:8766 shows icon.html; POST /save?name=x.png writes the PNG into tool/icon/out/.
const http = require('http'), fs = require('fs'), path = require('path');
const dir = __dirname, out = path.join(dir, 'out');
fs.mkdirSync(out, { recursive: true });
http.createServer((q, r) => {
  const u = new URL(q.url, 'http://x');
  if (q.method === 'POST' && u.pathname === '/save') {
    const name = path.basename(u.searchParams.get('name') || 'img.png').replace(/[^\w.-]/g, '');
    let b = '';
    q.on('data', d => (b += d));
    q.on('end', () => {
      fs.writeFileSync(path.join(out, name), Buffer.from(b.split(',')[1], 'base64'));
      r.end('ok');
    });
    return;
  }
  r.setHeader('Content-Type', 'text/html; charset=utf-8');
  r.end(fs.readFileSync(path.join(dir, 'icon.html')));
}).listen(8766, '127.0.0.1');
