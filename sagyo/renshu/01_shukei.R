# 夜勤と高血圧の集計（練習用。わざと間違いを入れてある）
d <- read.csv("練習/data.csv")

shukei <- function(x) {
  ninzu <- tapply(x$kouketsuatsu, x$yakin, length)
  hai   <- tapply(x$kouketsuatsu, x$yakin, sum)
  data.frame(yakin = names(ninzu), ninzu = as.vector(ninzu),
             kouketsuatsu = as.vector(hai), wariai = round(100 * as.vector(hai / ninzu), 1))
}

cat("== 全体\n")
print(shukei(d))
for (g in sort(unique(d$nendai))) {
  cat("==", g, "代\n")
  print(shukei(d[d$nenndai == g, ]))
}
