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

#  The bytes of the values of an array, in the big-endian order of FITS, in the order of the array
function tobytes(data::AbstractArray{T}) where T <: Number
    bytesof(T)
    bits = reinterpret(unsignedtype(T), vec(collect(data)))
    collect(reinterpret(UInt8, hton.(bits)))
end

#  The values of a type of the bytes, which are in the big-endian order of FITS
function frombytes(bytes::AbstractVector{UInt8}, ::Type{T}) where T <: Number
    size = bytesof(T)
    length(bytes) % size == 0 || throw(ArgumentError("The $(length(bytes)) bytes are not the bytes of a whole number of the $size-byte numbers of the type $T."))
    bits = reinterpret(unsignedtype(T), Vector{UInt8}(bytes))
    collect(reinterpret(T, ntoh.(bits)))
end

encode(::NoCompression{T}, data::AbstractArray{<:Number}) where T = tobytes(T.(data))
decode(::NoCompression{T}, bytes::AbstractVector{UInt8}) where T = frombytes(bytes, T)
