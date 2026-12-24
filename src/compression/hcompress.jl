####    H-compress compression of the 2-dimensional integer images of a tile (Sect. 10.4.4 of the standard)

#  The H-compress algorithm is that of R. White at the STScI (1992), as the C implementation of cfitsio has it (htrans, digitize, encode, and the quadtree coding of the bit planes; and, from the
#  bytes to the image, decode, undigitize, and hinv with its smoothing). The array of the image is that of the C code: the pixels are in the order of the Julia array, whose first axis is
#  the fast one, which is the axis of `ny` of the C code, and the second axis is that of `nx`. The bytes have `nx` and then `ny` in them, so the first value of the bytes is the second axis of
#  the Julia array.

"""
    HCompress(; scale = 0, divisor = 0, smooth = false)

The H-compress compression of the 2-dimensional integer images of a tile (`ZCMPTYPE = 'HCOMPRESS_1'`, Sect. 10.4.4 of the standard), whose fields are the parameter `ZNAME = 'SCALE'`, which is
the `scale` or the `divisor`, and `ZNAME = 'SMOOTH'`, whether the decompressed image is smoothed, which removes the blocks of a lossy compression, and is false by default.

The compression is lossless if the `scale` and the `divisor` are 0, which is the default. The `scale` is a floating-point number that is a multiple of the RMS noise of the tile (the least of the 2nd,
3rd, and 5th order estimates of the background noise that cfitsio makes), so the coefficients of the transform of a tile are divided by the integer that is the scale times the noise of the tile,
rounded. The `divisor` is the integer that divides the coefficients of every tile (`divisor = 4` divides them by 4 whatever the tile is). The `scale` and the `divisor` are exclusive, and a divisor of 0
or 1 is lossless. The keyword `ZVAL1` is that of cfitsio: the `scale` if it is positive, and minus the `divisor` if it is negative. The divisor of the tile is in the compressed bytes, so the divisor
of the decoding is that of the bytes.

`encode(hcompress, image)` is the bytes of the image, a matrix of integers of 32 bits or less, and `decode(hcompress, bytes)` is the image, a matrix of `Int32`. A failure is an `HCompressError`.
"""
struct HCompress <: CompressionType
    scale::Float32
    divisor::Int32
    smooth::Bool
    function HCompress(scale::Real, divisor::Integer, smooth::Bool)
        isfinite(scale) && scale >= 0 || throw(ArgumentError("The scale of the H-compress compression is a finite number that is not negative, but it is $scale; use the divisor for an absolute factor."))
        0 <= divisor <= typemax(Int32) || throw(ArgumentError("The divisor of the H-compress compression is an integer from 0 to $(typemax(Int32)), but it is $divisor."))
        (scale > 0 && divisor > 0) && throw(ArgumentError("The scale and the divisor of the H-compress compression are exclusive, but they are $scale and $divisor."))
        new(Float32(scale), divisor, smooth)
    end
end
HCompress(; scale::Real = 0, divisor::Integer = 0, smooth::Bool = false) = HCompress(scale, divisor, smooth)

"""
    HCompressError(msg)

The error of the H-compress compression of an image that cannot be encoded, and of the bytes that cannot be decoded.
"""
struct HCompressError <: Exception
    msg::String
end
Base.showerror(io::IO, error::HCompressError) = print(io, "HCompressError: ", error.msg)

#  The two bytes that begin the H-compress bytes
const HCOMPRESSMAGIC = UInt8[0xDD, 0x99]

#  The Huffman codes of the values of 4 bits of the quadtree, and the number of bits of each (the bits of the code of the value `v` are `HUFFMANCODE[v + 1]` of `HUFFMANBITS[v + 1]` bits)
const HUFFMANCODE = (0x3e, 0x00, 0x01, 0x08, 0x02, 0x09, 0x1a, 0x1b, 0x03, 0x1c, 0x0a, 0x1d, 0x0b, 0x1e, 0x3f, 0x0c)
const HUFFMANBITS = (6, 3, 3, 4, 3, 4, 5, 5, 3, 5, 4, 5, 4, 5, 6, 4)

#  The log2 of the larger of the dimensions, rounded up to the next power of 2 (the number of reductions of the transform)
function hlog2(n::Integer)
    log2n = Int(floor(log2(n) + 0.5))
    n > (1 << log2n) ? log2n + 1 : log2n
end

####    The arrays that are reused

#  The arrays that the noise of a tile is estimated with: the differences of a row, the pixels of a row, and the medians of the rows
struct NoiseSpace{T}
    differences2::Vector{T}
    differences3::Vector{T}
    differences5::Vector{T}
    row::Vector{T}
    scratch::Vector{T}
    medians2::Vector{Float64}
    medians3::Vector{Float64}
    medians5::Vector{Float64}
end
NoiseSpace{T}() where T = NoiseSpace(T[], T[], T[], T[], T[], Float64[], Float64[], Float64[])

#  The arrays of a tile whose rows have `nx` pixels: the differences are zeros, and there are no medians
function Base.resize!(space::NoiseSpace{T}, nx::Integer) where T
    for differences in (space.differences2, space.differences3, space.differences5)
        fill!(resize!(differences, nx), zero(T))
    end
    resize!(space.row, nx)
    resize!(space.scratch, nx)
    foreach(empty!, (space.medians2, space.medians3, space.medians5))
    space
end

#  The value of the rank `k` of the values, which are partly sorted, with the array `scratch`, which is at least as long, where `partialsort!` takes one
#  (before Julia 1.12 it does not, and makes its own)
if hasmethod(partialsort!, Tuple{Vector{Int64}, Int, Base.Order.ForwardOrdering}, (:scratch,))
    select!(values::AbstractVector, k::Integer, scratch::Vector) = partialsort!(values, k, Base.Order.Forward; scratch)
else
    select!(values::AbstractVector, k::Integer, scratch::Vector) = partialsort!(values, k)
end

#  Put the medians of the `nvals` differences of a row, `nvals2` of which are of the 2nd order, in the medians of the rows. The 2nd order differences have values of the rows before, so their
#  order is that of the C code (`quickselect!`), but the others are all of this row
function Base.push!(space::NoiseSpace, nvals::Integer, nvals2::Integer)
    if nvals == 1
        nvals2 == 1 && push!(space.medians2, space.differences2[1])
        push!(space.medians3, space.differences3[1])
        push!(space.medians5, space.differences5[1])
    else
        nvals2 > 1 && push!(space.medians2, quickselect!(space.differences2, nvals))
        push!(space.medians3, select!(view(space.differences3, 1:nvals), (nvals + 1) ÷ 2, space.scratch))
        push!(space.medians5, select!(view(space.differences5, 1:nvals), (nvals + 1) ÷ 2, space.scratch))
    end
    space
end

