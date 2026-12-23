using FITSFiles: CompressionType, Rice, PLIO, HCompress, HCompressError, Gzip, NoCompression, encode, decode
using CodecZlib: GzipDecompressor, transcode   # the independent decompressor of the streams that FITSFiles makes


#  A deterministic sequence of integers from low to high (a linear congruential generator), so the data of the tests are the same each time, without another package
draws = Ref(UInt64(20261129))
function draw(n::Integer, low::Integer, high::Integer)
    values = Vector{Int}(undef, n)
    for k in 1:n
        draws[] = draws[] * 6364136223846793005 + 1442695040888963407
        values[k] = Int(low) + Int((draws[] >> 33) % UInt64(Int(high) - Int(low) + 1))
    end
    values
end

@testset "Compression" begin

    ####    The compression types, which have the parameters of their algorithms as fields    ####

    @testset "types" begin
        #  the compression types have the parameters as fields, and the type of the values as a type parameter, and the number of pixels that the bytes do not say
        @test Rice{Int32}(; npix = 8) == Rice{Int32}(32, 8) && Rice{Int32}(; npix = 8).blocksize == 32 && Rice{Int16}(; blocksize = 16, npix = 5).npix == 5
        @test Rice{Int16}(; npix = 5) != Rice{Int32}(; npix = 5) && PLIO(; npix = 4) == PLIO(4) && PLIO(; npix = 4).npix == 4
        @test Rice{Int32}(; npix = 8) isa CompressionType && PLIO(; npix = 4) isa CompressionType && HCompress() isa CompressionType && Gzip{Int16}() isa CompressionType &&
            NoCompression{Int16}() isa CompressionType
        @test Gzip{Int32}() == Gzip{Int32}(false, 1) && Gzip{Int32}().level == 1 && !Gzip{Int32}().shuffle && Gzip{Float32}(; shuffle = true, level = 9) == Gzip{Float32}(true, 9)
        @test Gzip{Int32}() != Gzip{Float32}() && NoCompression{Int32}() != NoCompression{Float32}()
        @test_throws ArgumentError("The block size of the Rice compression is a positive integer, but it is 0.") Rice{Int32}(0, 4)
        @test_throws ArgumentError("The number of pixels of the Rice compression is a positive integer, but it is 0.") Rice{Int32}(; npix = 0)
        @test_throws ArgumentError("The number of pixels of the PLIO compression is a positive integer, but it is 0.") PLIO(; npix = 0)
        @test_throws UndefKeywordError Rice{Int32}()
        @test_throws TypeError Rice{Float32}(32, 4)
        @test FITSFiles.integertype(1) == Int8 && FITSFiles.integertype(2) == Int16 && FITSFiles.integertype(4) == Int32 && FITSFiles.integertype(8) == Int64
        @test_throws ArgumentError("There is no integer type of 3 bytes.") FITSFiles.integertype(3)
        hcompress = HCompress(; scale = 2, smooth = true)
        @test hcompress.scale == 2 && hcompress.smooth && HCompress().scale == 0 && !HCompress().smooth
        #  the scale is a 32-bit floating-point number, as ZVAL1 of cfitsio is, which is positive for a multiple of the noise and negative for the factor itself
        @test HCompress(; scale = 2.5).scale === 2.5f0 && HCompress(0.4, 0, false).scale === 0.4f0 && HCompress(; scale = 2.5).divisor === Int32(0)
        #  the divisor is an integer, and is exclusive of the scale
        @test HCompress(; divisor = 3).divisor === Int32(3) && HCompress(; divisor = 3).scale === 0.0f0 && HCompress(; scale = 0, divisor = 3).divisor == 3 && HCompress().divisor == 0
        @test_throws ArgumentError("The level of the gzip compression is from 1 to 9, but it is 0.") Gzip{Int32}(false, 0)
        @test_throws ArgumentError("The level of the gzip compression is from 1 to 9, but it is 10.") Gzip{Int32}(; level = 10)
        @test_throws ArgumentError("The scale of the H-compress compression is a finite number that is not negative, but it is Inf; use the divisor for an absolute factor.") HCompress(Inf, 0, false)
        @test_throws ArgumentError HCompress(; scale = NaN)
        @test_throws ArgumentError("The scale of the H-compress compression is a finite number that is not negative, but it is -3; use the divisor for an absolute factor.") HCompress(; scale = -3)
        @test_throws ArgumentError("The divisor of the H-compress compression is an integer from 0 to 2147483647, but it is -1.") HCompress(; divisor = -1)
        @test_throws ArgumentError HCompress(; divisor = 2^31)
        @test_throws ArgumentError("The scale and the divisor of the H-compress compression are exclusive, but they are 1.5 and 4.") HCompress(; scale = 1.5, divisor = 4)
        #  every compression has the same two methods, encode(compression, data) and decode(compression, buffer), and the method of the type is the one that is called
        for compression in (Rice{Int32}(; npix = 3), PLIO(; npix = 3), Gzip{Int32}(), NoCompression{Int32}())
            @test applicable(encode, compression, Int16[1, 2, 3]) && applicable(decode, compression, UInt8[])
        end
        for compression in (Rice{Int32}(; npix = 3), Gzip{Int32}(), NoCompression{Int32}(), PLIO(; npix = 3))
            data = Int16[1, 2, 3]
            @test decode(compression, encode(compression, data)) == data
        end
    end

    ####    Rice    ####

    @testset "Rice" begin
        #  the bytes of the algorithm, which are those of cfitsio (it writes no empty block after a last block that is full: the second case)
        rice(T, data; blocksize = 32) = Rice{T}(; blocksize, npix = length(data))
        data = Int32[10, 12, 11, 15, 15, 14, 100, 3]
        @test encode(rice(Int32, data; blocksize = 4), data) == UInt8[0x00, 0x00, 0x00, 0x0a, 0x14, 0x58, 0x47, 0x81, 0x04, 0xd8, 0x20, 0x80]
        @test encode(rice(Int16, 1:8; blocksize = 8), Int16[5, 6, 6, 7, 9, 9, 9, 8]) == UInt8[0x00, 0x05, 0x19, 0x90, 0xe8]
        @test encode(rice(Int32, 1:6), fill(Int32(7), 6)) == UInt8[0x00, 0x00, 0x00, 0x07, 0x00]
        @test decode(rice(Int32, data; blocksize = 4), encode(rice(Int32, data; blocksize = 4), data)) == data
        #  the integers, of the type, which wrap in it, are decoded as the ones that were encoded, in any block size: noise, a walk, a constant, zeros, and all of the range
        for type in (Int8, Int16, Int32, Int64), blocksize in (1, 4, 16, 32, 100)
            half = type == Int64 ? 2^40 : typemax(type)
            values = (noise = type.(draw(300, -20, 20)), walk = type.(clamp.(cumsum(draw(257, -3, 3)), -half, half)), constant = fill(type(7), 100), zeros = zeros(type, 65),
                single = type[3], wide = type.(draw(130, -half, half)), edges = type[typemin(type), typemax(type), typemin(type), 0, typemax(type)])
            for (name, tile) in pairs(values)
                type == Int64 && name in (:wide, :edges) && continue
                compression = rice(type, tile; blocksize)
                encoded = encode(compression, tile)
                @test encoded isa Vector{UInt8}
                decoded = decode(compression, encoded)
                @test decoded == tile && eltype(decoded) == type
            end
        end
        #  the differences of 64-bit integers that are too large for the split (57 bits) are written as they are, in 64 bits
        extreme = Int64.(draw(70, -2^58, 2^58))
        @test decode(rice(Int64, extreme), encode(rice(Int64, extreme), extreme)) == extreme
        #  a quotient of more than 32 (a jump in a block of small differences) is written as zero bits in parts of 32
        jump = Int32[zeros(Int32, 31); 1_000_000; zeros(Int32, 32)]
        @test decode(rice(Int32, jump), encode(rice(Int32, jump), jump)) == jump
        #  (the integers of another type are converted to the type of the compression, which an integer that does not fit is an error for)
        @test decode(Rice{Int16}(; npix = 4), encode(Rice{Int16}(; npix = 4), [1, 2, 3, -4])) == Int16[1, 2, 3, -4]
        @test_throws InexactError encode(Rice{Int8}(; npix = 1), [1000])
        #  the number of pixels of the compression is that of the tile
        @test_throws ArgumentError("The tile has 3 pixels, but the Rice compression is of 4.") encode(Rice{Int16}(; npix = 4), Int16[1, 2, 3])
        #  the smaller block is smaller for noise that changes, and the constant tile is a few bytes
        noisy = vcat(zeros(Int32, 64), Int32.(draw(64, -1000, 1000)), zeros(Int32, 64))
        @test length(encode(rice(Int32, noisy; blocksize = 16), noisy)) < length(encode(rice(Int32, noisy; blocksize = 192), noisy))
        @test length(encode(rice(Int32, zeros(Int32, 1000)), zeros(Int32, 1000))) < 100
        #  a block that is not compressed has the code that cfitsio writes, which is 7, 15, or 26 of the 3, 4, or 5 bits of the code of a block, for the 8, 16, or 32-bit integers
        for (T, code, bits) in ((Int8, 7, 3), (Int16, 15, 4), (Int32, 26, 5))
            wide = T[typemin(T), typemax(T), typemin(T), typemax(T), 0, typemin(T)]
            bytes = encode(Rice{T}(; npix = length(wide)), wide)
            @test bytes[sizeof(T) + 1] >> (8 - bits) == code
            @test decode(Rice{T}(; npix = length(wide)), bytes) == wide
        end
    end

    ####    No compression    ####

    @testset "NoCompression" begin
        #  the bytes of the numbers are in the big-endian order of FITS, whatever the order of the machine
        @test encode(NoCompression{Int16}(), Int16[1, 258, -2]) == UInt8[0x00, 0x01, 0x01, 0x02, 0xff, 0xfe]
        @test encode(NoCompression{Float32}(), Float32[1.0, -2.5]) == UInt8[0x3f, 0x80, 0x00, 0x00, 0xc0, 0x20, 0x00, 0x00]
        @test encode(NoCompression{UInt8}(), UInt8[7, 8]) == UInt8[7, 8] && encode(NoCompression{Int32}(), Int32[]) == UInt8[]
        @test encode(NoCompression{Int64}(), Int64[1]) == UInt8[0, 0, 0, 0, 0, 0, 0, 1] && encode(NoCompression{Float64}(), [1.5]) == UInt8[0x3f, 0xf8, 0, 0, 0, 0, 0, 0]
        #  (the array is read in its own order: columns first)
        @test encode(NoCompression{Int16}(), Int16[1 3; 2 4]) == encode(NoCompression{Int16}(), Int16[1, 2, 3, 4])
        for T in (Int8, UInt8, Int16, UInt16, Int32, UInt32, Int64, UInt64, Float16, Float32, Float64)
            values = T <: AbstractFloat ? T.(range(-3, 3; length = 25)) : T.(draw(25, 0, 100))
            nocompression = NoCompression{T}()
            @test decode(nocompression, encode(nocompression, values)) == values && eltype(decode(nocompression, encode(nocompression, values))) == T
        end
        @test_throws ArgumentError("The 5 bytes are not the bytes of a whole number of the 2-byte numbers of the type Int16.") decode(NoCompression{Int16}(), UInt8[1, 2, 3, 4, 5])
        @test_throws ArgumentError encode(NoCompression{ComplexF64}(), ComplexF64[1.0 + 2.0im, 3.0])
        #  (the numbers of another type are converted to the type of the compression, and an inexact conversion is an error)
        @test encode(NoCompression{Int16}(), [1, 2]) == UInt8[0, 1, 0, 2] && decode(NoCompression{Float32}(), encode(NoCompression{Float32}(), [1, 2])) == Float32[1, 2]
        @test_throws InexactError encode(NoCompression{Int8}(), [1000])
    end

    ####    Gzip    ####

    @testset "Gzip" begin
        #  the stream is gzip (RFC 1952, the magic bytes 1f 8b), whose bytes are the big-endian bytes of the values, which are decompressed as they were
        data = Int32.(1:1000)
        stream = encode(Gzip{Int32}(), data)
        @test stream[1:2] == UInt8[0x1f, 0x8b] && length(stream) < 4 * length(data)
        @test transcode(GzipDecompressor, stream) == encode(NoCompression{Int32}(), data)
        @test decode(Gzip{Int32}(), stream) == data
        #  the shuffle (GZIP_2) puts the bytes in order of decreasing significance: A1 B1 C1 D1 E1 A2 B2 C2 D2 E2 for the two-byte values of the example of Sect. 10.4.2
        example = Int16[0x0102, 0x0304, 0x0506, 0x0708, 0x090a]
        @test transcode(GzipDecompressor, encode(Gzip{Int16}(; shuffle = true), example)) == UInt8[0x01, 0x03, 0x05, 0x07, 0x09, 0x02, 0x04, 0x06, 0x08, 0x0a]
        @test transcode(GzipDecompressor, encode(Gzip{Int16}(; shuffle = false), example)) == UInt8[0x01, 0x02, 0x03, 0x04, 0x05, 0x06, 0x07, 0x08, 0x09, 0x0a]
        @test FITSFiles.shufflebytes(UInt8[1, 2, 3, 4, 5, 6, 7, 8], 4) == UInt8[1, 5, 2, 6, 3, 7, 4, 8] && FITSFiles.unshufflebytes(UInt8[1, 5, 2, 6, 3, 7, 4, 8], 4) == UInt8[1, 2, 3, 4, 5, 6, 7, 8]
        @test FITSFiles.shufflebytes(UInt8[1, 2, 3], 1) == UInt8[1, 2, 3] && FITSFiles.unshufflebytes(UInt8[1, 2, 3], 1) == UInt8[1, 2, 3]
        #  the values of the types, shuffled and not, at any level, and arrays of any shape, come back, and the bytes of one level are decompressed by another
        for shuffle in (false, true), T in (Int8, UInt8, Int16, UInt16, Int32, UInt32, Int64, UInt64, Float16, Float32, Float64), level in (1, 6, 9)
            values = T <: AbstractFloat ? T.(range(-3, 3; length = 50)) : T.(draw(70, 0, 100))
            gzip = Gzip{T}(; shuffle, level)
            decoded = decode(gzip, encode(gzip, values))
            @test decoded == values && eltype(decoded) == T
        end
        @test decode(Gzip{Int32}(; level = 1), encode(Gzip{Int32}(; level = 9), data)) == data
        @test decode(Gzip{Int16}(), encode(Gzip{Int16}(), Int16[1 3; 2 4])) == Int16[1, 2, 3, 4]
        @test decode(Gzip{Int32}(; shuffle = true), encode(Gzip{Int32}(; shuffle = true), Int32[])) == Int32[]
        #  the shuffled bytes of numbers that differ in the low bytes are smaller than the others
        ramp = Int32.(100000 .+ (1:2000) .* 3)
        @test length(encode(Gzip{Int32}(; shuffle = true), ramp)) < length(encode(Gzip{Int32}(; shuffle = false), ramp))
        #  the bytes that are not whole numbers, and the stream that is not gzip, are errors
        @test_throws ArgumentError("The 5 bytes that were compressed are not the bytes of a whole number of the 4-byte numbers of the type Int32.") decode(Gzip{Int32}(), encode(Gzip{UInt8}(), UInt8[1, 2, 3, 4, 5]))
        @test_throws ArgumentError("The 3 bytes are not a gzip stream, which has at least 18.") decode(Gzip{Int32}(), UInt8[0x00, 0x01, 0x02])
        #  (a stream that is damaged, that is cut short, that says it has fewer bytes than it has, or more bytes than it can have, is an error, and so is one that is not gzip)
        @test_throws ArgumentError decode(Gzip{Int32}(), [stream[1:20]; stream[21] ⊻ 0xff; stream[22:end]])
        @test_throws ArgumentError decode(Gzip{Int32}(), [stream[1:end - 40]; stream[end - 3:end]])
        @test_throws ArgumentError decode(Gzip{Int32}(), [stream[1:end - 4]; UInt8[0xe8, 0x01, 0x00, 0x00]])
        @test_throws ArgumentError("The gzip stream of $(length(stream)) bytes cannot be of 4294967292 bytes.") decode(Gzip{Int32}(), [stream[1:end - 4]; UInt8[0xfc, 0xff, 0xff, 0xff]])
        @test_throws ArgumentError decode(Gzip{Int32}(), fill(0x41, 40))
        #  (the stream may be a view of bytes, as the bytes of a table are)
        @test decode(Gzip{Int32}(), view([0x00; stream; 0x00], 2:length(stream) + 1)) == data
    end

    ####    PLIO    ####

    @testset "PLIO" begin
        mask = Int16[0, 0, 1, 1, 1, 0, 0, 5, 5, 5, 5, 0, 0, 0, 0, 3, 3, 0, 2, 2, 2, 2, 2, 0, 0, 1]
        plio(tile) = PLIO(; npix = length(tile))
        list = encode(plio(mask), mask)
        @test list == Int16[0, 7, -100, 20, 0, 0, 0, 2, 16387, 8196, 2, 16388, 12290, 4, 16386, 12289, 1, 16389, 12289, 20483]
        @test decode(plio(mask), list) == mask
        for values in (fill(Int16(4), 40), zeros(Int16, 33), Int16.(draw(200, 0, 9)), Int16.(draw(120, 0, 4095)), Int16.(draw(40, 0, 5)), Int16.(0:30), Int16[1], Int16[0, 1, 0])
            @test decode(plio(values), encode(plio(values), values)) == values
        end
        #  the pixels of a part of the tile are those of a view of it, and the number of pixels is that of the tile
        @test decode(plio(mask[8:11]), encode(plio(mask[8:11]), view(mask, 8:11))) == mask[8:11]
        @test_throws ArgumentError("The tile has 4 pixels, but the PLIO compression is of 26.") encode(PLIO(; npix = 26), mask[8:11])
        #  (fewer pixels are the first of the encoded, and more are the encoded and zeros)
        @test decode(PLIO(; npix = 5), list) == mask[1:5]
        @test decode(PLIO(; npix = 30), list) == vcat(mask, zeros(Int16, 4))
        #  (the runs that are longer than the largest of an instruction)
        long = vcat(fill(Int16(0), 10000), fill(Int16(9), 9000), Int16[1, 1])
        @test decode(plio(long), encode(plio(long), long)) == long
        #  zeros that fill the instruction before a lone pixel leave no room in it for the pixel, which has its own (cfitsio writes a list that neither of them reads)
        for zeros_ in (4094, 4095, 4096, 8190, 12285)
            lone = vcat(fill(Int16(0), zeros_), Int16[1, 0, 7])
            @test decode(plio(lone), encode(plio(lone), lone)) == lone
        end
        #  a list that is shorter than its header or its instructions say
        #  the header of an old list has its length in the third integer, and the instructions after it
        @test decode(PLIO(; npix = 3), Int16[0, 0, 5, 16386, 0]) == Int32[1, 1, 0]
        list = encode(plio(mask), mask)
        for damaged in (Int16[], list[1:2], list[1:4], list[1:end - 1], Int16[0, 7, -100, 8, 0, 0, 0, 4097])
            @test_throws ArgumentError decode(plio(mask), damaged)
        end
        list = encode(plio(mask), mask)
        #  the values that are more than 4095 are written as the remainder and the quotient, and are decoded as they were (the first implementation had the precedence of `&` wrong)
        large = Int16.(draw(120, 0, 5000))
        @test decode(plio(large), encode(plio(large), large)) == large
        wide = Int16.(draw(300, 0, 32767))
        @test decode(plio(wide), encode(plio(wide), wide)) == wide
        #  the lists of cfitsio (pl_p2li): the zeros at the end are a count of them, without a change of the value, and a value that is far from the one before is its remainder and quotient
        @test encode(plio(Int16[0]), Int16[0]) == Int16[0, 7, -100, 8, 0, 0, 0, 1]
        @test encode(plio(Int16[0, 3, 3, 0]), Int16[0, 3, 3, 0]) == Int16[0, 7, -100, 11, 0, 0, 0, 8194, 1, 16386, 1]
        @test encode(plio(Int16[1, 1, 1, 1, 0, 0, 9000, 9000, 2]), Int16[1, 1, 1, 1, 0, 0, 9000, 9000, 2]) == Int16[0, 7, -100, 15, 0, 0, 0, 16388, 4904, 2, 2, 16386, 4098, 0, 16385]
        #  the values are the integers from 0 to 2^24, which are decoded as Int32 (the list of more than 32767 instructions has its length in two integers), and the lists of cfitsio of them
        huge = draw(20000, 0, 2^24)
        list = encode(plio(huge), huge)
        @test length(list) > 32767 && decode(plio(huge), list) == huge && eltype(decode(plio(huge), list)) == Int32
        @test encode(plio(Int32[0, 100000, 100000, 3, 16777216, 0]), Int32[0, 100000, 100000, 3, 16777216, 0]) ==
            Int16[0, 7, -100, 18, 0, 0, 0, 5792, 24, 1, 16386, 4099, 0, 16385, 4096, 4096, 16385, 1]
        @test encode(plio(Int32[70000]), Int32[70000]) == Int16[0, 7, -100, 10, 0, 0, 0, 4464, 17, 16385]
        @test encode(plio(UInt8[1, 2]), UInt8[1, 2]) == encode(plio(Int16[1, 2]), Int16[1, 2])
        @test_throws ArgumentError("The PLIO compression is of the values from 0 to 16777216 (2^24), but the tile has the value -1.") encode(plio(Int16[0, -1]), Int16[0, -1])
        @test_throws ArgumentError("The PLIO compression is of the values from 0 to 16777216 (2^24), but the tile has the value 16777217.") encode(plio(Int32[16777217]), Int32[16777217])
    end

    ####    H-compress    ####

    @testset "HCompress" begin
        smoothimage(n1, n2) = Int32[round(Int, 100 + 30sin(i / 4) * cos(j / 3)) for i in 1:n1, j in 1:n2]
        #  the bytes that cfitsio (fits_hcompress) gives for an image: the magic bytes, the rows and the columns of the C array (the second and the first axes), the scale, the sum of the pixels, the bit
        #  planes of the 3 quadrants, and the coded bit planes and the signs
        references = [
            (smoothimage(6, 4), 0, "dd990000000400000006000000000000000000000730060502078f720a5ecfa3ff7fdeec2e018bfef441e024006bfe0b006a00071f7e"),
            (smoothimage(5, 7), 2, "dd990000000700000005000000020000000000000330070401f67d9018d0012700626af3df15ff06105c833feda20f101ef9fe6c05e0000e7fffff80"),
            (smoothimage(17, 9), 5, "dd990000000900000011000000050000000000000540070301f6dcfbb78d9ad7bb3e6c4fdbc6cf7ad35fae14024ab446001990000ffcb5feeb5188900536416110580091ff060661819e06601e39c1e446247db6e6cc03e50c69d2d0483b0306d47dea9b2400163f283f511c9c1c9c1f9f8bf17e00"),
            (smoothimage(2, 9), 0, "dd990000000900000002000000000000000000000c00080402f6cfb2fdd3204500151ff7fdff0414055401047fc050105e4ffc150054005fff80"),
            (smoothimage(8, 1), 0, "dd9900000001000000080000000000000000000007b0070400f6bd3f68123d5ffdff7bb0840c8ffbfeffbfeff80022"),
            (Int32[107;;], 0, "dd99000000010000000100000000000000000000006b00000000"),
        ]
        for (image, scale, hex) in references
            bytes = hex2bytes(hex)
            #  (the scale of these goldens is the divisor)
            @test encode(HCompress(; divisor = scale), image) == bytes
            decoded = decode(HCompress(), bytes)
            @test size(decoded) == size(image) && eltype(decoded) == Int32
            #  the lossless image is the same, and the lossy image has the values to the scale of the coefficients
            @test scale <= 1 ? decoded == image : maximum(abs.(decoded .- image)) <= 2scale
        end
        #  the images of any size are encoded and decoded without loss with the scale 0, of values of 8 to 32 bits, and are the same bytes again
        for (n1, n2) in ((2, 2), (3, 3), (8, 8), (17, 13), (40, 40), (3, 4), (1, 8), (8, 1), (1, 2), (2, 1), (1, 1), (129, 3), (50, 31))
            for (lo, hi) in ((0, 255), (-100, 500), (-30000, 30000), (-2^20, 2^20), (0, 0))
                original = reshape(Int32.(draw(n1 * n2, lo, hi)), n1, n2)
                bytes = encode(HCompress(), original)
                @test decode(HCompress(), bytes) == original
                @test encode(HCompress(), decode(HCompress(), bytes)) == bytes
            end
        end
        #  the images of other types of integers
        #  the integers of 32 bits are transformed with 64 bits, so those near the limits are not changed, and a lossy compression has the error of the divisor
        for (n1, n2) in ((8, 8), (17, 13), (3, 4), (1, 5), (40, 40))
            extreme = reshape(Int32.(draw(n1 * n2, -2^31 + 1, 2^31 - 1)), n1, n2)
            @test decode(HCompress(), encode(HCompress(), extreme)) == extreme
            lossy = decode(HCompress(), encode(HCompress(; divisor = 1000), extreme))
            @test size(lossy) == size(extreme) && maximum(abs.(Int64.(lossy) .- Int64.(extreme))) <= 2000
        end
        @test decode(HCompress(), encode(HCompress(), Int32[typemax(Int32) typemin(Int32) + 1; typemin(Int32) + 1 typemax(Int32)])) == Int32[typemax(Int32) typemin(Int32) + 1; typemin(Int32) + 1 typemax(Int32)]
        @test decode(HCompress(), encode(HCompress(), UInt8[1 2 3; 4 5 250])) == Int32[1 2 3; 4 5 250]
        @test decode(HCompress(), encode(HCompress(), Int16[-5 2; 3 -32768])) == Int32[-5 2; 3 -32768]
        #  the scale divides the coefficients: the lossy image has the values to within the scale, and the smoothing, which has an effect on a lossy image only, changes it
        image = smoothimage(40, 30)
        for scale in (2, 4, 8)
            bytes = encode(HCompress(; divisor = scale), image)
            @test maximum(abs.(decode(HCompress(), bytes) .- image)) <= 2scale
            @test length(bytes) < length(encode(HCompress(), image))
            smoothed = decode(HCompress(; smooth = true), bytes)
            @test smoothed != decode(HCompress(), bytes) && maximum(abs.(smoothed .- image)) <= 2scale
        end
        #  the noise of the pixels is that of cfitsio (fits_img_stats_int), the least of the estimates of the 2nd, 3rd, and 5th order, and a positive scale is a multiple of it
        noisy(n1, n2) = Int32[round(Int, 100 + 30sin(i / 4) * cos(j / 3) + 6sin(7i + 5j + 3i * j) + 3cos(11i - 13j)) for i in 1:n1, j in 1:n2]
        hnoise = FITSFiles.hnoise
        @test hnoise(vec(noisy(20, 15)), 20, nothing) == 4.8421576 && hnoise(vec(noisy(40, 30)), 40, nothing) == 4.8421576
        @test hnoise(vec(noisy(20, 15)), 20, 88) == 5.3161439999999995          # (the 6 pixels of 88 are not counted)
        @test hnoise(vec(noisy(6, 40)), 6, nothing) == 7.7970112                 # (the rows of fewer than 9 pixels are one row)
        @test hnoise(vec(Int32[(i ÷ 5) * 7 + (j % 2) for i in 1:16, j in 1:4]), 16, nothing) == 3.7213008
        #  (the rows of 9 pixels have one difference each, and the rows of 10 pixels have two)
        @test hnoise(vec(noisy(9, 12)), 9, nothing) == 5.144792450000001 && hnoise(vec(noisy(10, 5)), 10, nothing) == 1.2105394
        @test hnoise(vec(Int32[(j % 3 == 0) ? 4 : (i == 5 ? 9 : 4) for i in 1:9, j in 1:6]), 9, nothing) == 5.2417895
        @test hnoise(fill(Int32(5), 144), 12, nothing) == 0 && hnoise(Int32[1, 2, 3, 4, 5, 6], 3, nothing) == 0
        hscale = FITSFiles.hscale
        values = vec(noisy(20, 15))
        @test hscale(HCompress(), values, 20, nothing) == 0
        @test hscale(HCompress(; scale = 1.5), values, 20, nothing) == 7 && hscale(HCompress(; scale = 0.5), values, 20, nothing) == 2 && hscale(HCompress(; scale = 0.05), values, 20, nothing) == 0
        @test hscale(HCompress(; divisor = 6), values, 20, nothing) == 6 && hscale(HCompress(; divisor = 1), values, 20, nothing) == 1 && hscale(HCompress(; scale = 1.5), values, 20, 88) == 8
        @test hscale(HCompress(; scale = 1.5), fill(Int32(5), 144), 12, nothing) == 0
        #  the bytes of a positive scale are those of the scale times the noise as a factor, and the tile of the scale is the same as the lossy image of the noise of its own
        image = noisy(20, 15)
        for scale in (0.25, 1.0, 1.5, 4.0)
            @test encode(HCompress(; scale), image) == encode(HCompress(; divisor = hscale(HCompress(; scale), vec(image), 20, nothing)), image)
            scale >= 1 && @test length(encode(HCompress(; scale), image)) < length(encode(HCompress(), image))
        end
        @test length(encode(HCompress(; scale = 4), image)) < length(encode(HCompress(; scale = 1), image))
        lossless = encode(HCompress(), image)
        @test decode(HCompress(; smooth = true), lossless) == image
        #  the compressions that are made together do not share anything
        @test encode(HCompress(), image) == encode(HCompress(), image)
        #  the images and the bytes that cannot be encoded and decoded are an HCompressError
        @test_throws HCompressError encode(HCompress(), zeros(Int32, 0, 3))
        @test_throws HCompressError encode(HCompress(), Int64[2^40 1; 1 1])
        @test_throws HCompressError decode(HCompress(), UInt8[0x00, 0x01, 0x02])
        @test_throws HCompressError decode(HCompress(), UInt8[0xdd, 0x99])
        @test_throws HCompressError decode(HCompress(), UInt8[0xdd, 0x99, 0, 0, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0])
        valid = encode(HCompress(), smoothimage(8, 8))
        @test_throws HCompressError decode(HCompress(), valid[1:end - 3])
        @test_throws HCompressError decode(HCompress(), valid[1:30])
        #  the code of a bit plane that is neither of the quadtree nor of the blocks, the end of the planes that is not zero, and a scale that is negative
        corrupt = copy(valid); corrupt[26] = 0x70
        @test_throws HCompressError decode(HCompress(), corrupt)
        negative = copy(valid); negative[11:14] .= 0xff
        @test_throws HCompressError decode(HCompress(), negative)
        zeros_ = copy(valid); zeros_[3:6] .= 0x00
        @test_throws HCompressError decode(HCompress(), zeros_)
        @test occursin("HCompressError", sprint(showerror, HCompressError("the message"))) && occursin("the message", sprint(showerror, HCompressError("the message")))
    end

    ####    Compression into buffers    ####

    @testset "encode!" begin
        #  every compression puts the bytes of `encode` in the buffer that it is given, which is resized, with a workspace that is reused for tiles of other sizes and values
        values = Int16.(draw(3000, -300, 300))
        tiles = (values, values[1:7], Int16.(draw(5000, -32768, 32767)), zeros(Int16, 100), values[1:1], abs.(values))
        for compression in (Rice{Int16}(; npix = 1), Rice{Int16}(; npix = 1, blocksize = 16), Gzip{Int16}(), Gzip{Int16}(; shuffle = true, level = 6), NoCompression{Int16}(), PLIO(; npix = 1), HCompress())
            space = FITSFiles.Workspace(compression)
            for tile in tiles
                data = compression isa PLIO ? abs.(max.(tile, -32767)) : compression isa HCompress ? reshape(tile, :, 1) : tile
                whole = compression isa Rice ? Rice{Int16}(; npix = length(data), blocksize = compression.blocksize) : compression isa PLIO ? PLIO(; npix = length(data)) : compression
                expected = encode(whole, data)
                buffer = eltype(expected)[1, 2, 3]
                @test FITSFiles.encode!(buffer, compression, data) === buffer && buffer == expected
                @test FITSFiles.encode!(empty!(buffer), compression, data; space) == expected
            end
            close(space)
        end
        #  a workspace of gzip deflates at the level of the compression that it is given, and inflates too
        space = FITSFiles.Workspace(Gzip{Int16}())
        for level in (1, 9, 1)
            bytes = FITSFiles.encode!(UInt8[], Gzip{Int16}(; level), values; space)
            @test bytes == encode(Gzip{Int16}(; level), values) && FITSFiles.decode!(similar(values), Gzip{Int16}(), bytes; space) == values
        end
        close(space)
        #  the 64-bit integers, whose differences are as large as they can be
        for data in (Int64[0, typemax(Int64), typemin(Int64), -1, 0], Int64.(draw(100, -2^40, 2^40)), fill(Int64(5), 40))
            rice = Rice{Int64}(; npix = length(data))
            @test decode(rice, encode(rice, data)) == data
        end
    end

    @testset "a workspace of H-compress" begin
        #  its arrays are reused by tiles of other shapes, values, and scales, whose bytes and images are those of the tiles without it
        space = FITSFiles.Workspace(HCompress())
        buffer = UInt8[]
        for (ny, nx) in ((64, 48), (3, 100), (100, 3), (1, 1), (33, 17), (17, 33), (128, 128), (9, 9)), options in ((;), (scale = 4,), (divisor = 7,))
            codec = HCompress(; options...)
            image = Int16[round(Int16, 50 * sin(i / 3) * cos(j / 4) + (7i + 3j) % 11) for i in 1:ny, j in 1:nx]
            bytes = encode(codec, image)
            @test FITSFiles.encode!(buffer, codec, image; space) == bytes
            out = zeros(Int32, ny * nx)
            @test FITSFiles.decode!(out, codec, bytes; space) == vec(decode(codec, bytes))
        end
        close(space)
        #  the arrays of the noise are reused too
        noise = FITSFiles.NoiseSpace{Int64}()
        values = [Int32((i * 37) % 101 + j % 3) for i in 1:20, j in 1:15]
        for nx in (20, 15, 30, 9)
            @test FITSFiles.hnoise(vec(values), nx, nothing, noise) == FITSFiles.hnoise(vec(values), nx, nothing)
        end
    end

    ####    Decompression into arrays    ####

    @testset "decode!" begin
        #  every compression decodes into the array that it is given, whose length is the number of values, with a workspace that is reused
        values = Int16.(draw(3000, -300, 300))
        for compression in (Rice{Int16}(; npix = 3000), Gzip{Int16}(), Gzip{Int16}(; shuffle = true), NoCompression{Int16}(), PLIO(; npix = 3000), HCompress())
            data = compression isa PLIO ? abs.(values) : compression isa HCompress ? reshape(values, 60, 50) : values
            bytes = encode(compression, data)
            space = FITSFiles.Workspace(compression)
            out = Vector{eltype(compression)}(undef, 3000)
            @test FITSFiles.decode!(out, compression, bytes) === out && out == vec(data)
            @test FITSFiles.decode!(fill!(out, 0), compression, bytes; space) == vec(data)
            @test FITSFiles.decode!(fill!(out, 0), compression, bytes; space) == vec(data)
            #  (the bytes may be a view of others)
            @test FITSFiles.decode!(fill!(out, 0), compression, view([bytes[1]; bytes], 2:length(bytes) + 1); space) == vec(data)
            #  (or every other byte of others, which are not contiguous)
            @test FITSFiles.decode!(fill!(out, 0), compression, view(repeat(bytes; inner = 2), 1:2:2length(bytes)); space) == vec(data)
            close(space)
        end
        #  a view of a range of an array, and an array of another type of PLIO
        stream = encode(Gzip{Int16}(), values)
        larger = zeros(Int16, 3002)
        @test FITSFiles.decode!(view(larger, 2:3001), Gzip{Int16}(), stream) == values && larger[1] == larger[end] == 0
        @test FITSFiles.decode!(zeros(Int16, 3000), PLIO(; npix = 3000), encode(PLIO(; npix = 3000), abs.(values))) == abs.(values)
        #  the arrays are of the number of values of the bytes
        @testthrows ArgumentError "2999 values of the type Int16" FITSFiles.decode!(zeros(Int16, 2999), Gzip{Int16}(), stream)
        @testthrows ArgumentError "those of 2 values, not of 3" FITSFiles.decode!(zeros(Int16, 3), NoCompression{Int16}(), zeros(UInt8, 4))
        @testthrows ArgumentError "are those of 4 pixels, not of 3" FITSFiles.decode!(zeros(Int32, 3), HCompress(), encode(HCompress(), Int16[1 2; 3 4]))
        #  a gzip stream that other bytes follow, whose last bytes are not its size
        @testthrows ArgumentError "not the 8000 that the last bytes say" decode(Gzip{Int16}(), [stream; UInt8[0x40, 0x1f, 0, 0]])
        #  Rice bytes that are cut short, in the block of a split, in the first value, and in a unary quotient
        rice = Rice{Int16}(; npix = 3000)
        bytes = encode(rice, values)
        for count in (0, 1, 2, length(bytes) ÷ 2, length(bytes) - 1)
            @testthrows ArgumentError "end before the last pixel" decode(rice, bytes[1:count])
        end
        @testthrows ArgumentError "end before the last pixel" decode(Rice{Int32}(; npix = 32), UInt8[0, 0, 0, 0, 0x08, 0, 0])
        #  quotients that are longer than the 64 bits that are read ahead
        spikes = zeros(Int32, 512); spikes[100] = 2_000_000; spikes[end] = -5
        long = Rice{Int32}(; blocksize = 256, npix = 512)
        @test decode(long, encode(long, spikes)) == spikes
        #  every number of pixels, which ends the bytes at every place of the eight that are read at once
        for T in (Int8, Int16, Int32, Int64), n in 1:40
            pixels = T.(draw(n, -100, 100))
            @test decode(Rice{T}(; blocksize = 7, npix = n), encode(Rice{T}(; blocksize = 7, npix = n), pixels)) == pixels
        end
    end

    ####    the helpers of the bit stream    ####

    @testset "bit stream" begin
        #  writing: the bits are packed from the most significant into the bytes, and the bits that are left are filled with zeros
        written(f, nbytes = 16) = (w = FITSFiles.BitFill(8 * nbytes); f(w); FITSFiles.finishbits!(w); w.bytes[1:w.pos])
        bytes = written(w -> (FITSFiles.putbits!(w, 0b101, 3); FITSFiles.putbits!(w, 0b10, 2); FITSFiles.putbits!(w, 0b11111111, 8)))
        @test bytes == UInt8[0b10110111, 0b11111000]
        w = FITSFiles.BitFill(13)
        FITSFiles.putbits!(w, 0b101, 3); FITSFiles.putbits!(w, 0b10, 2); FITSFiles.putbits!(w, 0b11111111, 8)
        FITSFiles.finishbits!(w); FITSFiles.finishbits!(w)
        @test length(w.bytes) == 2
        #  (more than 32 bits at once, as the 64 bits of a Rice block of 64-bit integers)
        bytes = written(w -> (FITSFiles.putbits!(w, 0b1, 1); FITSFiles.putbits!(w, 0x0123456789abcdef, 64)))
        @test bytes == UInt8[0x80, 0x91, 0xa2, 0xb3, 0xc4, 0xd5, 0xe6, 0xf7, 0x80]
        bytes = written(w -> (FITSFiles.putint!(w, 0x01020304, 4); FITSFiles.putint!(w, -2, 8)))
        @test bytes == UInt8[1, 2, 3, 4, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xfe]
        #  reading: the bits, the integers, and the bytes, and the end of them
        r = FITSFiles.BitReader(bytes)
        @test FITSFiles.getint!(r, 4) == 0x01020304 && FITSFiles.getint!(r, 8) == -2
        @test_throws HCompressError FITSFiles.getbits!(r, 1)
        @test_throws HCompressError FITSFiles.takebytes!(r, 1)
        r = FITSFiles.BitReader(UInt8[0b10110111, 0b11111000, 0xff])
        @test FITSFiles.getbits!(r, 3) == 0b101 && FITSFiles.getbits!(r, 2) == 0b10 && FITSFiles.getbits!(r, 8) == 0b11111111
        FITSFiles.startbits!(r)
        @test FITSFiles.getbits!(r, 4) == 0xf
        @test FITSFiles.getint!(FITSFiles.BitReader(UInt8[0xff, 0xff, 0xff, 0xfe]), 4) == -2
        #  the Huffman codes of the 16 values are read as they are written
        for v in 0:15
            bytes = written(w -> FITSFiles.putbits!(w, FITSFiles.HUFFMANCODE[v + 1], FITSFiles.HUFFMANBITS[v + 1]))
            @test FITSFiles.gethuffman!(FITSFiles.BitReader(bytes)) == v
        end
        #  the number of reductions of the transform is the log2 of the larger side, rounded up
        @test [FITSFiles.hlog2(n) for n in (1, 2, 3, 4, 5, 8, 9, 100, 1024)] == [0, 1, 2, 2, 3, 3, 4, 7, 10]
        #  the coefficients are divided by the scale, rounded away from zero by half of it
        input = Int64[-7, -4, -3, -1, 0, 1, 3, 4, 7]
        digitized = FITSFiles.digitize!(copy(input), 4)
        @test digitized == Int64[-2, -1, -1, 0, 0, 0, 1, 1, 2]
        @test FITSFiles.digitize!(copy(input), 1) == input
        #  the shuffling of the elements is undone
        for n in 1:9
            v = Int64.(1:n)
            shuffled = copy(v)
            FITSFiles.shuffle!(shuffled, 0, n, 1, zeros(Int64, 5))
            @test sort(shuffled) == v
            FITSFiles.unshuffle!(shuffled, 0, n, 1, zeros(Int64, 5))
            @test shuffled == v
        end
    end
