# Compression

The tiles of a compressed image or binary table are compressed by an algorithm (Sect. 10 of the FITS standard), which `ZCMPTYPE` names. A compression type has everything that its
algorithm needs as its fields and type parameters, so every `encode` and `decode` has two arguments: the compression type, and the data of the tile for `encode`, or its compressed
buffer for `decode`. The method that is called is that of the type. The parameters of the header are fields (`BLOCKSIZE` of `Rice`, `SCALE` and `SMOOTH` of `HCompress`), the type of the values
(`BITPIX`) is a type parameter (`Rice{Int32}`, `Gzip{Float32}`), and the number of pixels of the tile (`ZTILE`), which the compressed bytes of `Rice` and `PLIO` do not say, is a field `npix`.

```julia
julia> using FITSFiles: Rice, encode, decode

julia> data = Int32[10, 12, 11, 15, 15, 14, 100, 3];

julia> rice = Rice{Int32}(; blocksize = 32, npix = length(data));

julia> bytes = encode(rice, data);

julia> decode(rice, bytes)
8-element Vector{Int32}:
  10
  12
  11
  15
  15
  14
 100
   3
```

The compression types of the algorithms that are implemented are `Rice` (`RICE_1`), `Gzip` (`GZIP_1`, and `GZIP_2` if the bytes are shuffled), `PLIO` (`PLIO_1`), `HCompress`
(`HCOMPRESS_1`), and `NoCompression` (`NOCOMPRESS`). The bytes of `Gzip` and `NoCompression` are those of the values in the big-endian order of FITS, and a gzip stream is read by the `gzip`
program. The compressed buffer of `PLIO` is a vector of 16-bit integers, and the others are bytes. The image of `HCompress` is a matrix of `Int32` whose first axis is the fast one, with the dimensions and the scale in its bytes, and its failures are an `HCompressError`.

```@docs
FITSFiles.CompressionType
FITSFiles.Rice
FITSFiles.Gzip
FITSFiles.NoCompression
FITSFiles.PLIO
FITSFiles.HCompress
FITSFiles.HCompressError
FITSFiles.encode
FITSFiles.encode!
FITSFiles.decode
FITSFiles.decode!
FITSFiles.Workspace
FITSFiles.gunzip
FITSFiles.uncompress
```

The encoders work in one pass, for speed: the bits of `Rice` and `HCompress` and the codes of `PLIO` are put in an array of the largest size that they can have, from which those that are filled are
copied to the array that is returned. `NoCompression` fills its array directly, and `Gzip` compresses with zlib (`Zlib_jll`) from a buffer of 2 kilobytes. `HCompress` also makes the copy of the image
that its transform changes, and the buffers of its quadtrees, which a `FITSFiles.Workspace` keeps. The decoders allocate the array that they return (`Gzip` reads its size from the end of the stream, and inflates into it).

`FITSFiles.encode!` compresses into a buffer that it is given, and `FITSFiles.decode!` decompresses into an array that it is given. Both reuse a `FITSFiles.Workspace`, which is how the tiles of an image
or a table are written and read, one workspace for each task.

The bytes of `Rice` (825 tiles of 1 to 257 pixels, in blocks of 1 to 32, of 8-, 16- and 32-bit integers), the list of `PLIO` (196 tiles, of values as large as 30000) and the bytes of `HCompress` are those of `fits_rcomp`,
`pl_p2li` and `fits_hcompress` of cfitsio for every tile that was compared, and for `HCompress` (575 images of 1 to 200 pixels per side, of 5 kinds of values, and 5 scales, and 648 more images of 3 types, 7 tile sizes, 4 noises, and 9 scales, which are multiples of the noise, divisors, and 0), and cfitsio decodes the
images that are written here, smoothed or not. The values of `PLIO` are the integers from 0 to 2^24, as the standard says (320 more tiles of up to 40000 pixels, of values as large as 2^24, are the lists of `pl_p2li` too), which `decode` gives as `Int32`; a value that is outside the range is an error.

## Tile-compressed images