#  The arrays that a tile is encoded or decoded with: the coefficients of its transform, those that a shuffle puts aside, the 4-bit values of the blocks of a quadtree, the bytes of its codes,
#  the bits that are written, and the arrays of its noise
struct HCompressSpace
    coefficients::Vector{Int64}
    shuffled::Vector{Int64}
    blocks::Vector{UInt8}
    codes::Vector{UInt8}
    bits::BitFill
    noise::NoiseSpace{Int64}
end
HCompressSpace() = HCompressSpace(Int64[], Int64[], UInt8[], UInt8[], BitFill(0), NoiseSpace{Int64}())
Workspace(::HCompress) = Workspace(HCompressSpace())
Base.close(::Workspace{HCompressSpace}) = nothing

####    The bits that are written and read

#  (the bits are written with `putbits!` of `BitFill` of compression.jl)

#  The bytes that are read, the index of the next byte, and the bits that are read of a byte and not used yet, which are the lowest `nbits` bits of `buffer`
mutable struct BitReader{V <: AbstractVector{UInt8}}
    bytes::V
    next::Int
    buffer::UInt64
    nbits::Int
end
BitReader(bytes::AbstractVector{UInt8}) = BitReader(bytes, 1, UInt64(0), 0)

#  The bytes before the bits of the bytes that were read are not used
function startbits!(r::BitReader)
    r.buffer, r.nbits = UInt64(0), 0
    nothing
end

function takebytes!(r::BitReader, n::Integer)
    r.next + n - 1 <= length(r.bytes) || throw(HCompressError("The H-compress bytes end before the image is complete."))
    bytes = view(r.bytes, r.next:r.next + n - 1)
    r.next += n
    bytes
end

function getbits!(r::BitReader, n::Integer)
    while r.nbits < n
        r.next <= length(r.bytes) || throw(HCompressError("The H-compress bytes end before the image is complete."))
        r.buffer = (r.buffer << 8) | r.bytes[r.next]
        r.next += 1
        r.nbits += 8
    end
    r.nbits -= n
    value = Int((r.buffer >> r.nbits) & ((UInt64(1) << n) - 1))
    r.buffer &= (UInt64(1) << r.nbits) - 1
    value
end

#  The integer of the bytes in the big-endian order
function getint!(r::BitReader, nbytes::Integer)
    value = 0
    for byte in takebytes!(r, nbytes)
        value = (value << 8) | byte
    end
    nbytes == 4 ? Int(value % Int32) : value
end

function putint!(w, value::Integer, nbytes::Integer)
    for k in nbytes - 1:-1:0
        putbits!(w, (value % UInt64) >> (8k), 8)
    end
    nothing
end

####    The encoding of an image to the bytes

#  Shuffle the `n` elements of a at the `stride`, so the elements of the even indices (from 0) are first, and then those of the odd indices, as the transform groups the coefficients by order
#  (`first` is the index of the first element)
function shuffle!(a::AbstractVector{Int64}, first::Integer, n::Integer, stride::Integer, tmp::Vector{Int64})
    #  copy the odd elements to tmp
    k = 0
    for i in 1:2:n - 1
        k += 1
        tmp[k] = a[first + stride * i + 1]
    end
    #  compress the even elements into the first half of a
    p = 1
    for i in 2:2:n - 1
        a[first + stride * p + 1] = a[first + stride * i + 1]
        p += 1
    end
    #  put the odd elements into the second half
    for t in 1:k
        a[first + stride * p + 1] = tmp[t]
        p += 1
    end
    nothing
end

#  `shuffle!` of the first `nytop` pixels of each of the first `nxtop` rows (the stride of a row is `ny`) across the rows, a row at a time: the rows of the even indices are first, and then those
#  of the odd indices, which are put aside in `tmp`
function separate!(a::Vector{Int64}, nxtop::Integer, nytop::Integer, ny::Integer, tmp::Vector{Int64})
    odd = nxtop ÷ 2
    for k in 1:odd
        copyto!(tmp, (k - 1) * nytop + 1, a, (2k - 1) * ny + 1, nytop)
    end
    for p in 1:(nxtop - 1) ÷ 2
        copyto!(a, p * ny + 1, a, 2p * ny + 1, nytop)
    end
    for k in 1:odd
        copyto!(a, ((nxtop + 1) ÷ 2 + k - 1) * ny + 1, tmp, (k - 1) * nytop + 1, nytop)
    end
end

#  The H-transform of the image of `nx` rows of `ny` pixels (the pixel of the row `i` and column `j` is a[i * ny + j + 1])
function htrans!(a::Vector{Int64}, nx::Integer, ny::Integer, tmp::Vector{Int64} = Int64[])
    nmax = max(nx, ny)
    log2n = hlog2(nmax)
    resize!(tmp, max((nmax + 1) ÷ 2, (nx ÷ 2) * ny))
    shift = 0
    mask = -2
    mask2 = mask << 1
    prnd = 1
    prnd2 = prnd << 1
    nrnd2 = prnd2 - 1
    nxtop, nytop = nx, ny
    for _ in 1:log2n
        oddx, oddy = nxtop % 2, nytop % 2
        i = 0
        while i < nxtop - oddx
            s00 = i * ny
            s10 = s00 + ny
            j = 0
            while j < nytop - oddy
                a00, a01, a10, a11 = Int(a[s00 + 1]), Int(a[s00 + 2]), Int(a[s10 + 1]), Int(a[s10 + 2])
                #  divide h0, hx, hy, hc by 2 (1 the first time through)
                h0 = (a11 + a10 + a01 + a00) >> shift
                hx = (a11 + a10 - a01 - a00) >> shift
                hy = (a11 - a10 + a01 - a00) >> shift
                hc = (a11 - a10 - a01 + a00) >> shift
                #  throw away the 2 bottom bits of h0, and the bottom bit of hx and hy, rounded the same for positive and negative numbers
                a[s10 + 2] = hc % Int64
                a[s10 + 1] = (((hx >= 0) ? (hx + prnd) : hx) & mask) % Int64
                a[s00 + 2] = (((hy >= 0) ? (hy + prnd) : hy) & mask) % Int64
                a[s00 + 1] = (((h0 >= 0) ? (h0 + prnd2) : (h0 + nrnd2)) & mask2) % Int64
                s00 += 2
                s10 += 2
                j += 2
            end
            if oddy == 1
                #  the last element of a row of an odd length
                a00, a10 = Int(a[s00 + 1]), Int(a[s10 + 1])
                h0 = (a10 + a00) << (1 - shift)
                hx = (a10 - a00) << (1 - shift)
                a[s10 + 1] = (((hx >= 0) ? (hx + prnd) : hx) & mask) % Int64
                a[s00 + 1] = (((h0 >= 0) ? (h0 + prnd2) : (h0 + nrnd2)) & mask2) % Int64
            end
            i += 2
        end
        if oddx == 1
            #  the last row of a column of an odd length
            s00 = i * ny
            j = 0
            while j < nytop - oddy
                a00, a01 = Int(a[s00 + 1]), Int(a[s00 + 2])
                h0 = (a01 + a00) << (1 - shift)
                hy = (a01 - a00) << (1 - shift)
                a[s00 + 2] = (((hy >= 0) ? (hy + prnd) : hy) & mask) % Int64
                a[s00 + 1] = (((h0 >= 0) ? (h0 + prnd2) : (h0 + nrnd2)) & mask2) % Int64
                s00 += 2
                j += 2
            end
            if oddy == 1
                #  the corner element
                h0 = Int(a[s00 + 1]) << (2 - shift)
                a[s00 + 1] = (((h0 >= 0) ? (h0 + prnd2) : (h0 + nrnd2)) & mask2) % Int64
            end
        end
        #  shuffle in each dimension to group the coefficients by order
        for i in 0:nxtop - 1
            shuffle!(a, i * ny, nytop, 1, tmp)
        end
        separate!(a, nxtop, nytop, ny, tmp)
        #  the image is reduced by 2 (and rounded up), and the divisors are 2 times larger
        nxtop = (nxtop + 1) >> 1
        nytop = (nytop + 1) >> 1
        shift = 1
        mask = mask2
        prnd = prnd2
        mask2 = mask2 << 1
        prnd2 = prnd2 << 1
        nrnd2 = prnd2 - 1
    end
    a
