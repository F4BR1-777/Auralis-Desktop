import http from 'node:http';
import {createGoogle} from './google.mjs';
import {readFile} from 'node:fs/promises';
import {fileURLToPath} from 'node:url';
import {spawn} from 'node:child_process';
const port=5178, url=`http://127.0.0.1:${port}`;
const files={'/':['index.html','text/html; charset=utf-8'],'/style.css':['style.css','text/css; charset=utf-8'],'/app.js':['app.js','text/javascript; charset=utf-8'],'/icon.svg':['icon.svg','image/svg+xml']};
const google=createGoogle();
const json=(res,status,data)=>{res.writeHead(status,{'Content-Type':'application/json; charset=utf-8','Cache-Control':'no-store','X-Content-Type-Options':'nosniff','Cross-Origin-Resource-Policy':'same-origin'});res.end(JSON.stringify(data));};
const server=http.createServer(async(req,res)=>{
  if(req.headers.host!==`127.0.0.1:${port}`){res.writeHead(403);return res.end();}
  let target;try{target=new URL(req.url,url);}catch{res.writeHead(400);return res.end();}
  if(target.origin!==url){res.writeHead(403);return res.end();}
  if(target.pathname==='/oauth/callback'&&req.method==='GET'){
    const ok=await google.callback(target.searchParams);
    res.writeHead(ok?200:400,{'Content-Type':'text/html; charset=utf-8','Cache-Control':'no-store','Content-Security-Policy':"default-src 'none'; frame-ancestors 'none'; base-uri 'none'",'Referrer-Policy':'no-referrer'});
    return res.end('<!doctype html><html lang="es"><meta charset="utf-8"><title>Auralis</title><h1>'+(ok?'Cuenta conectada':'No se pudo conectar')+'</h1><p>Cierra esta pestaña y vuelve a Auralis. Pulsa Actualizar conexión.</p></html>');
  }
  if(target.pathname.startsWith('/api/google/')){
    if(req.headers['x-auralis-request']!=='1'||(req.headers.origin&&req.headers.origin!==url)||(req.headers['sec-fetch-site']&&req.headers['sec-fetch-site']!=='same-origin'))return json(res,403,{error:'Solicitud no autorizada.'});
    const k=target.pathname.slice('/api/google/'.length);
    try{if(req.method==='POST'&&k==='start')return json(res,200,await google.start());if(req.method==='POST'&&k==='disconnect')return json(res,200,await google.disconnect());if(req.method==='GET'&&k==='status')return json(res,200,await google.status());if(req.method==='GET'&&['likes','playlists','items'].includes(k))return json(res,200,await google.list(k,target.searchParams));return json(res,404,{error:'Ruta desconocida.'});}catch(e){return json(res,400,{error:e.message==='fetch failed'?'Error de conexión con Google.':String(e.message||'Error de conexión.').slice(0,250)});}
  }
  if(!['GET','HEAD'].includes(req.method)){res.writeHead(403);return res.end();}
  const f=files[req.url];if(!f){res.writeHead(404);return res.end('Not found');}
  try{const data=await readFile(new URL('./public/'+f[0],import.meta.url));res.writeHead(200,{'Content-Type':f[1],'Cache-Control':'no-store','X-Content-Type-Options':'nosniff','Referrer-Policy':'strict-origin-when-cross-origin','Content-Security-Policy':"default-src 'self'; script-src 'self'; style-src 'self' 'unsafe-inline'; img-src 'self' blob: data:; media-src 'self' blob:; frame-src https://www.youtube-nocookie.com https://www.youtube.com; connect-src 'self'; object-src 'none'; base-uri 'none'; form-action 'none'; frame-ancestors 'none'",'Permissions-Policy':'camera=(), microphone=(), geolocation=()'});res.end(req.method==='HEAD'?undefined:data);}catch{res.writeHead(500);res.end('Error');}
});
server.on('error',e=>{console.error('No se pudo iniciar:',e.message);process.exitCode=1;});
server.listen(port,'127.0.0.1',()=>{console.log(`Auralis: ${url}\nCierra esta ventana para detener el servidor.`);if(process.platform==='win32'&&!process.argv.includes('--no-open')){const p=spawn('cmd.exe',['/d','/c','start','',url],{stdio:'ignore',windowsHide:true});p.on('error',()=>{});}});
