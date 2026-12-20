# ETL-13 — Conciliación territorial por lotes

## Objetivo

Proponer y revisar los municipios concordantes de fichas ETL que ya fueron
aprobadas como sitios. La propuesta se registra como aporte territorial normal.
El índice y la ficha deben coincidir con el catálogo de municipios. Ni el
paquete original ni sus dos dimensiones de evidencia se sobrescriben.

## Flujo

1. Instalar 013_etl_territorio.sql en el laboratorio que tenga 001–012.
2. Ejecutar scripts/probar_etl11b.py con el simulacion_etl.sql original de
   Sacatepéquez. La prueba comprueba 64 asignaciones, 11 pendientes y rollback.
3. Tras superar la prueba, respaldar producción, instalar 013, desplegar.
4. Administrador: Revisión → Preparar propuestas territoriales ETL. Seleccionar
   concordancias para enviar a revisión. El municipio vigente no cambia.
5. Revisor independiente: Revisión → Revisión territorial por lotes ETL.
   Contrastar con el PDF; seleccionar únicamente fichas verificadas y justificar.
6. Comprobar los conteos. No se autoriza ni exporta información pública.

La selección se limita a 100 por página. Un aporte rechazado conserva su
trazabilidad; si requiere corrección se usa la propuesta territorial individual.
Los conflictos, los enlaces pendientes y las coincidencias de una sola fuente
no son candidatos de este flujo. Tampoco se sobrescriben municipios ya asignados.
La vista y tabla puente son privadas; las RPC verifican el rol y la identidad.