end

#  Divide the coefficients by the scale, rounded away from zero by half of it
function digitize!(a::Vector{Int64}, scale::Integer)
    scale <= 1 && return a
    d = (scale + 1) ÷ 2 - 1
    for k in eachindex(a)
        v = Int(a[k])
        a[k] = (((v > 0) ? (v + d) : (v - d)) ÷ scale) % Int64
    end
    a
end

#  The 4-bit values of the bit `bit` of the 2x2 blocks of the quadrant of `nx` rows and `ny` columns that begins at `first` (the stride of a row is `n`), which are in `b`:
#  the bit of the pixel of the row and column of the block, the next column, the next row, and the next row and column, are the bits 3, 2, 1, and 0
function qtreeonebit!(b::Vector{UInt8}, a::Vector{Int64}, first::Integer, n::Integer, nx::Integer, ny::Integer, bit::Integer)
    bitof(index) = (abs(Int(a[first + index + 1])) >> bit) & 1
    k = 0
    i = 0
    while i < nx - 1
        s00 = n * i
        s10 = s00 + n
        j = 0
        while j < ny - 1
            k += 1
            b[k] = UInt8((bitof(s10 + 1)) | (bitof(s10) << 1) | (bitof(s00 + 1) << 2) | (bitof(s00) << 3))
            s00 += 2
            s10 += 2
            j += 2
        end
        if j < ny
            k += 1
            b[k] = UInt8((bitof(s10) << 1) | (bitof(s00) << 3))
        end
        i += 2
    end
    if i < nx
        s00 = n * i
        j = 0
        while j < ny - 1
            k += 1
            b[k] = UInt8((bitof(s00 + 1) << 2) | (bitof(s00) << 3))
            s00 += 2
            j += 2
        end
        if j < ny
            k += 1
            b[k] = UInt8(bitof(s00) << 3)
        end
    end
    b
end

#  Reduce the 4-bit values of a (`nx` rows of `ny` values, with the stride `n`) to those of 2x2 blocks of them, whose bits are whether the values are not zero, in place
function qtreereduce!(a::Vector{UInt8}, n::Integer, nx::Integer, ny::Integer)
    nonzero(index) = a[index + 1] != 0 ? 1 : 0
    k = 0
    i = 0
    while i < nx - 1
        s00 = n * i
        s10 = s00 + n
        j = 0
        while j < ny - 1
            k += 1
            a[k] = UInt8(nonzero(s10 + 1) | (nonzero(s10) << 1) | (nonzero(s00 + 1) << 2) | (nonzero(s00) << 3))
            s00 += 2
            s10 += 2
            j += 2
        end
        if j < ny
            k += 1
            a[k] = UInt8((nonzero(s10) << 1) | (nonzero(s00) << 3))
        end
        i += 2
    end
    if i < nx
        s00 = n * i
        j = 0
        while j < ny - 1
            k += 1
            a[k] = UInt8((nonzero(s00 + 1) << 2) | (nonzero(s00) << 3))
            s00 += 2
            j += 2
        end
        if j < ny
            k += 1
            a[k] = UInt8(nonzero(s00) << 3)
        end
    end
    a
end

#  The Huffman codes of the non-zero values of a, which are collected in `buffer` from the lowest bit up, a byte at a time (`state` has the bits that do not fill a byte yet, `bits` and `nbits`, and the
#  bytes of the buffer, `count`). It is true if the buffer is full, and the codes are more than the bits of the quadrant.
mutable struct CodeBuffer
    bytes::Vector{UInt8}
    limit::Int
    count::Int
    bits::UInt64
    nbits::Int
end

function bufcopy!(c::CodeBuffer, a::Vector{UInt8}, n::Integer)
    bmax = c.limit
    for i in 1:n
        v = a[i]
        v == 0 && continue
        c.bits |= UInt64(HUFFMANCODE[v + 1]) << c.nbits
        c.nbits += HUFFMANBITS[v + 1]
        if c.nbits >= 8
            c.count += 1
            c.bytes[c.count] = UInt8(c.bits & 0xff)
            c.count >= bmax && return true
            c.bits >>= 8
            c.nbits -= 8
        end
    end
    false
end

