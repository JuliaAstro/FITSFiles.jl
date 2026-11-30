####    Gzip compression of the bytes of a tile

using CodecZlib: GzipCompressor, GzipDecompressor, transcode

"""
    Gzip{T}(; shuffle = false, level = 6)

The gzip compression of the bytes of the values of the type `T` of a tile (`ZCMPTYPE = 'GZIP_1'`, or `'GZIP_2'` if `shuffle` is true, Sect. 10.4.2 of the standard), which are in the big-endian
order of FITS, where `T` is the type of `BITPIX`. Gzip is the DEFLATE algorithm (LZ77 and Huffman coding, RFC 1952), and has no parameters in the header. `GZIP_2` first shuffles the bytes
of the values, so that the bytes are in order of decreasing significance, all of the first bytes of the values, then all of the second bytes, and so on, which compresses the numbers whose most
significant bytes are alike. The level of the compression, from 1 (the fastest) to 9 (the smallest), is not a parameter of the format, and the bytes of any level are decompressed the same.

`encode(gzip, data)` is the bytes of the numbers of `data`, converted to the type `T`, and `decode(gzip, bytes)` is the values of the type `T` that the bytes are of.
"""
struct Gzip{T <: Number} <: CompressionType
    shuffle::Bool
    level::Int
    function Gzip{T}(shuffle::Bool, level::Integer) where T <: Number
        1 <= level <= 9 || throw(ArgumentError("The level of the gzip compression is from 1 to 9, but it is $level."))
        new{T}(shuffle, level)
    end
end
Gzip{T}(; shuffle::Bool = false, level::Integer = 6) where T <: Number = Gzip{T}(shuffle, level)

#  The bytes of the values that have `size` bytes each in order of decreasing significance of the byte, all of the first bytes (the most significant, since they are big-endian), then
#  all of the second, and so on (Sect. 10.4.2), and the converse
shufflebytes(bytes::AbstractVector{UInt8}, size::Integer) = size == 1 ? Vector{UInt8}(bytes) : vec(permutedims(reshape(bytes, size, :)))
unshufflebytes(bytes::AbstractVector{UInt8}, size::Integer) = size == 1 ? Vector{UInt8}(bytes) : vec(permutedims(reshape(bytes, :, size)))

function encode(gzip::Gzip{T}, data::AbstractArray{<:Number}) where T
    bytes = tobytes(T.(data))
    gzip.shuffle && (bytes = shufflebytes(bytes, sizeof(T)))
    transcode(GzipCompressor(; level = gzip.level), bytes)
end

function decode(gzip::Gzip{T}, bytes::AbstractVector{UInt8}) where T
    raw = transcode(GzipDecompressor, Vector{UInt8}(bytes))
    length(raw) % sizeof(T) == 0 || throw(ArgumentError("The $(length(raw)) bytes that were compressed are not the bytes of a whole number of the $(sizeof(T))-byte numbers of the type $T."))
    gzip.shuffle && (raw = unshufflebytes(raw, sizeof(T)))
    frombytes(raw, T)
end
