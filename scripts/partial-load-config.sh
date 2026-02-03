#!/bin/bash

# ============================================================================
# Скрипт частичной загрузки конфигурации 1С из файлов по коммиту git
# ============================================================================
#
# Получает список измененных файлов из указанного git коммита,
# создает файл списка для частичной загрузки и выполняет команду
# LoadConfigFromFiles с параметром -partial
#
# Требует: git, 1cv8
# ============================================================================

# Функция для загрузки переменных окружения из .env файла
load_env_file() {
    local env_file="${1:-.env}"
    
    if [ -f "$env_file" ]; then
        while IFS= read -r line || [ -n "$line" ]; do
            line=$(echo "$line" | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')
            if [ -z "$line" ] || [[ "$line" == \#* ]]; then
                continue
            fi
            
            if [[ "$line" =~ ^([^=]+)=(.*)$ ]]; then
                name="${BASH_REMATCH[1]}"
                value="${BASH_REMATCH[2]}"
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

# Функция для получения XML пути из BSL файла
get_object_xml_from_bsl() {
    local bsl_path="$1"
    local config_dir="$2"
    
    local relative_path="${bsl_path#$config_dir/}"
    local parts
    IFS='/' read -ra parts <<< "$relative_path"
    
    if [ ${#parts[@]} -ge 2 ]; then
        local object_type="${parts[0]}"
        local object_name="${parts[1]}"
        echo "$object_type/$object_name.xml"
        return 0
    fi
    
    return 1
}

# Загружаем переменные окружения из .env файла
if load_env_file; then
    debug_info "Environment variables loaded from .env file"
fi

# Значения по умолчанию
CONFIG_DIR="${CONFIG_DIR:-config}"
FORMAT="${CONFIG_FORMAT:-Hierarchical}"
V8_PATH="${V8_PATH:-1cv8}"
DEBUG_MODE="${DEBUG_MODE:-false}"
UPDATE_DB="${UPDATE_DB:-false}"
RUN_ENTERPRISE="${RUN_ENTERPRISE:-false}"

# Разбор параметров командной строки
COMMIT_ID=""
while [ $# -gt 0 ]; do
    case "$1" in
        -CommitId)
            COMMIT_ID="$2"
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
        -ConfigDir)
            CONFIG_DIR="$2"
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
        -UpdateDB)
            UPDATE_DB="true"
            shift
            ;;
        -RunEnterprise)
            RUN_ENTERPRISE="true"
            shift
            ;;
        -NavigationLink)
            NAVIGATION_LINK="$2"
            shift 2
            ;;
        -ExternalDataProcessor)
            EXTERNAL_DATA_PROCESSOR="$2"
            shift 2
            ;;
        *)
            # Первый позиционный параметр - CommitId
            if [ -z "$COMMIT_ID" ] && [[ "$1" != -* ]]; then
                COMMIT_ID="$1"
                shift
            else
                echo "Unknown parameter: $1"
                exit 1
            fi
            ;;
    esac
done

# Приоритет: Параметр командной строки → .env файл → Значение по умолчанию
[ -z "$INFOBASE_PATH" ] && INFOBASE_PATH="${INFOBASE_PATH:-}"
[ -z "$INFOBASE_NAME" ] && INFOBASE_NAME="${INFOBASE_NAME:-}"
[ -z "$USERNAME_1C" ] && USERNAME_1C="${USERNAME_1C:-}"
[ -z "$PASSWORD_1C" ] && PASSWORD_1C="${PASSWORD_1C:-}"
[ -z "$OUT_FILE" ] && OUT_FILE="${OUT_FILE:-}"
[ -z "$NAVIGATION_LINK" ] && NAVIGATION_LINK="${NAVIGATION_LINK:-}"
[ -z "$EXTERNAL_DATA_PROCESSOR" ] && EXTERNAL_DATA_PROCESSOR="${EXTERNAL_DATA_PROCESSOR:-}"

# Проверка обязательных параметров
if [ -z "$INFOBASE_PATH" ] && [ -z "$INFOBASE_NAME" ]; then
    error_info "InfoBasePath or InfoBaseName required"
    exit 1
fi

if [ ! -d "$CONFIG_DIR" ]; then
    error_info "Config directory not found: $CONFIG_DIR"
    exit 1
fi

# Проверка наличия git
if ! command -v git &> /dev/null; then
    error_info "git not found in PATH"
    exit 1
fi

debug_info "Git found"

# Создание временного каталога
TEMP_DIR=$(mktemp -d -t 1c_partial_load_XXXXXX)
debug_info "Temp directory: $TEMP_DIR"

LIST_FILE="$TEMP_DIR/load_list.txt"

