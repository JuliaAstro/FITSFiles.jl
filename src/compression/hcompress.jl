####    H-compress compression of the 2-dimensional integer images of a tile (Sect. 10.4.4 of the standard)

#  The H-compress algorithm is that of R. White at the STScI (the C implementation), whose source files are those of the encoding, from the image to the bytes,
#      HCompress module
#
#  These routines apply the H-compress compression algorithm to a 2-D image.
#  Original C implementation by R. White at the STScI.
#
#  Original source files:
#   - htrans.c
#   - digitize.c
#   - encode.c
#   - qwrite.c
#   - doencode.c
#   - bit_output.c
#   - qtree_encode.c
#  and those of the decoding, from the bytes to the image,
#  HDecompress module (the decoding)
#
#  These routines apply the H-compress decompression algorithm to a 2-D image.
#  Original C implementation by R. White at the STScI.
#
#  Original source files:
#   - hinv.c
#   - hsmooth.c
#   - undigitize.c
#   - decode.c
#   - dodecode.c
#   - qtree_decode.c
#   - qread.c
#   - bit_input.c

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

# The two bytes that begin the H-compress bytes
const HCOMPRESSMAGIC = UInt8[0xDD, 0x99]


####    The encoding of an image to the bytes

# Huffman code values and number of bits in each code
const HUFFMANCODE = [
    0x3e, 0x00, 0x01, 0x08, 0x02, 0x09, 0x1a, 0x1b,
    0x03, 0x1c, 0x0a, 0x1d, 0x0b, 0x1e, 0x3f, 0x0c
]

const HUFFMANBITS = [
    6, 3, 3, 4, 3, 4, 5, 5,
    3, 5, 4, 5, 4, 5, 6, 4
]


"""
    encode(hcompress::HCompress, input::AbstractArray{<:Integer}) -> Vector{UInt8}

Encode an image using the H-compress algorithm with the scale of `hcompress` and return the encoded bytes. A failure is an `HCompressError`.
"""
function encode(hcompress::HCompress, input::AbstractArray{<:Integer})

    state = hcompress.state
    scale = hcompress.scale
    ndims(input) == 2 && all(>=(2), size(input)) || throw(HCompressError("The H-compress image has two dimensions of 2 pixels or more, but its size is $(size(input))."))

    output = Vector{UInt8}(undef, length(input) * 4 * 5)
    nbytes = Ref{Integer}(length(output))

    nrows, ncols = size(input)

    # Apply the H-transform before digitizing the coefficients.
    input_copy = copy(input)
    stat = htrans!(input_copy, nrows, ncols)
    stat == 0 || throw(HCompressError("The H-transform failed, status $stat."))

    # Quantize the transformed values using the requested scale.
    digitize!(input_copy, scale)

    # encode and write to output array
    state.nmax = nbytes[]
    state.nchar = 0
    nbytes[] = 0

    # Encode the transformed values into the output buffer.
    stat = encode_data!(state, output, nbytes, input_copy, nrows, ncols, scale)
    stat == 0 || throw(HCompressError("The image does not fit in the output buffer, status $stat."))

    return output[1:nbytes[]]
end

"""
    htrans!(shuffled::AbstractArray{<:Integer}, nrows::Integer, ncols::Integer;
                mask::Integer = Int(-2), mask2::Integer = mask << 1,
                prnd::Integer = Int(1), prnd2::Integer = prnd << 1, nrnd2::Integer = prnd2 - 1) -> int

Perform recursive H-transform on integer image with given size.
"""
function htrans!(shuffled::AbstractArray{<:Integer}, nrows::Integer, ncols::Integer;
                mask::Integer = Int(-2), mask2::Integer = mask << 1,
                prnd::Integer = Int(1), prnd2::Integer = prnd << 1, nrnd2::Integer = prnd2 - 1)
    halfrows = div(nrows, 2)
    halfcols = div(ncols, 2)
    roundrows = div(nrows, 2, RoundUp)
    roundcols = div(ncols, 2, RoundUp)

    #Create temp arrays with equal dimensions for easy manipulation
    tr, bl, br = zeros(Int, roundrows, roundcols), zeros(Int, roundrows, roundcols), zeros(Int, roundrows, roundcols)

    #Slice input array, saving the top left pixel of each 2x2 bin to a temp array
    #repeat for top right, bottom left, and bottom right
    tl = shuffled[1:2:nrows, 1:2:ncols]
    bl[1:halfrows, :] = shuffled[2:2:nrows, 1:2:ncols]
    tr[:, 1:halfcols] = shuffled[1:2:nrows, 2:2:ncols]
    br[1:halfrows, 1:halfcols] = shuffled[2:2:nrows, 2:2:ncols]

    h0 = tl + tr + bl + br
    hy = tr - tl + br - bl
    hx = bl + br - tl - tr
    hc = br - tr - bl + tl

    for i in eachindex(h0)
        h0[i] = ((h0[i] >= 0) ? (h0[i] + prnd2) : (h0[i] + nrnd2)) & mask2
        hy[i] = ((hy[i] >= 0) ? (hy[i] + prnd) : hy[i]) & mask
        hx[i] = ((hx[i] >= 0) ? (hx[i] + prnd) : hx[i]) & mask
    end
    shuffled[1:roundrows,1:roundcols] = h0
    shuffled[roundrows+1:nrows,1:roundcols] = hx[1:halfrows,1:roundcols]
    shuffled[1:roundrows,roundcols+1:ncols] = hy[1:roundrows,1:halfcols]
    shuffled[roundrows+1:nrows,roundcols+1:ncols] = hc[1:halfrows,1:halfcols]
    if max(roundrows, roundcols) > 1
        # Recursive call on the top-left quadrant
        htrans!(view(shuffled, 1:roundrows, 1:roundcols), roundrows, roundcols, mask = mask2, prnd = prnd2, mask2 = mask2 << 1, nrnd2 = (prnd2 << 1) - 1, prnd2 = prnd2 << 1)
    end

    return 0
