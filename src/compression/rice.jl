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


"""
    unary_decode!(encoded::AbstractVector{UInt8}, pos::Integer, buffer::UInt8)

Decodes the unary-coded integer starting at element `pos`, bit `buffer`.
Returns the decoded integer and the updated position.
"""
function unary_decode!(encoded::AbstractVector{UInt8}, pos::Integer, buffer::UInt8)
    value = 0
    bit = 0
    while bit == 0
        if buffer <= 0
            pos += 1
            buffer::UInt8 = 8
        end
        if pos > length(encoded)
            return value, pos, buffer
        end
        buffer -= 1
        bit = (encoded[pos] >> buffer) & 1
        if bit == 0
            value += 1
        end
    end
    if(buffer <= 0)
        pos += 1
        buffer = 8
    end
    return value, pos, buffer
end


"""
    binary_decode!(encoded::AbstractVector{UInt8}, fs::Integer, pos::Integer, buffer::UInt8)

Decodes a fs-bit binary integer starting at element `pos`, bit `buffer`.
Returns the decoded integer and the updated position.
"""
function binary_decode!(encoded::AbstractVector{UInt8}, fs::Integer, pos::Integer, buffer::UInt8)
    output = 0
    bits_to_go = fs
    while(bits_to_go >= buffer)
        if(pos > length(encoded))
            return output, pos, buffer
        end
        bits_to_go -= buffer
        bits = encoded[pos] & ((1 << buffer) - 1)
        output = output | (bits << bits_to_go)
        pos += 1
        buffer::UInt8 = 8
    end
    if(bits_to_go > 0)
        if(pos > length(encoded))
            return output, pos, buffer
        end
        bits = (encoded[pos] >> (buffer - bits_to_go)) & ((1 << bits_to_go) - 1)
        output = output | bits
        buffer -= bits_to_go
    end
    return output, pos, buffer
end


"""
    decode_value!(encoded::AbstractVector{UInt8}, fs::Integer, pos::Integer, buffer::UInt8)

Decodes a value using Rice compression with the given fs value.
"""
function decode_value!(encoded::AbstractVector{UInt8}, fs::Integer, pos::Integer, buffer::UInt8)
    q, pos, buffer = unary_decode!(encoded, pos, buffer)
    r, pos, buffer = binary_decode!(encoded, fs, pos, buffer)
    value = q << fs | r
    return resign(value), pos, buffer
end

"""
    resign(value::Integer)

Reverses the unsign function to return a positive or negative integer
"""
function resign(value::Integer)
    if (value & 1) == 0
        value = value>>1;
    else
        value = ~(value>>1);
    end
    return value
end


"""
    decode_block!(encoded::AbstractVector{UInt8}, decoded::Vector{<:Integer}, pos::Integer, buffer::UInt8, lastpix::Integer, thisblock::Integer, fsmax::Integer, fsbits::Integer)

Decodes the values of a block length thisblock
"""
function decode_block!(encoded::AbstractVector{UInt8}, decoded::Vector{<:Integer}, pos::Integer, buffer::UInt8, lastpix::Integer, thisblock::Integer, fsmax::Integer, fsbits::Integer, iter::Int)
    #The values wrap in the type of the integers, as the differences of the encoder do
    type = eltype(decoded)
    wrap(value) = Int(value % type)
    #Decode the fs value
    fs, pos, buffer = binary_decode!(encoded, fsbits, pos, buffer)
    bbits = 1 << fsbits
    diff::Int = 0

    #High entropy case, values written directly in binary
    if(fs > fsmax)
        for _ in 1:thisblock
            diff, pos, buffer = binary_decode!(encoded, bbits, pos, buffer)
            lastpix = wrap(lastpix + resign(diff))
            decoded[iter] = lastpix
            iter += 1
        end
    #Low entropy case, no values encoded
    elseif(fs == 0)
        for _ in 1:thisblock
            decoded[iter] = lastpix
            iter += 1
        end
    #Standard case, decode from rice compression
    else
        for _ in 1:thisblock
            diff, pos, buffer = decode_value!(encoded, fs-1, pos, buffer)
            lastpix = wrap(lastpix + diff)
            decoded[iter] = lastpix
            iter += 1
        end
    end

    return pos, buffer, lastpix, iter
end

"""
    decode(rice::Rice{T}, encoded::AbstractVector{UInt8}) -> Vector{T}

Decodes the Rice-coded bytes `encoded` into the `rice.npix` integers of the type `T` that they were encoded from, in blocks of `rice.blocksize` pixels.
"""
function decode(rice::Rice{T}, encoded::AbstractVector{UInt8}) where T

    #Assign constants based on the integer type
    nx = rice.npix
    nblock = rice.blocksize
    typelen = sizeof(T) * 8
    fsmax = ricefsmax(T)
    fsbits = ndigits(typelen, base = 2) - 1
    bbits = 1 << fsbits

    #Initialize decoding variables
    decoded = zeros(T, nx)
    pos = 1
    buffer::UInt8 = 8
    iter = 1

    #Decode the initial value
    initial, pos, buffer = binary_decode!(encoded, bbits, pos, buffer)
    lastpix = Int(initial % T)

    #Decode differences one block at a time
    thisblock = nblock
    i = 0
    while i < nx
        if nx-i < nblock
            thisblock = nx-i
        end
        pos, buffer, lastpix, iter = decode_block!(encoded, decoded, pos, buffer, lastpix, thisblock, fsmax, fsbits, iter)
        i += nblock
    end

    return decoded
end
