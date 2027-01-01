# CFITSIO 4.8.0 and FITSFiles

What CFITSIO 4.8.0 and each `standard` of FITSFiles read of files that are altered or damaged, measured on 2026-12-31. The values that each gives are compared with those
that were written, so a wrong value is found, not only an error.

The files are:

- 1726 with an altered header: each record of the header of nine types of HDU changed in one way at a time, and some other values;
- 48 with a value of `BSCALE` or `TSCALn` written in different ways;
- 13 with damaged or unusual data.

They are small files that FITSFiles wrote, so the results say nothing of keywords that they do not have (e.g., the world coordinates, units, or times), of writing, or of
every file that there is. For how the two write compressed data, see [Compression](compression.md).

| Cell | Meaning |
|:--|:--|
| reads | gives the values that were written |
| **other** | gives values that are not those that were written; after some changes, e.g., a removed `TSCALn`, no other values can be had |
| as CFITSIO | gives the same other values as CFITSIO |
| fails | gives an error when the file is opened or the data are read |
| ⚠ | with a warning |

The types of HDU are primary (pri), image (img), ASCII table (tab), binary table (bin), binary table with a heap (heap), compressed image (zim), compressed floating-point
image (zfl), compressed table (ztab), and random groups (ran).

## Counts of the files with an altered header

| | CFITSIO | `:cfitsio` | `:fitsv4` | `:lenient` |
|:--|--:|--:|--:|--:|
| Reads the values as written | 545 | 598 | 1297 | 1298 |
| Reads other values | 116 | 46 | 92 | 88 |
| Does not read | 1065 | 1082 | 337 | 340 |

CFITSIO and all three standards agree on 861 of the 1726 files. The three tables that follow have the others.

`:fitsv4` reads an unaltered compressed floating-point image of CFITSIO with other values than CFITSIO, since the text of the Standard uses other random numbers
([Compression](compression.md)). For that type, "reads" of `:fitsv4` means the values that it reads of the unaltered file.

## CFITSIO does not read, and a standard of FITSFiles does (755 files)

