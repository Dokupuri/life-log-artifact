#!/usr/bin/env bash
# 解析機（Ubuntu 24.04 / ARM64）に R・RStudio Server・Python の解析環境を入れるスクリプト。
# 使い方:  bash dgx.sh
# 途中で sudo のパスワードを1回聞かれる。全体で30分〜1時間ほどかかる（R のパッケージの組み立てが長い）。
# 記録は ~/dgx-setup.log に残る。1つの段階が失敗しても、次の段階に進む。最後に結果の一覧を出す。

set -u
LOG="$HOME/dgx-setup.log"
exec > >(tee -a "$LOG") 2>&1

declare -a RESULTS=()
step() {  # step "名前" コマンド...
  local name="$1"; shift
  echo; echo "==================== $name ===================="
  if "$@"; then RESULTS+=("OK  $name"); else RESULTS+=("NG  $name"); fi
}

APT="sudo DEBIAN_FRONTEND=noninteractive NEEDRESTART_MODE=a apt-get"

echo "開始: $(date)  機種: $(uname -m)  OS: $(. /etc/os-release; echo "$PRETTY_NAME")"

# sudo のパスワードを最初に1回だけ聞き、終わるまで有効にしておく
sudo -v || { echo "sudo のパスワードが通らなかったので止める"; exit 1; }
( while true; do sudo -n true; sleep 50; kill -0 "$$" 2>/dev/null || exit; done ) 2>/dev/null &

# 1. Open WebUI を電源を入れたら自動で起動させる
s_webui() { docker update --restart unless-stopped open-webui >/dev/null && docker start open-webui >/dev/null; }

# 2. 組み立てに要るライブラリと日本語フォント
s_deps() {
  $APT update && $APT install -y --no-install-recommends \
    build-essential gfortran cmake pkg-config wget ca-certificates software-properties-common dirmngr \
    libcurl4-openssl-dev libssl-dev libxml2-dev libicu-dev zlib1g-dev \
    libfontconfig1-dev libfreetype6-dev libharfbuzz-dev libfribidi-dev libcairo2-dev \
    libpng-dev libtiff5-dev libjpeg-dev libwebp-dev libnlopt-dev \
    pandoc fonts-noto-cjk
}

# 3. R（CRAN の公式の入手元。ARM64 版が無ければ Ubuntu 標準の R が入る）
s_r() {
  wget -qO- https://cloud.r-project.org/bin/linux/ubuntu/marutter_pubkey.asc | sudo tee /etc/apt/trusted.gpg.d/cran_ubuntu_key.asc >/dev/null &&
  sudo add-apt-repository -y "deb https://cloud.r-project.org/bin/linux/ubuntu $(lsb_release -cs)-cran40/" &&
  $APT update && $APT install -y --no-install-recommends r-base r-base-dev &&
  R --version | head -1
}

# 4. R のパッケージ（全員が使える場所に入れる）
s_rpkgs() {
  local f; f=$(mktemp --suffix=.R)
  cat > "$f" <<'EOF'
options(HTTPUserAgent = sprintf("R/%s R (%s)", getRversion(),
        paste(getRversion(), R.version["platform"], R.version["arch"], R.version["os"])),
        Ncpus = 16)
pkgs <- c(
  # 孤食解析で使ったもの
  "tidyverse", "summarytools", "broom", "sandwich", "haven", "readxl", "here", "renv",
  "rmarkdown", "knitr", "data.table",
  # よく使うもの（表・回帰・欠測・調査データ・出力）
  "gtsummary", "tableone", "lmtest", "car", "lme4", "geepack", "survey", "mice", "emmeans",
  "MatchIt", "epitools", "janitor", "skimr", "patchwork",
  "writexl", "openxlsx", "flextable", "officer"
)
repos_try <- list(c(P3M = "https://p3m.dev/cran/__linux__/noble/latest"),
                  c(CRAN = "https://cloud.r-project.org"))
for (r in repos_try) {
  todo <- setdiff(pkgs, rownames(installed.packages()))
  if (length(todo) == 0) break
  message("入れる: ", paste(todo, collapse = " "), "  入手元: ", r)
  install.packages(todo, repos = r)
}
miss <- setdiff(pkgs, rownames(installed.packages()))
if (length(miss)) { message("入らなかったパッケージ: ", paste(miss, collapse = " ")); quit(status = 1) }
message("R のパッケージはすべて入った（", length(pkgs), " 個と、その依存）")
EOF
  sudo Rscript "$f"
}

# 5. RStudio Server（ブラウザで http://localhost:8787 を開いて使う）
s_rstudio() {
  local url
  url=$(wget -qO- -U "Mozilla/5.0" https://posit.co/download/rstudio-server/ |
        grep -oE 'https://download2\.rstudio\.org/server/[a-z]+/arm64/rstudio-server-[0-9][0-9.+-]*-arm64\.deb' | head -1)
  if [ -z "$url" ]; then echo "ARM64 版の RStudio Server の配布ファイルが見つからなかった"; return 1; fi
  echo "入手元: $url"
  wget -qO /tmp/rstudio-server.deb "$url" && $APT install -y /tmp/rstudio-server.deb &&
  sudo systemctl enable --now rstudio-server && systemctl is-active rstudio-server
}

# 6. Python の解析環境（~/venvs/analysis）
s_python() {
  $APT install -y python3-venv python3-pip &&
  python3 -m venv "$HOME/venvs/analysis" &&
  "$HOME/venvs/analysis/bin/pip" install --upgrade pip &&
  "$HOME/venvs/analysis/bin/pip" install pandas numpy scipy matplotlib seaborn statsmodels \
      scikit-learn openpyxl pyreadstat jupyterlab
}

# 7. OS の更新（最後に。終わったら再起動する）
s_upgrade() { $APT upgrade -y; }

step "1 Open WebUI の自動起動"        s_webui
step "2 組み立て用ライブラリ・日本語フォント" s_deps
step "3 R"                             s_r
step "4 R のパッケージ"                 s_rpkgs
step "5 RStudio Server"                s_rstudio
step "6 Python の解析環境"              s_python
step "7 OS の更新"                     s_upgrade

echo; echo "==================== 結果 ===================="
printf '%s\n' "${RESULTS[@]}"
echo "R:        $(R --version 2>/dev/null | head -1)"
echo "RStudio:  $(rstudio-server version 2>/dev/null || echo 入っていない)"
echo "Python:   $("$HOME/venvs/analysis/bin/python" --version 2>/dev/null || echo 入っていない)"
echo "WebUI:    自動起動の設定 = $(docker inspect -f '{{.HostConfig.RestartPolicy.Name}}' open-webui 2>/dev/null)"
[ -f /var/run/reboot-required ] && echo "再起動が必要: sudo reboot"
echo "終了: $(date)   記録: $LOG"
