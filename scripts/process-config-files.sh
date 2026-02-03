#!/bin/bash

# ============================================================================
# Скрипт обработки файлов конфигурации
# ============================================================================
#
# Обрабатывает список измененных файлов и создает список для загрузки
#
# ============================================================================

# Параметры
CHANGED_FILES_PATH=""
CONFIG_DIR=""
TEMP_LIST=""
DEBUG_MODE="false"

# Разбор параметров
while [ $# -gt 0 ]; do
    case "$1" in
        -ChangedFilesPath)
            CHANGED_FILES_PATH="$2"
            shift 2
            ;;
        -ConfigDir)
            CONFIG_DIR="$2"
            shift 2
            ;;
        -TempList)
            TEMP_LIST="$2"
            shift 2
            ;;
        -DebugMode)
            DEBUG_MODE="$2"
            shift 2
            ;;
        *)
            echo "Unknown parameter: $1"
            exit 1
            ;;
    esac
done

# Функция для вывода отладочной информации
debug_info() {
    if [ "$DEBUG_MODE" = "1" ] || [ "$DEBUG_MODE" = "true" ]; then
        echo "[DEBUG] $1"
    fi
}

# Получаем абсолютный путь к каталогу конфигурации
CONFIG_DIR_ABS=$(cd "$CONFIG_DIR" && pwd)

# Обрабатываем файлы
if [ ! -f "$CHANGED_FILES_PATH" ]; then
    debug_info "No changed files found"
    exit 0
fi

while IFS= read -r file_path || [ -n "$file_path" ]; do
    file_path=$(echo "$file_path" | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')
    [ -z "$file_path" ] && continue
    
    # Нормализуем путь (заменяем / на \)
    file_path_norm=$(echo "$file_path" | tr '/' '\\')
    
    # Проверяем, что файл в каталоге конфигурации
    if [[ ! "$file_path_norm" == "$CONFIG_DIR\\"* ]]; then
        continue
    fi
    
    # Получаем относительный путь
    rel_path="${file_path_norm#$CONFIG_DIR\\}"
    
    # Пропускаем служебный файл
    if [ "$rel_path" = "ConfigDumpInfo.xml" ]; then
        debug_info "Skipped service file: $rel_path"
        continue
    fi
    
    # XML файлы
    if [[ "$file_path" =~ \.xml$ ]]; then
        if [ -f "$CONFIG_DIR/$rel_path" ]; then
            echo "$rel_path" >> "$TEMP_LIST"
            debug_info "Added XML: $rel_path"
        fi
    # BSL файлы
    elif [[ "$file_path" =~ \.bsl$ ]]; then
        debug_info "Found BSL file: $rel_path"
        
        # Разбираем путь
        IFS='\\' read -ra parts <<< "$rel_path"
        if [ ${#parts[@]} -ge 2 ]; then
            obj_type="${parts[0]}"
            obj_name="${parts[1]}"
            obj_xml="$obj_type\\$obj_name.xml"
            
            if [ -f "$CONFIG_DIR/$obj_xml" ]; then
                # Добавляем XML объекта
                echo "$obj_xml" >> "$TEMP_LIST"
                debug_info "Added object XML for BSL: $obj_xml"
                
                # Добавляем BSL файл
                echo "$rel_path" >> "$TEMP_LIST"
                debug_info "Added BSL: $rel_path"
                
                # Добавляем все файлы из Ext
                ext_dir="$CONFIG_DIR_ABS/$obj_type/$obj_name/Ext"
                if [ -d "$ext_dir" ]; then
                    while IFS= read -r -d '' ext_file; do
                        ext_rel_path="${ext_file#$CONFIG_DIR_ABS/}"
                        ext_rel_path=$(echo "$ext_rel_path" | tr '/' '\\')
                        echo "$ext_rel_path" >> "$TEMP_LIST"
                        debug_info "Added additional file: $ext_rel_path"
                    done < <(find "$ext_dir" -type f -print0)
                fi
            fi
        fi
    fi
done < "$CHANGED_FILES_PATH"

exit 0
