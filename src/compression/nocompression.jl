####    No compression: the bytes of the values of a tile, as FITS stores them

"""
    NoCompression{T}()

The tile of numbers of the type `T` that is not compressed (`ZCMPTYPE = 'NOCOMPRESS'`, Table 36 of the standard), whose bytes are those of its values, which FITS stores in the big-endian
order of the bytes, and has no parameters.

`encode(nocompression, data)` is the bytes of the numbers of `data`, converted to the type `T`, and `decode(nocompression, bytes)` is the values of the type `T` that the bytes are of.
"""
struct NoCompression{T <: Number} <: CompressionType end

#  The number of bytes of a type of number, which has 1, 2, 4, or 8 of them (`unsignedtype` is the unsigned integer that has its bits)
function bytesof(::Type{T}) where T
    sizeof(T) in (1, 2, 4, 8) || throw(ArgumentError("The numbers of $(sizeof(T)) bytes cannot be compressed: they have 1, 2, 4, or 8 bytes."))
    sizeof(T)
end

#  The bytes of the values of an array, in the big-endian order of FITS, in the order of the array, which are of the numbers converted to the type `T`: the array of the bytes is the only one made
function tobytes(::Type{T}, data::AbstractArray{<:Number}) where T <: Number
    size = bytesof(T)
    U = unsignedtype(T)
    values = vec(data)
    bytes = Vector{UInt8}(undef, length(values) * size)
    pos = 0
    for value in values
        bits = reinterpret(U, T(value))
        for k in (size - 1):-1:0
            bytes[pos += 1] = (bits >> (8 * k)) % UInt8
        end
    end
    bytes
end
tobytes(data::AbstractArray{T}) where T <: Number = tobytes(T, data)

#  The number of values of the type `T` that the bytes are of, which are a whole number of them
function wholecount(bytes::AbstractVector{UInt8}, ::Type{T}) where T <: Number
    size = bytesof(T)
    length(bytes) % size == 0 || throw(ArgumentError("The $(length(bytes)) bytes are not the bytes of a whole number of the $size-byte numbers of the type $T."))
    length(bytes) ÷ size
end

#  Copy the bytes, which are in the big-endian order of FITS, to the values, and swap them there if the machine is little-endian
function decode!(values::Contiguous{T}, ::NoCompression{T}, bytes::AbstractVector{UInt8}; space = nothing) where T <: Number
    n = wholecount(bytes, T)
    n == length(values) || throw(ArgumentError("The $(length(bytes)) bytes are those of $n values, not of $(length(values))."))
    U = unsignedtype(T)
    source = contiguous(bytes)
    GC.@preserve source values begin
        unsafe_copyto!(Ptr{UInt8}(pointer(values)), pointer(source), length(source))
        if sizeof(T) > 1 && ENDIAN_BOM == 0x04030201
            target = Ptr{U}(pointer(values))
            @inbounds for j in 1:n
                unsafe_store!(target, bswap(unsafe_load(target, j)), j)
            end
        end
    end
    values
end

#  The values of a type of the bytes, which are in the big-endian order of FITS: the array of the values is the only one made
frombytes(bytes::AbstractVector{UInt8}, ::Type{T}) where T <: Number = decode!(Vector{T}(undef, wholecount(bytes, T)), NoCompression{T}(), bytes)

encode(::NoCompression{T}, data::AbstractArray{<:Number}) where T = tobytes(T, data)
decode(::NoCompression{T}, bytes::AbstractVector{UInt8}) where T = frombytes(bytes, T)
Base.eltype(::Type{NoCompression{T}}) where T = T
