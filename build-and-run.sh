#!/bin/bash


# Останавливаем контейнеры если они запущены
echo "🛑 Останавливаем контейнеры..."
docker-compose down 2>/dev/null || true

# Очищаем dangling образы (тег <none>)
echo "🧹 Очистка неиспользуемых Docker образов..."
DANGLING_IMAGES=$(docker images -f "dangling=true" -q)
if [ -n "$DANGLING_IMAGES" ]; then
    echo "🗑️  Удаление dangling образов:"
    docker images -f "dangling=true"
    docker rmi -f $DANGLING_IMAGES 2>/dev/null || true
    echo "✅ Dangling образы удалены"
else
    echo "✅ Dangling образы не найдены"
fi

# Проверяем наличие SSL сертификатов
if [ ! -f "ssl/localhost.crt" ] || [ ! -f "ssl/localhost.key" ]; then
    echo "🔐 Генерация SSL сертификатов..."
    mkdir -p ssl
    openssl req -x509 -newkey rsa:4096 -nodes \
        -keyout ssl/localhost.key \
        -out ssl/localhost.crt \
        -days 365 \
        -subj "/C=RU/ST=Moscow/L=Moscow/O=Social Network/CN=localhost"
    echo "✅ SSL сертификаты созданы"
fi

# Проверяем доступность портов
echo "🔍 Проверка портов..."
if lsof -Pi :3444 -sTCP:LISTEN -t >/dev/null ; then
    echo "⚠️  Порт 3444 занят, используем порт 3445"
    export HTTPS_PORT=3445
else
    export HTTPS_PORT=3444
fi

# Собираем и запускаем с кэшем
echo "🏗️ Собираем новый образ (с использованием кэша)..."
if docker-compose build; then
    echo "🚀 Запускаем контейнер..."
    HTTPS_PORT=$HTTPS_PORT docker-compose up -d
    
    # Даем время на запуск
    echo "⏳ Ждем запуска сервера..."
    sleep 8
    
    # Проверяем статус через HTTPS
    if curl -k -f https://localhost:$HTTPS_PORT/api/health >/dev/null 2>&1; then
            echo "============================================"
            echo "https://localhost:3444"
            echo "============================================"
    else
        echo "⚠️  HTTPS не доступен, проверяем HTTP..."
        if curl -f http://localhost:3003/api/health >/dev/null 2>&1; then
            echo ""
            echo "============================================"
            echo "https://localhost:3444"
            echo "============================================"
        else
            echo "❌ Сервер не запустился. Проверьте логи:"
            docker-compose logs
            exit 1
        fi
    fi
else
    echo "❌ Ошибка сборки Docker образа"
    exit 1
fi