end

"""
    digitize!(shuffled::AbstractArray{<:Integer}, scale::Integer)

Digitize H-transform by rounding to multiple of scale.
"""
function digitize!(shuffled::AbstractArray{<:Integer}, scale::Integer)
    if scale <= 1
        return
    end
    for i in eachindex(shuffled)
        if shuffled[i] > 0
            shuffled[i] = div(shuffled[i], scale, RoundNearest)
        else
            shuffled[i] = div(shuffled[i], scale, RoundNearest)
        end
    end
end

"""
    encode_data!(state::BitState, outfile::AbstractVector{<:UInt8}, nlength::Ref{Integer}, shuffled::AbstractArray{<:Integer},
                 nrows::Integer, ncols::Integer, scale::Integer) -> int

Encode H-transform and write to output array.
"""
function encode_data!(state::BitState, outfile::AbstractVector{<:UInt8}, nlength::Ref{Integer}, shuffled::AbstractArray{<:Integer},
                 nrows::Integer, ncols::Integer, scale::Integer)
    state.nchar = 0
    nel = nrows * ncols

    # Write the file header and metadata.
    qwrite!(state, outfile, HCOMPRESSMAGIC)
    writeint!(state, outfile, nrows)
    writeint!(state, outfile, ncols)
    writeint!(state, outfile, scale)
    writeint!(state, outfile, Int(shuffled[1,1]), nbytes = 8)

    shuffled[1,1] = 0

    # Allocate storage for the sign-bit stream.
    signbits = zeros(UInt8, div(nel, 8, RoundUp))
    nsign = 1
    bits_to_go = 8

    for i in 1:nrows
        for j in 1:ncols
            if shuffled[i,j] > 0
                signbits[nsign] = signbits[nsign] << 1
                bits_to_go -= 1
            elseif shuffled[i,j] < 0
                signbits[nsign] = (signbits[nsign] << 1) | 1
                bits_to_go -= 1
                shuffled[i,j] = -shuffled[i,j]
            end

            if bits_to_go == 0
                bits_to_go = 8
                nsign += 1
            end
        end
    end

    if bits_to_go != 8
        signbits[nsign] = signbits[nsign] << bits_to_go
        nsign += 1
    end
    # Determine how many bit planes are needed for the quadrants.
    roundrows = div(nrows, 2, RoundUp)
    roundcols = div(ncols, 2, RoundUp)
    quadrantmax = [maximum(shuffled[1:roundrows, 1:roundcols]),
            max(maximum(shuffled[1:roundrows, roundcols+1:ncols]),maximum(shuffled[roundrows+1:nrows, 1:roundcols])),
            maximum(shuffled[roundrows+1:nrows, roundcols+1:ncols])]
    # Record the bit-plane count for each quadrant.
    nbitplanes = zeros(UInt8, 3)
    for q = 1:3
        while quadrantmax[q] > 0
            quadrantmax[q] = quadrantmax[q] >> 1
            nbitplanes[q] += 1
        end
    end

    # Write nbitplanes
    if qwrite!(state, outfile, nbitplanes) == 0
        nlength[] = state.nchar
        return 1
    end

    # Encode the bit planes into the output stream.
    stat = doencode!(state, outfile, shuffled, nrows, ncols, nbitplanes)

    # Append the sign-bit stream after the encoded values.
    if nsign > 1
        if qwrite!(state, outfile, view(signbits, 1:nsign-1)) == 0
            @debug "Ran out of space in output"
            nlength[] = state.nchar
            return 1
        end
    end

    nlength[] = state.nchar

    if state.nchar >= state.nmax
        return 1
    end

    return stat
end

"""
    writeint!(state::BitState, outfile::AbstractVector{<:UInt8}, int::Integer; nbytes::Integer = 4)

Write integer to outfile one byte at a time.
"""
function writeint!(state::BitState, outfile::AbstractVector{<:UInt8}, int::Integer; nbytes::Integer = 4)
    b = zeros(UInt8, nbytes)
    val = int
    for i = nbytes:-1:1
        b[i] = val & 0xff
        val = val >> 8
    end
    for i = 1:nbytes
        qwrite!(state, outfile, [b[i]])
    end
end

"""
    qwrite!(state::BitState, file::AbstractVector{UInt8}, buffer::AbstractVector{UInt8}) -> int

Write bytes to output array. Returns number of bytes written or 0 on failure.
"""
function qwrite!(state::BitState, file::AbstractVector{UInt8}, buffer::AbstractVector{UInt8})

    n = length(buffer)
    if state.nchar + n > state.nmax
        @debug "qwrite! failed: nchar=$(state.nchar), n=$n, nmax=$(state.nmax)"
        return 0
    end

    file[state.nchar+1:state.nchar+n] .= buffer
    state.nchar += n

    return n
end

"""
    doencode!(state::BitState, outfile::AbstractVector{<:UInt8}, shuffled::AbstractArray{<:Integer}, nrows::Integer, ncols::Integer,
              nbitplanes::AbstractVector{<:UInt8}) -> Int

Encode a 2-D array and write the packed bit-plane data to outfile.
"""
function doencode!(state::BitState, outfile::AbstractVector{<:UInt8}, shuffled::AbstractArray{<:Integer}, nrows::Integer, ncols::Integer,
                   nbitplanes::AbstractVector{<:UInt8})
    halfrows = div(nrows, 2)
    halfcols = div(ncols, 2)
    roundrows = div(nrows, 2, RoundUp)
    roundcols = div(ncols, 2, RoundUp)

    tl = shuffled[1:roundrows, 1:roundcols]
    bl = shuffled[roundrows+1:nrows, 1:roundcols]
    tr = shuffled[1:roundrows, roundcols+1:ncols]
    br = shuffled[roundrows+1:nrows, roundcols+1:ncols]

    start_outputting_bits(state)

    # Encode the four quadrants in order.
    # Quadrant 1
    stat = qtree_encode!(state, outfile, tl, roundrows, roundcols, nbitplanes[1])

    if stat == 0
        # Quadrant 2
        stat = qtree_encode!(state, outfile, bl, halfrows, roundcols, nbitplanes[2])
    end

    if stat == 0
        # Quadrant 3
        stat = qtree_encode!(state, outfile, tr, roundrows, halfcols, nbitplanes[2])
    end

    if stat == 0
        # Quadrant 4
        stat = qtree_encode!(state, outfile, br, halfrows, halfcols, nbitplanes[3])
    end

    # Add EOF symbol (4-bit nybble)
    output_nbits!(state, outfile, 0, 4)
    done_outputting_bits!(state, outfile)

    return stat
