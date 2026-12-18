#!/usr/bin/env bash
# 解析機（Ubuntu 24.04 / ARM64）の追加: JupyterLab で R、VS Code、Positron。dgx.sh のあとに走らせる。
# 使い方:  bash dgx2.sh   （途中で sudo のパスワードを1回聞かれる。10〜20分）
# RStudio Server には ARM64 版の公式配布が無い（2026.12.0 時点）ため、その代わり。

set -u
LOG="$HOME/dgx-setup2.log"
exec > >(tee -a "$LOG") 2>&1
declare -a RESULTS=()
step() { local name="$1"; shift; echo; echo "==================== $name ===================="
  if "$@"; then RESULTS+=("OK  $name"); else RESULTS+=("NG  $name"); fi; }
APT="sudo DEBIAN_FRONTEND=noninteractive NEEDRESTART_MODE=a apt-get"
VENV="$HOME/venvs/analysis"
DESK="$(xdg-user-dir DESKTOP 2>/dev/null || echo "$HOME/Desktop")"

echo "開始: $(date)  機種: $(uname -m)"
sudo -v || { echo "sudo のパスワードが通らなかったので止める"; exit 1; }
( while true; do sudo -n true; sleep 50; kill -0 "$$" 2>/dev/null || exit; done ) 2>/dev/null &

# 1. R の追加パッケージ（Jupyter・VS Code から R を使うための部品など）
s_rpkgs() {
  local f; f=$(mktemp --suffix=.R)
  cat > "$f" <<'EOF'
options(HTTPUserAgent = sprintf("R/%s R (%s)", getRversion(),
        paste(getRversion(), R.version["platform"], R.version["arch"], R.version["os"])), Ncpus = 16)
need <- c("IRkernel", "languageserver")          # 要るもの
want <- c("httpgd", "epiR")                      # あれば便利なもの（epitools は CRAN の配布が止まっていて入らない）
for (r in list(c(P3M = "https://p3m.dev/cran/__linux__/noble/latest"), c(CRAN = "https://cloud.r-project.org"))) {
  todo <- setdiff(c(need, want), rownames(installed.packages()))
  if (length(todo)) install.packages(todo, repos = r)
}
miss <- setdiff(c(need, want), rownames(installed.packages()))
if (length(miss)) message("入らなかったパッケージ: ", paste(miss, collapse = " "))
quit(status = as.integer(any(need %in% miss)))
EOF
  sudo Rscript "$f"
}

# 2. JupyterLab に R をつなぎ、起動のアイコンを作る（ブラウザで http://localhost:8888 が開く）
s_jupyter() {
  $APT install -y libzmq5 || return 1                     # R と Jupyter をつなぐ部品（pbdZMQ）が使う
  PATH="$VENV/bin:$PATH" Rscript -e 'IRkernel::installspec(name = "ir", displayname = "R")' || return 1
  "$VENV/bin/jupyter" kernelspec list | grep -q '^ *ir ' || { echo "R のカーネルが登録されていない"; return 1; }
  mkdir -p "$HOME/.local/share/applications"
  cat > "$HOME/.local/share/applications/jupyterlab.desktop" <<EOF
[Desktop Entry]
Type=Application
Name=JupyterLab（R・Python）
Comment=ブラウザで JupyterLab を開く。使い終わったら黒い窓を閉じる
Exec=$VENV/bin/jupyter lab --ip=127.0.0.1 --notebook-dir=$HOME
Icon=applications-science
Terminal=true
Categories=Development;
EOF
  if [ -d "$DESK" ]; then
    cp "$HOME/.local/share/applications/jupyterlab.desktop" "$DESK/" && chmod +x "$DESK/jupyterlab.desktop"
    gio set "$DESK/jupyterlab.desktop" metadata::trusted true 2>/dev/null
  fi
  "$VENV/bin/jupyter" kernelspec list
}

# 3. VS Code（公式の ARM64 版）と、R・Python・Jupyter の拡張
s_vscode() {
  command -v code >/dev/null || {
  wget -qO /tmp/code.deb "https://code.visualstudio.com/sha/download?build=stable&os=linux-deb-arm64" &&
  $APT install -y /tmp/code.deb; } &&
  code --install-extension REditorSupport.r --install-extension ms-python.python --install-extension ms-toolsai.jupyter &&
  code --version | head -1
}

# 4. Positron（Posit の新しいエディタ。RStudio に近い。公式の ARM64 版）
s_positron() {
  local url
  if dpkg -l | grep -qi '^ii *positron'; then dpkg -l | grep -i positron | awk '{print $2, $3}'; return 0; fi
  url=$(wget -qO- -U "Mozilla/5.0" https://positron.posit.co/download.html |
        grep -oE 'https://cdn\.posit\.co/positron/releases/deb/arm64/Positron-[0-9.-]+-arm64\.deb' | head -1)
  [ -z "$url" ] && url="https://cdn.posit.co/positron/releases/deb/arm64/Positron-2026.12.0-353-arm64.deb"
  echo "入手元: $url"
  wget -qO /tmp/positron.deb "$url" && $APT install -y /tmp/positron.deb && dpkg -l | grep -i positron | awk '{print $2, $3}'
}

step "1 R の追加パッケージ"        s_rpkgs
step "2 JupyterLab で R"          s_jupyter
step "3 VS Code"                  s_vscode
step "4 Positron"                 s_positron

echo; echo "==================== 結果 ===================="
printf '%s\n' "${RESULTS[@]}"
echo "Jupyter のカーネル: $("$VENV/bin/jupyter" kernelspec list 2>/dev/null | awk 'NR>1{print $1}' | tr '\n' ' ')"
echo "VS Code:  $(code --version 2>/dev/null | head -1 || echo 入っていない)"
echo "Positron: $(dpkg -l 2>/dev/null | grep -i positron | awk '{print $3}')"
echo "終了: $(date)   記録: $LOG"
echo "使い方: 左下の「アプリを表示」から JupyterLab / Visual Studio Code / Positron を選ぶ"
