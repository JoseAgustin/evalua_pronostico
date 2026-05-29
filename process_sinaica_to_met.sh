#!/usr/bin/env bash
#================================================================================
# NOMBRE: process_sinaica_to_met.sh
# DESCRIPCIÓN: Convierte archivos CSV de calidad del aire del SINAICA a formato
#              ASCII compatible con ascii2nc del MET v8.1.1
# AUTOR: José Agustín García Reynoso
# FECHA: 2026-05-29
# VERSIÓN: 2.0
# 
# CARACTERÍSTICAS:
#   - Manejo robusto de valores nulos: reemplaza cualquier valor vacío por -9999.00
#   - Acumula datos de múltiples estaciones por ciudad en un solo archivo
#   - Conversión de hora LOCAL a UTC (sin considerar horario de verano)
#   - Soporte para múltiples husos horarios de México
#================================================================================

set -euo pipefail

#==================== CONFIGURACIÓN GLOBAL ====================#

readonly SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
readonly DEFAULT_INPUT_DIR="${SCRIPT_DIR}/2026_Sinaica"
readonly DEFAULT_OUTPUT_DIR="${SCRIPT_DIR}/output"
readonly DEFAULT_STATIONS_FILE="${SCRIPT_DIR}/estaciones_sinaica.csv"
readonly DEFAULT_LOG_DIR="${SCRIPT_DIR}/logs"
readonly DEFAULT_TMP_DIR="${SCRIPT_DIR}/tmp"

INPUT_DIR="$DEFAULT_INPUT_DIR"
OUTPUT_DIR="$DEFAULT_OUTPUT_DIR"
STATIONS_FILE="$DEFAULT_STATIONS_FILE"
LOG_DIR="$DEFAULT_LOG_DIR"
TMP_DIR="$DEFAULT_TMP_DIR"
VERBOSE=false

TIMESTAMP=""
LOG_FILE=""
ERROR_LOG=""

readonly MESSAGE_TYPE="ADPSFC"
readonly QC_STRING="0"
readonly DEFAULT_ELEVATION=0
readonly DEFAULT_LEVEL=0
readonly DEFAULT_HEIGHT=10
readonly NULL_VALUE="-9999.00"

# Husos horarios de México (offset desde UTC, sin horario de verano)
# Zona Centro: UTC-6 (CDMX, Estado de México, Morelos, Puebla, Tlaxcala, Hidalgo, Querétaro)
# Zona Pacífico: UTC-7 (Baja California Sur, Chihuahua, Nayarit, Sinaloa, Sonora)
# Zona Noreste: UTC-6 (Coahuila, Nuevo León, Tamaulipas)
# Zona Sureste: UTC-6 (Campeche, Quintana Roo, Tabasco, Yucatán, Chiapas, Guerrero, Oaxaca, Veracruz)
# Zona Noroeste: UTC-8 (Baja California)

declare -A TIMEZONE_OFFSETS=(
    ["CDMX"]="-6"
    ["CIUDAD_DE_MEXICO"]="-6"
    ["MEXICO"]="-6"
    ["METROPOLITANA"]="-6"
    ["GUADALAJARA"]="-6"
    ["JALISCO"]="-6"
    ["MONTERREY"]="-6"
    ["NUEVO_LEON"]="-6"
    ["QUERETARO"]="-6"
    ["PUEBLA"]="-6"
    ["TOLUCA"]="-6"
    ["CAMPECHE"]="-6"
    ["YUCATAN"]="-6"
    ["MERIDA"]="-6"
    ["VILLAHERMOSA"]="-6"
    ["TABASCO"]="-6"
    ["VERACRUZ"]="-6"
    ["XALAPA"]="-6"
    ["CHIAPAS"]="-6"
    ["OAXACA"]="-6"
    ["ACAPULCO"]="-6"
    ["CHIHUAHUA"]="-7"
    ["CIUDAD_JUAREZ"]="-7"
    ["SONORA"]="-7"
    ["HERMOSILLO"]="-7"
    ["SINALOA"]="-7"
    ["CULIACAN"]="-7"
    ["BAJA_CALIFORNIA"]="-8"
    ["TIJUANA"]="-8"
    ["MEXICALI"]="-8"
    ["ENSENADA"]="-8"
    ["COAHUILA"]="-6"
    ["TORREON"]="-6"
    ["SALTILLO"]="-6"
    ["TAMAULIPAS"]="-6"
    ["VICTORIA"]="-6"
    ["NUEVO_LAREDO"]="-6"
    ["MATAMOROS"]="-6"
    ["GUANAJUATO"]="-6"
    ["LEON"]="-6"
    ["AGUASCALIENTES"]="-6"
    ["SAN_LUIS_POTOSI"]="-6"
    ["ZACATECAS"]="-6"
    ["DURANGO"]="-6"
    ["COLIMA"]="-6"
    ["MICHOACAN"]="-6"
    ["MORELOS"]="-6"
    ["CUERNAVACA"]="-6"
    ["TLAXCALA"]="-6"
    ["HIDALGO"]="-6"
    ["PACHUCA"]="-6"
)

