#!/bin/bash
# Синхронизация статичной копии «Липецкого котла» с GitHub на хостинг (SpaceWeb), запускается cron каждые 10 минут.
#   */10 * * * * /bin/bash $HOME/kotel-sync.sh >> $HOME/kotel-sync.log 2>&1
# Telegram с хостинга недоступен — ленту, фото и видео собирает GitHub Actions и кладёт в ветку `site`.
# Только чтение: git fetch открытой ветки по HTTPS (без ключей и паролей) и rsync в папку сайта.
#
# Хостинг берёт с GitHub только содержимое сайта — страницы, скрипты для браузера, картинки и видео (список ниже).
# PHP, .htaccess и другие скрытые файлы, папка stat/ и ссылки не копируются и не удаляются, даже если кто-то
# положит их в хранилище: запустить на хостинге свою программу через GitHub нельзя.

REPO="${KOTEL_REPO:-https://github.com/NestorNeverov/lk48-site.git}"
SITE_DIR="${KOTEL_SITE_DIR:-$HOME/public_html}"
SRC="$HOME/.kotel-src"
LOCK="$HOME/.kotel-sync.lock"
STAMP="$HOME/.kotel-sync.rev"

# символьные ссылки из хранилища git кладёт обычными файлами, хуки не выполняются
GIT="git -c core.symlinks=false -c core.hooksPath=/dev/null"

exec 9>"$LOCK"
flock -n 9 || exit 0

if [ ! -d "$SRC/.git" ]; then
  rm -rf "$SRC"
  $GIT clone -q --depth 1 -b site "$REPO" "$SRC" || { echo "$(date '+%F %T') clone failed"; exit 1; }
else
  cd "$SRC" || exit 1
  $GIT remote set-url origin "$REPO"
  $GIT fetch -q --depth 1 origin site || { echo "$(date '+%F %T') fetch failed"; exit 1; }
  $GIT reset -q --hard FETCH_HEAD || exit 1
  $GIT clean -q -fdx
fi

cd "$SRC" || exit 1
REV="$($GIT rev-parse HEAD)"
[ "$REV" = "$(cat "$STAMP" 2>/dev/null)" ] && exit 0
# пустую или неполную выкладку не берём — на сайте остаётся прошлая
[ -s index.html ] && [ -s data/latest.json ] || { echo "$(date '+%F %T') incomplete build $REV"; exit 1; }

# -r -t без -l: ссылки не копируются; права у всех файлов обычные, без запуска.
rsync -rtp --chmod=D755,F644 --delete \
  --exclude='.*' --exclude=/stat/ --exclude=/cgi-bin/ --exclude='*.[pP][hH][pPtTaA]*' \
  --include='*/' \
  --include='*.html' --include='*.txt' --include='*.js' --include='*.css' --include='*.json' --include='*.webmanifest' \
  --include='*.jpg' --include='*.jpeg' --include='*.png' --include='*.webp' --include='*.svg' --include='*.ico' \
  --include='*.mp4' --include='*.woff2' \
  --exclude='*' "$SRC/" "$SITE_DIR/" \
  && echo "$REV" > "$STAMP" \
  && echo "$(date '+%F %T') updated to $REV ($(cut -c1-12 .build-info 2>/dev/null))"
