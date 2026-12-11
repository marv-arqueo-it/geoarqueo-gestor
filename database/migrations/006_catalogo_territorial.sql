BEGIN;
-- Catálogo referencial: minfin-bi/Mapas-TopoJSON-Guatemala, munis.json. Sin geometrías.
CREATE TABLE public.cat_departamentos(codigo integer PRIMARY KEY,nombre text UNIQUE NOT NULL);
CREATE TABLE public.cat_municipios(codigo integer PRIMARY KEY,departamento integer NOT NULL REFERENCES public.cat_departamentos(codigo),nombre text NOT NULL,UNIQUE(departamento,nombre));
INSERT INTO public.cat_departamentos VALUES (100,'Guatemala'),
(200,'El Progreso'),
(300,'Sacatepéquez'),
(400,'Chimaltenango'),
(500,'Escuintla'),
(600,'Santa Rosa'),
(700,'Sololá'),
(800,'Totonicapán'),
(900,'Quetzaltenango'),
(1000,'Suchitepéquez'),
(1100,'Retalhuleu'),
(1200,'San Marcos'),
(1300,'Huehuetenango'),
(1400,'Quiché'),
(1500,'Baja Verapaz'),
(1600,'Alta Verapaz'),
(1700,'Petén'),
(1800,'Izabal'),
(1900,'Zacapa'),
(2000,'Chiquimula'),
(2100,'Jalapa'),
(2200,'Jutiapa');
INSERT INTO public.cat_municipios VALUES (101,100,'Guatemala'),
(102,100,'Santa Catarina Pinula'),
(103,100,'San José Pinula'),
(104,100,'San José Del Golfo'),
(105,100,'Palencia'),
(106,100,'Chinautla'),
(107,100,'San Pedro Ayampuc'),
(108,100,'Mixco'),
(109,100,'San Pedro Sacatepéquez'),
(110,100,'San Juan Sacatepéquez'),
(111,100,'San Raymundo'),
(112,100,'Chuarrancho'),
(113,100,'Fraijanes'),
(114,100,'Amatitlán'),
(115,100,'Villa Nueva'),
(116,100,'Villa Canales'),
(117,100,'San Miguel Petapa'),
(201,200,'Guastatoya'),
(202,200,'Morazán'),
(203,200,'San Agustín Acasaguastlán'),
(204,200,'San Cristóbal Acasaguastlán'),
(205,200,'El Jícaro'),
(206,200,'Sansare'),
(207,200,'Sanarate'),
(208,200,'San Antonio La Paz'),
(301,300,'Antigua Guatemala'),
(302,300,'Jocotenango'),
(303,300,'Pastores'),
(304,300,'Sumpango'),
(305,300,'Santo Domingo Xenacoj'),
(306,300,'Santiago Sacatepéquez'),
(307,300,'San Bartolomé Milpas Altas'),
(308,300,'San Lucas Sacatepéquez'),
(309,300,'Santa Lucía Milpas Altas'),
(310,300,'Magdalena Milpas Altas'),
(311,300,'Santa María De Jesús'),
(312,300,'Ciudad Vieja'),
(313,300,'San Miguel Dueñas'),
(314,300,'Alotenango'),
(315,300,'San Antonio Aguas Calientes'),
(316,300,'Santa Catarina Barahona'),
(401,400,'Chimaltenango'),
(402,400,'San José Poaquil'),
(403,400,'San Martín Jilotepeque'),
(404,400,'Comalapa'),
(405,400,'Santa Apolonia'),
(406,400,'Tecpán Guatemala'),
(407,400,'Patzún'),
(408,400,'Pochuta'),
(409,400,'Patzicía'),
(410,400,'Santa Cruz Balanyá'),
(411,400,'Acatenango'),
(412,400,'Yepocapa'),
(413,400,'San Andrés Itzapa'),
(414,400,'Parramos'),
(415,400,'Zaragoza'),
(416,400,'El Tejar'),
(501,500,'Escuintla'),
(502,500,'Santa Lucía Cotzumalguapa'),
(503,500,'La Democracia'),
(504,500,'Siquinalá'),
(505,500,'Masagua'),
(506,500,'Tiquisate'),
(507,500,'La Gomera'),
(508,500,'Guanagazapa'),
(509,500,'San José'),
(510,500,'Iztapa'),
(511,500,'Palín'),
(512,500,'San Vicente Pacaya'),
(513,500,'Nueva Concepción'),
(514,500,'Sipacate'),
(601,600,'Cuilapa'),
(602,600,'Barberena'),
(603,600,'Santa Rosa De Lima'),
(604,600,'Casillas'),
(605,600,'San Rafael Las Flores'),
(606,600,'Oratorio'),
(607,600,'San Juan Tecuaco'),
(608,600,'Chiquimulilla'),
(609,600,'Taxisco'),
(610,600,'Santa María Ixhuatán'),
(611,600,'Guazacapán'),
(612,600,'Santa Cruz Naranjo'),
(613,600,'Pueblo Nuevo Viñas'),
(614,600,'Nueva Santa Rosa'),
(701,700,'Sololá'),
(702,700,'San José Chacayá'),
(703,700,'Santa María Visitación'),
(704,700,'Santa Lucía Utatlán'),
(705,700,'Nahualá'),
(706,700,'Santa Catarina Ixtahuacán'),
(707,700,'Santa Clara La Laguna'),
(708,700,'Concepción'),
(709,700,'San Andrés Semetabaj'),
(710,700,'Panajachel'),
(711,700,'Santa Catarina Palopó'),
(712,700,'San Antonio Palopó'),
(713,700,'San Lucas Tolimán'),
(714,700,'Santa Cruz La Laguna'),
(715,700,'San Pablo La Laguna'),
(716,700,'San Marcos La Laguna'),
(717,700,'San Juan La Laguna'),
(718,700,'San Pedro La Laguna'),
(719,700,'Santiago Atitlán'),
(801,800,'Totonicapán'),
(802,800,'San Cristóbal Totonicapán'),
(803,800,'San Francisco El Alto'),
(804,800,'San Andrés Xecul'),
(805,800,'Momostenango'),
(806,800,'Santa María Chiquimula'),
(807,800,'Santa Lucía La Reforma'),
(808,800,'San Bartolo Aguas Calientes'),
(901,900,'Quetzaltenango'),
(902,900,'Salcajá'),
(903,900,'Olintepeque'),
(904,900,'San Carlos Sija'),
(905,900,'Sibilia'),
(906,900,'Cabricán'),
(907,900,'Cajolá'),
(908,900,'San Miguel Sigüilá'),
(909,900,'San Juan Ostuncalco'),
(910,900,'San Mateo'),
(911,900,'Concepción Chiquirichapa'),
(912,900,'San Martín Sacatepéquez'),
(913,900,'Almolonga'),
(914,900,'Cantel'),
(915,900,'Huitán'),
(916,900,'Zunil'),
(917,900,'Colomba'),
(918,900,'San Francisco La Unión'),
(919,900,'El Palmar'),
(920,900,'Coatepeque'),
(921,900,'Génova'),
(922,900,'Flores Costa Cuca'),
(923,900,'La Esperanza'),
(924,900,'Palestina De los Altos'),
(1001,1000,'Mazatenango'),
(1002,1000,'Cuyotenango'),
(1003,1000,'San Francisco Zapotitlán'),
(1004,1000,'San Bernardino'),
(1005,1000,'San José El Ídolo'),
(1006,1000,'Santo Domingo Suchitepéquez'),
(1007,1000,'San Lorenzo'),
(1008,1000,'Samayac'),
(1009,1000,'San Pablo Jocopilas'),
(1010,1000,'San Antonio Suchitepéquez'),
(1011,1000,'San Miguel Panán'),
(1012,1000,'San Gabriel'),
(1013,1000,'Chicacao'),
(1014,1000,'Patulul'),
(1015,1000,'Santa Bárbara'),
(1016,1000,'San Juan Bautista'),
(1017,1000,'Santo Tomás La Unión'),
(1018,1000,'Zunilito'),
(1019,1000,'Pueblo Nuevo'),
(1020,1000,'Río Bravo'),
(1021,1000,'San José La Máquina'),
(1101,1100,'Retalhuleu'),
(1102,1100,'San Sebastián'),
(1103,1100,'Santa Cruz Muluá'),
(1104,1100,'San Martín Zapotitlán'),
(1105,1100,'San Felipe'),
(1106,1100,'San Andrés Villa Seca'),
(1107,1100,'Champerico'),
(1108,1100,'Nuevo San Carlos'),
(1109,1100,'El Asintal'),
(1201,1200,'San Marcos'),
(1202,1200,'San Pedro Sacatepéquez'),
(1203,1200,'San Antonio Sacatepéquez'),
(1204,1200,'Comitancillo'),
(1205,1200,'San Miguel Ixtahuacán'),
(1206,1200,'Concepción Tutuapa'),
(1207,1200,'Tacaná'),
(1208,1200,'Sibinal'),
(1209,1200,'Tajumulco'),
(1210,1200,'Tejutla'),
(1211,1200,'San Rafael Pie De La Cuesta'),
(1212,1200,'Nuevo Progreso'),
(1213,1200,'El Tumbador'),
(1214,1200,'El Rodeo'),
(1215,1200,'Malacatán'),
(1216,1200,'Catarina'),
(1217,1200,'Ayutla'),
(1218,1200,'Ocós'),
(1219,1200,'San Pablo'),
(1220,1200,'El Quetzal'),
(1221,1200,'La Reforma'),
(1222,1200,'Pajapita'),
(1223,1200,'Ixchiguán'),
(1224,1200,'San José Ojetenam'),
(1225,1200,'San Cristóbal Cucho'),
(1226,1200,'Sipacapa'),
(1227,1200,'Esquipulas Palo Gordo'),
(1228,1200,'Río Blanco'),
(1229,1200,'San Lorenzo'),
(1230,1200,'La Blanca'),
(1301,1300,'Huehuetenango'),
(1302,1300,'Chiantla'),
(1303,1300,'Malacatancito'),
(1304,1300,'Cuilco'),
(1305,1300,'Nentón'),
(1306,1300,'San Pedro Necta'),
(1307,1300,'Jacaltenango'),
(1308,1300,'Soloma'),
(1309,1300,'San Ildefonso Ixtahuacán'),
(1310,1300,'Santa Bárbara'),
(1311,1300,'La Libertad'),
(1312,1300,'La Democracia'),
(1313,1300,'San Miguel Acatán'),
(1314,1300,'San Rafael La Independencia'),
(1315,1300,'Todos Santos Cuchumatán'),
(1316,1300,'San Juan Atitán'),
(1317,1300,'Santa Eulalia'),
(1318,1300,'San Mateo Ixtatán'),
(1319,1300,'Colotenango'),
(1320,1300,'San Sebastián Huehuetenango'),
(1321,1300,'Tectitán'),
(1322,1300,'Concepción Huista'),
(1323,1300,'San Juan Ixcoy'),
(1324,1300,'San Antonio Huista'),
(1325,1300,'San Sebastián Coatán'),
(1326,1300,'Barillas'),
(1327,1300,'Aguacatán'),
(1328,1300,'San Rafael Pétzal'),
(1329,1300,'San Gaspar Ixchil'),
(1330,1300,'Santiago Chimaltenango'),
(1331,1300,'Santa Ana Huista'),
(1332,1300,'Unión Cantinil'),
(1333,1300,'Petatán'),
(1401,1400,'Santa Cruz Del Quiché'),
(1402,1400,'Chiché'),
(1403,1400,'Chinique'),
(1404,1400,'Zacualpa'),
(1405,1400,'Chajul'),
(1406,1400,'Chichicastenango'),
(1407,1400,'Patzité'),
(1408,1400,'San Antonio Ilotenango'),
(1409,1400,'San Pedro Jocopilas'),
(1410,1400,'Cunén'),
(1411,1400,'San Juan Cotzal'),
(1412,1400,'Joyabaj'),
(1413,1400,'Nebaj'),
(1414,1400,'San Andrés Sajcabajá'),
(1415,1400,'Uspantán'),
(1416,1400,'Sacapulas'),
(1417,1400,'San Bartolomé Jocotenango'),
(1418,1400,'Canillá'),
(1419,1400,'Chicamán'),
(1420,1400,'Ixcán'),
(1421,1400,'Pachalum'),
(1501,1500,'Salamá'),
(1502,1500,'San Miguel Chicaj'),
(1503,1500,'Rabinal'),
(1504,1500,'Cubulco'),
(1505,1500,'Granados'),
(1506,1500,'El Chol'),
(1507,1500,'San Jerónimo'),
(1508,1500,'Purulhá'),
(1601,1600,'Cobán'),
(1602,1600,'Santa Cruz Verapaz'),
(1603,1600,'San Cristóbal Verapaz'),
(1604,1600,'Tactic'),
(1605,1600,'Tamahú'),
(1606,1600,'Tucurú'),
(1607,1600,'Panzós'),
(1608,1600,'Senahú'),
(1609,1600,'San Pedro Carchá'),
(1610,1600,'San Juan Chamelco'),
(1611,1600,'Lanquín'),
(1612,1600,'Cahabón'),
(1613,1600,'Chisec'),
(1614,1600,'Chahal'),
(1615,1600,'Fray Bartolomé De Las Casas'),
(1616,1600,'Santa Catalina La Tinta'),
(1617,1600,'Raxruhá'),
(1701,1700,'Flores'),
(1702,1700,'San José'),
(1703,1700,'San Benito'),
(1704,1700,'San Andrés'),
(1705,1700,'La Libertad'),
(1706,1700,'San Francisco'),
(1707,1700,'Santa Ana'),
(1708,1700,'Dolores'),
(1709,1700,'San Luis'),
(1710,1700,'Sayaxché'),
(1711,1700,'Melchor De Mencos'),
(1712,1700,'Poptún'),
(1713,1700,'Las Cruces'),
(1714,1700,'El Chal'),
(1801,1800,'Puerto Barrios'),
(1802,1800,'Livingston'),
(1803,1800,'El Estor'),
(1804,1800,'Morales'),
(1805,1800,'Los Amates'),
(1901,1900,'Zacapa'),
(1902,1900,'Estanzuela'),
(1903,1900,'Río Hondo'),
(1904,1900,'Gualán'),
(1905,1900,'Teculután'),
(1906,1900,'Usumatlán'),
(1907,1900,'Cabañas'),
(1908,1900,'San Diego'),
(1909,1900,'La Unión'),
(1910,1900,'Huité'),
(1911,1900,'San Jorge'),
(2001,2000,'Chiquimula'),
(2002,2000,'San José La Arada'),
(2003,2000,'San Juan Ermita'),
(2004,2000,'Jocotán'),
(2005,2000,'Camotán'),
(2006,2000,'Olopa'),
(2007,2000,'Esquipulas'),
(2008,2000,'Concepción Las Minas'),
(2009,2000,'Quezaltepeque'),
(2010,2000,'San Jacinto'),
(2011,2000,'Ipala'),
(2101,2100,'Jalapa'),
(2102,2100,'San Pedro Pinula'),
(2103,2100,'San Luis Jilotepeque'),
(2104,2100,'San Manuel Chaparrón'),
(2105,2100,'San Carlos Alzatate'),
(2106,2100,'Monjas'),
(2107,2100,'Mataquescuintla'),
(2201,2200,'Jutiapa'),
(2202,2200,'El Progreso'),
(2203,2200,'Santa Catarina Mita'),
(2204,2200,'Agua Blanca'),
(2205,2200,'Asunción Mita'),
(2206,2200,'Yupiltepeque'),
(2207,2200,'Atescatempa'),
(2208,2200,'Jerez'),
(2209,2200,'El Adelanto'),
(2210,2200,'Zapotitlán'),
(2211,2200,'Comapa'),
(2212,2200,'Jalpatagua'),
(2213,2200,'Conguaco'),
(2214,2200,'Moyuta'),
(2215,2200,'Pasaco'),
(2216,2200,'San José Acatempa'),
(2217,2200,'Quesada');
ALTER TABLE public.cat_departamentos ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.cat_municipios ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.cat_departamentos,public.cat_municipios FROM PUBLIC,anon,authenticated;
GRANT SELECT ON public.cat_departamentos,public.cat_municipios TO authenticated;
CREATE POLICY departamentos_lectura ON public.cat_departamentos FOR SELECT TO authenticated USING(public.mi_rol() IS NOT NULL);
CREATE POLICY municipios_lectura ON public.cat_municipios FOR SELECT TO authenticated USING(public.mi_rol() IS NOT NULL);
CREATE FUNCTION public.territorio_valido(d text,m text) RETURNS boolean LANGUAGE sql STABLE SET search_path='' AS $$
 SELECT EXISTS(SELECT 1 FROM public.cat_departamentos cd WHERE cd.nombre=d AND (m IS NULL OR EXISTS(SELECT 1 FROM public.cat_municipios cm WHERE cm.departamento=cd.codigo AND lower(cm.nombre)=lower(m))))
