#!/usr/bin/env bash
# 目印の言葉が本体に残っていないか探す（見るだけ）。作業用SSDを抜いて、「跡を消す」のあとに使う。
# 使い方: bash ~/sagyo/sagasu.sh   （目印は聞かれてから打つ。コマンドの行に書くと履歴に残る）
. "$HOME/sagyo/common.sh"
find_ssd; [ $? -eq 1 ] || dame "作業用SSDがつながっている。「作業を終える」で外してから。"
read -r -s -p "目印の言葉（画面には出ない）: " m; echo
[ "${#m}" -ge 6 ] || dame "目印は6文字以上にする（短いと、関係の無いものに当たる）。"
echo "探している（数分）。sudo のパスワードを聞かれることがある。"
read -r -a DIRS <<<"${SAGASU_DIRS:-/home /tmp /var/tmp /var/crash /var/log /var/lib/docker /var/lib/containerd /root}"
L=$(mktemp -p /dev/shm); P=$(mktemp -p /dev/shm); trap 'rm -f "$L" "$P"' EXIT
printf '%s\n' "$m" >"$P"
sudo find "${DIRS[@]}" -type f ! -size +2G -print0 2>/dev/null | sudo xargs -0 -r grep -lsaF -f "$P" 2>/dev/null >"$L"
n=$(wc -l <"$L")
echo; echo "目印が見つかったファイル: $n 件"; head -40 "$L"
[ "$n" -eq 0 ] && echo "○ 本体には残っていない（2GB以上のファイルと、xlsx など圧縮されたファイルの中は見ていない）"
[ "$n" -eq 0 ]; owari $?
