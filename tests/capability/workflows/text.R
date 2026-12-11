# Text: PDF text extraction, OCR of a rendered image, tokenisation.
pdf("words.pdf"); plot.new(); text(0.5, 0.5, "capability probe", cex = 3); dev.off()
stopifnot(grepl("capability probe", pdftools::pdf_text("words.pdf")))

img <- magick::image_annotate(magick::image_blank(800, 200, "white"), "Hello OCR", size = 80, location = "+50+50")
stopifnot(grepl("Hello", tesseract::ocr(img)))

tokens <- tidytext::unnest_tokens(data.frame(text = "The quick brown fox"), word, text)
stopifnot(nrow(tokens) == 4)
stopifnot(quanteda::ntoken(quanteda::tokens("one two three")) == 3)
cat("PDF text, OCR and tokenisers work\n")
