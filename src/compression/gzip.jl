####    Gzip compression of the bytes of a tile

using Zlib_jll: libz

#  The level of the compression, which is that of cfitsio: a higher one takes much longer and gains little
const GZIPLEVEL = 1

"""
    Gzip{T}(; shuffle = false, level = 1)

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
Gzip{T}(; shuffle::Bool = false, level::Integer = GZIPLEVEL) where T <: Number = Gzip{T}(shuffle, level)

#  The bytes of the values that have `size` bytes each in order of decreasing significance of the byte, all of the first bytes (the most significant, since they are big-endian), then
#  all of the second, and so on (Sect. 10.4.2), and the converse
unshufflebytes(bytes::AbstractVector{UInt8}, size::Integer) = unshufflebytes!(Vector{UInt8}(undef, length(bytes)), bytes, size)
shufflebytes(bytes::AbstractVector{UInt8}, size::Integer) = shufflebytes!(Vector{UInt8}(undef, length(bytes)), bytes, size)
function shufflebytes!(out::AbstractVector{UInt8}, bytes::AbstractVector{UInt8}, size::Integer)
    n = length(bytes) ÷ size
    n * size == length(bytes) == length(out) || throw(ArgumentError("The $(length(bytes)) bytes are not the bytes of $(length(out) ÷ size) values of $size bytes."))
    for k in 1:size, i in 1:n
        out[(k - 1) * n + i] = bytes[(i - 1) * size + k]
    end
    out
end
function unshufflebytes!(out::AbstractVector{UInt8}, bytes::AbstractVector{UInt8}, size::Integer)
    n = length(bytes) ÷ size
    n * size == length(bytes) == length(out) || throw(ArgumentError("The $(length(bytes)) shuffled bytes are not the bytes of $(length(out) ÷ size) values of $size bytes."))
    for k in 1:size, i in 1:n
        out[(i - 1) * size + k] = bytes[(k - 1) * n + i]
    end
    out
end

#  The z_stream of zlib, whose fields are those of the C structure, which `ccall` is given as a `Ref{ZStream}`. The compression and the decompression are calls of zlib, which is the library that
#  the gzip of cfitsio is, so that the only array that they allocate is the one that they give: the bytes of the numbers are put in a small buffer, a chunk at a time, as the stream takes them, and
#  the stream is put in the bytes that it will fill (the compression), or the numbers are put in the array that they will fill (the decompression).
mutable struct ZStream
    next_in::Ptr{UInt8}
    avail_in::Cuint
    total_in::Culong
    next_out::Ptr{UInt8}
    avail_out::Cuint
    total_out::Culong
    msg::Ptr{UInt8}
    state::Ptr{Cvoid}
    zalloc::Ptr{Cvoid}
    zfree::Ptr{Cvoid}
    opaque::Ptr{Cvoid}
    data_type::Cint
    adler::Culong
    reserved::Culong
end
ZStream() = ZStream(C_NULL, 0, 0, C_NULL, 0, 0, C_NULL, C_NULL, C_NULL, C_NULL, C_NULL, 0, 0, 0)

#  The number of bytes of the buffer of the bytes that zlib is given or gives at a time
const ZCHUNK = 2048

#  The codes of zlib: the flushes, and the returns
const Z_NO_FLUSH, Z_FINISH = 0, 4
const Z_OK, Z_STREAM_END = 0, 1

function zlibcheck(zs::ZStream, code::Integer, ok::Integer...)
    code in ok && return code
    message = zs.msg == C_NULL ? "code $code" : unsafe_string(zs.msg)
    throw(ArgumentError("The gzip stream failed in zlib: $message."))
end

zlibversion() = ccall((:zlibVersion, libz), Ptr{UInt8}, ())

#  The bytes of the stream of zlib that are given by the chunk of the number of bytes `len`, with the flush
function deflatechunk!(zs::ZStream, chunk::Vector{UInt8}, len::Integer, flush::Integer)
    zs.next_in = pointer(chunk)
    zs.avail_in = len
    code = ccall((:deflate, libz), Cint, (Ref{ZStream}, Cint), zs, flush)
    zlibcheck(zs, code, flush == Z_FINISH ? Z_STREAM_END : Z_OK)
    zs.avail_in == 0 || throw(ArgumentError("The gzip stream is larger than the bound of zlib."))
    nothing
end

#  A zlib stream that deflates at a level, which is reset for each array that it is given, the buffer of the bytes of the numbers, and the bytes of the most that a stream can have
struct Deflater
    zs::ZStream
    chunk::Vector{UInt8}
    bytes::Vector{UInt8}
    level::Int
end

#  Release the memory of zlib. A stream that is released already is left as it is
enddeflate(zs::ZStream) = (ccall((:deflateEnd, libz), Cint, (Ref{ZStream},), zs); nothing)

function Deflater(level::Integer)
    zs = ZStream()
    zlibcheck(zs, ccall((:deflateInit2_, libz), Cint, (Ref{ZStream}, Cint, Cint, Cint, Cint, Cint, Ptr{UInt8}, Cint), zs, level, 8, 31, 8, 0, zlibversion(), sizeof(ZStream)), Z_OK)
    finalizer(enddeflate, zs)
    Deflater(zs, Vector{UInt8}(undef, ZCHUNK), UInt8[], level)
end
Base.close(deflater::Deflater) = enddeflate(deflater.zs)

"""
    encode(gzip::Gzip{T}, data::AbstractArray) -> Vector{UInt8}

