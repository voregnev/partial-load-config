#!/bin/bash

# ============================================================================
# dumpcfg - Обертка для выгрузки конфигурации 1С
# ============================================================================
# 
# Использование:
#   dumpcfg                           - выгрузка по умолчанию (Changes из .env)
#   dumpcfg Full                      - полная выгрузка
#   dumpcfg Changes                   - инкрементальная выгрузка
#   dumpcfg Partial                   - частичная выгрузка (список из .env)
#   dumpcfg -mode Full                - явное указание режима
#   dumpcfg -mode Partial -objects "Справочник.Номенклатура,Документ.Заказ"
#   dumpcfg -DebugMode                - выгрузка с отладкой
#
# Все параметры берутся из .env файла, но могут быть переопределены
# ============================================================================

# Определяем каталог скрипта
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# Проверка на -help или -h
show_help() {
    echo ""
    echo "dumpcfg - Выгрузка конфигурации 1С в файлы"
    echo "=========================================="
    echo ""
    echo "Использование:"
    echo "  dumpcfg [режим] [параметры]"
    echo ""
    echo "Примеры:"
    echo "  dumpcfg                           - выгрузка по умолчанию (Changes из .env)"
    echo "  dumpcfg Full                      - полная выгрузка"
    echo "  dumpcfg Changes                   - инкрементальная выгрузка"
    echo "  dumpcfg Partial                   - частичная выгрузка (список из .env)"
    echo "  dumpcfg -mode Full                - явное указание режима"
    echo "  dumpcfg -mode Partial -objects \"Справочник.Номенклатура,Документ.Заказ\""
    echo "  dumpcfg -DebugMode                - выгрузка с отладкой"
    echo ""
    echo "Режимы:"
    echo "  Full                              - Полная выгрузка всей конфигурации"
    echo "  Changes                           - Инкрементальная (только изменения)"
    echo "  Partial                           - Частичная (конкретные объекты)"
    echo ""
    echo "Параметры:"
    echo "  -mode [режим]                     - Явное указание режима"
    echo "  -objects \"obj1,obj2,...\"          - Список объектов (режим Partial)"
    echo "  -ObjectsListFile \"file\"           - Файл со списком объектов"
    echo "  -ChangesFile \"file\"               - Файл для списка изменений"
    echo "  -CompareWith \"file\"               - ConfigDumpInfo.xml для сравнения"
    echo "  -Force                            - Принудительная полная выгрузка"
    echo "  -DebugMode                        - Режим отладки"
    echo "  -InfoBasePath \"path\"              - Путь к информационной базе"
    echo "  -InfoBaseName \"name\"              - Имя базы из списка"
    echo "  -UserName \"name\"                  - Имя пользователя"
    echo "  -Password \"pwd\"                   - Пароль"
    echo "  -ConfigDir \"path\"                 - Каталог для выгрузки (default: src)"
    echo "  -Format \"fmt\"                     - Формат: Hierarchical/Plain"
    echo "  -V8Path \"path\"                    - Путь к 1cv8.exe"
    echo "  -Extension \"name\"                 - Имя расширения для выгрузки"
    echo "  -AllExtensions                    - Выгрузить все расширения"
    echo ""
    echo "Все основные параметры берутся из .env файла"
    echo "Параметры командной строки переопределяют значения из .env"
    echo ""
    echo "Подробнее: см. README.md"
    echo ""
    exit 0
}

if [ "$1" = "-help" ] || [ "$1" = "-h" ] || [ "$1" = "--help" ]; then
    show_help
fi

# Обработка параметров
MODE=""
USE_PARTIAL_SCRIPT=0
PARAMS=""
FIRST_PARAM="$1"

# Проверяем первый параметр на режим
if [ -n "$FIRST_PARAM" ]; then
    case "${FIRST_PARAM,,}" in
        full)
            MODE="Full"
            shift
            ;;
        changes)
            MODE="Changes"
            shift
            ;;
        partial)
            MODE="Partial"
            USE_PARTIAL_SCRIPT=1
            shift
            ;;
    esac
fi

# Собираем остальные параметры и проверяем наличие -objects или -mode Partial
while [ $# -gt 0 ]; do
    case "$1" in
        -mode)
            nextparam="$2"
            if [ "${nextparam,,}" = "partial" ]; then
                USE_PARTIAL_SCRIPT=1
                MODE="Partial"
            else
                MODE="$nextparam"
            fi
            shift 2
            ;;
        -objects)
            # Для -objects используем dump-partial-config.sh
            USE_PARTIAL_SCRIPT=1
            PARAMS="$PARAMS -ObjectNames \"$2\""
            shift 2
            ;;
        *)
            # Все остальные параметры передаем как есть
            PARAMS="$PARAMS $1"
            shift
            ;;
    esac
done

# Определяем какой скрипт использовать
if [ $USE_PARTIAL_SCRIPT -eq 1 ]; then
    PS_SCRIPT="$SCRIPT_DIR/scripts/dump-partial-config.sh"
else
    PS_SCRIPT="$SCRIPT_DIR/scripts/dump-config.sh"
    if [ -n "$MODE" ]; then
        PARAMS="-Mode $MODE $PARAMS"
    fi
fi

# Проверяем существование скрипта
if [ ! -f "$PS_SCRIPT" ]; then
    echo "[ERROR] Script not found: $PS_SCRIPT"
    exit 1
fi

# Запускаем bash скрипт
bash "$PS_SCRIPT" $PARAMS

# Возвращаем код возврата
exit $?