end

"""
    start_outputting_bits(state::BitState)

Initialize the bit-output buffer before writing encoded data.
"""
function start_outputting_bits(state::BitState)
    state.buffer = UInt64(0)
    state.togo = 8
    state.count = 0
end

"""
    output_nbits!(state::BitState, outfile::AbstractVector{<:UInt8}, bits::Integer, n::Integer)

Output n bits to buffer.
"""
function output_nbits!(state::BitState, outfile::AbstractVector{<:UInt8}, bits::Integer, n::Integer)

    mask = [0, 1, 3, 7, 15, 31, 63, 127, 255]
    state.buffer = state.buffer << n
    state.buffer |= (bits & mask[n+1])
    state.togo -= n

    if state.togo <= 0
        outfile[state.nchar+1] = ((state.buffer >> (-state.togo)) & 0xff) % UInt8
        if state.nchar < state.nmax
            state.nchar += 1
        end
        # Keep only the bits that haven't been written yet (the low bits)
        state.buffer = state.buffer & ((UInt64(1) << (-state.togo)) - 1)
        state.togo += 8
    end

    state.count += n
end

"""
    output_nybble!(state::BitState, outfile::AbstractVector{<:UInt8}, bits::Integer)

Output 4-bit nybble.
"""
function output_nybble!(state::BitState, outfile::AbstractVector{<:UInt8}, bits::Integer)

    state.buffer = (state.buffer << 4) | (bits & 15)
    state.togo -= 4

    if state.togo <= 0
        outfile[state.nchar+1] = ((state.buffer >> (-state.togo)) & 0xff) % UInt8
        if state.nchar < state.nmax
            state.nchar += 1
        end
        state.togo += 8
    end

    state.count += 4
end

"""
    done_outputting_bits!(state::BitState, outfile::AbstractVector{<:UInt8})

Flush any remaining bits to the output buffer.
"""
function done_outputting_bits!(state::BitState, outfile::AbstractVector{<:UInt8})

    if state.togo < 8
        outfile[state.nchar+1] = ((state.buffer << state.togo) & 0xff) % UInt8
        if state.nchar < state.nmax
            state.nchar += 1
        end
        state.count += state.togo
        state.buffer = 0
        state.togo = 8
    end
end

"""
    qtree_encode!(state::BitState, outfile::AbstractVector{<:UInt8}, quadrant::AbstractArray{<:Integer},
                       nrows::Integer, ncols::Integer, nbitplanes::Integer) -> Int

Encode values in quadrant using binary quadtree coding.
"""
function qtree_encode!(state::BitState, outfile::AbstractVector{<:UInt8}, quadrant::AbstractArray{<:Integer},
                       nrows::Integer, ncols::Integer, nbitplanes::Integer)
    nmax = max(nrows, ncols)
    log2n = Int(floor(log2(nmax)))
    if nmax > (1 << log2n)
        log2n += 1
    end

    roundrows = div(nrows, 2, RoundUp)
    roundcols = div(ncols, 2, RoundUp)

    bmax = div(roundrows * roundcols + 1, 2)

    buffer = zeros(UInt8, bmax)

    for bit = Int(nbitplanes)-1:-1:0
        # Align to the next byte boundary before writing the next bit plane.
        if state.togo < 8
            outfile[state.nchar+1] = ((state.buffer << state.togo) & 0xff) % UInt8
            if state.nchar < state.nmax
                state.nchar += 1
            end
            state.togo = 8
            state.buffer = 0
        end

        b = 0
        state.hbuffer = 0
        state.hbits = 0

        # Extract the current bit plane from the quadrant values.
        bitmask = qtree_onebit!(quadrant, nrows, ncols, bit)
        og_bitmask = copy(bitmask)
        roundrows = div(nrows, 2, RoundUp)
        roundcols = div(ncols, 2, RoundUp)

        # Copy non-zero values to buffer
        b_ret = bufcopy!(state, bitmask, buffer, b, bmax)
        if b_ret < 0
            # buffer overflow -> write direct bitmap
            write_bdirect!(state, bitmask, outfile, nrows, ncols, bit)
        else
            # Do reductions
            done = false
            for k = 1:log2n-1
                bitmask = qtree_reduce!(bitmask, roundrows, roundcols)
                roundrows = div(roundrows + 1, 2)
                roundcols = div(roundcols + 1, 2)

                b_ret2 = bufcopy!(state, bitmask, buffer, b_ret, bmax)
                if b_ret2 < 0
                    write_bdirect!(state, og_bitmask, outfile, nrows, ncols, bit)
                    done = true
                    break
                else
                    b_ret = b_ret2
                end
            end

            if !done
                # Write the quadtree-coded bit-plane payload.
                output_nbits!(state, outfile, 0xF, 4)

                if b_ret == 0
                    if state.hbits > 0
                        output_nbits!(state, outfile, state.hbuffer & ((1 << state.hbits) - 1), state.hbits)
                    else
                        output_nbits!(state, outfile, HUFFMANCODE[1], HUFFMANBITS[1])
                    end
                else
                    if state.hbits > 0
                        output_nbits!(state, outfile, state.hbuffer & ((1 << state.hbits) - 1), state.hbits)
                    end

                    # Write packed Huffman bytes into the bit stream in reverse
                    # order to match the bit-packing used when they were produced.
                    for i = b_ret:-1:1
                        output_nbits!(state, outfile, buffer[i], 8)
                    end
                end
            end
        end
        done_outputting_bits!(state, outfile)
    end

    return 0
