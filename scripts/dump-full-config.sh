#!/bin/bash

# ============================================================================
# Полная выгрузка конфигурации 1С в файлы
# ============================================================================
#
# Обертка над dump-config.sh для полной выгрузки всей конфигурации.
# Выполняет команду /DumpConfigToFiles без дополнительных параметров.
#
# Требует: 1cv8
# Параметры можно настроить в .env файле
# ============================================================================

# Формируем параметры для вызова dump-config.sh
PARAMS="-Mode Full"

# Обрабатываем параметры командной строки
while [ $# -gt 0 ]; do
    case "$1" in
        -ConfigDir|-OutputDir)
            PARAMS="$PARAMS $1 \"$2\""
            shift 2
            ;;
        -InfoBasePath|-InfoBaseName|-UserName|-Password|-Format|-V8Path|-OutFile|-Extension)
            PARAMS="$PARAMS $1 \"$2\""
            shift 2
            ;;
        -DebugMode|-AllExtensions)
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
