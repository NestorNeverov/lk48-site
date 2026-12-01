#!/bin/bash
# Задание `publish` (может писать в хранилище, но чужого кода не запускает): проверить архив сборки и применить его.
#   bash tools/apply-site.sh <change.tar> <папка ветки site> <образец stat/hit.php из main>
# Архив пришёл из задания, где работают сторонние модули, поэтому ему не доверяем. Не сошлось хоть что-то —
# выходим с ошибкой, и на сайте остаётся прошлая версия:
#   1) в архиве только обычные файлы и папки — без ссылок и устройств;
#   2) имена простые, без «..» и скрытых папок, типы — только те, из которых состоит сайт;
#   3) PHP один — счётчик stat/hit.php, и он байт в байт такой, как в main;
#   4) после применения на месте ровно те файлы, что в списке.
set -euo pipefail
TAR="$1"; SITE="$2"; HIT="$3"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
stop() { echo "СТОП: $1 — сайт не меняю"; exit 1; }

# Результаты проверок складываем в переменные: «команда | grep -q» вместе с pipefail может промолчать о находке.
kinds="$(tar -tvf "$TAR" | cut -c1 | sort -u | grep -vxE -- '-|d' || true)"
[ -z "$kinds" ] || stop "в архиве есть ссылки или особые файлы"
tar -xf "$TAR" -C "$WORK" --no-same-owner --no-same-permissions
[ -f "$WORK/list.txt" ] && [ -d "$WORK/files" ] || stop "архив неполный"
[ -z "$(find "$WORK" -mindepth 1 -maxdepth 1 ! -name list.txt ! -name files)" ] || stop "в архиве лишнее"
[ -z "$(find "$WORK" ! -type f ! -type d)" ] || stop "в архиве есть ссылки"
[ -z "$(find "$WORK" -name '*[[:cntrl:]]*')" ] || stop "перенос строки или другой служебный символ в имени файла"
[ -z "$(find "$WORK/files" -mindepth 1 -name '.*' ! -name .build-info ! -name .history-day)" ] || stop "в архиве скрытые файлы"

( cd "$WORK/files" && find . -type f | sed 's#^\./##' ) > "$WORK/changed.txt"
NAME='^[A-Za-z0-9_][A-Za-z0-9_.-]*(/[A-Za-z0-9_][A-Za-z0-9_.-]*)*\.(html|txt|js|css|json|webmanifest|jpg|jpeg|png|webp|svg|ico|mp4|woff2)$'
bad="$(cat "$WORK/list.txt" "$WORK/changed.txt" | grep -vE "$NAME" | grep -vxE 'stat/hit\.php|\.build-info|\.history-day' | sort -u | head -5 || true)"
[ -z "$bad" ] || stop "недопустимые файлы: $(echo "$bad" | tr '\n' ' ')"
# двойные расширения вроде page.php.jpg некоторые серверы выполняют как PHP
bad="$(cat "$WORK/list.txt" "$WORK/changed.txt" | grep -vx 'stat/hit\.php' | grep -iE '\.(php[0-9]*|phtml|phar|pht|cgi|pl|py|sh|shtml|htaccess|ini)(\.|$)' | head -5 || true)"
[ -z "$bad" ] || stop "похоже на исполняемые файлы: $(echo "$bad" | tr '\n' ' ')"
for need in index.html 404.html stat/hit.php data/latest.json; do
  grep -qxF "$need" "$WORK/list.txt" || stop "в списке нет $need"
done
bad="$(grep -vxFf "$WORK/list.txt" "$WORK/changed.txt" | head -5 || true)"
[ -z "$bad" ] || stop "в архиве файлы не из списка: $(echo $bad)"

# применить: лишнее убрать, новое положить
( cd "$SITE" && find . -type f -not -path './.git' -not -path './.git/*' | sed 's#^\./##' ) | { grep -vxFf "$WORK/list.txt" || true; } | while IFS= read -r f; do rm -f -- "$SITE/$f"; done
[ -z "$(find "$SITE" -path "$SITE/.git" -prune -o -type l -print)" ] || stop "в ветке site есть ссылки"
cp -R "$WORK/files/." "$SITE/"

( cd "$SITE" && find . -type f -not -path './.git' -not -path './.git/*' | sed 's#^\./##' | LC_ALL=C sort ) > "$WORK/after.txt"
cmp -s "$WORK/after.txt" <(LC_ALL=C sort "$WORK/list.txt") || stop "набор файлов не совпал со списком"
cmp -s "$SITE/stat/hit.php" "$HIT" || stop "счётчик stat/hit.php отличается от main"
echo "проверено: $(wc -l < "$WORK/list.txt") файлов, из них обновлено $(wc -l < "$WORK/changed.txt")"
