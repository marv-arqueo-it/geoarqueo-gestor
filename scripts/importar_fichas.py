"""Genera SQL revisable; no conecta ni escribe directamente en PostgreSQL."""
import argparse
import hashlib
import json
from pathlib import Path

FIELDS = ("id", "nombre", "departamento", "municipio", "region", "temporalidad", "primer_reporte")

def literal(value):
    if value is None:
        return "NULL"
    return "'" + value.replace("'", "''") + "'"

def prepare(raw, department):
    records = json.loads(raw)
    if not isinstance(records, list) or not records:
        raise ValueError("Se requiere una lista JSON no vacía")
    seen, rows, sources = set(), [], []
    for i, item in enumerate(records, 1):
        if not isinstance(item, dict):
            raise ValueError(f"Registro {i}: objeto requerido")
        values = []
        for field in FIELDS:
            v = item.get(field)
            if v is not None and (not isinstance(v, str) or "\x00" in v):
                raise ValueError(f"Registro {i}: campo inválido {field}")
            if field in FIELDS[:3] and (not v or not v.strip()):
                raise ValueError(f"Registro {i}: falta {field}")
            values.append(v)
        ident = values[0]
        if ident in seen or values[2] != department:
            raise ValueError(f"ID duplicado o departamento incorrecto: {ident}")
        seen.add(ident)
        source = item.get("fuente")
        if not isinstance(source, dict):
            raise ValueError(f"{ident}: fuente requerida")
        doc = source.get("documento")
        start, end = source.get("pagina_inicio"), source.get("pagina_fin")
        if not isinstance(doc, str) or not doc.strip() or "\x00" in doc or type(start) is not int or type(end) is not int or not 1 <= start <= end:
            raise ValueError(f"{ident}: referencia inválida")
        rows.append(values)
        sources.append((ident, doc, str(start) if start == end else f"{start}-{end}"))
    sql = ["BEGIN;", "SET LOCAL standard_conforming_strings = on;",
           "LOCK TABLE public.sitios, public.fuentes IN SHARE ROW EXCLUSIVE MODE;",
           "CREATE TEMP TABLE carga_sitios (LIKE public.sitios INCLUDING DEFAULTS) ON COMMIT DROP;",
           "CREATE TEMP TABLE carga_fuentes (sitio_id text, referencia text, pagina text) ON COMMIT DROP;"]
    for row in rows:
        sql.append("INSERT INTO carga_sitios (" + ",".join(FIELDS) + ") VALUES (" + ",".join(map(literal,row)) + ");")
    for row in sources:
        sql.append("INSERT INTO carga_fuentes VALUES (" + ",".join(map(literal,row)) + ");")
    sql += [
        "DO $$ BEGIN IF EXISTS (SELECT 1 FROM carga_sitios c JOIN public.sitios s USING(id) WHERE ROW(c.nombre,c.departamento,c.municipio,c.region,c.temporalidad,c.primer_reporte) IS DISTINCT FROM ROW(s.nombre,s.departamento,s.municipio,s.region,s.temporalidad,s.primer_reporte)) THEN RAISE EXCEPTION 'Conflicto con ficha existente; revisar antes de importar'; END IF; END $$;",
        "INSERT INTO public.sitios (" + ",".join(FIELDS) + ") SELECT " + ",".join(FIELDS) + " FROM carga_sitios ON CONFLICT(id) DO NOTHING;",
        "INSERT INTO public.fuentes(sitio_id,referencia,pagina) SELECT c.sitio_id,c.referencia,c.pagina FROM carga_fuentes c WHERE NOT EXISTS (SELECT 1 FROM public.fuentes f WHERE f.sitio_id=c.sitio_id AND f.referencia=c.referencia AND f.pagina IS NOT DISTINCT FROM c.pagina);",
        "SELECT count(*) AS fichas_presentes FROM carga_sitios c JOIN public.sitios s USING(id);",
        "COMMIT;"]
    report = {"departamento":department,"registros":len(rows),"ids_unicos":len(seen),"municipio_faltante":sum(not r[3] for r in rows),"referencias":len(sources),"sha256_origen":hashlib.sha256(raw).hexdigest(),"campos_importados":list(FIELDS),"campos_diferidos":sorted(set().union(*(r.keys() for r in records))-set(FIELDS)-{"fuente"}),"estado":"validado localmente; SQL no ejecutado"}
    return "\n".join(sql)+"\n", report

def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("json",type=Path)
    parser.add_argument("--departamento",required=True)
    parser.add_argument("--salida",type=Path,required=True)
    args=parser.parse_args()
    sql, report=prepare(args.json.read_bytes(),args.departamento)
    args.salida.mkdir(parents=True,exist_ok=True)
    (args.salida/"importacion.sql").write_text(sql,encoding="utf-8")
    (args.salida/"informe.json").write_text(json.dumps(report,ensure_ascii=False,indent=2),encoding="utf-8")
    print(json.dumps(report,ensure_ascii=False,indent=2))

if __name__=="__main__":
    main()
