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
program. The compressed buffer of `PLIO` is a vector of 16-bit integers, and the others are bytes. The bit stream of H-compress has a state, which the `HCompress` has as its own, so each task
that compresses at the same time makes its own; its failures are an `HCompressError`.

```@docs
FITSFiles.CompressionType
FITSFiles.Rice
FITSFiles.Gzip
FITSFiles.NoCompression
FITSFiles.PLIO
FITSFiles.HCompress
FITSFiles.HCompressError
FITSFiles.encode
FITSFiles.decode
```

Known limits of the algorithms as they were first implemented: the PLIO list does not decode a pixel value that is more than 4095, and an H-compress image is not decoded exactly as it was
encoded, even if it is lossless (`scale = 0`), is not decoded from the files that cfitsio wrote (their orientation and bit order differ), and the images of one row or column are an `HCompressError`.
They have `@test_broken` tests, and are not corrected yet. An H-compress image is therefore not written, and a file that has one cannot be read.

## Tile-compressed images

A compressed image (`ZIMAGE = T`, Sect. 10.1 of the standard) is a binary table whose rows are the compressed tiles of an image. It is the HDU `FITSFiles.ZImage`: the header is the table
header with the keywords of the image (`ZBITPIX`, `ZNAXISn`, `ZTILEn`) and of the compression (`ZCMPTYPE`, `ZNAMEi` and `ZVALi`, `ZQUANTIZ`, `ZDITHER0`, `ZBLANK`), and `hdu.data` is the
image, which is decompressed when the data are read, and is the array of the type of `ZBITPIX` (its `BSCALE`, `BZERO`, and `BLANK` are those of an image, so a `BLANK` pixel is `missing`).
`size(hdu)` is the size of the image, which is that of `ZNAXISn`, without reading the data. The tiles are the rows of the table in the order of the axes of the image, the first fastest, and a tile
at an edge of the image is smaller. The values of a floating-point image that was quantized (Sect. 10.2) are the integers of its tiles, with `ZSCALE` and `ZZERO` of each tile, and the subtractive
dither of `ZQUANTIZ` is subtracted from them. The files that cfitsio wrote are read: the values of the integer algorithms are exactly those of cfitsio, and those of the floating-point images are
the same, except that a floating-point multiplication and addition of cfitsio may be one unit in the last place from that of Julia, which is for `Float64` and the second dither. The standard
says the second dither marks a pixel of 0.0 by the integer -2147483647, and cfitsio by -2147483646, which is the integer that is written, and either is read. A file that is read is written as it was.

An HDU is made from an array with the compression type and the size of the tiles as keywords:

```julia
julia> using FITSFiles: HDU, ZImage, Rice

julia> image = Int16[100i + j for i in 1:20, j in 1:6];

julia> hdu = HDU(ZImage, image; compression = Rice{Int32}(; blocksize = 32, npix = 1), tile = (10, 2));

julia> open("image.fits", "w") do io
           write(io, HDU(Int16[], missing))
           write(io, hdu)
       end;
```

The keywords of the HDU that is made are:

- `compression = Rice{Int32}(; blocksize = 32, npix = 1)`: the compression type, whose parameters are those of the header (`BLOCKSIZE` and `BYTEPIX` of `Rice{T}`, `GZIP_2` for `Gzip(; shuffle = true)`).
  The `npix` is set to that of each tile when it is written. A Rice integer has at least the bits of the type of the values of the image, and of the quantized integers (32 bits) of a floating-point
  image, and at most 32; use `Gzip` for 64-bit integers. `HCompress` and `NoCompression` (`NOCOMPRESS` is not an algorithm of the standard) are not written.
- `tile`: the size of the tiles, the first axis whole and one of the others if it is `nothing`; a shorter tuple has 1 for the other axes.
- `quantize = 4`: the floating-point values are quantized with a scale of the noise of the tile (the median of its third differences, as cfitsio does) divided by this number, which is `FZQVALUE` of
  the header. If it is `nothing` the values are not quantized, which is only for `Gzip`, and they are compressed without loss. A tile that cannot be quantized (an infinite value, values that are all one
  value, or a range of more than 2^30 of the scale) is compressed without loss by gzip, as cfitsio does, in the column `GZIP_COMPRESSED_DATA`.
- `dither = 1`: the dither of the quantization, 0 for none, 1 for the first subtractive dither (`SUBTRACTIVE_DITHER_1`), and 2 for the second, which keeps the pixels of 0.0.
- `seed = 1`: the seed of the dither, from 1 to 10000, which is `ZDITHER0`.

A `NaN` of a quantized image is `ZBLANK = -2147483648`, and the undefined values of an integer image are `missing` with the `BLANK` of the header, as for an image. The keywords of the structure of the table
(`NAXIS1`, `NAXIS2`, `PCOUNT`, `TFORMn`) are made when the HDU is written, from the tiles that are made then, and those of the HDU that is made are those of a table of no values.
An HDU that was read from a file and whose data were not read is written by copying the bytes, and one whose data were read is compressed again, which is lossy for a quantized image. The files that
are written are read by cfitsio, which gives the same pixels as this package does.
