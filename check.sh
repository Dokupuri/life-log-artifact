#!/usr/bin/env bash
# 解析機の状態を見るだけのスクリプト（何も変えない）。使い方: bash check.sh
LOG="$HOME/dgx-setup.log"
echo "=== A. R のパッケージ: 失敗の記録（最後の25行）"
grep -n -E "入らなかった|non-zero exit status|^ERROR|ERROR:|cannot open URL|configuration failed|Error in" "$LOG" | tail -25
echo "=== B. 入っていないパッケージ"
Rscript -e 'p<-c("tidyverse","summarytools","broom","sandwich","haven","readxl","here","renv","rmarkdown","knitr","data.table","gtsummary","tableone","lmtest","car","lme4","geepack","survey","mice","emmeans","MatchIt","epitools","janitor","skimr","patchwork","writexl","openxlsx","flextable","officer");m<-setdiff(p,rownames(installed.packages()));cat("入っていない",length(m),"個:",m,"\n");cat("入っているパッケージの総数:",nrow(installed.packages()),"\n")'
echo "=== C. RStudio Server: 記録"
grep -n -E "ARM64|入手元|rstudio" "$LOG" | tail -5
echo "=== D. RStudio の配布ページにあるリンク（Ubuntu 用）"
wget -qO- -U "Mozilla/5.0" https://posit.co/download/rstudio-server/ | grep -oE 'https://download[0-9]*\.rstudio\.org/server/[a-z0-9]+/[a-z0-9]+/[^"<> ]+\.deb' | sort -u | head -10
echo "=== E. Open WebUI のコンテナの作り"
docker inspect -f 'Mounts={{range .Mounts}}[{{.Type}} {{.Name}} {{.Source}} -> {{.Destination}}] {{end}}
Ports={{json .HostConfig.PortBindings}}  Network={{.HostConfig.NetworkMode}}  Restart={{.HostConfig.RestartPolicy.Name}}
GPU={{json .HostConfig.DeviceRequests}}' open-webui
echo "docker の自動起動: $(systemctl is-enabled docker)"
echo "8080 を待ち受けている所: $(ss -ltnH 'sport = :8080' | awk '{print $4}' | tr '\n' ' ')"
echo "=== F. ディスクと SSD"
lsblk -o NAME,SIZE,FSTYPE,LABEL,MOUNTPOINT | grep -v loop
echo "=== G. Open WebUI に添付されたファイルの数"
docker exec open-webui sh -c 'ls /app/backend/data/uploads 2>/dev/null | wc -l'