#  The bit planes of a quadrant of `nqx` rows and `nqy` columns that begins at `first` (the stride of a row is `n`), from the highest, each as the quadtree of its 4-bit blocks, or as the
#  blocks as they are if the quadtree is not smaller
function qtreeencode!(w, a::Vector{Int64}, first::Integer, n::Integer, nqx::Integer, nqy::Integer, nbitplanes::Integer, scratch::Vector{UInt8}, code::CodeBuffer)
    nbitplanes == 0 && return nothing
    nqmax = max(nqx, nqy)
    log2n = hlog2(nqmax)
    nqx2, nqy2 = (nqx + 1) >> 1, (nqy + 1) >> 1
    bmax = (nqx2 * nqy2 + 1) ÷ 2
    code.limit = max(bmax, 1)
    for bit in nbitplanes - 1:-1:0
        code.count, code.bits, code.nbits = 0, UInt64(0), 0
        qtreeonebit!(scratch, a, first, n, nqx, nqy, bit)
        nx, ny = (nqx + 1) >> 1, (nqy + 1) >> 1
        direct = bufcopy!(code, scratch, nx * ny)
        if !direct
            for _ in 1:log2n - 1
                qtreereduce!(scratch, ny, nx, ny)
                nx, ny = (nx + 1) >> 1, (ny + 1) >> 1
                if bufcopy!(code, scratch, nx * ny)
                    direct = true
                    break
                end
            end
        end
        if direct
            #  the quadtree is not smaller: the code of the blocks of the plane, 0, and the blocks
            putbits!(w, 0x0, 4)
            qtreeonebit!(scratch, a, first, n, nqx, nqy, bit)
            for k in 1:nqx2 * nqy2
                putbits!(w, scratch[k], 4)
            end
        else
            #  the code of the quadtree, 0xF, and the codes, from the root, which are those of the buffer in the order that is the reverse of that they were collected
            putbits!(w, 0xf, 4)
            if code.count == 0
                if code.nbits > 0
                    putbits!(w, code.bits & ((UInt64(1) << code.nbits) - 1), code.nbits)
                else
                    #  no value is not zero: the code of 0 for the root
                    putbits!(w, HUFFMANCODE[1], HUFFMANBITS[1])
                end
            else
                code.nbits > 0 && putbits!(w, code.bits & ((UInt64(1) << code.nbits) - 1), code.nbits)
                for i in code.count:-1:1
                    putbits!(w, code.bytes[i], 8)
                end
            end
        end
    end
    nothing
end

#  Put the signs of the values that are not 0, a bit of 1 for a negative one, 32 at a time
function putsigns!(w, a::Vector{Int64})
    signs, count = UInt64(0), 0
    for value in a
        nonzero = value != 0
        signs = (signs << nonzero) | UInt64(value < 0)
        count += nonzero
        if count == 32
            putbits!(w, signs, 32)
            count = 0
        end
    end
    count > 0 && putbits!(w, signs, count)
    w
end

#  The bits of the transformed and digitized image `a` of `nx` columns and `ny` rows (`first`, which is the sum of all the pixels, is not compressed, and is 0 in `a`, and the signs are those of the values), which
#  are put in the writer: the header, the bit planes of the 3 quadrants, and the signs. `a` is not changed. The buffers of the quadtrees are made once.
function hwrite!(w, a::Vector{Int64}, first::Integer, nx::Integer, ny::Integer, scale::Integer, nbitplanes, scratch::Vector{UInt8}, code::CodeBuffer)
    for byte in HCOMPRESSMAGIC
        putbits!(w, byte, 8)
    end
    putint!(w, nx, 4)
    putint!(w, ny, 4)
    putint!(w, scale, 4)
    #  the first value does not compress well
    putint!(w, first, 8)
    for q in 1:3
        putbits!(w, nbitplanes[q], 8)
    end
    #  the bit planes of each of 3 quadrants, which are those of the top left, the top right and bottom left, and the bottom right (the absolute values of a, without the first)
    nx2, ny2 = (nx + 1) >> 1, (ny + 1) >> 1
    qtreeencode!(w, a, 0, ny, nx2, ny2, nbitplanes[1], scratch, code)
    qtreeencode!(w, a, ny2, ny, nx2, ny ÷ 2, nbitplanes[2], scratch, code)
    qtreeencode!(w, a, ny * nx2, ny, nx ÷ 2, ny2, nbitplanes[2], scratch, code)
    qtreeencode!(w, a, ny * nx2 + ny2, ny, nx ÷ 2, ny ÷ 2, nbitplanes[3], scratch, code)
    #  zero is the symbol of the end of the bit planes, and the signs of the non-zero values are after them, from the next byte
    putbits!(w, 0x0, 4)
    finishbits!(w)
    putsigns!(w, a)
end

####    The scale of a tile: the noise of its pixels

#  The median of the first `n` values of `arr`, as the C functions quick_select_longlong and quick_select_float of cfitsio give it, which permutes the values (the median of 2 values is the first of them in order, and
#  that of an even number is the lower middle one). The indices of the C code, which are from 0, are those of `arr` less 1
function quickselect!(arr::AbstractVector{<:Real}, n::Integer)
    low, high = 0, n - 1
    median = (low + high) ÷ 2
    while true
        high <= low && return arr[median + 1]
        if high == low + 1
            arr[low + 1] > arr[high + 1] && ((arr[low + 1], arr[high + 1]) = (arr[high + 1], arr[low + 1]))
            return arr[median + 1]
        end
        #  the median of the low, the middle, and the high values is put at the low position
        middle = (low + high) ÷ 2
        arr[middle + 1] > arr[high + 1] && ((arr[middle + 1], arr[high + 1]) = (arr[high + 1], arr[middle + 1]))
        arr[low + 1] > arr[high + 1] && ((arr[low + 1], arr[high + 1]) = (arr[high + 1], arr[low + 1]))
        arr[middle + 1] > arr[low + 1] && ((arr[middle + 1], arr[low + 1]) = (arr[low + 1], arr[middle + 1]))
        #  the low value, which is at the middle position now, is put at the position low + 1
        arr[middle + 1], arr[low + 2] = arr[low + 2], arr[middle + 1]
        ll, hh = low + 1, high
        while true
            ll += 1
            while arr[low + 1] > arr[ll + 1] ll += 1 end
            hh -= 1
            while arr[hh + 1] > arr[low + 1] hh -= 1 end
            hh < ll && break
            arr[ll + 1], arr[hh + 1] = arr[hh + 1], arr[ll + 1]
        end
        arr[low + 1], arr[hh + 1] = arr[hh + 1], arr[low + 1]
        hh <= median && (low = ll)
        hh >= median && (high = hh - 1)
    end
end

#  The median of the values of the rows, which is the mean of the 2 middle ones if there is an even number of them
function rowsmedian!(values::AbstractVector{Float64})
    n = length(values)
    n == 0 && return 0.0
    n == 1 && return values[1]
    sort!(values)
    (values[(n - 1) ÷ 2 + 1] + values[n ÷ 2 + 1]) / 2
end