end

"""
    qtree_onebit!(input::AbstractArray{<:Integer}, nrows::Integer, ncols::Integer, bit::Integer)

Extract single bit plane from array.
"""
function qtree_onebit!(input::AbstractArray{<:Integer}, nrows::Integer, ncols::Integer, bit::Integer)

    output = zeros(UInt8, nrows, ncols)
    b0 = 1 << bit
    b1 = b0 << 1
    b2 = b0 << 2
    b3 = b0 << 3

    halfrows = div(nrows, 2)
    halfcols = div(ncols, 2)
    roundrows = div(nrows, 2, RoundUp)
    roundcols = div(ncols, 2, RoundUp)

    #Create temp arrays with equal dimensions for easy manipulation
    tl, bl, tr, br = zeros(Int, roundrows, roundcols), zeros(Int, roundrows, roundcols), zeros(Int, roundrows, roundcols), zeros(Int, roundrows, roundcols)

    #Slice input array, saving the top left pixel of each 2x2 bin to a temp array
    #repeat for top right, bottom left, and bottom right
    tl = input[1:2:nrows, 1:2:ncols]
    if nrows >= 2
        bl[1:halfrows, :] = input[2:2:nrows, 1:2:ncols]
    end
    if ncols >= 2
        tr[:, 1:halfcols] = input[1:2:nrows, 2:2:ncols]
        if nrows >= 2
            br[1:halfrows, 1:halfcols] = input[2:2:nrows, 2:2:ncols]
        end
    end

    output = UInt8.(
        ((br .& b0) .| ((tr .<< 1) .& b1) .| ((bl .<< 2) .& b2) .| ((tl .<< 3) .& b3)) .>> bit
    )
    return output
end

"""
    qtree_reduce!(input::AbstractArray, nrows::Integer, ncols::Integer)

Perform one quadtree reduction step on a nrows×ncols plane.
"""
function qtree_reduce!(input::AbstractArray, nrows::Integer, ncols::Integer)

    roundrows = div(nrows, 2, RoundUp)
    roundcols = div(ncols, 2, RoundUp)
    halfrows = div(nrows, 2)
    halfcols = div(ncols, 2)
    tl, bl, tr, br = zeros(Int, roundrows, roundcols), zeros(Int, roundrows, roundcols), zeros(Int, roundrows, roundcols), zeros(Int, roundrows, roundcols)

    tl = input[1:2:nrows, 1:2:ncols]
    if nrows >= 2
        bl[1:halfrows, :] = input[2:2:nrows, 1:2:ncols]
    end
    if ncols >= 2
        tr[:, 1:halfcols] = input[1:2:nrows, 2:2:ncols]
        if nrows >= 2
            br[1:halfrows, 1:halfcols] = input[2:2:nrows, 2:2:ncols]
        end
    end

    output = (
        (UInt8.(br .!= 0) .| (UInt8.(tr .!= 0) .<< 1) .| (UInt8.(bl .!= 0) .<< 2) .| (UInt8.(tl .!= 0) .<< 3))
    )

    return output
end

"""
    bufcopy!(state::BitState, input::AbstractArray, buffer::AbstractVector{<:UInt8},
             b::Integer, bmax::Integer) -> Int

Copy non-zero codes from array to buffer. Returns 1 if buffer overflows.
"""
function bufcopy!(state::BitState, input::AbstractArray, buffer::AbstractVector{<:UInt8},
                  b::Integer, bmax::Integer)

    b_local = b

    for i in eachindex(input)
        if input[i] != 0
            state.hbuffer |= (UInt64(HUFFMANCODE[input[i]+1]) << state.hbits)
            state.hbits += HUFFMANBITS[input[i]+1]

            if state.hbits >= 8
                buffer[b_local+1] = state.hbuffer & 0xFF
                b_local += 1

                if b_local >= bmax
                    return -1
                end

                state.hbuffer = state.hbuffer >> 8
                state.hbits -= 8
            end
        end
    end
    return b_local
end

"""
    write_bdirect!(state::BitState, input::AbstractArray, outfile::AbstractVector{<:UInt8},
                        nqx::Integer, nqy::Integer, bit::Integer)

Write direct bitmap of bit plane.
"""
function write_bdirect!(state::BitState, input::AbstractArray, outfile::AbstractVector{<:UInt8},
                        nqx::Integer, nqy::Integer, bit::Integer)
    # Write the direct-bitmap format marker and the pixel values.
    output_nbits!(state, outfile, 0x0, 4)
    output_nnybble!(state, outfile, div(nqx + 1, 2) * div(nqy + 1, 2), reshape(input, :))
end

"""
    output_nnybble!(state::BitState, outfile::AbstractVector{<:UInt8}, n::Integer, array::AbstractVector{<:UInt8})

Output array of 4-bit nybbles.
"""
function output_nnybble!(state::BitState, outfile::AbstractVector{<:UInt8}, n::Integer, array::AbstractVector{<:UInt8})
    # Emit each nybble through the single-nybble path for consistent packing.
    for i = 1:n
        output_nybble!(state, outfile, array[i])
    end
end


####    The decoding of the bytes to an image

