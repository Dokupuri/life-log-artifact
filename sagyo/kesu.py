#!/usr/bin/env python3
"""跡を消す: 本体に残った「使った跡」を探し、見せてから消し、もう一度数えて 0 件かを出す。
  python3 ~/sagyo/kesu.py        探す → yes で消す → 数え直す
  python3 ~/sagyo/kesu.py miru   見るだけ（LAN につなぐ前の確かめ）
決まった場所だけを見る。設定・アイコン・モデル・R のパッケージは消さない。消したものは戻せない。
"""
import glob, json, os, re, sqlite3, stat, subprocess, sys

HOME = os.path.realpath(os.path.expanduser("~"))
UID = os.getuid()
TMPS = os.environ.get("KESU_TMP", "/tmp:/var/tmp:/var/crash").split(":")
# ホームの中で見るファイルの種類（隠しフォルダと SKIP の中は見ない）
EXT = set("""xlsx xls xlsm ods csv tsv txt dat parquet feather arrow sav por dta sas7bdat xpt rds rdata rda
db sqlite sqlite3 duckdb json jsonl docx doc odt rtf pdf pptx ppt odp md html htm r rmd qmd py ipynb
png jpg jpeg svg tif tiff webp zip 7z gz tar bak""".split())
SKIP = {"venvs", "R", "sagyo", "snap"}
NAMES = {".RData", ".Rhistory", ".ipynb_checkpoints", ".python_history"}
H = lambda *p: os.path.join(HOME, *p)


def owari(code):
    try:
        input("\nEnter を押すと閉じる ")
    except EOFError:
        pass
    sys.exit(code)


def run(*cmd):
    try:
        return subprocess.run(cmd, capture_output=True, text=True, timeout=60)
    except (OSError, subprocess.TimeoutExpired):
        return None


def files_under(path):
    """path の中のふつうのファイル全部。リンクの先と、別のディスク（SSD など）には入らない。"""
    if os.path.islink(path) or os.path.isfile(path):
        return [path]
    if not os.path.isdir(path):
        return []
    dev, out = os.lstat(path).st_dev, []
    for d, dirs, fs in os.walk(path):
        dirs[:] = [x for x in dirs if not os.path.ismount(os.path.join(d, x))
                   and os.lstat(os.path.join(d, x)).st_dev == dev]
        out += [os.path.join(d, f) for f in fs]
        out += [os.path.join(d, x) for x in dirs if os.path.islink(os.path.join(d, x))]
    return out


def user_dirs():
    """ダウンロード・デスクトップなど。設定が無いとホームそのものが返るので、それは必ず除く。"""
    out = []
    for n in ("DOWNLOAD", "DESKTOP", "DOCUMENTS", "PICTURES", "VIDEOS", "MUSIC", "TEMPLATES", "PUBLICSHARE"):
        r = run("xdg-user-dir", n)
        p = os.path.realpath(r.stdout.strip()) if r and r.stdout.strip() else ""
        if p.startswith(HOME + os.sep) and os.path.isdir(p) and p not in out:
            if os.path.relpath(p, HOME).split(os.sep)[0] not in SKIP:
                out.append(p)
    return out


def home_files():
    out = []
    for p in user_dirs():
        out += [f for f in files_under(p) if not f.endswith(".desktop")]
    seen, dev = set(out), os.lstat(HOME).st_dev
    for d, dirs, fs in os.walk(HOME):
        top = d == HOME
        keep = []
        for x in dirs:
            p = os.path.join(d, x)
            if x in NAMES:
                out += [f for f in files_under(p) if f not in seen]
            elif not (x.startswith(".") or (top and x in SKIP) or os.path.islink(p) or os.lstat(p).st_dev != dev):
                keep.append(x)
        dirs[:] = keep
        for f in fs:
            p = os.path.join(d, f)
            if p in seen or f.endswith(".desktop"):
                continue
            if f in NAMES or (not f.startswith(".") and f.rsplit(".", 1)[-1].lower() in EXT and "." in f):
                out.append(p)
    return sorted(set(out))


def tmp_files():
    out = []
    for t in TMPS:
        for d, dirs, fs in os.walk(t):
            dirs[:] = [x for x in dirs if not os.path.ismount(os.path.join(d, x))]
            for f in fs:
                p = os.path.join(d, f)
                try:
                    s = os.lstat(p)
                except OSError:
                    continue
                if s.st_uid == UID and stat.S_ISREG(s.st_mode):
                    out.append(p)
    return out


def globs(*pats):
    out = []
    for p in pats:
        for g in glob.glob(H(p)):
            out += files_under(g)
    return sorted(set(out))


