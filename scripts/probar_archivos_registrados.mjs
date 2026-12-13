import {createClient} from '@supabase/supabase-js';
import {readFileSync} from 'node:fs';
import {parseEnv} from 'node:util';
import {randomUUID} from 'node:crypto';
const e=parseEnv(readFileSync('.env.local','utf8'));
if(!e.VITE_SUPABASE_URL||!e.VITE_SUPABASE_PUBLISHABLE_KEY?.startsWith('sb_publishable_'))throw Error('Configuracion publicable requerida');
const client=()=>createClient(e.VITE_SUPABASE_URL,e.VITE_SUPABASE_PUBLISHABLE_KEY,{auth:{persistSession:false,autoRefreshToken:false}});
const a=client(),r=client(),d=client();
const image=readFileSync('pruebas_publicacion/seguridad/prueba.png');
const site=process.argv[2];
if(!site?.startsWith('TEST-H105-')||image.subarray(0,8).toString('hex')!=='89504e470d0a1a0a'||image.length>5242880)throw Error('Sitio de prueba y PNG requeridos');
const bucket=c=>c.storage.from('aportes-privados');
const run=randomUUID();
let failures=0;
const check=(n,v)=>{console.log((v?'PASS ':'FAIL ')+n);if(!v)failures++;};
const denied=x=>x.error?.code==='42501';
async function login(c,s,role){
 const x=await c.auth.signInWithPassword({email:process.env['RLS_EMAIL_'+s],password:process.env['RLS_PASSWORD_'+s]});
 if(x.error)throw Error('Login fallido: '+s);
 const q=await c.rpc('mi_rol');
 if(q.error||q.data!==role)throw Error('Rol incorrecto: '+s);
 return x.data.user.id;
}
async function fixture(c,uid){
 const path=uid+'/'+randomUUID()+'.png';
 console.log('Ruta de prueba: '+path);
 const up=await bucket(c).upload(path,image,{contentType:'image/png',upsert:false});
 if(up.error)throw Error('Carga fallida');
 const x=await c.rpc('registrar_archivo',{p_sitio:site,p_ruta:path,p_titulo:'PRUEBA-H10.5-'+run,p_descripcion:'Imagen sintetica. NO PUBLICAR.',p_tipo:'ilustracion',p_autor:'Auditoria interna',p_titular:'Auditoria interna',p_fuente:'PRUEBA-H10.5-'+run,p_licencia:'pendiente',p_credito:null,p_evidencia:null,p_fecha:null});
 if(x.error)throw Error('Registro fallido: '+x.error.message);
 console.log('Registro: '+x.data+' | '+path);
 return {id:x.data,path};
}
async function row(c,f){
 const q=await c.from('archivos').select('id,titulo,estado,ruta').eq('id',f.id).single();
 if(q.error)throw Error('Lectura de control fallida');
 return q.data;
}
const review=(c,f)=>c.rpc('revisar_archivo',{p_id:f.id,p_decision:'aprobado',p_observacion:'PRUEBA-H10.5-'+run+' NO PUBLICAR'});
try{
 const ua=await login(a,'A','colaborador'),ur=await login(r,'R','revisor'),ud=await login(d,'D','administrador');
 if(new Set([ua,ur,ud]).size!==3)throw Error('Cuentas distintas requeridas');
 const q=await a.from('sitios').select('id,nombre').eq('id',site).single();
 if(q.error||q.data.nombre!=='PRUEBA-H10.5 NO PUBLICAR')throw Error('Sitio sintetico no confirmado');
 const f=await fixture(a,ua),g=await fixture(r,ur);
 const original=await row(a,f);
 check('Registro autorizado',original.estado==='pendiente'&&(await row(r,g)).estado==='pendiente');
 const u=await a.from('archivos').update({titulo:'MODIFICACION NO AUTORIZADA'}).eq('id',f.id);
 check('SEG-03',denied(u)&&(await row(a,f)).titulo===original.titulo);
 await bucket(a).remove([f.path]);
 const read=await bucket(a).download(f.path);
 check('SEG-04',!read.error&&Buffer.from(await read.data.arrayBuffer()).equals(image)&&(await row(a,f)).ruta===f.path);
 const x=await review(a,f);
 check('SEG-05A',denied(x)&&(await row(a,f)).estado==='pendiente');
 const y=await review(r,g);
 check('SEG-05B',denied(y)&&(await row(r,g)).estado==='pendiente');
 if(failures)throw Error('Controles negativos fallidos');
 const z=await review(d,f);
 check('Aprobacion independiente',!z.error&&(await row(a,f)).estado==='aprobado');
 const response=await fetch(bucket(a).getPublicUrl(f.path).data.publicUrl,{redirect:'error'});
 check('SEG-08 URL publica bloqueada',[400,401,403,404].includes(response.status));
 await response.body?.cancel();
 const signed=await bucket(d).createSignedUrl(f.path,30);
 if(signed.error)throw Error('URL firmada fallida');
 const p=await fetch(signed.data.signedUrl,{redirect:'error'});
 check('Lectura autorizada',p.ok&&Buffer.from(await p.arrayBuffer()).equals(image));
}catch(err){console.error('ABORTADO: '+err.message);failures++;}
finally{
 await Promise.allSettled([a,r,d].map(c=>c.auth.signOut({scope:'local'})));
 console.log('Auditoria: '+run);
 console.log('Conservar rutas e IDs para limpieza administrativa.');
 console.log('Fallos: '+failures);
 process.exitCode=failures?1:0;
}
