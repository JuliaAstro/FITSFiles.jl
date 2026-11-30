using FITSFiles: CompressionType, Rice, PLIO, HCompress, HCompressError, Gzip, NoCompression, encode, decode
const GzipDecompressor = FITSFiles.GzipDecompressor
const transcode = FITSFiles.transcode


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
        @test Gzip{Int32}() == Gzip{Int32}(false, 6) && Gzip{Int32}().level == 6 && !Gzip{Int32}().shuffle && Gzip{Float32}(; shuffle = true, level = 9) == Gzip{Float32}(true, 9)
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
        @test_throws ArgumentError("The level of the gzip compression is from 1 to 9, but it is 0.") Gzip{Int32}(false, 0)
        @test_throws ArgumentError("The level of the gzip compression is from 1 to 9, but it is 10.") Gzip{Int32}(; level = 10)
        @test_throws ArgumentError("The scale of the H-compress compression is not negative, but it is -1.") HCompress(-1, false)
        #  (each compression has the state of its own bit stream)
        @test HCompress().state !== HCompress().state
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
        #  the bytes of the algorithm, which are those of the first implementation of it
        rice(T, data; blocksize = 32) = Rice{T}(; blocksize, npix = length(data))
        data = Int32[10, 12, 11, 15, 15, 14, 100, 3]
        @test encode(rice(Int32, data; blocksize = 4), data) == UInt8[0x00, 0x00, 0x00, 0x0a, 0x14, 0x58, 0x47, 0x81, 0x04, 0xd8, 0x20, 0x80]
        @test encode(rice(Int16, 1:8; blocksize = 8), Int16[5, 6, 6, 7, 9, 9, 9, 8]) == UInt8[0x00, 0x05, 0x19, 0x90, 0xe8, 0x00]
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
        @test_throws Exception decode(Gzip{Int32}(), UInt8[0x00, 0x01, 0x02])
    end

    ####    PLIO    ####

    @testset "PLIO" begin
        mask = Int16[0, 0, 1, 1, 1, 0, 0, 5, 5, 5, 5, 0, 0, 0, 0, 3, 3, 0, 2, 2, 2, 2, 2, 0, 0, 1]
        plio(tile) = PLIO(; npix = length(tile))
        list = encode(plio(mask), mask)
        @test list == Int16[0, 7, -100, 20, 0, 0, 0, 2, 16387, 8196, 2, 16388, 12290, 4, 16386, 12289, 1, 16389, 12289, 20483]
        @test decode(plio(mask), list) == mask
        for values in (fill(Int16(4), 40), zeros(Int16, 33), Int16.(draw(200, 0, 9)), Int16.(draw(120, 0, 4095)), Int16.(draw(40, -5, 5)), Int16.(0:30), Int16[1], Int16[0, 1, 0])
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
        #  a value that is more than 4095 is not decoded as it was encoded, which is the algorithm of the first implementation, and is not corrected yet
        large = Int16.(draw(120, 0, 5000))
        @test_broken decode(plio(large), encode(plio(large), large)) == large
    end

    ####    H-compress    ####

    @testset "HCompress" begin
        image = Int32[1 2 3 4; 5 6 7 8; 9 10 11 12]
        bytes = encode(HCompress(), image)
        @test bytes == UInt8[0xdd, 0x99, 0x00, 0x00, 0x00, 0x03, 0x00, 0x00, 0x00, 0x04, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x58, 0x04, 0x04, 0x00,
            0xf2, 0xfd, 0x80, 0xff, 0x80, 0xff, 0x80, 0xfa, 0xff, 0x80, 0xff, 0x80, 0xff, 0x80, 0xff, 0x80, 0xff, 0x80, 0xfc, 0xff, 0x80, 0x00, 0x08, 0x00]
        decoded = decode(HCompress(), bytes)
        @test size(decoded) == size(image) && eltype(decoded) <: Integer
        #  the images of any size and scale are encoded and decoded to an image of the same size, and the compression is used again; the image is not the same as it was, which a
        #  lossless compression (scale 0) must give back, and a lossy one must have within the scale of the coefficients, but the first implementation does not (the errors are tens of
        #  the values), and it is not corrected yet
        compression = HCompress()
        for (nrows, ncols) in ((8, 8), (17, 13), (40, 40), (3, 4), (2, 2)), scale in (0, 1, 2, 5)
            original = reshape(Int32.(draw(nrows * ncols, -100, 500)), nrows, ncols)
            back = decode(compression, encode(HCompress(; scale), original))
            @test size(back) == size(original)
        end
        original = reshape(Int32.(draw(64, 0, 50)), 8, 8)
        @test_broken decode(HCompress(), encode(HCompress(), original)) == original
        #  (the state of each compression is its own, so the compressions that are made together do not share it)
        one, two = HCompress(), HCompress()
        @test encode(one, image) == encode(one, image) == encode(two, image) && one.state !== two.state
        #  the images and the bytes that cannot be encoded and decoded are an HCompressError
        @test_throws HCompressError encode(HCompress(), Int32[1, 2, 3, 4])
        @test_throws HCompressError encode(HCompress(), Int32[1 2 3 4])
        @test_throws HCompressError decode(HCompress(), UInt8[0x00, 0x01, 0x02])
        @test_throws HCompressError decode(HCompress(), UInt8[0xdd, 0x99])
        @test occursin("HCompressError", sprint(showerror, HCompressError("the message"))) && occursin("the message", sprint(showerror, HCompressError("the message")))
    end

    ####    the helpers of the bit stream, which have the state of it    ####

    @testset "bit stream" begin
        state = FITSFiles.BitState()
        #  writing: the integers in the byte order, the bytes, until there is no room, and the bits and the nybbles
        state.nchar, state.nmax = 0, 4
        out = zeros(UInt8, 4)
        FITSFiles.writeint!(state, out, 0x01020304)
        @test out == UInt8[0x01, 0x02, 0x03, 0x04]
        state.nchar, state.nmax = 0, 2
        out2 = zeros(UInt8, 2)
        FITSFiles.writeint!(state, out2, 0x1234, nbytes = 2)
        @test out2 == UInt8[0x12, 0x34]

        state.nchar, state.nmax = 0, 6
        out = zeros(UInt8, 6)
        @test FITSFiles.qwrite!(state, out, UInt8[0xAA, 0xBB]) == 2 && out[1:2] == UInt8[0xAA, 0xBB] && state.nchar == 2
        state.nmax = 5
        @test FITSFiles.qwrite!(state, out, UInt8[0xCC, 0xDD, 0xEE, 0xFF]) == 0 && out[3:6] == zeros(UInt8, 4)

        state.nchar, state.nmax = 0, 8
        out = zeros(UInt8, 8)
        FITSFiles.start_outputting_bits(state)
        @test state.buffer == 0 && state.togo == 8
        FITSFiles.output_nbits!(state, out, 0b101, 3)
        FITSFiles.output_nbits!(state, out, 0b10, 2)
        @test state.count == 5
        FITSFiles.done_outputting_bits!(state, out)
        @test state.nchar == 1 && out[1] == 0xB0

        state.nchar, state.nmax = 0, 8
        out = zeros(UInt8, 8)
        FITSFiles.start_outputting_bits(state)
        FITSFiles.output_nybble!(state, out, 0xA)
        @test state.count == 4
        FITSFiles.done_outputting_bits!(state, out)
        @test out[1] == 0xA0

        input = Int32[-3, -2, -1, 0, 1, 2, 3]
        digitized = copy(input)
        FITSFiles.digitize!(digitized, 2)
        @test digitized == map(x -> div(x, 2, RoundNearest), input)
        unchanged = Int32[4, 5, 6]
        FITSFiles.digitize!(unchanged, 1)
        @test unchanged == Int32[4, 5, 6]

        #  reading: the state is reset, the bits, the number of bits, the nybbles, the Huffman codes, the bytes, and the integers
        state.nchar, state.buffer, state.togo = 5, UInt64(0xAA), 3
        FITSFiles.start_inputing_bits(state)
        @test state.nchar == 5 && state.buffer == 0 && state.togo == 0
        state.nchar, state.buffer, state.togo = 2, UInt64(0x55), 4
        FITSFiles.skip_to_byte_boundary(state)
        @test state.togo == 0 && state.buffer == 0

        state.nchar = 0
        FITSFiles.start_inputing_bits(state)
        data = UInt8[0b10110010]
        @test [FITSFiles.input_bit!(state, data) for _ in 1:4] == [1, 0, 1, 1]
        state.nchar = 0
        FITSFiles.start_inputing_bits(state)
        data = UInt8[0b10110101]
        @test FITSFiles.input_nbits!(state, data, 3) == 0b101 && FITSFiles.input_nbits!(state, data, 2) == 0b10
        state.nchar = 0
        FITSFiles.start_inputing_bits(state)
        data = UInt8[0b11010011]
        @test FITSFiles.input_nybble!(state, data) == 0b1101 && FITSFiles.input_nybble!(state, data) == 0b0011
        state.nchar = 0
        FITSFiles.start_inputing_bits(state)
        @test FITSFiles.input_huffman!(state, UInt8[0b10000000]) == 3
        state.nchar = 0
        FITSFiles.start_inputing_bits(state)
        @test FITSFiles.input_huffman!(state, UInt8[0b00000000]) == 1
        state.nchar = 0
        FITSFiles.start_inputing_bits(state)
        data = UInt8[0x01, 0x02, 0x03, 0x04]
        @test FITSFiles.qread!(state, data, 2) == UInt8[0x01, 0x02] && FITSFiles.readint!(state, data, nbytes = 2) == 0x0304

        #  the smoothing of the detail coefficients
        array = Int32[0 0 0 0 0; 0 0 0 0 0; 0 0 1 0 0; 0 0 -8 0 0; 0 0 4 0 0]
        FITSFiles.hsmooth!(array, 8)
        @test array[4, 3] == -4
        flat = fill(Int32(1), 5, 5)
        original = copy(flat)
        FITSFiles.hsmooth!(flat, 1)
        @test flat == original
    end
end
