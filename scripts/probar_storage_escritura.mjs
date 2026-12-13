import { createClient } from '@supabase/supabase-js';
import { readFileSync } from 'node:fs';
import { parseEnv } from 'node:util';
import { randomUUID } from 'node:crypto';

const env = parseEnv(readFileSync('.env.local','utf8'));
const url = env.VITE_SUPABASE_URL;
const key = env.VITE_SUPABASE_PUBLISHABLE_KEY;
if (!url || !key?.startsWith('sb_publishable_')) throw Error('Se requiere URL y clave publicable');
const client = () => createClient(url,key,{auth:{persistSession:false,autoRefreshToken:false}});
const a = client(), b = client(), anon = client();
const image = readFileSync('pruebas_publicacion/seguridad/prueba.png');
if (image.length > 5242880 || image.subarray(0,8).toString('hex') !== '89504e470d0a1a0a') throw Error('PNG de prueba invalido');
const bucket = 'aportes-privados';
const storage = c => c.storage.from(bucket);
const upload = (c,path) => storage(c).upload(path,image,{contentType:'image/png',upsert:false});
let failures=0;
const check=(name,ok)=>{console.log((ok?'PASS ':'FAIL ')+name);if(!ok)failures++;};
const denied = e => !!e && [401,403].includes(Number(e.statusCode ?? e.status));
const missing = e => !!e && [400,404].includes(Number(e.statusCode ?? e.status));
const paths=[];
async function login(c,email,password){
 if(!email||!password)throw Error('Faltan credenciales de prueba');
 const x=await c.auth.signInWithPassword({email,password});
 if(x.error)throw Error('Autenticacion fallida');
 const role=await c.rpc('mi_rol');
 if(role.error||role.data!=='colaborador')throw Error('Se requiere rol colaborador');
 return x.data.user.id;
}
try {
 const idA=await login(a,process.env.RLS_EMAIL_A,process.env.RLS_PASSWORD_A);
 const idB=await login(b,process.env.RLS_EMAIL_B,process.env.RLS_PASSWORD_B);
 if(idA===idB)throw Error('Las cuentas deben ser distintas');
 const own=idA+'/'+randomUUID()+'.png';
 const foreign=idB+'/'+randomUUID()+'.png';
 const anonymous=idA+'/'+randomUUID()+'.png';
 paths.push([a,own],[b,foreign],[a,anonymous]);
 const positive=await upload(a,own);
 check('SEG-12 carga propia',!positive.error);
 if(positive.error)throw Error('Control positivo fallo; pruebas negativas no concluyentes');
 const read=await storage(a).download(own);
 check('SEG-13 lectura propia',!read.error && Buffer.from(await read.data.arrayBuffer()).equals(image));
 const noAuth=await upload(anon,anonymous);
 check('SEG-01 carga anonima',denied(noAuth.error));
 const cross=await upload(a,foreign);
 check('SEG-02 carga ajena',denied(cross.error));
 const crossRead=await storage(b).download(own);
 check('Aislamiento lectura ajena',denied(crossRead.error)||missing(crossRead.error));
 const publicUrl=storage(a).getPublicUrl(own).data.publicUrl;
 const response=await fetch(publicUrl,{redirect:'error'});
 check('SEG-06 URL publica', [400,401,403,404].includes(response.status));
 await response.body?.cancel();
 const remove=await storage(a).remove([own]);
 const after=await storage(a).download(own);
 check('SEG-14 limpieza propia',!remove.error && (missing(after.error)||denied(after.error)));
 // El propietario puede cargar exactamente la misma ruta tras eliminarla.
 const again=await upload(a,own);
 check('SEG-14 confirmacion de eliminacion',!again.error);
} catch(e){console.error('ABORTADO: '+e.message);failures++;}
finally {
 for(const [c,path] of paths){
  try {
   const x=await storage(c).remove([path]);
   if(x.error){console.error('Limpieza pendiente: '+path);failures++;}
  }catch{console.error('Limpieza pendiente: '+path);failures++;}
 }
 await Promise.allSettled([a.auth.signOut({scope:'local'}),b.auth.signOut({scope:'local'})]);
 console.log('Fallos: '+failures);
 process.exitCode=failures?1:0;
}
