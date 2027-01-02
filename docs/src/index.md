# FITSFiles.jl

`FITSFiles.jl` is a Julia implementation of the Flexible Image Transport System (FITS) file IO standard.

A FITS file is a vector of header-data units (HDUs), where the header of an HDU is a vector of
[cards](cards.md), and `fits` reads the file.

## Standards

The keyword `standard` of `fits`, `read`, and `HDU` says what of a file is taken: `:cfitsio` (the default), `:fitsv4`, or, for reading only, `:lenient`. Each of the first two
takes its own behaviour, and warns when a file has something else. `:fitsv4` says whether a file is that of the FITS Standard: it warns of what the
Standard says shall, must, or should be, and reads a record that is not of the Standard as `:lenient` does. Many of its warnings are of the data,
and are logged when the data are read, e.g., `hdu.data`. Writing something that the standard does not have is an error, unless `check = false`. `:lenient` reads
whatever can be read, and warns of nothing.

`:lenient` uses every number that can be understood. An HDU that is made from data and the cards of another has only the scales, zeros, and undefined values that the data were read with.
It does not have the keywords of those cards that its type of HDU does not have: `XTENSION` is that of its type, and if the cards are of another layout, e.g., those of an image for a
table, the keywords of the structure and of the data of that layout, e.g., `BSCALE`, `TTYPEn`, or `ZCMPTYPE`, are left out. An HDU cannot be made without data (`missing`) from the cards
of another layout.

What is read is not changed by being read: a card, a `TFORMn`, or a name of `XTENSION` that is taken as another is written as it was read, unless it is changed, and the data of a
table that are not changed are written as the bytes that they were read from.

