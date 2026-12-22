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

#  The bits of a block of the pixels `i1` to `i2` of `data`, whose first difference is from `lastpix`, are put in the writer: the code of the split `fs`, and the differences. The split is that of the mean of the
#  differences (a difference is the pixel minus the one before, which wraps in the type, as a positive integer: 2d for a difference d that is positive and -2d - 1 for one that is negative), and the code
#  is the one of cfitsio: `fsmax + 1` for the differences that are written as they are (the split is `fsmax` or more), 0 for a block whose differences are all 0, and the split plus 1 for the others, whose differences
#  are written as the quotient of the difference by 2^fs in unary (as many 0 bits and a 1 bit), and its remainder in `fs` bits. The last pixel is returned.
function riceblock!(w, data::AbstractVector{<:Integer}, i1::Integer, i2::Integer, lastpix::T, fsmax::Integer, fsbits::Integer) where T
    pixelsum = 0.0
    prev = lastpix
    @inbounds for j in i1:i2
        next = rawvalue(T, data[j])
        pdiff = Int(next - prev)
        pixelsum += (pdiff < 0) ? ~(pdiff << 1) : (pdiff << 1)
        prev = next
    end
    n = i2 - i1 + 1
    dpsum = (pixelsum - n ÷ 2 - 1) / n
    dpsum < 0 && (dpsum = 0.0)
    psum = (trunc(UInt, dpsum)) >> 1
    fs = 0
    while psum > 0
        psum >>= 1
        fs += 1
    end
    bbits = 1 << fsbits
    if fs >= fsmax
        #  the differences are written as they are
        putbits!(w, fsmax + 1, fsbits)
    elseif fs == 0 && pixelsum == 0
        #  the differences are all 0
        putbits!(w, 0, fsbits)
        return prev
    else
        putbits!(w, fs + 1, fsbits)
    end
    prev = lastpix
    @inbounds for j in i1:i2
        next = rawvalue(T, data[j])
        pdiff = Int(next - prev)
        d = (pdiff < 0) ? ~(pdiff << 1) : (pdiff << 1)
        if fs >= fsmax
            putbits!(w, d, bbits)
        else
            q = d >> fs
            while q >= 32
                putbits!(w, 0, 32)
                q -= 32
            end
            putbits!(w, 1, q + 1)
            fs > 0 && putbits!(w, d & ((1 << fs) - 1), fs)
        end
        prev = next
    end
    prev
end

"""
    ricefsmax(T::Type{<:Integer}) -> Int

The largest Rice split of the integers of type `T`, 6, 14 and 25 bits for 8, 16 and 32 bit integers as in cfitsio. A block whose split would be this large or larger is written as it is, with the code `ricefsmax(T) + 1`
in place of the split, so a file that cfitsio wrote has the same codes.
"""
ricefsmax(::Type{T}) where T = sizeof(T) == 1 ? 6 : sizeof(T) == 2 ? 14 : sizeof(T) == 4 ? 25 : 8 * sizeof(T) - 7

#  The first value, which is the integer in the bits of its type, and the blocks of the pixels, which are put in the writer
function riceencode!(w, data::AbstractVector{<:Integer}, nblock::Integer, ::Type{T}) where T
    typelen = sizeof(T) * 8
    fsmax = ricefsmax(T)
    fsbits = ndigits(typelen, base = 2) - 1
    lastpix = rawvalue(T, data[1])
    putbits!(w, unsigned(lastpix), typelen)
    nx = length(data)
    i = 0
    while i < nx
        lastpix = riceblock!(w, data, i + 1, min(i + nblock, nx), lastpix, fsmax, fsbits)
        i += nblock
    end
    w
end

"""
    encode(rice::Rice{T}, data::AbstractVector{<:Integer}) -> Vector{UInt8}

Encodes the `npix` integers of `data` as integers of the type `T` with Rice coding in blocks of `rice.blocksize` pixels, in one pass. The bits are put in an array of the largest size that they can
have, which is a little more than the bytes of the integers, and the bytes that they fill are copied to the array that is returned. An integer of `data` is a value of `T`, or is of the size of `T`
and has its bits (a `UInt8` for an `Int8`).
"""
function encode(rice::Rice{T}, data::AbstractVector{<:Integer}) where T
    length(data) == rice.npix || throw(ArgumentError("The tile has $(length(data)) pixels, but the Rice compression is of $(rice.npix)."))
    #  (a block of n pixels is at most the code of the split, and n differences of at most the bits of the type and 3, the largest of the differences written as they are and of the unary codes)
    typelen = 8 * sizeof(T)
    fsbits = ndigits(typelen, base = 2) - 1
    nblocks = cld(rice.npix, rice.blocksize)
    bound = cld(typelen + nblocks * fsbits + rice.npix * (typelen + 3), 8) + 8
    w = riceencode!(BitFill(8 * bound), data, rice.blocksize, T)
    finishbits!(w)
    w.bytes[1:w.pos]
end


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

#  The difference of the positive integer of it (the inverse of the mapping of `riceblock!`), which wraps in the type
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