A compressed image (`ZIMAGE = T`, Sect. 10.1 of the standard) is a binary table whose rows are the compressed tiles of an image. It is the HDU `FITSFiles.ZImage`: the header is the table
header with the keywords of the image (`ZBITPIX`, `ZNAXISn`, `ZTILEn`) and of the compression (`ZCMPTYPE`, `ZNAMEi` and `ZVALi`, `ZQUANTIZ`, `ZDITHER0`, `ZBLANK`), and `hdu.data` is the
image, which is decompressed when the data are read, and is the array of the type of `ZBITPIX` (its `BSCALE`, `BZERO`, and `BLANK` are those of an image, so a `BLANK` pixel is `missing`).
`size(hdu)` is the size of the image, which is that of `ZNAXISn`, without reading the data. The compressed tiles are written with 32-bit array descriptors (`1P`), or with 64-bit ones (`1Q`) if their heap is larger than 2.1 GB (Sect. 10.1.3). The tiles are the rows of the table in the order of the axes of the image, the first fastest, and a tile
at an edge of the image is smaller. The values of a floating-point image that was quantized (Sect. 10.2) are the integers of its tiles, with `ZSCALE` and `ZZERO` of each tile, and the subtractive
dither of `ZQUANTIZ` is subtracted from them. The files that cfitsio wrote are read: the values are exactly those of cfitsio, for the integer algorithms and for the floating-point images (the multiplication and the addition of the dequantization are fused, as cfitsio has them, which matters
for the tiles whose zero is far from their values). The standard says the second dither marks a pixel of 0.0 by the integer -2147483647, and cfitsio by -2147483646, which is the integer that is written, and either is read. A file that is read is written as it was.

The undefined pixels of a lossy compression (H-compress with a scale) are not kept by it, so Sect. 10.2.2 of the standard has them in a mask. When a tile has a mask, which is the compressed bytes of its
`NULL_PIXEL_MASK` row (empty for a tile that has no undefined pixel), its pixels are `missing` for an integer image (they are `BLANK`, which the image must have) and `NaN` for a floating-point one, whatever
the values that the compression gave them. The algorithm of the masks is `ZMASKCMP`: `PLIO_1`, `GZIP_1`, `GZIP_2`, `RICE_1` (of 8-bit integers), or `NOCOMPRESS`, whose integers are of any size. cfitsio does not
read or write this column, so the masks that are written here are read by this package only (a file with masks has the values of the undefined pixels of its tiles that were changed to the mean of the others).
The data of an HDU that was read and that are compressed again have masks for their undefined pixels whether or not the file had them, which are `PLIO_1` if it had no `ZMASKCMP`.

The keywords of the structure of the original image are kept in the header (Sect. 10.1.1): `ZSIMPLE`, `ZEXTEND`, and `ZBLOCKED` for a primary array, `ZTENSION`, `ZPCOUNT`, and `ZGCOUNT` for an IMAGE extension, and
`ZHECKSUM` and `ZDATASUM`, with the values and the comments of `SIMPLE`, `EXTEND`, `BLOCKED`, `XTENSION`, `PCOUNT`, `GCOUNT`, `CHECKSUM`, and `DATASUM`, and the comments of `BITPIX`, `NAXIS`, and `NAXISn` are those of `ZBITPIX`, `ZNAXIS`, and `ZNAXISn`. `HDU(ZImage, hdu)` compresses the image of a primary or an
image HDU and moves its keywords, and `HDU(hdu)` of a compressed image is the HDU that was compressed (a primary array if the header has `ZSIMPLE`, and an image extension if it does not, or the type that is given as
`HDU(Primary, hdu)` and `HDU(Image, hdu)`), whose array is the data of the compressed image and whose cards are those of the original, without the keywords of the table and of the compression, as the standard says
to reconstruct it. The checksums are those of the original image, so they are the last cards of its header. They are copied as they are, unless the image is compressed again after its data were changed, or
`checksum = true` is given to `write`, when they are those of the image that is restored.

```julia
julia> using FITSFiles: HDU, ZImage, Primary

julia> image = HDU(Primary, Int16[100i + j for i in 1:20, j in 1:6]);

julia> compressed = HDU(ZImage, image; tile = (10, 2));

julia> compressed.cards["ZSIMPLE"]
true

julia> HDU(compressed) isa HDU{Primary}
true
```

An HDU is made from an array with the compression type and the size of the tiles as keywords:

```julia
julia> using FITSFiles: HDU, ZImage, Rice

julia> image = Int16[100i + j for i in 1:20, j in 1:6];

julia> hdu = HDU(ZImage, image; compression = Rice{Int16}(; blocksize = 32, npix = 1), tile = (10, 2));

julia> open("image.fits", "w") do io
           write(io, HDU(Int16[], missing))
           write(io, hdu)
       end;
```

An HDU that is made with the cards of a compressed image, e.g., `HDU(ZImage, hdu.data, hdu.cards)`, takes the settings that are not given as keywords from those cards: the compression and its
parameters (`ZCMPTYPE`, `ZNAMEi`, `ZVALi`), the level of the quantization (`FZQVALUE`, or none if the floating-point values are not quantized), the dither and its seed, and the masks. The tiles are
taken for an image of the same size. An algorithm of the cards that cannot compress the data, e.g., `PLIO_1` for floating-point values, is replaced by the default.

The keywords of the HDU that is made are:

- `compression`: the compression type, whose parameters are those of the header (`BLOCKSIZE` and `BYTEPIX` of `Rice{T}`, `GZIP_2` for `Gzip{T}(; shuffle = true)`). The default is `RICE_1` with blocks of
  32 pixels and integers of the size of the pixels (`BYTEPIX` is 1, 2, 4, or 8, Table 37), as CFITSIO has it, or of 32 bits for a floating-point image. CFITSIO has no Rice of 64-bit
  integers, so their default is `GZIP_2` with `standard = :cfitsio`.
  The `level` of `Gzip{T}`, from 1 (the default, as in cfitsio) to 9 (the smallest), is not a keyword of the header, so the HDU keeps the compression that it is made with (`hdu.compression`); an HDU that is
  read has none, and its data are compressed again with the level 1.
  The `npix` is set to that of each tile when it is written. A Rice integer has at least the bits of the type of the values of the image, and of the quantized integers (32 bits) of a floating-point
  image, and at most 32 (64 with `standard = :fitsv4`); use `Gzip` for 64-bit integers otherwise. `NoCompression` (`NOCOMPRESS`) writes the bytes of the values of each tile; floating-point values are not quantized with it unless `quantize` is given, and cfitsio cannot read such tiles, which is a warning with `standard = :cfitsio`. `HCompress` is of the tiles of two dimensions (the axes of the tile after
  the second have one pixel) of integers of 32 bits or less, or of the quantized values of a floating-point image: its `scale` and `divisor` are exclusive, and are `ZVAL` of `SCALE` as cfitsio has it: both are 0 for a lossless compression; a `scale` is a floating-point multiple of the RMS noise of each tile (the least of the 2nd, 3rd, and 5th order estimates of
  its background noise that cfitsio makes, `FITSFiles.hnoise`; the pixels that are `BLANK` are not counted), so the coefficients are divided by the integer that is the scale times the noise of the tile, rounded
  (`scale = 1.5`); and a `divisor` is the integer factor itself (`divisor = 4` divides by 4 in every tile). The factor of each tile is in its bytes, and `ZVAL1` is the `scale`, or minus the `divisor`,
  which is kept when the data of an HDU that is read are compressed again. `smooth` is `ZVAL` of `SMOOTH`, which CFITSIO has and Table 39 of the standard does not, so it is only for `standard = :cfitsio`. A lossy compression can give pixels beyond the range of their type, e.g., below 0 for a faint
  unsigned image, which are read as the limit of the range, as CFITSIO reads those of 8 and 16 bits.
  `PLIO` has no negative integers, so with `standard = :cfitsio` the unsigned 16-bit integers (`UInt16`, stored as `Int16` with `BZERO = 32768`) are stored 32768 higher in its tiles, as cfitsio does,
  and are lowered when the tiles are read: the tiles are those of cfitsio, and the files of each are read by the other. An undefined pixel (`BLANK`) of such an image is kept by this package, but
  cfitsio compares `BLANK` with the raised integers, so it does not see it, which is a warning. The standard has no such shift, so with `standard = :fitsv4` only the unsigned integers of 32768 and more are compressed by `PLIO`.
