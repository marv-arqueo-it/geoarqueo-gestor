import {test} from 'node:test';
import assert from 'node:assert/strict';
import {configuracion,probar} from './probar_exportador.mjs';
const env={GEOARQUEO_SUPABASE_URL:'https://proyecto.supabase.co',GEOARQUEO_SUPABASE_KEY:'sb_publishable_example',GEOARQUEO_EXPORT_UID:'00000000-0000-4000-8000-000000000001',GEOARQUEO_EXPORT_EMAIL:'test@example.test',GEOARQUEO_EXPORT_PASSWORD:'prueba'};
const cfg=configuracion(env);
const territorial=[{id:'X',nombre:'Ensayo',departamento:'Guatemala',municipio:null,precision_geografica:'departamental',geometry:null}];
const documental=[{id:'X',campos:{historia:'Ensayo'},caracteristicas:{},referencia:'Referencia de ensayo'}];
const snapshot={version:1,territorial,documental};
function mock(change) {
 return async (url,opt)=>{
   let path=new URL(url).pathname;
   const response=(status,body)=>({status,ok:status>=200&&status<300,json:async()=>body});
   if(path==='/auth/v1/token')return response(200,{user:{id:cfg.uid},access_token:'SECRETO-SINTETICO'});
   if(path==='/auth/v1/logout')return response(204,null);
   if(path.endsWith('/exportar_geoportal_sincronizado')){
     if(!opt.headers.Authorization)return response(401,{});
     return response(200,change?.snapshot??snapshot);
   }
   if(path.includes('/rpc/'))return response(403,{});
   return response(200,change?.leak&&path.endsWith('/sitios')?[{id:'privado'}]:[]);
 }
}
test('clave limitada y HTTPS',()=>{
 assert.throws(()=>configuracion({...env,GEOARQUEO_SUPABASE_KEY:'sb_secret_x'}));
 assert.throws(()=>configuracion({...env,GEOARQUEO_SUPABASE_URL:'https://example.test'}));
});
test('solo publica conteos y PASS',async()=>{
 const logs=[];
 assert.deepEqual(await probar(cfg,mock(),x=>logs.push(x)),{territorial:1,documental:1});
 assert(!logs.join(' ').includes('SECRETO-SINTETICO'));
});
test('rechaza lectura directa y geometría',async()=>{
 await assert.rejects(probar(cfg,mock({leak:true}),()=>{}),/Acceso indebido/);
 await assert.rejects(probar(cfg,mock({snapshot:{...snapshot,territorial:[{...territorial[0],geometry:{}}]}}),()=>{}),/Copia territorial/);
 await assert.rejects(probar(cfg,mock({snapshot:{...snapshot,documental:[{...documental[0],id:'huérfano'}]}}),()=>{}),/Copia documental/);
});
