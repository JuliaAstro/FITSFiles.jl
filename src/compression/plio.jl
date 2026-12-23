####    PLIO compression of the integers of a tile (Sect. 10.4.3 of the standard)

"""
    PLIO(; npix)

The IRAF pixel list compression of the `npix` integers of a tile (`ZCMPTYPE = 'PLIO_1'`, Sect. 10.4.3 of the standard), which compresses the masks and the pixels whose values are
mostly repeated, as the lists of the values and the numbers of repeats, and has no parameters, but the number of pixels of the tile, which the list does not say (`ZTILE`). The values are
the integers from 0 to 2^24 (`PLIOMAX`), which are more than the 12 bits of the data of an instruction, so a value that is far from the one before is in two instructions.

`encode(plio, data)` is the list of 16-bit integers of the `npix` pixels of `data`, and `decode(plio, list)` is the `npix` pixels as `Int32` integers.
"""
struct PLIO <: CompressionType
    npix::Int
    function PLIO(npix::Integer)
        npix >= 1 || throw(ArgumentError("The number of pixels of the PLIO compression is a positive integer, but it is $npix."))
        new(npix)
    end
end
PLIO(; npix::Integer) = PLIO(npix)

const MAX_VAL = 4096
#  The largest value of a pixel (Sect. 10.4.3 of the standard says the values are from 0 to 2^24, and the instruction that sets the high value has 15 + 12 bits)
const PLIOMAX = 2^24

#  The codes are put in the list that the encoder makes (`putcode!(sink, code)`), which has the largest number of them that the pixels can have
mutable struct PLIOFill
    list::Vector{Int16}
    pos::Int
end
@inline putcode!(f::PLIOFill, code::Integer) = (f.list[f.pos += 1] = code; nothing)

#  The codes of a run of `n` pixels of the value `pixelval`, which has `nz` zeros before it, and the value of the last of the high values, `hi`, after it. The value is written as the difference from `hi`,
#  or as it is if it is far from it, a lone pixel is marked in the code of the difference or of the zeros, and the zeros and the pixels are written in the runs of at most MAX_VAL - 1.
function putrun!(sink, pixelval::Integer, n::Integer, nz::Integer, hi::Integer)
    diff = pixelval - hi
    if diff != 0 && n > 0   # (a run of no pixels is the zeros at the end, which leave the high value as it is)
        hi = pixelval
        if abs(diff) > 4095 #High entropy, write diff as remainder and quotient
            putcode!(sink, (pixelval & (MAX_VAL - 1)) + MAX_VAL)
            putcode!(sink, div(pixelval, MAX_VAL))
        else
            code = diff < 0 ? -diff + MAX_VAL*3 : diff + MAX_VAL*2
            if n == 1 && nz == 0 #Mark as lone pixel
                putcode!(sink, code | MAX_VAL*4)
                return hi
            end
            putcode!(sink, code)
        end
    end
    if nz > 0
        while nz > 0 #Write out the number of zeros
            code = min(MAX_VAL-1, nz)
            nz -= MAX_VAL-1
            #  Mark as lone pixel, unless the zeros fill the run, whose code has no room for one more
            if nz <= 0 && n == 1 && pixelval > 0 && code < MAX_VAL-1
                putcode!(sink, code + MAX_VAL*5 + 1)
                return hi
            end
            putcode!(sink, code)
        end
    end
    while n > 0
        putcode!(sink, min(MAX_VAL-1, n) + MAX_VAL*4)
        n -= MAX_VAL-1
    end
    hi
end

#  The integer of a pixel, which is from 0 to PLIOMAX
@inline function plioinput(x::Integer)
    0 <= x <= PLIOMAX || throw(ArgumentError("The PLIO compression is of the values from 0 to $PLIOMAX (2^24), but the tile has the value $x."))
    Int(x)
end

#  The runs of the equal values of the pixels, each of the nonzero value with the number of the zeros before it (a run of the zeros at the end is a run of no pixels of the value 0), whose codes are put in the sink
function plioencode!(sink, input::AbstractVector{<:Integer})
    npix = length(input)
    hi = 1
    nz = 0
    i = 1
    while i <= npix
        value = plioinput(input[i])
        j = i
        while j < npix && plioinput(input[j + 1]) == value
            j += 1
        end
        if value == 0
            nz = j - i + 1
        else
            hi = putrun!(sink, value, j - i + 1, nz, hi)
            nz = 0
        end
        i = j + 1
    end
    nz > 0 && putrun!(sink, 0, 0, nz, hi)
    sink
