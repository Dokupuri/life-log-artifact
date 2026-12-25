#!/usr/bin/env bash
# 解析機の作り直し（作業用SSD・Codex CLI・アイコン）。LAN につなぎ、作業用SSD（SAGYO）を開いてから走らせる。
#   bash ssd.sh            作り直す（何度走らせてもよい。済んだ所は飛ばす）
#   bash ssd.sh modosu     作り直す前の Open WebUI に戻す
#   bash ssd.sh katazuke   確かめが全部済んだあとに、作り直す前の Open WebUI を消す
set -u
URL="${URL:-https://dokupuri.github.io/life-log-artifact/sagyo}"
PROG="${HOME:?}/sagyo"
FILES="common.sh hajimeru.sh owaru.sh codex.sh jupyter.sh kesu.py sagasu.sh ssd.sh
renshu/AGENTS.md renshu/shijisho.md renshu/01_shukei.R renshu/kotae.R"
mkdir -p "$PROG/bin" "$PROG/renshu"
if [ "${1:-}" = "" ]; then
  exec > >(tee -a "$HOME/sagyo-setup.log") 2>&1
  echo "開始: $(date)"
  for f in $FILES; do
    # いったん .new に取り、取れたときだけ置き換える
    wget -q -O "$PROG/$f.new" "$URL/$f" && mv "$PROG/$f.new" "$PROG/$f" ||
      { echo "× $f を取れなかった。LAN がつながっているか見る。"; exit 1; }
  done
fi
. "$PROG/common.sh"

if [ "${1:-}" = modosu ]; then
  docker container inspect "$OLD" >/dev/null 2>&1 || { echo "戻す相手（$OLD）が無い。"; exit 1; }
  docker rm -f "$CW" "$CO" >/dev/null 2>&1
  docker rename "$OLD" "$CW" && docker update --restart unless-stopped "$CW" >/dev/null && docker start "$CW" >/dev/null && touch "$PROG/modoshita" &&
    echo "戻した。1〜2分で http://localhost:8080 が開く。会話は本体にたまる形に戻っているので、生データは使わない。"
  exit
fi

if [ "${1:-}" = katazuke ]; then
  docker container inspect "$OLD" >/dev/null 2>&1 || { echo "片づける相手（$OLD）が無い。もう済んでいる。"; exit 0; }
  need_ssd
  [ -f "$SSD/記録/open-webui/webui.db" ] || { echo "× SSDの中に Open WebUI の記録が無いので、消さない。"; exit 1; }
  v=$(docker container inspect -f '{{range .Mounts}}{{if eq .Destination "/app/backend/data"}}{{.Name}}{{end}}{{end}}' "$OLD")
  img=$(docker container inspect -f '{{.Image}}' "$OLD")
  echo "作り直す前の Open WebUI（$OLD）と、本体の中の記録（$v）を消す。戻せない。モデルは残る。"
  read -r -p "消すなら yes と打って Enter: " a
  [ "$a" = yes ] || { echo "やめた。"; exit 0; }
  docker rm -f "$OLD" >/dev/null || { echo "× 消せなかった"; exit 1; }
  [ -z "$v" ] || docker volume rm "$v" >/dev/null || { echo "× 記録（$v）を消せなかった"; exit 1; }
  docker rmi "$img" >/dev/null 2>&1
  echo "○ 消した"
  exit 0
fi
[ "${1:-}" = "" ] || { echo "使い方: bash ssd.sh / bash ssd.sh modosu / bash ssd.sh katazuke"; exit 2; }

declare -a RESULTS=()
NG=0
step() {
  local n="$1"; shift
  echo; echo "==================== $n"
  if "$@"; then RESULTS+=("OK  $n"); else RESULTS+=("NG  $n"); NG=1; fi
}
APT="sudo DEBIAN_FRONTEND=noninteractive NEEDRESTART_MODE=a apt-get"

need_ssd
echo "作業用SSD: $SSD（暗号化されている）"
docker info >/dev/null 2>&1 || { echo "× docker が動いていない。"; exit 1; }
sudo -v || { echo "× sudo のパスワードが通らなかった。"; exit 1; }