- `tile`: the size of the tiles, the first axis whole and one of the others if it is `nothing`; a shorter tuple has 1 for the other axes.
  The tiles of `HCompress` are of two dimensions of 4 pixels or more with `standard = :cfitsio`, and so is the last tile of each axis, as cfitsio has it (it refuses a smaller tile, and cannot read a tile of one pixel); the error
  of a tile that is too small says the size that cfitsio would use. With `standard = :fitsv4` they have any size, since the standard does not limit it. The default tile of `HCompress` is cfitsio's: the whole first axis, and all of the rows if there are 30 or fewer, or 16 (14 to 30 if the
  last tile would have fewer than 4 rows), which is the same for 4 to 140 rows.
- `quantize = 4`: the floating-point values are quantized with a scale of the noise of the tile divided by this number, which is `FZQVALUE` of the header. The noise is the least of the 2nd, 3rd,
  and 5th order estimates of the background noise of the tile that cfitsio makes for the floating-point values (`FITSFiles.floatnoise`; the rows of the tile are those of its first axis, and a `NaN`
  is not counted), and the zero is the least value, moved to a multiple of the scale, or, if the tile has a `NaN` or the dither is the second, one that puts the integers just above that of the undefined
  pixels, as cfitsio does it. A negative `quantize` is an absolute scale: the scale of every tile is its absolute value (`quantize = -0.01` is a step of 0.01 whatever the noise, and then only the range
  of the tile is used), which is `FZQVALUE` as well. If it is `nothing`, or 0 (as in `fits_set_quantize_level` of cfitsio), the values are not quantized, which is only for `Gzip`, and they are compressed without loss. A tile that cannot be quantized (a single pixel, an infinite value,
  a noise of 0, or a range of more than 2^32 of the scale) is compressed without loss by gzip, as cfitsio does, in the column `GZIP_COMPRESSED_DATA`, with a `ZSCALE` and a `ZZERO` of 0.
  The `ZQUANTIZ = 'NONE'` that cfitsio writes for floating-point values that are not quantized is not a value of the standard (Sect. 10.2.1), and is read with a warning with `standard = :fitsv4`.
  The integers, the scales, and the zeros of the tiles are exactly those of cfitsio, for 2700 more images of 5 absolute scales, and for 1440 images of `Float32` and `Float64` of 10 tile shapes, 8 kinds of values (with `NaN`, zeros, and a wide range),
  3 quantization levels, and 3 dithers, but for one thing: cfitsio fuses a multiplication and an addition in the 5th order noise and in the zero of the undefined pixels (on the processors of Apple and
  of ARM that were tested, as the compilers do), and so does Julia here (`fma`), where the cfitsio of a processor that does not may differ in the last bits of `ZSCALE` and `ZZERO`. The same holds for `HCompress`, whose
  transform has 64-bit integers as that of cfitsio for 32-bit integers has, so the integers near those of the undefined pixels, and those near the limits of 32 bits, are not changed by the transform of a lossless
  compression (the files are those of cfitsio, tile by tile, for the integers of 32 bits of large values, and for quantized values with undefined pixels).
- `dither = 1`: the dither of the quantization, 0 for none, 1 for the first subtractive dither (`SUBTRACTIVE_DITHER_1`), and 2 for the second, which keeps the pixels of 0.0 (not for `HCompress`, whose lossy compression would change them, and which cfitsio does not allow at all).
- `seed = nothing`: the seed of the dither, from 1 to 10000, which is `ZDITHER0`. If it is `nothing` it is made from the bytes of the values of the image, so that an image is written the same each time,
  and different images have different dithers, as Sect. 10.2.1 asks (images that are subtracted or added should not have the same one). A dithered image that is read without `ZDITHER0`, or with one that is
  not from 1 to 10000, is a warning, and writing it is an error unless `strict = false`; a missing seed is read as 1.
- `standard`: `:cfitsio` or `:fitsv4`, which the header records in `STANDARD` (see [CFITSIO and the FITS Standard](@ref)).
- `mask = "PLIO_1"`: the algorithm of the masks of the undefined pixels (`missing` or `NaN`) of a lossy `HCompress` (a `scale` or a `divisor` that is not 0), `"PLIO_1"` or `"GZIP_1"`, which is `ZMASKCMP`; `nothing` writes no masks,
  and then the compression changes the undefined pixels. A tile that has no undefined pixels has an empty mask, and an image that has none has no column `NULL_PIXEL_MASK` and no `ZMASKCMP`. The pixels of a mask
  are replaced by the mean of the others in the tile that is compressed.