| The record | Keywords (HDU types) | CFITSIO | `:cfitsio` | `:fitsv4` | `:lenient` |
|:--|:--|:--|:--|:--|:--|
| `= ` with no value | `XTENSION` (tab bin heap zim zfl ztab) | fails | fails | **other** ⚠ | **other** |
| `= ` with no value | `XTENSION` (img); `ZPCOUNT` (ztab); `ZVALn` (zim zfl) | fails | fails | reads ⚠ | reads |
| `= ` with no value | `THEAP` (ztab) | fails | reads ⚠ | reads ⚠ | reads |
| no `= ` | `ZVALn` (zim) | fails | fails | fails | reads |
| no `= ` | `XTENSION` (tab bin heap zim zfl ztab) | fails | fails | **other** ⚠ | **other** |
| no `= ` | `BITPIX` (all); `GCOUNT` (tab bin heap zim zfl ztab); `NAXIS` (tab bin heap zim zfl ztab ran); `NAXISn`, `TFIELDS` (bin heap zim zfl ztab); `SIMPLE` (pri ran); `TBCOLn` (tab); `XTENSION` (img); `ZBITPIX`, `ZNAXIS`, `ZVALn` (zim zfl); `ZNAXISn` (zim zfl ztab); `ZPCOUNT`, `ZTILELEN` (ztab) | fails | fails | reads ⚠ | reads |
| no `= ` | `GCOUNT` (img) | fails | reads ⚠ | reads ⚠ | reads |
| record removed | `TFIELDS` (tab bin heap ztab) | fails | fails | **other** ⚠ | **other** |
| record removed | `GCOUNT`, `PCOUNT` (tab bin heap zim zfl ztab); `ZPCOUNT` (ztab); `ZVALn` (zim zfl) | fails | fails | reads ⚠ | reads |
| second copy, with another value, **before** it | `NAXISn` (pri img tab bin heap zfl ran); `SIMPLE` (ran); `XTENSION` (tab bin heap zim zfl ztab) | fails | fails | **other** ⚠ | **other** |
| second copy, with another value, **before** it | `BITPIX`, `PCOUNT` (tab bin heap zim zfl ztab); `GCOUNT` (bin heap zim zfl ztab); `SIMPLE` (pri); `XTENSION` (img) | fails | fails | reads ⚠ | reads |
| second copy, with another value, **before** it | `TFORMn` (tab ztab); `ZFORMn`, `ZNAXISn` (ztab) | fails | reads ⚠ | reads ⚠ | reads |
| second copy, with another value, **after** it | `BITPIX`, `NAXIS`, `NAXISn` (all); `GCOUNT`, `PCOUNT` (tab bin heap zim zfl ztab); `SIMPLE` (pri ran); `XTENSION` (img tab bin heap zim zfl ztab) | fails | fails | reads ⚠ | reads |
| second copy, with another value, **after** it | `TBCOLn` (tab); `TFORMn` (tab bin heap zim zfl ztab) | fails | reads ⚠ | reads ⚠ | reads |
| record moved to the end of the header | `BITPIX`, `NAXIS`, `NAXISn` (all); `GCOUNT`, `PCOUNT`, `TFIELDS` (tab bin heap zim zfl ztab); `SIMPLE` (pri ran) | fails | fails | reads ⚠ | reads |
| keyword in lower case | `BITPIX`, `NAXIS`, `NAXISn` (all); `GCOUNT`, `PCOUNT`, `TFIELDS`, `TFORMn` (tab bin heap zim zfl ztab); `SIMPLE` (pri ran); `TBCOLn` (tab); `TTYPEn` (zim zfl) | fails | fails | reads ⚠ | reads |
| byte 0x01 in the keyword | `XTENSION` (tab bin heap zim zfl ztab) | fails | fails | **other** ⚠ | **other** |
| byte 0x01 in the keyword | `BITPIX`, `NAXIS`, `NAXISn` (all); `GCOUNT`, `PCOUNT`, `TFIELDS`, `TFORMn` (tab bin heap zim zfl ztab); `SIMPLE` (pri ran); `TBCOLn` (tab); `TTYPEn`, `ZBITPIX`, `ZNAXIS`, `ZVALn` (zim zfl); `XTENSION` (img); `ZCTYPn`, `ZFORMn`, `ZPCOUNT` (ztab); `ZNAXISn` (zim zfl ztab) | fails | fails | reads ⚠ | reads |
| byte 0xE9 in the keyword | `TFIELDS` (tab bin heap ztab); `XTENSION` (tab bin heap zim zfl ztab) | fails | fails | **other** ⚠ | **other** |
| byte 0xE9 in the keyword | `GCOUNT`, `PCOUNT` (tab bin heap zim zfl ztab); `XTENSION` (img); `ZPCOUNT` (ztab); `ZVALn` (zim zfl) | fails | fails | reads ⚠ | reads |
| tab before the value | `BITPIX`, `NAXIS`, `NAXISn` (all); `GCOUNT`, `PCOUNT` (img tab bin heap zim zfl ztab ran); `SIMPLE` (pri ran); `TBCOLn` (tab); `TFIELDS` (tab bin heap zim zfl ztab); `ZBITPIX`, `ZNAXIS`, `ZVALn` (zim zfl); `ZNAXISn` (zim zfl ztab); `ZPCOUNT`, `ZTILELEN` (ztab) | fails | fails | reads ⚠ | reads |
| tab after the value | `BITPIX`, `NAXIS` (all); `GCOUNT`, `PCOUNT` (img tab bin heap zim zfl ztab ran); `NAXISn` (pri img ran); `TBCOLn` (tab); `TFIELDS` (tab bin heap zim zfl ztab); `ZBITPIX`, `ZNAXIS`, `ZVALn` (zim zfl); `ZNAXISn` (zim zfl ztab); `ZPCOUNT`, `ZTILELEN` (ztab) | fails | fails | reads ⚠ | reads |
| tab before a string | `TFORMn` (tab bin heap zim zfl ztab); `TTYPEn`, `ZCMPTYPE` (zim zfl); `ZCTYPn`, `ZFORMn` (ztab); `ZQUANTIZ` (zfl) | fails | fails | reads ⚠ | reads |
| tab before a string | `XTENSION` (ztab) | fails | reads ⚠ | reads ⚠ | reads |
| number written as a string | `NAXISn` (ran) | fails | fails | **other** ⚠ | **other** |
| number written as a string | `BITPIX`, `NAXIS`, `NAXISn` (all); `GCOUNT`, `PCOUNT` (img tab bin heap zim zfl ztab ran); `TBCOLn` (tab); `TFIELDS` (tab bin heap zim zfl ztab); `ZPCOUNT` (ztab) | fails | fails | reads ⚠ | reads |
| number written as a string | `ZNAXISn` (ztab) | fails | reads | reads ⚠ | reads |
| integer written with `.0` | `BITPIX`, `NAXIS`, `NAXISn` (all); `GCOUNT`, `PCOUNT` (img tab bin heap zim zfl ztab ran); `TBCOLn` (tab); `TFIELDS` (tab bin heap zim zfl ztab); `ZPCOUNT` (ztab) | fails | fails | reads ⚠ | reads |
| integer written with `.0` | `ZNAXISn` (ztab) | fails | reads | reads ⚠ | reads |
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