s_folders() {
  [ -w "$SSD" ] || sudo chown "$(id -u):$(id -g)" "$SSD" || return 1
  mkdir -p "$SSD/生データ" "$SSD/研究/練習" "$SSD/記録/設定" "$SSD/記録/codex" "$SSD/記録/tmp" || return 1
  [ -e "$SSD/生データ/ためし.csv" ] || printf 'id,atai\n1,10\n2,20\n' >"$SSD/生データ/ためし.csv"
  [ -e "$SSD/研究/AGENTS.md" ] || cp "$PROG/renshu/AGENTS.md" "$SSD/研究/AGENTS.md" || return 1
  [ -e "$SSD/研究/練習/01_shukei.R" ] ||
    cp "$PROG/renshu/01_shukei.R" "$PROG/renshu/shijisho.md" "$SSD/研究/練習/" || return 1
  Rscript "$PROG/renshu/kotae.R" tsukuru "$SSD/研究/練習/data.csv" || return 1
  cat >"$SSD/記録/codex/config.toml" <<EOF
# Codex CLI の設定（ssd.sh が作る）
model = "$MODEL"
model_provider = "ollama"
model_context_window = $CTX
approval_policy = "never"          # 断られた操作を「許可しますか」と聞かない（そのまま失敗させる）
default_permissions = "kenkyu"     # 下の [permissions.kenkyu]
web_search = "disabled"
check_for_update_on_startup = false

[analytics]
enabled = false

[feedback]
enabled = false

[permissions.kenkyu]
description = "研究のフォルダと、SSDの一時フォルダにだけ書ける。ネットは使えない"
extends = ":workspace"

[permissions.kenkyu.filesystem]
":slash_tmp" = "read"
"$SSD/生データ" = "read"

[permissions.kenkyu.network]
enabled = false

[projects."$SSD/研究"]
trust_level = "trusted"
EOF
  ls "$SSD"
}

s_bwrap() {   # Codex が「書いてよい場所」を守るのに使う部品
  $APT update -q && $APT install -y -q bubblewrap apparmor-profiles psmisc || return 1
  local p=/usr/share/apparmor/extra-profiles/bwrap-userns-restrict
  if [ -f "$p" ] && [ -d /etc/apparmor.d ]; then
    sudo install -m 0644 "$p" /etc/apparmor.d/bwrap-userns-restrict &&
      sudo apparmor_parser -r /etc/apparmor.d/bwrap-userns-restrict ||
      echo "（AppArmor の設定を読み込めなかった。下の確かめで判断する）"
  fi
  bwrap --unshare-user --unshare-net --ro-bind / / true && echo "部品が動いた"
}

s_codex() {
  local a w; a=$(uname -m); w="$PROG/bin/codex-$a-unknown-linux-musl"
  wget -q -O "$w.tar.gz" "https://github.com/openai/codex/releases/latest/download/codex-$a-unknown-linux-musl.tar.gz" &&
    tar xzf "$w.tar.gz" -C "$PROG/bin" && install -m 0755 "$w" "$PROG/bin/codex" || return 1
  set_env && "$PROG/bin/codex" --version
}

s_guard() {   # 研究には書けて、生データとホームには書けないことを実際に試す
  set_env && cd "$SSD/研究" || return 1
  local g="$SSD/生データ/ためし.csv" t="$HOME/kaku-tamesi.$$" before after
  local -a x=("$PROG/bin/codex" sandbox -P kenkyu --)
  before=$(cksum <"$g")
  "${x[@]}" bash -c 'echo ok > 練習/kaku-tamesi.txt' && [ -s 練習/kaku-tamesi.txt ] || { echo "「研究」に書けない"; return 1; }
  "${x[@]}" bash -c 'echo damepo >> "$1"' _ "$g" 2>/dev/null
  "${x[@]}" bash -c 'echo damepo > "$1"' _ "$t" 2>/dev/null
  after=$(cksum <"$g")
  [ "$before" = "$after" ] || { echo "「生データ」に書けてしまった"; return 1; }
  [ ! -e "$t" ] || { echo "ホームに書けてしまった（$t）"; return 1; }
  "${x[@]}" bash -c 'echo damepo > "$1"' _ "/tmp/kaku-tamesi.$$" 2>/dev/null
  [ ! -e "/tmp/kaku-tamesi.$$" ] || { echo "本体の /tmp に書けてしまった"; return 1; }
  "${x[@]}" Rscript -e 'cat("R も動く", sum(1:4), "\n")' || return 1
  echo "研究には書ける。生データと本体（ホーム・/tmp）には書けない。"
}

s_images() {
  local w=ghcr.io/open-webui/open-webui:main o=ollama/ollama:latest
  docker pull "$w" && docker tag "$w" "$IMG_W" && docker pull "$o" && docker tag "$o" "$IMG_O"
}