A `NaN` of a quantized image is `ZBLANK = -2147483647`, as cfitsio has it, or -2147483648 with `standard = :fitsv4` (the keyword is in the header only if the image has a `NaN`), and the undefined values of an integer image are `missing` with the `BLANK` of the header, as for an image. The keywords of the structure of the table
(`NAXIS1`, `NAXIS2`, `PCOUNT`, `TFORMn`) are made when the HDU is written, from the tiles that are made then, and those of the HDU that is made are those of a table of no values.
An HDU that was read, and whose data were not changed, is written by copying its bytes, however it was read: the bytes of one whose data are read at once, from memory or with `access = :memory`, are kept with its data. So it is for a compressed table. An HDU whose data were changed is compressed again, which is lossy for a quantized image. It is quantized by the `FZQVALUE` of the header, or by the default level of 4 if the header has none, as those of cfitsio. The files that
are written are read by cfitsio, which gives the same pixels as this package does.

A file that has a compressed image of an algorithm that is not one of Table 36 (`ZCMPTYPE`) is read, with a warning, and so are its other HDUs. The pixels of that image cannot be read, and writing it, as it is in
the file, is an error unless `strict = false`. The same holds for an image whose quantized values or masks cannot be read, since its `ZQUANTIZ` or `ZMASKCMP` is not known. A header that has `ZSIMPLE`, `ZEXTEND`,
or `ZBLOCKED` of a primary array and `ZTENSION`, `ZPCOUNT`, or `ZGCOUNT` of an IMAGE extension is a warning when it is read, and an error when it is written (Sect. 10.1.2).

## Tile-compressed tables

A compressed table (`ZTABLE = T`, Sect. 10.3 of the standard) is a binary table whose rows are tiles of rows of another table, and each column of a row has the bytes of the column of the rows of the tile
compressed by the algorithm of `ZCTYPn` (`RICE_1`, `GZIP_1`, `GZIP_2`, or `NOCOMPRESS`) as a variable-length array of bytes (`1QB`). It is the HDU `FITSFiles.ZTable`: the header is that of the table that
was compressed, except for the keywords of its structure, which are `ZNAXIS1`, `ZNAXIS2`, `ZPCOUNT`, `ZTHEAP`, and `ZFORMn`, and `hdu.data` is the table that was compressed, with the same types as the data
of a `Bintable` (a named tuple of columns, or the records if the HDU is read with `record = true`). `size(hdu)` is the width in bytes and the number of rows of that table, which are `ZNAXIS1` and
`ZNAXIS2`, without reading the data. The tiles are made of `ZTILELEN` rows, the last of fewer. A table of no rows has no tiles and no data blocks, and its data are the empty columns of the fields, or the
empty vector of records.

A file that has a compressed table with a column of an algorithm that is not one of these (`ZCTYPn`) is read, with a warning, and so are its other HDUs. That table cannot be read, unless it has no rows, and
writing it, as it is in the file, is an error unless `strict = false`.

The values of a column of a tile that has fixed-size cells are the bytes of its rows in order. `GZIP_2` shuffles the bytes of each number, and `RICE_1` compresses the 1, 2, 4, or 8-byte integers. The cells of
a variable-length column are compressed one by one, and those of a tile are described by the gzip-compressed array of the descriptors of the table that was compressed and those of the arrays that were
compressed (Sect. 10.3.6).

```julia
julia> using FITSFiles: HDU, ZTable

julia> table = (id = Int32.(1:1000), flux = [sin(i / 10) for i in 1:1000], name = ["star$i" for i in 1:1000]);

julia> hdu = HDU(ZTable, table; compression = "GZIP_2", tilelen = 250);

julia> open("table.fits", "w") do io
           write(io, HDU(Int16[], missing))
           write(io, hdu)
       end;
```

The keywords of the HDU that is made are:

- `compression`: the algorithm of the columns, a string of one of them for all, or the columns that a named tuple, a dictionary, or a vector of pairs names (by name or by number) with their algorithms;
  the others have that of the keywords `FZALGn` and `FZALGOR` of the header (Sect. 10.3.3), or the algorithm that cfitsio chooses: `RICE_1` for the 32-bit integers, `GZIP_2` for the other numbers, and
  `GZIP_1` for the others. `RICE_1` is for the integers of 1, 2, or 4 bytes (and 8 with `standard = :fitsv4`), so the other numbers have `GZIP_2`, and the columns of one byte, of strings, of logicals,
  of bits, and of complex numbers (but with `standard = :fitsv4`) have `GZIP_1`. CFITSIO cannot read `NOCOMPRESS`, which is written as the standard says, with a warning with `standard = :cfitsio`.
- `tilelen`: the number of rows of a tile, which is `ZTILELEN` of the cards, or `FZTILELN` of the header, or all of the rows (up to 10 MB, as cfitsio has it). It is no more than the number of rows.
- `standard`: `:cfitsio` or `:fitsv4` (see [CFITSIO and the FITS Standard](@ref)).

A keyword `FZALGOR`, `FZALGn`, or `FZTILELN` whose value is not one of an algorithm or a number of rows is disregarded with a warning, as Sect. 10.3.3 allows.

`HDU(ZTable, hdu)` compresses the table of a binary table extension, with its header. The columns of a table that was read from a file and is not changed are compressed from the bytes of the file, so
that the table that is restored is the same, byte for byte (except for bytes of the heap that no array uses, which a compressed table does not have). A plain table that is read with `access = :memory`
keeps its values, not its bytes, so it is compressed from them.

The world coordinates of the columns and of the pixel lists of the table (`TCTYPn`, `1CTYPn`, etc.) are those of the compressed table too (`hdu.wcs`, `WCS(hdu, column, row)`), and the coordinate array of
a `-TAB` WCS may be in a compressed table.

The keywords of the structure of the compressed table (`NAXIS1`, `NAXIS2`, `PCOUNT`, `TFORMn`) are made when the HDU is written, from the tiles that are made then, and those of the HDU that is made are
those of a table of no values. An HDU that was read from a file and whose data were not read is written by copying the bytes, and one whose data were read is compressed again. The tables that are written
of `standard = :cfitsio` are read by cfitsio (`fits_uncompress_table`), which gives the same table.

The keywords of a column that describe its values (`TNULLn`, `TSCALn`, `TZEROn`, `TDISPn`, and the minimum and maximum) are those of the table that was compressed, so they are checked against the type of
`ZFORMn`, not against the bytes of the tiles that `TFORMn` says (Sect. 10.3.1). A `TNULLn` of -99 for an `Int16` column is written and read.

The checksums of the table that is compressed, `CHECKSUM` and `DATASUM` of its cards, are kept as `ZHECKSUM` and `ZDATASUM` with their values and comments (Sect. 10.3.4), as they are for an image, and are
made again, as for an image, when the data are changed or `checksum = true` is given to `write`. The table that
was compressed is made again from a compressed table with `HDU(hdu)` (or `HDU(Bintable, hdu)`), which has its data and the cards of its header: `ZNAXIS1`, `ZNAXIS2`, `ZPCOUNT`, `ZTHEAP`, and `ZFORMn` are
`NAXIS1`, `NAXIS2`, `PCOUNT`, `THEAP`, and `TFORMn` again, `ZHECKSUM` and `ZDATASUM` are `CHECKSUM` and `DATASUM` again, in their places and with their comments, and the keywords of the compression
(`ZTABLE`, `ZTILELEN`, `ZCTYPn`) are not there. The keywords of cfitsio that steer the compression (`FZTILELN`, `FZALGOR`, `FZALGn`) are kept, since they are keywords of the header that was compressed.
The columns of strings have the widths of `ZFORMn`, though the strings are read without their fill. A compressed table that has not changed is restored from its bytes, so it is the table that was compressed.

The rows of a table are those of its tiles. A compressed table that has more rows than its tiles is read with a warning, and writing it is an error unless `strict = false`. cfitsio keeps the `THEAP` of a
table that it compresses in the header of the compressed table, without counting the gap before the heap in `PCOUNT`; such a file is read with a warning (with `standard = :cfitsio`), and its `THEAP`
is `ZTHEAP` when it is written again from its data.

