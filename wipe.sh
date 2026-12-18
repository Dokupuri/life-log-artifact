#!/usr/bin/env bash
# Open WebUI の中の「使った跡」を消すスクリプト。使い方: bash wipe.sh
# 消す: 会話・添付ファイル・取り出した文字（検索用のデータ）・ナレッジ・ノート・メモリ・フォルダ・タグ・評価、
#       パスワード再設定のときに作った複製 webui.db.bak
# 残す: アカウント・設定・モデル（gpt-oss など）
# 消したものは戻せない。
set -u
C=open-webui
D=/app/backend/data

echo "Open WebUI の会話・添付ファイルなどを全部消す。アカウントと設定とモデルは残る。戻せない。"
read -r -p "消すなら yes と打って Enter: " ans
[ "$ans" = "yes" ] || { echo "やめた（何も消していない）"; exit 0; }

echo "--- 消す前"
docker exec "$C" sh -c "ls $D/uploads 2>/dev/null | wc -l | sed 's/^/添付ファイル: /'; du -sh $D/vector_db 2>/dev/null | sed 's/^/検索用のデータ: /'"

docker exec -i "$C" python3 - <<'EOF'
import sqlite3
db = sqlite3.connect('/app/backend/data/webui.db')
have = {r[0] for r in db.execute("select name from sqlite_master where type='table'")}
targets = ["chat", "chatidtag", "tag", "file", "knowledge", "knowledge_file", "document", "memory",
           "note", "folder", "feedback", "message", "message_reaction", "channel", "channel_member", "chat_message"]
for t in targets:
    if t in have:
        n = db.execute(f'select count(*) from "{t}"').fetchone()[0]
        db.execute(f'delete from "{t}"')
        print(f"消した: {t} {n} 件")
db.commit()
db.execute("vacuum")   # 消した行がファイルの中に残らないよう詰め直す
db.execute("pragma wal_checkpoint(TRUNCATE)")   # 控えのファイル（webui.db-wal）を書き戻して空にする
db.close()
print("データベースを詰め直した")
EOF

docker exec "$C" sh -c "rm -rf $D/uploads/* $D/vector_db/* $D/webui.db.bak; echo 添付ファイル・検索用のデータ・複製を消した"
docker restart "$C" >/dev/null && echo "Open WebUI を再起動した（1〜2分で開けるようになる）"

sleep 20
docker exec -i "$C" python3 - <<'EOF'
import sqlite3, os
db = sqlite3.connect('/app/backend/data/webui.db')
print("控えのファイルを空にした:", db.execute("pragma wal_checkpoint(TRUNCATE)").fetchone())
w = '/app/backend/data/webui.db-wal'
print("webui.db-wal の大きさ:", os.path.getsize(w) if os.path.exists(w) else "無い", "バイト")
for t in ["chat", "chat_message", "file", "knowledge", "note", "memory"]:
    try:
        n = db.execute('select count(*) from "%s"' % t).fetchone()[0]
        print("残り:", t, n, "件")
    except Exception:
        pass
EOF

echo "--- 消したあと"
docker exec "$C" sh -c "ls $D/uploads 2>/dev/null | wc -l | sed 's/^/添付ファイル: /'; ls $D"
echo "残り: Firefox の履歴・キャッシュは Firefox で Ctrl+Shift+Delete →「すべての履歴」で消す。"
echo "      LibreOffice などに貼って保存したファイルがあれば、それも消す。"
