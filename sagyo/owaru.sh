#!/usr/bin/env bash
# 作業を終える: 120b と Open WebUI を止めて、作業用SSDを安全に取り出す。
. "$HOME/sagyo/common.sh"
echo "作業を終える"; echo
for c in "$CW" "$CO"; do
  if docker container inspect "$c" >/dev/null 2>&1; then docker stop -t 30 "$c" >/dev/null || dame "$c を止められなかった。"; fi
done
for _ in 1 2 3 4 5 6 7 8 9 10; do   # 入れ物が消えるのを待つ
  docker container inspect "$CW" >/dev/null 2>&1 || docker container inspect "$CO" >/dev/null 2>&1 || break; sleep 1
done
echo "○ 120b と Open WebUI を止めた"
find_ssd; r=$?
if [ $r -eq 1 ]; then echo "作業用SSDはつながっていない。"; owari 0; fi
[ $r -eq 0 ] || dame "作業用SSDの状態が分からない。ファイルの一覧から「取り出し」を押す。"
sync
if ! udisksctl unmount -b "$DEV"; then
  echo; echo "SSDをまだ使っているもの:"; fuser -vm "$SSD" 2>&1 | grep -v kernel
  dame "まだSSDを使っている。ターミナル・JupyterLab・Positron・ファイルの窓を閉じてから、もう一度。まだ抜かない。"
fi
udisksctl lock -b "$PART" || dame "SSDに鍵をかけられなかった。まだ抜かず、ファイルの一覧から「取り出し」を押す。"
udisksctl power-off -b "$DISK" || echo "（電源は切れなかったが、鍵はかかっている）"
echo; echo "○ SSDを抜いてよい。抜いたら「跡を消す」。"
owari 0