"""
    decode(hcompress::HCompress, input::AbstractVector{<:UInt8}) -> Matrix

Decompress data using the H-compress algorithm, smoothed if `hcompress.smooth` is true, and return the decoded image. A failure is an `HCompressError`.
"""
function decode(hcompress::HCompress, input::AbstractVector{<:UInt8})

    state = hcompress.state
    smooth = Int(hcompress.smooth)

    try
        # Decode the input array and initialize the bitstream state.
        state.nchar = 0
        stat, decoded, nrows, ncols, scale = initial_decode(state, input)
        stat == 0 || throw(HCompressError("The H-compress bytes cannot be decoded, status $stat."))

        # Undo the digitization and apply the inverse H-transform.
        undigitize!(decoded, scale[])

        # Inverse H-transform
        stat = hinv!(decoded, nrows[], ncols[], smooth, scale[])
        stat == 0 || throw(HCompressError("The inverse H-transform failed, status $stat."))

        return decoded
    catch e
        #  (the bytes end before the image does)
        e isa BoundsError && throw(HCompressError("The H-compress bytes end before the image is complete."))
        rethrow()
    end
end

"""
    initial_decode(state::BitState, infile::AbstractVector{<:UInt8}) -> Int, AbstractArray, Ref{Int}, Ref{Int}, Ref{Int}

Decode the H-compress header and bit-plane metadata, then initialize the decoded
array and return its status, contents, dimensions, and scale.
"""
function initial_decode(state::BitState, infile::AbstractVector{<:UInt8})

    state.nchar = 0

    # Read and validate the H-compress header.
    tmagic = qread!(state, infile, 2)
    if tmagic != HCOMPRESSMAGIC
        throw(HCompressError("Bad file format — magic bytes do not match H-compress signature"))
    end

    nrows = Ref{Int}(readint!(state, infile))
    ncols = Ref{Int}(readint!(state, infile))
    scale = Ref{Int}(readint!(state, infile))
    decoded = zeros(Int32, nrows[], ncols[])

    sumall = readint!(state, infile, nbytes = 8)

    nbitplanes = qread!(state, infile, 3)

    stat = dodecode!(state, infile, decoded, nrows[], ncols[], nbitplanes)

    # Restore the original sum into the first pixel.
    decoded[1] = Int(sumall)

    return stat, decoded, nrows, ncols, scale
end

"""
    hinv!(a::AbstractArray{<:Integer}, nrows::Integer, ncols::Integer, smooth::Integer, scale::Integer;
          log2n = Int(floor(log2(max(nrows, ncols)))), shift = 1,
          bit0 = 1 << (log2n - 1), bit1 = bit0 << 1, bit2 = bit0 << 2,
          mask0 = -bit0, mask1 = mask0 << 1, mask2 = mask0 << 2,
          prnd0 = bit0 >> 1, prnd1 = bit1 >> 1, prnd2 = bit2 >> 1,
          nrnd0 = prnd0 - 1, nrnd1 = prnd1 - 1, nrnd2 = prnd2 - 1) -> Int

Perform inverse H-transform.
"""
function hinv!(a::AbstractArray{<:Integer}, nrows::Integer, ncols::Integer, smooth::Integer, scale::Integer;
               log2n = Int(floor(log2(max(nrows, ncols)))), shift = 1,
               bit0 = 1 << (log2n - 1), bit1 = bit0 << 1, bit2 = bit0 << 2,
               mask0 = -bit0, mask1 = mask0 << 1, mask2 = mask0 << 2,
               prnd0 = bit0 >> 1, prnd1 = bit1 >> 1, prnd2 = bit2 >> 1,
               nrnd0 = prnd0 - 1, nrnd1 = prnd1 - 1, nrnd2 = prnd2 - 1)

    roundrows = div(nrows + 1, 2)
    roundcols = div(ncols + 1, 2)
    halfrows = div(nrows, 2)
    halfcols = div(ncols, 2)
    h0 = a[1:roundrows,1:roundcols]

    if max(roundrows, roundcols) > 1
        hinv!(h0, roundrows, roundcols, smooth, scale,
        bit2 = bit1, bit1 = bit0, bit0 = bit0 >> 1, mask1 = mask0, mask0 = mask0 >> 1,
        prnd1 = prnd0, prnd0 = prnd0 >> 1, nrnd1 = nrnd0, nrnd0 = prnd0 - 1)
    end
    hy, hx, hc = zeros(Int, roundrows, roundcols), zeros(Int, roundrows, roundcols), zeros(Int, roundrows, roundcols)

    hx[1:halfrows,:] = a[roundrows+1:nrows,1:roundcols]
    hy[:,1:halfcols] = a[1:roundrows,roundcols+1:ncols]
    hc[1:halfrows,1:halfcols] = a[roundrows+1:nrows,roundcols+1:ncols]

    for i in eachindex(h0)
        hx[i] = (hx[i] + (hx[i] >= 0 ? prnd1 : nrnd1)) & mask1
        hy[i] = (hy[i] + (hy[i] >= 0 ? prnd1 : nrnd1)) & mask1
        hc[i] = (hc[i] + (hc[i] >= 0 ? prnd0 : nrnd0)) & mask0

        lowbit0 = hc[i] & bit0
        hx[i] = hx[i] >= 0 ? (hx[i] - lowbit0) : (hx[i] + lowbit0)
        hy[i] = hy[i] >= 0 ? (hy[i] - lowbit0) : (hy[i] + lowbit0)

        lowbit1 = (hc[i] ⊻ hx[i] ⊻ hy[i]) & bit1
        h0[i] = h0[i] >= 0 ? (h0[i] + lowbit0 - lowbit1) : (h0[i] + (lowbit0 == 0 ? lowbit1 : (lowbit0 - lowbit1)))
    end

    # Reconstruct the four quadrants and combine them into the full image.
    tl = (h0 - hx - hy + hc)
    bl = (h0 + hx - hy - hc)
    tr = (h0 - hx + hy - hc)
    br = (h0 + hx + hy + hc)

    # 1) “interior” cells – both horizontal and vertical neighbours exist
    if halfrows ≥ 1 && halfcols ≥ 1
        for arr in (tl,bl,tr,br)
            arr[1:halfrows, 1:halfcols] .>>= 2        # divide by 4
        end
    end

    # 2) edge strips where only one neighbour exists
    if roundrows > halfrows
        # right‑hand column of each quadrant
        for arr in (tl,bl,tr,br)
            arr[roundrows, 1:halfcols] .>>= 1        # divide by 2
        end
    end
    if roundcols > halfcols
        # bottom row of each quadrant
        for arr in (tl,bl,tr,br)
            arr[1:halfrows, roundcols] .>>= 1        # divide by 2
        end
    end

    a[1:2:nrows,1:2:ncols] = tl
    a[2:2:nrows,1:2:ncols] = bl[1:halfrows,:]
    a[1:2:nrows,2:2:ncols] = tr[:,1:halfcols]
    a[2:2:nrows,2:2:ncols] = br[1:halfrows,1:halfcols]

    if smooth > 0
        hsmooth!(a, scale)
    end

    return 0