| | `:cfitsio` | `:fitsv4` |
|:--|:--|:--|
| Keyword in lower case, number with a lower case exponent, tab, string without a closing quote | is read | is a warning, and is read as `:lenient` reads it |
| `KEY     =1`, with no space after `=` | is 1 | is a warning, and is read as `:lenient` reads it |
| Tab in the keyword field, e.g., after `KEY` | is a space, with a warning | is a warning, and is read as `:lenient` reads it |
| Control character or byte that is not ASCII in a keyword field, e.g., `DÉTE` | is part of the name, with a warning, and is written only with `check = false` | is a warning, and is read as `:lenient` reads it |
| NUL in a keyword field, or such a byte after the eighth of a name | is a warning, and is not used | is a warning, and is read as `:lenient` reads it |
| `comment` or `history` in lower case, with or without `=` | is commentary text | is a warning |
| Record whose equals sign does not follow its keyword, e.g., `KE Y    = 1`, or `hierarch` in lower case | is a warning, and is not used (`:lenient` reads what it can) | is a warning, and is read as `:lenient` reads it |
| Logical `t` or `f` | is a warning (`:lenient` reads it) | is a warning, and is read as `:lenient` reads it |
| HIERARCH keyword with lower case or dots | is read | is a warning, and is not written without `check = false` |
| Mandatory keyword that is repeated (the first is used), index with a leading zero (`CRVAL01`) | is a warning | is a warning |
| Another keyword with a value that is repeated, e.g., `OBJECT` | is read | is a warning |
| `EXTVER`, `EXTLEVEL`, or `WCSAXES` that is not an integer, e.g., `1.0` or `'1'` | is that integer, with a warning | is that integer, with a warning |
| `BLANK`, `DATAMIN`, or `DATAMAX` that is a word | is a warning, and is not used | is a warning, and is not used |
| Integer of a header that an `Int64` does not hold, other than `BZERO`, `TZEROn`, and `PZEROn` | is a warning | is a warning |
| `EXTEND` or `BLOCKED` in an extension; `BSCALE`, `BZERO`, `BUNIT`, `BLANK`, `DATAMIN`, or `DATAMAX` of a table | is a warning | is a warning |
| `BSCALE` or `TSCALn` of 0 | is a warning | is a warning |
| A `TSCALn` or `TZEROn` that is a number, of the compressed bytes of a compressed image | is a warning, and is not used | is a warning, and is not used |
| `CONTINUE` for a keyword that the Standard defines, e.g., `OBJECT` | is read | is a warning |
| Last block that is short, so that CFITSIO cannot read the data | is a warning | is a warning |
| `IMAGE` extension with a `GCOUNT` of more than 1 | is the image of the first group, with a warning | is a warning, and is a conforming extension |
| `XTENSION` of `IUEIMAGE`, `A3DTABLE`, `3DTABLE` | is an image or a binary table | is a conforming extension |
| `XTENSION` with blanks before its name, or `IMAGE` in lower case (`:lenient` reads every name in any case) | is the extension of the name | is a warning, and is a conforming extension |
| `XTENSION` that is blank, or `TABLE` or `BINTABLE` in lower case | is a warning, and is a conforming extension | is a warning, and is a conforming extension |
| `XTENSION` in a primary header, which begins with `SIMPLE` | is a warning, and is not used | is a warning, and is not used |
| `GROUPS` of `1` or `'T'` with `NAXIS1 = 0` | is random groups, with a warning | is random groups, with a warning |
| `NAXISn`, `TBCOLn`, `ZNAXISn`, or `ZTILEn` whose index is beyond the number of axes or fields | is a warning, and is not used | is a warning, and is not used |
| `TFORMn` in lower case or with spaces before it | is read | is read, with a warning |
| Tab in commentary text, e.g., of `COMMENT` | is read | is a warning |
| Other control character in commentary text | is a warning | is a warning |
| `TFORMn = 'rAw'` without `TDIMn` | is r÷w strings of w characters | is one string |
| Scale, zero, or undefined value (`BSCALE`, `BZERO`, `BLANK`, `TSCALn`, `TZEROn`, `TNULLn`) of an image or a column that is a string, e.g., `'2'` | is a warning, and is not used | is that number, with a warning |
| The same with a keyword in lower case | is a warning, and is not used | is that number, with a warning |
| `BLANK` or `TNULLn` that is not written as an integer, e.g., `2.0` | is a warning, and is not used | is that integer, with a warning |
| The same three of a compressed image | is used | as above |
| `BSCALE`, `BZERO`, `BLANK`, `TSCALn`, `TZEROn`, or `TNULLn` with a lower case d, e.g., `2d0`, or followed by a tab | is a warning, and is not used | is that number, with a warning |
| The same that is not a number, e.g., `T` or `'two'` | is a warning, and is not used | is a warning, and is not used |
| Record without `= `, e.g., `BLANK      2` or `EXTNAME    'SCI'` | is commentary text, with a warning if it is of a scale or an undefined value | is the value of its keyword, if that is mandatory or reserved, with a warning |
| `BSCALE` or `BZERO` of a quantized floating-point compressed image | is a warning, and is not used | is used |
| Other numbers that are in a string, e.g., `ZBITPIX = '16'`, and `ZBITPIX`, `ZNAXIS`, `ZNAXISn`, `ZTILEn`, or `ZDITHER0` that is a whole floating-point number, e.g., `16.0` | is that number, but `ZNAXIS1` or `ZNAXIS2` of a compressed table is an error | is that number, with a warning |
| Names of the compression in lower case, e.g., `ZCMPTYPE = 'rice_1'` | is read, with a warning | is read, with a warning |
| NUL in a string of an ASCII table | ends the string, with a warning | is kept, with a warning |
| Spaces in a numeric field of an ASCII table | are not counted | are not counted, with a warning |
| Format of real numbers of an ASCII table without decimals, e.g., `F8` | is `F8.0` | is `F8.0`, with a warning |
| Exponent letter in lower case in an ASCII table, e.g., `1.5e02` (`:lenient` reads it) | is an error | is read, with a warning |
| `ZFORMn` or `ZCTYPn` of a compressed table in lower case (`:lenient` reads it) | is an error | is an error |
| Array longer than the emax of `TFORMn`, bits after the end of a bit array | is a warning | is a warning |
| `RA---NCP`, and `FELO`, `VELO`, `FREQ` with `-LSR`, `-HEL`, or `-OBS` (AIPS) | are read as `SIN`, and as the types of the Standard | are not translated |
| SIP, TPV, TNX, ZPX, and the plate solutions of the DSS | are read | are read, with a warning |
| Table with a `BITPIX`, `PCOUNT`, or `GCOUNT` that is not that of the Standard | is an error | is a warning, and is read as that of the Standard |
| `PTYPEn`, `PSCALn`, `PZEROn`, or `ZBLANK` of the wrong type | is an error | is a warning, and is not used |
| Numeric field of an ASCII table with other text | is an error | is a warning, and is missing |
| `ZTILEn` that is not positive | is an error | is a warning, and the image cannot be decompressed |
| `MJDREFI` or `JDREFI` that is not an integer | is a warning, and is not used | is a warning, and is not used |
| `XTENSION` that is not a registered name | is read | is a warning |
| `BLOCKED` in a primary header, commentary that begins with `= `, no space before the slash of a comment | is read | is a warning |
| `TTYPEn` and the other keywords of a field beyond `TFIELDS` | is read | is a warning |
| `TDMINn`, `TDMAXn`, `TLMINn`, or `TLMAXn` of a field whose values are not numbers | is read | is a warning |
| `TIMESYS` that is not a time scale; `TREFPOS` of the barycenter without `TDB` or `TCB` | is read | is a warning |
| `TREFPOS` other than the observatory without `TREFDIR` or `PLEPHEM` | is read | is a warning |
| Parameters of a compression that are missing or are not those of its algorithm; `COMPRESSED_DATA` of another type than `B`, `I`, or `J` | is read | is a warning |
| `ZPCOUNT` without a variable-length field, `ZTHEAP` without a heap | is read | is a warning |
| Real number of an ASCII table without a decimal point, empty array with an offset that is not 0 | is read | is a warning when the data are read |
| Wrong `CHECKSUM` or `DATASUM` | is a warning with `checksum = true` | is a warning |
| `CHECKSUM` or `DATASUM` in only some of the HDUs of a file | is read | is a warning |
| Field of a table with no `TTYPEn`, or a name of other characters than letters, digits, and underscores | is read; an ASCII table has a warning of the characters | is a warning |
| `BSCALE` or `BZERO` of floating-point data | is read | is a warning |
| Mandatory keyword of a compressed image or table that is not in fixed format, e.g., `ZBITPIX = 16` | is a warning | is a warning |
| `FZTILELN` that is not an integer, `FZALGOR` or `FZALGn` that is not a string | is a warning | is a warning |
| `ZCTYPn = 'GZIP_2'`, which shuffles bytes, of a logical, bit, or character column | is read | is a warning |
| Keyword such as `DATE-MAP` whose value has a date of another form than that of `DATE-OBS` | is read | is a warning |
| `ZTENSION` other than `IMAGE` or `IUEIMAGE`, `ZSIMPLE = F` | is read | is a warning |
| Keyword that a type of HDU does not have, e.g., `PCOUNT` in a primary header, or `TFIELDS` in an image | is read | is a warning |
| `CONTINUE` after a keyword of the time, e.g., `TIMESYS` or `OBSORBIT` | is read | is a warning |
| `FZALGOR` or `FZALGn` that is not an algorithm of a compressed table, `FZTILELN` less than 1 | is read | is a warning |
| `ZFORMn` or `ZCTYPn` beyond `TFIELDS` | is read | is a warning |
| Leading space in a date, `TREFPOS`, `TREFDIR`, `TIMEUNIT`, or `TIMESYS` | is read | is a warning |
| `EPOCH`, `EQUINOX`, and the other keywords of the coordinates of random groups | are read | are checked as those of a primary array |
| Column `ZSCALE` or `ZZERO` of another format than one `E` or `D`, `ZBLANK` than one integer, `NULL_PIXEL_MASK` than arrays of integers | is read | is a warning |

