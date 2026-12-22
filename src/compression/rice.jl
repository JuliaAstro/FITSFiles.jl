####    Rice compression of the integers of a tile (Sect. 10.4.1 of the standard)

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

"""
    ricefsmax(T::Type{<:Integer}) -> Int

The largest Rice split of the integers of type `T`, 6, 14 and 25 bits for 8, 16 and 32 bit integers as in cfitsio. A block whose split would be this large or larger is written as it is, with the code `ricefsmax(T) + 1`
in place of the split, so a file that cfitsio wrote has the same codes.
"""
ricefsmax(::Type{T}) where T = sizeof(T) == 1 ? 6 : sizeof(T) == 2 ? 14 : sizeof(T) == 4 ? 25 : 8 * sizeof(T) - 7

#  The arrays that a Rice tile is encoded with: the bytes of the most that the tile can have, and the differences of a block
struct RiceSpace{U <: Unsigned}
    bytes::Vector{UInt8}
    diffs::Vector{U}
end
Workspace(::Rice{T}) where T = Workspace(RiceSpace(UInt8[], unsignedtype(T)[]))
Base.close(::Workspace{<:RiceSpace}) = nothing

"""
    encode(rice::Rice{T}, data::AbstractVector{<:Integer}) -> Vector{UInt8}

Encodes the `npix` integers of `data` as integers of the type `T` with Rice coding in blocks of `rice.blocksize` pixels, in one pass. An integer of `data` is a value of `T`, or is of the size of `T`
and has its bits (a `UInt8` for an `Int8`).
"""
function encode(rice::Rice, data::AbstractVector{<:Integer})
    length(data) == rice.npix || throw(ArgumentError("The tile has $(length(data)) pixels, but the Rice compression is of $(rice.npix)."))
    encode!(UInt8[], rice, data)
end

function encode!(buffer::Vector{UInt8}, rice::Rice{T}, data::AbstractVector{<:Integer}; space = nothing) where T
    Base.require_one_based_indexing(data)
    state = isnothing(space) ? Workspace(rice).state : space.state
    npix = length(data)
    width = 8 * sizeof(T)
    fsbits = ndigits(width, base = 2) - 1
    #  (a block of n pixels is at most the code of the split, and n differences of at most the bits of the type and 3, the largest of the differences written as they are and of the unary codes)
    bytes = resize!(state.bytes, cld(width + cld(npix, rice.blocksize) * fsbits + npix * (width + 3), 8) + 8)
    diffs = resize!(state.diffs, min(rice.blocksize, npix))
    #  the first value is the integer in the bits of its type
    last = rawvalue(T, data[1])
    stream = writewide(bytes, BitStream(zero(UInt64), 0, 1), UInt64(unsigned(last)), width)
    for first in 1:rice.blocksize:npix
        n = min(rice.blocksize, npix - first + 1)
        total, last = differences!(diffs, data, first, n, last)
        stream = riceblock(bytes, stream, diffs, n, total, ricefsmax(T), fsbits, width)
    end
    len = flushbits!(bytes, stream)
    copyto!(resize!(buffer, len), 1, bytes, 1, len)
end

#  The differences of the `n` pixels from `first` and the one before each, the first from `last`, as positive integers: 2d for a difference d that is positive and -2d - 1 for one that is negative (a
#  difference wraps in the type). The sum of them, and the last pixel
function differences!(diffs::Vector{U}, data::AbstractVector{<:Integer}, first::Int, n::Int, last::T) where {U <: Unsigned, T <: Signed}
    S = sizeof(T) < sizeof(UInt64) ? UInt64 : Float64   # (the sum of 64-bit differences can be larger than an integer)
    total = zero(S)
    @inbounds for k in 1:n
        value = rawvalue(T, data[first + k - 1])
        d = value - last
        u = ((d << 1) ⊻ (d >> (8 * sizeof(T) - 1))) % U
        diffs[k] = u
        total += S(u)
        last = value
    end
    total, last
end