"""
    hnoise(values, nx, nullvalue) -> Float64

The RMS noise of the background of the pixels `values` of an image whose rows have `nx` pixels, which is the least of the estimates of the 2nd, 3rd, and 5th order median absolute differences that
`fits_img_stats_int` of cfitsio gives (R. White; Stoehr et al., 2007): for each row, the median of the absolute values of the differences `v5 - v7`, `2 v5 - v3 - v7`, and
`6 v5 - 4 v3 - 4 v7 + v1 + v9` of the pixels that are defined, which are not those of a constant region, and then the median of the rows, times 1.0483579, 0.6052697, and 0.1772048. The pixels
that are `nullvalue` are not counted (`nothing` has none), and an image of rows of fewer than 9 pixels is one row. The noise is 0 if there are too few pixels.
The medians are those of the C code, which takes that of the 2nd order differences from as many differences as those of the other orders, so that its few unset values count.
"""
function hnoise(values::AbstractVector{<:Integer}, nx::Integer, nullvalue::Union{Integer, Nothing}, space::NoiseSpace{Int64} = NoiseSpace{Int64}())
    npix = length(values)
    ny = npix ÷ nx
    if nx < 9
        nx, ny = npix, 1
    end
    nx < 9 && return 0.0
    resize!(space, nx)
    differences2, differences3, differences5, row = space.differences2, space.differences3, space.differences5, space.row
    for j in 1:ny
        m = 0
        for i in 1:nx
            v = values[(j - 1) * nx + i]
            (!isnothing(nullvalue) && v == nullvalue) && continue
            row[m += 1] = v
        end
        m < 9 && continue
        nvals = nvals2 = 0
        for k in 9:m
            v1, v3, v4, v5, v6, v7, v9 = row[k - 8], row[k - 6], row[k - 5], row[k - 4], row[k - 3], row[k - 2], row[k]
            if !(v5 == v6 && v6 == v7)
                differences2[nvals2 += 1] = abs(v5 - v7)
            end
            if !(v3 == v4 && v4 == v5 && v5 == v6 && v6 == v7)
                nvals += 1
                differences3[nvals] = abs(2v5 - v3 - v7)
                differences5[nvals] = abs(6v5 - 4v3 - 4v7 + v1 + v9)
            end
        end
        nvals == 0 && continue
        push!(space, nvals, nvals2)
    end
    noise2, noise3, noise5 = 1.0483579 * rowsmedian!(space.medians2), 0.6052697 * rowsmedian!(space.medians3), 0.1772048 * rowsmedian!(space.medians5)
    noise2 != 0 && noise2 < noise3 && (noise3 = noise2)
    noise5 != 0 && noise5 < noise3 && (noise3 = noise5)
    noise3
end

"""
    hscale(hcompress, values, nx, nullvalue) -> Int

The integer that the coefficients of the transform of the tile `values` (rows of `nx` pixels) are divided by, which is that of cfitsio: the divisor of `hcompress` if it has one, and otherwise its scale times the noise of the tile (`hnoise`)
as a 32-bit floating-point number, rounded. It is 0 if the compression is lossless.
"""
function hscale(hcompress::HCompress, values::AbstractVector{<:Integer}, nx::Integer, nullvalue::Union{Integer, Nothing}, space::NoiseSpace{Int64} = NoiseSpace{Int64}())
    hcompress.divisor > 0 && return Int(hcompress.divisor)
    hcompress.scale > 0 || return 0
    scale = Float32(Float64(hcompress.scale) * hnoise(values, nx, nullvalue, space))
    scale > 0 || return 0
    trunc(Int, min(Float64(scale) + 0.5, Float64(typemax(Int32))))
end

#  The largest absolute values of the 3 quadrants of the coefficients of `nx` rows of `ny` pixels: the top left, the top right and bottom left, and the bottom right
function maxima(a::Vector{Int64}, nx::Integer, ny::Integer)
    nx2, ny2 = (nx + 1) >> 1, (ny + 1) >> 1
    largest(rows, columns) = mapreduce(i -> maximum(abs, view(a, (i * ny + 1) .+ columns); init = 0), max, rows; init = 0)
    (largest(0:nx2 - 1, 0:ny2 - 1), max(largest(0:nx2 - 1, ny2:ny - 1), largest(nx2:nx - 1, 0:ny2 - 1)), largest(nx2:nx - 1, ny2:ny - 1))
end

"""
    encode(hcompress::HCompress, image::AbstractMatrix{<:Integer}) -> Vector{UInt8}

The bytes of the `image` that the H-compress algorithm gives with the scale of `hcompress`: the transform of the image, whose coefficients are divided by the divisor that the scale says (`hscale`), and the bit planes of their absolute
values that are coded by quadtrees, with the signs. The first axis of the matrix is the fast one. The values are of 32 bits or less, and are not more than the transform can hold. A failure is an `HCompressError`.

The arrays that it makes are the bytes that it returns, the copy of the image that the transform changes (the transform is in place, and the image is not changed), and the buffers of the quadtrees,
which `FITSFiles.encode!` reuses with a `FITSFiles.Workspace`. The bits are put in one pass in an array of the largest size that they can have, from which the bytes are copied.
"""
encode(hcompress::HCompress, image::AbstractMatrix{<:Integer}) = encode!(UInt8[], hcompress, image)

function encode!(buffer::Vector{UInt8}, hcompress::HCompress, image::AbstractMatrix{<:Integer}; space = nothing)
    ny, nx = size(image)
    (ny >= 1 && nx >= 1) || throw(HCompressError("The H-compress image has $ny rows and $nx columns, but it has at least one of each."))
    nel = nx * ny
    state = isnothing(space) ? HCompressSpace() : space.state
    a = resize!(state.coefficients, nel)
    for (k, value) in enumerate(image)
        typemin(Int32) <= value <= typemax(Int32) || throw(HCompressError("The H-compress image has a value that is not a 32-bit integer."))
        a[k] = Int64(value)
    end
    scale = hscale(hcompress, a, ny, nothing, state.noise)
    htrans!(a, nx, ny, state.shuffled)
    digitize!(a, scale)
    #  the number of bit planes of each of the 3 quadrants (the first value is written apart, and is not a coefficient)
    first = a[1]
    a[1] = 0
    nx2, ny2 = (nx + 1) >> 1, (ny + 1) >> 1
    vmax = maxima(a, nx, ny)
    nbitplanes = map(v -> v > 0 ? 8 * sizeof(Int) - leading_zeros(v) : 0, vmax)
    #  the buffers of the quadtrees are those of the largest quadrant, which is the first
    nq2 = ((nx2 + 1) >> 1) * ((ny2 + 1) >> 1)
    bmax = (nq2 + 1) ÷ 2
    blocks = resize!(state.blocks, max(2 * bmax, nq2, 1))
    code = CodeBuffer(resize!(state.codes, max(bmax, 1)), 1, 0, UInt64(0), 0)
    #  (the bits are put in an array of the most that they can be, and are copied to the bytes that are returned: the header, for each plane of a quadrant the code and the blocks as they are, or the code of
    #  the quadtree, which is not more than the blocks, with the end of the byte, and the signs)
    nbits = 8 * 25 + 4 + 8 + nel
    for (nbitplane, nqx, nqy) in ((nbitplanes[1], nx2, ny2), (nbitplanes[2], nx2, ny ÷ 2), (nbitplanes[2], nx ÷ 2, ny2), (nbitplanes[3], nx ÷ 2, ny ÷ 2))
        nbits += nbitplane * (4 * ((nqx + 1) >> 1) * ((nqy + 1) >> 1) + 20)
    end
    w = hwrite!(resize!(state.bits, nbits), a, first, nx, ny, scale, nbitplanes, blocks, code)
    finishbits!(w)
    copyto!(resize!(buffer, w.pos), 1, w.bytes, 1, w.pos)
