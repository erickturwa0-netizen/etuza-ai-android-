# PdfBox-Android treats JP2Android as an optional JPEG2000 codec.
# PDFBox logs and skips JPX images when that optional codec is not installed.
-dontwarn com.gemalto.jp2.**
-dontwarn com.tom_roush.pdfbox.filter.JPXFilter
