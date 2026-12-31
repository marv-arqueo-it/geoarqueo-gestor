# ETL-16A · Edición, autorización agrupada y calidad

## Objetivo
Preparar un flujo repetible que mantenga separadas revisión, autorización y publicación. La migración 019 conserva la publicación territorial y documental independiente de 018.

- Al editar, solo se precargan campos de la copia pública anterior cuya revisión aprobada vigente coincide. No se copia texto privado automáticamente. El administrador debe confirmar los cambios y la referencia de nuevo. Si se retira un campo marcado no elegible, se advierte antes del reemplazo.
- Hasta 20 fichas por lote, preparadas y confirmadas individualmente. La cola permanece en memoria; al abandonar Publicaciones se pierde. La autorización conjunta es atómica y vuelve a validar los campos y su origen. Un conflicto de copia o territorio rechaza el lote completo; volver a consultar y preparar. La revocación sigue independiente.
- Bloqueo de marcadores de prueba exactos en nuevas autorizaciones (por ejemplo, "Autorizo"). No es una validación semántica ni una garantía de privacidad. Los registros autorizados antes de 019 no se cambian automáticamente. Corregir o revocar el piloto de prueba antes de sincronizar.
- Panel administrativo de calidad: conteos por departamento, pendientes territoriales, nombres sospechosos, coincidencias normalizadas y discrepancias entre nombre operativo y copia pública. Una alerta no implica un duplicado ni cambia registros. La edición de datos operativos sigue por aportes y revisión independiente.
- No confundir con la autorización automática: el nuevo lote solo confirma copias públicas dentro de Supabase. No modifica GitHub.

## Laboratorio
Con el laboratorio original y las migraciones 001–014 instaladas, ejecutar la simulación de Sacatepéquez:
```powershell
$simulacion = "D:\Arqueolab\geoarqueo-etl\resultados\03\20261219_220743_885477\exportacion\simulacion_etl.sql"
python .\scripts\probar_etl11b.py --simulacion "$simulacion" --edicion-lotes
node .\tests\edicion-documental.mjs
npm run build
```
Debe terminar en `PASS: ETL-16A, EDICION, LOTES, CALIDAD Y ROLLBACK COMPLETO`. La prueba de Node valida la precarga selectiva; las pruebas SQL cubren permisos, atomicidad, versiones, marcadores, auditoría previa y conservación de copias, diagnóstico y rollback. Tras comprobar respaldo, instalar migración 019 y desplegar el Gestor. El botón de editar requiere 019. Las funciones existentes conservan sus permisos.

## Piloto
Abrir Publicaciones como administrador; seleccionar Aguatepeque, comprobar precarga y referencia, no autorizar texto de prueba. Si se desea probar un lote real, preparar dos fichas con resúmenes contrastados y confirmar el lote. Comprobar actualización de indicadores, alertas de nombre y coincidencias nominales. No corregir por deducción.

## Próximo hito: ETL-16B
Sincronización de ambos JSON del geoportal desde las copias públicas autorizadas, usando una credencial exclusiva de exportación con permisos mínimos, validación, comparación, registro y despliegue coordinado. Primero ejecución bajo demanda y prueba de revocación; después programada. Una modificación operativa no dispara publicación. La revocación se reflejará en la próxima sincronización, no elimina el historial Git ni copias externas. No habilitar sincronización hasta resolver el piloto de prueba y comprobar permisos. No usar credenciales de administrador ni publicar tokens.