# Функция очистки при выходе
cleanup() {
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

# Получение списка измененных файлов
declare -a CHANGED_FILES

if [ -z "$COMMIT_ID" ]; then
    echo "Checking for uncommitted changes..."
    
    # Получаем staged изменения
    debug_info "Getting staged changes..."
    STAGED_FILES=$(git diff --cached --name-only 2>&1)
    if [ $? -ne 0 ]; then
        error_info "Error getting staged changes"
        echo "$STAGED_FILES"
        exit 1
    fi
    
    # Получаем unstaged изменения
    debug_info "Getting unstaged changes..."
    UNSTAGED_FILES=$(git diff --name-only 2>&1)
    if [ $? -ne 0 ]; then
        error_info "Error getting unstaged changes"
        echo "$UNSTAGED_FILES"
        exit 1
    fi
    
    # Получаем untracked файлы
    debug_info "Getting untracked files..."
    UNTRACKED_FILES=$(git ls-files --others --exclude-standard 2>&1)
    if [ $? -ne 0 ]; then
        error_info "Error getting untracked files"
        echo "$UNTRACKED_FILES"
        exit 1
    fi
    
    # Объединяем все изменения
    CHANGED_FILES=($STAGED_FILES $UNSTAGED_FILES $UNTRACKED_FILES)
    CHANGED_FILES=($(echo "${CHANGED_FILES[@]}" | tr ' ' '\n' | sort -u))
    
    debug_info "Staged changes: $(echo "$STAGED_FILES" | grep -c .)"
    debug_info "Unstaged changes: $(echo "$UNSTAGED_FILES" | grep -c .)"
    debug_info "Untracked files: $(echo "$UNTRACKED_FILES" | grep -c .)"
    debug_info "Total unique uncommitted files: ${#CHANGED_FILES[@]}"
    
    if [ ${#CHANGED_FILES[@]} -eq 0 ]; then
        echo "No uncommitted changes found"
        exit 0
    fi
else
    echo "Getting changed files from commit $COMMIT_ID to current state..."
    
    # Получаем изменения от коммита до HEAD
    debug_info "Getting changes from $COMMIT_ID to HEAD..."
    COMMIT_TO_HEAD=$(git diff --name-only "$COMMIT_ID..HEAD" 2>&1)
    if [ $? -ne 0 ]; then
        error_info "Error getting changes from commit to HEAD"
        echo "$COMMIT_TO_HEAD"
        exit 1
    fi
    
    # Получаем staged изменения
    debug_info "Getting staged changes..."
    STAGED_FILES=$(git diff --cached --name-only 2>&1)
    if [ $? -ne 0 ]; then
        error_info "Error getting staged changes"
        echo "$STAGED_FILES"
        exit 1
    fi
    
    # Получаем unstaged изменения
    debug_info "Getting unstaged changes..."
    UNSTAGED_FILES=$(git diff --name-only 2>&1)
    if [ $? -ne 0 ]; then
        error_info "Error getting unstaged changes"
        echo "$UNSTAGED_FILES"
        exit 1
    fi
    
    # Получаем untracked файлы
    debug_info "Getting untracked files..."
    UNTRACKED_FILES=$(git ls-files --others --exclude-standard 2>&1)
    if [ $? -ne 0 ]; then
        error_info "Error getting untracked files"
        echo "$UNTRACKED_FILES"
        exit 1
    fi
    
    # Объединяем все изменения
    CHANGED_FILES=($COMMIT_TO_HEAD $STAGED_FILES $UNSTAGED_FILES $UNTRACKED_FILES)
    CHANGED_FILES=($(echo "${CHANGED_FILES[@]}" | tr ' ' '\n' | sort -u))
    
    debug_info "Changes from $COMMIT_ID to HEAD: $(echo "$COMMIT_TO_HEAD" | grep -c .)"
    debug_info "Staged changes: $(echo "$STAGED_FILES" | grep -c .)"
    debug_info "Unstaged changes: $(echo "$UNSTAGED_FILES" | grep -c .)"
    debug_info "Untracked files: $(echo "$UNTRACKED_FILES" | grep -c .)"
    debug_info "Total unique files: ${#CHANGED_FILES[@]}"
fi

echo "Preparing file list for loading..."

# Фильтрация файлов конфигурации
declare -a CONFIG_FILES
CONFIG_DIR_NORMALIZED="${CONFIG_DIR%/}"

for file in "${CHANGED_FILES[@]}"; do
    file=$(echo "$file" | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')
    [ -z "$file" ] && continue
    
    # Проверяем, что файл в каталоге конфигурации
    if [[ "$file" == "$CONFIG_DIR_NORMALIZED/"* ]]; then
        RELATIVE_PATH="${file#$CONFIG_DIR_NORMALIZED/}"
        
        # Пропускаем служебные файлы
        if [ "$RELATIVE_PATH" = "ConfigDumpInfo.xml" ]; then
            debug_info "Skipped service file: $RELATIVE_PATH"
            continue
        fi
        
        if [[ "$file" =~ \.xml$ ]]; then
            FULL_PATH="$CONFIG_DIR/$RELATIVE_PATH"
            if [ -f "$FULL_PATH" ]; then
                if [[ ! " ${CONFIG_FILES[@]} " =~ " ${RELATIVE_PATH} " ]]; then
                    CONFIG_FILES+=("$RELATIVE_PATH")
                    debug_info "Added XML: $RELATIVE_PATH"
                fi
            fi
        elif [[ "$file" =~ \.bsl$ ]]; then
            debug_info "Found BSL file: $RELATIVE_PATH"
            
            OBJECT_XML=$(get_object_xml_from_bsl "$file" "$CONFIG_DIR_NORMALIZED")
            if [ -n "$OBJECT_XML" ]; then
                FULL_XML_PATH="$CONFIG_DIR/$OBJECT_XML"
                if [ -f "$FULL_XML_PATH" ]; then
                    if [[ ! " ${CONFIG_FILES[@]} " =~ " ${OBJECT_XML} " ]]; then
                        CONFIG_FILES+=("$OBJECT_XML")
                        debug_info "Added object XML for BSL: $OBJECT_XML"
                    fi
                    
                    if [[ ! " ${CONFIG_FILES[@]} " =~ " ${RELATIVE_PATH} " ]]; then
                        CONFIG_FILES+=("$RELATIVE_PATH")
                        debug_info "Added BSL: $RELATIVE_PATH"
                    fi
                    
                    # Добавляем все файлы из Ext
                    OBJECT_DIR=$(dirname "$FULL_XML_PATH")
                    if [ -d "$OBJECT_DIR" ]; then
                        EXT_DIR="$OBJECT_DIR/Ext"
                        if [ -d "$EXT_DIR" ]; then
                            while IFS= read -r -d '' ext_file; do
                                EXT_REL_PATH="${ext_file#$CONFIG_DIR/}"
                                if [[ ! " ${CONFIG_FILES[@]} " =~ " ${EXT_REL_PATH} " ]]; then
                                    CONFIG_FILES+=("$EXT_REL_PATH")
                                    debug_info "Added additional file: $EXT_REL_PATH"
                                fi
                            done < <(find "$EXT_DIR" -type f -print0)
                        fi
                    fi
                fi
            fi
        fi
    fi
done

if [ ${#CONFIG_FILES[@]} -eq 0 ]; then
    if [ -z "$COMMIT_ID" ]; then
        echo "No configuration files found in uncommitted changes"
    else
        echo "No configuration files found for loading in commit $COMMIT_ID"
    fi
    exit 0
fi

echo "Files found for loading: ${#CONFIG_FILES[@]}"

# Создаем файл списка
printf "" > "$LIST_FILE"
for config_file in "${CONFIG_FILES[@]}"; do
    echo "$config_file" >> "$LIST_FILE"
done

if [ "$DEBUG_MODE" = "true" ]; then
    debug_info "List file content:"
    cat "$LIST_FILE" | while read -r line; do
        echo "  $line"
    done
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

debug_info "Using 1C platform: $V8_PATH"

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

# Параметры загрузки
ARGUMENTS+=("/LoadConfigFromFiles" "\"$CONFIG_DIR\"")
ARGUMENTS+=("-listFile" "\"$LIST_FILE\"")
ARGUMENTS+=("-Format" "$FORMAT")
ARGUMENTS+=("-partial")
ARGUMENTS+=("-updateConfigDumpInfo")

# Вывод служебных сообщений
if [ -z "$OUT_FILE" ]; then
    OUT_FILE="$TEMP_DIR/load_log.txt"
fi
ARGUMENTS+=("/Out" "\"$OUT_FILE\"")

# Отключение диалогов
ARGUMENTS+=("/DisableStartupDialogs")

# Выполнение команды
echo ""
echo "Executing configuration load..."

if [ "$DEBUG_MODE" = "true" ]; then
    CMD_LINE="$V8_PATH ${ARGUMENTS[*]}"
    debug_info "Command: $CMD_LINE"
fi

# Запуск команды
eval "$V8_PATH ${ARGUMENTS[*]}"
EXIT_CODE=$?

echo ""
if [ $EXIT_CODE -eq 0 ]; then
    echo "Load completed successfully"
else
    echo "Error loading configuration (code: $EXIT_CODE)"
fi

if [ -f "$OUT_FILE" ]; then
    echo ""
    echo "--- Execution log ---"
    cat "$OUT_FILE"
    echo "--- End of log ---"
fi

if [ $EXIT_CODE -ne 0 ]; then
    exit $EXIT_CODE
fi

# Обновление конфигурации БД если запрошено
if [ "$UPDATE_DB" = "true" ]; then
    echo ""
    echo "Updating database configuration..."
    
    UPDATE_ARGUMENTS=("DESIGNER")
    
    # Параметры подключения к ИБ
    if [ -n "$INFOBASE_NAME" ]; then
        UPDATE_ARGUMENTS+=("/IBName" "\"$INFOBASE_NAME\"")
    else
        UPDATE_ARGUMENTS+=("/F" "\"$INFOBASE_PATH\"")
    fi
    
    # Учетные данные
    [ -n "$USERNAME_1C" ] && UPDATE_ARGUMENTS+=("/N" "\"$USERNAME_1C\"")
    [ -n "$PASSWORD_1C" ] && UPDATE_ARGUMENTS+=("/P" "\"$PASSWORD_1C\"")
    
    # Команда обновления
    UPDATE_ARGUMENTS+=("/UpdateDBCfg")
    UPDATE_ARGUMENTS+=("/DisableStartupDialogs")
    
    # Файл вывода
    UPDATE_OUT_FILE="$TEMP_DIR/update_log.txt"
    UPDATE_ARGUMENTS+=("/Out" "\"$UPDATE_OUT_FILE\"")
    
    if [ "$DEBUG_MODE" = "true" ]; then
        UPDATE_CMD_LINE="$V8_PATH ${UPDATE_ARGUMENTS[*]}"
        debug_info "Update command: $UPDATE_CMD_LINE"
    fi
    
    eval "$V8_PATH ${UPDATE_ARGUMENTS[*]}"
    UPDATE_EXIT_CODE=$?
    
    echo ""
    if [ $UPDATE_EXIT_CODE -eq 0 ]; then
        echo "Database configuration updated successfully"
    else
        echo "Error updating database configuration (code: $UPDATE_EXIT_CODE)"
        EXIT_CODE=$UPDATE_EXIT_CODE
    fi
    
    if [ -f "$UPDATE_OUT_FILE" ]; then
        echo ""
        echo "--- Update log ---"
        cat "$UPDATE_OUT_FILE"
        echo "--- End of update log ---"
    fi
    
    if [ $EXIT_CODE -ne 0 ]; then
        exit $EXIT_CODE
    fi
fi

# Запуск в режиме 1С:Предприятие если запрошено
if [ "$RUN_ENTERPRISE" = "true" ]; then
    echo ""
    echo "Starting 1C:Enterprise..."
    
    ENTERPRISE_ARGUMENTS=("ENTERPRISE")
    
    # Параметры подключения к ИБ
    if [ -n "$INFOBASE_NAME" ]; then
        ENTERPRISE_ARGUMENTS+=("/IBName" "\"$INFOBASE_NAME\"")
    else
        ENTERPRISE_ARGUMENTS+=("/F" "\"$INFOBASE_PATH\"")
    fi
    
    # Учетные данные
    [ -n "$USERNAME_1C" ] && ENTERPRISE_ARGUMENTS+=("/N" "\"$USERNAME_1C\"")
    [ -n "$PASSWORD_1C" ] && ENTERPRISE_ARGUMENTS+=("/P" "\"$PASSWORD_1C\"")
    
    # Навигационная ссылка
    if [ -n "$NAVIGATION_LINK" ]; then
        ENTERPRISE_ARGUMENTS+=("/URL" "\"$NAVIGATION_LINK\"")
    fi
    
    # Внешняя обработка
    if [ -n "$EXTERNAL_DATA_PROCESSOR" ]; then
        if [ -f "$EXTERNAL_DATA_PROCESSOR" ]; then
            ENTERPRISE_ARGUMENTS+=("/Execute" "\"$EXTERNAL_DATA_PROCESSOR\"")
        else
            echo "Warning: External data processor not found: $EXTERNAL_DATA_PROCESSOR"
        fi
    fi
    
    if [ "$DEBUG_MODE" = "true" ]; then
        ENTERPRISE_CMD_LINE="$V8_PATH ${ENTERPRISE_ARGUMENTS[*]}"
        debug_info "Enterprise command: $ENTERPRISE_CMD_LINE"
    fi
    
    # Запуск в фоновом режиме
    eval "$V8_PATH ${ENTERPRISE_ARGUMENTS[*]}" &
    
    echo "1C:Enterprise started"
fi

exit $EXIT_CODE