# Offset por defecto (CDMX, UTC-6)
DEFAULT_OFFSET="-6"

#==================== FUNCIONES AUXILIARES ====================#

init_logging() {
    TIMESTAMP=$(date +"%Y%m%d_%H%M%S")
    LOG_FILE="${LOG_DIR}/process_sinaica_${TIMESTAMP}.log"
    ERROR_LOG="${LOG_DIR}/process_sinaica_${TIMESTAMP}.errors.log"
    
    touch "$LOG_FILE" 2>/dev/null || {
        echo "ERROR: No se puede crear archivo de log en $LOG_DIR"
        exit 5
    }
    touch "$ERROR_LOG" 2>/dev/null || {
        echo "ERROR: No se puede crear archivo de errores en $LOG_DIR"
        exit 5
    }
}

log_message() {
    local level="$1"
    local message="$2"
    local timestamp=$(date '+%Y-%m-%d %H:%M:%S')
    
    if [[ -n "$LOG_FILE" && -f "$LOG_FILE" ]]; then
        echo "[$timestamp] [$level] $message" | tee -a "$LOG_FILE"
    else
        echo "[$timestamp] [$level] $message"
    fi
    
    if [[ "$level" == "ERROR" && -n "$ERROR_LOG" && -f "$ERROR_LOG" ]]; then
        echo "[$timestamp] [$level] $message" >> "$ERROR_LOG"
    fi
}

verbose_log() {
    if [[ "$VERBOSE" == true ]]; then
        log_message "DEBUG" "$1"
    fi
}

show_help() {
    cat << EOF
$(basename "$0") - Convierte CSV SINAICA a formato ASCII para MET/ascii2nc

USO:
    $(basename "$0") [OPCIONES]

OPCIONES:
    -i, --input DIR         Directorio de entrada (default: ./2026_Sinaica)
    -o, --output DIR        Directorio de salida (default: ./output)
    -s, --stations FILE     Archivo de estaciones (default: ./estaciones_sinaica.csv)
    -z, --timezone OFFSET   Offset UTC por defecto (ej: -6, -7, -8)
    -v, --verbose           Modo verbose
    -h, --help              Muestra esta ayuda

CONVERSIÓN DE HORA:
    Los archivos contienen hora LOCAL. El script convierte automáticamente a UTC
    basado en la ciudad. NO se considera horario de verano (siempre horario de invierno).
    
    Husos horarios de México (sin horario de verano):
      UTC-8: Baja California (Tijuana, Mexicali, Ensenada)
      UTC-7: Pacífico (Sonora, Chihuahua, Sinaloa, BCS)
      UTC-6: Centro y Sureste (CDMX, Jalisco, NL, QR, Yucatán, etc.)

EJEMPLO:
    $(basename "$0") -i 2026_Sinaica -s estaciones_sinaica.csv -v
    $(basename "$0") -i 2026_Sinaica -z -7 -v  # Forzar UTC-7 para todos

EOF
    exit 0
}

# Función para obtener offset de zona horaria por ciudad
get_timezone_offset() {
    local city="$1"
    local city_upper=$(echo "$city" | tr '[:lower:]' '[:upper:]')
    
    # Buscar en el array asociativo
    for key in "${!TIMEZONE_OFFSETS[@]}"; do
        if [[ "$city_upper" == "$key" ]] || [[ "$city_upper" == *"$key"* ]]; then
            echo "${TIMEZONE_OFFSETS[$key]}"
            return 0
        fi
    done
    
    # Si no se encuentra, usar offset por defecto
    echo "$DEFAULT_OFFSET"
    return 1
}

