#!/bin/bash

# ============================================================================
# Универсальный скрипт выгрузки конфигурации 1С в файлы
# ============================================================================
#
# Выполняет выгрузку конфигурации 1С в файлы в трех режимах:
# - Full: полная выгрузка всей конфигурации
# - Changes: выгрузка только измененных объектов
# - Partial: выгрузка конкретных объектов из списка
#
# Требует: 1cv8.exe
# ============================================================================

# Функция для загрузки переменных окружения из .env файла
load_env_file() {
    local env_file="${1:-.env}"
    
    if [ -f "$env_file" ]; then
        while IFS= read -r line || [ -n "$line" ]; do
            # Пропускаем пустые строки и комментарии
            line=$(echo "$line" | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')
            if [ -z "$line" ] || [[ "$line" == \#* ]]; then
                continue
            fi
            
            # Извлекаем имя и значение
            if [[ "$line" =~ ^([^=]+)=(.*)$ ]]; then
                name="${BASH_REMATCH[1]}"
                value="${BASH_REMATCH[2]}"
                # Удаляем кавычки если есть
                value=$(echo "$value" | sed 's/^["'\'']\(.*\)["'\'']$/\1/')
                export "$name=$value"
            fi
        done < "$env_file"
        return 0
    fi
    return 1
}

# Функция для вывода отладочной информации
debug_info() {
    if [ "$DEBUG_MODE" = "true" ]; then
        echo -e "\033[0;36m[DEBUG] $1\033[0m"
    fi
}

# Функция для вывода ошибок
error_info() {
    echo -e "\033[0;31mError: $1\033[0m"
}

# Загружаем переменные окружения из .env файла (если существует)
if load_env_file; then
    debug_info "Environment variables loaded from .env file"
fi

# Значения по умолчанию
MODE="${MODE:-Changes}"
FORMAT="${FORMAT:-Hierarchical}"
V8_PATH="${V8_PATH:-1cv8}"
OUTPUT_DIR="${OUTPUT_DIR:-}"
DEBUG_MODE="${DEBUG_MODE:-false}"

# Разбор параметров командной строки
while [ $# -gt 0 ]; do
    case "$1" in
        -Mode)
            MODE="$2"
            shift 2
            ;;
        -OutputDir|-ConfigDir)
            OUTPUT_DIR="$2"
            shift 2
            ;;
        -InfoBasePath)
            INFOBASE_PATH="$2"
            shift 2
            ;;
        -InfoBaseName)
            INFOBASE_NAME="$2"
            shift 2
            ;;
        -UserName)
            USERNAME_1C="$2"
            shift 2
            ;;
        -Password)
            PASSWORD_1C="$2"
            shift 2
            ;;
        -Format)
            FORMAT="$2"
            shift 2
            ;;
        -V8Path)
            V8_PATH="$2"
            shift 2
            ;;
        -OutFile)
            OUT_FILE="$2"
            shift 2
            ;;
        -DebugMode)
            DEBUG_MODE="true"
            shift
            ;;
        -Objects)
            IFS=',' read -ra OBJECTS <<< "$2"
            shift 2
            ;;
        -ChangesFile)
            CHANGES_FILE="$2"
            shift 2
            ;;
        -CompareWith)
            COMPARE_WITH="$2"
            shift 2
            ;;
        -UpdateMode)
            UPDATE_MODE="true"
            shift
            ;;
        -Force)
            FORCE="true"
            shift
            ;;
        -Extension)
            EXTENSION="$2"
            shift 2
            ;;
        -AllExtensions)
            ALL_EXTENSIONS="true"
            shift
            ;;
        *)
            echo "Unknown parameter: $1"
            exit 1
            ;;
    esac
done

