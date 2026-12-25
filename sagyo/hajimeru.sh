#!/usr/bin/env bash
# 作業を始める: 作業用SSDがあるときだけ、120b と Open WebUI を起動する。
. "$HOME/sagyo/common.sh"
echo "作業を始める"; echo
need_ssd
echo "○ 作業用SSD: $SSD"
if net_up; then
  echo "！ ネットにつながっている:$NETIF"
  echo "  生データを扱う日は、LANを抜き、無線を切ってから始める。"
  read -r -p "  生データを使わないので、このまま始めるなら yes と打って Enter: " a
  [ "$a" = yes ] || { echo "やめた。"; owari 0; }
else
  echo "○ ネットにはつながっていない"
fi
docker info >/dev/null 2>&1 || dame "docker が動いていない。本体を再起動してから、もう一度。"
D="$SSD/記録/open-webui"; ENVF="$SSD/記録/設定/webui.env"
[ -f "$D/webui.db" ] && [ -f "$ENVF" ] || dame "SSDの中に Open WebUI の記録が無い。先に ssd.sh を走らせる。"
VOL=$(cat "$PROG/model-volume" 2>/dev/null); [ -n "$VOL" ] || dame "モデルの場所が分からない。ssd.sh をもう一度走らせる。"

docker rm -f "$CW" "$CO" >/dev/null 2>&1
read -r -a GPU <<<"${GPU_ARGS---gpus all}"
# --add-host: Open WebUI は 120b のつなぎ先を自分の記録に保存している。どちらの書き方で保存されていても、この機械の中で通るようにする
# --rm: 止めると入れ物ごと消えるので、本体に動作の記録が残らない
docker run -d --rm --name "$CO" "${GPU[@]}" --tmpfs /tmp \
  -p 127.0.0.1:8080:8080 -p 127.0.0.1:11434:11434 \
  --add-host host.docker.internal:127.0.0.1 \
  -v "$VOL":/root/.ollama \
  -e OLLAMA_HOST=0.0.0.0:11434 -e OLLAMA_CONTEXT_LENGTH=$CTX -e OLLAMA_NUM_PARALLEL=1 \
  -e OLLAMA_NO_CLOUD=1 -e OLLAMA_KEEP_ALIVE=30m \
  "$IMG_O" >/dev/null || dame "Ollama（120b を動かす部分）を起動できなかった。上の英語の行を写真に撮る。"
docker run -d --rm --name "$CW" --network "container:$CO" --tmpfs /tmp --env-file "$ENVF" \
  --mount "type=bind,src=$D,dst=/app/backend/data" \
  -e OLLAMA_BASE_URL=http://localhost:11434 -e OFFLINE_MODE=true \
  "$IMG_W" >/dev/null || { docker rm -f "$CO" >/dev/null 2>&1; dame "Open WebUI を起動できなかった。上の英語の行を写真に撮る。"; }

echo -n "起動を待っている（1〜3分）"
for _ in $(seq "${WAIT:-90}"); do
  curl -sf -m 2 http://127.0.0.1:8080/health >/dev/null && { ok=1; break; }
  docker container inspect "$CW" >/dev/null 2>&1 || break
  echo -n .; sleep 2
done
echo
if [ "${ok:-0}" != 1 ]; then
  docker logs --tail 15 "$CW" 2>&1
  docker stop "$CW" "$CO" >/dev/null 2>&1
  dame "Open WebUI が起動しなかった。上の行を写真に撮る。"
fi
if curl -sf -m 5 http://127.0.0.1:11434/api/tags | grep -q "\"$MODEL\""; then echo "○ 120b が見えている"
else echo "！ 120b が見つからない（Open WebUI は開ける）"; fi
echo "○ Open WebUI: http://localhost:8080"
echo
echo "終わるときは「作業を終える」。"
[ -n "${NOFIREFOX:-}" ] || (setsid firefox --private-window http://localhost:8080 >/dev/null 2>&1 &)
owari 0
