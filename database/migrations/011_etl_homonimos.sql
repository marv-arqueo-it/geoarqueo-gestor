-- ETL-11C: conciliacion explicita de homonimos, sin cambiar nombres ni municipios.
-- Aplicar despues de 010 y antes de generar el primer lote de propuestas.
BEGIN;

DO $guard$
BEGIN
    IF EXISTS (SELECT 1 FROM etl.propuestas) THEN
        RAISE EXCEPTION '011 requiere el puente ETL sin propuestas previas';
    END IF;
END;
$guard$;

ALTER TABLE etl.propuestas ADD COLUMN sitio_operativo text UNIQUE
    REFERENCES public.sitios(id) ON DELETE RESTRICT;
COMMENT ON COLUMN etl.propuestas.sitio_operativo IS
    'Vinculo al sitio creado por el revisor independiente, nunca por la carga ETL.';

CREATE TABLE etl.homonimos_confirmados (
    departamento text NOT NULL,
    id_ejecucion text NOT NULL,
    id_ficha_a text NOT NULL,
    id_ficha_b text NOT NULL,
    confirmado_por uuid NOT NULL REFERENCES public.perfiles(id),
    justificacion text NOT NULL CHECK (length(btrim(justificacion)) BETWEEN 1 AND 2000),
    confirmado_en timestamptz NOT NULL DEFAULT now(),
    operador_bd text NOT NULL DEFAULT current_user,
    PRIMARY KEY(departamento,id_ejecucion,id_ficha_a,id_ficha_b),
    CHECK(id_ficha_a < id_ficha_b),
    FOREIGN KEY(departamento,id_ejecucion,id_ficha_a)
       REFERENCES etl.fichas(departamento,id_ejecucion,id_ficha),
    FOREIGN KEY(departamento,id_ejecucion,id_ficha_b)
       REFERENCES etl.fichas(departamento,id_ejecucion,id_ficha)
);
ALTER TABLE etl.homonimos_confirmados ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON etl.homonimos_confirmados FROM PUBLIC,anon,authenticated,service_role;

CREATE FUNCTION etl.confirmar_homonimia(
    p_departamento text, p_ejecucion text,
    p_ficha_a text, p_ficha_b text,
    p_autor uuid, p_justificacion text
) RETURNS void
LANGUAGE plpgsql SECURITY INVOKER SET search_path=''
AS $func$
DECLARE v_a etl.fichas%ROWTYPE; v_b etl.fichas%ROWTYPE;
BEGIN
    IF p_ficha_a IS NULL OR p_ficha_b IS NULL OR p_ficha_a=p_ficha_b
       OR p_justificacion IS NULL OR length(btrim(p_justificacion)) NOT BETWEEN 1 AND 2000
       OR NOT EXISTS (SELECT 1 FROM public.perfiles p WHERE p.id=p_autor AND p.rol='administrador') THEN
        RAISE EXCEPTION 'Decision de homonimia invalida';
    END IF;
    PERFORM 1 FROM etl.ejecuciones e
      WHERE (e.departamento,e.id_ejecucion)=(p_departamento,p_ejecucion) FOR UPDATE;
    IF NOT FOUND THEN RAISE EXCEPTION 'Lote inexistente'; END IF;
    IF EXISTS (SELECT 1 FROM etl.propuestas p
               WHERE (p.departamento,p.id_ejecucion)=(p_departamento,p_ejecucion)) THEN
        RAISE EXCEPTION 'Resolver homonimos antes de preparar las propuestas';
    END IF;
    SELECT * INTO STRICT v_a FROM etl.fichas f
      WHERE (f.departamento,f.id_ejecucion,f.id_ficha)=(p_departamento,p_ejecucion,p_ficha_a);
    SELECT * INTO STRICT v_b FROM etl.fichas f
      WHERE (f.departamento,f.id_ejecucion,f.id_ficha)=(p_departamento,p_ejecucion,p_ficha_b);
    IF lower(btrim(v_a.nombre))<>lower(btrim(v_b.nombre)) THEN
        RAISE EXCEPTION 'Las fichas no comparten el mismo nombre normalizado';
    END IF;
    INSERT INTO etl.homonimos_confirmados
        (departamento,id_ejecucion,id_ficha_a,id_ficha_b,confirmado_por,justificacion)
    VALUES (p_departamento,p_ejecucion,least(p_ficha_a,p_ficha_b),
        greatest(p_ficha_a,p_ficha_b),p_autor,btrim(p_justificacion));
