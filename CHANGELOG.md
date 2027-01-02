# Changelog

## v0.5.0 (2027-01-02)

### Breaking changes

- **The types of HDU are not exported.** `Primary`, `Conform`, `Random`, `Image`, `Table`, `Bintable`, `ZImage`, `ZTable`, `IUEImage`, `A3DTable`, `Foreign`, and `Dump` are public, but not exported, since names such as `Random` and `Table` are also those of other packages (#243). Import those that are used, e.g., `using FITSFiles: Primary, Bintable`, or qualify them, e.g., `FITSFiles.Primary`.
- **`strict` has a new meaning.** The keyword `strict` of `parse`, `read`, and `fits` is removed, and `standard` replaces it. `strict` is now the name of the keyword `check` of `write`: write with `strict = false` what was written with `check = false`. Keywords that are not known are ignored, so `check = false` does nothing, and such a write is strict.
- **Files that CFITSIO does not open are errors** with `standard = :cfitsio`, the default, e.g., a mandatory keyword in lower case or out of place. Read them with `standard = :fitsv4` or `:lenient`.
- **Some scales and undefined values are no longer used** with `standard = :cfitsio`, so the values of the data differ: a `BSCALE`, `BZERO`, `BLANK`, `TSCALn`, `TZEROn`, or `TNULLn` of an image or a column that is a string, has a lower case keyword or exponent letter d, or is followed by a tab, and a `BLANK` or `TNULLn` such as `2.0`. There is a warning. `:lenient` uses them.
- **Some values have another element type.** Single-precision fields of a binary table with a `TZEROn` that is not 0, and some `Float32` parameters of random groups, are read as `Float64` or `ComplexF64` (#179).
- **Some records are read otherwise.** With `:cfitsio`, a record without a value indicator is commentary text. A `HIERARCH` keyword with other characters than `A-Z`, `0-9`, `-`, and `_` is a keyword. A mandatory keyword that is repeated has the value of its first card, and not of its last.
- **Writing is stricter.** For example, data of a binary table outside `TDMINn` and `TDMAXn`, a record that cannot be read, and a mandatory keyword that is repeated are errors, unless `strict = false`.

### Documentation and infrastructure

- The standards are described on a page of their own, which has the comparison with CFITSIO 4.8.0.
- Compat.jl is a dependency, for `public` with Julia 1.10.

### Added

- With `:cfitsio`, the default, a file that CFITSIO does not open is an error when it is read: mandatory keywords that are out of place or in lower case, `TFORMn` or `TBCOLn` in lower case, the `TTYPEn` of the compressed data or of the zeros of a compressed image in lower case, a tab after the number of a mandatory keyword, and a `NAXIS1` that is wider than the fields of a binary table. Read such a file with `standard = :fitsv4` or `:lenient`. These were read.
- With `:cfitsio`, which follows CFITSIO 4.8.0, a compressed image with a `ZDITHER0` that is not from 1 to 10000, or with an axis of no pixels whose tiles are of 1 pixel or less, is an error when it is read. These were read.
- With `:cfitsio`, a `TDISPn` that is narrower than the strings of its field is a warning, since CFITSIO cuts the strings to it. They are read whole.
- With `:cfitsio`, these headers are errors when they are read, as CFITSIO does not open them: a tab, with spaces after it, before the number of a mandatory keyword; a tab before the value of `SIMPLE`, `TFORMn`, or, of a compressed HDU, `ZCMPTYPE`, `ZQUANTIZ`, `ZCTYPn`, or `ZFORMn`; a `GCOUNT` of a table, a `TFIELDS` of a binary or compressed table, or an `XTENSION`, without a value or a value indicator; a blank `ZVAL1`; and, in the header of an array, a name of more than 8 characters with a character that is not printable ASCII. These were read.
- With `:cfitsio`, a warning says that CFITSIO reads other values: a `GCOUNT` or `PCOUNT` of random groups, or a `ZIMAGE`, in lower case, a tab before or after the value of `ZDITHER0`, and a tab before that of `ZIMAGE`, `ZTABLE`, or `GROUPS`.
- Of a `TFORMn`, `ZFORMn`, or `TBCOLn` that is repeated with another value, the copy that fits the rows of the table is read, if only one does, and otherwise the first, with a warning. The first was read.
- With `:fitsv4`, a keyword with a value that is repeated with another value is a warning, since its value is then indeterminate (Sect. 4.1.2.3). Writing it needs `strict = false`. One that is repeated with the same value is a warning too. Only repeated mandatory keywords were warned of.
- With `:fitsv4`, a record that is not of the standard, e.g., with a keyword in lower case or a number with a lower case exponent letter, is read as `:lenient` reads it, with a warning, and its value is used. So is a record whose equals sign is not followed by a space or is not in column 9, e.g., `NAXIS1  =4`, and a record of a mandatory or reserved keyword without a value indicator, e.g., `NAXIS1     4`. These were not read. The string of such a record is read without its quotes and comment, with `:lenient` too.
- With `:fitsv4`, there are warnings for more of what the Standard says shall, must, or should be: a name of `XTENSION` that is not registered; `BLOCKED` in a primary header; commentary that begins with a value indicator; no space before the slash of a comment; keywords of fields beyond `TFIELDS`, and limits of fields whose values are not numbers; `TIMESYS`, and the keywords that `TREFPOS` calls for; the parameters of compressions, the type of `COMPRESSED_DATA`, `ZPCOUNT`, and `ZTHEAP`; real numbers of an ASCII table without a decimal point; offsets of empty arrays; fields without a name, or with a name of other characters than letters, digits, and underscores; `BSCALE` and `BZERO` of floating-point data; `CHECKSUM` or `DATASUM` in only some of the HDUs; a `ZCTYPn` of `GZIP_2`, which shuffles bytes, of a logical, bit, or character column; a badly formed date of another keyword that begins with `DATE`; a `ZTENSION` other than `IMAGE` or `IUEIMAGE`, and `ZSIMPLE = F`; and wrong checksums, which are verified without `checksum = true`.
- With `:cfitsio` and `:fitsv4`, a mandatory keyword of a compressed image or table that is not in fixed format, and an `FZTILELN`, `FZALGOR`, or `FZALGn` of the wrong type, are warnings, and writing either needs `strict = false`.
- With `:fitsv4` and `:lenient`, a table with a `BITPIX`, `PCOUNT`, or `GCOUNT` that is not that of the standard, a `PTYPEn`, `PSCALn`, `PZEROn`, or `ZBLANK` of the wrong type, text in a numeric field of an ASCII table, and a `ZTILEn` that is not positive are read, with a warning with `:fitsv4`. They were errors.
- With `:fitsv4`, these are warnings, and writing them needs `strict = false`: a keyword that a type of HDU does not have, e.g., `PCOUNT` or `GCOUNT` in a primary header, `TFIELDS` in an image, or `TBCOLn` in a binary table; `CONTINUE` after a keyword of the time, e.g., `TIMESYS` or `OBSORBIT`, or such a keyword without a value indicator; an `FZALGOR` or `FZALGn` that is not an algorithm of a compressed table, and an `FZTILELN` less than 1; and a `ZFORMn` or `ZCTYPn` beyond `TFIELDS`.
- With `:fitsv4`, a column `ZSCALE`, `ZZERO`, `ZBLANK`, or `NULL_PIXEL_MASK` of a compressed image whose format is not of the type that Sect. 10.1.3 gives it is a warning, as it was of `COMPRESSED_DATA`, and writing it needs `strict = false`.
- With `:fitsv4`, a leading space, which is significant, in a date, `TREFPOS`, `TREFDIR`, `TIMEUNIT`, or `TIMESYS` is a warning. Writing it needs `strict = false`, except for `TIMESYS`.
- With `:fitsv4`, the keywords of the coordinates of random groups are checked as those of a primary array are, e.g., a deprecated `EPOCH` or an `EQUINOX` that is not a number is a warning.
- A `MJDREFI` or `JDREFI` that is not an integer is a warning, and is not used. It was an error.
- The `PCOUNT` of a table with a heap that has no value or no value indicator, or that is missing (which `:cfitsio` still refuses, as CFITSIO does), is found from the array descriptors, with a warning. It was read as 0, which gave other values, or was an error.
- Of a `PCOUNT` or `GCOUNT` that random groups have twice with other values, that which the size of the data fits is read, or else that of the `PTYPEn`, and otherwise the first, with a warning. The first was read.
- A blank value of a keyword that does not size the data, e.g., `PCOUNT`, `ZTILEn`, `PSCALn`, `ZBLANK`, or `THEAP`, is read with a warning as if the keyword were not there, and the `PCOUNT` of a table with a heap is that of its array descriptors. It was an error. With `:cfitsio`, a `ZTILELEN` that is a floating-point number or a string is read as CFITSIO reads it.
- With `:fitsv4`, a mandatory keyword, or one of a compression, whose record is not of the standard, e.g., with a tab, is read with a warning. With `:fitsv4` and `:lenient`, a required integer that is a whole floating-point number or a string is read as the integer. These were errors.
- A `PCOUNT` or `GCOUNT` that random groups do not have, or that has no value (which CFITSIO reads as 0), is found from the size of the data, the `PTYPEn`, or the last byte of the data, and a `ZNAMEi` of a parameter of `RICE_1` or `HCOMPRESS_1` is that of its place, with a warning. These were errors, or lost the parameter.
- With neither `PCOUNT` nor `GCOUNT`, the parameters of random groups are those of the `PTYPEn`, and the groups are then found from the size of the data. One group was read.
- A `PCOUNT` or `GCOUNT` without a value in the cards that an HDU is made with is that of the data. It was an error.
- A compressed table without a `ZCTYPn` is read, with a warning, and so are the other HDUs of its file. Its data are an error. The file was an error.
- With `:cfitsio`, a compressed table without `ZPCOUNT`, and a compressed image of `RICE_1` or `HCOMPRESS_1` without `ZVAL1`, are errors, as CFITSIO has it. They were read.
- With `:cfitsio`, an `IMAGE` extension with a `GCOUNT` of more than 1 is read as the image of its first group, with a warning, and a file whose last block is short is a warning.
- `standard` applies to every HDU, not only to compressed ones (see the table of the standards in the documentation):
  - With `:cfitsio`, the default, what CFITSIO reads is read: cards with a lower case keyword or exponent letter, a tab, a string without a closing quote, or no space after `=`; `XTENSION` of `IUEIMAGE`, `A3DTABLE`, and `3DTABLE`; `TFORMn` in lower case or with spaces before it; `rAw` as strings of w characters; numbers in strings; and spaces in the numbers of an ASCII table. Each is written as it was read, unless it is changed.
  - With `:cfitsio`, the scales, zeros, and undefined values (`BSCALE`, `BZERO`, `BLANK`, `TSCALn`, `TZEROn`, `TNULLn`) are used as CFITSIO uses them. Of an image or a column, those that are a string, have a lower case keyword or exponent letter d, are followed by a tab, or are a `BLANK` or `TNULLn` such as `2.0`, are not used, with a warning. They were used. CFITSIO uses the strings, lower case keywords, and `2.0` of a compressed image, so they are used there. With `:lenient` every number is used.
  - With either, a value of these keywords that is not a number is, when it is read, a warning, and is not used. It was an error. It is still an error to make an HDU with cards that have one.
  - With `:cfitsio`, the `BSCALE` and `BZERO` of a quantized floating-point compressed image are not used, as CFITSIO has it, and are not used to write one.
  - With `:cfitsio`, a string of an ASCII table ends at its first NUL. Quoted `THEAP`, `ZBITPIX`, `ZNAXISn` (of an image), `ZTILEn`, and `ZDITHER0` are read. They were errors. Names of the compression in lower case are a warning.
  - With `:fitsv4`, there are warnings for records that the standard does not have, `CONTINUE` for the keywords that it defines, a short last block, numbers in strings, spaces in the numbers of an ASCII table, and the conventions SIP, TPV, TNX, ZPX, and DSS.
  - With either, there are warnings for repeated mandatory keywords, indices of WCS keywords with leading zeros, arrays longer than the emax of `TFORMn`, set bits after the end of a bit array, `BSCALE` or `BLANK` in a table, compressed or not, `EXTEND` or `BLOCKED` in an extension, an `EXTVER`, `EXTLEVEL`, or `WCSAXES` that is not an integer, and a `BLANK`, `DATAMIN`, or `DATAMAX` that is a word. These are read, and were errors.
  - A real format of an ASCII table without decimals, e.g., `F8`, is read as `F8.0`, as CFITSIO reads it, with a warning with `:fitsv4`.
  - An exponent letter in lower case in an ASCII table is an error, as CFITSIO has it. It was read. `:lenient` reads it, and `ZFORMn` in lower case. A `ZCTYPn` in lower case is an error too, as CFITSIO has it. It was read.
  - `:lenient` also reads a lower case logical, and leaves out a `BLANK` that is not an integer.
- `parse` and `Card` take the keyword `standard` (`:cfitsio`, the default, `:fitsv4`, or `:lenient`), with a warning if a card does not have that syntax. The field `standard` of a card is the first of the three that reads it.
  - With `:cfitsio`, a keyword is read as CFITSIO reads it, e.g., `KE.Y` or one longer than 8 characters, but a record whose equals sign does not follow its keyword, e.g., `KE Y    = 1`, is not used. `comment` and `history` in any case are commentary.
  - A tab in the keyword field is read as a space, with a warning (not with `:lenient`).
  - A control character, or a byte that is not ASCII, in a keyword field is read as CFITSIO reads it: it is part of the name, with a warning, and, with `:lenient`, a control character is a space. A card with a NUL in its keyword field, or such a byte after the eighth of its name, which CFITSIO refuses, is read only with `:lenient`. A header with such a byte in a keyword field is written only with `strict = false`, as before.
  - A name that only begins with `HIERARCH`, e.g., `HIERARCHD = 1`, is a keyword, unless `standard = :fitsv4`. It was commentary.
- The coordinate types of AIPS, `RA---NCP` and `DEC--NCP`, and `FELO`, `VELO`, and `FREQ` with `-LSR`, `-HEL`, or `-OBS`, are read as those of the standard, unless `standard = :fitsv4`.
- The keyword `standard` (`:cfitsio`, the default, or `:fitsv4`) of `fits`, `read`, `HDU`, and `write` chooses how compressed images and tables are read and written where CFITSIO differs from the FITS Standard 4.0. For images: the integers of the `NaN` and 0.0 pixels of quantized images, the offsets and restarts of the dither, `dither = 2` with lossless H-compress, `RICE_1` of 64-bit integers, and no `ZQUANTIZ = 'NONE'`. For tables: the order of the descriptors of variable-length arrays, arrays that are not smaller compressed, the shuffling of complex numbers, and `RICE_1` of 64-bit integers. The header of a compressed HDU records it in the keyword `STANDARD`, and a file without it is read as `:cfitsio`. A `standard` given to `fits` or `read` that is not the one the header records is followed, with a warning. `fits` and `read` also take `standard = :lenient`, which reads whatever can be read with no warnings. Each standard reads and writes its own behaviour only. With `:fitsv4`, what CFITSIO has and the Standard does not is a warning when a header is read (`RICE_ONE`, `ZQUANTIZ = 'NONE'`, `SMOOTH`, a negative `SCALE`, numbers in strings, the column `UNCOMPRESSED_DATA`, the shift of unsigned 16-bit integers with `PLIO_1`, a Rice block size that is not 16 or 32, and a column without `ZCTYPn`), and is not applied: the image is not smoothed, `UNCOMPRESSED_DATA` is not read, and `PLIO_1` integers are not shifted. With `:cfitsio`, `ZQUANTIZ = 'NONE'` is read without a warning, and `RICE_1` of 64-bit integers is read with one.
- Compressed images are written with `compression = NoCompression{T}()` (`NOCOMPRESS`), whose tiles are the bytes of their values. It was an error. cfitsio cannot read such images.
- `FITSFiles.register!` registers other names of units, e.g., `FITSFiles.register!("Degrees" => "deg")`, which are then read by `parseunit`, in the comments of cards, and in CUNITn, with Unitful and DynamicQuantities. BUNIT and TUNITn are still checked against the units of the FITS Standard.
- With `standard = :cfitsio`, the default, BUNIT and TUNITn may be units as AIPS writes them in UVFITS and FITS-IDI files, e.g., `JY`, `UNCALIB`, and `DEGREES`, so such files are read without warnings and written without `strict = false`. They are registered for `:cfitsio`, so they are also units in the comments of cards, in CUNITn, and for `parseunit`, e.g., `[DEGREES]` is `°`. With `standard = :fitsv4` they are not units, and in BUNIT and TUNITn are a warning when read and an error when written (#178).
- An HDU that is made of another, e.g., the image of a compressed image, has its `standard`.
- `HDU(Random, data)` takes the keyword `standard`. It was a `MethodError`.
- `BUNIT` of a compressed image is checked as that of an image is: a value that is not a units string is a warning when the image is made or read, and an error when it is written, unless `strict = false`. It was not checked.
- With `standard = :fitsv4`, the tiles of H-compress have any size (Sect. 10.4.4 of the FITS Standard). Tiles of fewer than 4 pixels on an axis were an error with either standard, as CFITSIO has it.
- `HDU(ZTable, hdu)` compresses the table of a binary table extension. An unchanged table that was read from a file is compressed from its bytes.
- The world coordinates of the columns and pixel lists of compressed tables are read and written, and a `-TAB` coordinate array may be in a compressed table (Sect. 10.3.1).

### Changed

- The data of a table that is read from a stream, e.g., a compressed file, or with `access = :memory`, and are not changed, are written as the bytes that they were read from. They were written from their values. The bytes of the data are kept in memory with their values, so reading such a table takes more memory.
- The `INHERIT` of an extension that is made is immediately after the mandatory keywords. A binary table, and a compressed image or table, with `INHERIT` could not be written.
- The keyword `strict` of `parse`, `read`, and `fits` is removed, and `standard` says what of a card is read: `strict = true` is now the warnings of `standard = :fitsv4`, and `strict = false` is the default, so a number with a lower case exponent letter is a number and not an invalid card. `fits` and `read` of an `HDU` ignore `strict`, as they do other keywords that they do not have.
- `parse` warns of a card that does not have the syntax of its standard.
- With `:cfitsio`, the default, a comment may follow a value without a slash, e.g., `1 text`, and `TRUE` and `FALSE` are logical values, as CFITSIO reads them. Each is written as it was read. `:lenient` reads logical values in any case.
- `hierarch` in lower case is a HIERARCH keyword with `standard = :lenient` only.
- A HIERARCH keyword with lower case or dots is a warning, and is refused when it is written, only with `standard = :fitsv4`.
- A record that cannot be read, or a mandatory keyword that is repeated, is now a warning when it is read, and an error when it is written, unless `strict = false`.
- The mandatory keywords of every HDU are checked to be present, in order, and in fixed format. `TFORMn` and `TBCOLn` must be in fixed format, and `INHERIT` must be
  immediately after the mandatory keywords of any extension.
- A mandatory keyword, or a keyword of a compression, that is repeated has the value of its first card, as CFITSIO has it. It had that of its last.
- A conforming extension without `BITPIX` or `NAXIS` is an error. It was read as 32-bit integers with no axes.
- The data of binary tables, as of ASCII tables, are checked against `TDMINn` and `TDMAXn`, and data outside them are an error when they are written, unless
  `strict = false`. A table that is not changed is written as it was read.
- `ZHECKSUM` and `ZDATASUM` of a compressed image or table are made again when its data are changed or `checksum = true` is given to `write`. They were those of the data before the change.
- A keyword `FZALGOR`, `FZALGn`, or `FZTILELN` with a value that cannot be obeyed is disregarded with a warning, and is not an error (Sect. 10.3.3). With `standard = :cfitsio`, `GZIP` is `GZIP_1`, and `FZTILELN` may be a string.
- A binary table whose cards give an integer `TFORMn` with `TSCALn` or `TZEROn` keeps it for floating-point values, which are written as integers of that type.

- The default compression of an image is `RICE_1` with integers of the size of its pixels (`BYTEPIX` of Table 37), as in CFITSIO, and not of 32 bits, so the compressed images of 8 and 16-bit integers are a little smaller. An image of 64-bit integers is compressed by default with `standard = :fitsv4`.
- The default compression of an image of 64-bit integers is `GZIP_2` with `standard = :cfitsio`, which has no Rice of them. Such an image could not be made without a `compression`.
- With `standard = :fitsv4`, a compressed image that is written again has no `ZNAMEi` and `ZVALi` if its algorithm is `GZIP_1`, `GZIP_2`, or `PLIO_1` (Sects. 10.4.2 and 10.4.3).
- With `standard = :fitsv4`, the blocks of Rice are of 16 or 32 pixels, and H-compress has no `divisor` and no `SMOOTH` (Tables 37 and 39 of the FITS Standard).
- The seed of the dither of a quantized image (`ZDITHER0`) is made from the values of the image if `seed` is not given, and is not 1, so that different images have different dithers (Sect. 10.2.1 of the FITS Standard). The bytes of a dithered image that is made differ from those written before.
- A dithered image without `ZDITHER0`, or with one that is not from 1 to 10000, is a warning when it is read, and an error when it is written, unless `strict = false`.
- A compressed image that has an axis of no pixels (`ZNAXISn = 0`) is a warning when it is made or read, and an error when it is written, unless `strict = false`, since `ZNAXISn` are positive (Sect. 10.1.1).
- Compressed images and tables are read several times faster where the Rice algorithm, floating-point values that are quantized, or compressed tables are used, and they allocate much less.
- Images that are compressed with H-compress are written and read faster, and with much less memory. The files and the images that are read are the same.
- Compressed images that use the Rice algorithm, and floating-point images that are quantized, are written faster, and compressed images use less memory when they are written. The files are the same, byte for byte.
- Binary tables whose variable-length arrays are columns of vectors of numbers are written many times faster, compressed or not, and compressed images and tables with fewer allocations. The files are the same, byte for byte.
- The variable-length arrays of binary tables, compressed or not, are read many times faster, with fewer allocations, and the images of `GZIP_2` somewhat faster. What is read is the same.
- The variable-length arrays of compressed tables that gzip cannot make smaller, as those of 20 bytes or fewer, are written faster. The files are the same, byte for byte.
- Rice bytes that end before the last pixel of their tile, and a gzip stream of a tile that other bytes follow, are errors. Pixels that were not in the bytes were read before.
- The level of `Gzip` is 1 by default, as in CFITSIO, and not 6, so compressed images and tables that use gzip are written faster. Their files differ a little in size from those written before.
- The tiles of a compressed table have up to 10 MB of rows by default, as in CFITSIO, and not 100 MB.
- The time keywords (Sect. 9 of the FITS Standard) are verified in every header, and not only with the WCS of an image. Also verified are the case of `TREFPOS` and `TRPOSn`, `TIMESYS = 'TIME'`, the form of `TREFDIR` and `TRDIRn`, and a header that has both `OBSGEO-X`, `-Y`, `-Z` and `OBSGEO-B`, `-L`, `-H`. A problem is a warning when read, and writing it is an error unless `strict = false`.
- A whole floating-point value of `MJDREFI` or `JDREFI`, which must be integers (Sect. 9.2.2 of the FITS Standard), is a warning when it is read, not an error; the value is read as it is. Writing it is still an error unless `strict = false`.
- The values of a single-precision (`E` or `C`) field of a binary table that has a `TZEROn` that is not 0, and of a `Float32` parameter of random groups that has a `PZEROn` that is not 0 or has the name of another parameter, are `Float64` (or `ComplexF64`), and not `Float32`. A parameter of integer groups that shares its name with one of floating-point values is a `Float64` too. Images and the array of random groups are not widened (#179).
- A `HIERARCH` card whose keyword has other characters than `A-Z`, `0-9`, `-`, and `_`, e.g., `key.subkey`, `eso det gain`, or `ESO DET (X)`, is read as a keyword, as CFITSIO and astropy read it, and not as commentary text, and `Card` makes one. The keyword keeps its case, and a lookup is without regard to case. A card with such a keyword whose value is malformed is an `Invalid` card.
- Reading a header that has such a keyword, or making an HDU that has one, is a warning, and writing it is an error, unless `strict = false` is given to `write`, or it is written with `standard = :cfitsio`. A file that has one was written without complaint before.

### Fixed

- With `:fitsv4` and `:lenient`, an HDU whose `EXTNAME` has no value indicator is found by its name, if it has data. With `:cfitsio`, a record of `EXTNAME`, `EXTVER`, or `EXTLEVEL` that has none gives the HDU no name, version, or level.
- A copy of an HDU whose cards have a `BSCALE`, `TSCALn`, `BLANK`, or other record of a scale or an undefined value without a value indicator, which `:lenient` applies to the data, writes it with one if the data need it, and otherwise leaves it out. The values were scaled twice, or the copy was not written.
- The fill after the data of an extension of an unknown type that is read into memory is written as it is read, and not as zeros.
- The length of an `IOBuffer` over a view, e.g., `IOBuffer(view(bytes, i:j))`, was not known, so the sizes of a header were not checked against it, and random groups without `GCOUNT` were read as one group.
- A new value of a card whose record the standard does not read makes a normal card, with the comment of the record if it can be read. A number could not be written, and a string was written as a record of the wrong length, which corrupted the file.
- A tab after the keyword of a `COMMENT`, or of a card read with `standard = :fitsv4`, was lost when the header was written.
- A record that begins `CONTINUE= ` was a value of the keyword `CONTINUE`. It is commentary, with a warning with `:fitsv4`.
- A card with a byte that is not ASCII and a tab at the end lost the tab when it was written.
- A compressed table with a `TSCALn` or `TZEROn` in a string, or one that is not a number, or a `ZNAXISn` in a string (an error with `:cfitsio`), is restored, compressed again, and written. Restoring it threw an error. The `NAXIS1`, `NAXIS2`, and `PCOUNT` of the table that is restored are integers.
- A compressed image whose column of compressed bytes has a `TSCALn`, `TZEROn`, `TNULLn`, or `TDIMn` is read. The bytes are read as they are, and a scale or a zero that is a number, which CFITSIO applies to them, is a warning. It could not be read.
- A compressed image whose `BZERO` is not a number, and that was read with `standard = :lenient`, is restored.
- A compressed image or table with a `ZBITPIX`, `ZNAXIS`, `ZNAXISn`, `ZTILEn`, or `ZDITHER0` that is a whole floating-point number, e.g., `16.0`, is read, with a warning with `standard = :fitsv4`, except `ZNAXIS1` and `ZNAXIS2` of a compressed table with `:cfitsio`, which CFITSIO does not restore. It could not be read.
- A `Conform`, `Bintable`, `ZImage`, or `ZTable` that is made with a keyword that it cannot be written with, e.g., `EXTNAME = 5`, is a warning, as of the other types, and so is a `BLANK` that is not a value of the data of any HDU that is made. Only the write failed.
- A `NAXISn`, `TBCOLn`, `ZNAXISn`, or `ZTILEn` whose index is beyond the number of axes or fields, and whose value is not an integer, is a warning, and is not used. The file could not be read. A `ZNAXISn` or `ZTILEn` beyond `ZNAXIS` is a warning, as a `NAXISn` beyond `NAXIS` is.
- With `standard = :cfitsio`, an `XTENSION` with blanks before its name, e.g., `' IMAGE'`, or `IMAGE` in lower case, is read as the extension of that name, as CFITSIO reads it, and `:lenient` reads every name in any case. They were conforming extensions, whose data are not scaled. Such a name with `:fitsv4`, a blank `XTENSION`, and `TABLE` or `BINTABLE` in lower case, are a warning, and an error when written unless `strict = false`.
- An `XTENSION` in a primary header is a warning, and is not used. The HDU was read as an IMAGE or another extension.
- A `BUNIT`, `DATAMIN`, or `DATAMAX` of a binary table is a warning, and an error when written unless `strict = false`, as of an ASCII table (Sect. 4.4.2.5).
- A `BSCALE` or `TSCALn` of 0 is a warning, as a `PSCALn` of 0 is. The error of writing changed data of a binary table with `TSCALn = 0` named `BSCALE`.
- With `GROUPS = 1` or `'T'` and `NAXIS1 = 0`, the HDU is read as random groups, with a warning. It was a primary array without data, and writing it with `strict = false` lost the groups.
- A `BYTEPIX`, `BLOCKSIZE`, `SMOOTH`, or `SCALE` of a compressed image of the wrong type, a `BLANK` of a floating-point compressed image, an `INHERIT` of a conforming
  extension that is not a logical, and a blank `TDIMn` are warnings. They were silent.
- An IMAGE extension with a `PCOUNT` other than 0 or a `GCOUNT` other than 1 is not written, unless `strict = false`.
- With `standard = :fitsv4`, a conforming extension with `naxis` in lower case lost its data when read, and was a `MethodError` when written. It is read, with a warning.
- With `standard = :lenient`, a mandatory integer of a record without `= ` is read, and a header that has one is written as it was with `strict = false`.
- The integers of a header are limited to those of an `Int64` (Sect. 4.2.3), except `BZERO`, `TZEROn`, and `PZEROn`, which are 2^63 for unsigned 64-bit integers. A larger one is a warning when read or made, and an error when written, unless `strict = false`. `standard = :lenient` takes it. The integer fields of an ASCII table are not limited.
- Random groups whose `PCOUNT` is more than 999, and more parameters than the bytes of the file hold, are an `ArgumentError`. Reading a header such as `PCOUNT = 999999999` hung.
- A `DATAMIN`, `DATAMAX`, `TDMINn`, `TDMAXn`, `TLMINn`, or `TLMAXn` that is not a number, e.g., one without a value, is a warning when it is read, and is not used. The file could not be read.
- A keyword record with bytes that are not ASCII in its value or comment, e.g., a `µ`, is read with `:cfitsio` and `:lenient` as CFITSIO reads it: the string and comment have those characters, or a `?` for each such byte if they are not UTF-8. It is still a warning (not with `:lenient`), an error when written unless `strict = false`, and written as it was read. It was an invalid record, so such a comment of `BITPIX`, `NAXIS`, or `NAXISn` made the file unreadable, and such a `BZERO` or `BSCALE` was not used.
- Reading a header with bytes that are not UTF-8, or making its WCS, could be an `InvalidCharError`, and the WCS of a table whose `TFIELDS` is not a number was a `MethodError`.
- A compressed image whose column of tiles is not of arrays, or whose `ZSCALE`, `ZZERO`, or `ZBLANK` column has no numbers, is an error that says so. It could be a `MethodError` or a `BoundsError`.
- A conforming extension can be made from the data and the cards of one, e.g., to copy it. It was a `MethodError`.
- A keyword with a value of another kind than its own was a `TypeError`, `MethodError`, or `InexactError` when an HDU was copied: a `TSCALn` or `TZEROn` that is not a number is now an `ArgumentError`; a `TDMINn`, `TDMAXn`, `TLMINn`, or `TLMAXn` that is not a number is not used; a quoted `ZTHEAP` is read; and a `FZALGOR`, `ZHECKSUM`, or `ZDATASUM` without a value is not used. A `ZVALi` without a value is a warning, and its parameter has its default. A table with a `ZFORMn` in lower case that `:lenient` reads can be copied.
- A binary table without `TFIELDS`, which is mandatory (Sect. 7.3.1), is a warning, as an ASCII table is. It was not checked.
- A header with neither `SIMPLE` nor `XTENSION` is an `ArgumentError`.
- A compressed image with more rows than tiles is a warning, since the rows after its tiles are not read (Sect. 10.1).
- Celestial axes whose `CUNIT` is another unit of angle than degrees, e.g., `arcsec`, are converted to degrees, as WCSLIB does, with a warning (Sect. 8.2). The unit was ignored, so the coordinates were wrong.
- The reference pixel of a celestial WCS is moved to the fiducial point of `PVi_1` and `PVi_2` of the longitude axis only if its `PVi_0` is not zero, as the standard and WCSLIB have it (Sect. 2.5 of WCS Paper II). It was always moved, so the coordinates of such headers were wrong.
- `CTYPEi = 'FELO'` of AIPS without a frame is read with `:cfitsio` and `:lenient` as `VOPT-F2W`, as with a frame. It was a linear axis.
- `timereference` uses `MJDREFI` and `MJDREFF`, or `JDREFI` and `JDREFF`, and not `MJDREF` or `JDREF`, if a header has both parts and the single value, as Sect. 9.2.2 says. It used the single value, so the reference time was wrong. The parts are no longer added into one `Float64`, which lost about 0.2 µs of the fraction.
- `PVi_3` and `PVi_4` of the longitude axis have precedence over `LONPOLE` and `LATPOLE` in a header that has both, as Calabretta & Greisen (2002) say. The keywords had precedence, so the coordinates were wrong.
- A WCS returns `NaN`, as documented, for a position that is outside of the domain of its transformation: a wavelength that is not positive on a logarithmic axis, one beyond the range of a grism, and a negative number to a fractional power in a distortion of Paper IV. It threw a `DomainError`.
- A `PCi_j`, `CDi_j`, `PVi_m`, or `PSi_m` with a number that has leading zeros or is above 99 is a warning, and an error when written unless `strict = false` (Sect. 8.2). It was ignored silently.
- A `ZPCOUNT` other than 0 or a `ZGCOUNT` other than 1 of a compressed image is a warning, and an error when written unless `strict = false` (Sects. 7.1.1 and 10.1.2), and 0 and 1 are restored. The image could not be restored.
- A `TDIMn` of one dimension that has more elements than `TFORMn`, or than a variable-length array of its field, is a warning (Sect. 7.3.2), and the first is an error when written unless `strict = false`. Only those of two or more dimensions were checked.
- Compressed data of more bytes than the memory of the machine, and data of more bytes than a file can have, are an `ArgumentError`. A large `ZNAXISn` allocated the memory, and `NAXIS2 = 9223372036854775807` was an `InexactError`.
- A `THEAP` that is not an integer is a warning, and is not used, if `PCOUNT` is 0, since there is no heap. The file could not be read.
- A `PCOUNT`, `GCOUNT`, or `NAXIS1` without a value, which cannot be found from the data, is an error that names it. It was a `TypeError`. A `THEAP` in random groups, an image, or a conforming extension, which have no heap, is not used. It could be an error.
- An `XTENSION`, `ZIMAGE`, `ZTABLE`, `ZSIMPLE`, `ZEXTEND`, `ZBLOCKED`, `ZTENSION`, `ZHECKSUM`, `ZDATASUM`, or `INHERIT` of a table that has another type than the standard gives it is a warning. It was not checked.
- A header whose `END` keyword is followed by text is read, with a warning, as CFITSIO reads it. It had no `END`.
- A `BLANK` that is not a value of the type of `BITPIX` is a warning. An HDU that has missing values and such a `BLANK` is an error that names it.
- Data of a stream that are not changed are written as they were read if their stored values may not be computed from their values: a `BSCALE` or `PSCALn` of 0, and a scale or zero of floating-point or 64-bit data. A `BSCALE` of 0 was an error to write, and the others could be written with other stored values.
- The numbers of an ASCII table that CFITSIO reads are read, e.g., `1,5`, `1.5E`, a lone sign, and `1.5` in an integer field, whose fraction is not read, with a warning. With `:fitsv4`, what the Standard does not have is a warning. They were errors.
- `CHECKSUM` and `DATASUM` are made again when the data of an HDU that has them are changed. They were those of the data before the change. The bytes of the data of such an HDU that is read from a stream are kept in memory to see the change.
- A `BSCALE`, `BZERO`, `PSCALn`, or `PZEROn` card that is changed on floating-point data that were read from a file, and are not changed, is an error when written. The stored values were written as they were, under the new scale.
- `HDU(ZImage, data, cards)` with the cards of a compressed image takes the compression, the tiles, the quantization, the dither, and the masks from them, unless they are given. They were the defaults, so, e.g., floating-point values that were compressed without loss were quantized.
- A compressed image of 64-bit integers, which CFITSIO does not have, is a warning with `:cfitsio` when it is made and when it is read.
- `HDU(Primary, data, cards)` with the cards of an extension leaves out `XTENSION`, `PCOUNT`, `GCOUNT`, and `INHERIT`. The primary header that was written had both `SIMPLE` and `XTENSION`.
- An array of a compressed table that has elements but no compressed bytes, as CFITSIO writes arrays of bits of variable length, is read as empty, with a warning. It was an error of a gzip stream.
- An image that was read with a `BSCALE` and `BZERO` and made again from its data and cards, compressed, or restored from a compressed image was scaled twice. Floating-point data with cards of an integer `BITPIX` that are scaled are the physical values, which are stored in those integers, as in a binary table. So are those of random groups, which could not be made again.
- A record without a value indicator, e.g., `BLANK      2`, was taken as the value of its keyword. It is commentary text.
- With `standard = :fitsv4`, a `BSCALE` or `TSCALn` that the standard does not have, e.g., `2.0e0`, was an error. It is a warning, and is not used.
- A header whose world coordinates have a problem, e.g., both `CDi_j` and `PCi_j`, or `EQUINOX = 'J2000'`, is no longer written with the keywords of its WCS made again, which lost some of them, when they are not changed. It is written as it was read with `strict = false`, and is an error otherwise.
- A compressed table that was made with cards of `ZTILELEN`, `ZNAXISn`, `ZPCOUNT`, `ZFORMn`, or `ZCTYPn` wrote those keywords twice.
- A compressed table that has not changed is restored with `HDU(hdu)` byte for byte. It was made again from the values, which, e.g., copied arrays that shared their bytes.
- A compressed table with scaled integer columns that have `TNULLn` can be written after a change, restored, and compressed from the plain table. It was an error.
- A table that CFITSIO compressed, whose original had a gap before its heap (`THEAP`), is read, with a warning, unless `standard = :fitsv4`. It could not be read.
- A compressed table that has more rows than its tiles is a warning when it is read, and an error when it is written. The rows were ignored without one.
- A compressed image or table that is read at once, from memory or with `access = :memory`, and whose data are not changed is written as it was read, by copying its bytes, which are kept in memory with its data. It was compressed again, which added `STANDARD` to the header of a file of another program, and quantized a floating-point image again.
- The undefined pixels of an integer compressed image that has `ZBLANK` are those of `ZBLANK`, as CFITSIO reads them, with a warning if they are not those of `BLANK`. They were read as values. The image that is restored has them as `BLANK`. With `standard = :fitsv4` they are those of `BLANK`, as before.
- The WCS of a compressed image has the axes of the image (`ZNAXIS`), and not those of the table of its tiles. A compressed spectrum had 2 axes, and a cube whose WCS is of 2 axes had 2, not 3.
- A file that has a compressed image of an unknown `ZQUANTIZ` or `ZMASKCMP` is read, with a warning. It could not be read at all. The data of an image that needs them are an error.
- A compressed image of no axes (`ZNAXIS = 0`) has no data. An array of one pixel was read, and restored.
- `HDU(hdu)` of a compressed image does not restore `EXTNAME = 'COMPRESSED_IMAGE'`, which CFITSIO adds, unless `standard = :fitsv4`.
- A compressed image whose header has keywords of both a primary array and an IMAGE extension (`ZSIMPLE` and `ZTENSION`) is a warning when it is read, and an error when it is written (Sect. 10.1.2).
- A file that has a compressed table of an unknown `ZCTYPn` is read, with a warning. It could not be read at all. The data of that table are an error.
- The pixels of a lossy H-compress that are beyond the range of their type are read as the limit of the range, as CFITSIO reads those of 8 and 16 bits, and those of 32 bits with `standard = :fitsv4`. They wrapped, without an error, e.g., a 0 of a `UInt16` image was read as 65535.
- A file that has a compressed image of an unknown `ZCMPTYPE` is read, with a warning. It could not be read at all. The pixels of that image are an error.
- `ZCMPTYPE = 'RICE_ONE'` of CFITSIO is read as `RICE_1`.
- A compressed table that is edited and written, or restored with `HDU(hdu)`, keeps the widths of its columns of strings (Sect. 10.3.1 of the FITS Standard). They became as narrow as their longest string, with a warning.
- The comments of `NAXIS1`, `NAXIS2`, `PCOUNT`, and `TFORMn` of a compressed table are kept, and given back to the table that is restored (Sect. 10.3.1). They were lost. `THEAP`, `CHECKSUM`, and `DATASUM` are restored in their places, and not at the end of the header.
- `ZTILELEN` of a compressed table is not more than its number of rows.
- Compressed tables whose 64-bit integers are compressed by `RICE_1` are read. It was an `ArgumentError`.
- A compressed table without `ZPCOUNT` is a warning, or an error if it has variable-length arrays (Sect. 10.3.1). It was read as 0 without one.
- A table that CFITSIO compressed, which has fixed-size columns of complex numbers labelled `GZIP_2`, is written with `GZIP_1` after an edit, since CFITSIO cannot decompress `GZIP_2` of them.
- A compressed image of a lossy H-compress that was read, and whose pixels are set to `missing` or `NaN`, is written with the masks of those pixels (Sect. 10.2.2 of the FITS Standard), whether or not its file had them. The pixels were lost without an error: they were read back as ordinary numbers.
- A `ZBLANK` of a floating-point compressed image is not kept when the image is compressed again. A value that the new integers of the tiles had was read as `NaN`.
- The comments of `BITPIX`, `NAXIS`, and `NAXISn` of a compressed image are kept as those of `ZBITPIX`, `ZNAXIS`, and `ZNAXISn`, and given back to the image that is restored (Sect. 10.1.1). They were lost.
- A compressed image whose heap is larger than 2.1 GB is written with 64-bit array descriptors (`1Q`), and is not an error (Sect. 10.1.3).
- The parameters of a compressed image are read up to `ZNAME999`, and not `ZNAME99`, and a number that is written as a character string is that number. Other strings were ignored, and the tiles were decompressed with the default; they are now an `ArgumentError`.
- A floating-point compressed image that has only one of the columns `ZSCALE` and `ZZERO` is an `ArgumentError`. It was read with wrong values.
- The tiles of `NOCOMPRESS` that are in columns of integers or floating-point numbers (e.g., `1PI` or `1PJ`), and not of bytes, are read.
- A compressed image that has an axis of no pixels and no `ZTILEn` is read, and is not a `DivideError`.
- Variable-length arrays of single-precision complex numbers (`PC` or `QC`) in tables that CFITSIO compressed, by `GZIP_2`, which it chooses for them, were read with wrong values, without an error, wherever they had been compressed. 0.4.0 reads them so too. CFITSIO shuffles their bytes, though not those of the complex numbers of the other columns.
- A table that CFITSIO compressed, which has a column of no elements and so no `ZCTYPn` for it, is read, and is not an error.
- A floating-point image that has values near the greatest of its type, or that is quantized with a step that is too large or too small for its values, is compressed without loss where it cannot be quantized. It was written with `NaN` for some pixels, or was an `InexactError`.
- Compressed images and tables whose keywords or columns are not of the types of their algorithm (e.g., a number for `ZCMPTYPE`, or a `ZFORMn` that is not a format), or whose size is too large, are an `ArgumentError` when they are read, and not a `MethodError`, an `InexactError`, or a `BoundsError`.
- A `PLIO` tile that has a run of exactly 4095 zeros (or 8190, 12285, etc.) before a pixel that is not 0 and unlike its neighbours was written wrong, and read back with other pixels. Images and masks that 0.4.0 wrote may have such tiles. CFITSIO writes the same list, and cannot read it either.
- A `PLIO` list that is shorter than its header says is an `ArgumentError`, and not a `BoundsError`.
- A compressed table that has a column of no elements (e.g., `0J`) compressed by `RICE_1`, which is the algorithm of 32-bit integers by default, is written and read, and is not an error.
- A compressed image whose `ZTILEn` is not positive is an `ArgumentError`. A negative one was read as an image of zeros.
- A floating-point image that is quantized with a step that is tiny beside its values, e.g., `quantize = -1e-20`, is written, and is not an `InexactError`.
- A compressed table with variable-length arrays of bits is written, and read. Writing one was an error (`ArgumentError`, that an array is not in the table).
- The `level` of `Gzip` that a compressed image is made with is that of its tiles, which were written with the default level whatever it was.
- A floating-point image that CFITSIO compressed without loss, whose header has `ZQUANTIZ = 'NONE'`, is read, and is not an error.
- A quantized floating-point image whose header has no `FZQVALUE`, as those of CFITSIO, is quantized again when its data are read and written, with the default level of 4. It was a `MethodError` for Rice and H-compress, and was compressed without loss by gzip, though the header said that it was quantized.
- A date with a signed five-digit year (Sect. 9.1.1), e.g., `-04713-11-24T12:00:00`, is a date, and not a warning, and the MJD of a year before -4800 is correct.
- A date that is split into a `PZEROn` of the Julian day and the fraction of the day, or into two parameters of the same name, no longer loses the time of day when it is read, or becomes 0 when random groups are made or written again (#179).
- `HDU(Random, data, cards)` takes a `Float64` parameter beside a `Float32` array, if it is read as one.
- An HDU that is made from a scaled single-precision column of a binary table keeps the `TFORMn` of the field, and does not change it to `D` or `M`.
- An HDU that is made from the data of a scaled variable-length floating-point field, without its cards, has the `TSCALn` and `TZEROn` of the field, and is not an error.
- A `HIERARCH` card with more than one space after `HIERARCH` is written as it is read.
- The units in the comment of a card are written as they are read or made, while the units are the same, e.g., `[a]` is not written as `[yr]`, nor `[photon]` as `[ph]`. Units that are read but have no FITS name of their own, e.g., `GsolMass`, are written without an error.
- An HDU that is made from data and the cards of an HDU of another type has the `XTENSION` of its type, and, if the cards are of another layout, e.g., those of an image for a table, does not have the keywords of the structure and of the data of that layout. A `Bintable` made from the cards of an image was written, without an error, as an image, and one from those of a compressed table as a table that could not be read. An HDU that is made without data from the cards of another layout is an `ArgumentError`.
- `HDU(Image, data, cards)` with the cards of a primary HDU leaves out `SIMPLE`, `EXTEND`, and `BLOCKED`. Writing it was an error.
- The `NAXISn` of cards that are beyond the axes of the data are left out, and those of a header of no axes are set, so an HDU can be made from data of other dimensions than its cards. It was an error.
- With `standard = :fitsv4`, a `TFORMn` in lower case or with spaces before it is read, with a warning, and written only with `strict = false`. The file could not be read.
- With `standard = :cfitsio`, there is a warning when a compressed image or table of `NOCOMPRESS`, or an image of unsigned 16-bit integers with undefined pixels compressed by `PLIO_1`, is made or read, since CFITSIO cannot read them as they are.
- A card that is not changed is written as it is read, including the form of its numbers. `.5` was written as `0.5`, `56.53E+13` as `5.653E+14`, `E+007` as `E+07`, `-0` as `0`, and digits beyond those of a `Float64` were lost.
- An integer `DATAMIN` or `DATAMAX` is not a warning, since a floating-point number may be written without its decimal point (Sect. 4.2.4). It was, and the HDU was written only with `strict = false`.
- A header integer that is too large for an `Int`, e.g., of `BLANK`, `TNULLn`, `THEAP`, `WCSAXES`, or a size of a compressed HDU, or a float such as `EXTVER = 1E300`, was an `InexactError`. It is a warning, and is not used, or, for a size or an offset that the data need, an `ArgumentError`.
- A compressed table whose `ZNAXIS1` is more than the bytes of its fields is a warning when read and an error when written, unless `strict = false`, as `NAXIS1` of a binary table is. It was not checked.
- A `WCSAXES` that is more than 999, the most axes of an array, or is not a whole number, is a warning, and the axes are those of the keywords.
- A `ZNAXIS` that is not from 0 to 999 is an `ArgumentError`, as `NAXIS` is.
- An image made with a negative `BLANK` no longer warns that `BLANK` is for integer data only.
- A control character in commentary text, e.g., `COMMENT`, is a warning, and is written only with `strict = false`; a tab is one with `standard = :fitsv4` only. A tab at the end of commentary text is kept, and was lost when the header was written again.

## v0.4.0 (2026-12-09)

Changes since v0.3.2. The numbers are those of the pull requests.

### Breaking changes

- **Writing is strict.** `write` raises an error for a problem that `read` only warns about (e.g., HDUs that are not in order, or a value that does not fit its field), unless `check = false` is given (#113). The data of a Table or a Bintable win over the cards that describe them (#99, #110).
- **The lowest Julia version is 1.10** (it was 1.8), and it is tested in CI (#165).
- An `HDU` has a third field, `wcs`, which holds its world-coordinate systems (#118), and `size(hdu)` is the size from the cards for every type of HDU, which for a Table or a Bintable is `(NAXIS1, NAXIS2)` (#100).
- The compression algorithms are compression types (`Rice`, `Gzip`, `PLIO`, `HCompress`, `NoCompression`) with two-argument `encode(type, data)` and `decode(type, bytes)` methods, and the type piracy of the earlier byte codecs is removed (#139, #164).
- `CardType` and `CommentCard` are no longer exported.

### Added

- **Tile-compressed images and tables:** `ZImage` and `ZTable` read and write Rice, GZIP_1, GZIP_2, PLIO, and H-compress tiles, with quantization of floating-point values, subtractive dithering, `NULL_PIXEL_MASK`, and the restored header of the compressed HDU. The encoders work in one pass and are byte-identical to those of cfitsio (#141 to #152; see `docs/src/compression.md`).
- **World-coordinate systems:** `hdu.wcs` reads, checks, and writes the WCSs of an HDU, including the celestial projections, the spectral axes (and their frames), the time axes and the time scales, the table-lookup (`-TAB`) axes, the SIP, TPV, TNX, ZPX, and Paper IV distortions, the WCSs of the columns of a table, and the plate solution of the Digitized Sky Survey. They use the registered WorldCoordinates.jl (#116 to #137, #153, #155, #168).
- **Lazy and mapped data:** the data of an HDU are read when `hdu.data` is accessed, are written by copying when they are not changed, and `access = :mapped` maps the array, the random groups, and the fixed-width fields of a binary table (#82, #101 to #106, #114).
- **INHERIT:** `hdus[j, key]` looks in the primary header if an extension has `INHERIT = T` (#163).
- **Units:** a backend for DynamicQuantities.jl (a package extension), and logarithmic units (#59, #60, #166).
- **Display formats:** `TDISPn` is applied by `show`, which shows the first rows of a Table, Bintable, or ZTable, and `DisplayFormat` and `encode` give the text of a value (#166, #171).
- **Files:** a file that is compressed as a whole is uncompressed when it is read, by its first bytes: gzip and `compress` (`.Z`), and bzip2, xz, and zip through the packages CodecBzip2, CodecXz, and ZipArchives, which are loaded by the user. A URL (`http`, `https`, `ftp`, and `file`) is downloaded and read (#171, #172).
- **Random groups,** the **IMAGE** extension, and the **Conform** extension are created, verified, written, and tested against Sects. 4 to 6 of the standard, with the checksums (#62 to #81, #169).
- The `exponent` keyword of `Card` (#107), vectors of one type of HDU (#100), and the `heapoffset` keyword of a Bintable, which writes the gap before its heap (`THEAP`, #152).
- The scale and the offset of the data are applied in at least double precision (#58).

### Fixed and checked

- **Bintable:** the bit order, the widths of fields, strings, variable-length arrays, the heap and its gap, scaled floats, `TNULLn`, `TDIMn`, `TLMINn`, and `TDISPn` are read and checked against Sect. 7.3 (#90 to #94, #108 to #111, #152, #157, #158, #159, #169).
- **Table (ASCII):** the review of Sect. 7.2: matching the data to the fields by name, exact integers, `BigInt`, the digits of reals, and the limits of the size (#95 to #99, #112).
- **Image and Primary:** integer data are read exactly, and the unsigned types of Table 11, the empty arrays, BLANK, and the verification of the keywords are fixed (#65, #66, #89, #114, #115).
- **Header and cards:** the keyword lookup, `CONTINUE` cards, `END`, typed lists of cards, and the digits of the real values (#97, #156, #160, #161, #162).
- **Verification:** the mandatory keywords of each HDU, the order of the HDUs, the CHECKSUM and DATASUM keywords, the names and versions of extensions, and the fill of the last block (#56, #61 to #72, #80, #85 to #87, #168, #169).
- **Writes:** the data of a resized array, negative counts, and lazy data that were edited (#167).

### Performance

- A binary table is written a column at a time: 1e6 rows of 4 numeric columns takes 11 ms where it took 2039 ms, and cfitsio takes 137 ms (#170).
- The fixed-width columns of a Bintable are read a chunk of rows at a time, and the keywords are looked up without making strings (#102, #162).

### Documentation and infrastructure

- The docs site covers cards, compression, and world coordinates; the tests run from Julia 1.10 to nightly in CI (#52, #53, #54, #57, #83, #88, #165).
