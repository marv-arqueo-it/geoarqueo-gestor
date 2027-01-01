import assert from 'node:assert/strict';
import {prepararEdicionDocumental} from '../src/publicacion-documental.js';
const data={
 copia:{campos:{historia:'Resumen público anterior',arquitectura:'Retirar si cambió el origen'},caracteristicas:{plazas:'documentado',edificios:'documentado'},referencia:'Referencia anterior'},
 origenes_copia:{historia:'a',arquitectura:'b',plazas:'c',edificios:'d'},
 candidatos:[
   {clave:'historia',clase:'texto',aporte_id:'a',valor:'Texto privado'},
   {clave:'arquitectura',clase:'texto',aporte_id:'nuevo',valor:'Texto privado nuevo'},
   {clave:'plazas',clase:'caracteristica',aporte_id:'c',valor:'documentado'},
   {clave:'edificios',clase:'caracteristica',aporte_id:'d',valor:'no_identificado'},
   {clave:'region',clase:'texto',aporte_id:'e',valor:'Nunca precargar texto privado'}]
};
const inicial=JSON.stringify(data);
assert.deepEqual(prepararEdicionDocumental(data),{
 seleccion:{historia:'Resumen público anterior',plazas:'documentado'},
 retirados:['arquitectura','edificios'],referencia:'Referencia anterior'});
assert.equal(JSON.stringify(data),inicial);
assert.deepEqual(prepararEdicionDocumental({candidatos:data.candidatos}),{seleccion:{},retirados:[],referencia:''});
assert.equal(Object.keys(prepararEdicionDocumental({...data,origenes_copia:{}}).seleccion).length,0);
assert.deepEqual(prepararEdicionDocumental({...data,candidatos:[]}).retirados,['historia','arquitectura','plazas','edificios']);
console.log('PASS: ETL-16A, precarga pública, origen vigente y ausencia de copia automática del texto privado');