end

"""
    encode(plio::PLIO, input::AbstractVector{<:Integer}) -> Vector{Int16}

Encodes the `plio.npix` pixels of the input vector using the PLIO algorithm, in one pass. The pixels are the integers from 0 to 2^24 (`PLIOMAX`), and any other value is an error.
"""
function encode(plio::PLIO, input::AbstractVector{<:Integer})
    length(input) == plio.npix || throw(ArgumentError("The tile has $(length(input)) pixels, but the PLIO compression is of $(plio.npix)."))
    encode!(Int16[], plio, input)
end

#  (the codes are put in a list of the largest size that they can have, 3 for a pixel, from which they are copied)
Workspace(::PLIO) = Workspace(Int16[])
Base.close(::Workspace{Vector{Int16}}) = nothing

function encode!(buffer::Vector{Int16}, plio::PLIO, input::AbstractVector{<:Integer}; space = nothing)
    list = isnothing(space) ? Int16[] : space.state
    #  (the header is 7 values, and the codes are after it)
    fill = PLIOFill(resize!(list, 7 + 3 * length(input) + 1), 7)
    plioencode!(fill, input)
    total = fill.pos
    list[1:3] .= (0, 7, -100)
    list[4] = total % (MAX_VAL*8)
    list[5] = div(total, MAX_VAL*8)
    list[6:7] .= (0, 0)
    copyto!(resize!(buffer, total), 1, list, 1, total)
end

"""
    decode(plio::PLIO, list::AbstractVector) -> Vector{Int32}

Decodes the PLIO encoded vector into the `plio.npix` pixels that it was encoded from. If `npix` is less than the number of encoded pixels, only that many are decoded, and if it is more,
the remaining pixels are zeros.
"""
decode(plio::PLIO, list::AbstractVector) = decode!(Vector{Int32}(undef, plio.npix), plio, list)

Base.eltype(::Type{PLIO}) = Int32

@noinline shortlist() = throw(ArgumentError("The PLIO list is shorter than its header or its instructions say."))

#  As `decode`, into the pixels of `output`, whose length is the number of pixels
function decode!(output::AbstractVector{<:Integer}, plio::PLIO, list::AbstractVector; space = nothing)
    npix = length(output)
    xstart = 1
    fill!(output, zero(eltype(output)))
    length(list) >= 3 || shortlist()
    if list[3] > 0
        len, firstpix = Int(list[3]), 4
    else
        length(list) >= 5 || shortlist()
        len, firstpix = (Int(list[5]) << 15) + Int(list[4]), Int(list[2]) + 1
    end
    firstpix >= 1 && len <= length(list) || shortlist()

    if npix <= 0 || len <= 0
        return output
    end

    op, x1, hi = xstart, xstart, 1
    xend = min(xstart + npix - 1, length(output))
    skip = false

    for i in firstpix:len
        if skip
            skip = false
            continue
        end

        opcode = div(Int(list[i]), MAX_VAL)
        data = Int(list[i]) & (MAX_VAL-1)
        putpix = false
        if (opcode == 0 || opcode == 4 || opcode == 5)
            #Determine inbounds region of segment.
            x2 = x1 + data - 1
            i1 = max(x1, xstart)
            i2 = min(x2, xend)

            #Process segment if any region is inbounds.
            np = i2 - i1 + 1
            if np > 0
                otop = op + np - 1
                if opcode == 4
                    for j in op:otop
                        output[j] = hi
                    end
                else
                    if opcode == 5 && i2 == x2
                        output[otop] = hi
                    end
                end
                op = otop + 1
            end
            x1 = x2 + 1
        elseif opcode == 1
            i < len || shortlist()
            hi = (Int(list[i + 1]) << 12) + data
            skip = true
        elseif opcode == 2
            hi += data
        elseif opcode == 3
            hi -= data
        elseif opcode == 6
            hi += data
            putpix = true
        elseif opcode == 7
            hi -= data
            putpix = true
        end
        if putpix
            if x1 >= xstart && x1 <= xend
                output[op] = hi
                op += 1
            end
            x1 += 1
        end
        if x1 > xend
            break
        end
    end
    output
end
