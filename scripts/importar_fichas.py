"""Genera SQL revisable; no conecta ni escribe directamente en PostgreSQL."""
import argparse
import hashlib
import json
from pathlib import Path

FIELDS = ("id", "nombre", "departamento", "municipio", "region", "temporalidad", "primer_reporte")

def literal(value):
    if value is None:
        return "NULL"
    return "E'" + value.replace("\\", "\\\\").replace("'", "''") + "'"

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
    # Un único bloque atómico, sin tablas temporales.
    def values(data):
        return ",\n".join("(" + ",".join(map(literal, row)) + ")" for row in data)
    body = """DECLARE
 r record;
BEGIN
 LOCK TABLE public.sitios, public.fuentes IN SHARE ROW EXCLUSIVE MODE;
 FOR r IN SELECT * FROM (VALUES
""" + values(rows) + """
 ) AS v(id,nombre,departamento,municipio,region,temporalidad,primer_reporte) LOOP
 IF EXISTS (SELECT 1 FROM public.sitios s WHERE s.id=r.id AND ROW(s.nombre,s.departamento,s.municipio,s.region,s.temporalidad,s.primer_reporte) IS DISTINCT FROM ROW(r.nombre,r.departamento,r.municipio,r.region,r.temporalidad,r.primer_reporte)) THEN
 RAISE EXCEPTION 'Conflicto con ficha existente: %', r.id;
 END IF;
 INSERT INTO public.sitios(id,nombre,departamento,municipio,region,temporalidad,primer_reporte)
 VALUES(r.id,r.nombre,r.departamento,r.municipio,r.region,r.temporalidad,r.primer_reporte) ON CONFLICT(id) DO NOTHING;
 END LOOP;
 FOR r IN SELECT * FROM (VALUES
""" + values(sources) + """
 ) AS v(sitio_id,referencia,pagina) LOOP
 INSERT INTO public.fuentes(sitio_id,referencia,pagina)
 SELECT r.sitio_id,r.referencia,r.pagina WHERE NOT EXISTS
 (SELECT 1 FROM public.fuentes f WHERE f.sitio_id=r.sitio_id AND f.referencia=r.referencia AND f.pagina IS NOT DISTINCT FROM r.pagina);
 END LOOP;
END;
"""
    tag = "$geoarqueo_v4$"
    while tag in body:
        tag = tag[:-1] + "_x$"
    sql = ["DO " + tag, body, tag + ";"]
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
