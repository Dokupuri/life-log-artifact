#!/usr/bin/env bash
# 120b に作業させる（Codex CLI）。書いてよいのは SSD の「研究」の中だけ。
. "$HOME/sagyo/common.sh"
need_ssd
curl -sf -m 5 http://127.0.0.1:11434/api/tags >/dev/null || dame "120b が動いていない。先に「作業を始める」。"
set_env || dame "SSDに書けない。"
[ -f "$CODEX_HOME/config.toml" ] || dame "Codex の設定がSSDに無い。ssd.sh をもう一度走らせる。"
cd "$SSD/研究" || dame "SSDに「研究」のフォルダが無い。"
echo "120b に作業させる（Codex CLI）"
echo "  書いてよい場所: $SSD/研究 だけ（「生データ」は読むだけ）"
echo "  終わるとき: /quit と打って Enter"
echo
"$PROG/bin/codex" "$@"
owari $?