```julia
julia> plain = HDU(hdu);   # the HDU of a Bintable, which is written as any other

julia> open("plain.fits", "w") do io
           write(io, HDU(Int16[], missing))
           write(io, plain)
       end;
```

## CFITSIO and the FITS Standard

The compressed images and tables that CFITSIO writes differ from the text of the FITS Standard 4.0, and the keyword `standard` says which of the two is followed, `:cfitsio` (the default) or `:fitsv4`.
Each reads and writes its own behaviour only, and what of a header is that of the other is a warning when it is read.
For compressed images:

| | `:cfitsio` | `:fitsv4` |
|:--|:--|:--|
| Integer of a `NaN` of a quantized image (`ZBLANK`) | -2147483647 | -2147483648 |
| Integer of a pixel of 0.0 of `dither = 2` | -2147483646 | -2147483647 |
| Offset of the random numbers of the first tile (Eq. 15) | `mod(ZDITHER0 - 1, 10000)` | `mod(ZDITHER0, 10000)` |
| Random numbers of a tile are started again at | 10000 | 500 |
| `dither = 2` with `HCompress` | is not written | is written without loss (a scale of 0) |
| `RICE_1` of 64-bit integers (`Rice{Int64}`) | is not written | is written |
| Image of 64-bit integers (`ZBITPIX = 64`), which CFITSIO does not have | is written and read, with a warning | is written and read |
| `ZQUANTIZ = 'NONE'` of a file of CFITSIO | is read, and kept when it is written again | is a warning, and removed. With `ZSCALE`, the image is not read |
| Blocks of `RICE_1` other than 16 or 32 pixels (`BLOCKSIZE`) | are written | are not written (Table 37) |
| Tiles of `HCompress` of fewer than 4 pixels on an axis | are not written | are written (Sect. 10.4.4) |
| `divisor` of `HCompress`, a negative `SCALE` | is written | is a warning when read, and is not written (Table 39) |
| `SMOOTH` of `HCompress` | is written, and the image is smoothed | is not written. `SMOOTH` that is not 0 is a warning, and the image is not smoothed |
| `ZVALi` that is a number in a string | is that number | is that number, with a warning |
| Column `UNCOMPRESSED_DATA` | has the tiles that are not compressed | is a warning, and is not read |
| Unsigned 16-bit images with `PLIO_1` | are shifted by 32768 | are not shifted: the values below 32768 are not written, and a file that CFITSIO shifted is a warning, and an error where its integers are not 16-bit |
| `BYTEPIX = 8` of `RICE_1` | is read, with a warning | is read |
| `ZNAMEi` and `ZVALi` of `GZIP_1`, `GZIP_2`, and `PLIO_1` in a file | are kept when it is written again | are removed (Sects. 10.4.2 and 10.4.3) |
| 32-bit pixels of a lossy `HCompress` beyond their range | wrap | are the limit of the range |
| `ZCMPTYPE = 'RICE_ONE'` | is read as `RICE_1` | is a warning, and is not read |
| `ZBLANK` of an integer image | has the undefined pixels, with a warning if they are not those of `BLANK` | is not used: they are those of `BLANK` |
| `EXTNAME = 'COMPRESSED_IMAGE'`, which CFITSIO gives an image that has no name | is not restored by `HDU(hdu)` | is restored |

The undefined pixels of an integer image are those of `BLANK` (Sect. 10.1.3 of the standard), which has `ZBLANK` for floating-point images. CFITSIO takes them from `ZBLANK` if the header of an integer image has it, though it does not
write it for one, and so does `:cfitsio`: from the column of that name, tile by tile, or else from the keyword, unless its value is not one of the type of the image (CFITSIO takes its low bits). The image that is restored has
these pixels as `BLANK`, and no `ZBLANK`. Its `BLANK` is the keyword `ZBLANK`, or, for a column, the `BLANK` of the header, or the least value of a signed type and the greatest of an unsigned one if the header has
none. With a column `ZBLANK`, the pixels that have that value are `missing` as well. An image that is compressed again keeps the `BLANK` and `ZBLANK` of its header, unless they would not say which pixels are undefined:
when it is written with the other `standard`, and they differ, or when they were of a column, which is not written. It then has `BLANK` only.

