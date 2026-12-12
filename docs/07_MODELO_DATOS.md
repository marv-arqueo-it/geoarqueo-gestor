# Modelo lógico de datos

Migraciones 001–008 son fuente de verdad del esquema. perfiles vincula auth.users con rol; sitios contiene identificación y datos arqueológicos; sitios_caracteristicas relaciona sitio y tipo; fuentes documenta referencias por sitio; aportes registra propuestas y decisiones; auditoria conserva eventos; cat_departamentos y cat_municipios constituyen catálogo territorial; archivos vincula sitio, colaborador, ruta privada, derechos y revisión; publicaciones_sitios conserva copia autorizada por sitio. Total: diez tablas públicas de aplicación. Auth y Storage tienen esquemas propios.

Relaciones: sitio 1:N fuentes, características, aportes existentes y archivos; sitio 1:0..1 publicación. Propuestas de sitio nuevo pueden no tener sitio_id. Usuario vinculado a perfil y autoría/revisión. No almacenar coordenadas sensibles en exportación. Consultar SQL para tipos, restricciones y permisos exactos; este es un modelo lógico, no diccionario exhaustivo.
