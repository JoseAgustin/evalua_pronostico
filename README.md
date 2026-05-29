# SINAICA a MET/ascii2nc v8.1.1 - Conversor de Datos de Calidad del Aire

[![Versión](https://img.shields.io/badge/version-2.0-blue.svg)](https://github.com/JoseAgustin/sinaica2met)
[![Bash](https://img.shields.io/badge/bash-4.0+-green.svg)](https://www.gnu.org/software/bash/)
[![MET](https://img.shields.io/badge/MET-8.1.1-orange.svg)](https://dtcenter.org/met-online-tutorial-metv8-0/point-processing-tool/ascii2nc)
[![Licencia](https://img.shields.io/badge/license-GPLv3-blue.svg)](LICENSE)

## 📋 Descripción

Sistema profesional para convertir archivos CSV del **SINAICA** (Sistema Nacional de Información de la Calidad del Aire) al formato ASCII requerido por la herramienta **ascii2nc** del **Model Evaluation Tools (MET) v8.1.1**.

Desarrollado específicamente para el procesamiento de datos atmosféricos y modelación de calidad del aire en México.

### Características Principales

- ✅ **Conversión automática** de variables químicas a GRIB codes
- ✅ **Manejo robusto** de valores nulos (`-9999.00`)
- ✅ **Conversión de zona horaria** (Hora LOCAL → UTC) sin horario de verano
- ✅ **Acumulación de datos** por ciudad (múltiples estaciones → un solo archivo)
- ✅ **Procesamiento eficiente** con AWK para grandes volúmenes de datos
- ✅ **Logging completo** y estadísticas de procesamiento
- ✅ **Validación de datos** y manejo de errores

## 📁 Estructura del Proyecto

```
proyecto/
├── process_sinaica_to_met.sh   # Script principal
├── estaciones_sinaica.csv       # Archivo de estaciones (lat/lon)
├── 2026_Sinaica/                # Directorio de entrada (CSVs)
│   ├── 2026_CDMX_CMX_240_Acolman.csv
│   ├── 2026_Queretaro_QRO_450_Corregidora.csv
│   └── ...
├── output/                      # Archivos ASCII generados
│   ├── CDMX_ADPSFC_2026.txt
│   ├── Queretaro_ADPSFC_2026.txt
│   └── statistics_*.txt
├── logs/                        # Archivos de log
│   ├── process_sinaica_*.log
│   └── process_sinaica_*.errors.log
└── tmp/                         # Archivos temporales
```

## 🚀 Instalación

### Requisitos del Sistema

- **GNU/Linux** (probado en Ubuntu 20.04+, CentOS 7+)
- **Bash 4.0** o superior
- **GNU AWK** (gawk)
- Comandos estándar: `sed`, `grep`, `date`, `printf`, `find`
- **MET v8.1.1** (opcional, para conversión posterior a NetCDF)

### Instalación Rápida

```bash
# Clonar o descargar el script
chmod +x process_sinaica_to_met.sh

# Verificar dependencias
./process_sinaica_to_met.sh --help
```

## 📊 Formato de Archivos de Entrada

### Archivos CSV de Observaciones

**Nombre del archivo:**
```
2026_CIUDAD_RED_ID_NOMBRE.csv
```

**Ejemplo:**
```
2026_CDMX_CMX_240_Acolman.csv
2026_Queretaro_QRO_450_Corregidora.csv
```

**Formato interno:**
```csv
fecha_hora,NO2,O3,SO2,CO,PM10,PM2.5
2026-01-01 01:00:00,0.019,0.013,0.0017,0.52,50.5,25.3
2026-01-01 02:00:00,0.025,0.005,0.0013,0.80,58.5,28.7
```

### Archivo de Estaciones

**Nombre:** `estaciones_sinaica.csv`

**Formato:**
```csv
red_id,estacion_id,codigo_estacion,nombre,latitud,longitud
107,220,PGO,Palacio de Gobierno,19.3175800,-98.2373100
119,240,ACO,Acolman,19.6355600,-98.9119400
```

## 🎯 Formato de Salida ASCII

El script genera archivos con el siguiente formato (compatible con ascii2nc):

```
Formato Fortran: (A6,x,A5,x,A15,x,f7.4,x,f9.4,x,f6.0,x,I3,x,f4.0,x,f6.0,x,I2,x,f10.1)

Campos:
1. Message_type   (A6)     - "ADPSFC"
2. Station_ID     (A5)     - Código de estación
3. Valid_Time     (A15)    - YYYYMMDD_HHMMSS (UTC)
4. Latitud        (f7.4)   - Grados norte
5. Longitud       (f9.4)   - Grados este (0-360°)
6. Elevación      (f6.0)   - msnm (0 por defecto)
7. Grib_Code      (I3)     - Código GRIB de la variable
8. Level          (f4.0)   - Nivel (0 por defecto)
9. Height         (f6.0)   - Altura (10m por defecto)
10. QC_String     (I2)     - Control de calidad (0 por defecto)
11. Observation   (f10.1)  - Valor de la observación (-9999.00 para nulos)
```

### Ejemplo de Salida

```text
ADPSFC 240   20260107_070000   19.4321 -99.1234      0 142   0    10 0      19.0
ADPSFC 240   20260107_070000   19.4321 -99.1234      0 180   0    10 0      13.0
ADPSFC 240   20260107_070000   19.4321 -99.1234      0 156   0    10 0      50.5
```

## 🗺️ Mapeo de Variables a GRIB Codes

| Variable | GRIB Code | Descripción |
|----------|-----------|-------------|
| PBa      | 1         | Precursores de aerosoles |
| TMP      | 11        | Temperatura |
| WDR      | 31        | Dirección del viento |
| WSP      | 32        | Velocidad del viento |
| RH       | 52        | Humedad relativa |
| O3       | 180       | Ozono |
| CO       | 148       | Monóxido de carbono |
| SO2      | 232       | Dióxido de azufre |
| NOX      | 140       | Óxidos de nitrógeno |
| NO       | 141       | Óxido nítrico |
| NO2      | 142       | Dióxido de nitrógeno |
| PM2.5    | 157       | Partículas < 2.5µm |
| PM10     | 156       | Partículas < 10µm |

## 🕐 Conversión de Zona Horaria

El script convierte automáticamente la hora **LOCAL** a **UTC** basado en la ciudad:

| Zona Horaria | Offset | Ciudades |
|--------------|--------|----------|
| Noroeste     | UTC-8  | Tijuana, Mexicali, Ensenada |
| Pacífico     | UTC-7  | Chihuahua, Sonora, Sinaloa, BCS |
| Centro       | UTC-6  | CDMX, Guadalajara, Monterrey, Querétaro |
| Sureste      | UTC-6  | Mérida, Cancún, Villahermosa |

**Nota:** No se considera horario de verano (siempre horario de invierno).

## 💻 Uso del Script

### Sintaxis Básica

```bash
./process_sinaica_to_met.sh [OPCIONES]
```

### Opciones Disponibles

| Opción | Descripción | Valor por Defecto |
|--------|-------------|-------------------|
| `-i, --input DIR` | Directorio de archivos CSV | `./2026_Sinaica` |
| `-o, --output DIR` | Directorio de salida | `./output` |
| `-s, --stations FILE` | Archivo de estaciones | `./estaciones_sinaica.csv` |
| `-z, --timezone OFFSET` | Forzar offset UTC (ej: -6, -7, -8) | (automático) |
| `-v, --verbose` | Modo verbose | `false` |
| `-h, --help` | Mostrar ayuda | - |

### Ejemplos de Ejecución

#### 1. Procesamiento básico

```bash
./process_sinaica_to_met.sh -v
```

#### 2. Especificar directorios personalizados

```bash
./process_sinaica_to_met.sh \
    -i /data/sinaica/2026 \
    -o /data/met/ascii \
    -s /data/estaciones.csv \
    -v
```

#### 3. Forzar offset UTC para todas las ciudades

```bash
# Todas las estaciones en UTC-7 (Chihuahua, Sonora)
./process_sinaica_to_met.sh -z -7 -v

# Todas las estaciones en UTC-8 (Tijuana)
./process_sinaica_to_met.sh -z -8 -v
```

#### 4. Procesamiento silencioso

```bash
./process_sinaica_to_met.sh 2>/dev/null
```

## 📈 Post-procesamiento con MET/ascii2nc

Una vez generados los archivos ASCII, se pueden convertir a NetCDF usando ascii2nc:

### Conversión Básica

```bash
ascii2nc \
    -point_ascii_file output/CDMX_ADPSFC_2026.txt \
    -point_nc_file output/CDMX_ADPSFC_2026.nc \
    -point_station_id 5 \
    -point_lon_arr_name lon \
    -point_lat_arr_name lat \
    -point_time_arr_name time
```

### Procesamiento por Lotes

```bash
#!/bin/bash
# Convertir todos los archivos ASCII a NetCDF

for ascii_file in output/*_ADPSFC_*.txt; do
    nc_file="${ascii_file%.txt}.nc"
    
    ascii2nc \
        -point_ascii_file "$ascii_file" \
        -point_nc_file "$nc_file" \
        -point_station_id 5 \
        -point_lon_arr_name lon \
        -point_lat_arr_name lat \
        -point_time_arr_name time
    
    echo "Convertido: $(basename "$ascii_file") → $(basename "$nc_file")"
done
```

## 🔍 Validación de Resultados

### Verificar el Formato de Salida

```bash
# Verificar formato de cada línea
awk '{
    if (length($1) > 6) print "Error: Message_type muy largo"
    if (length($2) > 5) print "Error: Station_ID muy largo"
    if ($4 < -90 || $4 > 90) print "Error: Latitud inválida"
    if ($5 < 0 || $5 > 360) print "Error: Longitud inválida"
    if ($11 == -9999.00) print "Valor nulo encontrado"
}' output/*.txt
```

### Estadísticas por Variable

```bash
# Contar registros por variable (GRIB code)
for grib in 156 157 180 148 232 142 141 140 52 32 31 11; do
    count=$(grep -c " $grib " output/*.txt 2>/dev/null || echo "0")
    echo "GRIB $grib: $count registros"
done
```

### Verificar Conversión de Tiempo

```bash
# Verificar que las horas están en UTC (no deben exceder 23)
awk '{print $3}' output/*.txt | cut -d'_' -f2 | cut -c1-2 | sort -u

# Verificar formato de fecha
awk '{print $3}' output/*.txt | grep -E '^[0-9]{8}_[0-9]{6}$' | wc -l
```

## 📊 Logs y Estadísticas

### Archivos Generados

| Archivo | Descripción |
|---------|-------------|
| `logs/process_sinaica_YYYYMMDD_HHMMSS.log` | Log completo del procesamiento |
| `logs/process_sinaica_YYYYMMDD_HHMMSS.errors.log` | Solo errores |
| `output/statistics_YYYYMMDD_HHMMSS.txt` | Estadísticas detalladas |
| `output/CIUDAD_ADPSFC_AÑO.txt` | Datos convertidos por ciudad |

### Ejemplo de Estadísticas

```text
# Estadísticas de conversión SINAICA a MET
# Fecha: viernes, 29 de mayo de 2026, 13:20:57 CST
# Script: process_sinaica_to_met.sh
# Versión: 2.0

CONFIGURACIÓN:
  Valor nulo: -9999.00
  Offset UTC por defecto: -6
  Conversión: Hora LOCAL → UTC (sin horario de verano)
  Formato: MET v8.1.1 compatible

RESUMEN POR CIUDAD:
CDMX: 379011 registros (UTC-6)
Hidalgo: 168830 registros (UTC-6)
Mexico: 48546 registros (UTC-6)
Queretaro: 8921 registros (UTC-6)
Guadalajara: 7643 registros (UTC-6)
Monterrey: 6542 registros (UTC-6)

TOTAL REGISTROS: 881875

ESTADÍSTICAS DE VALORES NULOS:
CDMX_ADPSFC_2026.txt: 34580 valores nulos
Hidalgo_ADPSFC_2026.txt: 11929 valores nulos
Mexico_ADPSFC_2026.txt: 4720 valores nulos
```

## 🛠️ Solución de Problemas

### Error: "No se encontraron archivos CSV"

```bash
# Verificar estructura de directorios
ls -la 2026_Sinaica/*.csv

# Verificar permisos
chmod +r 2026_Sinaica/*.csv
```

### Error: "Estación no encontrada"

```bash
# Verificar que el código de estación existe en estaciones_sinaica.csv
grep "240" estaciones_sinaica.csv

# Verificar formato del nombre del archivo
# Debe ser: AÑO_CIUDAD_RED_ID_NOMBRE.csv
# Ejemplo: 2026_CDMX_CMX_240_Acolman.csv
```

### Error: "No se generaron registros"

```bash
# Verificar que el CSV tiene datos (no solo encabezado)
wc -l 2026_Sinaica/2026_CDMX_CMX_240_Acolman.csv

# Verificar formato de fecha
head -2 2026_Sinaica/2026_CDMX_CMX_240_Acolman.csv
```

### Error de Permisos

```bash
# Dar permisos de ejecución
chmod +x process_sinaica_to_met.sh

# Verificar permisos de escritura en directorios
ls -ld output/ logs/ tmp/
```

## ⚡ Optimización para Grandes Volúmenes

### Procesamiento Paralelo (Recomendado)

```bash
# Usar GNU parallel para múltiples núcleos
find 2026_Sinaica -name "*.csv" | \
    parallel -j $(nproc) ./process_sinaica_to_met.sh --single {}
```

### Compresión de Archivos

```bash
# Comprimir archivos generados
gzip -9 output/*.txt

# ascii2nc puede leer archivos .gz directamente
ascii2nc -point_ascii_file output/CDMX_ADPSFC_2026.txt.gz ...
```

### Monitoreo de Recursos

```bash
# Monitorear uso durante el procesamiento
htop
iostat -x 1

# Medir tiempo de ejecución
time ./process_sinaica_to_met.sh -v
```

## 📚 Referencias Técnicas

- [MET Online Tutorial - ascii2nc](https://dtcenter.org/met-online-tutorial-metv8-0/point-processing-tool/ascii2nc)
- [MET User's Guide v8.1](https://dtcenter.org/sites/default/files/MET/Version_8.1/met_8.1.pdf)
- [SINAICA - Datos Abiertos](https://sinaica.inecc.gob.mx/)

## 📄 Licencia

Este proyecto está bajo la licencia **GNU General Public License v3.0**.

## 👨‍💻 Autor

**José Agustín García Reynoso**

- GitHub: [@JoseAgustin](https://github.com/JoseAgustin)
- Especialidad: Modelación atmosférica y calidad del aire

## 🙏 Agradecimientos

- SINAICA por los datos de calidad del aire
- DTCenter por la suite MET
- Comunidad de código abierto

---

## 📝 Changelog

### Versión 2.0 (2026-05-29)
- ✨ Conversión automática de hora LOCAL a UTC
- 🗺️ Mapeo de zonas horarias por ciudad
- 🔧 Soporte para offset UTC personalizado
- 📊 Estadísticas mejoradas

### Versión 1.6 (2026-05-29)
- 🛡️ Manejo robusto de valores nulos
- 📁 Acumulación de datos por ciudad
- 📝 Logging completo

### Versión 1.0 (2026-05-29)
- 🎉 Lanzamiento inicial
- 🔄 Conversión básica CSV a ASCII
- 🎯 Mapeo de GRIB codes

---

**¿Problemas o sugerencias?** Abre un issue en el repositorio o contacta al autor.
# evalua_pronostico
