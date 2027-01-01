# ETL-16B.1: puente de exportación de solo lectura

Primera fase: una cuenta Auth exclusiva sin perfil operativo, revocable por SQL, solo puede invocar la RPC de exportación. Devuelve una única instantánea JSON de las copias territoriales y documentales autorizadas, no de los datos crudos. No modifica el gestor ni el geoportal.

## Laboratorio
Ejecutar `python .\scripts\probar_etl11b.py --simulacion "$simulacion" --sincronizacion` en el laboratorio local de integración habitual. La migración 020 y la prueba se revierten al terminar. No ejecutar contra producción.

## Producción (solo después de las pruebas)
Respaldar, instalar 020 y verificar los permisos. La lista de exportadores queda vacía. La cuenta de servicio se creará después, sin fila en public.perfiles. No usar claves service_role, contraseñas de la base de datos ni cuentas de administración en GitHub.

La RPC rechaza copias antiguas con marcadores de prueba o campos inválidos. No descarta silenciosamente una ficha ni altera las autorizaciones existentes. Los nombres repetidos o extensos siguen siendo alertas que requieren revisión humana. La automatización de publicación, los secretos y la programación quedan para fases posteriores, con un ensayo primero sin escritura.
