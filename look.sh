#!/usr/bin/env bash
# 解析機に残っているかもしれない「使った跡」を見るだけのスクリプト。何も消さない・何も変えない。
# 使い方: bash look.sh    （結果は画面と ~/look-result.txt に出る）
set -u
OUT="$HOME/look-result.txt"
exec > >(tee "$OUT") 2>&1
C=open-webui
D=/app/backend/data
h() { echo; echo "=== $1"; }
cnt() { if [ -d "$1" ]; then find "$1" -type f 2>/dev/null | wc -l; else echo 0; fi; }

echo "見るだけ。何も消していない。$(date '+%Y-%m-%d %H:%M')"

h "1. ホームのデータらしいファイル（表・統計・文書。隠しフォルダと venvs は除く）"
find "$HOME" -path "$HOME/venvs" -prune -o -path '*/.*' -prune -o -type f \( \
  -iname '*.xlsx' -o -iname '*.xls' -o -iname '*.xlsm' -o -iname '*.csv' -o -iname '*.tsv' \
  -o -iname '*.sav' -o -iname '*.dta' -o -iname '*.sas7bdat' -o -iname '*.rds' -o -iname '*.rdata' -o -iname '*.rda' \
  -o -iname '*.ods' -o -iname '*.odt' -o -iname '*.docx' -o -iname '*.doc' -o -iname '*.pdf' -o -iname '*.ipynb' -o -iname '*.txt' \
  \) -printf '%TY-%Tm-%Td %TH:%TM  %p\n' 2>/dev/null | grep -v "$OUT" | sort | tail -n 40
echo "（40件まで。新しいものが下）"

h "2. ホームの主なフォルダの中のファイルの数"
for d in "$(xdg-user-dir DOWNLOAD 2>/dev/null)" "$(xdg-user-dir DESKTOP 2>/dev/null)" "$(xdg-user-dir DOCUMENTS 2>/dev/null)" \
         "$HOME/Downloads" "$HOME/ダウンロード" "$HOME/Desktop" "$HOME/デスクトップ" "$HOME/Documents" "$HOME/ドキュメント"; do
  [ -n "$d" ] && [ -d "$d" ] && echo "$(cnt "$d") 個  $d"
done | sort -u -k2

h "3. ゴミ箱"
echo "$(cnt "$HOME/.local/share/Trash/files") 個"
ls -1 "$HOME/.local/share/Trash/files" 2>/dev/null | head -n 20

h "4. LibreOffice の自動保存の控え・最近開いたファイル"
echo "控え: $(cnt "$HOME/.config/libreoffice/4/user/backup") 個"
ls -1 "$HOME/.config/libreoffice/4/user/backup" 2>/dev/null | head -n 20
echo "最近開いたファイル（名前だけ）:"
grep -o 'file://[^<"]*' "$HOME/.config/libreoffice/4/user/registrymodifications.xcu" 2>/dev/null | sort -u | head -n 20

h "5. 最近使ったファイルの一覧（デスクトップが覚えている名前）"
grep -o 'href="[^"]*"' "$HOME/.local/share/recently-used.xbel" 2>/dev/null | sed 's/^href="//; s/"$//' | sort -u | head -n 30

h "6. 縮小画像のキャッシュ"
echo "$(cnt "$HOME/.cache/thumbnails") 個"

h "7. R・Python・ターミナルの履歴（中身は出さない）"
for f in .Rhistory .RData .python_history .bash_history; do
  [ -e "$HOME/$f" ] && echo "ある: ~/$f ($(wc -l < "$HOME/$f" 2>/dev/null) 行)" || echo "ない: ~/$f"
done
if grep -q ATARASHII "$HOME/.bash_history" 2>/dev/null; then
  echo "ターミナルの履歴に、パスワード再設定の例の言葉が残っている"
else
  echo "ターミナルの履歴に、パスワード再設定の例の言葉は無い（今開いている窓の分は、閉じたときに書かれる）"
fi

h "8. つないでいる USB の記録装置（SSD など）"
ls -1 "/media/$USER" 2>/dev/null || echo "なし"

h "9. Open WebUI の中（コンテナ）"
docker exec "$C" sh -c "
  echo 添付ファイル: \$(ls $D/uploads 2>/dev/null | wc -l) 個
  echo キャッシュ: \$(find $D/cache -type f 2>/dev/null | wc -l) 個
  find $D/cache -maxdepth 2 2>/dev/null | head -n 15
  echo 一時フォルダ: \$(find /tmp -type f 2>/dev/null | wc -l) 個
  find /tmp -type f 2>/dev/null | head -n 15
  ls /root/.ollama/history >/dev/null 2>&1 && echo Ollama の履歴: ある || echo Ollama の履歴: ない
" 2>&1 || echo "Open WebUI が動いていない（docker start open-webui で起こしてから、もう一度）"

h "10. Open WebUI の動作の記録（Docker のログ）"
L=$(docker logs "$C" 2>&1 | wc -l)
echo "全部で $L 行"
echo "ファイルの名前が出ていそうな行:"
docker logs "$C" 2>&1 | grep -iE '\.(xlsx|xls|csv|tsv|sav|dta|pdf|docx|txt)\b|uploads/' | tail -n 15 | cut -c1-200

echo
echo "おわり。結果は $OUT にも保存した（この中にもファイルの名前が入る）。"
