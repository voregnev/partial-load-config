#!/bin/bash

# ============================================================================
# Выгрузка изменений конфигурации 1С в файлы
# ============================================================================
#
# Обертка над dump-config.sh для инкрементальной выгрузки только измененных объектов.
# Выполняет команду /DumpConfigToFiles с параметром -update.
#
# Требует: 1cv8
# Параметры можно настроить в .env файле
# Для работы необходим файл ConfigDumpInfo.xml от предыдущей выгрузки
# ============================================================================

# Формируем параметры для вызова dump-config.sh
PARAMS="-Mode Changes"

# Обрабатываем параметры командной строки
while [ $# -gt 0 ]; do
    case "$1" in
        -ConfigDir|-OutputDir)
            PARAMS="$PARAMS $1 \"$2\""
            shift 2
            ;;
        -InfoBasePath|-InfoBaseName|-UserName|-Password|-Format|-V8Path|-OutFile|-ChangesFile|-CompareWith|-Extension)
            PARAMS="$PARAMS $1 \"$2\""
            shift 2
            ;;
        -DebugMode|-Force|-AllExtensions)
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
