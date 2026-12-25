#!/usr/bin/env bash
# JupyterLab（R・Python）。作業用SSDがあれば、保存先も記録もSSDにする。
. "$HOME/sagyo/common.sh"
if find_ssd; then
  set_env || dame "SSDに書けない。"
  dir="$SSD/研究"; echo "保存先: 作業用SSDの「研究」"
else
  dir="$HOME"; echo "！ 作業用SSDが無いので、本体に保存される。生データは使わない。"
fi
echo "使い終わったら、この黒い窓を閉じる。"
exec "${JUPYTER:-$HOME/venvs/analysis/bin/jupyter}" lab --ip=127.0.0.1 --notebook-dir="$dir"