$$;
REVOKE ALL ON FUNCTION public.territorio_valido(text,text) FROM PUBLIC,anon,authenticated;
ALTER TABLE public.aportes DROP CONSTRAINT aportes_campo_check;
ALTER TABLE public.aportes ADD CONSTRAINT aportes_campo_check CHECK(campo IN ('nuevo_sitio','nombre','departamento','municipio','region','temporalidad','primer_reporte','hallazgos','caracteristica','fuente'));
CREATE FUNCTION public.proponer_territorio(p_sitio text,p_departamento text,p_municipio text,p_fuente text,p_pagina text DEFAULT NULL) RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE b jsonb; i uuid; m text:=nullif(trim(p_municipio),'');
BEGIN
 IF auth.uid() IS NULL OR public.mi_rol() IS NULL THEN RAISE EXCEPTION 'Acceso denegado' USING ERRCODE='42501'; END IF;
 IF NOT public.territorio_valido(p_departamento,m) OR p_fuente IS NULL OR length(trim(p_fuente)) NOT BETWEEN 1 AND 2000 OR length(coalesce(p_pagina,''))>100 THEN RAISE EXCEPTION 'Datos territoriales inválidos'; END IF;
 SELECT jsonb_build_object('departamento',departamento,'municipio',municipio) INTO b FROM public.sitios WHERE id=p_sitio;
 IF NOT FOUND THEN RAISE EXCEPTION 'Sitio inexistente'; END IF;
 IF b=jsonb_build_object('departamento',p_departamento,'municipio',m) THEN RAISE EXCEPTION 'Sin cambios'; END IF;
 INSERT INTO public.aportes(sitio_id,autor,campo,valor,fuente,pagina) VALUES(p_sitio,auth.uid(),'departamento',jsonb_build_object('departamento',p_departamento,'municipio',m,'base',b),trim(p_fuente),nullif(trim(p_pagina),'')) RETURNING id INTO i;
 RETURN i;
