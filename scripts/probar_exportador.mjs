// ETL-16B.2 - Verificación real por API. Solo lectura, sin archivos ni tokens en logs.
import { pathToFileURL } from 'node:url';
class EnsayoError extends Error {}
const uuid=/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

export function configuracion(env) {
  const url=(env.GEOARQUEO_SUPABASE_URL||'').trim();
  const key=(env.GEOARQUEO_SUPABASE_KEY||'').trim();
  const uid=(env.GEOARQUEO_EXPORT_UID||'').trim().toLowerCase();
  const email=(env.GEOARQUEO_EXPORT_EMAIL||'').trim();
  const password=env.GEOARQUEO_EXPORT_PASSWORD||'';
  if(!/^https:\/\/[a-z0-9]+\.supabase\.co$/.test(url) || !uuid.test(uid) || !email || !password)
    throw new EnsayoError('Configuración incompleta o URL inválida');
  // Admitir clave publicable actual, o anon JWT preexistente; nunca service_role.
  let legacyAnon=false;
  if(key.split('.').length===3) {
    try { legacyAnon=JSON.parse(Buffer.from(key.split('.')[1],'base64url').toString('utf8')).role==='anon'; } catch {}
  }
  if(!/^sb_publishable_[A-Za-z0-9_-]+$/.test(key) && !legacyAnon)
    throw new EnsayoError('Se requiere una clave publishable o anon, no una clave privilegiada');
  return {url,key,uid,email,password};
}

