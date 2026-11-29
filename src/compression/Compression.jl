####    The compression algorithms of the tiles of compressed images and tables (Sect. 10 of the standard)

"""
    Compression

The algorithms that compress the tiles of a compressed image or binary table (Sect. 10 of the FITS standard): `Rice` (`RICE_1`), `Gzip` (`GZIP_1` and `GZIP_2`), `PLIO` (`PLIO_1`),
`HCompress` (`HCOMPRESS_1`), and `NoCompression` (`NOCOMPRESS`). A compression type has the parameters of its algorithm as fields, which the keywords `ZNAMEi` and `ZVALi` of the header give, and
`encode(compression, data)` compresses the data of a tile to its bytes, and `decode(compression, bytes, ...)` is its inverse.
"""
module Compression

export CompressionType, Rice, PLIO, HCompress, HCompressError, Gzip, NoCompression, encode, decode

"""
    CompressionType

The abstract type of the compression algorithms, whose fields are the parameters of the algorithm. `encode(compression, data)` compresses the `data` of a tile, and
`decode(compression, bytes, ...)` decompresses the bytes of a tile.
"""
abstract type CompressionType end

"""
    encode(compression::CompressionType, data)

The compressed buffer of the `data` of a tile: the bytes, or the 16-bit integers of `PLIO`. The compression type has everything that the algorithm needs, as its fields and type
parameters, so the method has two arguments, and the method that is called is that of the type.
"""
function encode end

"""
    decode(compression::CompressionType, buffer)

The data of a tile that the compressed `buffer` was compressed from by the `compression` algorithm, which is the inverse of `encode`. The compression type has everything that the
algorithm needs to know and the buffer does not say (the number of pixels of a tile, and the type of the values), as its fields and type parameters, so the method has two arguments,
and the method that is called is that of the type.
"""
function decode end

"""
    Rice{T}(; blocksize = 32, npix)

The Rice compression of the `npix` integers of the type `T` of a tile (`ZCMPTYPE = 'RICE_1'`, Sect. 10.4.1 of the standard), where `T` is `Int8`, `Int16`, `Int32`, or `Int64`, the type of
`BYTEPIX` of 1, 2, 4, or 8 bytes. The field `blocksize` is `ZNAME = 'BLOCKSIZE'`, the number of pixels in a block, which is 32 by default, and `npix` is the number of pixels of the tile,
which the compressed bytes do not say (`ZTILE`; the last tile of an image is smaller than the others). The tile is encoded as the differences of adjacent pixels in blocks, whose smaller
values take fewer bits, so a smaller block is better for a tile whose noise varies, but it stores more of the bits that say how many.

`encode(rice, data)` is the bytes of the `npix` integers of `data`, and `decode(rice, bytes)` is the `npix` integers of the type `T`.
"""
struct Rice{T <: Union{Int8, Int16, Int32, Int64}} <: CompressionType
    blocksize::Int
    npix::Int
    function Rice{T}(blocksize::Integer, npix::Integer) where T <: Union{Int8, Int16, Int32, Int64}
        blocksize >= 1 || throw(ArgumentError("The block size of the Rice compression is a positive integer, but it is $blocksize."))
        npix >= 1 || throw(ArgumentError("The number of pixels of the Rice compression is a positive integer, but it is $npix."))
        new{T}(blocksize, npix)
    end
end
Rice{T}(; blocksize::Integer = 32, npix::Integer) where T <: Union{Int8, Int16, Int32, Int64} = Rice{T}(blocksize, npix)

#  The signed integer type of a number of bytes, which `BYTEPIX` gives
integertype(bytes::Integer) = bytes == 1 ? Int8 : bytes == 2 ? Int16 : bytes == 4 ? Int32 : bytes == 8 ? Int64 : throw(ArgumentError("There is no integer type of $bytes bytes."))

"""
    PLIO(; npix)

The IRAF pixel list compression of the `npix` 16-bit integers of a tile (`ZCMPTYPE = 'PLIO_1'`, Sect. 10.4.3 of the standard), which compresses the masks and the pixels whose values are
mostly repeated, as the lists of the values and the numbers of repeats, and has no parameters, but the number of pixels of the tile, which the list does not say (`ZTILE`).

`encode(plio, data)` is the list of 16-bit integers of the `npix` pixels of `data`, and `decode(plio, list)` is the `npix` pixels.
"""
struct PLIO <: CompressionType
    npix::Int
    function PLIO(npix::Integer)
        npix >= 1 || throw(ArgumentError("The number of pixels of the PLIO compression is a positive integer, but it is $npix."))
        new(npix)
    end
end
PLIO(; npix::Integer) = PLIO(npix)

"""
    BitState()

The state of the bit stream that the H-compress algorithm writes and reads: the number of bytes done, `nchar`, and the most that it can write, `nmax`, the bits that are waiting to be
written or have been read, `buffer`, and the number of bits that are free or left in it, `togo`, the number of bits written, `count`, and the bits and the number of them of the Huffman
codes that are being packed, `hbuffer` and `hbits`.
"""
mutable struct BitState
    nchar::Int
    nmax::Int
    buffer::UInt64
    togo::Int
    count::Int
    hbuffer::UInt64
    hbits::Int
end
BitState() = BitState(0, 0, UInt64(0), 0, 0, UInt64(0), 0)

"""
    HCompress(; scale = 0, smooth = false)

The H-compress compression of the 2-dimensional integer images of a tile (`ZCMPTYPE = 'HCOMPRESS_1'`, Sect. 10.4.4 of the standard), whose fields are the parameters `ZNAME = 'SCALE'`, the scale
factor that the coefficients of the Haar-like transform are divided by, which is 0 for a lossless compression, and `ZNAME = 'SMOOTH'`, whether the decompressed image is smoothed, which
removes the blocks of a lossy compression, and is false by default. The bit stream that is written and read has a state, which the compression has as its own, so a compression is not shared by
tasks that run at the same time: each has its own. The dimensions of the image are in the compressed bytes.

`encode(hcompress, image)` is the bytes of the `image`, and `decode(hcompress, bytes)` is the image. A failure is an `HCompressError`.
"""
struct HCompress <: CompressionType
    scale::Int
    smooth::Bool
    state::BitState
    HCompress(scale::Integer, smooth::Bool) = (scale >= 0 || throw(ArgumentError("The scale of the H-compress compression is not negative, but it is $scale.")); new(scale, smooth, BitState()))
end
HCompress(; scale::Integer = 0, smooth::Bool = false) = HCompress(scale, smooth)

"""
    HCompressError(msg)

The error of the H-compress compression of an image that cannot be encoded, and of the bytes that cannot be decoded.
"""
struct HCompressError <: Exception
    msg::String
end
Base.showerror(io::IO, error::HCompressError) = print(io, "HCompressError: ", error.msg)

include("nocompression.jl")
include("gzip.jl")
include("RiceCompression.jl")
include("PLIOCompression.jl")
include("HCompress.jl")
include("HDecompress.jl")

end  # module Compression