end

"""
    hsmooth!(input::AbstractArray{<:Integer}, scale::Integer)

Smooth H-transform image by adjusting coefficients.
"""
function hsmooth!(input::AbstractArray{<:Integer}, scale::Integer)
    smax = scale >> 1
    if smax <= 0
        return
    end

    nrows, ncols = size(input)

    # Adjust x-direction differences (vertical neighbors affecting hx coefficients).
    if nrows >= 5
        oddcols = 1:2:ncols
        hm = input[1:2:nrows-3, oddcols]
        h0 = input[3:2:nrows-1, oddcols]
        hp = input[5:2:nrows, oddcols]
        candidate = view(input, 4:2:nrows, oddcols)

        diff = hp .- hm
        dmax = max.(min.(hp .- h0, h0 .- hm), zero(hm)) .<< 2
        dmin = min.(max.(hp .- h0, h0 .- hm), zero(hm)) .<< 2
        mask = dmin .< dmax

        if any(mask)
            s = diff .- (candidate .<< 3)
            s = ifelse.(s .>= 0, s .>> 3, (s .+ 7) .>> 3)
            s = clamp.(s, -smax, smax)
            candidate[mask] .+= s[mask]
        end
    end

    # Adjust y-direction differences (horizontal neighbors affecting hy coefficients).
    if ncols >= 5
        oddrows = 1:2:nrows
        hm = input[oddrows, 1:2:ncols-3]
        h0 = input[oddrows, 3:2:ncols-1]
        hp = input[oddrows, 5:2:ncols]
        candidate = view(input, oddrows, 4:2:ncols)

        diff = hp .- hm
        dmax = max.(min.(hp .- h0, h0 .- hm), zero(hm)) .<< 2
        dmin = min.(max.(hp .- h0, h0 .- hm), zero(hm)) .<< 2
        mask = dmin .< dmax

        if any(mask)
            s = diff .- (candidate .<< 3)
            s = ifelse.(s .>= 0, s .>> 3, (s .+ 7) .>> 3)
            s = clamp.(s, -smax, smax)
            candidate[mask] .+= s[mask]
        end
    end
end


"""
    undigitize!(a::AbstractArray{<:Integer}, scale::Integer)

Multiply by scale factor.
"""
function undigitize!(a::AbstractArray{<:Integer}, scale::Integer)
    if scale <= 1
        return
    end
    a .= a .* scale
end

"""
    dodecode!(state::BitState, infile::AbstractVector{UInt8}, decoded::AbstractArray{<:Integer},
              nrows::Integer, ncols::Integer, nbitplanes::AbstractVector{UInt8})

Decode packed bit-plane data into the output array and restore the sign bits.
"""
function dodecode!(state::BitState, infile::AbstractVector{UInt8}, decoded::AbstractArray{<:Integer},
                   nrows::Integer, ncols::Integer, nbitplanes::AbstractVector{UInt8})

    nel = nrows * ncols
    roundrows = div(nrows, 2, RoundUp)
    roundcols = div(ncols, 2, RoundUp)
    halfrows = div(nrows, 2)
    halfcols = div(ncols, 2)

    # Initialize array to zero
    decoded .= 0

    tl = decoded[1:roundrows,1:roundcols]
    bl = decoded[roundrows+1:nrows,1:roundcols]
    tr = decoded[1:roundrows,roundcols+1:ncols]
    br = decoded[roundrows+1:nrows,roundcols+1:ncols]

    # Initialize the bit input state and decode each quadrant.
    start_inputing_bits(state)

    # Quadrant 1: rows 1:ny2, cols 1:nx2
    stat = qtree_decode!(state, infile, tl, roundrows, roundcols, nbitplanes[1])
    if stat != 0
        throw(HCompressError("qtree_decode! failed in quadrant 1 (top-left), status=$stat"))
    end

    # Quadrant 2: rows ny2+1:ny, cols 1:nx2
    stat = qtree_decode!(state, infile, bl, halfrows, roundcols, nbitplanes[2])
    if stat != 0
        throw(HCompressError("qtree_decode! failed in quadrant 2 (bottom-left), status=$stat"))
    end

    # Quadrant 3: rows 1:ny2, cols nx2+1:nx
    stat = qtree_decode!(state, infile, tr, roundrows, halfcols, nbitplanes[2])
    if stat != 0
        throw(HCompressError("qtree_decode! failed in quadrant 3 (top-right), status=$stat"))
    end

    # Quadrant 4: rows ny2+1:ny, cols nx2+1:nx
    stat = qtree_decode!(state, infile, br, halfrows, halfcols, nbitplanes[3])
    if stat != 0
        throw(HCompressError("qtree_decode! failed in quadrant 4 (bottom-right), status=$stat"))
    end

    skip_to_byte_boundary(state)

    decoded[1:roundrows,1:roundcols] = tl
    decoded[roundrows+1:nrows,1:roundcols] = bl
    decoded[1:roundrows,roundcols+1:ncols] = tr
    decoded[roundrows+1:nrows,roundcols+1:ncols] = br

    # Check for the EOF marker after the bit-plane payload.
    if input_nybble!(state, infile) != 0
        throw(HCompressError("Bad bit plane values or unexpected EOF in bitplane data"))
    end

    # Get sign bits
    start_inputing_bits(state)
    for i = 1:nrows
        for j = 1:ncols
            if decoded[i, j] != 0
                if input_bit!(state, infile) != 0
                    decoded[i, j] = -decoded[i, j]
                end
            end
        end
    end
    return 0