The gzip stream of the numbers of `data`, converted to the type `T`, in the order of the array, and shuffled if `gzip.shuffle` is true. The numbers are put as bytes in a buffer of a few kilobytes, which
zlib compresses a chunk at a time.
"""
encode(gzip::Gzip, data::AbstractArray{<:Number}) = encode!(UInt8[], gzip, data)

function encode!(buffer::Vector{UInt8}, gzip::Gzip, data::AbstractArray{<:Number}; space = nothing)
    isnothing(space) || return deflate!(buffer, deflater!(space.state, gzip.level), gzip, data)
    deflater = Deflater(gzip.level)
    try
        deflate!(buffer, deflater, gzip, data)
    finally
        close(deflater)
    end
end

#  Deflate the numbers into the bytes of the deflater, and copy the stream to the buffer
function deflate!(buffer::Vector{UInt8}, deflater::Deflater, gzip::Gzip{T}, data::AbstractArray{<:Number}) where T
    size = bytesof(T)
    U = unsignedtype(T)
    values = vec(data)
    n = length(values)
    shuffle = gzip.shuffle && size > 1
    zs, chunk = deflater.zs, deflater.chunk
    zlibcheck(zs, ccall((:deflateReset, libz), Cint, (Ref{ZStream},), zs), Z_OK)
    bound = Int(ccall((:deflateBound, libz), Culong, (Ref{ZStream}, Culong), zs, n * size)) + 64
    out = resize!(deflater.bytes, bound)
    GC.@preserve out chunk begin
        zs.next_out = pointer(out)
        zs.avail_out = bound
        #  (a shuffled array is the first bytes of all of the numbers, then the second, and so on: a plane of bytes, which are put in chunks as the numbers are)
        per = ZCHUNK ÷ size
        if shuffle
            target = pointer(chunk)
            for plane in 1:size, first in 1:ZCHUNK:n
                m = min(ZCHUNK, n - first + 1)
                shift = 8 * (size - plane)
                @inbounds for i in 1:m
                    unsafe_store!(target, (reinterpret(U, T(values[first + i - 1])) >> shift) % UInt8, i)
                end
                deflatechunk!(zs, chunk, m, Z_NO_FLUSH)
            end
        else
            target = Ptr{U}(pointer(chunk))
            for first in 1:per:n
                m = min(per, n - first + 1)
                @inbounds for i in 1:m
                    unsafe_store!(target, hton(reinterpret(U, T(values[first + i - 1]))), i)
                end
                deflatechunk!(zs, chunk, m * size, Z_NO_FLUSH)
            end
        end
        deflatechunk!(zs, chunk, 0, Z_FINISH)
    end
    used = Int(zs.total_out)
    copyto!(resize!(buffer, used), 1, out, 1, used)
end

#  A zlib stream that inflates, which is reset for each gzip stream that it is given, and the buffer of the bytes of a shuffled one
struct Inflater
    zs::ZStream
    chunk::Vector{UInt8}
end

#  Release the memory of zlib. A stream that is released already is left as it is
endinflate(zs::ZStream) = (ccall((:inflateEnd, libz), Cint, (Ref{ZStream},), zs); nothing)

function Inflater()
    zs = ZStream()
    zlibcheck(zs, ccall((:inflateInit2_, libz), Cint, (Ref{ZStream}, Cint, Ptr{UInt8}, Cint), zs, 31, zlibversion(), sizeof(ZStream)), Z_OK)
    finalizer(endinflate, zs)
    Inflater(zs, Vector{UInt8}(undef, ZCHUNK))
end
Base.close(inflater::Inflater) = endinflate(inflater.zs)

#  The streams of zlib of a workspace, each made when it is first used, since a workspace is used to compress or to decompress
mutable struct GzipStreams
    inflater::Union{Inflater, Nothing}
    deflater::Union{Deflater, Nothing}
end

Workspace(::Gzip) = Workspace(GzipStreams(nothing, nothing))

function Base.close(space::Workspace{GzipStreams})
    streams = space.state
    isnothing(streams.inflater) || close(streams.inflater)
    isnothing(streams.deflater) || close(streams.deflater)
end

function inflater!(streams::GzipStreams)
    isnothing(streams.inflater) && (streams.inflater = Inflater())
    streams.inflater
end

#  (a stream deflates at the level that it was made with)
function deflater!(streams::GzipStreams, level::Integer)
    deflater = streams.deflater
    !isnothing(deflater) && deflater.level == level && return deflater
    isnothing(deflater) || close(deflater)
    streams.deflater = Deflater(level)
end
Base.eltype(::Type{Gzip{T}}) where T = T

#  The number of bytes of the values of the gzip stream, which are its last four bytes (RFC 1952)
function gzipsize(stream::Contiguous{UInt8}, ::Type{T}) where T
    length(stream) >= 18 || throw(ArgumentError("The $(length(stream)) bytes are not a gzip stream, which has at least 18."))
    n = length(stream)
    isize = Int(stream[n - 3]) | Int(stream[n - 2]) << 8 | Int(stream[n - 1]) << 16 | Int(stream[n]) << 24
    isize % sizeof(T) == 0 || throw(ArgumentError("The $isize bytes that were compressed are not the bytes of a whole number of the $(sizeof(T))-byte numbers of the type $T."))
    isize <= 1032 * n || throw(ArgumentError("The gzip stream of $n bytes cannot be of $isize bytes."))
    isize
end

"""
    decode!(data::AbstractVector{T}, gzip::Gzip{T}, bytes; space = nothing) -> data

