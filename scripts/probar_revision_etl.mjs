// Prueba no destructiva de los RPC de revision ETL. Nunca envia IDs de aportes.
import { createClient } from '@supabase/supabase-js';
const expected=process.argv[2];
const roles=['anonimo','colaborador','revisor','administrador'];
if(!roles.includes(expected)) throw new Error('Uso: node --env-file=.env.local scripts/probar_revision_etl.mjs <rol>');
const url=process.env.VITE_SUPABASE_URL;
const key=process.env.VITE_SUPABASE_PUBLISHABLE_KEY;
if(!url||!key) throw new Error('Configuracion publica de Supabase no localizada');
const client=createClient(url,key,{auth:{persistSession:false,autoRefreshToken:false}});
let logged=false;
try {
  if(expected!=='anonimo'){
    const email=process.env.ETL_TEST_EMAIL,password=process.env.ETL_TEST_PASSWORD;
    if(!email||!password)throw new Error('Faltan credenciales temporales de prueba');
    const {error}=await client.auth.signInWithPassword({email,password});
    if(error)throw error;
    logged=true;
    const role=await client.rpc('mi_rol');
    if(role.error||role.data!==expected)throw new Error('La cuenta no corresponde al rol esperado');
  }
  const list=await client.rpc('listar_etl_revision',{p_departamento:null,p_ejecucion:null,p_desplazamiento:0});
  // Lista vacia: no hay ninguna posibilidad de revisar aportes reales.
  const review=await client.rpc('revisar_lote_etl',{
    p_departamento:'PRUEBA_SEGURIDAD',p_ejecucion:'PRUEBA_SEGURIDAD',
    p_ids:[],p_decision:'aprobado',p_observacion:'Prueba vacia sin modificaciones'
  });
  if(expected==='anonimo'||expected==='colaborador'){
    const denied=r=>r.error && (r.error.code==='42501' || (expected==='anonimo' && r.error.code==='PGRST202'));
    if(!denied(list)||!denied(review))throw new Error('Los controles de acceso no produjeron el rechazo esperado');
    console.log('PASS: acceso bloqueado para '+expected);
  } else {
    if(list.error||!Array.isArray(list.data?.lotes))throw new Error('Listado autorizado no disponible: '+(list.error?.message||'respuesta invalida'));
    if(!review.error||review.error.code!=='P0001'||!review.error.message.includes('Seleccion o justificacion invalida')){
      throw new Error('Una seleccion vacia no fue rechazada correctamente');
    }
    console.log('PASS: listado permitido y seleccion vacia rechazada para '+expected+'; lotes revisables='+list.data.lotes.length);
  }
} catch(error){
  console.error('[ERROR]',error.message);
  process.exitCode=1;
} finally {
  if(logged)await client.auth.signOut();
}
