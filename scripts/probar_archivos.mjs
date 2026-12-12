import {createClient} from '@supabase/supabase-js';
import {readFileSync} from 'node:fs';
import {parseEnv} from 'node:util';
const e=parseEnv(readFileSync('.env.local','utf8'));
if(!e.VITE_SUPABASE_PUBLISHABLE_KEY?.startsWith('sb_publishable_'))throw Error('Clave publicable requerida');
const c=createClient(e.VITE_SUPABASE_URL,e.VITE_SUPABASE_PUBLISHABLE_KEY,{auth:{persistSession:false,autoRefreshToken:false}});
const [role,id,path]=process.argv.slice(2);
if(!['anonimo','sin_perfil','colaborador','administrador','revisor'].includes(role)||!id||!path)throw Error('Indicar rol, UUID y ruta de archivo de prueba ajeno al colaborador');
let failures=0;
const check=(n,v)=>{console.log((v?'PASS':'FAIL')+' '+n);if(!v)failures++;};
const denied=x=>!!x.error&&[401,403].includes(x.status);
try{
 if(role!=='anonimo'){
 const a=await c.auth.signInWithPassword({email:process.env.RLS_EMAIL,password:process.env.RLS_PASSWORD});if(a.error)throw a.error;
 const r=await c.rpc('mi_rol');if(r.error||r.data!==(role==='sin_perfil'?null:role))throw Error('Rol incorrecto');
 }
 const privileged=['administrador','revisor'].includes(role);
 const q=await c.from('archivos').select('id,ruta,colaborador').eq('id',id);
 check('Lectura archivo ajeno',privileged?!q.error&&q.data.length===1&&q.data[0].ruta===path:denied(q)||(!q.error&&q.data.length===0));
 const s=await c.storage.from('aportes-privados').createSignedUrl(path,10);
 check('URL privada ajena',privileged?!s.error&&!!s.data?.signedUrl:!!s.error);
 const x=await c.rpc('exportar_sitios_autorizados');
 check('Exportación restringida',role==='administrador'?!x.error&&Array.isArray(x.data):denied(x));
 if(role==='administrador'&&!x.error)check('Campos públicos',x.data.every(v=>Object.keys(v).every(k=>['id','nombre','departamento','municipio','precision_geografica','geometry'].includes(k))&&v.geometry===null));
 console.log('Fallos: '+failures);process.exitCode=failures?1:0;
}finally{if(role!=='anonimo')await c.auth.signOut({scope:'local'});}
