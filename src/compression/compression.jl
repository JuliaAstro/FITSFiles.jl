####    The compression algorithms of the tiles of compressed images and tables (Sect. 10 of the standard)

#  A compression type has the parameters of its algorithm as fields, which the keywords ZNAMEi and ZVALi of the header give, and the type of the values and the other
#  things that the algorithm needs as type parameters and fields, so `encode(compression, data)` compresses the data of a tile to its buffer, and `decode(compression, buffer)` is
#  its inverse, with the same two arguments, and the compression type chooses the method. The types of the algorithms are in their own files: `Rice` (`RICE_1`, rice.jl), `Gzip`
#  (`GZIP_1` and `GZIP_2`, gzip.jl), `PLIO` (`PLIO_1`, plio.jl), `HCompress` (`HCOMPRESS_1`, hcompress.jl), and `NoCompression` (`NOCOMPRESS`, nocompression.jl).
#  `encode` and `decode` also have methods for the values of the fields of binary tables (bintable.jl), whose first argument is the type of the value: `String`, `Bool`, or `BitVector`.

"""
    CompressionType

The abstract type of the compression algorithms, whose fields and type parameters are the parameters of the algorithm. `encode(compression, data)` compresses the `data` of a tile,
`decode(compression, buffer)` decompresses the buffer of a tile, and `decode!(data, compression, buffer)` decompresses it into an array.
"""
CompressionType

"""
    encode(compression::CompressionType, data)

The compressed buffer of the `data` of a tile: the bytes, or the 16-bit integers of `PLIO`. The compression type has everything that the algorithm needs, as its fields and type
parameters, so the method has two arguments, and the method that is called is that of the type.
"""
function encode end

"""
    encode!(buffer::Vector, compression::CompressionType, data; space = nothing) -> buffer

Compress the `data` of a tile into `buffer`, which is resized to the compressed bytes, or the 16-bit integers of `PLIO`. The keyword `space` is a [`FITSFiles.Workspace`](@ref) of the compression,
which is reused from tile to tile; without it, what the algorithm needs is made and released by each call. The number of values of the tile is that of `data`.
"""
function encode! end

"""
    decode(compression::CompressionType, buffer)

The data of a tile that the compressed `buffer` was compressed from by the `compression` algorithm, which is the inverse of `encode`. The compression type has everything that the
algorithm needs to know and the buffer does not say (the number of pixels of a tile, and the type of the values), as its fields and type parameters, so the method has two arguments,
and the method that is called is that of the type.
"""
function decode end

"""
    decode!(data, compression::CompressionType, buffer; space = nothing) -> data

Decompress the compressed `buffer` of a tile into the array `data`, whose length is the number of values of the tile and whose element type is that of the values. The keyword `space` is a
[`FITSFiles.Workspace`](@ref) of the compression, which is reused from tile to tile; without it, what the algorithm needs is made and released by each call.
"""
function decode! end

"""
    Workspace(compression::CompressionType)

The arrays and state that `encode!` and `decode!` of the `compression` algorithm reuse from tile to tile, so that they do not allocate them for each. A workspace is used by one task at a time, and
`close` releases what it has.
"""
struct Workspace{S}
    state::S
end
Workspace(::CompressionType) = Workspace(nothing)
Base.close(::Workspace{Nothing}) = nothing

#  An algorithm that has no `encode!` of its own makes its buffer, which is copied
function encode!(buffer::Vector, compression::CompressionType, data; space = nothing)
    encoded = encode(compression, data)
    copyto!(resize!(buffer, length(encoded)), encoded)
end

#  The signed integer type of a number of bytes, which `BYTEPIX` gives
integertype(bytes::Integer) = bytes == 1 ? Int8 : bytes == 2 ? Int16 : bytes == 4 ? Int32 : bytes == 8 ? Int64 : throw(ArgumentError("There is no integer type of $bytes bytes."))

#  The bits that an encoder writes are put in an array of bytes that is the most that they can fill, by `BitFill`: `putbits!(writer, bits, n)` writes the `n` lowest bits of `bits` (up to 64), the most
#  significant first, and the encoder copies the bytes that are filled to the array that it returns.
#  The bytes `bytes` that are filled with the bits, from the first, with the bits that do not fill a byte, which are the lowest `nacc` bits of `acc`, and the number of the bytes that are filled, `pos`
mutable struct BitFill
    bytes::Vector{UInt8}
    pos::Int
    acc::UInt64
    nacc::Int
end
BitFill(nbits::Integer) = BitFill(Vector{UInt8}(undef, cld(nbits, 8)), 0, UInt64(0), 0)

#  An empty writer of at most `nbits` bits, with the array of another
function Base.resize!(f::BitFill, nbits::Integer)
    resize!(f.bytes, cld(nbits, 8))
    f.pos, f.acc, f.nacc = 0, UInt64(0), 0
    f
end

@inline function putbits!(f::BitFill, bits::Integer, n::Integer)
    if n > 32
        #  the bits that are more than the accumulator takes at once are put in two parts
        putbits!(f, (bits % UInt64) >> 32, n - 32)
        return putbits!(f, (bits % UInt64) & 0xffffffff, 32)
    end
    #  (the bits of `acc` that are above those that are not put yet are the bytes that were put, which are not used again)
    acc = (f.acc << n) | ((bits % UInt64) & ((UInt64(1) << n) - 1))
    nacc = f.nacc + n
    pos = f.pos
    bytes = f.bytes
    while nacc >= 8
        nacc -= 8
        pos += 1
        bytes[pos] = (acc >> nacc) % UInt8
    end
    f.acc = acc
    f.nacc = nacc
    f.pos = pos
    nothing
end

#  The bits that are left are in the high bits of the last byte, whose other bits are zeros
function finishbits!(f::BitFill)
    if f.nacc > 0
        f.pos += 1
        f.bytes[f.pos] = UInt8((f.acc << (8 - f.nacc)) & 0xff)
        f.acc, f.nacc = UInt64(0), 0
    end
    f.bytes
end

#  The value of an integer of the type `T` that an encoder is given: an integer that is of the size of `T` is the bits of it (a `UInt8` is an `Int8` of the same bits), and any other must be a value of `T`
rawvalue(::Type{T}, x::Integer) where T <: Integer = (x isa Unsigned && sizeof(x) == sizeof(T)) ? x % T : T(x)

#  Values that are one after the other in memory, which the decoders reach by a pointer: an array, or a view of a range of one
const Contiguous{T} = Union{DenseVector{T}, SubArray{T, 1, <:DenseVector{T}, <:Tuple{AbstractUnitRange{Int}}, true}}
contiguous(bytes::Contiguous{UInt8}) = bytes
contiguous(bytes::AbstractVector{UInt8}) = Vector{UInt8}(bytes)

#  The ranges of the numbers from 1 to `n`, one for each task that decompresses tiles, which has its own workspace
taskranges(n::Integer) = collect(Iterators.partition(1:n, max(cld(n, Threads.nthreads()), 1)))

include("nocompression.jl")
include("gzip.jl")
include("rice.jl")
include("plio.jl")
include("hcompress.jl")