#  The bits of a block: the code of the split `fs`, and the differences. The split is that of the mean of the differences, and the code is the one of cfitsio: `fsmax + 1` for the differences that are written
#  as they are (the split is `fsmax` or more), 0 for a block whose differences are all 0, and the split plus 1 for the others, whose differences are written as the quotient of the difference by 2^fs in unary
#  (as many 0 bits and a 1 bit), and its remainder in `fs` bits
function riceblock(bytes::Vector{UInt8}, stream, diffs::Vector, n::Int, total::Real, fsmax::Int, fsbits::Int, width::Int)
    mean = clamp((Float64(total) - n ÷ 2 - 1) / n, 0.0, RICEMEANLIMIT)
    fs = 8 * sizeof(UInt64) - leading_zeros(unsafe_trunc(UInt64, mean) >> 1)
    if fs >= fsmax
        #  the differences are written as they are
        stream = writebits(bytes, stream, UInt64(fsmax + 1), fsbits)
        @inbounds for k in 1:n
            stream = writewide(bytes, stream, UInt64(diffs[k]), width)
        end
    elseif fs == 0 && iszero(total)
        #  the differences are all 0
        stream = writebits(bytes, stream, zero(UInt64), fsbits)
    else
        stream = writebits(bytes, stream, UInt64(fs + 1), fsbits)
        one_ = UInt64(1) << fs
        @inbounds for k in 1:n
            d = UInt64(diffs[k])
            q = d >> fs
            while q >= 32
                stream = writebits(bytes, stream, zero(UInt64), 32)
                q -= 32
            end
            low = one_ | (d & (one_ - 1))
            if q + fs + 1 <= 32
                stream = writebits(bytes, stream, low, Int(q) + fs + 1)
            else
                stream = writebits(bytes, stream, zero(UInt64), Int(q))
                stream = writewide(bytes, stream, low, fs + 1)
            end
        end
    end
    stream
end

#  A mean of the differences that is larger than this has a split that is larger than `fsmax` of any type, and is taken as it
const RICEMEANLIMIT = 2.0^62

#  The bits of the bytes of a Rice tile that are read ahead: the next bits of the stream are the highest of `bits`, `count` of which are counted, and `pos` is the first byte that is not counted
struct BitStream
    bits::UInt64
    count::Int
    pos::Int
end

#  The stream with at least 56 bits counted, or with all of the bits that are left
@inline function refill(bytes::Contiguous{UInt8}, stream::BitStream)
    bits, count, pos = stream.bits, stream.count, stream.pos
    if pos + 7 <= length(bytes)
        #  eight bytes are taken at once, of which those that fit whole are counted
        word = GC.@preserve bytes ntoh(unsafe_load(Ptr{UInt64}(pointer(bytes, pos))))
        bits |= word >> count
        taken = (63 - count) >> 3
        pos += taken
        count += 8 * taken
    else
        while count <= 56 && pos <= length(bytes)
            bits |= UInt64(bytes[pos]) << (56 - count)
            pos += 1
            count += 8
        end
    end
    BitStream(bits, count, pos)
end

#  An encoder writes the same stream: the bits that are not written yet are the lowest `count` of `bits`, and `pos` is the next byte. The stream after the `n` lowest bits of `value` (at most 32, and no
#  others are set), which are written 32 at a time
@inline function writebits(bytes::Vector{UInt8}, stream::BitStream, value::UInt64, n::Int)
    bits, count, pos = (stream.bits << n) | value, stream.count + n, stream.pos
    if count >= 32
        count -= 32
        checkbounds(bytes, pos:pos + 3)
        GC.@preserve bytes unsafe_store!(Ptr{UInt32}(pointer(bytes, pos)), hton((bits >> count) % UInt32))
        pos += 4
    end
    BitStream(bits, count, pos)
end

#  `writebits` of at most 64 bits, in two parts if they are more than it writes at once
@inline function writewide(bytes::Vector{UInt8}, stream::BitStream, value::UInt64, n::Int)
    n <= 32 && return writebits(bytes, stream, value, n)
    stream = writebits(bytes, stream, value >> 32, n - 32)
    writebits(bytes, stream, value & 0xffffffff, 32)
end

