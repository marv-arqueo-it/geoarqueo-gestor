-- GeoArqueo Gestor / ETL-08C.3
-- Zona de recepcion privada. No modifica public ni Storage.
-- Aplicar una sola vez, como propietario de la base.
BEGIN;

CREATE SCHEMA etl;
REVOKE ALL ON SCHEMA etl FROM PUBLIC, anon, authenticated, service_role;

CREATE TABLE etl.ejecuciones (
    departamento text NOT NULL CHECK (btrim(departamento) <> ''),
    id_ejecucion text NOT NULL CHECK (id_ejecucion ~ '^[0-9]{8}_[0-9]{6}_[0-9]{6}$'),
    version_esquema text NOT NULL CHECK (version_esquema = '1.0'),
    sha256_paquete text NOT NULL CHECK (sha256_paquete ~ '^[0-9a-f]{64}$'),
    sha256_inventario text NOT NULL CHECK (sha256_inventario ~ '^[0-9a-f]{64}$'),
    ambiente jsonb NOT NULL CHECK (jsonb_typeof(ambiente) = 'object'),
    ejecucion jsonb NOT NULL CHECK (jsonb_typeof(ejecucion) = 'object'),
    integridad jsonb NOT NULL CHECK (jsonb_typeof(integridad) = 'object'),
    calidad jsonb NOT NULL CHECK (jsonb_typeof(calidad) = 'object'),
    recibido_en timestamptz NOT NULL DEFAULT now(),
    carga_autorizada boolean NOT NULL DEFAULT false CHECK (NOT carga_autorizada),
    publicacion_autorizada boolean NOT NULL DEFAULT false CHECK (NOT publicacion_autorizada),
    PRIMARY KEY (departamento, id_ejecucion),
    UNIQUE (sha256_paquete)
);

CREATE TABLE etl.fichas (
    departamento text NOT NULL,
    id_ejecucion text NOT NULL,
    id_ficha text NOT NULL CHECK (btrim(id_ficha) <> ''),
    numero_extraccion integer NOT NULL CHECK (numero_extraccion > 0),
    nombre text NOT NULL CHECK (btrim(nombre) <> ''),
    pagina_inicio integer NOT NULL CHECK (pagina_inicio > 0),
    pagina_fin integer NOT NULL CHECK (pagina_fin >= pagina_inicio),
    datos jsonb NOT NULL CHECK (jsonb_typeof(datos) = 'object'),
    PRIMARY KEY (departamento, id_ejecucion, id_ficha),
    UNIQUE (departamento, id_ejecucion, numero_extraccion),
    FOREIGN KEY (departamento, id_ejecucion)
      REFERENCES etl.ejecuciones (departamento, id_ejecucion)
);

CREATE TABLE etl.caracteristicas (
    departamento text NOT NULL,
    id_ejecucion text NOT NULL,
    id_ficha text NOT NULL,
    tipo text NOT NULL CHECK (btrim(tipo) <> ''),
    estado_provisional text NOT NULL CHECK (estado_provisional IN (
        'documentado','no_identificado','sin_informacion',
        'destruccion_reportada','revision_requerida'
    )),
    estado_validado_historico text CHECK (estado_validado_historico IN (
        'documentado','no_documentado','pendiente'
    )),
    datos jsonb NOT NULL CHECK (jsonb_typeof(datos) = 'object'),
    PRIMARY KEY (departamento, id_ejecucion, id_ficha, tipo),
    FOREIGN KEY (departamento, id_ejecucion, id_ficha)
      REFERENCES etl.fichas (departamento, id_ejecucion, id_ficha)
);

CREATE TABLE etl.imagenes (
    departamento text NOT NULL,
    id_ejecucion text NOT NULL,
    id_ficha text NOT NULL,
    ordinal integer NOT NULL CHECK (ordinal > 0),
    archivo text NOT NULL CHECK (btrim(archivo) <> ''),
    datos jsonb NOT NULL CHECK (jsonb_typeof(datos) = 'object'),
    publicacion_autorizada boolean NOT NULL DEFAULT false CHECK (NOT publicacion_autorizada),
    PRIMARY KEY (departamento, id_ejecucion, id_ficha, ordinal),
    FOREIGN KEY (departamento, id_ejecucion, id_ficha)
      REFERENCES etl.fichas (departamento, id_ejecucion, id_ficha)
);

CREATE TABLE etl.hallazgos (
    departamento text NOT NULL,
    id_ejecucion text NOT NULL,
    ordinal integer NOT NULL CHECK (ordinal > 0),
    id_ficha text,
    nivel text NOT NULL CHECK (btrim(nivel) <> ''),
    codigo text NOT NULL CHECK (btrim(codigo) <> ''),
    detalle jsonb NOT NULL,
    PRIMARY KEY (departamento, id_ejecucion, ordinal),
    FOREIGN KEY (departamento, id_ejecucion)
      REFERENCES etl.ejecuciones (departamento, id_ejecucion),
    FOREIGN KEY (departamento, id_ejecucion, id_ficha)
      REFERENCES etl.fichas (departamento, id_ejecucion, id_ficha)
);

CREATE TABLE etl.conciliaciones (
    departamento text NOT NULL,
    id_ejecucion text NOT NULL,
    id_ficha text NOT NULL,
    municipio_candidato_historico text,
    municipio_validado text,
    territorio_historico jsonb,
    indice_historico jsonb,
    PRIMARY KEY (departamento, id_ejecucion, id_ficha),
    FOREIGN KEY (departamento, id_ejecucion, id_ficha)
      REFERENCES etl.fichas (departamento, id_ejecucion, id_ficha)
);

ALTER TABLE etl.ejecuciones ENABLE ROW LEVEL SECURITY;
ALTER TABLE etl.fichas ENABLE ROW LEVEL SECURITY;
ALTER TABLE etl.caracteristicas ENABLE ROW LEVEL SECURITY;
ALTER TABLE etl.imagenes ENABLE ROW LEVEL SECURITY;
ALTER TABLE etl.hallazgos ENABLE ROW LEVEL SECURITY;
ALTER TABLE etl.conciliaciones ENABLE ROW LEVEL SECURITY;

-- Sin politicas ni permisos para roles de API en esta fase.
REVOKE ALL ON ALL TABLES IN SCHEMA etl FROM PUBLIC, anon, authenticated, service_role;
ALTER DEFAULT PRIVILEGES IN SCHEMA etl
    REVOKE ALL ON TABLES FROM PUBLIC, anon, authenticated, service_role;

COMMENT ON SCHEMA etl IS 'Recepcion privada ETL. No exponer en Data API ni publicar.';
COMMENT ON COLUMN etl.caracteristicas.estado_validado_historico IS
    'Decision historica independiente del estado provisional; NULL conserva pendiente sin decision.';
COMMENT ON TABLE etl.imagenes IS 'Solo metadatos privados; no contiene originales ni otorga licencias.';
COMMENT ON TABLE etl.conciliaciones IS 'Candidatos historicos; no constituyen cambios territoriales aprobados.';
COMMIT;