end

"""
    qtree_decode!(state::BitState, infile::AbstractVector{UInt8}, outfile::AbstractArray{<:Integer},
                       nrows::Integer, ncols::Integer, nbitplanes::UInt8) -> Int
Decode bit planes using quadtree coding.
"""
function qtree_decode!(state::BitState, infile::AbstractVector{UInt8}, outfile::AbstractArray{<:Integer},
                       nrows::Integer, ncols::Integer, nbitplanes::UInt8)

    nqmax = max(ncols, nrows)
    log2n = Int(floor(log2(nqmax)))
    if nqmax > (1 << log2n)
        log2n += 1
    end

    roundrows = div(nrows, 2, RoundUp)
    roundcols = div(ncols, 2, RoundUp)
    encoded_bitmap = zeros(UInt8, roundrows, roundcols)
    decoded_bitmap = zeros(UInt8, nrows, ncols)

    for bit = Int(nbitplanes)-1:-1:0
        # Align to the next byte boundary before reading the next bit plane.
        skip_to_byte_boundary(state)

        b = input_nybble!(state, infile)

        if b == 0
            # Bitmap written directly
            read_bdirect!(state, infile, outfile, nrows, ncols, encoded_bitmap, bit)
        elseif b == 0xf
            # Bitmap was quadtree-coded
            encoded_bitmap[1, 1] = input_huffman!(state, infile)

            nx = 1
            ny = 1
            nfx = nrows
            nfy = ncols
            c = 1 << log2n

            for k = 1:log2n-1
                c = c >> 1
                nx = nx << 1
                ny = ny << 1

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

                decoded_bitmap = qtree_expand!(state, infile, encoded_bitmap, nx, ny)
                encoded_bitmap = decoded_bitmap
            end

            qtree_bitins!(decoded_bitmap, nrows, ncols, outfile, bit)
        else
            throw(HCompressError("Bad quadtree format code while decoding bitplane (nibble=$b)"))
        end
    end
    return 0
end

"""
    qtree_expand!(state::BitState, infile::AbstractVector{UInt8}, encoded_bitmap::AbstractArray{UInt8}, nrows::Integer, ncols::Integer)

Do one quadtree expansion step.
"""
function qtree_expand!(state::BitState, infile::AbstractVector{UInt8}, encoded_bitmap::AbstractArray{UInt8}, nrows::Integer, ncols::Integer)

    decoded_bitmap = qtree_copy!(encoded_bitmap, nrows, ncols)

    for i = nrows*ncols:-1:1
        if decoded_bitmap[i] != 0
            decoded_bitmap[i] = input_huffman!(state, infile)
        end
    end
    return decoded_bitmap
end

"""
    qtree_copy!(encoded_bitmap::AbstractArray{UInt8}, nrows::Integer, ncols::Integer)

Expand a quadtree-coded bitmap into a full-size bitmap by mapping each 4-bit value
from `encoded_bitmap` into its corresponding 2×2 block in the output plane.
Unused pixels and edge pixels that fall outside the logical grid remain zero.
"""
function qtree_copy!(encoded_bitmap::AbstractArray{UInt8}, nrows::Integer, ncols::Integer)

    halfrows = div(nrows, 2)
    halfcols = div(ncols, 2)
    roundrows = div(nrows + 1, 2)
    roundcols = div(ncols + 1, 2)
    decoded_bitmap = zeros(UInt8, nrows, ncols)

    decoded_bitmap[1:2:nrows, 1:2:ncols] = encoded_bitmap[1:roundrows, 1:roundcols] .>> 3 .& 1
    decoded_bitmap[2:2:nrows, 1:2:ncols] = encoded_bitmap[1:halfrows, 1:roundcols] .>> 2 .& 1
    decoded_bitmap[1:2:nrows, 2:2:ncols] = encoded_bitmap[1:roundrows, 1:halfcols] .>> 1 .& 1
    decoded_bitmap[2:2:nrows, 2:2:ncols] = encoded_bitmap[1:halfrows, 1:halfcols] .& 1

    return decoded_bitmap
end

"""
    qtree_bitins!(bitmap::AbstractArray{UInt8}, nrows::Integer, ncols::Integer,
        a::AbstractArray{<:Integer}, bit::Integer)

Copy 4-bit values and insert into bitplane.
"""
function qtree_bitins!(bitmap::AbstractArray{UInt8}, nrows::Integer, ncols::Integer,
        a::AbstractArray{<:Integer}, bit::Integer)

    # plane_val = 1 << bit
    roundrows = div(nrows, 2, RoundUp)
    roundcols = div(ncols, 2, RoundUp)
    halfrows = div(nrows, 2)
    halfcols = div(ncols, 2)

    # treat `a` as nrows×ncols matrix (column‑major)
    Amat = reshape(a, nrows, ncols)

    Amat[1:2:nrows, 1:2:ncols] .|= ((bitmap[1:roundrows, 1:roundcols] .>> 3) .& 1) .<< bit
    Amat[2:2:nrows, 1:2:ncols] .|= ((bitmap[1:halfrows, 1:roundcols] .>> 2) .& 1) .<< bit
    Amat[1:2:nrows, 2:2:ncols] .|= ((bitmap[1:roundrows, 1:halfcols] .>> 1) .& 1) .<< bit
    Amat[2:2:nrows, 2:2:ncols] .|= (bitmap[1:halfrows, 1:halfcols] .& 1) .<< bit
end