The numbers of the gzip stream `bytes`, into `data`, an array or a view of a range of one, whose length is the number of numbers of the stream. The keyword `space` is a [`FITSFiles.Workspace`](@ref) of `gzip`, which has the
stream of zlib that is reused from tile to tile.
"""
function decode!(data::Contiguous{T}, gzip::Gzip{T}, bytes::AbstractVector{UInt8}; space = nothing) where T
    stream = contiguous(bytes)
    isize = gzipsize(stream, T)
    isize == length(data) * sizeof(T) || throw(ArgumentError("The gzip stream is of $isize bytes, but the $(length(data)) values of the type $T have $(length(data) * sizeof(T))."))
    if isnothing(space)
        inflater = Inflater()
        try
            inflate!(data, inflater, stream, gzip.shuffle && sizeof(T) > 1)
        finally
            close(inflater)
        end
    else
        inflate!(data, inflater!(space.state), stream, gzip.shuffle && sizeof(T) > 1)
    end
    data
end

#  Inflate the stream into the numbers, whose bytes are those that the stream is of: they are big-endian, and are shuffled if `shuffle` is true
function inflate!(data::Contiguous{T}, inflater::Inflater, stream::Contiguous{UInt8}, shuffle::Bool) where T
    zs, chunk = inflater.zs, inflater.chunk
    size = sizeof(T)
    n = length(data)
    isize = n * size
    little = ENDIAN_BOM == 0x04030201
    #  (zlib is not given a null pointer to inflate into, which that of an empty array may be)
    direct = !shuffle && isize > 0
    ccall((:inflateReset, libz), Cint, (Ref{ZStream},), zs) == Z_OK || throw(ArgumentError("The gzip stream failed in zlib."))
    GC.@preserve stream data chunk begin
        target = Ptr{UInt8}(pointer(data))
        zs.next_in = pointer(stream)
        zs.avail_in = length(stream)
        if direct
            #  the stream is inflated into the array of the numbers, whose bytes are swapped in it afterwards
            zs.next_out = target
            zs.avail_out = isize
            while true
                code = zlibcheck(zs, ccall((:inflate, libz), Cint, (Ref{ZStream}, Cint), zs, Z_NO_FLUSH), Z_OK, Z_STREAM_END)
                code == Z_STREAM_END && break
                zs.avail_out == 0 && throw(ArgumentError("The gzip stream has more than the $isize bytes that it says."))
            end
            if little && size > 1
                U = unsignedtype(T)
                values = Ptr{U}(target)
                @inbounds for j in 1:n
                    unsafe_store!(values, bswap(unsafe_load(values, j)), j)
                end
            end
        else
            pos = 0
            while true
                zs.next_out = pointer(chunk)
                zs.avail_out = ZCHUNK
                code = zlibcheck(zs, ccall((:inflate, libz), Cint, (Ref{ZStream}, Cint), zs, Z_NO_FLUSH), Z_OK, Z_STREAM_END)
                got = ZCHUNK - Int(zs.avail_out)
                #  (zlib checks the size at the end of the stream, but the bytes are not put outside of the array before)
                pos + got <= isize || throw(ArgumentError("The gzip stream has more than the $isize bytes that it says."))
                #  (only shuffled bytes are inflated here, a chunk at a time: a plane of them has the byte of the same significance of the numbers, one after the other)
                i = 0
                while i < got
                    k, j = divrem(pos, n)   # the significance of the byte, from the most significant, and the number that it is of
                    m = min(got - i, n - j)
                    at = j * size + (little ? size - 1 - k : k) + 1
                    @inbounds for l in 1:m
                        unsafe_store!(target, chunk[i + l], at + (l - 1) * size)
                    end
                    i += m
                    pos += m
                end
                code == Z_STREAM_END && break
            end
        end
    end
    #  (the last four bytes of the bytes are not the size of the stream if bytes follow it)
    Int(zs.total_out) == isize || throw(ArgumentError("The gzip stream has $(Int(zs.total_out)) bytes, not the $isize that the last bytes say."))
    nothing
end

"""
    decode(gzip::Gzip{T}, bytes::AbstractVector{UInt8}) -> Vector{T}

