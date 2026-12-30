# ETL-15E: publicación documental controlada

## Alcance
La revisión interna (015–017) no autoriza difusión. La migración 018 añade una copia documental independiente a la territorial existente. Solo un administrador puede listar candidatos aprobados por una persona distinta del autor, seleccionar campos vigentes, redactar resúmenes públicos, indicar una referencia bibliográfica, justificar y confirmar privacidad y derechos. Los estados de características se exportan sin evidencia privada. Los campos rechazados, pendientes, obsoletos o no revisados no están disponibles.

Exportación completa en `documentacion-autorizada.json`: cada entrada tiene exclusivamente `id`, `campos`, `caracteristicas` y `referencia`. No se incluyen imágenes, evidencia, coordenadas, identificadores de aportes o de usuarios ni rutas privadas. El control de patrones sensibles es auxiliar; el administrador debe verificar cada texto y las condiciones de reutilización y atribución. No escribir coordenadas, localizaciones precisas, nombres personales sensibles ni enlaces privados. No presentar "no identificado" documental como inexistencia arqueológica.

Una autorización documental reemplaza la anterior de esa ficha. Revocarla no altera la copia territorial. Revocar o emitir de nuevo la autorización territorial elimina la documental asociada; requiere autorización documental nueva. Las actualizaciones de los datos operativos no cambian por sí solas una copia autorizada. La exportación territorial sigue exactamente con seis campos.

## Prueba local (sin instalar 018 en producción)
Con el laboratorio original de integración (110 sitios, migraciones 001–014), simulación original de Sacatepéquez y PostgreSQL local en 127.0.0.1:55432:
```powershell
$simulacion = "D:\Arqueolab\geoarqueo-etl\resultados\03\20261219_220743_885477\exportacion\simulacion_etl.sql"
python .\scripts\probar_etl11b.py --simulacion "$simulacion" --publicacion-documental
npm run build
```
El último PASS debe ser ETL-15E, PUBLICACION DOCUMENTAL Y ROLLBACK COMPLETO. La prueba cubre la cadena previa, permisos, ausencia de publicación automática, selección de campos revisados, origen vigente, filtro sensible, auditoría, copias independientes, revocación y rollback.

## Instalación y piloto
Solo después de superar laboratorio y respaldo verificado: ejecutar `database/migrations/018_etl_publicacion_documental.sql` en SQL Editor de producción. Comprobar tabla con RLS y cero documentos; fusionar el PR y desplegar. En Publicaciones, elegir una ficha con campos revisados, redactar un resumen seguro con referencia, comprobar y autorizar. Descargar el nuevo JSON y verificar sus claves. Probar revocación y nueva exportación. La web pública todavía no consume este archivo: la integración del geoportal es ETL-15F. No subir el paquete privado ni imágenes. Al revocar después de desplegar un archivo público, se requiere regenerar y desplegar el JSON completo; Git conserva historial, por lo que nunca se deben publicar datos sensibles.
