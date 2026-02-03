#!/bin/bash

# ============================================================================
# Частичная выгрузка конфигурации 1С в файлы
# ============================================================================
#
# Обертка над dump-config.sh для выгрузки конкретных объектов из файла.
#
# Требует: 1cv8
# Нужно указать либо -ObjectsListFile, либо -ObjectNames.
# Параметры можно настроить в .env файле.
#
# Формат файла: одна строка - одно имя объекта метаданных (например, "Справочник.Номенклатура").
# ============================================================================

# Переменные
OBJECTS_LIST_FILE=""
OBJECT_NAMES=""
PARAMS=""

# Обрабатываем параметры командной строки
while [ $# -gt 0 ]; do
    case "$1" in
        -ObjectsListFile)
            OBJECTS_LIST_FILE="$2"
            shift 2
            ;;
        -ObjectNames)
            OBJECT_NAMES="$2"
            shift 2
            ;;
        -ConfigDir|-OutputDir)
            PARAMS="$PARAMS $1 \"$2\""
            shift 2
            ;;
        -InfoBasePath|-InfoBaseName|-UserName|-Password|-Format|-V8Path|-OutFile|-Extension)
            PARAMS="$PARAMS $1 \"$2\""
            shift 2
            ;;
        -DebugMode)
            PARAMS="$PARAMS $1"
            shift
            ;;
        *)
            echo "Unknown parameter: $1"
            exit 1
            ;;
    esac
done

# Проверка, что указан либо файл, либо имена объектов
if [ -n "$OBJECTS_LIST_FILE" ] && [ -n "$OBJECT_NAMES" ]; then
    echo "Ошибка: Нельзя одновременно использовать параметры -ObjectsListFile и -ObjectNames."
    exit 1
fi

if [ -z "$OBJECTS_LIST_FILE" ] && [ -z "$OBJECT_NAMES" ]; then
    echo "Ошибка: Необходимо указать либо -ObjectsListFile, либо -ObjectNames для частичной выгрузки."
    exit 1
fi

# Формируем массив объектов
declare -a OBJECTS_TO_DUMP

if [ -n "$OBJECTS_LIST_FILE" ]; then
    if [ ! -f "$OBJECTS_LIST_FILE" ]; then
        echo "Ошибка: Файл со списком объектов не найден: $OBJECTS_LIST_FILE"
        exit 1
    fi
    
    # Читаем содержимое файла в массив, пропуская пустые строки
    while IFS= read -r line || [ -n "$line" ]; do
        line=$(echo "$line" | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')
        if [ -n "$line" ]; then
            OBJECTS_TO_DUMP+=("$line")
        fi
    done < "$OBJECTS_LIST_FILE"
else
    # Если из внешней оболочки пришел один элемент с запятыми, его нужно разделить
    if [[ "$OBJECT_NAMES" == *","* ]]; then
        IFS=',' read -ra OBJECTS_TO_DUMP <<< "$OBJECT_NAMES"
        # Удаляем пробелы
        for i in "${!OBJECTS_TO_DUMP[@]}"; do
            OBJECTS_TO_DUMP[$i]=$(echo "${OBJECTS_TO_DUMP[$i]}" | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')
        done
    else
        OBJECTS_TO_DUMP=("$OBJECT_NAMES")
    fi
fi

if [ ${#OBJECTS_TO_DUMP[@]} -eq 0 ]; then
    echo "Ошибка: Список объектов для выгрузки пуст."
    exit 1
fi

# Передаем массив объектов в основной скрипт
OBJECTS_STR=$(IFS=','; echo "${OBJECTS_TO_DUMP[*]}")

# Вызываем основной скрипт
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
eval bash "$SCRIPT_DIR/dump-config.sh" -Mode Partial -Objects \"$OBJECTS_STR\" $PARAMS

exit $?
