#!/bin/sh
set -eu

# Проверяем только сервисы, включённые в текущем контейнере.
if [ "${START_QUEUE:-false}" = true ]; then
    for queue in ${QUEUE_NAMES:-default}; do
        rc-service "laravel_queue_${queue}" status >/dev/null
    done
fi
if [ "${START_KAFKA:-false}" = true ]; then
    rc-service laravel_kafka status >/dev/null
fi
if [ "${START_CRON:-false}" = true ]; then
    rc-service laravel_scheduler status >/dev/null
fi

exec php -d default_socket_timeout=2 -r '
try {
    if (getenv("START_REVERB") === "true") {
        $socket = @fsockopen("127.0.0.1", (int) (getenv("REVERB_SERVER_PORT") ?: 8080), $errno, $error, 2);
        if ($socket === false) { exit(1); }
        fclose($socket);
    }
    if ((getenv("START_ROADRUNNER") ?: "true") !== "true") { exit(0); }
    require "vendor/autoload.php";
    $app = require "bootstrap/app.php";
    $app->make(Illuminate\Contracts\Console\Kernel::class)->bootstrap();
    Illuminate\Support\Facades\DB::select("SELECT 1");
    Illuminate\Support\Facades\Redis::connection()->ping();
    $port = (int) (getenv("LISTEN_PORT") ?: 9000);
    exit(@file_get_contents("http://127.0.0.1:{$port}/up") === false ? 1 : 0);
} catch (Throwable) { exit(1); }
'
