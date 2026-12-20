"""Ejecutar prueba ETL-11B contra un PostgreSQL local preparado. Solo laboratorio."""
import argparse
import os
import re
import shutil
import subprocess
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
DB = "geoarqueo_integracion_pruebas"
GUARDA = """\\set ON_ERROR_STOP on
\\encoding UTF8
DO $destino$
BEGIN
 IF current_database() <> 'geoarqueo_integracion_pruebas'
    OR current_user <> 'etl_lab_admin'
    OR inet_server_addr() IS DISTINCT FROM '127.0.0.1'::inet
    OR inet_server_port() IS DISTINCT FROM 55432 THEN
    RAISE EXCEPTION 'Destino incorrecto; no se admite produccion';
 END IF;
 IF (SELECT count(*) FROM public.sitios) <> 110
    OR (SELECT count(*) FROM public.publicaciones_sitios) <> 1
    OR (SELECT count(*) FROM public.aportes) <> 0
    OR (SELECT count(*) FROM etl.ejecuciones) <> 0
    OR (SELECT count(*) FROM etl.propuestas) <> 0
    OR (SELECT count(*) FROM etl.homonimos_confirmados) <> 0
    OR (SELECT count(*) FROM etl.propuestas_territoriales) <> 0 THEN
    RAISE EXCEPTION 'El laboratorio no esta en su estado inicial';
 END IF;
END;
$destino$;
"""
FINAL = """
DO $final$
BEGIN
 IF (SELECT count(*) FROM public.sitios) <> 110
    OR (SELECT count(*) FROM public.fuentes) <> 110
    OR (SELECT count(*) FROM public.publicaciones_sitios) <> 1
    OR (SELECT count(*) FROM public.aportes) <> 0
    OR (SELECT count(*) FROM public.auditoria) <> 0
    OR (SELECT count(*) FROM etl.ejecuciones) <> 0
    OR (SELECT count(*) FROM etl.fichas) <> 0
    OR (SELECT count(*) FROM etl.caracteristicas) <> 0
    OR (SELECT count(*) FROM etl.imagenes) <> 0
    OR (SELECT count(*) FROM etl.hallazgos) <> 0
    OR (SELECT count(*) FROM etl.conciliaciones) <> 0
    OR (SELECT count(*) FROM etl.propuestas) <> 0
    OR (SELECT count(*) FROM etl.homonimos_confirmados) <> 0
    OR (SELECT count(*) FROM etl.propuestas_territoriales) <> 0 THEN
    RAISE EXCEPTION 'Rollback incompleto';
 END IF;
END;
$final$;
SELECT 'PASS: ROLLBACK COMPLETO, ETL-11B, ETL-11C, ETL-12, ETL-13 Y ETL-14 SUPERADOS' AS estado;
"""

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--simulacion", type=Path, required=True)
    args = parser.parse_args()
    origen = args.simulacion.resolve(strict=True)
    if origen.name != "simulacion_etl.sql":
        raise ValueError("Seleccione el archivo original simulacion_etl.sql")
    contenido = origen.read_text(encoding="utf-8-sig")
    cierre = re.search(r"(?m)^ROLLBACK;[ \t]*(?:\n[ \t]*)*\Z", contenido)
    if not cierre or not re.search(r"(?m)^BEGIN;[ \t]*$", contenido):
        raise ValueError("La simulacion no tiene su transaccion/ROLLBACK esperados")
    pruebas = (ROOT / "database/tests/006_etl11b_verificar_simulacion.sql").read_text(encoding="utf-8")
    pruebas += "\n" + (ROOT / "database/tests/007_etl13_verificar_territorio.sql").read_text(encoding="utf-8")
    pruebas += "\n" + (ROOT / "database/tests/008_etl14_verificar_publicacion.sql").read_text(encoding="utf-8")
    # La simulacion original permanece intacta. Se inserta la prueba justo
    # antes de su ROLLBACK; si psql falla, al desconectarse revierte la transaccion.
    sql = GUARDA + contenido[:cierre.start()] + "\n" + pruebas + "\n" + contenido[cierre.start():] + "\n" + FINAL
    psql = shutil.which("psql")
    if psql is None:
        raise FileNotFoundError("psql no localizado en PATH")
    env = os.environ.copy()
    env["PGCLIENTENCODING"] = "UTF8"
    env["PGHOSTADDR"] = "127.0.0.1"
    env.pop("PGPASSWORD", None)
    with tempfile.TemporaryDirectory(prefix="geoarqueo_etl11b_") as tmp:
        archivo = Path(tmp) / "prueba_local.sql"
        archivo.write_text(sql, encoding="utf-8", newline="\n")
        subprocess.run(
            [psql, "-X", "-h", "127.0.0.1", "-p", "55432", "-U", "etl_lab_admin",
             "-d", DB, "-W", "-v", "ON_ERROR_STOP=1", "-f", str(archivo)],
            env=env, check=True,
        )

if __name__ == "__main__":
    try:
        main()
    except (OSError, ValueError, subprocess.CalledProcessError) as error:
        raise SystemExit(f"[ERROR] {error}") from None