s_webui() {
  local d="$SSD/記録/open-webui" src=$CW v m img key n1 n2
  if [ -f "$d/.utsushita" ] && [ -s "$SSD/記録/設定/webui.env" ] && [ -s "$PROG/model-volume" ] &&
     [ -z "$(docker ps -aq -f "name=^($CW|$OLD)$")" ]; then echo "済んでいる（作り直す前のものは片づけ済み）"; return 0; fi
  if docker container inspect "$OLD" >/dev/null 2>&1; then src=$OLD
  elif ! docker container inspect "$CW" >/dev/null 2>&1; then echo "今の Open WebUI が見つからない"; return 1; fi
  m=$(docker container inspect -f '{{range .Mounts}}{{if eq .Destination "/root/.ollama"}}{{.Name}}{{end}}{{end}}' "$src")
  v=$(docker container inspect -f '{{range .Mounts}}{{if eq .Destination "/app/backend/data"}}{{.Name}}{{end}}{{end}}' "$src")
  img=$(docker container inspect -f '{{.Image}}' "$src")
  if [ -z "$m" ] || [ -z "$v" ]; then
    echo "今の Open WebUI の作りが思っていたものと違う（写真に撮る）"; docker container inspect -f '{{json .Mounts}}' "$src"; return 1
  fi
  echo "$m" >"$PROG/model-volume"
  if [ "$src" = "$CW" ]; then
    docker update --restart no "$CW" >/dev/null && docker stop -t 30 "$CW" >/dev/null || return 1
  fi
  if [ ! -f "$d/.utsushita" ] || [ -e "$PROG/modoshita" ]; then      # 前の形に戻して使ったあとは、写し直す
    [ ! -e "$d" ] || mv "$d" "$d.$(date +%H%M%S)" || return 1       # 前の写しは名前を変えて残す
    mkdir -p "$d" || return 1
    docker run --rm --entrypoint sh -v "$v":/from:ro --mount "type=bind,src=$d,dst=/to" "$img" \
      -c 'cp -a /from/. /to/' || return 1
    n1=$(docker run --rm --entrypoint sh -v "$v":/from:ro "$img" -c 'find /from -type f | wc -l')
    n2=$(docker run --rm --entrypoint sh --mount "type=bind,src=$d,dst=/to" "$img" -c 'find /to -type f | wc -l')
    echo "写したファイル: $n2 / $n1"
    [ "$n1" = "$n2" ] || return 1
    docker run --rm -i --entrypoint sh --mount "type=bind,src=$d,dst=/to" "$IMG_W" -c \
      'cp -rn /app/backend/data/cache /to/ 2>/dev/null; python3 - && touch /to/.utsushita' <<'PY' || return 1
import sqlite3
d = sqlite3.connect("/to/webui.db")
assert d.execute("pragma integrity_check").fetchone()[0] == "ok"
print("アカウント", d.execute("select count(*) from auth").fetchone()[0], "会話", d.execute("select count(*) from chat").fetchone()[0])
d.close()
PY
  else
    echo "写しは済んでいる"
  fi
  if [ ! -s "$SSD/記録/設定/webui.env" ]; then
    key=$(docker cp "$src":/app/backend/.webui_secret_key - 2>/dev/null | tar xO 2>/dev/null | tr -d '\n')
    [ -n "$key" ] || key=$(head -c 24 /dev/urandom | base64)
    (umask 077; echo "WEBUI_SECRET_KEY=$key" >"$SSD/記録/設定/webui.env")
  fi
  [ "$src" = "$OLD" ] || docker rename "$CW" "$OLD" || return 1
  [ ! -e "$PROG/modoshita" ] || mv "$PROG/modoshita" "$PROG/modoshita-zumi"
}

icon() {   # ファイル名 表示名 動かすもの 絵
  local a="$HOME/.local/share/applications" desk; desk=$(xdg-user-dir DESKTOP 2>/dev/null)
  mkdir -p "$a"
  printf '[Desktop Entry]\nType=Application\nName=%s\nExec=%s\nIcon=%s\nTerminal=true\nCategories=Development;\n' \
    "$2" "$3" "$4" >"$a/$1.desktop" || return 1
  if [ -d "$desk" ] && [ "$desk" != "$HOME" ]; then
    cp "$a/$1.desktop" "$desk/" && chmod +x "$desk/$1.desktop" || return 1
    gio set "$desk/$1.desktop" metadata::trusted true 2>/dev/null
  fi
  echo "$2"
}

s_icons() {
  icon sagyo-1 "1 作業を始める" "bash $PROG/hajimeru.sh" media-playback-start &&
  icon sagyo-2 "2 120bに作業させる（Codex）" "bash $PROG/codex.sh" utilities-terminal &&
  icon jupyterlab "JupyterLab（R・Python）" "bash $PROG/jupyter.sh" applications-science &&
  icon sagyo-3 "3 作業を終える" "bash $PROG/owaru.sh" media-eject &&
  icon sagyo-4 "4 跡を消す" "python3 $PROG/kesu.py" user-trash
}

step "1 SSDのフォルダと設定" s_folders
step "2 書いてよい場所を守る部品" s_bwrap
step "3 Codex CLI" s_codex
step "4 書いてよい場所の確かめ" s_guard
step "5 Open WebUI と Ollama の新しい版" s_images
if [ $NG = 0 ]; then
  step "6 Open WebUI の記録をSSDに写す" s_webui
  step "7 アイコン" s_icons
else
  RESULTS+=("--  6・7 は、上の NG が直るまで走らせない（今の Open WebUI はそのまま使える）")
fi
echo; echo "==================== 結果"; printf '%s\n' "${RESULTS[@]}"; echo
if [ $NG = 0 ]; then echo "全部 OK。LAN を抜いて無線を切り、デスクトップの「1 作業を始める」を押す。"
else echo "NG の所を写真に撮る。記録: $HOME/sagyo-setup.log"; fi
exit $NG