The mandatory keywords of each HDU must all be present, in order, and in fixed format (Sects. 4.4 and 7). A header without one that the data cannot be
read without is an error. Other departures are warnings, and errors when written, unless `check = false`. The values of the columns of a table that are
read or made are held to `TDMINn` and `TDMAXn` in the same way.

With `:cfitsio`, a file that CFITSIO does not open is an error when it is read, though the data could be read:

- `SIMPLE` or `XTENSION`, `BITPIX`, `NAXIS`, and the `NAXISn` not first, in order, and in upper case, and, for a table, compressed or not, `PCOUNT`, `GCOUNT`, and `TFIELDS` after them;
- a tab after the number of one of these, of `PCOUNT` or `GCOUNT`, of `TBCOLn`, or of `ZBITPIX`, `ZNAXIS`, `ZNAXISn`, `ZVALn`, `ZTILELEN`, or `ZPCOUNT` of a compressed HDU. A tab after `NAXISn` of a table, which CFITSIO runs out of memory on, is a warning;
- `TFORMn` of a table, compressed or not, or `TBCOLn` in lower case, and, of a compressed image, the `TTYPEn` of the columns `COMPRESSED_DATA`, `GZIP_COMPRESSED_DATA`, or `ZZERO` in lower case. That of `ZSCALE` in lower case, with which CFITSIO reads other values, is a warning;
- a `NAXIS1` that is wider than the fields of a binary table;
- `ZNAXIS1` or `ZNAXIS2` of a compressed table that is not written as an integer;
- `ZPCOUNT` missing in a compressed table, or `ZVAL1` missing in a compressed image of `RICE_1` or `HCOMPRESS_1`, though the Standard gives the parameters that are absent their defaults.

