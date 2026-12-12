import {readFileSync,writeFileSync} from 'node:fs';
import assert from 'node:assert/strict';
const [baseFile,exportFile,outFile]=process.argv.slice(2);
if(!baseFile||!exportFile||!outFile||outFile===baseFile||outFile===exportFile)throw Error('Uso: node scripts/preparar_publicacion.mjs base.json sitios-autorizados.json propuesta.json');
const base=JSON.parse(readFileSync(baseFile,'utf8')),incoming=JSON.parse(readFileSync(exportFile,'utf8'));
assert(Array.isArray(base)&&Array.isArray(incoming));
const keys=['id','nombre','departamento','municipio','precision_geografica','geometry'];
const seen=new Set(),existing=new Map(base.map(x=>[x.id,x]));
assert.equal(existing.size,base.length);
const changes=[];
for(const x of incoming){
 assert(x&&Object.keys(x).length===keys.length&&keys.every(k=>Object.hasOwn(x,k)));
 assert(typeof x.id==='string'&&/^GT-[A-Za-z0-9-]+$/.test(x.id)&&!seen.has(x.id));
 seen.add(x.id);
 assert(typeof x.nombre==='string'&&x.nombre.trim()&&typeof x.departamento==='string'&&x.departamento.trim());
 assert(x.municipio===null||typeof x.municipio==='string');
 assert(x.geometry===null&&x.precision_geografica==='municipal');
 const old=existing.get(x.id);
 changes.push({accion:old?'revisar_actualizacion':'revisar_alta',id:x.id,anterior:old?{nombre:old.nombre,departamento:old.departamento,municipio:old.municipio}:null,propuesta:x});
}
writeFileSync(outFile,JSON.stringify({estado:'revision_manual',total_base:base.length,total_autorizado:incoming.length,cambios:changes,nota:'No es un archivo para publicar. Ausencias no implican revocacion de registros historicos.'},null,2),{flag:'wx'});
console.log('Propuesta generada; base intacta. Cambios para revisar: '+changes.length);
