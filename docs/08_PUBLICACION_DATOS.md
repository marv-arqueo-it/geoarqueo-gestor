# Gobernanza de publicación

Separar dato interno, aprobación de aporte y autorización pública. Administrador revisa sensibilidad, fuentes y justificación antes de autorizar. RPC autorizar_publicacion_sitio guarda copia con id, nombre, departamento, municipio, precision_geografica municipal y geometry null. Exportar JSON solo como administrador. scripts/preparar_publicacion.mjs genera propuesta de revisión manual, no publicación automática ni fusión definitiva. Ausencia en exportación no implica revocación histórica.

Revisar cambios y derechos antes de integrar al geoportal. Revocación elimina autorización interna pero no retira automáticamente copias ya publicadas; gestionar retirada del portal y evaluar historial. Fotografías originales privadas; no publicar derivados hasta autorización de derechos, revisión de sensibilidad y eliminación de metadatos de ubicación. Mantener trazabilidad de versión y aprobación.