Some keywords that are missing are read from what the file has, with a warning (`:lenient` gives none). Writing is then an error unless `check = false`.

A `PCOUNT` or `GCOUNT` of random groups that has no value is found as a missing one is. CFITSIO reads it as 0. With neither count, `PCOUNT` is the number of the last `PTYPEn`, and `GCOUNT` is then found as below. With no `PTYPEn`, they are 0 and 1.

- `PCOUNT` of random groups is the number that the size of the data fits, if only one does, or else the number of the last `PTYPEn` or 0, if the size fits it. Since the data are filled to 2880 bytes, the size says the number only if a parameter of all the groups is 2880 bytes or more. A small file that has parameters without `PTYPEn` is read with none, and its values are those of other places.
- `GCOUNT` of random groups is the number that the size of the data fits, if only one does, or else the number of the groups up to the last byte that is not zero, so trailing groups that are all zero are not read.
- With neither, `PCOUNT` is the number of the last `PTYPEn` or 0, and `GCOUNT` is 1.
- `ZNAMEi` of a parameter of `RICE_1` or `HCOMPRESS_1` that has its `ZVALi` is the name of that place (Tables 37 and 39), as CFITSIO takes the values by their places.
- `ZCTYPn` of a column of a compressed table cannot be known, since the bytes of `GZIP_1` and `GZIP_2` are alike, so the file and its other HDUs are read, and the data of the table are an error. CFITSIO reads such a column as `GZIP_2`.

With `:fitsv4`, each of the items that `:cfitsio` does not open is a warning, and a mandatory keyword or one of a compression whose record is not that of the standard, e.g., with a tab, is read so that the data can be. With `:fitsv4` and `:lenient`,
a required integer that is a whole floating-point number or a string, e.g., `BITPIX = 16.0` or `'16'`, is that integer, with a warning with `:fitsv4`. With `:cfitsio`, it is an error.

The HIERARCH convention is taken to be part of FITS 4.0. Compressed images and tables differ in more ways, see [CFITSIO and the FITS Standard](compression.md#CFITSIO-and-the-FITS-Standard).

```@autodocs
Modules = [FITSFiles]
Pages = ["FITSFiles.jl", "fitscore.jl", "hdu.jl", "util/verify.jl", "util/scale.jl", "format.jl", "util/lazyarray.jl", "util/scaledarray.jl", "util/mappedarray.jl", "util/display.jl", "field.jl",
         "hdu/primary.jl", "hdu/conform.jl", "hdu/random.jl", "hdu/image.jl", "hdu/table.jl",
         "hdu/bintable.jl", "hdu/zimage.jl", "hdu/ztable.jl", "card/types.jl", "card/numbers.jl",
         "card/constructor.jl", "card/values.jl", "card/parse.jl", "util/units.jl"]
```
