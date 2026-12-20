# ETL-12 — Revision por lotes ETL

Requiere migraciones 010 y 011 y los ensayos ETL-11B/11C. La migracion 012 agrega dos RPC, sin exponer el esquema privado: listado minimo paginado y decision atomica de hasta 100 IDs explicitos de un unico lote. Nunca selecciona/decide todo el lote en el servidor y nunca publica. Las funciones existentes se conservan. Cada aporte se tramita con public.revisar_aporte y su auditoria, incluyendo homonimos. Las cuentas de autor y revisor permanecen independientes.

## Laboratorio

Si ya existe la base geoarqueo_integracion_pruebas con 011 y rollback limpio, instalar solo 012 con psql y ON_ERROR_STOP. Si es una base nueva, el preparador incluye todas las migraciones necesarias. Ejecutar scripts/probar_etl11b.py con el SQL de simulacion privado original. Esperar PASS de listado minimo, controles de identidad/seleccion, rollback atomico de una aprobacion parcial y las 75 aprobaciones de ensayo (185 sitios/185 fuentes/1 publicacion sintetica). El ROLLBACK final devuelve el laboratorio a 110 sitios, 1 publicacion y cero aportes/ETL. La autenticacion local es simulada; comprobar la API real antes de usar la funcion con datos operativos.

## Produccion

Verificar respaldo preventivo, fusionar la rama probada, descargar main, instalar 012 en el SQL Editor de Supabase y ejecutar npm run build. Si el frontend se despliega antes de instalar el RPC nuevo, la revision individual permanece disponible. Tras desplegar, revisar que los perfiles colaborador y sin perfil no puedan usar los RPC, que la cuenta autora no vea sus propias propuestas en el listado de lotes, y que el revisor independiente vea el lote pendiente. El script probar_revision_etl.mjs permite verificar anonimo, colaborador y revisor/administrador sin enviar IDs de aportes reales; las credenciales entran temporalmente por variables de proceso ETL_TEST_EMAIL y ETL_TEST_PASSWORD, nunca se guardan ni se suben. Ejecutar con node --env-file=.env.local scripts/probar_revision_etl.mjs <rol>. Los roles autorizados deben rechazar la seleccion vacia; los no autorizados deben recibir denegacion.

## Uso

En Revision, elegir el lote y contrastar cada ficha con el documento local. Seleccionar solo las fichas efectivamente revisadas, ingresar justificacion, marcar la confirmacion de revision y confirmar la decision. El boton de seleccion de pagina no reemplaza la revision documental. Un cambio de pagina/lote descarta la seleccion. Si hay un error, se recarga la bandeja: no reintentar a ciegas. No se copian candidatos territoriales, caracteristicas, imagenes ni coordenadas. La autorizacion de publicacion sigue siendo independiente. La segunda revision de un aporte ya tramitado falla sin modificar las otras fichas.