FF = ("snap/firefox/common/.mozilla/firefox/*/", ".mozilla/firefox/*/", ".config/mozilla/firefox/*/")
FF_FILES = ("formhistory.sqlite*", "sessionstore*", "cookies.sqlite*", "storage/default", "storage/temporary",
            "webappsstore.sqlite*", "favicons.sqlite*", "thumbnails", "datareporting", "saved-telemetry-pings", "crashes", "minidumps")
LO = H(".config/libreoffice/4/user/registrymodifications.xcu")


def places():
    return [p for f in FF for p in glob.glob(H(f + "places.sqlite"))]


# 履歴の表（ブックマークは foreign_count > 0 なので残す）
FF_TABLES = [("moz_places", " where foreign_count=0")] + [(t, "") for t in (
    "moz_historyvisits", "moz_inputhistory", "moz_annos", "moz_places_metadata",
    "moz_places_metadata_search_queries")]


def ff_tables(db):
    have = {r[0] for r in db.execute("select name from sqlite_master where type='table'")}
    return [t + w for t, w in FF_TABLES if t in have]


def ff_history():
    n = 0
    for p in places():
        db = sqlite3.connect(p, timeout=5)
        n += sum(db.execute("select count(*) from " + t).fetchone()[0] for t in ff_tables(db))
        db.close()
    return n


def ff_history_clear():
    for p in places():
        db = sqlite3.connect(p, timeout=5)
        for t in reversed(ff_tables(db)):
            db.execute("delete from " + t)
        db.commit()
        db.execute("vacuum")
        db.execute("pragma wal_checkpoint(TRUNCATE)")
        db.close()


LO_LINE = re.compile(r"Office\.Histories|file://")


def lo_history():
    try:
        with open(LO, encoding="utf-8") as f:
            return sum(1 for x in f if LO_LINE.search(x))
    except FileNotFoundError:
        return 0


def lo_history_clear():
    if not os.path.exists(LO):
        return
    with open(LO, encoding="utf-8") as f:
        keep = [x for x in f if not LO_LINE.search(x)]
    with open(LO, "w", encoding="utf-8") as f:
        f.writelines(keep)


EDITOR = [f".config/{a}/{b}" for a in ("Code", "Positron") for b in
          ("Backups", "logs", "User/History", "User/workspaceStorage", "User/globalStorage/state.vscdb*",
           "User/globalStorage/storage.json", "Cache", "CachedData", "Session Storage", "Local Storage", "WebStorage",
           "Service Worker")]

# 名前, ファイルを集める関数
CATS = [
    ("ホームのファイル（データ・文書・コード・画像）", home_files),
    ("ゴミ箱", lambda: globs(".local/share/Trash/*")),
    ("一時フォルダ（/tmp など）", tmp_files),
    ("R・Python・ターミナルの履歴", lambda: globs(".Rhistory", ".RData", ".python_history", ".bash_history", ".lesshst",
        ".viminfo", ".sqlite_history", ".duckdb_history", ".ipython/profile_*/history.sqlite*", ".wget-hsts")),
    ("JupyterLab の記録", lambda: globs(".local/share/jupyter/runtime", ".local/share/jupyter/*.db*",
        ".jupyter/lab/workspaces", ".local/share/jupyter/notebook_secret*")),
    ("VS Code・Positron の記録", lambda: globs(*EDITOR)),
    ("Codex の記録（SSDの外）", lambda: globs(".codex/*")),
    ("LibreOffice の控え", lambda: globs(".config/libreoffice/4/user/backup/*", ".config/libreoffice/4/user/store/*")),
    ("最近使ったファイル・縮小画像・検索の索引", lambda: globs(".local/share/recently-used.xbel*", ".cache/thumbnails/*",
        ".cache/tracker3/*", ".local/share/org.gnome.TextEditor/*", ".local/share/gnome-text-editor/*")),
    ("Firefox の記録・キャッシュ", lambda: globs(*[f + x for f in FF for x in FF_FILES],
        "snap/firefox/common/.cache/mozilla", ".cache/mozilla")),
]
# 名前, 数える関数, 消す関数（ファイルの中の一部だけを消すもの）
ROWS = [("Firefox の履歴（行）", ff_history, ff_history_clear),
        ("LibreOffice の「最近開いたファイル」（行）", lo_history, lo_history_clear)]


