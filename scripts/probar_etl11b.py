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
    parser.add_argument("--enriquecimiento", action="store_true",
                        help="Simula ETL-15B sin instalar la migracion 015")
    parser.add_argument("--revision-documental", action="store_true",
                        help="Simula ETL-15C incluyendo 015 y 016 dentro del rollback")
    parser.add_argument("--revision-por-ficha", action="store_true",
                        help="Simula ETL-15D, agrupacion por ficha y decisiones parciales")
    parser.add_argument("--publicacion-documental", action="store_true",
                        help="Simula ETL-15E: autorización y exportación documental")
    parser.add_argument("--edicion-lotes", action="store_true",
                        help="Simula ETL-16A: edición, lotes y diagnóstico de calidad")
    parser.add_argument("--sincronizacion", action="store_true",
                        help="Simula ETL-16B: exportador aislado, sin publicar")
    args = parser.parse_args()
    args.edicion_lotes = args.edicion_lotes or args.sincronizacion
    args.publicacion_documental = args.publicacion_documental or args.edicion_lotes
    args.revision_por_ficha = args.revision_por_ficha or args.publicacion_documental
    args.revision_documental = args.revision_documental or args.revision_por_ficha
    args.enriquecimiento = args.enriquecimiento or args.revision_documental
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
    guarda, final = GUARDA, FINAL
    if args.enriquecimiento:
        migracion = (ROOT / "database/migrations/015_etl_candidatos_documentales.sql").read_text(encoding="utf-8")
        # El DDL se ensaya dentro de la transaccion original, nunca con COMMIT.
        bloques = re.sub(r"(?m)^--[^\n]*\n", "", migracion).strip()
        if not bloques.startswith("BEGIN;") or not bloques.endswith("COMMIT;"):
            raise ValueError("Migracion 015 sin limites de transaccion esperados")
        cuerpo = bloques[len("BEGIN;"):-len("COMMIT;")]
        if re.search(r"(?mi)^\s*(?:BEGIN|COMMIT|ROLLBACK)\s*;", cuerpo):
            raise ValueError("Transaccion inesperada en migracion 015")
        pruebas += "\n" + cuerpo + "\n" + (
            ROOT / "database/tests/009_etl15b_verificar_documentacion.sql"
        ).read_text(encoding="utf-8")
        guarda += """
DO $previo15b$
BEGIN
 IF to_regclass('etl.candidatos_documentales') IS NOT NULL
    OR to_regclass('etl.candidatos_caracteristicas_documentales') IS NOT NULL THEN
    RAISE EXCEPTION 'La prueba espera que 015 no este instalada';
 END IF;
END;
$previo15b$;
"""
        final += """
DO $final15b$
BEGIN
 IF to_regclass('etl.candidatos_documentales') IS NOT NULL
    OR to_regclass('etl.candidatos_caracteristicas_documentales') IS NOT NULL THEN
    RAISE EXCEPTION 'Rollback DDL incompleto';
 END IF;
END;
$final15b$;
SELECT 'PASS: ETL-15B, CANDIDATOS PRIVADOS Y ROLLBACK COMPLETO' AS estado;
"""
    if args.revision_documental:
        migracion = (ROOT / "database/migrations/016_etl_revision_documental.sql").read_text(encoding="utf-8")
        bloques = re.sub(r"(?m)^--[^\n]*\n", "", migracion).strip()
        if not bloques.startswith("BEGIN;") or not bloques.endswith("COMMIT;"):
            raise ValueError("Migracion 016 sin limites de transaccion esperados")
        cuerpo = bloques[len("BEGIN;"):-len("COMMIT;")]
        if re.search(r"(?mi)^\s*(?:BEGIN|COMMIT|ROLLBACK)\s*;", cuerpo):
            raise ValueError("Transaccion inesperada en migracion 016")
        pruebas += "\n" + cuerpo + "\n" + (
            ROOT / "database/tests/010_etl15c_verificar_revision.sql"
        ).read_text(encoding="utf-8")
        final += """
DO $final15c$
BEGIN
 IF to_regclass('etl.propuestas_documentales') IS NOT NULL
    OR to_regclass('etl.enriquecimiento_revisable') IS NOT NULL
    OR EXISTS (SELECT 1 FROM information_schema.columns
       WHERE table_schema='public' AND table_name='sitios' AND column_name='antecedentes') THEN
    RAISE EXCEPTION 'Rollback documental incompleto';
 END IF;
END;
$final15c$;
SELECT 'PASS: ETL-15C, REVISION DOCUMENTAL Y ROLLBACK COMPLETO' AS estado;
"""
    if args.revision_por_ficha:
        migracion = (ROOT / "database/migrations/017_etl_revision_por_ficha.sql").read_text(encoding="utf-8")
        bloques = re.sub(r"(?m)^--[^\n]*\n", "", migracion).strip()
        if not bloques.startswith("BEGIN;") or not bloques.endswith("COMMIT;"):
            raise ValueError("Migracion 017 sin limites de transaccion esperados")
        cuerpo = bloques[len("BEGIN;"):-len("COMMIT;")]
        if re.search(r"(?mi)^\s*(?:BEGIN|COMMIT|ROLLBACK)\s*;", cuerpo):
            raise ValueError("Transaccion inesperada en migracion 017")
        pruebas += "\n" + cuerpo + "\n" + (
            ROOT / "database/tests/011_etl15d_verificar_agrupacion.sql"
        ).read_text(encoding="utf-8")
        final += """
DO $final15d$
BEGIN
 IF to_regprocedure('public.listar_etl_documentacion_ficha(text,text,text,integer)') IS NOT NULL THEN
    RAISE EXCEPTION 'Rollback de agrupacion incompleto';
 END IF;
END;
$final15d$;
SELECT 'PASS: ETL-15D, REVISION POR FICHA Y ROLLBACK COMPLETO' AS estado;
"""
    if args.publicacion_documental:
        migracion = (ROOT / "database/migrations/018_etl_publicacion_documental.sql").read_text(encoding="utf-8")
        bloques = re.sub(r"(?m)^--[^\n]*\n", "", migracion).strip()
        if not bloques.startswith("BEGIN;") or not bloques.endswith("COMMIT;"):
            raise ValueError("Migracion 018 sin limites de transaccion esperados")
        cuerpo = bloques[len("BEGIN;"):-len("COMMIT;")]
        if re.search(r"(?mi)^\s*(?:BEGIN|COMMIT|ROLLBACK)\s*;", cuerpo):
            raise ValueError("Transaccion inesperada en migracion 018")
        pruebas += "\n" + cuerpo + "\n" + (
            ROOT / "database/tests/012_etl15e_verificar_publicacion_documental.sql"
        ).read_text(encoding="utf-8")
        final += """
DO $final15e$
BEGIN
 IF to_regclass('public.publicaciones_documentales') IS NOT NULL
    OR to_regclass('etl.documentacion_publicable') IS NOT NULL
    OR to_regclass('etl.caracteristicas_publicables') IS NOT NULL THEN
    RAISE EXCEPTION 'Rollback de publicacion documental incompleto';
 END IF;
END;
$final15e$;
SELECT 'PASS: ETL-15E, PUBLICACION DOCUMENTAL Y ROLLBACK COMPLETO' AS estado;
"""
    if args.edicion_lotes:
        migracion = (ROOT / "database/migrations/019_etl_edicion_lotes_calidad.sql").read_text(encoding="utf-8")
        bloques = re.sub(r"(?m)^--[^\n]*\n", "", migracion).strip()
        if not bloques.startswith("BEGIN;") or not bloques.endswith("COMMIT;"):
            raise ValueError("Migracion 019 sin limites de transaccion esperados")
        cuerpo = bloques[len("BEGIN;"):-len("COMMIT;")]
        if re.search(r"(?mi)^\s*(?:BEGIN|COMMIT|ROLLBACK)\s*;", cuerpo):
            raise ValueError("Transaccion inesperada en migracion 019")
        pruebas += "\n" + cuerpo + "\n" + (
            ROOT / "database/tests/013_etl16a_verificar_edicion_lotes.sql"
        ).read_text(encoding="utf-8")
        final += """
DO $final16a$
BEGIN
 IF to_regclass('etl.alertas_calidad_departamental') IS NOT NULL
    OR to_regprocedure('public.autorizar_lote_documental_publico(jsonb,boolean)') IS NOT NULL
    OR to_regprocedure('public.informe_calidad_departamental(text,integer)') IS NOT NULL THEN
    RAISE EXCEPTION 'Rollback ETL-16A incompleto';
 END IF;
END;
$final16a$;
SELECT 'PASS: ETL-16A, EDICION, LOTES, CALIDAD Y ROLLBACK COMPLETO' AS estado;
"""
    if args.sincronizacion:
        migracion = (ROOT / "database/migrations/020_etl_exportador_geoportal.sql").read_text(encoding="utf-8")
        bloques = re.sub(r"(?m)^--[^\n]*\n", "", migracion).strip()
        if not bloques.startswith("BEGIN;") or not bloques.endswith("COMMIT;"):
            raise ValueError("Migracion 020 sin limites de transaccion esperados")
        cuerpo = bloques[len("BEGIN;"):-len("COMMIT;")]
        if re.search(r"(?mi)^\s*(?:BEGIN|COMMIT|ROLLBACK)\s*;", cuerpo):
            raise ValueError("Transaccion inesperada en migracion 020")
        pruebas += "\n" + cuerpo + "\n" + (
            ROOT / "database/tests/014_etl16b_verificar_exportacion.sql"
        ).read_text(encoding="utf-8")
        final += """
DO $final16b$
BEGIN
 IF to_regclass('etl.exportadores_geoportal') IS NOT NULL
    OR to_regprocedure('public.exportar_geoportal_sincronizado()') IS NOT NULL
    OR EXISTS (SELECT 1 FROM auth.users WHERE id='00000000-0000-4000-8000-000000000099') THEN
    RAISE EXCEPTION 'Rollback ETL-16B incompleto';
 END IF;
END;
$final16b$;
SELECT 'PASS: ETL-16B, EXPORTADOR AISLADO Y ROLLBACK COMPLETO' AS estado;
"""
    # La simulacion original permanece intacta. Se inserta la prueba justo
    # antes de su ROLLBACK; si psql falla, al desconectarse revierte la transaccion.
    sql = guarda + contenido[:cierre.start()] + "\n" + pruebas + "\n" + contenido[cierre.start():] + "\n" + final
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