end

####    The decoding of the bytes to an image

#  The Huffman code of a value of 4 bits that is read
function gethuffman!(r::BitReader)
    c = getbits!(r, 3)
    c < 4 && return 1 << c
    c = getbits!(r, 1) | (c << 1)
    if c < 13
        c == 8 && return 3
        c == 9 && return 5
        c == 10 && return 10
        c == 11 && return 12
        return 15
    end
    c = getbits!(r, 1) | (c << 1)
    if c < 31
        c == 26 && return 6
        c == 27 && return 7
        c == 28 && return 9
        c == 29 && return 11
        return 13
    end
    c = getbits!(r, 1) | (c << 1)
    c == 62 ? 0 : 14
end

#  The inverse of `shuffle!`: the first half of the `n` elements of a at the `stride` goes to the elements of the even indices, and the second half to those of the odd indices
function unshuffle!(a::AbstractVector{Int64}, first::Integer, n::Integer, stride::Integer, tmp::Vector{Int64})
    nhalf = (n + 1) >> 1
    #  copy the second half to tmp
    k = 0
    for i in nhalf:n - 1
        k += 1
        tmp[k] = a[first + stride * i + 1]
    end
    #  distribute the first half to the even elements
    for i in nhalf - 1:-1:0
        a[first + stride * 2i + 1] = a[first + stride * i + 1]
    end
    #  distribute the second half, which is in tmp, to the odd elements
    t = 0
    for i in 1:2:n - 1
        t += 1
        a[first + stride * i + 1] = tmp[t]
    end
    nothing
end

#  The inverse of `separate!`
function interleave!(a::Vector{Int64}, nxtop::Integer, nytop::Integer, ny::Integer, tmp::Vector{Int64})
    nhalf = (nxtop + 1) >> 1
    for k in 1:nxtop - nhalf
        copyto!(tmp, (k - 1) * nytop + 1, a, (nhalf + k - 1) * ny + 1, nytop)
    end
    for i in nhalf - 1:-1:1
        copyto!(a, 2i * ny + 1, a, i * ny + 1, nytop)
    end
    for k in 1:nxtop - nhalf
        copyto!(a, (2k - 1) * ny + 1, tmp, (k - 1) * nytop + 1, nytop)
    end
end

#  Expand the 4-bit values of a (`(nx + 1) ÷ 2` rows of `(ny + 1) ÷ 2` values) to the bits of the 2x2 blocks of them, as `nx` rows of `ny` bits, in place from the end
function qtreecopy!(a::Vector{UInt8}, nx::Integer, ny::Integer)
    nx2, ny2 = (nx + 1) >> 1, (ny + 1) >> 1
    k = ny2 * (nx2 - 1) + ny2 - 1
    for i in nx2 - 1:-1:0
        s00 = 2 * (ny * i + ny2 - 1)
        for j in ny2 - 1:-1:0
            v = a[k + 1]
            a[s00 + 1] = (v >> 3) & 1
            if j * 2 + 1 < ny
                a[s00 + 2] = (v >> 2) & 1
                if i * 2 + 1 < nx
                    a[s00 + ny + 2] = v & 1
                    a[s00 + ny + 1] = (v >> 1) & 1
                end
            elseif i * 2 + 1 < nx
                a[s00 + ny + 1] = (v >> 1) & 1
            end
            s00 -= 2
            k -= 1
        end
    end
    a
end

#  One expansion of the quadtree: the values of a (`nx` rows of `ny` values) are expanded to the bits of the 2x2 blocks of them, and the Huffman code of each bit that is 1 is read, from the last
function qtreeexpand!(r::BitReader, a::Vector{UInt8}, nx::Integer, ny::Integer)
    qtreecopy!(a, nx, ny)
    for i in nx * ny:-1:1
        a[i] != 0 && (a[i] = gethuffman!(r))
    end
    a
end

#  Insert the bit `bit` of the 4-bit values of the blocks of the quadrant of `nx` rows and `ny` columns that begins at `first` (the stride of a row is `n`)
function qtreebitins!(b::Vector{Int64}, first::Integer, n::Integer, a::Vector{UInt8}, nx::Integer, ny::Integer, bit::Integer)
    set!(index, v) = (b[first + index + 1] |= Int64(v & 1) << bit)
    k = 0
    i = 0
    while i < nx - 1
        s00 = n * i
        j = 0
        while j < ny - 1
            v = a[k + 1]
            set!(s00, v >> 3)
            set!(s00 + 1, v >> 2)
            set!(s00 + n, v >> 1)
            set!(s00 + n + 1, v)
            s00 += 2
            k += 1
            j += 2
        end
        if j < ny
            v = a[k + 1]
            set!(s00, v >> 3)
            set!(s00 + n, v >> 1)
            k += 1
        end
        i += 2
    end
    if i < nx
        s00 = n * i
        j = 0
        while j < ny - 1
            v = a[k + 1]
            set!(s00, v >> 3)
            set!(s00 + 1, v >> 2)
            s00 += 2
            k += 1
            j += 2
        end
        if j < ny
            set!(s00, a[k + 1] >> 3)
        end
    end
    nothing
end

#  The bit planes of a quadrant of `nqx` rows and `nqy` columns that begins at `first` (the stride of a row is `n`) are read from the highest
function qtreedecode!(r::BitReader, a::Vector{Int64}, first::Integer, n::Integer, nqx::Integer, nqy::Integer, nbitplanes::Integer, scratch::Vector{UInt8})
    nbitplanes == 0 && return nothing
    nqmax = max(nqx, nqy)
    log2n = hlog2(nqmax)
    nqx2, nqy2 = (nqx + 1) >> 1, (nqy + 1) >> 1
    #  (a quadrant that has no column has the bit planes of the other quadrant, which are expanded as if it had one)
    resize!(scratch, (nqx2 + 1) * (nqy2 + 1))
    for bit in nbitplanes - 1:-1:0
        #  the plane is the quadtree (0xF), or the 4-bit values of its blocks as they are (0)
        b = getbits!(r, 4)
        if b == 0
            for k in 1:nqx2 * nqy2
                scratch[k] = getbits!(r, 4)
            end
            qtreebitins!(a, first, n, scratch, nqx, nqy, bit)
        elseif b == 0xf
            scratch[1] = gethuffman!(r)
            nx, ny, nfx, nfy = 1, 1, nqx, nqy
            c = 1 << log2n
            for _ in 1:log2n - 1
                #  the sequence n[k - 1] = (n[k] + 1) ÷ 2 where n[log2n] is nqx or nqy
                c >>= 1
                nx <<= 1
                ny <<= 1
                if nfx <= c
                    nx -= 1
                else
                    nfx -= c
                end
                if nfy <= c
                    ny -= 1
                else
                    nfy -= c
                end
                qtreeexpand!(r, scratch, nx, ny)
            end
            qtreebitins!(a, first, n, scratch, nqx, nqy, bit)
        else
            throw(HCompressError("The H-compress bytes have the code $b of a bit plane, but it is 0 or 15."))
        end
    end
    nothing
