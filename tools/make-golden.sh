#!/usr/bin/env bash
# Пересобирает эталонные данные с оригинального Kotlin-ядра.
# Нужны: JDK 17+, kotlinc (https://github.com/JetBrains/kotlin/releases), исходники оригинала (labyrinth.zip распакован).
# Переменные: KOTLINC (путь к kotlinc), ORIG (корень распакованного оригинала).
set -euo pipefail
cd "$(dirname "$0")/.."
KOTLINC="${KOTLINC:-kotlinc}"
ORIG="${ORIG:-../src/labyrinth}"
mkdir -p build/kcore build/kdump
"$KOTLINC" "$ORIG"/core/src/main/kotlin/labyrinth/core/*.kt -d build/kcore 2>&1 | grep -v '^warning' || true
"$KOTLINC" -cp build/kcore tools/GoldenDump.kt -d build/kdump 2>&1 | grep -v '^warning' || true
STDLIB="$(dirname "$KOTLINC")/../lib/kotlin-stdlib.jar"
java -cp "build/kcore:build/kdump:$STDLIB" GoldenDumpKt golden