The numbers of the type `T` of the gzip stream `bytes`, whose number of bytes is the last four bytes of the stream (RFC 1952). The array of the numbers is the only one that it allocates, as zlib gives
the bytes of the stream a chunk at a time, which are put in the numbers where they belong (the bytes are big-endian, and shuffled if `gzip.shuffle` is true).
"""
function decode(gzip::Gzip{T}, bytes::AbstractVector{UInt8}) where T
    stream = contiguous(bytes)
    decode!(Vector{T}(undef, gzipsize(stream, T) ÷ sizeof(T)), gzip, stream)
end


####    A file that is gzip-compressed (e.g., `image.fits.gz`)

#  The two bytes that begin a gzip stream (RFC 1952)
const GZIPMAGIC = UInt8[0x1f, 0x8b]

#  The most bytes that zlib is given or gives in a call, which its counts of bytes, 32-bit integers, allow
const ZLIBMAX = 1 << 30

"""
    gunzip(bytes::AbstractVector{UInt8}) -> Vector{UInt8}

The bytes of the gzip file `bytes` (RFC 1952), e.g., of `image.fits.gz`, uncompressed. A file of several gzip streams, which are joined, is
the bytes of all of them, as `gunzip` does, and the bytes after the last stream, if they are not another stream, are ignored. It is an
`ArgumentError` if the file is not a gzip file, is truncated, or is damaged, which the checksum of a stream says.
"""
function gunzip(bytes::AbstractVector{UInt8})
    stream = bytes isa Vector{UInt8} ? bytes : Vector{UInt8}(bytes)
    out = Vector{UInt8}(undef, max(4 * length(stream), 4096))
    total, inpos = 0, 0
    zs = ZStream()
    zlibcheck(zs, ccall((:inflateInit2_, libz), Cint, (Ref{ZStream}, Cint, Ptr{UInt8}, Cint), zs, 31, zlibversion(), sizeof(ZStream)), Z_OK)
    try
        GC.@preserve stream begin
            while true
                if zs.avail_in == 0 && inpos < length(stream)
                    n = min(length(stream) - inpos, ZLIBMAX)
                    zs.next_in = pointer(stream) + inpos
                    zs.avail_in = n
                    inpos += n
                end
                total == length(out) && resize!(out, 2 * length(out))
                GC.@preserve out begin
                    zs.next_out = pointer(out) + total
                    zs.avail_out = min(length(out) - total, ZLIBMAX)
                    room = Int(zs.avail_out)
                    code = zlibcheck(zs, ccall((:inflate, libz), Cint, (Ref{ZStream}, Cint), zs, Z_NO_FLUSH), Z_OK, Z_STREAM_END)
                    total += room - Int(zs.avail_out)
                end
                finished = zs.avail_in == 0 && inpos == length(stream)
                if code == Z_STREAM_END
                    finished && break
                    #  Another gzip stream follows, or the bytes after the last stream, which are ignored
                    rest = Int(zs.avail_in) + length(stream) - inpos
                    start = length(stream) - rest + 1
                    (rest >= 2 && view(stream, start:start + 1) == GZIPMAGIC) || break
                    ccall((:inflateReset, libz), Cint, (Ref{ZStream},), zs) == Z_OK || throw(ArgumentError("The gzip stream failed in zlib."))
                elseif finished && zs.avail_out > 0
                    throw(ArgumentError("The gzip file is truncated: it ends before the end of its stream."))
                end
            end
        end
    finally
        ccall((:inflateEnd, libz), Cint, (Ref{ZStream},), zs)
    end
    resize!(out, total)
end