"""
    read_bdirect!(state::BitState, infile::AbstractVector{UInt8}, outfile::AbstractArray{<:Integer},
                       nrows::Integer, ncols::Integer, encoded_bitmap::AbstractArray{UInt8}, bit::Integer)

Read direct bitmap and insert into bitplane.
"""
function read_bdirect!(state::BitState, infile::AbstractVector{UInt8}, outfile::AbstractArray{<:Integer},
                       nrows::Integer, ncols::Integer, encoded_bitmap::AbstractArray{UInt8}, bit::Integer)

    input_nnybble!(state, infile, div(nrows + 1, 2), div(ncols + 1, 2), encoded_bitmap)
    # decoded_bitmap = qtree_copy!(encoded_bitmap, nrows, ncols)
    qtree_bitins!(encoded_bitmap, nrows, ncols, outfile, bit)
end

"""
    start_inputing_bits(state::BitState)

Reset the bit-input state before decoding the next bitstream segment.
"""
function start_inputing_bits(state::BitState)
    state.togo = 0
    state.buffer = UInt64(0)
end

"""
    skip_to_byte_boundary(state::BitState)

Skip remaining bits in current byte to align to next byte boundary.
This is critical for synchronizing bit reading between Huffman codes and nybbles.
"""
function skip_to_byte_boundary(state::BitState)
    # Discard any remaining bits in the current byte by setting bits_to_go to 0
    # This forces the next read to load a fresh byte from the file
    if state.togo > 0 && state.togo < 8
        state.togo = 0
        state.buffer = 0
    end
end

"""
    input_bit!(state::BitState, infile::AbstractVector{UInt8}) -> Int

Input a single bit.
"""
function input_bit!(state::BitState, infile::AbstractVector{UInt8})

    if state.togo == 0
        state.buffer = UInt64(infile[state.nchar + 1])
        state.nchar += 1
        state.togo = 8
    end

    state.togo -= 1
    return (state.buffer >> state.togo) & 1
end

"""
    input_nbits!(state::BitState, infile::AbstractVector{UInt8}, n::Integer) -> Int

Input n bits.
"""
function input_nbits!(state::BitState, infile::AbstractVector{UInt8}, n::Integer)

    mask = [0, 1, 3, 7, 15, 31, 63, 127, 255]

    if state.togo < n
        # state.buffer = (state.buffer << 8) | UInt64(infile[state.nchar + 1])
        # Only keep the valid bits (the ones we haven't read yet)
        valid_bits = state.buffer & ((UInt64(1) << state.togo) - 1)
        new_byte = UInt64(infile[state.nchar + 1])

        state.buffer = (valid_bits << 8) | new_byte
        state.nchar += 1
        state.togo += 8
    end

    state.togo -= n
    val = (state.buffer >> state.togo) & mask[n + 1]
    return val
end

"""
    input_nybble!(state::BitState, infile::Vector{UInt8}) -> Int

Input 4 bits.
"""
function input_nybble!(state::BitState, infile::AbstractVector{UInt8})

    if state.togo < 4
        # state.buffer = (state.buffer << 8) | UInt64(infile[state.nchar + 1])
        # Only keep the valid bits (the ones we haven't read yet)
        # bits_to_go tells us how many valid bits are left
        valid_bits = state.buffer & ((UInt64(1) << state.togo) - 1)
        new_byte = UInt64(infile[state.nchar + 1])

        state.buffer = (valid_bits << 8) | new_byte
        state.nchar += 1
        state.togo += 8
    end

    state.togo -= 4
    val = (state.buffer >> state.togo) & 15
    return val
end

"""
    input_nnybble!(state::BitState, infile::AbstractVector{UInt8}, nrows::Integer, ncols::Integer, array::AbstractArray{UInt8})

Input array of 4-bit nybbles.
"""
function input_nnybble!(state::BitState, infile::AbstractVector{UInt8}, nrows::Integer, ncols::Integer, array::AbstractArray{UInt8})
    # Simple, robust implementation: read nybbles one at a time
    for i = 1:nrows
        for j = 1:ncols
            array[i,j] = UInt8(input_nybble!(state, infile))
        end
    end
end

"""
    input_huffman!(state::BitState, infile::AbstractVector{UInt8}) -> Int

Huffman decode fixed codes.
"""
function input_huffman!(state::BitState, infile::AbstractVector{UInt8})

    # Get first 3 bits
    c = input_nbits!(state, infile, 3)

    if c < 4
        # This is all we need
        return 1 << c
    end

    # Get next bit
    c = input_bit!(state, infile) | (c << 1)

    if c < 13
        switch_val = c
        if switch_val == 8
            return 3
        elseif switch_val == 9
            return 5
        elseif switch_val == 10
            return 10
        elseif switch_val == 11
            return 12
        elseif switch_val == 12
            return 15
        end
    end

    # Get another bit
    c = input_bit!(state, infile) | (c << 1)

    if c < 31
        switch_val = c
        if switch_val == 26
            return 6
        elseif switch_val == 27
            return 7
        elseif switch_val == 28
            return 9
        elseif switch_val == 29
            return 11
        elseif switch_val == 30
            return 13
        end
    end

    # Need 6th bit
    c = input_bit!(state, infile) | (c << 1)

    if c == 62
        return 0
    else
        return 14
    end
end

"""
    readint!(state::BitState, infile::AbstractVector{UInt8}; nbytes::Integer=4) -> Int

Read n-byte integer from file.
"""
function readint!(state::BitState, infile::AbstractVector{UInt8}; nbytes::Integer=4)

    b = qread!(state, infile, nbytes)
    a::Int = b[1]
    for i = 2:nbytes
        a = (a << 8) + b[i]
    end
    return a
end

"""
    qread!(state::BitState, file::AbstractVector{UInt8}, n::Integer) -> Vector{UInt8}

Read n bytes from file.
"""
function qread!(state::BitState, file::AbstractVector{UInt8}, n::Integer)

    buffer = file[state.nchar+1:state.nchar+n]
    state.nchar += n
    return buffer
end
