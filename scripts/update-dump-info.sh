#!/bin/bash

# ============================================================================
# Обновляет файл состояния выгрузки (ConfigDumpInfo.xml) 
# до текущей конфигурации ИБ
# ============================================================================
#
# Обертка над dump-config.sh для вызова с ключом -configDumpInfoOnly.
# Это необходимо для "фиксации" состояния после инкрементальной выгрузки.
#
# ============================================================================

# Формируем параметры для вызова dump-config.sh
PARAMS="-Mode UpdateInfo"

# Обрабатываем параметры командной строки
while [ $# -gt 0 ]; do
    case "$1" in
        -ConfigDir|-OutputDir)
            PARAMS="$PARAMS $1 \"$2\""
            shift 2
            ;;
        -InfoBasePath|-InfoBaseName|-UserName|-Password|-V8Path|-OutFile)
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

# Вызываем основной скрипт
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
eval bash "$SCRIPT_DIR/dump-config.sh" $PARAMS

exit $?