end

#  The smoothing of the coefficients of the transform of the part of `nxtop` rows and `nytop` columns of a (the stride of a row is `ny`), which are changed towards the values that match the
#  neighbours, by at most half of the scale
function hsmooth!(a::Vector{Int64}, nxtop::Integer, nytop::Integer, ny::Integer, scale::Integer)
    smax = scale >> 1
    smax <= 0 && return a
    ny2 = ny << 1
    at(index) = Int(a[index + 1])
    #  the difference hx
    for i in 2:2:nxtop - 3
        s00 = ny * i
        s10 = s00 + ny
        for _ in 0:2:nytop - 1
            hm, h0, hp = at(s00 - ny2), at(s00), at(s00 + ny2)
            diff = hp - hm
            dmax = max(min(hp - h0, h0 - hm), 0) << 2
            dmin = min(max(hp - h0, h0 - hm), 0) << 2
            if dmin < dmax
                diff = max(min(diff, dmax), dmin)
                s = diff - (at(s10) << 3)
                s = s >= 0 ? s >> 3 : (s + 7) >> 3
                s = max(min(s, smax), -smax)
                a[s10 + 1] = (at(s10) + s) % Int64
            end
            s00 += 2
            s10 += 2
        end
    end
    #  the difference hy
    for i in 0:2:nxtop - 1
        s00 = ny * i + 2
        s10 = s00 + ny
        for _ in 2:2:nytop - 3
            hm, h0, hp = at(s00 - 2), at(s00), at(s00 + 2)
            diff = hp - hm
            dmax = max(min(hp - h0, h0 - hm), 0) << 2
            dmin = min(max(hp - h0, h0 - hm), 0) << 2
            if dmin < dmax
                diff = max(min(diff, dmax), dmin)
                s = diff - (at(s00 + 1) << 3)
                s = s >= 0 ? s >> 3 : (s + 7) >> 3
                s = max(min(s, smax), -smax)
                a[s00 + 2] = (at(s00 + 1) + s) % Int64
            end
            s00 += 2
            s10 += 2
        end
    end
    #  the curvature hc
    for i in 2:2:nxtop - 3
        s00 = ny * i + 2
        s10 = s00 + ny
        for _ in 2:2:nytop - 3
            hmm, hpm, hmp, hpp = at(s00 - ny2 - 2), at(s00 + ny2 - 2), at(s00 - ny2 + 2), at(s00 + ny2 + 2)
            h0 = at(s00)
            diff = hpp + hmm - hmp - hpm
            hx2 = at(s10) << 1
            hy2 = at(s00 + 1) << 1
            m1 = min(max(hpp - h0, 0) - hx2 - hy2, max(h0 - hpm, 0) + hx2 - hy2)
            m2 = min(max(h0 - hmp, 0) - hx2 + hy2, max(hmm - h0, 0) + hx2 + hy2)
            dmax = min(m1, m2) << 4
            m1 = max(min(hpp - h0, 0) - hx2 - hy2, min(h0 - hpm, 0) + hx2 - hy2)
            m2 = max(min(h0 - hmp, 0) - hx2 + hy2, min(hmm - h0, 0) + hx2 + hy2)
            dmin = max(m1, m2) << 4
            if dmin < dmax
                diff = max(min(diff, dmax), dmin)
                s = diff - (at(s10 + 1) << 6)
                s = s >= 0 ? s >> 6 : (s + 63) >> 6
                s = max(min(s, smax), -smax)
                a[s10 + 2] = (at(s10 + 1) + s) % Int64
            end
            s00 += 2
            s10 += 2
        end
    end
    a
end

