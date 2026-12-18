#!/usr/bin/env bash
# look.sh で見つかった「使った跡」を消すスクリプト。使い方: bash clean.sh
# 消す: ドキュメントの chat…txt、LibreOffice の自動保存の控えと「最近開いたファイル」、
#       デスクトップの「最近使ったファイル」の一覧、縮小画像、ターミナルの履歴のうち ATARASHII を含む行、
#       ~/look-result.txt、Open WebUI の動作の記録（Docker のログ。sudo のパスワードを聞かれる）
# 残す: ほかのファイル・設定・Open WebUI のアカウントとモデル。消したものは戻せない。
set -u
DOCS="$(xdg-user-dir DOCUMENTS 2>/dev/null)"; [ -d "$DOCS" ] || DOCS="$HOME/ドキュメント"
LO="$HOME/.config/libreoffice/4/user"
XB="$HOME/.local/share/recently-used.xbel"
C=open-webui
gc() { local n; n=$(grep -c "$@" 2>/dev/null); echo "${n:-0}"; }   # 合う行の数（ファイルが無ければ 0）

shopt -s nullglob
TXT=("$DOCS"/chat*txt*.txt)
shopt -u nullglob

echo "消すもの:"
for f in "${TXT[@]}"; do echo "  ファイル: $f"; done
echo "  LibreOffice の控え: $(ls "$LO/backup" 2>/dev/null | wc -l) 個"
echo "  LibreOffice の「最近開いたファイル」: $(gc -e 'Office.Histories' -e 'file:///media/' "$LO/registrymodifications.xcu") 行"
[ -e "$XB" ] && echo "  最近使ったファイルの一覧: $XB"
echo "  縮小画像: $(find "$HOME/.cache/thumbnails" -type f 2>/dev/null | wc -l) 個"
echo "  ターミナルの履歴の ATARASHII を含む行: $(gc ATARASHII "$HOME/.bash_history") 行"
[ -e "$HOME/look-result.txt" ] && echo "  look.sh の結果: $HOME/look-result.txt"
echo "  Open WebUI の動作の記録: $(docker logs "$C" 2>&1 | wc -l) 行"
echo
read -r -p "消すなら yes と打って Enter: " ans
[ "$ans" = "yes" ] || { echo "やめた（何も消していない）"; exit 0; }

for f in "${TXT[@]}"; do rm -f -- "$f" && echo "消した: $f"; done
rm -rf "$LO/backup/"* && echo "消した: LibreOffice の控え"
if pgrep -x soffice.bin >/dev/null; then
  echo "LibreOffice が開いているので「最近開いたファイル」は消していない。閉じてから、もう一度 bash clean.sh"
elif [ -e "$LO/registrymodifications.xcu" ]; then
  sed -i -e '/Office.Histories/d' -e '\#file:///media/#d' "$LO/registrymodifications.xcu" && echo "消した: LibreOffice の「最近開いたファイル」"
fi
rm -f "$XB" && echo "消した: 最近使ったファイルの一覧"
rm -rf "$HOME/.cache/thumbnails/"* && echo "消した: 縮小画像"
[ -e "$HOME/.bash_history" ] && sed -i '/ATARASHII/d' "$HOME/.bash_history" && echo "消した: ターミナルの履歴の ATARASHII を含む行"
rm -f "$HOME/look-result.txt" && echo "消した: look.sh の結果"
LP=$(docker inspect -f '{{.LogPath}}' "$C" 2>/dev/null)
if [ -n "$LP" ]; then
  sudo truncate -s 0 "$LP" && echo "消した: Open WebUI の動作の記録"
else
  echo "Open WebUI が見つからないので、動作の記録は消していない"
fi

echo
echo "--- 確かめ"
shopt -s nullglob; T2=("$DOCS"/chat*txt*.txt); shopt -u nullglob
echo "ドキュメントの chat…txt: ${#T2[@]} 個"
echo "LibreOffice の控え: $(ls "$LO/backup" 2>/dev/null | wc -l) 個"
echo "縮小画像: $(find "$HOME/.cache/thumbnails" -type f 2>/dev/null | wc -l) 個"
echo "ターミナルの履歴の ATARASHII: $(gc ATARASHII "$HOME/.bash_history") 行"
echo "Open WebUI の動作の記録: $(docker logs "$C" 2>&1 | wc -l) 行"
echo
echo "最後に、このターミナルで  history -c  と打ってから窓を閉じる（今の窓の履歴が書き足されないように）。"
