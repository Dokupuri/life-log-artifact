# 練習のデータを作る / 正しい答えを出す（人が使う）
#   Rscript ~/sagyo/renshu/kotae.R tsukuru <作る場所>
#   Rscript ~/sagyo/renshu/kotae.R kotae   <data.csv の場所>
a <- commandArgs(TRUE)
if (a[1] == "tsukuru") {
  set.seed(20261225)
  n <- 900
  nendai <- rep(c(20, 40, 60), each = n / 3)
  yakin  <- rbinom(n, 1, c(0.8, 0.5, 0.15)[match(nendai, c(20, 40, 60))])
  p      <- c(0.05, 0.18, 0.42)[match(nendai, c(20, 40, 60))] + 0.08 * yakin
  k      <- rbinom(n, 1, p)
  k[sample(n, 25)] <- NA
  write.csv(data.frame(id = 1:n, nendai, yakin, kouketsuatsu = k), a[2], row.names = FALSE)
  cat("練習のデータ（架空）を作った:", a[2], "\n")
} else {
  d <- subset(read.csv(a[2]), !is.na(kouketsuatsu))
  f <- function(x, nm) for (y in 0:1) { z <- x$kouketsuatsu[x$yakin == y]
    cat(sprintf("%s  夜勤%s  人数 %d  高血圧 %d  割合 %.1f%%\n", nm, c("なし", "あり")[y + 1], length(z), sum(z), 100 * mean(z))) }
  f(d, "全体"); for (g in c(20, 40, 60)) f(d[d$nendai == g, ], paste0(g, "代"))
}
