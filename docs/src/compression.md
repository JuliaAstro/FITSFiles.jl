# Compression

The tiles of a compressed image or binary table are compressed by an algorithm (Sect. 10 of the FITS standard), which `ZCMPTYPE` names. A compression type has everything that its
algorithm needs as its fields and type parameters, so every `encode` and `decode` has two arguments: the compression type, and the data of the tile for `encode`, or its compressed
buffer for `decode`. The method that is called is that of the type. The parameters of the header are fields (`BLOCKSIZE` of `Rice`, `SCALE` and `SMOOTH` of `HCompress`), the type of the values
(`BITPIX`) is a type parameter (`Rice{Int32}`, `Gzip{Float32}`), and the number of pixels of the tile (`ZTILE`), which the compressed bytes of `Rice` and `PLIO` do not say, is a field `npix`.

```julia
julia> using FITSFiles.Compression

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
FITSFiles.Compression
FITSFiles.Compression.CompressionType
FITSFiles.Compression.Rice
FITSFiles.Compression.Gzip
FITSFiles.Compression.NoCompression
FITSFiles.Compression.PLIO
FITSFiles.Compression.HCompress
FITSFiles.Compression.HCompressError
FITSFiles.Compression.encode
FITSFiles.Compression.decode
```

Known limits of the algorithms as they were first implemented: the PLIO list does not decode a pixel value that is more than 4095, and an H-compress image is not decoded exactly as it was
encoded, even if it is lossless (`scale = 0`), and the images of one row or column are an `HCompressError`. They have `@test_broken` tests, and are not corrected yet.