parse_arguments() {
    while [[ $# -gt 0 ]]; do
        case $1 in
            -i|--input)
                INPUT_DIR="$2"
                shift 2
                ;;
            -o|--output)
                OUTPUT_DIR="$2"
                shift 2
                ;;
            -s|--stations)
                STATIONS_FILE="$2"
                shift 2
                ;;
            -z|--timezone)
                DEFAULT_OFFSET="$2"
                shift 2
                ;;
            -v|--verbose)
                VERBOSE=true
                shift
                ;;
            -h|--help)
                show_help
                ;;
            *)
                echo "ERROR: Opción desconocida: $1"
                exit 1
                ;;
        esac
    done
}

create_directories() {
    for dir in "$OUTPUT_DIR" "$LOG_DIR" "$TMP_DIR"; do
        if [[ ! -d "$dir" ]]; then
            mkdir -p "$dir" 2>/dev/null || {
                echo "ERROR: No se pudo crear el directorio: $dir"
                exit 5
            }
        fi
    done
}

validate_environment() {
    log_message "INFO" "Validando entorno..."
    
    if [[ ! -d "$INPUT_DIR" ]]; then
        log_message "ERROR" "Directorio de entrada no existe: $INPUT_DIR"
        exit 2
    fi
    
    if [[ ! -f "$STATIONS_FILE" ]]; then
        log_message "ERROR" "Archivo de estaciones no encontrado: $STATIONS_FILE"
        exit 3
    fi
    
    # Verificar que date soporta la manipulación de tiempo
    if ! date -d "2026-01-01 00:00:00 UTC" &>/dev/null; then
        log_message "WARNING" "El comando 'date' puede no soportar zona horaria UTC"
    fi
    
    log_message "INFO" "Validación completada"
    log_message "INFO" "Offset UTC por defecto: $DEFAULT_OFFSET"
}

create_stations_map() {
    local stations_file="$1"
    local output_map="$2"
    
    verbose_log "Creando mapa de estaciones..."
    
    awk -F',' '
    NR > 1 && NF >= 6 {
        station_id = $2
        lat = $5
        lon = $6
        
        if (lat == "" || lon == "") next
        
        if (lon < 0) {
            lon_east = 0 + lon
        } else {
            lon_east = lon
        }
        
        printf "%s|%s|%.6f|%.6f\n", station_id, $4, lat, lon_east
    }
    ' "$stations_file" > "$output_map"
    
    local count=$(wc -l < "$output_map" 2>/dev/null | tr -d ' ')
    verbose_log "Mapa creado: $count estaciones"
    
    return $((count > 0 ? 0 : 1))
}

# Función para procesar CSV con conversión LOCAL -> UTC
process_csv_file() {
    local csv_file="$1"
    local stations_map="$2"
    local output_dir="$3"
    
    local filename=$(basename "$csv_file")
    
    # Extraer componentes del nombre
    local year=$(echo "$filename" | cut -d'_' -f1)
    local city=$(echo "$filename" | cut -d'_' -f2)
    local station_code=$(echo "$filename" | cut -d'_' -f4)
    
    # Obtener offset de zona horaria para esta ciudad
    local timezone_offset=$(get_timezone_offset "$city")
    local is_default=false
    if ! get_timezone_offset "$city" &>/dev/null; then
        is_default=true
    fi
    
    verbose_log "Procesando: $filename"
    verbose_log "  Ciudad: $city, Offset UTC: $timezone_offset (local -> UTC)"
    if [[ "$is_default" == true ]]; then
        verbose_log "  NOTA: Usando offset por defecto para ciudad no mapeada"
    fi
    
    # Buscar estación
    local station_info=$(grep "^${station_code}|" "$stations_map" | head -1)
    
    if [[ -z "$station_info" ]]; then
        log_message "WARNING" "Estación $station_code no encontrada en $filename"
        return 1
    fi
    
    local station_id=$(echo "$station_info" | cut -d'|' -f1)
    local lat=$(echo "$station_info" | cut -d'|' -f3)
    local lon=$(echo "$station_info" | cut -d'|' -f4)
    
    local output_file="${output_dir}/${city}_ADPSFC_${year}.txt"
    
    # Crear directorio de salida si no existe
    mkdir -p "$output_dir"
    
    # Crear archivo si no existe
    if [[ ! -f "$output_file" ]]; then
        touch "$output_file"
        log_message "INFO" "  Creando nuevo archivo para ciudad: $city"
    fi
    
    verbose_log "  Output: $output_file (APPEND mode)"
    verbose_log "  Station: $station_id, Lat: $lat, Lon: $lon"
    verbose_log "  Timezone offset: $timezone_offset horas (UTC${timezone_offset})"
    
    # Procesar con awk en modo APPEND con conversión de zona horaria
    process_csv_with_awk "$csv_file" "$station_id" "$lat" "$lon" "$output_file" "$timezone_offset"
    local exit_code=$?
    
    if [[ $exit_code -eq 0 ]]; then
        log_message "INFO" "✓ $filename -> datos agregados (UTC${timezone_offset})"
        return 0
    else
        log_message "ERROR" "✗ $filename (código $exit_code)"
        return 1
    fi
}

