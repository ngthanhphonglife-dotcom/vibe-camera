// Tạo 2 bản từ src/index.html:
//  - www/       : bản đóng gói vào app iOS (Capacitor), không dùng service worker
//  - dist-web/  : bản web/PWA để host online (có manifest + service worker, cài được từ trình duyệt)
import fs from 'node:fs';
const ver = JSON.parse(fs.readFileSync('package.json', 'utf8')).version;
const src = fs.readFileSync('src/index.html', 'utf8');
if (!src.includes('<!--PWA-->') || !src.includes('const PWA=/*PWA*/false;')) throw new Error('src/index.html thiếu dấu hiệu PWA');
for (const d of ['www', 'dist-web']) { fs.rmSync(d, { recursive: true, force: true }); fs.mkdirSync(d); }

fs.writeFileSync('www/index.html', src);

const head = '<link rel="manifest" href="manifest.webmanifest"><link rel="icon" href="icon-192.png"><link rel="apple-touch-icon" href="icon-512.png"><meta name="apple-mobile-web-app-capable" content="yes"><meta name="mobile-web-app-capable" content="yes">';
fs.writeFileSync('dist-web/index.html', src.replace('<!--PWA-->', head).replace('const PWA=/*PWA*/false;', 'const PWA=true;'));
for (const f of ['icon-192.png', 'icon-512.png']) fs.copyFileSync('assets/' + f, 'dist-web/' + f);
fs.writeFileSync('dist-web/manifest.webmanifest', JSON.stringify({
  name: 'Vibe Camera', short_name: 'Vibe', start_url: '.', scope: '.', display: 'standalone',
  background_color: '#0e1116', theme_color: '#0e1116', lang: 'vi',
  icons: [
    { src: 'icon-192.png', sizes: '192x192', type: 'image/png', purpose: 'any' },
    { src: 'icon-512.png', sizes: '512x512', type: 'image/png', purpose: 'any' }
  ]
}, null, 2));
fs.writeFileSync('dist-web/sw.js', `const C='vibe-${ver}';
const FILES=['./','index.html','manifest.webmanifest','icon-192.png','icon-512.png'];
self.addEventListener('install',e=>{e.waitUntil(caches.open(C).then(c=>c.addAll(FILES)).then(()=>self.skipWaiting()))});
self.addEventListener('activate',e=>{e.waitUntil(caches.keys().then(k=>Promise.all(k.filter(x=>x!==C).map(x=>caches.delete(x)))).then(()=>self.clients.claim()))});
self.addEventListener('fetch',e=>{if(e.request.method!=='GET')return;e.respondWith(caches.match(e.request).then(r=>r||fetch(e.request)))});
`);
console.log('Đã build phiên bản', ver, '-> www/ và dist-web/');