END $$;
REVOKE ALL ON FUNCTION public.proponer_territorio(text,text,text,text,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.proponer_territorio(text,text,text,text,text) TO authenticated;
CREATE OR REPLACE FUNCTION public.crear_aporte(p_sitio text,p_campo text,p_valor text,p_fuente text,p_pagina text DEFAULT NULL)
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE v_id uuid; v_base text;
BEGIN
 IF auth.uid() IS NULL OR public.mi_rol() IS NULL THEN RAISE EXCEPTION 'Acceso denegado' USING ERRCODE='42501'; END IF;
 IF p_campo IS NULL OR p_campo NOT IN ('nombre','municipio','region','temporalidad','primer_reporte','hallazgos') THEN RAISE EXCEPTION 'Campo no admitido'; END IF;
 IF p_valor IS NULL OR length(trim(p_valor)) NOT BETWEEN 1 AND 10000 OR p_fuente IS NULL OR length(trim(p_fuente)) NOT BETWEEN 1 AND 2000 OR length(coalesce(p_pagina,''))>100 THEN RAISE EXCEPTION 'Longitud o contenido inválido'; END IF;
 SELECT CASE p_campo WHEN 'nombre' THEN nombre WHEN 'municipio' THEN municipio WHEN 'region' THEN region WHEN 'temporalidad' THEN temporalidad WHEN 'primer_reporte' THEN primer_reporte WHEN 'hallazgos' THEN hallazgos END INTO v_base FROM public.sitios WHERE id=p_sitio;
 IF NOT FOUND THEN RAISE EXCEPTION 'Sitio inexistente'; END IF;
 IF p_campo='municipio' AND NOT EXISTS(SELECT 1 FROM public.sitios WHERE id=p_sitio AND public.territorio_valido(departamento,trim(p_valor))) THEN RAISE EXCEPTION 'Municipio inválido'; END IF;
 IF trim(p_valor) IS NOT DISTINCT FROM v_base THEN RAISE EXCEPTION 'La propuesta coincide con el valor vigente'; END IF;
 INSERT INTO public.aportes(sitio_id,autor,campo,valor,fuente,pagina) VALUES(p_sitio,auth.uid(),p_campo,jsonb_build_object('valor',trim(p_valor),'base',v_base),trim(p_fuente),nullif(trim(p_pagina),'')) RETURNING id INTO v_id;
 RETURN v_id;
END $$;
CREATE OR REPLACE FUNCTION public.proponer_sitio(p_nombre text,p_departamento text,p_municipio text,p_fuente text,p_pagina text DEFAULT NULL) RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE v jsonb; i uuid;
BEGIN
 IF auth.uid() IS NULL OR public.mi_rol() IS NULL THEN RAISE EXCEPTION 'Acceso denegado' USING ERRCODE='42501'; END IF;
 v:=jsonb_build_object('nombre',trim(p_nombre),'departamento',p_departamento,'municipio',nullif(trim(p_municipio),''));
 IF NOT public.territorio_valido(p_departamento,nullif(trim(p_municipio),'')) OR NOT public.nuevo_sitio_valido(v) OR p_fuente IS NULL OR length(trim(p_fuente)) NOT BETWEEN 1 AND 2000 OR length(coalesce(p_pagina,''))>100 THEN RAISE EXCEPTION 'Datos inválidos'; END IF;
 IF EXISTS(SELECT 1 FROM public.sitios WHERE lower(trim(nombre))=lower(trim(p_nombre)) AND departamento=p_departamento) THEN RAISE EXCEPTION 'Posible duplicado: revisar catálogo'; END IF;
 INSERT INTO public.aportes(autor,campo,valor,fuente,pagina) VALUES(auth.uid(),'nuevo_sitio',v,trim(p_fuente),nullif(trim(p_pagina),'')) RETURNING id INTO i;
 RETURN i;
END $$;
CREATE OR REPLACE FUNCTION public.revisar_aporte(p_id uuid,p_decision text,p_observacion text)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE a public.aportes%ROWTYPE; s public.sitios%ROWTYPE; v_site_id text; v_car jsonb; v_actual text; v_nuevo text; v_actor uuid:=auth.uid();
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
 IF EXISTS(SELECT 1 FROM public.sitios WHERE lower(trim(nombre))=lower(trim(a.valor->>'nombre')) AND departamento=a.valor->>'departamento') THEN RAISE EXCEPTION 'Posible duplicado: revisar catálogo'; END IF;
 v_site_id:='GT-N-'||gen_random_uuid()::text;
 INSERT INTO public.sitios(id,nombre,departamento,municipio) VALUES(v_site_id,trim(a.valor->>'nombre'),a.valor->>'departamento',nullif(trim(a.valor->>'municipio'),''));
 INSERT INTO public.fuentes(sitio_id,referencia,pagina) VALUES(v_site_id,a.fuente,a.pagina);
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
REVOKE ALL ON FUNCTION public.revisar_aporte(uuid,text,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.revisar_aporte(uuid,text,text) TO authenticated;
COMMIT;