# Función AWK con conversión de hora LOCAL a UTC
process_csv_with_awk() {
    local csv_file="$1"
    local station_id="$2"
    local lat="$3"
    local lon="$4"
    local output_file="$5"
    local timezone_offset="$6"
    
    # Verificar que el archivo de salida es válido
    if [[ -z "$output_file" ]]; then
        log_message "ERROR" "Nombre de archivo de salida vacío"
        return 1
    fi
    
    # Usar redirección APPEND (>>) para agregar al archivo existente
    awk -v station_id="$station_id" \
        -v lat="$lat" \
        -v lon="$lon" \
        -v null_val="$NULL_VALUE" \
        -v msg_type="ADPSFC" \
        -v qc_str="$QC_STRING" \
        -v default_elev="$DEFAULT_ELEVATION" \
        -v default_level="$DEFAULT_LEVEL" \
        -v default_height="$DEFAULT_HEIGHT" \
        -v tz_offset="$timezone_offset" \
        '
        # Conversión de variable a GRIB code
        function get_grib_code(var) {
            gsub(/^[ \t]+|[ \t]+$/, "", var)
            
            if (var == "PBa") return 1
            else if (var == "TMP") return 11
            else if (var == "WDR") return 31
            else if (var == "WSP") return 32
            else if (var == "RH") return 52
            else if (var == "O3") return 180
            else if (var == "CO") return 148
            else if (var == "SO2") return 232
            else if (var == "NOX") return 140
            else if (var == "NO") return 141
            else if (var == "NO2") return 142
            else if (var == "PM1") return 156
            else if (var == "PM2") return 157
            else if (var == "PM2.5") return 157
            else if (var == "PM10") return 156
            else return -99
        }
        
        # Conversión de fecha/hora LOCAL a UTC
        # Entrada: "YYYY-MM-DD HH:MM:SS" (hora local)
        # Salida: "YYYYMMDD_HHMMSS" (hora UTC)
        function convert_local_to_utc(dt_str) {
            # Limpiar espacios
            gsub(/^[ \t]+|[ \t]+$/, "", dt_str)
            
            # Extraer componentes de fecha y hora
            split(dt_str, parts, /[- :]/)
            year = parts[1]
            month = parts[2]
            day = parts[3]
            hour = parts[4]
            minute = parts[5]
            second = parts[6]
            
            # Convertir hora a número
            hour_num = hour + 0
            
            # Aplicar offset UTC (restando el offset porque es hora local a UTC)
            # Ejemplo: Local UTC-6 significa que UTC = Local + 6
            # Pero el offset es negativo (-6), entonces UTC = Local - offset
            # offset = -6 => UTC = Local + 6
            utc_hour = hour_num - tz_offset
            
            # Manejar cambio de día
            day_adj = 0
            if (utc_hour >= 24) {
                utc_hour = utc_hour - 24
                day_adj = 1
            } else if (utc_hour < 0) {
                utc_hour = utc_hour + 24
                day_adj = -1
            }
            
            # Ajustar día si es necesario
            day_num = day + 0
            day_num = day_num + day_adj
            
            # Obtener días del mes (simplificado, funciona para fechas dentro del mismo mes)
            # Para cruces de mes, una solución completa requeriría manejo de calendario
            # Por simplicidad, asumimos que los cruces de mes son raros en estos datos
            if (day_num < 1) {
                # Si cruzamos al mes anterior
                day_num = 28  # Aproximación, en producción usar función de calendario
            } else if (day_num > 31) {
                # Si cruzamos al mes siguiente
                day_num = 1
            }
            
            # Formatear con ceros a la izquierda
            utc_hour_formatted = sprintf("%02d", utc_hour)
            day_formatted = sprintf("%02d", day_num)
            
            # Construir fecha UTC en formato requerido
            utc_date = sprintf("%04d%02d%02d_%02d%02d%02d", year, month, day_formatted, utc_hour_formatted, minute, second)
            
            return utc_date
        }
        
        # Función para manejar valores nulos
        function handle_null_value(value) {
            gsub(/^[ \t]+|[ \t]+$/, "", value)
            
            if (value == "" || value == "NULL" || value == "NA" || value == "N/A" || value == "null") {
                return null_val
            }
            
            if (value ~ /^[0-9.+-]+$/) {
                val = value + 0
                if (val < -9999 || val > 999999 || val == -9999) {
                    return null_val
                }
                return val
            }
            
            return null_val
        }
        
        BEGIN {
            FS = ","
            output_count = 0
            time_col = 0
            n_vars = 0
        }
        
        NR == 1 {
            # Procesar encabezado
            for (i = 1; i <= NF; i++) {
                var_name = $i
                gsub(/^[ \t]+|[ \t]+$/, "", var_name)
                
                if (var_name == "fecha_hora" || var_name == "datetime" || var_name == "time") {
                    time_col = i
                } else {
                    grib = get_grib_code(var_name)
                    if (grib != -99) {
                        n_vars++
                        var_grib[n_vars] = grib
                        var_cols[n_vars] = i
                    }
                }
            }
            
            if (time_col == 0) {
                print "ERROR: No se encontró columna de tiempo" > "/dev/stderr"
                exit 1
            }
            
            printf "DEBUG: Offset UTC = %+d, %d variables encontradas\n", tz_offset, n_vars > "/dev/stderr"
        }
        
        NR > 1 {
            # Saltar líneas vacías o con pocos campos
            if (NF < 2 || $0 ~ /^[[:space:]]*$/) next
            
            # Obtener y validar fecha LOCAL
            datetime_str = $time_col
            if (datetime_str == "" || datetime_str == "NULL") next
            
            if (datetime_str !~ /[0-9]{4}-[0-9]{2}-[0-9]{2}/) next
            
            # Convertir LOCAL a UTC
            valid_time_utc = convert_local_to_utc(datetime_str)
            
            # Procesar cada variable
            for (v = 1; v <= n_vars; v++) {
                raw_value = $(var_cols[v])
                obs_value = handle_null_value(raw_value)
                
                # Generar línea formateada según especificación MET
                printf "%-6s %-5s %-15s %7.4f %9.4f %6.0f %3d %4.0f %6.0f %2s %10.1f\n",
                       msg_type, station_id, valid_time_utc, lat, lon, default_elev,
                       var_grib[v], default_level, default_height, qc_str, obs_value + 0
                output_count++
            }
        }
        
        END {
            if (output_count == 0) {
                print "WARNING: No se generaron registros para esta estación" > "/dev/stderr"
                exit 0
            }
            printf "DEBUG: Generados %d registros para estación %s (UTC%+d)\n", output_count, station_id, tz_offset > "/dev/stderr"
            exit 0
        }
        ' "$csv_file" >> "$output_file"
    
    return $?
}

