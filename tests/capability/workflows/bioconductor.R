# Bioconductor: sequences and a differential expression analysis.
library(Biostrings)
stopifnot(as.character(reverseComplement(DNAString("ACGTTG"))) == "CAACGT")
suppressPackageStartupMessages(library(DESeq2))
dds <- DESeq(makeExampleDESeqDataSet(n = 500, m = 6), quiet = TRUE)
stopifnot(nrow(results(dds)) == 500)
cat("Bioconductor", as.character(BiocManager::version()), ": Biostrings and DESeq2 ran\n")