## CFITSIO reads other values, and a standard differs from it (94 files)

| The record | Keywords (HDU types) | CFITSIO | `:cfitsio` | `:fitsv4` | `:lenient` |
|:--|:--|:--|:--|:--|:--|
| `= ` with no value | `GCOUNT`, `PCOUNT` (ran); `NAXIS` (pri img); `NAXISn` (pri img tab bin heap ran); `TFIELDS` (tab); `TTYPEn` (zfl) | **other** | fails | fails | fails |
| `= ` with no value | `BSCALE` (pri img ran); `THEAP` (zim); `TSCALn` (tab bin ztab) | **other** | reads ⚠ | reads ⚠ | reads |
| `= ` with no value | `ZDITHER0` (zfl) | **other** | as CFITSIO ⚠ | **other** ⚠ | as CFITSIO |
| no `= ` | `TTYPEn` (zfl) | **other** | fails | fails | fails |
| no `= ` | `NAXIS` (pri img); `NAXISn` (pri img tab bin heap ran) | **other** | fails | reads ⚠ | reads |
| no `= ` | `TFIELDS` (tab) | **other** | **other** ⚠ | reads ⚠ | reads |
| no `= ` | `GCOUNT`, `PCOUNT` (ran) | **other** | reads ⚠ | reads ⚠ | reads |
| no `= ` | `ZIMAGE` (zim zfl); `ZTABLE` (ztab) | **other** | as CFITSIO | reads ⚠ | reads |
| no `= ` | `ZQUANTIZ` (zfl) | **other** | as CFITSIO | as CFITSIO ⚠ | fails |
| no `= ` | `ZDITHER0` (zfl) | **other** | as CFITSIO ⚠ | **other** ⚠ | reads |
| no `= ` | `GROUPS` (ran) | **other** | as CFITSIO ⚠ | reads ⚠ | reads |
| record removed | `TTYPEn` (zfl) | **other** | fails | fails | fails |
| record removed | `GCOUNT`, `PCOUNT` (ran) | **other** | reads ⚠ | reads ⚠ | reads |
| record removed | `ZDITHER0` (zfl) | **other** | as CFITSIO ⚠ | **other** ⚠ | as CFITSIO |
| second copy, with another value, **before** it | `ZDITHER0` (zfl) | **other** | as CFITSIO | **other** ⚠ | as CFITSIO |
| second copy, with another value, **after** it | `TTYPEn` (zfl) | **other** | fails | fails | fails |
| second copy, with another value, **after** it | `GCOUNT` (ran); `PCOUNT` (img ran); `TBCOLn` (tab) | **other** | reads ⚠ | reads ⚠ | reads |
| keyword in lower case | `GCOUNT`, `PCOUNT` (ran); `TTYPEn` (zfl); `ZIMAGE` (zim zfl) | **other** | reads ⚠ | reads ⚠ | reads |
| byte 0x01 in the keyword | `TTYPEn` (zfl) | **other** | fails | reads ⚠ | reads |
| byte 0x01 in the keyword | `GCOUNT`, `PCOUNT` (ran) | **other** | reads ⚠ | reads ⚠ | reads |
| byte 0x01 in the keyword | `ZDITHER0` (zfl) | **other** | as CFITSIO ⚠ | **other** ⚠ | fails |
| byte 0x01 in the keyword | `GROUPS` (ran); `ZIMAGE` (zim zfl); `ZTABLE` (ztab) | **other** | as CFITSIO ⚠ | reads ⚠ | reads |
| byte 0x01 in the keyword | `ZQUANTIZ` (zfl) | **other** | as CFITSIO ⚠ | as CFITSIO ⚠ | fails |
| byte 0xE9 in the keyword | `TTYPEn`, `ZDITHER0`, `ZQUANTIZ` (zfl) | **other** | fails | fails | fails |
| byte 0xE9 in the keyword | `GCOUNT`, `PCOUNT` (ran) | **other** | reads ⚠ | reads ⚠ | reads |
| tab before the value | `GROUPS` (ran); `ZTABLE` (ztab) | **other** | reads | reads ⚠ | reads |
| tab before the value | `ZDITHER0` (zfl); `ZIMAGE` (zim zfl) | **other** | reads ⚠ | reads ⚠ | reads |
| tab after the value | `ZDITHER0` (zfl) | **other** | reads ⚠ | reads ⚠ | reads |
| tab before a string | `TTYPEn` (zfl); `XTENSION` (tab bin heap zim zfl) | **other** | reads ⚠ | reads ⚠ | reads |
| number written as a string | `GROUPS` (ran) | **other** | reads ⚠ | reads ⚠ | reads |
| the value `A1`, narrower than the strings | `TDISPn` (tab bin) | **other** | reads ⚠ | reads | reads |
| the value `A1`, narrower than the strings | `TDISPn` (ztab) | **other** | reads ⚠ | reads ⚠ | reads |
| value `⇥ 1234` | `ZDITHER0` (zfl) | **other** | **other** ⚠ | **other** ⚠ | **other** |
| value `⇥ T` | `GROUPS` (ran); `ZIMAGE` (zim) | **other** | reads ⚠ | reads ⚠ | reads |
| value `⇥T` | `ZIMAGE` (zim) | **other** | reads ⚠ | reads ⚠ | reads |