END;
$func$;
REVOKE ALL ON FUNCTION etl.confirmar_homonimia(text,text,text,text,uuid,text)
    FROM PUBLIC,anon,authenticated,service_role;
COMMENT ON FUNCTION etl.confirmar_homonimia(text,text,text,text,uuid,text) IS
    'Decision documental del operador de confianza: dos fichas representan sitios distintos. No valida territorio ni aprueba aportes.';

CREATE OR REPLACE FUNCTION etl.preparar_propuestas(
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
    v_homonimos_pendientes integer;
    v_pares_confirmados integer;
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

    -- Cada par de fichas con el mismo nombre necesita una decision explicita.
    -- Si hay tres o mas fichas homonimas, se deben resolver todos los pares.
    SELECT count(*) INTO v_homonimos_pendientes
    FROM etl.fichas f
    WHERE f.departamento = p_departamento AND f.id_ejecucion = p_ejecucion
      AND EXISTS (
        SELECT 1 FROM etl.fichas otra
        WHERE (otra.departamento,otra.id_ejecucion)=(f.departamento,f.id_ejecucion)
          AND otra.id_ficha<>f.id_ficha
          AND lower(btrim(otra.nombre))=lower(btrim(f.nombre))
          AND NOT EXISTS (
            SELECT 1 FROM etl.homonimos_confirmados h
            WHERE (h.departamento,h.id_ejecucion)=(f.departamento,f.id_ejecucion)
              AND h.id_ficha_a=least(f.id_ficha,otra.id_ficha)
              AND h.id_ficha_b=greatest(f.id_ficha,otra.id_ficha)
          )
      );
    SELECT count(*) INTO v_pares_confirmados FROM etl.homonimos_confirmados h
    WHERE h.departamento=p_departamento AND h.id_ejecucion=p_ejecucion;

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
        'homonimos_pendientes',v_homonimos_pendientes,
        'pares_confirmados',v_pares_confirmados,
        'colisiones_catalogo_o_pendientes',v_colisiones,
        'propuestas_previas',v_previas,
        'apto',v_invalidas = 0 AND v_homonimos_pendientes = 0 AND v_colisiones = 0 AND v_previas = 0,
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

CREATE OR REPLACE FUNCTION public.revisar_aporte(p_id uuid,p_decision text,p_observacion text)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE a public.aportes%ROWTYPE; s public.sitios%ROWTYPE; v_site_id text; v_car jsonb; v_actual text; v_nuevo text; v_actor uuid:=auth.uid();
 v_etl etl.propuestas%ROWTYPE; v_es_etl boolean;
BEGIN
 IF v_actor IS NULL OR coalesce(public.mi_rol(),'') NOT IN ('revisor','administrador') THEN RAISE EXCEPTION 'Acceso denegado' USING ERRCODE='42501'; END IF;
 IF p_decision IS NULL OR p_decision NOT IN ('aprobado','rechazado') OR p_observacion IS NULL OR length(trim(p_observacion)) NOT BETWEEN 1 AND 2000 THEN RAISE EXCEPTION 'Decisión o justificación inválida'; END IF;
 SELECT * INTO a FROM public.aportes WHERE id=p_id FOR UPDATE;
 IF NOT FOUND OR a.estado<>'pendiente' THEN RAISE EXCEPTION 'Aporte inexistente o ya revisado'; END IF;
 IF a.autor=v_actor THEN RAISE EXCEPTION 'No se permite revisar aportes propios' USING ERRCODE='42501'; END IF;
 IF p_decision='aprobado' THEN
 IF a.fuente LIKE 'PRUEBA-H06.1%' OR a.fuente LIKE 'RLS_TEST_%' THEN RAISE EXCEPTION 'No aprobar datos de prueba'; END IF;
 IF a.campo='departamento' THEN
 SELECT * INTO s FROM public.sitios WHERE id=a.sitio_id FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Sitio inexistente'; END IF;
 IF jsonb_build_object('departamento',s.departamento,'municipio',s.municipio) IS DISTINCT FROM a.valor->'base' THEN RAISE EXCEPTION 'Conflicto territorial' USING ERRCODE='40001'; END IF;
 IF NOT public.territorio_valido(a.valor->>'departamento',a.valor->>'municipio') THEN RAISE EXCEPTION 'Territorio inválido'; END IF;
 UPDATE public.sitios SET departamento=a.valor->>'departamento',municipio=a.valor->>'municipio' WHERE id=a.sitio_id;
 ELSIF a.campo='fuente' THEN
 PERFORM 1 FROM public.sitios WHERE id=a.sitio_id FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Sitio inexistente'; END IF;
 IF EXISTS(SELECT 1 FROM public.fuentes WHERE sitio_id=a.sitio_id AND referencia=a.fuente AND pagina IS NOT DISTINCT FROM a.pagina) THEN RAISE EXCEPTION 'Fuente duplicada'; END IF;
 INSERT INTO public.fuentes(sitio_id,referencia,pagina) VALUES(a.sitio_id,a.fuente,a.pagina);
 ELSIF a.campo='caracteristica' THEN
 PERFORM 1 FROM public.sitios WHERE id=a.sitio_id FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Sitio inexistente'; END IF;
 SELECT jsonb_build_object('estado',estado,'evidencia',evidencia) INTO v_car FROM public.sitios_caracteristicas WHERE sitio_id=a.sitio_id AND tipo=a.valor->>'tipo';
 IF coalesce(v_car,'null'::jsonb) IS DISTINCT FROM a.valor->'base' THEN RAISE EXCEPTION 'Conflicto de característica' USING ERRCODE='40001'; END IF;
 INSERT INTO public.sitios_caracteristicas(sitio_id,tipo,estado,evidencia) VALUES(a.sitio_id,a.valor->>'tipo',a.valor->>'estado',a.valor->>'evidencia') ON CONFLICT(sitio_id,tipo) DO UPDATE SET estado=excluded.estado,evidencia=excluded.evidencia;
 ELSIF a.campo='nuevo_sitio' THEN
 IF a.sitio_id IS NOT NULL OR NOT public.territorio_valido(a.valor->>'departamento',a.valor->>'municipio') OR NOT public.nuevo_sitio_valido(a.valor) THEN RAISE EXCEPTION 'Nuevo sitio inválido'; END IF;
 PERFORM pg_advisory_xact_lock(726031);
 -- Solamente un aporte trazado por ETL puede utilizar una excepcion
 -- privada, explicita y por par; los aportes manuales no cambian.
 SELECT * INTO v_etl FROM etl.propuestas p WHERE p.aporte_id=a.id FOR UPDATE;
 v_es_etl:=FOUND;
 IF v_es_etl AND (
     v_etl.sitio_operativo IS NOT NULL OR v_etl.autor<>a.autor
     OR NOT EXISTS (
         SELECT 1 FROM etl.fichas f
         WHERE (f.departamento,f.id_ejecucion,f.id_ficha)=
               (v_etl.departamento,v_etl.id_ejecucion,v_etl.id_ficha)
           AND f.departamento=a.valor->>'departamento'
           AND btrim(f.nombre)=a.valor->>'nombre'
           AND a.valor->'municipio'='null'::jsonb
     )
 ) THEN RAISE EXCEPTION 'Trazabilidad ETL incompatible'; END IF;
 IF EXISTS(
     SELECT 1 FROM public.sitios vigente
     WHERE lower(trim(vigente.nombre))=lower(trim(a.valor->>'nombre'))
       AND vigente.departamento=a.valor->>'departamento'
       AND NOT (
           v_es_etl AND EXISTS (
               SELECT 1 FROM etl.propuestas otra
               JOIN etl.homonimos_confirmados h ON
                   (h.departamento,h.id_ejecucion)=(otra.departamento,otra.id_ejecucion)
                 AND h.id_ficha_a=least(otra.id_ficha,v_etl.id_ficha)
                 AND h.id_ficha_b=greatest(otra.id_ficha,v_etl.id_ficha)
               WHERE otra.sitio_operativo=vigente.id
                 AND (otra.departamento,otra.id_ejecucion)=
                     (v_etl.departamento,v_etl.id_ejecucion)
           )
       )
 ) THEN RAISE EXCEPTION 'Posible duplicado: revisar catálogo'; END IF;
 v_site_id:='GT-N-'||gen_random_uuid()::text;
 INSERT INTO public.sitios(id,nombre,departamento,municipio) VALUES(v_site_id,trim(a.valor->>'nombre'),a.valor->>'departamento',nullif(trim(a.valor->>'municipio'),''));
 INSERT INTO public.fuentes(sitio_id,referencia,pagina) VALUES(v_site_id,a.fuente,a.pagina);
 IF v_es_etl THEN
     UPDATE etl.propuestas SET sitio_operativo=v_site_id WHERE aporte_id=a.id;
 END IF;
 ELSE
 IF a.campo NOT IN ('nombre','municipio','region','temporalidad','primer_reporte','hallazgos') OR NOT (a.valor ? 'base') OR jsonb_typeof(a.valor->'valor') IS DISTINCT FROM 'string' THEN RAISE EXCEPTION 'Aporte no compatible'; END IF;
 SELECT * INTO s FROM public.sitios WHERE id=a.sitio_id FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Sitio inexistente'; END IF;
 v_actual:=to_jsonb(s)->>a.campo;
 v_nuevo:=trim(a.valor->>'valor');
 IF v_actual IS DISTINCT FROM (a.valor->>'base') THEN RAISE EXCEPTION 'Conflicto: el valor vigente cambió' USING ERRCODE='40001'; END IF;
 IF length(v_nuevo) NOT BETWEEN 1 AND 10000 OR v_nuevo IS NOT DISTINCT FROM v_actual THEN RAISE EXCEPTION 'Valor inválido'; END IF;
 IF a.campo='municipio' AND NOT public.territorio_valido(s.departamento,v_nuevo) THEN RAISE EXCEPTION 'Municipio no pertenece al departamento'; END IF;
 EXECUTE format('UPDATE public.sitios SET %I=$1 WHERE id=$2',a.campo) USING v_nuevo,a.sitio_id;
 END IF;
 END IF;
 UPDATE public.aportes SET estado=p_decision,revisor=v_actor,revisado_en=now(),observacion=trim(p_observacion) WHERE id=p_id;
 INSERT INTO public.auditoria(aporte_id,actor,accion,detalle) VALUES(p_id,v_actor,p_decision,jsonb_build_object('sitio_id',coalesce(v_site_id,a.sitio_id),'campo',a.campo,'base',a.valor->'base','propuesta',a.valor,'anterior',v_actual,'nuevo',v_nuevo,'observacion',trim(p_observacion),'publicacion_autorizada',false));
END $$;
REVOKE ALL ON FUNCTION etl.preparar_propuestas(text,text,uuid,integer,boolean)
    FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION public.revisar_aporte(uuid,text,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.revisar_aporte(uuid,text,text) TO authenticated;
COMMIT;