# Приоритет: Параметр командной строки → .env файл → Значение по умолчанию
[ -z "$OUTPUT_DIR" ] && OUTPUT_DIR="${DUMP_OUTPUT_DIR:-${CONFIG_DIR:-}}"
[ -z "$INFOBASE_PATH" ] && INFOBASE_PATH="${INFOBASE_PATH:-}"
[ -z "$INFOBASE_NAME" ] && INFOBASE_NAME="${INFOBASE_NAME:-}"
[ -z "$USERNAME_1C" ] && USERNAME_1C="${USERNAME_1C:-}"
[ -z "$PASSWORD_1C" ] && PASSWORD_1C="${PASSWORD_1C:-}"
[ -z "$OUT_FILE" ] && OUT_FILE="${OUT_FILE:-}"
[ -z "$CHANGES_FILE" ] && CHANGES_FILE="${DUMP_CHANGES_FILE:-}"
[ -z "$COMPARE_WITH" ] && COMPARE_WITH="${DUMP_COMPARE_WITH:-}"

debug_info "Using 1C platform: $V8_PATH"
debug_info "Dump mode: $MODE"
debug_info "Output directory: $OUTPUT_DIR"
debug_info "Format: $FORMAT"

# Проверка обязательных параметров
if [ -z "$INFOBASE_PATH" ] && [ -z "$INFOBASE_NAME" ]; then
    error_info "InfoBasePath or InfoBaseName required"
    exit 1
fi

# Проверка параметров для режима Partial
if [ "$MODE" = "Partial" ]; then
    if [ ${#OBJECTS[@]} -eq 0 ]; then
        error_info "Array of objects is required for Partial mode"
        echo "Please use wrapper 'dump-partial-config.sh' with -ObjectsListFile or -ObjectNames parameter"
        exit 1
    fi
fi

# Создание выходного каталога если не существует
if [ ! -d "$OUTPUT_DIR" ]; then
    echo "Creating output directory: $OUTPUT_DIR"
    mkdir -p "$OUTPUT_DIR"
fi

# Проверка существования 1cv8
if ! command -v "$V8_PATH" &> /dev/null; then
    echo ""
    error_info "1C:Enterprise platform (1cv8) not found"
    echo ""
    echo "Checked path: $V8_PATH"
    echo ""
    echo "Please check:"
    echo "  1. 1C:Enterprise is installed"
    echo "  2. Correct path specified in V8_PATH parameter or .env file"
    echo "  3. 1cv8 is in system PATH (if using relative path)"
    echo ""
    exit 1
fi

# Создание временного каталога
TEMP_DIR=$(mktemp -d -t 1c_dump_config_XXXXXX)
debug_info "Temp directory: $TEMP_DIR"

# Функция очистки при выходе
cleanup() {
    # Удаляем временный файл списка, если он был создан
    if [ -n "$TEMP_LIST_FILE" ] && [ -f "$TEMP_LIST_FILE" ]; then
        rm -f "$TEMP_LIST_FILE"
        debug_info "Temporary list file deleted"
    fi

    if [ "$DEBUG_MODE" != "true" ]; then
        if [ -d "$TEMP_DIR" ]; then
            rm -rf "$TEMP_DIR"
            debug_info "Temporary files deleted"
        fi
    else
        debug_info "Temporary files saved in: $TEMP_DIR"
    fi
}

trap cleanup EXIT

# Формирование командной строки для 1cv8
ARGUMENTS=("DESIGNER")

# Параметры подключения к ИБ
if [ -n "$INFOBASE_NAME" ]; then
    ARGUMENTS+=("/IBName" "\"$INFOBASE_NAME\"")
else
    ARGUMENTS+=("/F" "\"$INFOBASE_PATH\"")
fi

# Учетные данные
[ -n "$USERNAME_1C" ] && ARGUMENTS+=("/N" "\"$USERNAME_1C\"")
[ -n "$PASSWORD_1C" ] && ARGUMENTS+=("/P" "\"$PASSWORD_1C\"")

# Команда выгрузки
ARGUMENTS+=("/DumpConfigToFiles" "\"$OUTPUT_DIR\"")

# Формат выгрузки
ARGUMENTS+=("-Format" "$FORMAT")

# Параметры в зависимости от режима
case "$MODE" in
    Full)
        echo "Executing full configuration dump..."
        ;;
    
    Changes)
        echo "Executing incremental configuration dump..."
        ARGUMENTS+=("-update")
        
        if [ -n "$CHANGES_FILE" ]; then
            ARGUMENTS+=("-getChanges" "\"$CHANGES_FILE\"")
            debug_info "Changes will be saved to: $CHANGES_FILE"
        fi
        
        if [ -n "$COMPARE_WITH" ]; then
            if [ -f "$COMPARE_WITH" ]; then
                ARGUMENTS+=("-configDumpInfoForChanges" "\"$COMPARE_WITH\"")
                debug_info "Comparing with: $COMPARE_WITH"
            else
                echo "Warning: ConfigDumpInfo file not found: $COMPARE_WITH"
            fi
        fi
        
        if [ "$FORCE" = "true" ]; then
            ARGUMENTS+=("-force")
            debug_info "Force mode enabled"
        fi
        ;;
    
    Partial)
        echo "Executing partial configuration dump..."
        
        # Создаем временный файл в КОРНЕ ПРОЕКТА в правильной кодировке (UTF-8 with BOM)
        SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
        TEMP_LIST_FILE="$SCRIPT_DIR/../partial_dump_list.txt"
        
        # Записываем в него массив объектов
        printf '\xef\xbb\xbf' > "$TEMP_LIST_FILE"  # UTF-8 BOM
        for obj in "${OBJECTS[@]}"; do
            echo "$obj" >> "$TEMP_LIST_FILE"
        done
        
        ARGUMENTS+=("-listFile" "\"$TEMP_LIST_FILE\"")
        debug_info "Using temp list file with correct encoding: $TEMP_LIST_FILE"
        
        if [ "$DEBUG_MODE" = "true" ]; then
            debug_info "Objects list content (${#OBJECTS[@]} items):"
            cat "$TEMP_LIST_FILE" | while read -r line; do
                echo "  $line"
            done
        fi
        ;;
        
    UpdateInfo)
        echo "Updating ConfigDumpInfo.xml..."
        ARGUMENTS+=("-configDumpInfoOnly")
        ;;
