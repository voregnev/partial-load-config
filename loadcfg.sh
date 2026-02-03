#!/bin/bash

# ============================================================================
# loadcfg - Обертка для частичной загрузки конфигурации 1С
# ============================================================================
# 
# Использование:
#   loadcfg                           - загрузка незафиксированных изменений
#   loadcfg HEAD                      - загрузка всех изменений с последнего коммита
#   loadcfg HEAD~3                    - загрузка изменений за последние 3 коммита
#   loadcfg -UpdateDB                 - загрузка с обновлением БД
#   loadcfg HEAD -UpdateDB -DebugMode - загрузка с обновлением БД и отладкой
#
# Все параметры берутся из .env файла, но могут быть переопределены
# ============================================================================

# Определяем каталог скрипта
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# Путь к основному bash скрипту
PS_SCRIPT="$SCRIPT_DIR/scripts/partial-load-config.sh"

# Проверяем существование скрипта
if [ ! -f "$PS_SCRIPT" ]; then
    echo "[ERROR] Script not found: $PS_SCRIPT"
    exit 1
fi

# Проверка на -help или -h
show_help() {
    echo ""
    echo "loadcfg - Загрузка конфигурации 1С из git"
    echo "========================================="
    echo ""
    echo "Использование:"
    echo "  loadcfg [CommitId] [параметры]"
    echo ""
    echo "Примеры:"
    echo "  loadcfg                           - загрузка незафиксированных изменений"
    echo "  loadcfg HEAD                      - загрузка всех изменений с последнего коммита"
    echo "  loadcfg HEAD~3                    - загрузка изменений за последние 3 коммита"
    echo "  loadcfg -UpdateDB                 - загрузка с обновлением БД"
    echo "  loadcfg HEAD -UpdateDB -RunEnterprise"
    echo ""
    echo "Параметры:"
    echo "  CommitId                          - Коммит git (HEAD, HEAD~N, хеш)"
    echo "  -UpdateDB                         - Обновить конфигурацию БД после загрузки"
    echo "  -RunEnterprise                    - Запустить 1С:Предприятие после загрузки"
    echo "  -NavigationLink \"url\"             - Навигационная ссылка для открытия"
    echo "  -ExternalDataProcessor \"path\"     - Путь к внешней обработке"
    echo "  -DebugMode                        - Режим отладки"
    echo "  -InfoBasePath \"path\"              - Путь к информационной базе"
    echo "  -InfoBaseName \"name\"              - Имя базы из списка"
    echo "  -UserName \"name\"                  - Имя пользователя"
    echo "  -Password \"pwd\"                   - Пароль"
    echo "  -ConfigDir \"path\"                 - Каталог конфигурации (default: src)"
    echo "  -Format \"fmt\"                     - Формат: Hierarchical/Plain"
    echo "  -V8Path \"path\"                    - Путь к 1cv8.exe"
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

# Собираем все параметры и запускаем скрипт
bash "$PS_SCRIPT" "$@"

# Возвращаем код возврата
exit $?