def old_webui():
    """作り直す前の Open WebUI が残っていれば、その名前"""
    out = []
    for cmd, pat in ((("docker", "ps", "-a", "--format", "{{.Names}}"), r"open-webui.*|ollama"),
                     (("docker", "volume", "ls", "--format", "{{.Name}}"), r"open-webui")):
        r = run(*cmd)
        if r is None or r.returncode:
            return ["（docker を見られなかった）"]
        out += [x for x in r.stdout.split() if re.fullmatch(pat, x)]
    return out


def outside_disks():
    """USB などでつないだ記録装置"""
    r = run("lsblk", "-J", "-o", "NAME,TYPE,TRAN,LABEL,SIZE,MOUNTPOINT")
    if r is None or r.returncode:
        return ["（つないでいる装置を調べられなかった）"]
    out = []
    for d in json.loads(r.stdout)["blockdevices"]:
        if d.get("tran") == "usb" or '"SAGYO"' in json.dumps(d):
            out.append(f'{d["name"]} {d.get("size", "")}')
    return out


def count(show):
    total, found = 0, []
    for name, fn in CATS:
        fs = fn()
        found.append(fs)
        total += len(fs)
        print(f"  {len(fs):6d}  {name}")
        if show:
            for f in fs[:show]:
                print("            " + f.replace(HOME, "~", 1))
            if len(fs) > show:
                print(f"            … ほか {len(fs) - show} 個")
    for name, fn, _ in ROWS:
        try:
            n = fn()
        except sqlite3.Error as e:
            n = 1
            name += f"（読めなかった: {e}）"
        total += n
        print(f"  {n:6d}  {name}")
    w = old_webui()
    total += len(w)
    print(f"  {len(w):6d}  作り直す前の Open WebUI など" + (": " + "、".join(w) if w else ""))
    return total, found, w


def main():
    miru = sys.argv[1:] == ["miru"]
    if sys.argv[1:] and not miru:
        print(__doc__)
        return owari(2)
    print("跡を" + ("見る（何も消さない）" if miru else "消す") + "\n")
    if HOME in ("/", "") or not os.path.isdir(HOME):
        print("× ホームの場所が分からないので止める。")
        return owari(1)
    if not miru:
        d = outside_disks()
        if d:
            print("× SSDやUSBがつながっているので、動かない: " + "、".join(d))
            print("  「作業を終える」で外して、抜いてから、もう一度。")
            return owari(1)
        busy = [n for p, n in (("soffice.bin", "LibreOffice"), ("firefox", "Firefox"), ("firefox-bin", "Firefox"),
                ("jupyter-lab", "JupyterLab"), ("code", "VS Code"), ("positron", "Positron"), ("codex", "Codex"),
                ("R", "R")) if (r := run("pgrep", "-u", str(UID), "-x", p)) and r.returncode == 0]
        if busy:
            print("× まだ開いているものがある: " + "、".join(sorted(set(busy))) + "\n  閉じてから、もう一度。")
            return owari(1)
    total, found, w = count(0 if miru else 15)
    if total == 0:
        print("\n○ 0 件。本体に使った跡は無い。")
        return owari(0)
    if miru:
        print(f"\n！ {total} 件ある。LAN につなぐ前に「跡を消す」。")
        return owari(1)
    if total > len(w):
        print("\n上のものを全部消す。戻せない。残したいファイルがあれば、ここでやめて、別の場所に移す。")
        if input("消すなら yes と打って Enter: ").strip() != "yes":
            print("やめた（何も消していない）")
            return owari(0)
        for (name, _), fs in zip(CATS, found):
            for f in fs:
                try:
                    os.unlink(f)
                except FileNotFoundError:
                    pass
                except OSError as e:
                    print(f"  消せなかった: {f}（{e.strerror}）")
        for name, _, clear in ROWS:
            try:
                clear()
            except (OSError, sqlite3.Error) as e:
                print(f"  消せなかった: {name}（{e}）")
        # 空になったフォルダの名前にも手がかりが残るので、空のものだけ片づける
        for base in user_dirs() + [H(".local/share/Trash/files")]:
            for d, _, _ in sorted(os.walk(base), reverse=True):
                if d != base and not os.path.islink(d):
                    try:
                        os.rmdir(d)
                    except OSError:
                        pass
        run("sync")
        print("\n--- 数え直し")
        total, _, w = count(5)
    if total == 0:
        print("\n○ 0 件。本体に使った跡は無い。")
        return owari(0)
    print(f"\n！ まだ {total} 件ある。上の一覧を写真に撮る。LAN にはつながない。")
    if w:
        print("  古い Open WebUI は、確かめが全部済んでから: bash ~/sagyo/ssd.sh katazuke")
    return owari(1)


if __name__ == "__main__":
    main()
