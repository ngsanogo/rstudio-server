# Java from R through rJava.
library(rJava)
.jinit()
version <- .jcall("java/lang/System", "S", "getProperty", "java.version")
stopifnot(nzchar(version))
cat("rJava on Java", version, "\n")
