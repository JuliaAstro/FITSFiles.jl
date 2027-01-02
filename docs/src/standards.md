# Standards

The keyword `standard` of `fits`, `read`, `HDU`, and `write` chooses how a file is read and written:

- `:cfitsio`, the default, reads and writes as CFITSIO 4.8.0 does, without its crashes, and warns when a file has something else. The
  [comparison](#Comparison-with-CFITSIO-4.8.0) below shows where the two differ.
- `:fitsv4` follows the FITS Standard 4.0. Reading a file with it logs a warning wherever FITSFiles finds that the file departs from what the Standard says
  *shall*, *must*, or *should* be. A record that the Standard does not allow is read as `:lenient` reads it. Many departures are in the data, and are reported
  only when the data are read, e.g., by `hdu.data`.
- `:lenient`, for reading only, reads whatever can be read, including every number that can be understood, and logs no warnings.

Writing something that the chosen standard does not allow is an error, unless `strict = false`.

## Differences between `:cfitsio` and `:fitsv4`

In these tables, *read* means that the record or value is accepted without a warning, *warning* that a warning is logged, *ignored* that the record or value is not
used, and *error* that it cannot be read. FITSFiles treats the HIERARCH convention as part of FITS 4.0.

### Records

| In the file | `:cfitsio` | `:fitsv4` |
|:--|:--|:--|
| Keyword in lower case, number with a lower-case exponent, tab, or string without a closing quote | Read | Warning; read as by `:lenient` |
| `KEY     =1`, with no space after `=` | Read as 1 | Warning; read as by `:lenient` |
| Tab in the keyword field, e.g., after `KEY` | Read as a space, with a warning | Warning; read as by `:lenient` |
| Control character or non-ASCII byte in a keyword field, e.g., `DÉTE` | Part of the name, with a warning; written only with `strict = false` | Warning; read as by `:lenient` |
| NUL in a keyword field, or a control character or non-ASCII byte after the eighth character of a name | Ignored, with a warning | Warning; read as by `:lenient` |
| `comment` or `history` in lower case, with or without `=` | Commentary | Warning |
| Equals sign that does not follow its keyword, e.g., `KE Y    = 1`, or `hierarch` in lower case | Ignored, with a warning (`:lenient` reads what it can) | Warning; read as by `:lenient` |
| Logical value `t` or `f` | Warning (`:lenient` reads it) | Warning; read as by `:lenient` |
| Tab in commentary text, e.g., of `COMMENT` | Read | Warning |
| Other control character in commentary text | Warning | Warning |
| Record without `= `, e.g., `BLANK      2` or `EXTNAME    'SCI'` | Commentary, with a warning if the keyword is of a scale or an undefined value | Value of the keyword, if it is mandatory or reserved, with a warning |
| `BLOCKED` in a primary header, commentary that begins with `= `, or no space before the slash of a comment | Read | Warning |

### Keywords and values

| In the file | `:cfitsio` | `:fitsv4` |
|:--|:--|:--|
| HIERARCH keyword with lower case or dots | Read | Warning; written only with `strict = false` |
| Repeated mandatory keyword, of which the first is used, or index with a leading zero (`CRVAL01`) | Warning | Warning |
| Other repeated keyword that has a value, e.g., `OBJECT` | Read | Warning |
| `EXTVER`, `EXTLEVEL`, or `WCSAXES` that is not written as an integer, e.g., `1.0` or `'1'` | Read as that integer, with a warning | Read as that integer, with a warning |
| Integer too large for an `Int64`, of a keyword other than `BZERO`, `TZEROn`, and `PZEROn` | Warning | Warning |
| `CONTINUE` after a keyword that the Standard defines, e.g., `OBJECT` | Read | Warning |
| Keyword that the type of HDU does not have, e.g., `PCOUNT` in a primary header, or `TFIELDS` in an image | Read | Warning |

### HDUs and files

| In the file | `:cfitsio` | `:fitsv4` |
|:--|:--|:--|
| `EXTEND` or `BLOCKED` in an extension; `BSCALE`, `BZERO`, `BUNIT`, `BLANK`, `DATAMIN`, or `DATAMAX` of a table | Warning | Warning |
| Last block that is short, so that CFITSIO cannot read the data | Warning | Warning |
| `IMAGE` extension with a `GCOUNT` greater than 1 | Image of the first group, with a warning | Conforming extension, with a warning |
| `XTENSION` of `IUEIMAGE`, `A3DTABLE`, or `3DTABLE` | Image or binary table | Conforming extension |
| `XTENSION` with blanks before its name, or `IMAGE` in lower case (`:lenient` reads every name in any case) | Extension of that name | Conforming extension, with a warning |
| Blank `XTENSION`, or `TABLE` or `BINTABLE` in lower case | Conforming extension, with a warning | Conforming extension, with a warning |
| `XTENSION` in a primary header, which begins with `SIMPLE` | Ignored, with a warning | Ignored, with a warning |
| `GROUPS` of `1` or `'T'` with `NAXIS1 = 0` | Random groups, with a warning | Random groups, with a warning |
| `NAXISn`, `TBCOLn`, `ZNAXISn`, or `ZTILEn` with an index beyond the number of axes or fields | Ignored, with a warning | Ignored, with a warning |
| Table with a `BITPIX`, `PCOUNT`, or `GCOUNT` other than that of the Standard | Error | Warning; read with the value of the Standard |
| `XTENSION` that is not a registered name | Read | Warning |
| Wrong `CHECKSUM` or `DATASUM` | Warning with `checksum = true` | Warning |
| `CHECKSUM` or `DATASUM` in only some of the HDUs of a file | Read | Warning |

### Scales and undefined values

| In the file | `:cfitsio` | `:fitsv4` |
|:--|:--|:--|
| `BLANK`, `DATAMIN`, or `DATAMAX` that is a word | Ignored, with a warning | Ignored, with a warning |
| `BSCALE` or `TSCALn` of 0 | Warning | Warning |
| Scale, zero, or undefined value (`BSCALE`, `BZERO`, `BLANK`, `TSCALn`, `TZEROn`, `TNULLn`) of an image or a column that is written as a string (`'2'`), with its keyword in lower case, with a lower-case `d` (`2d0`), or before a tab; `BLANK` or `TNULLn` that is not written as an integer (`2.0`) | Ignored, with a warning | Read as that number, with a warning |
| The same of a compressed image, for a string, a keyword in lower case, or a `BLANK` that is not written as an integer | Read | Read as that number, with a warning |
| Scale, zero, or undefined value that is not a number, e.g., `T` or `'two'` | Ignored, with a warning | Ignored, with a warning |
| `BSCALE` or `BZERO` of a quantized floating-point compressed image | Ignored, with a warning | Read |
| `PTYPEn`, `PSCALn`, `PZEROn`, or `ZBLANK` of the wrong type | Error | Ignored, with a warning |
| `BSCALE` or `BZERO` of floating-point data | Read | Warning |

### Tables

| In the file | `:cfitsio` | `:fitsv4` |
|:--|:--|:--|
| `TFORMn` in lower case or with leading spaces | Read | Read, with a warning |
| `TFORMn = 'rAw'` without `TDIMn` | r÷w strings of w characters | One string |
| NUL in a string of an ASCII table | Ends the string, with a warning | Kept, with a warning |
| Spaces in a numeric field of an ASCII table | Skipped | Skipped, with a warning |
| Format of real numbers of an ASCII table without decimals, e.g., `F8` | Read as `F8.0` | Read as `F8.0`, with a warning |
| Exponent letter in lower case in an ASCII table, e.g., `1.5e02` (`:lenient` reads it) | Error | Read, with a warning |
| Array longer than the emax of `TFORMn`, or bits after the end of a bit array | Warning | Warning |
| Other text in a numeric field of an ASCII table | Error | Missing value, with a warning |
| `TTYPEn` or another keyword of a field beyond `TFIELDS` | Read | Warning |
| `TDMINn`, `TDMAXn`, `TLMINn`, or `TLMAXn` of a field whose values are not numbers | Read | Warning |
| Real number of an ASCII table without a decimal point; empty array with an offset that is not 0 | Read | Warning when the data are read |
| Field of a table without a `TTYPEn`, or with a name that has characters other than letters, digits, and underscores | Read; an ASCII table has a warning of the characters | Warning |

### Compressed images and tables

| In the file | `:cfitsio` | `:fitsv4` |
|:--|:--|:--|
| Numeric `TSCALn` or `TZEROn` for the compressed bytes of a compressed image | Ignored, with a warning | Ignored, with a warning |
| Other number in a string, e.g., `ZBITPIX = '16'`; `ZBITPIX`, `ZNAXIS`, `ZNAXISn`, `ZTILEn`, or `ZDITHER0` that is a whole floating-point number, e.g., `16.0` | Read as that number, except that `ZNAXIS1` or `ZNAXIS2` of a compressed table is an error | Read as that number, with a warning |
| Name of a compression in lower case, e.g., `ZCMPTYPE = 'rice_1'` | Read, with a warning | Read, with a warning |
| `ZFORMn` or `ZCTYPn` of a compressed table in lower case (`:lenient` reads it) | Error | Error |
| `ZTILEn` that is not positive | Error | Warning; the image cannot be decompressed |
| Parameters of a compression that are missing or are not those of its algorithm; `COMPRESSED_DATA` of a type other than `B`, `I`, or `J` | Read | Warning |
| `ZPCOUNT` without a variable-length field, or `ZTHEAP` without a heap | Read | Warning |
| Mandatory keyword of a compressed image or table that is not in fixed format, e.g., `ZBITPIX = 16` | Warning | Warning |
| `FZTILELN` that is not an integer, or `FZALGOR` or `FZALGn` that is not a string | Warning | Warning |
| `ZCTYPn = 'GZIP_2'`, which shuffles bytes, of a logical, bit, or character column | Read | Warning |
| `ZTENSION` other than `IMAGE` or `IUEIMAGE`, or `ZSIMPLE = F` | Read | Warning |
| `FZALGOR` or `FZALGn` that is not an algorithm of a compressed table, or `FZTILELN` less than 1 | Read | Warning |
| `ZFORMn` or `ZCTYPn` beyond `TFIELDS` | Read | Warning |
| Column `ZSCALE` or `ZZERO` that is not of one `E` or `D`, `ZBLANK` that is not one integer, or `NULL_PIXEL_MASK` that is not arrays of integers | Read | Warning |

### Coordinates and time

| In the file | `:cfitsio` | `:fitsv4` |
|:--|:--|:--|
| `RA---NCP`, or `FELO`, `VELO`, or `FREQ` with `-LSR`, `-HEL`, or `-OBS` (AIPS) | Read as `SIN`, and as the types of the Standard | Not translated |
| SIP, TPV, TNX, ZPX, and the plate solutions of the DSS | Read | Read, with a warning |
| `MJDREFI` or `JDREFI` that is not an integer | Ignored, with a warning | Ignored, with a warning |
| `TIMESYS` that is not a time scale, or `TREFPOS` of the barycenter without `TDB` or `TCB` | Read | Warning |
| `TREFPOS` other than the observatory without `TREFDIR` or `PLEPHEM` | Read | Warning |
| Keyword such as `DATE-MAP` whose date has another form than that of `DATE-OBS` | Read | Warning |
| `CONTINUE` after a keyword of time, e.g., `TIMESYS` or `OBSORBIT` | Read | Warning |
| Leading space in a date, `TREFPOS`, `TREFDIR`, `TIMEUNIT`, or `TIMESYS` | Read | Warning |
| `EPOCH`, `EQUINOX`, and the other keywords of the coordinates of random groups | Read | Checked as those of a primary array |

Compressed images and tables differ in further ways, which are listed in [CFITSIO and the FITS Standard](@ref). For the syntax of a card under each standard,
see [Standards of a card](@ref).

## Mandatory keywords

The mandatory keywords of every HDU must be present, in order, and in fixed format (Sects. 4.4 and 7 of the Standard). A header that lacks a keyword without
which the data cannot be read is an error. Other departures give a warning when the file is read, and an error when it is written, unless `strict = false`. The
values of the columns of a table that is read or made are checked against `TDMINn` and `TDMAXn` in the same way.

### Files that `:cfitsio` rejects

With `:cfitsio`, a file that CFITSIO cannot open is an error, even if its data could be read. Such a file has one of these:

- `SIMPLE` or `XTENSION`, `BITPIX`, `NAXIS`, or a `NAXISn` that is not first, in order, and in upper case, or, in a table, compressed or not, `PCOUNT`,
  `GCOUNT`, or `TFIELDS` that does not follow them;
- a tab after the number of one of these keywords, of `PCOUNT` or `GCOUNT`, of `TBCOLn`, or, in a compressed HDU, of `ZBITPIX`, `ZNAXIS`, `ZNAXISn`,
  `ZVALn`, `ZTILELEN`, or `ZPCOUNT` (a tab after `NAXISn` of a table, with which CFITSIO runs out of memory, is only a warning);
- `TFORMn` of a table, compressed or not, or `TBCOLn` in lower case, or, in a compressed image, the `TTYPEn` of the column `COMPRESSED_DATA`,
  `GZIP_COMPRESSED_DATA`, or `ZZERO` in lower case (that of `ZSCALE` in lower case, with which CFITSIO reads other values, is only a warning);
- a `NAXIS1` of a binary table that is wider than its fields;
- a `ZNAXIS1` or `ZNAXIS2` of a compressed table that is not written as an integer;
- a compressed table without `ZPCOUNT`, or a `RICE_1` or `HCOMPRESS_1` image without `ZVAL1`, although the Standard gives absent parameters their defaults.

With `:fitsv4`, each of these is a warning instead, and a mandatory keyword or a keyword of a compression whose record the Standard does not allow, e.g., one
with a tab, is still read, so that the data can be. With `:fitsv4` and `:lenient`, a required integer that is written as a whole floating-point number or as a
string, e.g., `BITPIX = 16.0` or `'16'`, is read as that integer, with a warning with `:fitsv4`. With `:cfitsio`, it is an error.

### Missing keywords

Some missing keywords are recovered from the rest of the file, with a warning (`:lenient` gives none). Writing such an HDU is then an error unless
`strict = false`.

A `PCOUNT` or `GCOUNT` of random groups that has no value is treated as a missing one, whereas CFITSIO reads it as 0.

- A missing `PCOUNT` is the number that fits the size of the data, if only one does, and otherwise the number of the last `PTYPEn`, or 0, if the size fits it.
  Because the data are filled to 2880 bytes, the size is certain to give the number only if one parameter of all the groups takes at least 2880 bytes. A small
  file that has parameters without `PTYPEn` is therefore read with none, and its values are taken from the wrong places.
- A missing `GCOUNT` is the number that fits the size of the data, if only one does, and otherwise the number of the groups up to the last byte that is not
  zero, so trailing groups that are all zero are not read. It is 1 if the length of the file is not known.
- If both are missing, `PCOUNT` is the number of the last `PTYPEn`, and `GCOUNT` is then found as above. With no `PTYPEn`, they are 0 and 1.

Compression keywords are recovered as follows:

- A missing `ZNAMEi` of a parameter of `RICE_1` or `HCOMPRESS_1` that has its `ZVALi` is the name for that position (Tables 37 and 39 of the Standard), since
  CFITSIO takes the values by their positions.
- A missing `ZCTYPn` of a column of a compressed table cannot be recovered, since the bytes of `GZIP_1` and `GZIP_2` look alike. The file and its other HDUs
  are read, but reading the data of that table is an error. CFITSIO reads such a column as `GZIP_2`.

## Writing what was read

Reading does not change a file: a card, a `TFORMn`, or a name of `XTENSION` that a standard takes to mean something else is written as it was read, unless it
is changed, and the data of a table that are not changed are written as the bytes that they were read from.

An HDU that is made from data and the cards of another HDU takes only the scales, zeros, and undefined values that the data were read with. It does not take
the keywords that its type of HDU does not have. Its `XTENSION` is that of its own type, and if the cards are of another layout, e.g., those of an image used
for a table, the keywords of the structure and of the data of that layout, e.g., `BSCALE`, `TTYPEn`, or `ZCMPTYPE`, are left out. An HDU cannot be made
without data (`missing`) from the cards of another layout.

## Comparison with CFITSIO 4.8.0

This section compares what CFITSIO 4.8.0 and each standard read from altered or damaged files, as measured on 2026-12-31. Each value that was read was compared
with the value that had been written, so wrong values are found as well as errors. The files are:

- 1726 with an altered header: one record of the header of one of nine types of HDU changed at a time, and some other values;
- 48 with a value of `BSCALE` or `TSCALn` written in different ways;
- 13 with damaged or unusual data.

All are small files that FITSFiles wrote. The results therefore say nothing about keywords that these files do not have (e.g., those of world coordinates,
units, or time), about writing, or about files in general. For how the two write compressed data, see [Compression](compression.md).

| Cell | Meaning |
|:--|:--|
| reads | gives the values that were written |
| **other** | gives values other than those written; after some changes, e.g., a removed `TSCALn`, the written values cannot be recovered |
| as CFITSIO | gives the same other values as CFITSIO |
| fails | gives an error when the file is opened or the data are read |
| ⚠ | with a warning |

The types of HDU are abbreviated as primary (pri), image (img), ASCII table (tab), binary table (bin), binary table with a heap (heap), compressed image (zim),
compressed floating-point image (zfl), compressed table (ztab), and random groups (ran).

### Counts of the files with an altered header

| | CFITSIO | `:cfitsio` | `:fitsv4` | `:lenient` |
|:--|--:|--:|--:|--:|
| Reads the values as written | 545 | 596 | 1341 | 1341 |
| Reads other values | 116 | 46 | 76 | 76 |
| Does not read | 1065 | 1084 | 309 | 309 |

CFITSIO and all three standards agree on 838 of the 1726 files. The next three tables cover the others.

`:fitsv4` and CFITSIO read different values from an unaltered compressed floating-point image that CFITSIO wrote, since the text of the Standard uses other
random numbers ([Compression](compression.md)). For that type, "reads" for `:fitsv4` means the values that it reads from the unaltered file.

### Files that CFITSIO cannot read and the `:fitsv4` and `:lenient` syntax standards can (779 files)

| The record | Keywords (HDU types) | CFITSIO | `:cfitsio` | `:fitsv4` | `:lenient` |
|:--|:--|:--|:--|:--|:--|
| `= ` with no value | `XTENSION` (tab bin heap zim zfl ztab) | fails | fails | **other** ⚠ | **other** |
| `= ` with no value | `XTENSION` (img); `ZPCOUNT` (ztab); `ZVALn` (zim zfl) | fails | fails | reads ⚠ | reads |
| `= ` with no value | `THEAP` (ztab) | fails | reads ⚠ | reads ⚠ | reads |
| no `= ` | `BITPIX` (all); `GCOUNT`, `TFORMn` (tab bin heap zim zfl ztab); `NAXIS` (tab bin heap zim zfl ztab ran); `NAXISn`, `TFIELDS` (bin heap zim zfl ztab); `SIMPLE` (pri ran); `TBCOLn` (tab); `TTYPEn`, `ZBITPIX`, `ZCMPTYPE`, `ZNAXIS`, `ZVALn` (zim zfl); `XTENSION` (img tab bin heap zim zfl ztab); `ZCTYPn`, `ZFORMn`, `ZPCOUNT`, `ZTILELEN` (ztab); `ZNAXISn` (zim zfl ztab) | fails | fails | reads ⚠ | reads |
| no `= ` | `GCOUNT` (img) | fails | reads ⚠ | reads ⚠ | reads |
| record removed | `TFIELDS` (tab bin heap ztab) | fails | fails | **other** ⚠ | **other** |
| record removed | `GCOUNT`, `PCOUNT` (tab bin heap zim zfl ztab); `ZPCOUNT` (ztab); `ZVALn` (zim zfl) | fails | fails | reads ⚠ | reads |
| second copy, with another value, **before** it | `NAXISn` (pri img tab bin heap zfl ran); `SIMPLE` (ran); `XTENSION` (tab bin heap zim zfl ztab) | fails | fails | **other** ⚠ | **other** |
| second copy, with another value, **before** it | `BITPIX`, `GCOUNT`, `PCOUNT` (tab bin heap zim zfl ztab); `SIMPLE` (pri); `XTENSION` (img) | fails | fails | reads ⚠ | reads |
| second copy, with another value, **before** it | `TFORMn` (tab ztab); `ZFORMn`, `ZNAXISn` (ztab) | fails | reads ⚠ | reads ⚠ | reads |
| second copy, with another value, **after** it | `BITPIX`, `NAXIS`, `NAXISn` (all); `GCOUNT`, `PCOUNT` (tab bin heap zim zfl ztab); `SIMPLE` (pri ran); `XTENSION` (img tab bin heap zim zfl ztab) | fails | fails | reads ⚠ | reads |
| second copy, with another value, **after** it | `TBCOLn` (tab); `TFORMn` (tab bin heap zim zfl ztab) | fails | reads ⚠ | reads ⚠ | reads |
| record moved to the end of the header | `BITPIX`, `NAXIS`, `NAXISn` (all); `GCOUNT`, `PCOUNT`, `TFIELDS` (tab bin heap zim zfl ztab); `SIMPLE` (pri ran) | fails | fails | reads ⚠ | reads |
| keyword in lower case | `BITPIX`, `NAXIS`, `NAXISn` (all); `GCOUNT`, `PCOUNT`, `TFIELDS`, `TFORMn` (tab bin heap zim zfl ztab); `SIMPLE` (pri ran); `TBCOLn` (tab); `TTYPEn` (zim zfl) | fails | fails | reads ⚠ | reads |
| byte 0x01 in the keyword | `BITPIX`, `NAXIS`, `NAXISn` (all); `GCOUNT`, `PCOUNT`, `TFIELDS`, `TFORMn` (tab bin heap zim zfl ztab); `SIMPLE` (pri ran); `TBCOLn` (tab); `TTYPEn`, `ZBITPIX`, `ZCMPTYPE`, `ZNAXIS`, `ZVALn` (zim zfl); `XTENSION` (img tab bin heap zim zfl ztab); `ZCTYPn`, `ZFORMn`, `ZPCOUNT`, `ZTILELEN` (ztab); `ZNAXISn` (zim zfl ztab) | fails | fails | reads ⚠ | reads |
| byte 0xE9 in the keyword | `TFIELDS` (tab bin heap ztab); `XTENSION` (tab bin heap zim zfl ztab) | fails | fails | **other** ⚠ | **other** |
| byte 0xE9 in the keyword | `GCOUNT`, `PCOUNT` (tab bin heap zim zfl ztab); `XTENSION` (img); `ZPCOUNT` (ztab); `ZVALn` (zim zfl) | fails | fails | reads ⚠ | reads |
| tab before the value | `BITPIX`, `NAXIS`, `NAXISn` (all); `GCOUNT`, `PCOUNT` (img tab bin heap zim zfl ztab ran); `SIMPLE` (pri ran); `TBCOLn` (tab); `TFIELDS` (tab bin heap zim zfl ztab); `ZBITPIX`, `ZNAXIS`, `ZVALn` (zim zfl); `ZNAXISn` (zim zfl ztab); `ZPCOUNT`, `ZTILELEN` (ztab) | fails | fails | reads ⚠ | reads |
| tab after the value | `BITPIX`, `NAXIS` (all); `GCOUNT`, `PCOUNT` (img tab bin heap zim zfl ztab ran); `NAXISn` (pri img ran); `TBCOLn` (tab); `TFIELDS` (tab bin heap zim zfl ztab); `ZBITPIX`, `ZNAXIS`, `ZVALn` (zim zfl); `ZNAXISn` (zim zfl ztab); `ZPCOUNT`, `ZTILELEN` (ztab) | fails | fails | reads ⚠ | reads |
| tab before a string | `TFORMn` (tab bin heap zim zfl ztab); `TTYPEn`, `ZCMPTYPE` (zim zfl); `ZCTYPn`, `ZFORMn` (ztab); `ZQUANTIZ` (zfl) | fails | fails | reads ⚠ | reads |
| tab before a string | `XTENSION` (ztab) | fails | reads ⚠ | reads ⚠ | reads |
| number written as a string | `NAXISn` (ran) | fails | fails | **other** ⚠ | **other** |
| number written as a string | `BITPIX`, `NAXIS`, `NAXISn` (all); `GCOUNT`, `PCOUNT` (img tab bin heap zim zfl ztab ran); `TBCOLn` (tab); `TFIELDS` (tab bin heap zim zfl ztab); `ZNAXISn`, `ZPCOUNT` (ztab) | fails | fails | reads ⚠ | reads |
| integer written with `.0` | `BITPIX`, `NAXIS`, `NAXISn` (all); `GCOUNT`, `PCOUNT` (img tab bin heap zim zfl ztab ran); `TBCOLn` (tab); `TFIELDS` (tab bin heap zim zfl ztab); `ZNAXISn`, `ZPCOUNT` (ztab) | fails | fails | reads ⚠ | reads |
| byte 0x01 in a long HIERARCH name | `HIERARCH` (pri img) | fails | fails | reads ⚠ | reads |
| byte 0xE9 in a long HIERARCH name | `HIERARCH` (pri img) | fails | fails | reads ⚠ | reads |
| the value 0 | `ZDITHER0` (zfl); `ZNAXISn` (zim) | fails | fails | **other** ⚠ | **other** |
| the value 10001 | `ZDITHER0` (zfl) | fails | fails | **other** ⚠ | **other** |
| the value 20042 | `ZDITHER0` (zfl) | fails | fails | **other** ⚠ | **other** |
| the value 20042, on an integer image | `ZDITHER0` (zim) | fails | fails | reads ⚠ | reads |
| value ` ⇥ ⇥16` | `BITPIX` (pri) | fails | fails | reads ⚠ | reads |
| value `⇥ 'A2'` | `TFORMn` (tab) | fails | fails | reads ⚠ | reads |
| value `⇥ 'RICE_1'` | `ZCMPTYPE` (zim) | fails | fails | reads ⚠ | reads |
| value `⇥ 16` | `BITPIX` (pri); `ZBITPIX` (zim) | fails | fails | reads ⚠ | reads |
| value `⇥ 4` | `NAXISn` (pri) | fails | fails | reads ⚠ | reads |
| value `⇥ T` | `SIMPLE` (pri) | fails | fails | reads ⚠ | reads |
| value `⇥'RICE_1'` | `ZCMPTYPE` (zim) | fails | fails | reads ⚠ | reads |
| value `⇥T` | `SIMPLE` (pri) | fails | fails | reads ⚠ | reads |

### Files that CFITSIO reads wrongly and at least one of the three syntax standards handles differently (94 files)

| The record | Keywords (HDU types) | CFITSIO | `:cfitsio` | `:fitsv4` | `:lenient` |
|:--|:--|:--|:--|:--|:--|
| `= ` with no value | `NAXIS` (pri img); `NAXISn` (pri img tab bin heap ran); `TFIELDS` (tab); `TTYPEn` (zfl) | **other** | fails | fails | fails |
| `= ` with no value | `BSCALE` (pri img ran); `GCOUNT`, `PCOUNT` (ran); `THEAP` (zim); `TSCALn` (tab bin ztab) | **other** | reads ⚠ | reads ⚠ | reads |
| `= ` with no value | `ZDITHER0` (zfl) | **other** | as CFITSIO ⚠ | **other** ⚠ | as CFITSIO |
| no `= ` | `NAXIS` (pri img); `NAXISn` (pri img tab bin heap ran); `TTYPEn` (zfl) | **other** | fails | reads ⚠ | reads |
| no `= ` | `TFIELDS` (tab) | **other** | **other** ⚠ | reads ⚠ | reads |
| no `= ` | `GCOUNT`, `PCOUNT` (ran) | **other** | reads ⚠ | reads ⚠ | reads |
| no `= ` | `ZIMAGE` (zim zfl); `ZQUANTIZ` (zfl); `ZTABLE` (ztab) | **other** | as CFITSIO | reads ⚠ | reads |
| no `= ` | `GROUPS` (ran); `ZDITHER0` (zfl) | **other** | as CFITSIO ⚠ | reads ⚠ | reads |
| record removed | `TTYPEn` (zfl) | **other** | fails | fails | fails |
| record removed | `GCOUNT`, `PCOUNT` (ran) | **other** | reads ⚠ | reads ⚠ | reads |
| record removed | `ZDITHER0` (zfl) | **other** | as CFITSIO ⚠ | **other** ⚠ | as CFITSIO |
| second copy, with another value, **before** it | `ZDITHER0` (zfl) | **other** | as CFITSIO | **other** ⚠ | as CFITSIO |
| second copy, with another value, **after** it | `TTYPEn` (zfl) | **other** | fails | fails | fails |
| second copy, with another value, **after** it | `GCOUNT` (ran); `PCOUNT` (img ran); `TBCOLn` (tab) | **other** | reads ⚠ | reads ⚠ | reads |
| keyword in lower case | `GCOUNT`, `PCOUNT` (ran); `TTYPEn` (zfl); `ZIMAGE` (zim zfl) | **other** | reads ⚠ | reads ⚠ | reads |
| byte 0x01 in the keyword | `TTYPEn` (zfl) | **other** | fails | reads ⚠ | reads |
| byte 0x01 in the keyword | `GCOUNT`, `PCOUNT` (ran) | **other** | reads ⚠ | reads ⚠ | reads |
| byte 0x01 in the keyword | `GROUPS` (ran); `ZDITHER0`, `ZQUANTIZ` (zfl); `ZIMAGE` (zim zfl); `ZTABLE` (ztab) | **other** | as CFITSIO ⚠ | reads ⚠ | reads |
| byte 0xE9 in the keyword | `TTYPEn`, `ZDITHER0`, `ZQUANTIZ` (zfl) | **other** | fails | fails | fails |
| byte 0xE9 in the keyword | `GCOUNT`, `PCOUNT` (ran) | **other** | reads ⚠ | reads ⚠ | reads |
| tab before the value | `GROUPS` (ran); `ZDITHER0` (zfl); `ZIMAGE` (zim zfl); `ZTABLE` (ztab) | **other** | reads ⚠ | reads ⚠ | reads |
| tab after the value | `ZDITHER0` (zfl) | **other** | reads ⚠ | reads ⚠ | reads |
| tab before a string | `TTYPEn` (zfl); `XTENSION` (tab bin heap zim zfl) | **other** | reads ⚠ | reads ⚠ | reads |
| number written as a string | `GROUPS` (ran) | **other** | reads ⚠ | reads ⚠ | reads |
| the value `A1`, narrower than the strings | `TDISPn` (tab bin) | **other** | reads ⚠ | reads | reads |
| the value `A1`, narrower than the strings | `TDISPn` (ztab) | **other** | reads ⚠ | reads ⚠ | reads |
| value `⇥ 1234` | `ZDITHER0` (zfl) | **other** | **other** ⚠ | **other** ⚠ | **other** |
| value `⇥ T` | `GROUPS` (ran); `ZIMAGE` (zim) | **other** | reads ⚠ | reads ⚠ | reads |
| value `⇥T` | `ZIMAGE` (zim) | **other** | reads ⚠ | reads ⚠ | reads |

### Files that CFITSIO reads correctly and at least one of the three syntax standards does not (15 files)

| The record | Keywords (HDU types) | CFITSIO | `:cfitsio` | `:fitsv4` | `:lenient` |
|:--|:--|:--|:--|:--|:--|
| `= ` with no value | `NAXISn` (ran) | reads | fails | fails | fails |
| no `= ` | `NAXISn` (ran) | reads | fails | reads ⚠ | reads |
| second copy, with another value, **before** it | `ZBITPIX` (zim zfl); `ZNAMEn` (zim); `ZVALn` (zfl) | reads | fails | fails | fails |
| second copy, with another value, **before** it | `GCOUNT` (ran); `PCOUNT` (img); `TBCOLn` (tab); `ZIMAGE` (zim zfl); `ZTABLE` (ztab) | reads | **other** ⚠ | **other** ⚠ | **other** |
| second copy, with another value, **before** it | `GCOUNT` (img) | reads | reads ⚠ | **other** ⚠ | **other** |
| tab before the value | `ZVALn` (zfl) | reads | fails | reads ⚠ | reads |
| tab after the value | `ZVALn` (zfl) | reads | fails | reads ⚠ | reads |

### Values of `BSCALE` and `TSCALn`

Each cell gives the factor by which the data are scaled: ×2 is the intended result, and ×1 means that the factor was not applied. `BSCALE` of an image and
`TSCALn` of a binary table gave the same results.

| Value | CFITSIO | `:cfitsio` | `:fitsv4` | `:lenient` |
|:--|:--|:--|:--|:--|
| `2` | ×2 | ×2 | ×2 | ×2 |
| `2.0` | ×2 | ×2 | ×2 | ×2 |
| `2.` | ×2 | ×2 | ×2 | ×2 |
| `+2` | ×2 | ×2 | ×2 | ×2 |
| `2` in free format | ×2 | ×2 | ×2 | ×2 |
| `2.0E0` | ×2 | ×2 | ×2 | ×2 |
| `2.0D0` | ×2 | ×2 | ×2 | ×2 |
| `2.0e0` | ×2 | ×2 | ×2 ⚠ | ×2 |
| `2.0d0` | ×1 | ×1 ⚠ | ×2 ⚠ | ×2 |
| `'2'` | ×1 | ×1 ⚠ | ×2 ⚠ | ×2 |
| `'2.0'` | ×1 | ×1 ⚠ | ×2 ⚠ | ×2 |
| `=2`, no space | ×2 | ×2 | ×2 ⚠ | ×2 |
| `2 counts` | ×2 | ×2 | ×2 ⚠ | ×2 |
| `2 000` | ×2 | ×1 ⚠ | ×1 ⚠ | ×1 |
| `2,5` | ×1 | ×1 ⚠ | ×1 ⚠ | ×1 |
| `2.5.1` | ×1 | ×1 ⚠ | ×1 ⚠ | ×1 |
| `1 5` | ×1 | ×1 ⚠ | ×1 ⚠ | ×1 |
| `0x2` | ×2 | ×1 ⚠ | ×1 ⚠ | ×1 |
| `T` | ×1 | ×1 ⚠ | ×1 ⚠ | ×1 |
| `(2, 0)` | ×1 | ×1 ⚠ | ×1 ⚠ | ×1 |
| tab, then `2` | ×2 | ×2 | ×2 ⚠ | ×2 |
| `2`, then a tab | ×1 | ×1 ⚠ | ×2 ⚠ | ×2 |
| `2`, keyword in lower case | ×1 | ×1 ⚠ | ×2 ⚠ | ×2 |
| no value | **all zeros** | ×1 ⚠ | ×1 ⚠ | ×1 |

### Damaged and unusual data

| File | CFITSIO | `:cfitsio` | `:fitsv4` | `:lenient` |
|:--|:--|:--|:--|:--|
| Data cut short | fails | fails | fails | fails |
| No `END` record | fails | fails | fails | fails |
| Last block not filled to 2880 bytes; every data byte is there | fails | reads ⚠ | reads ⚠ | reads |
| 100 bytes after the last HDU | reads | reads ⚠ | reads ⚠ | reads |
| Compressed image with a `GZIP_1` tile of which only half is there | **hangs** (stopped after 60 s) | fails | fails | fails |
| Array descriptor that points beyond the heap | fails | reads that array as empty ⚠ | reads that array as empty ⚠ | reads that array as empty |
| `XTENSION = 'IUEIMAGE'` | reads as an image | reads as an image | reads as a conforming extension | reads as an image |
| `XTENSION = 'A3DTABLE'` on the header of an image | fails | fails | reads as a conforming extension | reads as a table with no fields |
| `IMAGE` with `GCOUNT = 2` and two groups of data | reads the first group only | reads the first group only ⚠ | reads both, as a conforming extension ⚠ | reads both, as a conforming extension |
| `IMAGE` with `PCOUNT = 4` | **other** (skips 4 pixels, as parameters) | raw data, as a conforming extension ⚠ | raw data, as a conforming extension ⚠ | raw data, as a conforming extension |
| Tab after `NAXIS1` of a table (measured with CFITSIO 4.7.0, not run again) | **exhausts memory** | reads ⚠ | reads ⚠ | reads |
