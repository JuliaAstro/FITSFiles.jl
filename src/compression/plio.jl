####    PLIO compression of the integers of a tile (Sect. 10.4.3 of the standard)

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

const MAX_VAL = 4096

"""
    runs(input::AbstractVector)

Counts the amount and value of consecutive integers as well as the number of preceding zeros and stores them in an n by 3 array.
"""
function runs(input::AbstractVector)
    output = zeros(Int,length(input), 3)
    val = input[1]
    ct = 0
    op = 1
    for i in 1:(length(input)-1)
        ct += 1
        next = input[i+1]
        if val != next
            if val == 0
                output[op,3] = ct
                ct = 0
                val = next
            else
                output[op,1] = val
                output[op,2] = ct
                ct = 0
                val = next
                op += 1
            end
        end
    end
    ct += 1
    if val == 0
        output[op,3] = ct
    else
        output[op,1] = val
        output[op,2] = ct
    end
    output[1:op,:]
end

"""
    putrun(list::AbstractArray, pixelval::Int, n::Int, nz::Int, op::Int, hi::Int)

Takes a value, consecutive value count, and preceding zero count and encodes to the given list using the PLIO algorithm.
"""
function putrun(list::AbstractArray, pixelval::Int, n::Int, nz::Int, op::Int, hi::Int)
    diff = pixelval - hi
    if diff != 0
        hi = pixelval
        if abs(diff) > 4095 #High entropy, write diff as remainder and quotient
            list[op] = (pixelval & MAX_VAL-1) + MAX_VAL
            op += 1
            list[op] = div(pixelval, MAX_VAL)
            op += 1
        else
            list[op] = diff < 0 ? -diff + MAX_VAL*3 : diff + MAX_VAL*2
            op += 1
            if n == 1 && nz == 0 #Mark as lone pixel
                list[op-1] = list[op-1] | MAX_VAL*4
                return list, op, hi
            end
        end
    end
    if nz > 0
        while nz > 0 #Write out the number of zeros
            list[op] = min(MAX_VAL-1, nz)
            op += 1
            nz -= MAX_VAL-1
        end
        if n == 1 && pixelval > 0 #Mark as lone pixel
            list[op-1] += MAX_VAL*5 + 1
            return list, op, hi
        end
    end
    while n > 0
        list[op] = min(MAX_VAL-1, n) + MAX_VAL*4
        op += 1
        n -= MAX_VAL-1
    end
    list, op, hi
end

"""
Convert an integer vector to a PLIO line list.
"""

"""
    encode(plio::PLIO, input::AbstractVector{<:Int16}) -> Vector{Int16}

Encodes the `plio.npix` pixels of the input vector using the PLIO algorithm.
"""
function encode(plio::PLIO, input::AbstractVector{<:Int16})
    npix = plio.npix
    length(input) == npix || throw(ArgumentError("The tile has $(length(input)) pixels, but the PLIO compression is of $npix."))
    list = zeros(Int16,npix*3 + 8)
    list[1:3] .= (0, 7, -100)
    list[6:7] .= (0, 0)
    op = 8
    counted = runs(input)
    hi = 1

    for i in eachindex(counted[:,1])
        list, op, hi = putrun(list, counted[i,1], counted[i,2], counted[i,3], op, hi)
    end
    list[4] = (op - 1) % (MAX_VAL*8)
    list[5] = div(op - 1, MAX_VAL*8)
    list[1:op-1]
end



"""
    decode(plio::PLIO, list::AbstractVector) -> Vector{Int16}

Decodes the PLIO encoded vector into the `plio.npix` pixels that it was encoded from. If `npix` is less than the number of encoded pixels, only that many are decoded, and if it is more,
the remaining pixels are zeros.
"""
function decode(plio::PLIO, list::AbstractVector)
    npix = plio.npix
    xstart = 1
    output = zeros(Int16, npix)
    if list[3] > 0
        len, firstpix = list[3], 4
    else
        len, firstpix = (list[5] << 15) + list[4], list[2] + 1
    end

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

        opcode = div(list[i],MAX_VAL)
        data = list[i] & (MAX_VAL-1)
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
                    for j in op:otop
                        output[j] = 0
                    end
                    if opcode == 5 && i2 == x2
                        output[otop] = hi
                    end
                end
                op = otop + 1
            end
            x1 = x2 + 1
        elseif opcode == 1
            hi = (list[i + 1] << 12) + data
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
    for i in op:xend
        output[i] = 0
    end
    output
end
