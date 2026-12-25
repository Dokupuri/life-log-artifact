# 共通の部品（ほかのスクリプトから読み込む）
set -u
LABEL=SAGYO                       # 作業用SSDの名前
PROG="$HOME/sagyo"                # プログラムの置き場所（本体。データは置かない）
CW=open-webui                     # Open WebUI のコンテナの名前
CO=ollama                         # Ollama（120b を動かす部分）のコンテナの名前
OLD=open-webui-mae                # 作り直す前の Open WebUI（戻すときに使う）
IMG_W=sagyo/open-webui:now
IMG_O=sagyo/ollama:now
CTX=65536                         # 一度に読める量（トークン）
MODEL=gpt-oss:120b

owari() { echo; read -r -p "Enter を押すと閉じる " _ || true; exit "${1:-0}"; }
dame()  { echo; echo "× $*"; owari 1; }

# 作業用SSDを探す。見つかれば SSD（場所）・DEV・PART・DISK を入れて 0、無ければ 1、暗号化されていなければ 2、開いていなければ 3
find_ssd() {
  local out rc
  out=$(lsblk -J -p -o NAME,TYPE,LABEL,FSTYPE,MOUNTPOINT | python3 -c '
import json, sys
label = sys.argv[1]
def walk(n, parents):
    if n.get("label") == label:
        yield n, parents
    for c in n.get("children") or []:
        yield from walk(c, parents + [n])
hit = [h for d in json.load(sys.stdin)["blockdevices"] for h in walk(d, [])]
if not hit: sys.exit(1)
n, ps = hit[0]
if n["type"] != "crypt": sys.exit(2)
if not n.get("mountpoint"): sys.exit(3)
print(n["mountpoint"]); print(n["name"]); print(ps[-1]["name"]); print(ps[0]["name"])
' "$LABEL"); rc=$?
  [ $rc -eq 0 ] || return $rc
  { read -r SSD; read -r DEV; read -r PART; read -r DISK; } <<<"$out"
}

need_ssd() {
  find_ssd
  case $? in
    0) ;;
    2) dame "「$LABEL」という名前のSSDはあるが、暗号化されていない。手順書の「SSDを暗号化する」からやり直す。" ;;
    3) dame "作業用SSDはつながっているが、開いていない。ファイルの一覧で「$LABEL」を押して開いてから、もう一度。" ;;
    *) dame "作業用SSD（$LABEL）が見つからない。つないで、パスワードを入れてから、もう一度。" ;;
  esac
}

# 有線・無線のどれかがつながっていれば 0（つながっているものの名前を NETIF に入れる）
net_up() {
  local d n; NETIF=""
  for d in "${SYSNET:-/sys/class/net}"/*; do
    [ -e "$d/device" ] || continue
    n=$(cat "$d/carrier" 2>/dev/null) || continue
    [ "$n" = 1 ] && NETIF="$NETIF ${d##*/}"
  done
  [ -n "$NETIF" ]
}

# SSDの中で動かす道具のために、記録と一時ファイルの場所を全部SSDに向ける
set_env() {
  local k="$SSD/記録"
  mkdir -p "$k/codex" "$k/tmp" "$k/jupyter" "$k/ipython" || return 1
  export CODEX_HOME="$k/codex" TMPDIR="$k/tmp" R_HISTFILE="$k/Rhistory" IPYTHONDIR="$k/ipython"
  export PYTHON_HISTORY="$k/python_history" PYTHONDONTWRITEBYTECODE=1
  export JUPYTER_PATH="$HOME/.local/share/jupyter" JUPYTER_DATA_DIR="$k/jupyter/data"
  export JUPYTER_CONFIG_DIR="$k/jupyter/config" JUPYTER_RUNTIME_DIR="$k/jupyter/runtime"
}
