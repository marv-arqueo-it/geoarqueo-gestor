-- ETL-11B: puente privado a las propuestas del flujo existente.
-- No crea sitios, caracteristicas, publicaciones ni objetos de Storage.
BEGIN;

CREATE TABLE etl.propuestas (
    departamento text NOT NULL,
    id_ejecucion text NOT NULL,
    id_ficha text NOT NULL,
    aporte_id uuid NOT NULL UNIQUE REFERENCES public.aportes(id) ON DELETE RESTRICT,
    autor uuid NOT NULL REFERENCES public.perfiles(id),
    registrado_en timestamptz NOT NULL DEFAULT now(),
    operador_bd text NOT NULL DEFAULT current_user,
    PRIMARY KEY (departamento, id_ejecucion, id_ficha),
    FOREIGN KEY (departamento, id_ejecucion, id_ficha)
        REFERENCES etl.fichas(departamento, id_ejecucion, id_ficha)
);

ALTER TABLE etl.propuestas ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON etl.propuestas FROM PUBLIC, anon, authenticated, service_role;
COMMENT ON TABLE etl.propuestas IS
    'Trazabilidad privada entre fichas documentales y aportes. No constituye aprobacion ni publicacion.';

CREATE FUNCTION etl.preparar_propuestas(
    p_departamento text,
    p_ejecucion text,
    p_autor uuid,
    p_esperadas integer,
    p_aplicar boolean DEFAULT false
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = ''
AS $func$
DECLARE
    v_lote etl.ejecuciones%ROWTYPE;
    v_total integer;
    v_invalidas integer;
    v_repetidas integer;
    v_colisiones integer;
    v_previas integer;
    v_creadas integer := 0;
    v_aporte uuid;
    v_ficha record;
    v_resultado jsonb;
BEGIN
    IF p_aplicar IS NULL OR p_esperadas IS NULL OR p_esperadas <= 0 THEN
        RAISE EXCEPTION 'Parametros de integracion invalidos';
    END IF;

    -- El operador privado debe identificar su propia cuenta real y debe
    -- existir una cuenta independiente que pueda revisar las propuestas.
    IF NOT EXISTS (
        SELECT 1 FROM public.perfiles p
        WHERE p.id = p_autor AND p.rol = 'administrador'
    ) OR NOT EXISTS (
        SELECT 1 FROM public.perfiles p
        WHERE p.id <> p_autor AND p.rol IN ('administrador','revisor')
    ) THEN
        RAISE EXCEPTION 'Se requiere autor administrador y revisor independiente';
    END IF;

    IF p_aplicar THEN
        -- Serializa dos intentos de integrar el mismo lote.
        SELECT * INTO STRICT v_lote FROM etl.ejecuciones e
        WHERE e.departamento = p_departamento AND e.id_ejecucion = p_ejecucion
        FOR UPDATE;
    ELSE
        SELECT * INTO STRICT v_lote FROM etl.ejecuciones e
        WHERE e.departamento = p_departamento AND e.id_ejecucion = p_ejecucion;
    END IF;

    IF v_lote.calidad->>'criticos' IS DISTINCT FROM '0'
       OR v_lote.calidad->'exportacion_privada_permitida' IS DISTINCT FROM 'true'::jsonb
       OR v_lote.carga_autorizada OR v_lote.publicacion_autorizada THEN
        RAISE EXCEPTION 'Lote incompatible con el flujo provisional';
    END IF;

    SELECT count(*) INTO v_total FROM etl.fichas f
    WHERE f.departamento = p_departamento AND f.id_ejecucion = p_ejecucion;

    IF v_total <> p_esperadas
       OR v_lote.calidad->>'fichas' IS DISTINCT FROM p_esperadas::text THEN
        RAISE EXCEPTION 'Conteo incompatible: esperadas %, recibidas %', p_esperadas, v_total;
    END IF;

    SELECT count(*) INTO v_previas FROM etl.propuestas p
    WHERE p.departamento = p_departamento AND p.id_ejecucion = p_ejecucion;

    -- Solo fichas de origen provisional. El municipio candidato permanece
    -- en etl hasta contar con una decision territorial explicita.
    SELECT count(*) INTO v_invalidas
    FROM etl.fichas f
    WHERE f.departamento = p_departamento AND f.id_ejecucion = p_ejecucion
      AND (
        NOT public.nuevo_sitio_valido(jsonb_build_object(
            'nombre', f.nombre, 'departamento', f.departamento, 'municipio', NULL
        ))
        OR NOT public.territorio_valido(f.departamento, NULL)
        OR jsonb_typeof(f.datos->'archivo_fuente') IS DISTINCT FROM 'string'
        OR length(btrim(f.datos->>'archivo_fuente')) NOT BETWEEN 1 AND 240
        OR (f.datos->>'archivo_fuente') !~* '[.]pdf$'
        OR strpos(f.datos->>'archivo_fuente','/') > 0
        OR strpos(f.datos->>'archivo_fuente',chr(92)) > 0
        OR (f.datos->>'archivo_fuente') ~ '[[:cntrl:]]'
        OR f.datos->'municipio_validado' IS DISTINCT FROM 'null'::jsonb
        OR f.datos->'publicacion_autorizada' IS DISTINCT FROM 'false'::jsonb
        OR f.datos->>'estado_revision' IS DISTINCT FROM 'pendiente'
        OR NOT EXISTS (
            SELECT 1 FROM etl.conciliaciones c
            WHERE (c.departamento,c.id_ejecucion,c.id_ficha) =
                  (f.departamento,f.id_ejecucion,f.id_ficha)
              AND c.municipio_validado IS NULL
        )
      );

    SELECT coalesce(sum(g.n),0)::integer INTO v_repetidas
    FROM (
        SELECT count(*) AS n FROM etl.fichas f
        WHERE f.departamento = p_departamento AND f.id_ejecucion = p_ejecucion
        GROUP BY lower(btrim(f.nombre)) HAVING count(*) > 1
    ) g;

    SELECT count(*) INTO v_colisiones
    FROM etl.fichas f
    WHERE f.departamento = p_departamento AND f.id_ejecucion = p_ejecucion
      AND (
        EXISTS (
            SELECT 1 FROM public.sitios s WHERE s.departamento = f.departamento
              AND lower(btrim(s.nombre)) = lower(btrim(f.nombre))
        ) OR EXISTS (
            SELECT 1 FROM public.aportes a
            WHERE a.campo = 'nuevo_sitio' AND a.estado = 'pendiente'
              AND a.valor->>'departamento' = f.departamento
              AND lower(btrim(a.valor->>'nombre')) = lower(btrim(f.nombre))
        )
      );

    v_resultado := jsonb_build_object(
        'departamento',p_departamento,
        'id_ejecucion',p_ejecucion,
        'fichas',v_total,
        'invalidas',v_invalidas,
        'nombres_repetidos',v_repetidas,
        'colisiones_catalogo_o_pendientes',v_colisiones,
        'propuestas_previas',v_previas,
        'apto',v_invalidas = 0 AND v_repetidas = 0 AND v_colisiones = 0 AND v_previas = 0,
        'municipio_asignado_automaticamente',false,
        'publicacion_autorizada',false
    );

    IF p_aplicar THEN
        IF v_resultado->'apto' IS DISTINCT FROM 'true'::jsonb THEN
            RAISE EXCEPTION 'Lote bloqueado: %',v_resultado;
        END IF;

        FOR v_ficha IN
            SELECT f.id_ficha,f.nombre,f.departamento,f.pagina_inicio,
                   f.pagina_fin,f.datos->>'archivo_fuente' AS archivo
            FROM etl.fichas f
            WHERE f.departamento = p_departamento AND f.id_ejecucion = p_ejecucion
            ORDER BY f.numero_extraccion
        LOOP
            INSERT INTO public.aportes (autor,campo,valor,fuente,pagina)
            VALUES (
                p_autor,'nuevo_sitio',
                jsonb_build_object('nombre',btrim(v_ficha.nombre),
                    'departamento',v_ficha.departamento,'municipio',NULL),
                'Inventario arqueologico departamental; documento: ' || v_ficha.archivo,
                format('PDF %s-%s',v_ficha.pagina_inicio,v_ficha.pagina_fin)
            ) RETURNING id INTO v_aporte;

            INSERT INTO etl.propuestas (departamento,id_ejecucion,id_ficha,aporte_id,autor)
            VALUES (p_departamento,p_ejecucion,v_ficha.id_ficha,v_aporte,p_autor);
            v_creadas := v_creadas + 1;
        END LOOP;
        IF v_creadas <> p_esperadas THEN
            RAISE EXCEPTION 'Conteo de propuestas incompatible';
        END IF;
    END IF;

    RETURN v_resultado || jsonb_build_object(
        'modo',CASE WHEN p_aplicar THEN 'propuestas_pendientes' ELSE 'simulacion' END,
        'propuestas_creadas',v_creadas
    );
END;
$func$;

REVOKE ALL ON FUNCTION etl.preparar_propuestas(text,text,uuid,integer,boolean)
    FROM PUBLIC, anon, authenticated, service_role;
COMMENT ON FUNCTION etl.preparar_propuestas(text,text,uuid,integer,boolean) IS
    'Operador privado. Solo propuestas pendientes, modo simulacion por defecto. No autoriza carga definitiva.';

COMMIT;
