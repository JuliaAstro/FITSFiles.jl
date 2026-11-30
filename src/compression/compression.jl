####    The compression algorithms of the tiles of compressed images and tables (Sect. 10 of the standard)

#  A compression type has the parameters of its algorithm as fields, which the keywords ZNAMEi and ZVALi of the header give, and the type of the values and the other
#  things that the algorithm needs as type parameters and fields, so `encode(compression, data)` compresses the data of a tile to its buffer, and `decode(compression, buffer)` is
#  its inverse, with the same two arguments, and the compression type chooses the method. The types of the algorithms are in their own files: `Rice` (`RICE_1`, rice.jl), `Gzip`
#  (`GZIP_1` and `GZIP_2`, gzip.jl), `PLIO` (`PLIO_1`, plio.jl), `HCompress` (`HCOMPRESS_1`, hcompress.jl), and `NoCompression` (`NOCOMPRESS`, nocompression.jl).

"""
    CompressionType

The abstract type of the compression algorithms, whose fields and type parameters are the parameters of the algorithm. `encode(compression, data)` compresses the `data` of a tile,
and `decode(compression, buffer)` decompresses the buffer of a tile.
"""
abstract type CompressionType end

"""
    encode(compression::CompressionType, data)

The compressed buffer of the `data` of a tile: the bytes, or the 16-bit integers of `PLIO`. The compression type has everything that the algorithm needs, as its fields and type
parameters, so the method has two arguments, and the method that is called is that of the type.
"""
function encode end

"""
    decode(compression::CompressionType, buffer)

The data of a tile that the compressed `buffer` was compressed from by the `compression` algorithm, which is the inverse of `encode`. The compression type has everything that the
algorithm needs to know and the buffer does not say (the number of pixels of a tile, and the type of the values), as its fields and type parameters, so the method has two arguments,
and the method that is called is that of the type.
"""
function decode end

#  The signed integer type of a number of bytes, which `BYTEPIX` gives
integertype(bytes::Integer) = bytes == 1 ? Int8 : bytes == 2 ? Int16 : bytes == 4 ? Int32 : bytes == 8 ? Int64 : throw(ArgumentError("There is no integer type of $bytes bytes."))

include("nocompression.jl")
include("gzip.jl")
include("rice.jl")
include("plio.jl")
include("hcompress.jl")