An image that was read from a file and is compressed again for `:fitsv4` has blocks of 32 pixels if its own are not of Table 37, and one that has a `divisor` is compressed without loss, which keeps its pixels. An HDU that
is made from an image with such parameters is an error when it is written for `:fitsv4`. In the same way, an image that was read and has tiles of `HCompress` that CFITSIO does not have is compressed by
`RICE_1` when it is written for `:cfitsio`, which keeps its pixels, and an HDU that is made with such tiles is an error.

For compressed tables:

| | `:cfitsio` | `:fitsv4` |
|:--|:--|:--|
| Descriptors of the variable-length arrays of a tile | original, then compressed | compressed, then original |
| Array that is not smaller compressed | is not compressed | is compressed |
| Complex numbers with `GZIP_2` | not shuffled (but `ComplexF32` arrays of variable length, as 8 bytes) | shuffled, each part |
| Default algorithm of complex numbers | `GZIP_1` | `GZIP_2` |
| `RICE_1` of 64-bit integers | is not written | is written |
| `RICE_1` of a column of 64-bit integers that is read | is read, with a warning | is read |
| Column of no bytes without `ZCTYPn` | is read | is read, with a warning |
| `FZALGOR = 'GZIP'` | is `GZIP_1` | is disregarded |
| `FZTILELN` that is a number in a string | is that number | is disregarded |
| Gap before the heap that `THEAP` gives and `PCOUNT` does not count | is read, with a warning | is not read |

The header of a compressed HDU that is written records which was followed in the keyword `STANDARD`, so the file is read without the keyword. A file that has no `STANDARD`, as those of CFITSIO and of
other packages, is read as `:cfitsio` unless `standard = :fitsv4` is given. The keyword overrides the header, with a warning if the header records the other. A file that is read with the wrong standard
is often an error, but not always: the pixels of a dithered image and the values of complex columns are then wrong without one, and, if the file has no `STANDARD`, without a warning.

`standard = :lenient`, of `fits` and `read`, reads whatever can be read, and logs no warnings, also when the data are read later. It is not a third way to decompress: an HDU is read as its
`STANDARD` says, or as `:cfitsio` writes it, and a file of `:fitsv4` that has no `STANDARD` is read with `standard = :fitsv4`. What CFITSIO has and can only be read one way, the name `RICE_ONE`, the
column `UNCOMPRESSED_DATA`, and `ZQUANTIZ = 'NONE'`, is read by `:lenient` even if the header records `fitsv4`.

```julia
julia> using FITSFiles: ZTable

julia> write("standard.fits", [HDU(Int16[], missing), HDU(ZTable, (flux = [1.0 + 2.0im],); standard = :fitsv4)])

julia> hdu = fits("standard.fits")[2];

julia> hdu.cards["STANDARD"]
"fitsv4"
```

The keyword is that of `fits`, `read`, `HDU`, and `write`. An HDU keeps the standard that it was read or made with, and `write` with another `standard` reads its data and compresses them again, which
is lossy for a quantized image. The image or table that is restored from a compressed HDU has no `STANDARD`. A keyword `STANDARD` of the header that has another meaning is kept, and then the standard
is not recorded.

CFITSIO reads the files of `:cfitsio`, and those of `:fitsv4` that do not differ. It cannot read 64-bit compressed images. CFITSIO writes
`GZIP_2` for the complex numbers of the columns of a fixed size, and cannot decompress it, so a table that has such a column is written again with `GZIP_1`. An image with `RICE_1` of 64-bit integers
that is written for `:cfitsio` has `BYTEPIX = 4`, or `GZIP_2` for 64-bit images.

An array of a compressed table that has elements, but no compressed bytes, is read as an empty array, with a warning. CFITSIO writes the variable-length arrays of bits (`PX`) so, and their bits are
not in the file.

## Threads

The tiles of a compressed image, and the columns of the tiles of a compressed table, are compressed and decompressed each on its own, on the threads of Julia (`Threads.@threads`), so start Julia with
`julia -t auto` to use them. The files that are written are the same whatever the number of threads. A tile that cannot be decompressed (a corrupt file) raises its exception in a task of a thread, so with more than
one thread it is a `TaskFailedException` (or a `CompositeException`) that has it.
