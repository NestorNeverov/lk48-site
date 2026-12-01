#!/bin/bash
# Задание `build` (без права записи в хранилище): собрать в один архив то, что изменилось с прошлой выкладки.
#   bash tools/pack-site.sh <новая сборка> <прошлая сборка> <куда положить change.tar>
# В архиве list.txt (полный список файлов сайта) и files/ (только новые и изменившиеся файлы).
set -euo pipefail
NEW="$1"; PREV="$2"; OUT="$3"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

mkdir -p "$WORK/files"
# служебные сведения сборщика — сайту не нужны
rm -rf "$NEW/.vite"
( cd "$NEW" && find . -type f | sed 's#^\./##' | LC_ALL=C sort ) > "$WORK/list.txt"
while IFS= read -r f; do
  if ! cmp -s "$NEW/$f" "$PREV/$f"; then
    mkdir -p "$WORK/files/$(dirname "$f")"
    cp "$NEW/$f" "$WORK/files/$f"
  fi
done < "$WORK/list.txt"
echo "файлов сайта: $(wc -l < "$WORK/list.txt"), новых и изменившихся: $(find "$WORK/files" -type f | wc -l)"
tar -C "$WORK" -cf "$OUT" list.txt files
