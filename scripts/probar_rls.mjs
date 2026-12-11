import {createClient} from '@supabase/supabase-js';
import {readFileSync} from 'node:fs';
import {parseEnv} from 'node:util';
const env=parseEnv(readFileSync('.env.local','utf8'));
const url=env.VITE_SUPABASE_URL,key=env.VITE_SUPABASE_PUBLISHABLE_KEY;
if(!url||!key||!key.startsWith('sb_publishable_'))throw Error('Se requiere URL y clave publicable sb_publishable_');
const expected=process.argv[2];
if(!['anonimo','sin_perfil','administrador','revisor','colaborador'].includes(expected))throw Error('Indicar rol esperado');
const client=createClient(url,key,{auth:{persistSession:false,autoRefreshToken:false,detectSessionInUrl:false}});
let failed=0;
function check(name,ok){console.log((ok?'PASS':'FAIL')+' '+name);if(!ok)failed++;}
try{
 if(expected!=='anonimo'){
 const email=process.env.RLS_EMAIL,password=process.env.RLS_PASSWORD;
 if(!email||!password)throw Error('Configurar RLS_EMAIL y RLS_PASSWORD temporalmente');
 const {error}=await client.auth.signInWithPassword({email,password});
 if(error)throw Error('Autenticación fallida: '+error.code);
 const {data,error:roleError}=await client.rpc('mi_rol');
 check('Rol esperado',!roleError&&data===(expected==='sin_perfil'?null:expected));
 }
 const allowed=['administrador','revisor','colaborador'].includes(expected);
 for(const table of ['sitios','fuentes']){
 const {data,count,error,status}=await client.from(table).select('id',{count:'exact'}).limit(1);
 console.log('Diagnóstico '+table+': '+JSON.stringify({status,count,filas:data?.length??null,codigo:error?.code??null,mensaje:error?.message??null}));
 check(table,allowed?!error&&count>0&&data?.length===1:expected==='anonimo'?((error?.code==='42501'&&[401,403].includes(status))||(!error&&count===0&&data?.length===0)):!error&&count===0&&data?.length===0);
 }
 if(expected!=='anonimo'){
 const {data,error}=await client.from('perfiles').select('id');
 check('Perfil propio',!error&&data.length===(allowed?1:0));
 }
 console.log('Fallos: '+failed);process.exitCode=failed?1:0;
}finally{if(expected!=='anonimo')await client.auth.signOut({scope:'local'});}