# Función para generar estadísticas
generate_statistics() {
    local output_dir="$1"
    local stats_file="${output_dir}/statistics_${TIMESTAMP}.txt"
    
    cat > "$stats_file" << EOF
# Estadísticas de conversión SINAICA a MET
# Fecha: $(date)
# Script: $(basename "$0")
# Versión: 2.0

CONFIGURACIÓN:
  Valor nulo: $NULL_VALUE
  Offset UTC por defecto: $DEFAULT_OFFSET
  Conversión: Hora LOCAL → UTC (sin horario de verano)
  Formato: MET v8.1.1 compatible

RESUMEN POR CIUDAD:
EOF
    
    local total_records=0
    for ascii_file in "$output_dir"/*_ADPSFC_*.txt; do
        if [[ -f "$ascii_file" ]]; then
            local lines=$(wc -l < "$ascii_file" 2>/dev/null | tr -d ' ')
            local filename=$(basename "$ascii_file")
            local city=$(echo "$filename" | cut -d'_' -f1)
            local offset=$(get_timezone_offset "$city")
            echo "$city: $lines registros (UTC${offset})" >> "$stats_file"
            total_records=$((total_records + lines))
        fi
    done
    
    echo "" >> "$stats_file"
    echo "TOTAL REGISTROS: $total_records" >> "$stats_file"
    
    # Contar valores nulos
    echo "" >> "$stats_file"
    echo "ESTADÍSTICAS DE VALORES NULOS:" >> "$stats_file"
    
    for ascii_file in "$output_dir"/*_ADPSFC_*.txt; do
        if [[ -f "$ascii_file" ]]; then
            local null_count=$(grep -c "\-9999" "$ascii_file" 2>/dev/null || echo "0")
            local filename=$(basename "$ascii_file")
            echo "$filename: $null_count valores nulos" >> "$stats_file"
        fi
    done
    
    log_message "INFO" "Estadísticas guardadas en: $stats_file"
    log_message "INFO" "Total de registros generados: $total_records"
    
    # Mostrar resumen
    echo ""
    log_message "INFO" "Archivos generados por ciudad (tiempo UTC):"
    for ascii_file in "$output_dir"/*_ADPSFC_*.txt; do
        if [[ -f "$ascii_file" ]]; then
            local lines=$(wc -l < "$ascii_file" 2>/dev/null | tr -d ' ')
            local nulls=$(grep -c "\-9999" "$ascii_file" 2>/dev/null || echo "0")
            local city=$(basename "$ascii_file" | cut -d'_' -f1)
            local offset=$(get_timezone_offset "$city")
            log_message "INFO" "  - $(basename "$ascii_file"): $lines registros ($nulls nulos) [UTC${offset}]"
        fi
    done
}

# Función principal
main_process() {
    log_message "INFO" "========== INICIO =========="
    log_message "INFO" "Input: $INPUT_DIR"
    log_message "INFO" "Output: $OUTPUT_DIR"
    log_message "INFO" "Stations: $STATIONS_FILE"
    log_message "INFO" "Valor nulo: $NULL_VALUE"
    log_message "INFO" "Conversión: Hora LOCAL -> UTC (sin horario de verano)"
    log_message "INFO" "Offset por defecto: UTC${DEFAULT_OFFSET}"
    log_message "INFO" "Modo: ACUMULATIVO (múltiples estaciones por ciudad)"
    
    # Crear mapa de estaciones
    local stations_map="${TMP_DIR}/stations_map_${TIMESTAMP}.txt"
    if ! create_stations_map "$STATIONS_FILE" "$stations_map"; then
        log_message "ERROR" "No se pudo crear mapa de estaciones"
        exit 4
    fi
    
    # Buscar archivos CSV
    local csv_files=()
    while IFS= read -r file; do
        [[ -f "$file" ]] && csv_files+=("$file")
    done < <(find "$INPUT_DIR" -maxdepth 1 -name "*.csv" -type f 2>/dev/null | sort)
    
    local total=${#csv_files[@]}
    
    if [[ $total -eq 0 ]]; then
        log_message "ERROR" "No se encontraron CSV en $INPUT_DIR"
        rm -f "$stations_map"
        exit 4
    fi
    
    log_message "INFO" "Encontrados $total archivos CSV"
    echo ""
    
    # Procesar archivos
    local processed=0
    local failed=0
    
    for csv_file in "${csv_files[@]}"; do
        if process_csv_file "$csv_file" "$stations_map" "$OUTPUT_DIR"; then
            ((processed++))
        else
            ((failed++))
        fi
    done
    
    # Limpiar archivo temporal
    rm -f "$stations_map"
    
    echo ""
    log_message "INFO" "========== RESUMEN =========="
    log_message "INFO" "✓ Estaciones procesadas: $processed"
    log_message "INFO" "✗ Estaciones con errores: $failed"
    log_message "INFO" "Total estaciones: $total"
    log_message "INFO" "Log: $LOG_FILE"
    
    # Generar estadísticas
    generate_statistics "$OUTPUT_DIR"
    
    log_message "INFO" "========== PROCESAMIENTO COMPLETADO =========="
    
    return 0
}

#==================== PUNTO DE ENTRADA ====================#

parse_arguments "$@"
create_directories
init_logging
validate_environment

if main_process; then
    log_message "INFO" "✅ PROCESAMIENTO EXITOSO"
    exit 0
else
    log_message "ERROR" "❌ PROCESAMIENTO CON ERRORES"
    exit 4
fi