export async function probar(cfg, fetcher=fetch, log=console.log) {
  const {url,key,uid,email,password}=cfg;
  const llamar=(ruta,op={})=>fetcher(url+ruta,{
    ...op,redirect:'error',signal:AbortSignal.timeout(20000),
    headers:{apikey:key,...op.headers}
  });
  const post=(headers,body={})=>({method:'POST',headers:{'Content-Type':'application/json',...headers},body:JSON.stringify(body)});
  const rpc='/rest/v1/rpc/';
  const denegado=r=>[401,403].includes(r.status);
  let prueba=await llamar(rpc+'exportar_geoportal_sincronizado',post({}));
  if(!denegado(prueba)) throw new EnsayoError('Acceso anónimo no bloqueado o RPC inaccesible');
  log('PASS: acceso anónimo bloqueado');
  const resp=await llamar('/auth/v1/token?grant_type=password',post({}, {email,password}));
  if(!resp.ok) throw new EnsayoError('No fue posible autenticar la cuenta de exportación');
  const sesion=await resp.json();
  if(sesion.user?.id?.toLowerCase()!==uid || !sesion.access_token)
    throw new EnsayoError('La sesión no pertenece a la cuenta esperada');
  const headers={Authorization:'Bearer '+sesion.access_token};
  log('PASS: identidad de exportación comprobada');
  try {
    for(const [tabla,col] of [
      ['sitios','id'],['fuentes','id'],['aportes','id'],['archivos','id'],
      ['perfiles','id'],['sitios_caracteristicas','sitio_id'],['auditoria','id'],['publicaciones_sitios','sitio_id'],['publicaciones_documentales','sitio_id']
    ]) {
      prueba=await llamar('/rest/v1/'+tabla+'?select='+col+'&limit=1',{headers});
      if(!denegado(prueba)){
        if(!prueba.ok) throw new EnsayoError('No se pudo comprobar el aislamiento de '+tabla);
        const filas=await prueba.json();
        if(!Array.isArray(filas)||filas.length!==0) throw new EnsayoError('Acceso indebido a '+tabla);
      }
      log('PASS: acceso directo bloqueado a '+tabla);
    }
    prueba=await llamar('/storage/v1/object/list/aportes-privados',post(headers,{prefix:'',limit:1}));
    if(!denegado(prueba)) {
      if(!prueba.ok) throw new EnsayoError('No se pudo comprobar el aislamiento de Storage');
      const filas=await prueba.json();
      if(!Array.isArray(filas)||filas.length!==0) throw new EnsayoError('Acceso indebido a Storage privado');
    }
    log('PASS: listado de Storage privado bloqueado');
    prueba=await llamar(rpc+'exportar_sitios_autorizados',post(headers));
    if(!denegado(prueba)) throw new EnsayoError('RPC administrativa no bloqueada');
    log('PASS: exportación administrativa bloqueada');
    prueba=await llamar(rpc+'exportar_geoportal_sincronizado',post(headers));
    if(!prueba.ok) {
      // No imprimir texto/respuesta del servidor, ni siquiera al fallar.
      throw new EnsayoError('La RPC de sincronización rechazó la exportación (HTTP '+prueba.status+'). Revisar registro y copias autorizadas.');
    }
    const r=await prueba.json();
    const exact=(x,keys)=>x!==null&&typeof x==='object'&&!Array.isArray(x)&&
      Object.keys(x).length===keys.length&&keys.every(k=>Object.hasOwn(x,k));
    if(!exact(r,['version','territorial','documental'])||r.version!==1||!Array.isArray(r.territorial)||!Array.isArray(r.documental))
      throw new EnsayoError('Esquema de instantánea inválido');
    const ids=new Set();
    for(const t of r.territorial){
      if(!exact(t,['id','nombre','departamento','municipio','precision_geografica','geometry']) ||
        typeof t.id!=='string'||!t.id||ids.has(t.id)||typeof t.nombre!=='string'||typeof t.departamento!=='string'||
        t.geometry!==null||(t.municipio===null?t.precision_geografica!=='departamental':
          typeof t.municipio!=='string'||!t.municipio.trim()||t.precision_geografica!=='municipal'))
        throw new EnsayoError('Copia territorial inválida');
      ids.add(t.id);
    }
    const dIds=new Set();
    const campos=['region','temporalidad','primer_reporte','hallazgos','antecedentes','historia','arquitectura','distribucion_espacial','bibliografia'];
    const tipos=['monumentos','juego_pelota','edificios','arte_rupestre','plazas'];
    const estados=['documentado','no_identificado','sin_informacion','destruccion_reportada'];
    const obj=x=>x!==null&&typeof x==='object'&&!Array.isArray(x);
    const texto=(v,max)=>typeof v==='string'&&v.trim().length>0&&v.trim().length<=max;
    for(const d of r.documental){
      if(!exact(d,['id','campos','caracteristicas','referencia'])||!ids.has(d.id)||dIds.has(d.id)||
        !obj(d.campos)||!obj(d.caracteristicas)||!texto(d.referencia,1500)||
        Object.keys(d.campos).length+Object.keys(d.caracteristicas).length<1||
        Object.entries(d.campos).some(([k,v])=>!campos.includes(k)||!texto(v,5000))||
        Object.entries(d.caracteristicas).some(([k,v])=>!tipos.includes(k)||!estados.includes(v)))
        throw new EnsayoError('Copia documental inválida');
      dIds.add(d.id);
    }
    log('Territoriales autorizadas: '+r.territorial.length);
    log('Documentales autorizadas: '+r.documental.length);
    log('PASS: ETL-16B.2, exportación real y aislamiento por API; ningún archivo escrito');
    return {territorial:r.territorial.length,documental:r.documental.length};
  } finally {
    // Revoca el refresh token de esta sesión; no altera los datos ni otras sesiones.
    try { await llamar('/auth/v1/logout?scope=local',post(headers)); } catch {}
  }
}

if(process.argv[1] && import.meta.url===pathToFileURL(process.argv[1]).href) {
  try {
    await probar(configuracion(process.env));
  } catch(e) {
    // Solo nuestros mensajes controlados, no objetos HTTP ni credenciales.
    console.error('[ERROR] No se completó el ensayo. '+(e instanceof EnsayoError ? e.message : 'Error de conexión o respuesta'));
    process.exitCode=1;
  }
}