#  The inverse of the H-transform of the image of `nx` rows of `ny` pixels, with the smoothing if `smooth` is true
function hinv!(a::Vector{Int64}, nx::Integer, ny::Integer, smooth::Bool, scale::Integer, tmp::Vector{Int64} = Int64[])
    nmax = max(nx, ny)
    log2n = hlog2(nmax)
    #  (the image of one pixel is the sum of the pixels, which has not been transformed)
    log2n == 0 && return a
    resize!(tmp, max((nmax + 1) ÷ 2, (nx ÷ 2) * ny))
    shift = 1
    bit0 = 1 << (log2n - 1)
    bit1 = bit0 << 1
    bit2 = bit0 << 2
    mask0 = -bit0
    mask1 = mask0 << 1
    mask2 = mask0 << 2
    prnd0 = bit0 >> 1
    prnd1 = bit1 >> 1
    prnd2 = bit2 >> 1
    nrnd0 = prnd0 - 1
    nrnd1 = prnd1 - 1
    nrnd2 = prnd2 - 1
    #  round h0 to a multiple of bit2
    a0 = Int(a[1])
    a[1] = ((a0 + ((a0 >= 0) ? prnd2 : nrnd2)) & mask2) % Int64
    nxtop, nytop, nxf, nyf = 1, 1, nx, ny
    c = 1 << log2n
    for k in log2n - 1:-1:0
        #  the sequence ntop[k - 1] = (ntop[k] + 1) ÷ 2 where ntop[log2n] is n
        c >>= 1
        nxtop <<= 1
        nytop <<= 1
        if nxf <= c
            nxtop -= 1
        else
            nxf -= c
        end
        if nyf <= c
            nytop -= 1
        else
            nyf -= c
        end
        #  double the shift, and fix nrnd0 (prnd0 is 0), on the last pass
        if k == 0
            nrnd0 = 0
            shift = 2
        end
        #  unshuffle in each dimension to interleave the coefficients
        for i in 0:nxtop - 1
            unshuffle!(a, ny * i, nytop, 1, tmp)
        end
        interleave!(a, nxtop, nytop, ny, tmp)
        smooth && hsmooth!(a, nxtop, nytop, ny, scale)
        oddx, oddy = nxtop % 2, nytop % 2
        i = 0
        while i < nxtop - oddx
            s00 = ny * i
            s10 = s00 + ny
            j = 0
            while j < nytop - oddy
                h0, hx, hy, hc = Int(a[s00 + 1]), Int(a[s10 + 1]), Int(a[s00 + 2]), Int(a[s10 + 2])
                #  round hx and hy to a multiple of bit1, and hc to a multiple of bit0 (h0 is a multiple of bit2)
                hx = (hx + ((hx >= 0) ? prnd1 : nrnd1)) & mask1
                hy = (hy + ((hy >= 0) ? prnd1 : nrnd1)) & mask1
                hc = (hc + ((hc >= 0) ? prnd0 : nrnd0)) & mask0
                #  propagate bit0 of hc to hx and hy
                lowbit0 = hc & bit0
                hx = (hx >= 0) ? (hx - lowbit0) : (hx + lowbit0)
                hy = (hy >= 0) ? (hy - lowbit0) : (hy + lowbit0)
                #  propagate bits 0 and 1 of hc, hx, and hy to h0
                lowbit1 = (hc ⊻ hx ⊻ hy) & bit1
                h0 = (h0 >= 0) ? (h0 + lowbit0 - lowbit1) : (h0 + ((lowbit0 == 0) ? lowbit1 : (lowbit0 - lowbit1)))
                #  divide the sums by 2 (4 the last time)
                a[s10 + 2] = ((h0 + hx + hy + hc) >> shift) % Int64
                a[s10 + 1] = ((h0 + hx - hy - hc) >> shift) % Int64
                a[s00 + 2] = ((h0 - hx + hy - hc) >> shift) % Int64
                a[s00 + 1] = ((h0 - hx - hy + hc) >> shift) % Int64
                s00 += 2
                s10 += 2
                j += 2
            end
            if oddy == 1
                #  the last element of a row of an odd length
                h0, hx = Int(a[s00 + 1]), Int(a[s10 + 1])
                hx = ((hx >= 0) ? (hx + prnd1) : (hx + nrnd1)) & mask1
                lowbit1 = hx & bit1
                h0 = (h0 >= 0) ? (h0 - lowbit1) : (h0 + lowbit1)
                a[s10 + 1] = ((h0 + hx) >> shift) % Int64
                a[s00 + 1] = ((h0 - hx) >> shift) % Int64
            end
            i += 2
        end
        if oddx == 1
            #  the last row of a column of an odd length
            s00 = ny * i
            j = 0
            while j < nytop - oddy
                h0, hy = Int(a[s00 + 1]), Int(a[s00 + 2])
                hy = ((hy >= 0) ? (hy + prnd1) : (hy + nrnd1)) & mask1
                lowbit1 = hy & bit1
                h0 = (h0 >= 0) ? (h0 - lowbit1) : (h0 + lowbit1)
                a[s00 + 2] = ((h0 + hy) >> shift) % Int64
                a[s00 + 1] = ((h0 - hy) >> shift) % Int64
                s00 += 2
                j += 2
            end
            if oddy == 1
                #  the corner element
                a[s00 + 1] = (Int(a[s00 + 1]) >> shift) % Int64
            end
        end
        #  divide all the masks and the rounding values by 2
        bit2 = bit1
        bit1 = bit0
        bit0 = bit0 >> 1
        mask1 = mask0
        mask0 = mask0 >> 1
        prnd1 = prnd0
        prnd0 = prnd0 >> 1
        nrnd1 = nrnd0
        nrnd0 = prnd0 - 1
    end
    a
end

#  The image of the bytes, in the coefficients of `space`, and its dimensions. The image has `npix` pixels, if that is a number
function invert!(space::HCompressSpace, hcompress::HCompress, bytes::AbstractVector{UInt8}, npix::Union{Integer, Nothing} = nothing)
    r = BitReader(bytes)
    takebytes!(r, 2) == HCOMPRESSMAGIC || throw(HCompressError("The bytes are not H-compress bytes: they do not begin with the magic bytes 0xDD99."))
    nx, ny, scale = getint!(r, 4), getint!(r, 4), getint!(r, 4)
    (nx >= 1 && ny >= 1 && nx * ny < 2^31) || throw(HCompressError("The H-compress bytes have an image of $ny rows and $nx columns, which is not an image of 1 to 2^31 pixels."))
    scale >= 0 || throw(HCompressError("The H-compress bytes have the scale $scale, but it is not negative."))
    nel = nx * ny
    isnothing(npix) || nel == npix || throw(ArgumentError("The H-compress bytes are those of $nel pixels, not of $npix."))
    sumall = getint!(r, 8)
    planes = takebytes!(r, 3)
    nbitplanes = (Int(planes[1]), Int(planes[2]), Int(planes[3]))
    a = fill!(resize!(space.coefficients, nel), 0)
    nx2, ny2 = (nx + 1) >> 1, (ny + 1) >> 1
    startbits!(r)
    qtreedecode!(r, a, 0, ny, nx2, ny2, nbitplanes[1], space.blocks)
    qtreedecode!(r, a, ny2, ny, nx2, ny ÷ 2, nbitplanes[2], space.blocks)
    qtreedecode!(r, a, ny * nx2, ny, nx ÷ 2, ny2, nbitplanes[2], space.blocks)
    qtreedecode!(r, a, ny * nx2 + ny2, ny, nx ÷ 2, ny ÷ 2, nbitplanes[3], space.blocks)
    #  zero is the symbol of the end of the bit planes
    getbits!(r, 4) == 0 || throw(HCompressError("The H-compress bytes have bit planes that do not end with the symbol 0."))
    #  the signs of the non-zero values, which are in the bytes after the bit planes
    startbits!(r)
    for k in 1:nel
        a[k] != 0 && getbits!(r, 1) != 0 && (a[k] = -a[k])
    end
    a[1] = sumall % Int64
    if scale > 1
        for k in 1:nel
            a[k] = (Int(a[k]) * scale) % Int64
        end
    end
    hinv!(a, nx, ny, hcompress.smooth, scale, space.shuffled)
    a, ny, nx
end

"""
    decode(hcompress::HCompress, bytes::AbstractVector{UInt8}) -> Matrix{Int32}

The image that the H-compress `bytes` are of, smoothed if `hcompress.smooth` is true (the scale of the decoding is in the bytes). The first axis of the matrix is the fast one. A failure is an `HCompressError`.
"""
function decode(hcompress::HCompress, bytes::AbstractVector{UInt8})
    a, ny, nx = invert!(HCompressSpace(), hcompress, bytes)
    reshape(a .% Int32, ny, nx)
end

Base.eltype(::Type{HCompress}) = Int32

#  The pixels of the image, in the order of the image, into `data`
function decode!(data::AbstractVector, hcompress::HCompress, bytes::AbstractVector{UInt8}; space = nothing)
    state = isnothing(space) ? HCompressSpace() : space.state
    a, = invert!(state, hcompress, bytes, length(data))
    map!(value -> pixelvalue(eltype(data), value), data, a)
end
#  (the values are the 32-bit integers of cfitsio, or the 64-bit ones of the transform, which a lossy compression may take beyond them)
pixelvalue(::Type, value::Int64) = value % Int32
pixelvalue(::Type{Int64}, value::Int64) = value