end

@testset "gzip-compressed files" begin
    using CodecZlib: GzipCompressor
    gzipped(bytes) = transcode(GzipCompressor, bytes)
    hdus = [HDU(Primary, Int16[1 2; 3 4]), HDU(Bintable, (a = collect(1:3), b = ["x", "y", "z"]))]
    buffer = IOBuffer(); write(buffer, hdus); raw = take!(buffer)

    #  the bytes of a gzip stream, of several streams, with bytes after them, and of none
    @test FITSFiles.gunzip(gzipped(raw)) == raw && FITSFiles.gunzip(gzipped(UInt8[])) == UInt8[]
    half = length(raw) ÷ 2
    two = vcat(gzipped(raw[1:half]), gzipped(raw[half + 1:end]))
    @test FITSFiles.gunzip(two) == raw && FITSFiles.gunzip(vcat(two, zeros(UInt8, 7))) == raw && FITSFiles.gunzip(view(two, :)) == raw
    big = rand(UInt8, 3_000_000)
    @test FITSFiles.gunzip(gzipped(big)) == big
    @testthrows ArgumentError "truncated" FITSFiles.gunzip(gzipped(raw)[1:end - 20])
    @testthrows ArgumentError "failed in zlib" FITSFiles.gunzip(UInt8[1, 2, 3, 4])
    damaged = gzipped(raw); damaged[end - 5] ⊻= 0xff
    @testthrows ArgumentError "failed in zlib" FITSFiles.gunzip(damaged)

    #  a file whose bytes are gzip-compressed is read by its content, and not by its name, from the file, and from a buffer, whatever the access
    mktempdir() do dir
        gz, plain = joinpath(dir, "image.fits.gz"), joinpath(dir, "image.fits")
        write(gz, gzipped(raw)); write(plain, gzipped(raw))
        for name in (gz, plain), access in (:lazy, :memory)
            read_ = fits(name; access)
            @test length(read_) == 2 && read_[1].data == Int16[1 2; 3 4] && read_[2].data == (a = [1, 2, 3], b = ["x", "y", "z"])
        end
        @test fits(open(gz)).|> FITSFiles.typeofhdu == [Primary, Bintable] && fits(IOBuffer(gzipped(raw))).|> FITSFiles.typeofhdu == [Primary, Bintable]
        @test fits(gz; checksum = true) isa Vector
        @testthrows ArgumentError "compressed (gzip)" fits(gz; access = :mapped)
        #  the file is written uncompressed, and is the same as the one that was read
        out = joinpath(dir, "out.fits")
        write(out, fits(gz))
        @test read(out) == raw
    end
end