esac

# Расширения
if [ -n "$EXTENSION" ]; then
    ARGUMENTS+=("-Extension" "\"$EXTENSION\"")
    debug_info "Dumping extension: $EXTENSION"
elif [ "$ALL_EXTENSIONS" = "true" ]; then
    ARGUMENTS+=("-AllExtensions")
    debug_info "Dumping all extensions"
fi

# Вывод служебных сообщений
if [ -z "$OUT_FILE" ]; then
    OUT_FILE="$TEMP_DIR/dump_log.txt"
fi
ARGUMENTS+=("/Out" "\"$OUT_FILE\"")

# Отключение диалогов
ARGUMENTS+=("/DisableStartupDialogs")

# Выполнение команды
echo ""
if [ "$DEBUG_MODE" = "true" ]; then
    CMD_LINE="$V8_PATH ${ARGUMENTS[*]}"
    debug_info "Command: $CMD_LINE"
fi

# Запуск команды
eval "$V8_PATH ${ARGUMENTS[*]}"
EXIT_CODE=$?

echo ""
if [ $EXIT_CODE -eq 0 ]; then
    echo "Dump completed successfully"
    echo "Configuration dumped to: $OUTPUT_DIR"
    
    # Выводим информацию об изменениях для режима Changes
    if [ "$MODE" = "Changes" ] && [ -n "$CHANGES_FILE" ] && [ -f "$CHANGES_FILE" ]; then
        echo ""
        echo "--- Changes detected ---"
        cat "$CHANGES_FILE"
        echo "--- End of changes ---"
    fi
else
    echo "Error dumping configuration (code: $EXIT_CODE)"
fi

if [ -f "$OUT_FILE" ]; then
    echo ""
    echo "--- Execution log ---"
    cat "$OUT_FILE"
    echo "--- End of log ---"
fi

exit $EXIT_CODE