## CFITSIO reads the values, and a standard of FITSFiles does not (16 files)

| The record | Keywords (HDU types) | CFITSIO | `:cfitsio` | `:fitsv4` | `:lenient` |
|:--|:--|:--|:--|:--|:--|
| `= ` with no value | `NAXISn` (ran) | reads | fails | fails | fails |
| no `= ` | `NAXISn` (ran) | reads | fails | reads ⚠ | reads |
| no `= ` | `ZNAMEn` (zim) | reads | reads ⚠ | reads ⚠ | fails |
| second copy, with another value, **before** it | `ZBITPIX` (zim zfl); `ZNAMEn` (zim); `ZVALn` (zfl) | reads | fails | fails | fails |
| second copy, with another value, **before** it | `GCOUNT` (ran); `PCOUNT` (img); `TBCOLn` (tab); `ZIMAGE` (zim zfl); `ZTABLE` (ztab) | reads | **other** ⚠ | **other** ⚠ | **other** |
| second copy, with another value, **before** it | `GCOUNT` (img) | reads | reads ⚠ | **other** ⚠ | **other** |
| tab before the value | `ZVALn` (zfl) | reads | fails | reads ⚠ | reads |
| tab after the value | `ZVALn` (zfl) | reads | fails | reads ⚠ | reads |

## Values of `BSCALE` and `TSCALn`

The factor by which the data are scaled: ×2 is the value that was meant, and ×1 that the data are not scaled by 2. `BSCALE` of an image and `TSCALn` of a binary table gave the
same results.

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
| `=2`, no space | ×2 | ×2 | ×1 ⚠ | ×2 |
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

## Damaged and unusual data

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