#  The bits that are left are written, those of the last byte in its high bits, whose other bits are zeros, and the number of the bytes of the stream is returned
function flushbits!(bytes::Vector{UInt8}, stream::BitStream)
    bits, count, pos = stream.bits, stream.count, stream.pos
    while count > 0
        bytes[pos] = (count >= 8 ? bits >> (count - 8) : bits << (8 - count)) % UInt8
        pos += 1
        count -= 8
    end
    pos - 1
end

@noinline truncated() = throw(ArgumentError("The Rice bytes end before the last pixel of the tile."))

#  The next `n` bits, at most 56, as an integer, and the stream after them
@inline function readbits(bytes::Contiguous{UInt8}, stream::BitStream, n::Int)
    if stream.count < n
        stream = refill(bytes, stream)
        stream.count < n && truncated()
    end
    stream.bits >> (64 - n), BitStream(stream.bits << n, stream.count - n, stream.pos)
end

#  The next `n` bits, at most 64, as `readbits`, in two parts if they are more than it reads at once
@inline function readwide(bytes::Contiguous{UInt8}, stream::BitStream, n::Int)
    n <= 56 && return readbits(bytes, stream, n)
    high, stream = readbits(bytes, stream, n - 32)
    low, stream = readbits(bytes, stream, 32)
    high << 32 | low, stream
end

#  The number of 0 bits before the next 1 bit (the quotient, which is written in unary), and the stream after the 1 bit
@inline function countzeros(bytes::Contiguous{UInt8}, stream::BitStream)
    total = 0
    n = leading_zeros(stream.bits)
    while n >= stream.count
        #  all of the bits that are counted are 0
        total += stream.count
        stream = refill(bytes, BitStream(zero(UInt64), 0, stream.pos))
        stream.count == 0 && truncated()
        n = leading_zeros(stream.bits)
    end
    total + n, BitStream(stream.bits << (n + 1), stream.count - n - 1, stream.pos)
end

#  The difference of the positive integer of it (the inverse of the mapping of `differences!`), which wraps in the type
@inline resign(d::U) where U <: Unsigned = (d >> 1) ⊻ -(d & one(U))

"""
    decode!(data::AbstractVector{T}, rice::Rice{T}, encoded; space = nothing) -> data

Decode the Rice-coded bytes `encoded` into the integers of `data`, in blocks of `rice.blocksize` pixels. The number of pixels is the length of `data`. It allocates no arrays, and needs no
[`FITSFiles.Workspace`](@ref).
"""
function decode!(data::AbstractVector{T}, rice::Rice{T}, encoded::AbstractVector{UInt8}; space = nothing) where T
    bytes = contiguous(encoded)
    #  the integers are decoded as unsigned ones, whose differences wrap, as those of the encoder do
    U = unsignedtype(T)
    width = 8 * sizeof(T)
    fsbits = trailing_zeros(width)
    fsmax = ricefsmax(T)
    #  the first pixel is written as it is
    value, stream = readwide(bytes, BitStream(zero(UInt64), 0, 1), width)
    last = value % U
    for block in Iterators.partition(eachindex(data), rice.blocksize)
        code, stream = readbits(bytes, stream, fsbits)
        #  the code of a block is its split plus 1, 0 if its differences are all 0, and `fsmax + 1` if they are written as they are
        fs = Int(code) - 1
        if fs < 0
            for i in block
                data[i] = last % T
            end
        elseif fs >= fsmax
            for i in block
                d, stream = readwide(bytes, stream, width)
                last += resign(d % U)
                data[i] = last % T
            end
        else
            for i in block
                q, stream = countzeros(bytes, stream)
                r, stream = readbits(bytes, stream, fs)
                last += resign(((q % UInt64) << fs | r) % U)
                data[i] = last % T
            end
        end
    end
    data
end

"""
    decode(rice::Rice{T}, encoded::AbstractVector{UInt8}) -> Vector{T}

Decodes the Rice-coded bytes `encoded` into the `rice.npix` integers of the type `T` that they were encoded from, in blocks of `rice.blocksize` pixels.
"""
decode(rice::Rice{T}, encoded::AbstractVector{UInt8}) where T = decode!(Vector{T}(undef, rice.npix), rice, encoded)

Base.eltype(::Type{Rice{T}}) where T = T
