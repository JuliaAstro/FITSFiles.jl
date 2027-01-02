# Tile-compressed images (FITS Standard 4.0, Sect. 10.1). The files in test/data/compressed were written by the cfitsio library (generate.jl there), and each has the image that
# cfitsio itself gives back, NAME.expected.fits.

@testset "ZImage" begin
    using FITSFiles: Card, Rice, Gzip, PLIO, NoCompression
    #  a tile that fails raises its exception in the task of a thread, so with more than one thread it is the exception of the task, or of the tasks
    inloop = Union{ArgumentError, TaskFailedException, CompositeException}
    hdu_maxdiff(a, b) = maximum(abs(x - y) for (x, y) in zip(a, b) if !isnan(x) && !isnan(y))
    dir = joinpath(@__DIR__, "data", "compressed")
    compressed(name) = fits(joinpath(dir, name * ".fits"))[2]
    expected(name) = fits(joinpath(dir, name * ".expected.fits"))[1].data

    @testset "the random numbers of the dither (Appendix I)" begin
        #  the generator of Park and Miller with the seed 1: the numbers are those of the table, which zrandom makes again, and the 10000th seed is the check value of the minimal standard, 1043618065
        random = FITSFiles.zrandom()
        @test random == FITSFiles.ZRANDOM
        @test length(random) == 10000
        @test random[1] == Float32(16807 / 2147483647)
        @test random[end] == Float32(1043618065 / 2147483647)
        @test all(0 .< random .< 1)
    end

    @testset "lossless integers" begin
        for name in ("rice_int16", "rice_uint8", "rice_int32_3d", "gzip1_int32", "gzip2_int16", "plio_int16", "plio_uint16", "rice_int16_blank")
            hdu = compressed(name)
            @test hdu isa FITSFiles.HDU{FITSFiles.ZImage}
            want = expected(name)
            # a BLANK pixel is missing, and is the value of BLANK in the image that cfitsio gives back
            got = hdu.data
            @test coalesce.(got, get(hdu.cards, "BLANK", zero(eltype(want)))) == want
            @test nonmissingtype(eltype(got)) == eltype(want)
            @test count(ismissing, got) == (haskey(hdu.cards, "BLANK") ? count(==(hdu.cards["BLANK"]), want) : 0)
            @test size(hdu) == size(expected(name))
        end
    end

    @testset "floating point, quantized" begin
        # cfitsio gives the same values, bit for bit (it fuses a multiplication and an addition, which the read does too).
        for name in ("rice_float32_dither1", "rice_float32_nodither", "rice_float32_dither2", "rice_float64_dither1", "gzip1_float32", "gzip2_float64", "rice_float32_nan")
            @test isequal(compressed(name).data, expected(name))
        end
    end

    #  cfitsio has no FZQVALUE in the header, so the values are quantized by the default level when they are written again
    @testset "floating point, quantized, written again" begin
        for name in ("rice_float32_dither1", "rice_float64_dither1", "gzip1_float32", "hcompress_float32", "rice_float32_nan")
            source = fits(joinpath(dir, name * ".fits"))
            hdu = source[2]
            hdu.data[2] = 7
            path = joinpath(mktempdir(), "t.fits")
            write(path, [source[1], hdu])
            table = open(io -> (read(io, FITSFiles.HDU); read(io, FITSFiles.HDU; type = FITSFiles.Bintable)), path).data
            data = fits(path)[2].data
            defined = .!isnan.(hdu.data)
            @test isnan.(data) == isnan.(hdu.data)
            @test any(>(0), table.ZSCALE) && maximum(abs, data[defined] .- hdu.data[defined]) <= maximum(table.ZSCALE)
        end
    end

    @testset "floating point, not quantized" begin
        #  cfitsio says ZQUANTIZ = 'NONE', which is not a value of the standard (Sect. 10.2.1), so it is read with a warning for :fitsv4 only
        for name in ("gzip1_float32_lossless", "gzip2_float64_lossless")
            @test_logs (:warn, r"ZQUANTIZ is 'NONE'") match_mode = :any fits(joinpath(dir, name * ".fits"); standard = :fitsv4)
            hdu = @test_logs compressed(name)
            data = hdu.data
            @test isequal(data, expected(name)) && eltype(data) == eltype(expected(name))
            #  the file that is written from it has the same values
            path = joinpath(mktempdir(), "t.fits")
            Base.CoreLogging.with_logger(Base.CoreLogging.NullLogger()) do
                write(path, [fits(joinpath(dir, name * ".fits"))[1], hdu])
                again = fits(path)[2]
                @test isequal(again.data, data) && again.cards["ZQUANTIZ"] == "NONE"
            end
        end
    end

    #  the noise of a tile, which is the least of the three estimates that are not 0 (the noise is the scale of the quantization times the quantization level)
    function stdev(values, nx)
        noise2, noise3, noise5 = FITSFiles.floatnoise(values, nx)
        noise2 != 0 && noise2 < noise3 && (noise3 = noise2)
        noise5 != 0 && noise5 < noise3 && (noise3 = noise5)
        noise3
    end

    @testset "the quantization of cfitsio" begin
        #  the noises of fits_img_stats_float of cfitsio (2nd, 3rd, and 5th order) of images that have rows of 9 pixels or more, fewer, constant regions, and undefined pixels (NaN)
        wavy(n1, n2) = Float32[200 + 10sin(i / 5) * cos(j / 4) + 3sin(7i + 5j + 3i * j) for i in 1:n1, j in 1:n2]
        plateau(n1, n2) = Float32[round(Int, (100 + 30sin(i / 6) * cos(j / 5)) / 20) * 20 + (i % 7 == 0 ? 0.5 : 0) for i in 1:n1, j in 1:n2]
        holes = wavy(40, 30); holes[[3, 50, 51, 400]] .= NaN32; holes[5, :] .= NaN32
        for (image, nx, noises) in ((wavy(40, 30), 40, (2.669884558177948, 1.3053898611053467, 0.5019712081298828)),
                                    (wavy(9, 9), 9, (2.014492905621338, 0.5703680551589966, 0.04332508103027344)),
                                    (wavy(100, 3), 100, (2.523986910671997, 0.8300015666091919, 0.18004933505859375)),
                                    (wavy(7, 5), 7, (3.3871833315994264, 4.1095740142807005, 3.379726758862305)),
                                    (plateau(40, 30), 40, (20.705068525, 0.6052697, 3.5440959999999997)),
                                    (plateau(12, 4), 12, (0.52417895, 0.0, 0.5316144)),
                                    (holes, 40, (2.77161539413147, 1.327467760547638, 0.5323904281005859)))
            @test FITSFiles.floatnoise(vec(image), nx) == noises
        end
        #  fewer than 9 pixels have no noise, and a tile of one pixel, or with an infinite pixel, or whose noise is 0, is not quantized
        @test FITSFiles.floatnoise(Float32[5], 1) == (0, 0, 0) && FITSFiles.floatnoise(Float32[1, 3, NaN], 3) == (0, 0, 0)
        @test isnothing(FITSFiles.quantizetile(Float32[5], 1, 4, 1, 1, 1)) && isnothing(FITSFiles.quantizetile(fill(2.5f0, 20), 5, 4, 1, 1, 1))
        @test isnothing(FITSFiles.quantizetile(Float32[1, 2, Inf, 4, 5, 6, 7, 8, 9, 10], 10, 4, 1, 1, 1))
        #  a negative level is the scale itself, whatever the noise: the zero is the least value moved to a multiple of it, a range of more than 2^32 scales is not quantized, and a tile of NaN only has
        #  the range that cfitsio gives it (the greatest value is the least, which has the integers of the undefined pixels)
        for (values, nx) in ((wavy(40, 30), 40), (plateau(12, 4), 12), (fill(2.5f0, 20), 5), (Float32[1, 2, 3], 3))
            ints, scale, zero = FITSFiles.quantizetile(vec(values), nx, -0.25, 0, 1, 1)
            @test scale == 0.25 && zero == trunc(Int, Float64(minimum(values)) / 0.25 + 0.5) * 0.25
            @test maximum(abs, ints .* scale .+ zero .- vec(values)) <= 0.125
        end
        @test isnothing(FITSFiles.quantizetile(Float32[1, 2, 3, 4e9], 4, -0.25, 0, 1, 1)) && isnothing(FITSFiles.quantizetile(Float32[5], 1, -0.25, 0, 1, 1))
        ints, scale, zero = FITSFiles.quantizetile(fill(NaN32, 12), 4, -0.5, 1, 1, 1)
        @test all(==(FITSFiles.NULLVALUE), ints) && scale == 0.5 && zero == fma(-0.5, Float64(FITSFiles.NULLVALUE + 10), Float64(floatmax(Float32)))
        #  a tile of NaN only has the scale of a noise of 1, and the zero that puts its range above the integer of the undefined pixels
        ints, scale, zero = FITSFiles.quantizetile(fill(NaN32, 12), 4, 4, 1, 1, 1)
        @test all(==(FITSFiles.NULLVALUE), ints) && scale == 0.25 && zero == fma(-0.25, Float64(FITSFiles.NULLVALUE + 10), 0.0)
        #  the tiles of cfitsio are those of ours, for the integers, the scale, and the zero of every tile, and the tiles that are not quantized (gzip of level 1, and a scale of 0), with the keyword ZBLANK
        wavy3(n1, n2, n3 = 1) = Float32[200 + 10sin(i / 5) * cos(j / 4) + 3sin(7i + 5j + 11k) for i in 1:n1, j in 1:n2, k in 1:n3]
        big(A) = Int32[round(Int, A * sin(i / 5) * cos(j / 4) + 40sin(7i + 5j + 3i * j)) for i in 1:48, j in 1:32]
        nulls = wavy3(30, 20); nulls[3, 3] = NaN32; nulls[10, 7] = NaN32; nulls[1, 20] = NaN32; nulls[:, 16] .= NaN32
        wide = wavy3(30, 20); wide[5, 3] = 8f8; wide[7, 12] = 3f13
        infinite = wavy3(20, 20); infinite[:, 1:5] .= Inf32; infinite[1, 6] = -Inf32; infinite[2, 6] = Inf32; infinite[4, 12] = Inf32
        absolute = wavy3(30, 20); absolute[:, 1:5] .= NaN32; absolute[3, 8] = NaN32; absolute[7, 12] = 3f9
        rawtable(path) = open(io -> (read(io, FITSFiles.HDU); read(io, FITSFiles.HDU; type = FITSFiles.Bintable)), path).data
        #  (the byte of a gzip stream that says the operating system of its maker is that of zlib, 3 on Linux and 19 on macOS, so it is not compared)
        noos(tile) = length(tile) > 10 ? vcat(tile[1:9], 0x00, tile[11:end]) : tile
        columns(table) = (table.COMPRESSED_DATA, hasproperty(table, :GZIP_COMPRESSED_DATA) ? noos.(table.GZIP_COMPRESSED_DATA) : nothing,
            hasproperty(table, :ZSCALE) ? table.ZSCALE : nothing, hasproperty(table, :ZZERO) ? table.ZZERO : nothing)
        for (name, image, tile, quantize, dither) in (("rice_float32_dither1", wavy3(30, 20), (30, 5), 4, 1), ("rice_float32_nodither", wavy3(30, 20), (30, 5), 4, 0),
                ("rice_float32_dither2", map(x -> x > 205 ? 0.0f0 : x, wavy3(30, 20)), (30, 5), 4, 2), ("rice_float64_dither1", Float64.(wavy3(16, 12)), (16, 4), 8, 1),
                ("rice_float32_null", nulls, (30, 5), 4, 1), ("rice_float32_null_nodither", nulls, (30, 5), 2, 0),
                ("rice_float32_null_dither2", map(x -> x > 205 ? 0.0f0 : x, nulls), (15, 5), 4, 2), ("rice_float64_null", Float64.(nulls), (10, 4), 8, 1),
                ("rice_float32_3d", wavy3(12, 10, 6), (12, 5, 2), 4, 1), ("rice_float32_short_rows", wavy3(20, 12), (4, 3), 4, 1),
                ("rice_float32_tiny_tiles", wavy3(20, 12), (3, 2), 4, 1), ("rice_float32_range", wide, (30, 5), 4, 0),
                #  (a negative level is the absolute scale: the tiles are undefined, have undefined pixels, or have a range that is too wide for the step, which is not quantized)
                ("rice_float32_absolute", absolute, (30, 5), -0.25, 1),
                ("rice_float32_inf", infinite, (20, 5), -0.5, 1))
            reference = compressed(name)
            path = joinpath(mktempdir(), "q.fits")
            open(path, "w") do io
                write(io, FITSFiles.HDU(Int16[], missing))
                write(io, FITSFiles.HDU(FITSFiles.ZImage, image; tile, quantize, dither, seed = get(reference.cards, "ZDITHER0", 1)))
            end
            @test columns(rawtable(path)) == columns(rawtable(joinpath(dir, name * ".fits")))
            @test get(fits(path)[2].cards, "ZBLANK", nothing) == get(reference.cards, "ZBLANK", nothing)
            @test isequal(fits(path)[2].data, reference.data)
        end
        #  the H-compress of quantized values, whose integers are near those of the undefined pixels (the transform of cfitsio has 64 bits), and of the integers near the limits of 32 bits
        for (name, image, tile, compression, options) in (("hcompress_float32_null", nulls, (30, 10), FITSFiles.HCompress(), (; quantize = 4, dither = 1)),
                ("hcompress_float64_null_nodither", Float64.(nulls), (30, 10), FITSFiles.HCompress(), (; quantize = 8, dither = 0)),
                ("hcompress_float64_absolute", Float64.(absolute), (30, 5), FITSFiles.HCompress(), (; quantize = -0.01, dither = 0)),
                ("hcompress_int32_big", big(2^31 - 5000), (48, 32), FITSFiles.HCompress(), (;)), ("hcompress_int32_big_lossy", big(2^31 - 5000), (24, 16), FITSFiles.HCompress(; divisor = 1000), (;)))
            reference = compressed(name)
            path = joinpath(mktempdir(), "q.fits")
            open(path, "w") do io
                write(io, FITSFiles.HDU(Int16[], missing))
                write(io, FITSFiles.HDU(FITSFiles.ZImage, image; compression, tile, seed = get(reference.cards, "ZDITHER0", 1), options...))
            end
            @test columns(rawtable(path)) == columns(rawtable(joinpath(dir, name * ".fits")))
            @test isequal(fits(path)[2].data, reference.data)
            want = expected(name)
            @test isequal(reference.data, want)
        end
        #  a tile that has a gzip of level 1 and a scale of 0 is read without loss
        @test all(iszero, rawtable(joinpath(dir, "rice_float32_tiny_tiles.fits")).ZSCALE)
    end

    @testset "H-compress" begin
        #  the lossless and the lossy images, with the smoothing of the header, which are those that cfitsio gives back
        for name in ("hcompress_int32", "hcompress_int16_lossy", "hcompress_odd_lossy", "hcompress_smooth", "hcompress_odd_smooth", "hcompress_int32_big", "hcompress_int32_big_lossy")
            hdu = compressed(name)
            @test hdu.data == expected(name)
            @test eltype(hdu.data) == eltype(expected(name))
        end
        @test compressed("hcompress_smooth").cards["ZVAL2"] == 1 && compressed("hcompress_int32").cards["ZVAL2"] == 0
        #  the scale (a multiple of the noise of the tile) and the divisor (the factor itself, whose ZVAL1 is negative), whose bytes are those of cfitsio, tile by tile, and whose ZVAL1 is the scale
        noisy(T, n1, n2) = T[round(Int, 100 + 30sin(i / 4) * cos(j / 3) + 6sin(7i + 5j + 3i * j) + 3cos(11i - 13j)) for i in 1:n1, j in 1:n2]
        rawtiles(path) = open(io -> (read(io, FITSFiles.HDU); read(io, FITSFiles.HDU; type = FITSFiles.Bintable)), path).data.COMPRESSED_DATA
        for (name, image, tile, scale) in (("hcompress_noise_rel", noisy(Int16, 40, 30), (20, 15), 1.5), ("hcompress_noise_odd", noisy(Int32, 33, 21), (11, 7), 0.5), ("hcompress_noise_abs", noisy(Int16, 40, 30), (20, 15), -6))
            hdu = compressed(name)
            @test hdu.data == expected(name) && hdu.cards["ZVAL1"] == scale
            @test maximum(abs.(Int.(hdu.data) .- Int.(image))) > 0
            path = joinpath(mktempdir(), "h.fits")
            open(path, "w") do io
                write(io, FITSFiles.HDU(Int16[], missing))
                write(io, FITSFiles.HDU(FITSFiles.ZImage, image; compression = FITSFiles.HCompress(; (scale > 0 ? (; scale) : (; divisor = -scale))...), tile))
            end
            @test rawtiles(path) == rawtiles(joinpath(dir, name * ".fits"))
            again = fits(path)[2]
            @test again.data == hdu.data && again.cards["ZVAL1"] == scale
        end
        @test isequal(compressed("hcompress_float32").data, expected("hcompress_float32"))
    end

    ####    The HDU that is made from an image, and its write
    @testset "write" begin
        Z = FITSFiles.ZImage
        path = joinpath(mktempdir(), "z.fits")
        #  the compressed image is written after a primary HDU that has no data, and read from the file
        function roundtrip(image, cards = missing; kwds...)
            hdu = FITSFiles.HDU(Z, image, cards; kwds...)
            open(path, "w") do io
                write(io, FITSFiles.HDU(Int16[], missing))
                write(io, hdu)
            end
            hdus = fits(path)
            @test hdus[2] isa FITSFiles.HDU{Z}
            hdus[2]
        end
        smooth(T, n1, n2) = T[round(Int, 100 + 30sin(i / 4) * cos(j / 3)) for i in 1:n1, j in 1:n2]
        smooth(T, n1, n2, n3) = T[round(Int, 100 + 30sin(i / 4) * cos(j / 3) + k) for i in 1:n1, j in 1:n2, k in 1:n3]
        noise(T, n1, n2) = T[200 + 10sin(i / 5) * cos(j / 4) + 3sin(7i + 5j) for i in 1:n1, j in 1:n2]

        @testset "integers are written without loss" begin
            image = smooth(Int16, 20, 10)
            for compression in (Rice{Int32}(; npix = 1), Rice{Int16}(; blocksize = 16, npix = 1), Gzip{Int16}(), Gzip{Int16}(; shuffle = true), PLIO(; npix = 1))
                for tile in (nothing, (10, 2), (7, 4), (20, 10))
                    image2 = image
                    hdu = roundtrip(image2; compression, tile)
                    @test hdu.data == image2
                    @test size(hdu) == size(image2)
                end
            end
            for image in (smooth(UInt8, 17, 9), smooth(Int32, 12, 8, 3), smooth(Int64, 9, 5), UInt16.(smooth(Int16, 15, 6) .+ 40000), Int8.(smooth(Int16, 9, 5) .- 100),
                    smooth(Int16, 13, 1))
                compression = sizeof(eltype(image)) > 4 ? Gzip{eltype(image)}() : Rice{Int32}(; npix = 1)
                hdu = roundtrip(image; compression, tile = (6, 3, 2)[1:ndims(image)])
                @test hdu.data == image
                @test eltype(hdu.data) == eltype(image)
            end
        end

        @testset "PLIO values of up to 2^24" begin
            #  the values that are more than 4095 and 32767, which cfitsio reads as they are written
            #  (the unsigned 16-bit integers are stored with an offset of 32768, which cfitsio makes positive for PLIO)
            for T in (Int16, Int32, UInt8, Int64, UInt16), n in (7, 50)
                top = T == Int16 ? 32767 : T == UInt8 ? 255 : T == UInt16 ? 65535 : 2^24
                image = T.(mod.([(i * 7919 + j * 104729) * (i + j) for i in 1:n, j in 1:n], top + 1) .* (mod.([i + 2j for i in 1:n, j in 1:n], 3) .== 0))
                hdu = roundtrip(image; compression = PLIO(; npix = 1), tile = (n, 3))
                @test hdu.data == image && eltype(hdu.data) == T
            end
        end

        @testset "PLIO of unsigned 16-bit integers is that of cfitsio" begin
            image = expected("plio_uint16")
            @test eltype(image) == UInt16 && maximum(image) > 32767
            path = joinpath(mktempdir(), "p.fits")
            open(path, "w") do io
                write(io, FITSFiles.HDU(Int16[], missing))
                write(io, FITSFiles.HDU(FITSFiles.ZImage, image; compression = PLIO(; npix = 1), tile = (40, 3)))
            end
            raw(file) = open(io -> (read(io, FITSFiles.HDU); read(io, FITSFiles.HDU; type = FITSFiles.Bintable)), file).data.COMPRESSED_DATA
            @test raw(path) == raw(joinpath(dir, "plio_uint16.fits"))
            @test fits(path)[2].data == image
            #  the undefined pixels are kept (cfitsio does not see them: it compares BLANK with the raised integers)
            holes = convert(Matrix{Union{Missing, UInt16}}, max.(image, UInt16(1))); holes[3, 2] = missing; holes[40, 12] = missing
            got = roundtrip(holes, Card{<:Any}[Card("BLANK", -32768)]; compression = PLIO(; npix = 1), tile = (40, 3)).data
            @test isequal(got, holes) && count(ismissing, got) == 2
        end

        @testset "the keywords of the structure of the image are kept (Sect. 10.1.1)" begin
            Primary, Image = FITSFiles.Primary, FITSFiles.Image
            image = smooth(Int16, 20, 10)
            #  the primary array: SIMPLE, EXTEND, and the checksums are ZSIMPLE, ZEXTEND, ZHECKSUM, and ZDATASUM with their comments, and are the same cards when the HDU is restored
            original = FITSFiles.HDU(Primary, image, Card{<:Any}[Card("EXTEND", true, "may have extensions"), Card("OBJECT", "m31", "the target"), Card("CHECKSUM", "AAAAAAAAAAAAAAAA", "its checksum"),
                Card("DATASUM", "123", "its datasum")])
            hdu = roundtrip(FITSFiles.HDU(Z, original; tile = (20, 2)).data, FITSFiles.HDU(Z, original).cards; tile = (20, 2))
            @test hdu.cards["ZSIMPLE"] === true && hdu.cards["ZEXTEND"] === true && hdu.cards["ZHECKSUM"] == "AAAAAAAAAAAAAAAA" && hdu.cards["ZDATASUM"] == "123"
            @test only(card.comment for card in hdu.cards if card.key == "ZEXTEND") == "may have extensions"
            @test hdu.cards["XTENSION"] == "BINTABLE" && !any(key -> haskey(hdu.cards, key), ("SIMPLE", "EXTEND", "CHECKSUM", "DATASUM", "BLOCKED", "ZTENSION"))
            back = FITSFiles.HDU(hdu)
            @test back isa FITSFiles.HDU{Primary} && back.data == image
            @test length(back.cards) == length(original.cards) && all(a == b for (a, b) in zip(back.cards, original.cards))
            #  the image extension: XTENSION, PCOUNT, and GCOUNT
            original = FITSFiles.HDU(Image, image, Card{<:Any}[Card("OBJECT", "ngc1", "the target")])
            hdu = roundtrip(original.data, FITSFiles.HDU(Z, original).cards)
            @test hdu.cards["ZTENSION"] == "IMAGE" && hdu.cards["ZPCOUNT"] == 0 && hdu.cards["ZGCOUNT"] == 1 && !haskey(hdu.cards, "ZSIMPLE") && hdu.cards["XTENSION"] == "BINTABLE" && hdu.cards["PCOUNT"] > 0
            back = FITSFiles.HDU(hdu)
            @test back isa FITSFiles.HDU{Image} && back.data == image && all(a == b for (a, b) in zip(back.cards, original.cards)) && length(back.cards) == length(original.cards)
            #  the type of the HDU is that of the keywords that it has, unless it is given
            @test FITSFiles.HDU(Primary, hdu) isa FITSFiles.HDU{Primary} && !haskey(FITSFiles.HDU(Primary, hdu).cards, "XTENSION") && FITSFiles.HDU(Primary, hdu).cards["SIMPLE"] === true
            @test FITSFiles.HDU(Image, roundtrip(image)).cards["PCOUNT"] == 0 && FITSFiles.HDU(roundtrip(image)) isa FITSFiles.HDU{Image}
            #  the cards that are given with an array are those of the original image too, and the HDU of an image of no pixels, or with a scale
            hdu = FITSFiles.HDU(Z, image, Card{<:Any}[Card("SIMPLE", true), Card("EXTEND", true), Card("BITPIX", 16)])
            @test hdu.cards["ZSIMPLE"] === true && hdu.cards["ZEXTEND"] === true && !haskey(hdu.cards, "SIMPLE") && hdu.cards["XTENSION"] == "BINTABLE"
            unsigned = UInt16.(image .+ 40000)
            back = FITSFiles.HDU(roundtrip(FITSFiles.HDU(Image, unsigned).data, FITSFiles.HDU(Z, FITSFiles.HDU(Image, unsigned)).cards))
            @test back.data == unsigned && back.cards["BZERO"] == 32768
            #  the cards of the compressed image that was read have them when it is compressed again
            read_hdu = roundtrip(image, FITSFiles.HDU(Z, FITSFiles.HDU(Primary, image, Card{<:Any}[Card("EXTEND", true)])).cards)
            again = FITSFiles.HDU{Z}(read_hdu.cards, read_hdu.data, nothing)
            open(path, "w") do io
                write(io, FITSFiles.HDU(Int16[], missing))
                write(io, again)
            end
            @test fits(path)[2].cards["ZSIMPLE"] === true && fits(path)[2].cards["ZEXTEND"] === true && FITSFiles.HDU(fits(path)[2]).data == image
            @test_throws ArgumentError FITSFiles.HDU(Z, FITSFiles.HDU(Primary))
            #  the files of cfitsio (ZSIMPLE) are the primary array that was compressed
            for name in ("rice_int16", "gzip1_int32", "hcompress_int32")
                restored = FITSFiles.HDU(compressed(name))
                @test restored isa FITSFiles.HDU{Primary} && restored.cards["SIMPLE"] === true && restored.data == expected(name) && !haskey(restored.cards, "ZIMAGE")
            end
        end

        @testset "the keywords of the compression" begin
            hdu = FITSFiles.HDU(Z, smooth(Int16, 20, 10); compression = Rice{Int16}(; blocksize = 16, npix = 1), tile = (10, 2))
            @test hdu.cards["ZIMAGE"] === true && hdu.cards["ZBITPIX"] == 16 && hdu.cards["ZNAXIS"] == 2
            @test (hdu.cards["ZNAXIS1"], hdu.cards["ZNAXIS2"], hdu.cards["ZTILE1"], hdu.cards["ZTILE2"]) == (20, 10, 10, 2)
            @test hdu.cards["ZCMPTYPE"] == "RICE_1" && hdu.cards["ZNAME1"] == "BLOCKSIZE" && hdu.cards["ZVAL1"] == 16 && hdu.cards["ZNAME2"] == "BYTEPIX" && hdu.cards["ZVAL2"] == 2
            @test hdu.cards["NAXIS2"] == 2 * 5 && hdu.data == smooth(Int16, 20, 10)
            @test FITSFiles.HDU(Z, smooth(Int16, 20, 10); compression = Gzip{Int16}(; shuffle = true)).cards["ZCMPTYPE"] == "GZIP_2"
            #  the tile is the first axis whole and one of the others, by default
            @test FITSFiles.HDU(Z, smooth(Int16, 20, 10)).cards["ZTILE2"] == 1 && FITSFiles.HDU(Z, smooth(Int16, 20, 10)).cards["ZTILE1"] == 20
            #  the cards that are given are kept, and those of the compression are not given
            hdu = FITSFiles.HDU(Z, smooth(Int16, 20, 10), Card{<:Any}[Card("OBJECT", "m31"), Card("ZCMPTYPE", "GZIP_1")])
            @test hdu.cards["OBJECT"] == "m31" && hdu.cards["ZCMPTYPE"] == "RICE_1"
            hdu = roundtrip(smooth(Int16, 20, 10))
            @test hdu.cards["ZCMPTYPE"] == "RICE_1" && hdu.cards["PCOUNT"] > 0
        end

        @testset "undefined values and the scale" begin
            image = Union{Missing, Int16}[(i + j) % 7 == 0 ? missing : 100 + 3i - j for i in 1:16, j in 1:8]
            hdu = roundtrip(image, Card{<:Any}[Card("BLANK", -32768)]; tile = (16, 2))
            @test isequal(hdu.data, image)
            @test hdu.cards["BLANK"] == -32768
            values = Float64[1.5i + j for i in 1:8, j in 1:4]
            hdu = roundtrip(FITSFiles.ScaledArray(values, 0.5, 10.0); compression = Gzip{Float64}(), quantize = nothing)
            @test hdu.cards["BSCALE"] == 0.5 && hdu.cards["BZERO"] == 10.0
        end

        @testset "the level of gzip is that of the compression of the HDU" begin
            #  the bytes of the tiles of a column of the table of the file that is written
            tiles(column) = open(path) do io
                read(io, FITSFiles.HDU)
                read(io, FITSFiles.HDU; type = FITSFiles.Bintable).data[column]
            end
            image = Int32[i * j % 101 + i for i in 1:300, j in 1:4]
            for (level, shuffle) in ((1, false), (9, false), (9, true))
                gzip = Gzip{Int32}(; shuffle, level)
                hdu = roundtrip(image; compression = gzip)
                @test hdu.data == image && isnothing(hdu.compression)
                @test tiles(:COMPRESSED_DATA) == [FITSFiles.encode(gzip, image[:, j]) for j in 1:4]
            end
            #  the level is that of the tiles that cannot be quantized too
            image = noise(Float32, 300, 2); image[5, 2] = Inf
            roundtrip(image; compression = Gzip{Float32}(; level = 9))
            @test tiles(:GZIP_COMPRESSED_DATA)[2] == FITSFiles.encode(Gzip{Float32}(; level = 9), image[:, 2])
            #  another HDU that is made of this one has it
            @test FITSFiles.HDU(Z, image; compression = Gzip{Float32}(; level = 9)).compression.level == 9
        end

        @testset "floating-point values are quantized" begin
            for T in (Float32, Float64), dither in (0, 1, 2)
                image = noise(T, 30, 12)
                hdu = roundtrip(image; tile = (30, 3), dither, quantize = 8)
                got = hdu.data
                @test eltype(got) == T && size(got) == size(image)
                #  the error is at most half the scale, which is the noise in units of 1/8
                limit = maximum(stdev(vec(image[:, j:j + 2]), 30) for j in 1:3:12) / 8 / 2
                @test maximum(abs.(got .- image)) <= limit * (1 + 8eps(T)) + 4eps(T) * 213
                @test hdu.cards["ZQUANTIZ"] == ("NO_DITHER", "SUBTRACTIVE_DITHER_1", "SUBTRACTIVE_DITHER_2")[dither + 1]
                @test hdu.cards["FZQVALUE"] == 8
            end
            #  the undefined values, and the zeros of the second dither, are as they were
            image = noise(Float32, 30, 12)
            image[3, 3] = NaN; image[10, 7] = NaN; image[image .> 205] .= 0
            for dither in (1, 2)
                got = roundtrip(image; tile = (30, 4), dither).data
                @test isequal(isnan.(got), isnan.(image))
                dither == 2 && @test got[image .== 0] == zeros(Float32, count(image .== 0))
                @test hdu_maxdiff(got, image) < 1
            end
            #  a tile that cannot be quantized, or is not, is compressed without loss
            image = noise(Float32, 30, 12); image[2, 2] = Inf; image[:, 7] .= 3.5f0
            got = roundtrip(image; tile = (30, 1)).data
            @test got[:, 7] == image[:, 7] && isinf(got[2, 2]) && got[:, 2] == image[:, 2]
            @test roundtrip(noise(Float64, 30, 12); compression = Gzip{Float64}(), quantize = nothing).data == noise(Float64, 30, 12)
            #  a level of 0 is no quantization, as in cfitsio, and a negative level is a step of its absolute value
            @test roundtrip(noise(Float64, 30, 12); compression = Gzip{Float64}(), quantize = 0).data == noise(Float64, 30, 12)
            @test_throws ArgumentError FITSFiles.HDU(Z, noise(Float32, 9, 5); compression = Rice{Int32}(; npix = 1), quantize = 0)
            for (compression, tolerance) in ((Rice{Int32}(; npix = 1), 0.05), (FITSFiles.HCompress(), 0.05))
                hdu = roundtrip(noise(Float64, 30, 12); compression, quantize = -0.1)
                @test hdu.cards["FZQVALUE"] == -0.1
                @test maximum(abs, hdu.data .- noise(Float64, 30, 12)) <= tolerance + 1e-12
            end
            #  a step that is tiny beside the values, whose multiple is not an integer that fits
            @test roundtrip(fill(1.0f0, 100); quantize = -1e-20).data == fill(1.0f0, 100)
            #  tiles whose scale or zero is not finite, or whose integers do not fit, are compressed without loss
            big = floatmax(Float64)
            for (image, options) in ((repeat([1.0, big, big, big], 15), (; dither = 0)), (noise(Float32, 30, 2), (; quantize = -1e40)),
                    ([i == 2 ? NaN : big for i in 1:60], (; quantize = -1e300)), (Float32[i == 2 ? NaN : 5 for i in 1:60], (; quantize = -1e-20)))
                @test isequal(roundtrip(image; options...).data, image)
            end
            #  the middle of a range of values near the greatest of their type
            image = Float32[isodd(i) ? 3f38 : 3.2f38 for i in 1:60]
            @test roundtrip(image; quantize = -6.5e27, dither = 0).data == image
            @test hdu_maxdiff(roundtrip(noise(Float32, 30, 12); compression = Gzip{Int32}()).data, noise(Float32, 30, 12)) < 1
        end

        @testset "H-compress" begin
            #  the tile that cfitsio makes for an image whose tile is not given: its rows are 16 or so, or all of them if there are 30 or fewer (checked for 4 to 140 rows)
            for (rows, height) in ((4, 4), (30, 30), (31, 16), (33, 24), (49, 20), (65, 24), (97, 20), (100, 16))
                @test FITSFiles.hcompresstile((16, rows)) == (16, height)
                @test FITSFiles.HDU(Z, smooth(Int16, 16, rows); compression = FITSFiles.HCompress()).cards["ZTILE2"] == height
            end
            @test FITSFiles.hcompresstile((16, 40, 3)) == (16, 16, 1)
            #  the tiles are the images of two dimensions, which are written without loss with the scale 0, and with a loss of at most the scale of the coefficients otherwise
            #  (the last tile of an axis has 4 pixels or more, as cfitsio has it)
            for (image, tile) in ((smooth(Int16, 20, 10), (8, 5)), (smooth(Int32, 17, 9), (9, 9)), (smooth(UInt8, 13, 7), (13, 7)), (smooth(Int32, 12, 8, 3), (6, 4, 1)), (smooth(Int16, 33, 5), (33, 5)))
                hdu = roundtrip(image; compression = FITSFiles.HCompress(), tile)
                @test hdu.data == image && eltype(hdu.data) == eltype(image)
                @test hdu.cards["ZCMPTYPE"] == "HCOMPRESS_1" && hdu.cards["ZNAME1"] == "SCALE" && hdu.cards["ZVAL1"] == 0.0 && hdu.cards["ZNAME2"] == "SMOOTH" && hdu.cards["ZVAL2"] == 0
            end
            image = smooth(Int32, 40, 30)
            #  (the divisor is the factor of the coefficients itself, and the scale is a multiple of the noise of each tile)
            for scale in (2, 4, 8), smoothing in (false, true)
                hdu = roundtrip(image; compression = FITSFiles.HCompress(; divisor = scale, smooth = smoothing), tile = (20, 15))
                @test hdu.cards["ZVAL1"] == -scale && hdu.cards["ZVAL2"] == Int(smoothing)
                @test maximum(abs.(hdu.data .- image)) <= 2scale
            end
            #  the scale of an HDU that is read is not rounded when its data are compressed again (ZVAL1 is 1.5), and the undefined pixels are not part of the noise of the scale of the noise, and the mask keeps them
            noisy(T, n1, n2) = T[round(Int, 100 + 30sin(i / 4) * cos(j / 3) + 6sin(7i + 5j + 3i * j) + 3cos(11i - 13j)) for i in 1:n1, j in 1:n2]
            read_hdu = compressed("hcompress_noise_rel")
            buffer = IOBuffer(); write(buffer, FITSFiles.HDU(Int16[], missing)); write(buffer, FITSFiles.HDU{Z}(read_hdu.cards, read_hdu.data, nothing)); write(path, take!(buffer))
            again = fits(path)[2]
            @test again.cards["ZVAL1"] == 1.5 && again.cards["ZCMPTYPE"] == "HCOMPRESS_1" && maximum(abs.(Int.(again.data) .- Int.(read_hdu.data))) <= 20
            holes = Union{Missing, Int16}[(i + 2j) % 11 == 0 ? missing : noisy(Int16, 40, 30)[i, j] for i in 1:40, j in 1:30]
            got = roundtrip(holes, Card{<:Any}[Card("BLANK", -32768)]; compression = FITSFiles.HCompress(; scale = 1.5), tile = (20, 15))
            @test isequal(ismissing.(got.data), ismissing.(holes)) && got.cards["ZVAL1"] == 1.5
            @test maximum(abs(Int(a) - Int(b)) for (a, b) in zip(got.data, holes) if !ismissing(a)) <= 30
            #  and without the mask the pixels of BLANK are not counted for the noise either (they are changed by the loss, as before)
            got = roundtrip(holes, Card{<:Any}[Card("BLANK", -32768)]; compression = FITSFiles.HCompress(; scale = 1.5), tile = (20, 15), mask = nothing)
            @test got.cards["ZVAL1"] == 1.5 && !haskey(got.cards, "ZMASKCMP")
            #  the quantized values of a floating-point image are the integers
            @test hdu_maxdiff(roundtrip(noise(Float32, 30, 10); compression = FITSFiles.HCompress(), tile = (30, 10)).data, noise(Float32, 30, 10)) < 1
            #  and with a scale of the noise of the quantized values, whose noise is 4 times the quantum
            quantized = roundtrip(noise(Float32, 30, 10); compression = FITSFiles.HCompress(; scale = 1), tile = (30, 10))
            @test hdu_maxdiff(quantized.data, noise(Float32, 30, 10)) < 20 && quantized.cards["ZVAL1"] == 1.0
        end

        @testset "dither of a large tile, and a small one" begin
            #  the random numbers of the dither are 10000, and are started again after them, so a tile of more than that has them twice
            image = Float32[200 + 10sin(i / 50) + 3sin(7i) for i in 1:25000]
            @test hdu_maxdiff(roundtrip(image; tile = (25000,)).data, image) < 1
            @test FITSFiles.ditherrandoms(25000, 1, 1)[1:3] == FITSFiles.ditherrandoms(25000, 1, 1)[1:3]
            #  the values of a tile of fewer than 9 pixels have no noise, and are not quantized
            @test roundtrip(Float32[1, 2, 4, 8, 16, 32]; tile = (3,)).data == Float32[1, 2, 4, 8, 16, 32]
        end

        @testset "tiles that are not compressed, and an HDU of no tiles" begin
            #  tiles that are the bytes of their values (NOCOMPRESS), or are in other columns of the table (Sect. 10.1.3)
            image = smooth(Int16, 6, 4)
            cards = Card{<:Any}[Card("ZIMAGE", true), Card("ZBITPIX", 16), Card("ZNAXIS", 2), Card("ZNAXIS1", 6), Card("ZNAXIS2", 4), Card("ZTILE1", 6), Card("ZTILE2", 1),
                Card("ZCMPTYPE", "NOCOMPRESS")]
            tiles = [vec(image[:, j]) for j in 1:4]
            function written(columns, cards)
                open(path, "w") do io
                    write(io, FITSFiles.HDU(Int16[], missing))
                    write(io, FITSFiles.HDU(FITSFiles.Bintable, columns, cards; variable = (; (key => "P" for key in keys(columns) if key ∉ (:ZSCALE, :ZZERO))...)))
                end
                fits(path)[2]
            end
            hdu = written((COMPRESSED_DATA = [FITSFiles.encode(NoCompression{Int16}(), tile) for tile in tiles],), cards)
            @test hdu isa FITSFiles.HDU{Z} && hdu.data == image
            #  (there is no file of cfitsio for them, which cannot write them: the tiles of every type, and the integers of quantized floating-point values)
            for T in (UInt8, Int16, Int32, Int64, Float32, Float64)
                values = T <: Integer ? smooth(T, 6, 4) : noise(T, 6, 4)
                typed = Card{<:Any}[Card("ZIMAGE", true), Card("ZBITPIX", FITSFiles.TYPE2BITS[T]), Card("ZNAXIS", 2), Card("ZNAXIS1", 6), Card("ZNAXIS2", 4), Card("ZTILE1", 6), Card("ZTILE2", 1),
                    Card("ZCMPTYPE", "NOCOMPRESS")]
                hdu = written((COMPRESSED_DATA = [FITSFiles.encode(NoCompression{T}(), vec(values[:, j])) for j in 1:4],), typed)
                @test hdu.data == values && eltype(hdu.data) == T
            end
            integers = Int32[10i + j for i in 1:6, j in 1:4]
            hdu = written((COMPRESSED_DATA = [FITSFiles.encode(NoCompression{Int32}(), vec(integers[:, j])) for j in 1:4], ZSCALE = fill(0.5, 4), ZZERO = fill(100.0, 4)),
                Card{<:Any}[cards[1], Card("ZBITPIX", -32), cards[3:7]..., Card("ZCMPTYPE", "NOCOMPRESS"), Card("ZQUANTIZ", "NO_DITHER")])
            @test hdu.data == Float32.(0.5 .* integers .+ 100)
            cards[end] = Card("ZCMPTYPE", "RICE_1")
            append!(cards, Card{<:Any}[Card("ZNAME1", "BLOCKSIZE"), Card("ZVAL1", 32), Card("ZNAME2", "BYTEPIX"), Card("ZVAL2", 2)])
            hdu = written((COMPRESSED_DATA = [UInt8[] for _ in 1:4], UNCOMPRESSED_DATA = tiles), cards)
            @test hdu.data == image
            hdu = written((COMPRESSED_DATA = [UInt8[] for _ in 1:4], GZIP_COMPRESSED_DATA = [FITSFiles.encode(Gzip{Int16}(), tile) for tile in tiles]), cards)
            @test hdu.data == image
            #  a tile of another column that does not have the number of pixels of the tile is an error
            short = [tile[1:5] for tile in tiles]
            for columns in ((UNCOMPRESSED_DATA = short,), (GZIP_COMPRESSED_DATA = [FITSFiles.encode(Gzip{Int16}(), tile) for tile in short],))
                hdu = written(merge((COMPRESSED_DATA = [UInt8[] for _ in 1:4],), columns), cards)
                @testthrows inloop "has 5 values, but its size is 6×1" hdu.data
            end
            hdu = written((COMPRESSED_DATA = [UInt8[] for _ in 1:4], OTHER = tiles), cards)
            @test_throws inloop hdu.data
            #  an HDU that is made from its cards has an image of zeros
            hdu = FITSFiles.HDU(Z, image)
            made = FITSFiles.HDU(hdu.cards)
            @test made isa FITSFiles.HDU{Z} && made.data == zeros(Int16, 6, 4)
            #  an image of no pixels has no tiles. Its ZNAXISn are not positive (Sect. 10.1.1), so it is made and read with a warning, and written only if strict is false
            zero = (:warn, r"ZNAXIS1 is 0, but the sizes of the axes of a compressed image are positive")
            empty = @test_logs zero FITSFiles.HDU(Z, zeros(Int16, 0, 3))
            @test_throws ArgumentError write(IOBuffer(), [FITSFiles.HDU(Int16[], missing), empty])
            io = IOBuffer()
            @test_logs zero match_mode = :any write(io, [FITSFiles.HDU(Int16[], missing), empty]; strict = false)
            @test length(io.data[1:io.size]) % 2880 == 0
            bytes = take!(io)
            #  (CFITSIO does not open it, since it has no rows of tiles)
            @test_throws "whose ZNAXIS1 is 0 and whose ZTILE1 is 1" fits(IOBuffer(copy(bytes)))
            back = (@test_logs zero match_mode = :any fits(IOBuffer(copy(bytes)); standard = :fitsv4))[2]
            @test size(back) == (0, 3) && ismissing(getfield(back, :data))
            @test FITSFiles.HDU(back).data == zeros(Int16, 0, 3)
            @test_throws ArgumentError write(IOBuffer(), [FITSFiles.HDU(Int16[], missing), back])
            #  with strict = false, the HDU that was read is written as it was
            write(io, [FITSFiles.HDU(Int16[], missing), back]; strict = false)
            @test take!(io) == bytes
        end

        @testset "tiles that are not compressed are written as their bytes (NOCOMPRESS)" begin
            for T in (UInt8, Int16, UInt16, Int32, Int64, Float32, Float64)
                image = T <: AbstractFloat ? noise(T, 20, 10) : smooth(T, 20, 10)
                hdu = roundtrip(image; compression = NoCompression{T}(), tile = (8, 4))
                @test hdu.data == image && eltype(hdu.data) == T && hdu.cards["ZCMPTYPE"] == "NOCOMPRESS"
                #  (the values are not quantized unless a level is given)
                @test !haskey(hdu.cards, "ZQUANTIZ") && hdu.cards["TFORM1"][1:3] == "1PB" && hdu.cards["PCOUNT"] == sizeof(T) * length(image)
                @test FITSFiles.HDU(hdu).data == image
            end
            #  quantized values are those of the other algorithms
            image = noise(Float32, 20, 10)
            image[3] = NaN
            hdu = roundtrip(image; compression = NoCompression{Int32}(), quantize = 4)
            @test hdu.cards["ZQUANTIZ"] == "SUBTRACTIVE_DITHER_1"
            @test isequal(hdu.data, roundtrip(image; compression = Gzip{Float32}(), quantize = 4).data)
            #  and the compressed image that was read is written again when its data are changed
            hdu = roundtrip(smooth(Int16, 20, 10); compression = NoCompression{Int16}())
            hdu.data[2] = 7
            path2 = joinpath(mktempdir(), "t.fits")
            write(path2, [FITSFiles.HDU(Int16[], missing), hdu])
            @test fits(path2)[2].data == hdu.data && fits(path2)[2].cards["ZCMPTYPE"] == "NOCOMPRESS"
        end

        @testset "what is not written" begin
            image = smooth(Int16, 20, 10)
            #  the tiles of H-compress are of two dimensions, and of integers
            @test_throws ArgumentError FITSFiles.HDU(Z, smooth(Int32, 8, 6, 4); compression = FITSFiles.HCompress(), tile = (8, 6, 2))
            @test_throws ArgumentError FITSFiles.HDU(Z, noise(Float32, 9, 5); compression = FITSFiles.HCompress(), quantize = nothing)
            @test_throws ArgumentError FITSFiles.HDU(Z, smooth(Int64, 9, 5); compression = FITSFiles.HCompress())
            #  (the tiles of H-compress are of two dimensions of 4 pixels or more, and the last tile of an axis too, as cfitsio has it; it makes the tile of an image that it does not say)
            for (shape, tile) in (((20,), (20,)), ((20, 3), (20, 3)), ((20, 10), (3, 10)), ((20, 10), (20, 2)), ((13, 13), (4, 4)), ((17, 9), (7, 9)))
                @test_throws ArgumentError FITSFiles.HDU(Z, zeros(Int16, shape...); compression = FITSFiles.HCompress(), tile)
            end
            @test_throws r"use the size 9" FITSFiles.HDU(Z, zeros(Int16, 17, 9); compression = FITSFiles.HCompress(), tile = (7, 9))
            @test_throws r"use another size" FITSFiles.HDU(Z, zeros(Int16, 13, 9); compression = FITSFiles.HCompress(), tile = (4, 9))
            @test_throws ArgumentError FITSFiles.HDU(Z, smooth(Int64, 9, 5); compression = Rice{Int64}(; npix = 1))
            @test_throws ArgumentError FITSFiles.HDU(Z, smooth(Int32, 9, 5); compression = Rice{Int16}(; npix = 1))
            @test_throws ArgumentError FITSFiles.HDU(Z, noise(Float32, 9, 5); compression = Rice{Int16}(; npix = 1))
            @test_throws ArgumentError FITSFiles.HDU(Z, noise(Float32, 9, 5); compression = Rice{Int32}(; npix = 1), quantize = nothing)
            @test_throws ArgumentError FITSFiles.HDU(Z, noise(Float32, 9, 5); compression = PLIO(; npix = 1))
            @test_throws ArgumentError FITSFiles.HDU(Z, image; tile = (1, 2, 3))
            @test_throws ArgumentError FITSFiles.HDU(Z, image; tile = (0, 2))
            @test_throws ArgumentError FITSFiles.HDU(Z, noise(Float32, 9, 5); quantize = NaN)
            @test_throws ArgumentError FITSFiles.HDU(Z, noise(Float32, 9, 5); quantize = Inf)
            @test_throws ArgumentError FITSFiles.HDU(Z, noise(Float32, 9, 5); dither = 3)
            #  (cfitsio does not allow the second dither with H-compress either)
            @test_throws ArgumentError FITSFiles.HDU(Z, noise(Float32, 9, 5); compression = FITSFiles.HCompress(), dither = 2)
            @test_throws ArgumentError FITSFiles.HDU(Z, noise(Float32, 9, 5); seed = 10001)
            @test_throws ArgumentError FITSFiles.HDU(Z, fill(1, ()))
            #  the PLIO compression is of the values from 0 to 2^24
            @test_throws inloop roundtrip(Int16[-5 1; 2 3]; compression = PLIO(; npix = 1))
            @test_throws inloop roundtrip(Int32[2^24 + 1 1; 2 3]; compression = PLIO(; npix = 1))
            #  a tile has 1 pixel or more on each axis
            header = FITSFiles.HDU(Z, image; tile = (20, 2)).cards
            for value in (0, -4)
                cards = FITSFiles.Card{<:Any}[card.key == "ZTILE2" ? FITSFiles.Card("ZTILE2", value) : card for card in header]
                @test_throws ArgumentError FITSFiles.HDU(cards)
            end
            #  an image whose array has other axes than its header says
            hdu = FITSFiles.HDU(Z, image)
            hdu = FITSFiles.HDU{Z}(hdu.cards, image[1:10, :], nothing)
            @test_throws ArgumentError write(IOBuffer(), hdu)
        end

        @testset "the keywords and columns of Sect. 10.1" begin
            Primary = FITSFiles.Primary
            path = joinpath(mktempdir(), "t.fits")
            #  the HDU of the columns of a table of tiles of a compressed image of the type `T`, of 4 tiles of a row of 6 pixels, with the other cards `others`
            function written(columns, T, algorithm, others = Card{<:Any}[])
                cards = Card{<:Any}[Card("ZIMAGE", true), Card("ZBITPIX", FITSFiles.TYPE2BITS[T]), Card("ZNAXIS", 2), Card("ZNAXIS1", 6), Card("ZNAXIS2", 4),
                    Card("ZTILE1", 6), Card("ZTILE2", 1), Card("ZCMPTYPE", algorithm), others...]
                open(path, "w") do io
                    write(io, FITSFiles.HDU(Int16[], missing))
                    write(io, FITSFiles.HDU(FITSFiles.Bintable, columns, cards; variable = (; (key => "P" for key in keys(columns) if key ∉ (:ZSCALE, :ZZERO))...)))
                end
                fits(path)[2]
            end

            #  the comments of BITPIX, NAXIS, and NAXISn are those of ZBITPIX, ZNAXIS, and ZNAXISn, and are given back (Sect. 10.1.1)
            original = FITSFiles.HDU(Primary, smooth(Int16, 20, 10))
            comments = ("BITPIX" => "bits of a pixel", "NAXIS" => "axes", "NAXIS1" => "width", "NAXIS2" => "height")
            cards = original.cards
            for (key, comment) in comments
                i = findfirst(card -> card.key == key, cards)
                cards[i] = Card(key, cards[i].value, comment)
            end
            commented(cards, prefix) = [only(card.comment for card in cards if card.key == prefix * key) for (key, _) in comments] == last.(collect(comments))
            write(path, [FITSFiles.HDU(Int16[], missing), FITSFiles.HDU(Z, original)])
            hdu = fits(path)[2]
            @test commented(hdu.cards, "Z")
            @test commented(FITSFiles.HDU(hdu).cards, "")
            #  and are kept when the compressed image is compressed again
            @test commented(FITSFiles.HDU(Z, hdu.data, hdu.cards).cards, "Z")

            #  the descriptors are 64-bit if the heap is larger than the 32-bit ones can address (Sect. 10.1.3)
            @test FITSFiles.heappointer(typemax(Int32)) == "P"
            @test FITSFiles.heappointer(Int64(typemax(Int32)) + 1) == "Q"

            #  the parameters have indices up to 999, and values of any type (Sect. 10.1.2)
            values = smooth(Int16, 6, 4)
            tiles = [FITSFiles.encode(Rice{Int16}(; blocksize = 32, npix = 6), values[:, j]) for j in 1:4]
            parameters = Card{<:Any}[]
            for k in 1:99
                push!(parameters, Card("ZNAME$k", "UNUSED"), Card("ZVAL$k", k))
            end
            @test written((COMPRESSED_DATA = tiles,), Int16, "RICE_1", Card{<:Any}[parameters..., Card("ZNAME100", "BYTEPIX"), Card("ZVAL100", "2")]).data == values
            hdu = written((COMPRESSED_DATA = tiles,), Int16, "RICE_1", Card{<:Any}[Card("ZNAME1", "BYTEPIX"), Card("ZVAL1", "two")])
            @test_throws ArgumentError hdu.data

            #  the tiles that are not compressed may be in the arrays of their type, of 16 or 32-bit integers as much as bytes (Sect. 10.1.3)
            for T in (Int16, Int32, Int64, Float32, Float64)
                image = T <: Integer ? smooth(T, 6, 4) : noise(T, 6, 4)
                hdu = written((COMPRESSED_DATA = [image[:, j] for j in 1:4],), T, "NOCOMPRESS")
                @test hdu.data == image && eltype(hdu.data) == T
                hdu = written((COMPRESSED_DATA = [image[1:5, j] for j in 1:4],), T, "NOCOMPRESS")
                @testthrows inloop "has 5 values, but it has 6 pixels" hdu.data
            end

            #  the values that are quantized have both ZSCALE and ZZERO
            integers = [FITSFiles.encode(NoCompression{Int32}(), Int32.(1:6)) for _ in 1:4]
            for column in (:ZSCALE, :ZZERO)
                hdu = written((; :COMPRESSED_DATA => integers, column => ones(4)), Float32, "NOCOMPRESS")
                @test_throws ArgumentError hdu.data
            end

            #  an axis of no pixels has no tiles, whether or not their size is given, and the size of an axis is not negative
            cards = Card{<:Any}[Card("ZIMAGE", true), Card("ZBITPIX", 16), Card("ZNAXIS", 2), Card("ZNAXIS1", 0), Card("ZNAXIS2", 3), Card("ZCMPTYPE", "RICE_1"),
                Card("ZNAME1", "BLOCKSIZE"), Card("ZVAL1", 32), Card("ZNAME2", "BYTEPIX"), Card("ZVAL2", 2)]
            table = (COMPRESSED_DATA = [UInt8[]],)
            write(path, [FITSFiles.HDU(Int16[], missing), FITSFiles.HDU(FITSFiles.Bintable, table, cards; variable = (; COMPRESSED_DATA = "P"))])
            @test_throws "whose ZNAXIS1 is 0 and whose ZTILE1 is 0" fits(path)
            @test size((@test_logs (:warn, r"ZNAXIS1 is 0") match_mode = :any fits(path; standard = :fitsv4))[2].data) == (0, 3)
            cards[4] = Card("ZNAXIS1", -5)
            write(path, [FITSFiles.HDU(Int16[], missing), FITSFiles.HDU(FITSFiles.Bintable, table, cards; variable = (; COMPRESSED_DATA = "P"))])
            @test_throws ArgumentError fits(path)[2].data
        end

        @testset "what is not read" begin
            #  the bytes of the file of the image, in which the card of the keyword `key` has the value `value`
            function damaged(image, key, value; kwds...)
                io = IOBuffer()
                write(io, [FITSFiles.HDU(Int16[], missing), FITSFiles.HDU(Z, image; kwds...)])
                bytes = take!(io)
                at = first(findfirst(rpad(key, 8) * "= ", String(copy(bytes))))
                bytes[at:at + 79] = codeunits(rpad(rpad(key, 8) * "= " * value, 80))
                bytes
            end
            reading(bytes) = fits(IOBuffer(bytes))[2].data
            image = smooth(Int16, 20, 10)
            #  the names are character strings, and the parameters of RICE_1 are integers
            for (key, value) in (("ZCMPTYPE", "8"), ("ZNAME1", "100"), ("ZVAL1", "1.5"), ("ZVAL2", "1.5"))
                @test_throws ArgumentError reading(damaged(image, key, value))
            end
            @test_throws ArgumentError reading(damaged(noise(Float32, 9, 5), "ZQUANTIZ", "T"))
            #  the arrays of the tiles are of the type of the algorithm, and the scales are numbers
            @test_throws inloop reading(damaged(image, "ZCMPTYPE", "'HCOMPRESS_1'"; compression = PLIO(; npix = 1), tile = (20, 10)))
            @test_throws inloop reading(damaged(image, "ZCMPTYPE", "'PLIO_1'"))
            quantized = FITSFiles.HDU(Z, noise(Float32, 30, 4))
            column(name) = only(j for j in 1:quantized.cards["TFIELDS"] if quantized.cards["TTYPE$j"] == name)
            @test_throws inloop reading(damaged(noise(Float32, 30, 4), "TFORM$(column("ZSCALE"))", "'8A'"))
        end

        @testset "the null pixel mask of a lossy compression (Sect. 10.2.2)" begin
            lossy(scale) = FITSFiles.HCompress(; divisor = scale)
            image = Union{Missing, Int16}[(i + 2j) % 11 == 0 ? missing : round(Int, 100 + 30sin(i / 4) * cos(j / 3)) for i in 1:20, j in 1:12]
            blank = Card{<:Any}[Card("BLANK", -32768)]
            rawtable(path) = open(io -> (read(io, FITSFiles.HDU); read(io, FITSFiles.HDU; type = FITSFiles.Bintable)), path)
            #  the undefined pixels are where they were, and the others are within the loss of the compression
            for mask in ("PLIO_1", "GZIP_1")
                hdu = roundtrip(image, blank; compression = lossy(4), tile = (20, 4), mask)
                @test isequal(ismissing.(hdu.data), ismissing.(image))
                @test maximum(abs(Int(a) - Int(b)) for (a, b) in zip(hdu.data, image) if !ismissing(a)) <= 4
                @test hdu.cards["ZMASKCMP"] == mask
                raw = rawtable(path)
                @test raw.cards["TTYPE2"] == "NULL_PIXEL_MASK" && raw.cards["TFORM2"][1:3] == (mask == "PLIO_1" ? "1PI" : "1PB")
                @test all(!isempty, raw.data.NULL_PIXEL_MASK)
            end
            #  a tile that has no undefined pixels has an empty mask
            part = Union{Missing, Int16}[i == 3 && j == 6 ? missing : 100 + 3i - j for i in 1:20, j in 1:12]
            hdu = roundtrip(part, blank; compression = lossy(2), tile = (20, 4))
            @test isequal(ismissing.(hdu.data), ismissing.(part))
            @test map(isempty, rawtable(path).data.NULL_PIXEL_MASK) == [true, false, true]
            #  without the masks the undefined pixels are changed by the compression, which they were before
            hdu = roundtrip(image, blank; compression = lossy(4), tile = (20, 4), mask = nothing)
            @test !haskey(hdu.cards, "ZMASKCMP") && count(ismissing, hdu.data) != count(ismissing, image)
            #  there is no mask for an algorithm without loss, or for an image whose pixels are defined, and no keyword either
            hdu = roundtrip(image, blank; compression = lossy(0), tile = (20, 4))
            @test !haskey(hdu.cards, "ZMASKCMP") && isequal(hdu.data, image) && !haskey(rawtable(path).data, :NULL_PIXEL_MASK)
            hdu = roundtrip(Int16[100i + j for i in 1:20, j in 1:12]; compression = lossy(4), tile = (20, 4))
            @test !haskey(hdu.cards, "ZMASKCMP") && !haskey(rawtable(path).data, :NULL_PIXEL_MASK)
            #  the pixels of a tile that are all undefined, of an unsigned type
            all_missing = Union{Missing, UInt8}[j <= 4 ? missing : UInt8(10i + j) for i in 1:8, j in 1:8]
            hdu = roundtrip(all_missing, Card{<:Any}[Card("BLANK", 255)]; compression = lossy(2), tile = (8, 4))
            @test isequal(ismissing.(hdu.data), ismissing.(all_missing))
            #  the floating-point values that are NaN, which the quantization has as ZBLANK that the compression would change
            values = noise(Float32, 30, 12)
            values[3, 3] = NaN
            values[10, 7] = NaN
            values[:, 12] .= NaN
            hdu = roundtrip(values; compression = lossy(2), tile = (30, 4))
            @test isequal(isnan.(hdu.data), isnan.(values)) && hdu.cards["ZMASKCMP"] == "PLIO_1"
            @test maximum(abs(a - b) for (a, b) in zip(hdu.data, values) if !isnan(b)) < 30
            #  the HDU that was read and whose pixels were read is written with the masks again
            read_hdu = fits(path)[2]
            hdu = roundtrip(read_hdu.data; compression = lossy(2), tile = (30, 4))
            @test isequal(isnan.(hdu.data), isnan.(values))
            #  the masks are of PLIO_1 or GZIP_1
            @test_throws ArgumentError FITSFiles.HDU(Z, image; compression = lossy(4), mask = "RICE_1")
            @test_throws ArgumentError FITSFiles.HDU(Z, Int16[1 2; 3 4]; compression = lossy(4), mask = "gzip_2")
        end

        @testset "the null pixel mask is read as the algorithm of ZMASKCMP says" begin
            #  the tiles of the image are its columns, which are not compressed, and the masks of two of them are in the column NULL_PIXEL_MASK, in the pixels that are not BLANK as well
            image = smooth(Int16, 6, 4)
            tiles = [vec(image[:, j]) for j in 1:4]
            masks = [[false, true, false, false, true, false], [false, false, false, false, false, true]]
            want = Union{Missing, Int16}[image[i, j] for i in 1:6, j in 1:4]
            want[masks[1], 2] .= missing
            want[masks[2], 4] .= missing
            cards(algorithm) = Card{<:Any}[Card("ZIMAGE", true), Card("ZBITPIX", 16), Card("ZNAXIS", 2), Card("ZNAXIS1", 6), Card("ZNAXIS2", 4), Card("ZTILE1", 6), Card("ZTILE2", 1),
                Card("ZCMPTYPE", "NOCOMPRESS"), Card("BLANK", -32768), (isnothing(algorithm) ? () : (Card("ZMASKCMP", algorithm),))...]
            function written(columns, cards)
                open(path, "w") do io
                    write(io, FITSFiles.HDU(Int16[], missing))
                    write(io, FITSFiles.HDU(FITSFiles.Bintable, columns, cards; variable = (; (key => "P" for key in keys(columns))...)))
                end
                fits(path)[2]
            end
            encoders = Dict("PLIO_1" => m -> FITSFiles.encode(PLIO(; npix = 6), Int16.(m)), "GZIP_1" => m -> FITSFiles.encode(Gzip{UInt8}(), UInt8.(m)),
                "GZIP_2" => m -> FITSFiles.encode(Gzip{Int16}(; shuffle = true), Int16.(m)), "RICE_1" => m -> FITSFiles.encode(Rice{Int8}(; npix = 6), Int8.(m)),
                "NOCOMPRESS" => m -> FITSFiles.encode(NoCompression{Int16}(), Int16.(m)))
            for (algorithm, encoder) in encoders
                empty = algorithm == "PLIO_1" ? Int16[] : UInt8[]
                column = [empty, encoder(masks[1]), empty, encoder(masks[2])]
                hdu = written((COMPRESSED_DATA = [FITSFiles.encode(NoCompression{Int16}(), tile) for tile in tiles], NULL_PIXEL_MASK = column), cards(algorithm))
                @test isequal(hdu.data, want)
            end
            #  the pixels are as they were read if the integers have no BLANK, and it is said
            hdu = written((COMPRESSED_DATA = [FITSFiles.encode(NoCompression{Int16}(), tile) for tile in tiles], NULL_PIXEL_MASK = [UInt8[], FITSFiles.encode(Gzip{UInt8}(), UInt8.(masks[1])), UInt8[], UInt8[]]),
                filter(card -> card.key != "BLANK", cards("GZIP_1")))
            @test_logs (:warn, r"no BLANK") @test hdu.data == image
            #  a mask of the wrong size, and masks with no algorithm are errors of the tile
            hdu = written((COMPRESSED_DATA = [FITSFiles.encode(NoCompression{Int16}(), tile) for tile in tiles], NULL_PIXEL_MASK = [UInt8[], FITSFiles.encode(Gzip{UInt8}(), UInt8.(masks[1][1:5])), UInt8[], UInt8[]]), cards("GZIP_1"))
            @test_throws inloop hdu.data
            hdu = written((COMPRESSED_DATA = [FITSFiles.encode(NoCompression{Int16}(), tile) for tile in tiles], NULL_PIXEL_MASK = [UInt8[], FITSFiles.encode(Gzip{UInt8}(), UInt8.(masks[1])), UInt8[], UInt8[]]), cards(nothing))
            @test_throws inloop hdu.data
            #  a column of no tiles has no mask, and ZMASKCMP is one of the algorithms without loss
            @test_logs (:warn, r"ZMASKCMP is \"HCOMPRESS_1\"") match_mode = :any written((COMPRESSED_DATA = [FITSFiles.encode(NoCompression{Int16}(), tile) for tile in tiles],), cards("HCOMPRESS_1"))
        end

        @testset "a lossy image that is read is compressed again with masks (Sect. 10.2.2)" begin
            rough(T, n1, n2) = T[round(Int, 1000 + 30sin(i / 4) * cos(j / 3) + 20sin(7i + 5j + 3i * j) + 9cos(11i - 13j)) for i in 1:n1, j in 1:n2]
            lossy = FITSFiles.HCompress(; scale = 4)
            holes = [CartesianIndex(i, i) for i in 3:2:29]
            undefined(x) = ismissing(x) || isnan(x)
            #  (each file is new, since the data of an HDU are read from its file)
            function rewritten(hdu)
                out = joinpath(mktempdir(), "r.fits")
                open(io -> write(io, [FITSFiles.HDU(Int16[], missing), hdu]), out, "w")
                fits(out)[2]
            end
            #  the image that is read has no undefined pixel, so its file has no ZMASKCMP, and then some pixels are undefined
            integers = convert(Matrix{Union{Missing, Int16}}, rough(Int16, 40, 30))
            for (image, hole, cards) in ((integers, missing, Card{<:Any}[Card("BLANK", -32768)]), (rough(Float32, 40, 30), NaN32, missing))
                read_hdu = roundtrip(image, cards; compression = lossy, tile = (40, 30))
                @test !haskey(read_hdu.cards, "ZMASKCMP")
                #  (no mask and no keyword is made while the pixels are defined)
                read_hdu.data
                again = rewritten(read_hdu)
                @test !haskey(again.cards, "ZMASKCMP") && !any(undefined, again.data)
                again.data[holes] .= hole
                back = rewritten(again)
                @test back.cards["ZMASKCMP"] == "PLIO_1" && findall(undefined, back.data) == holes
                #  an HDU that is made with no mask has none
                made = FITSFiles.HDU(Z, image, cards; compression = lossy, tile = (40, 30), mask = nothing)
                made.data[holes] .= hole
                @test !haskey(rewritten(made).cards, "ZMASKCMP")
            end
            #  the masks of an algorithm that is read and not written, here GZIP_2, whose bytes of the masks are those of GZIP_1, are written by PLIO
            values = rough(Float32, 40, 30)
            values[holes] .= NaN32
            roundtrip(values; compression = lossy, tile = (40, 30), mask = "GZIP_1")
            bytes = read(path)
            bytes[findfirst(Vector{UInt8}("'GZIP_1'"), bytes)] = Vector{UInt8}("'GZIP_2'")
            write(path, bytes)
            read_hdu = fits(path)[2]
            @test read_hdu.cards["ZMASKCMP"] == "GZIP_2" && findall(isnan, read_hdu.data) == holes
            #  (an HDU whose data are not changed is copied as it was)
            read_hdu.data[1, 2] += 100
            back = rewritten(read_hdu)
            @test back.cards["ZMASKCMP"] == "PLIO_1" && findall(isnan, back.data) == holes
        end

        @testset "ZBLANK is that of the values that are written (Sect. 10.1.3)" begin
            #  a ZBLANK of another file, which the new integers of an image without NaN may have, is not kept
            values = noise(Float32, 40, 30)
            hdu = roundtrip(values, Card{<:Any}[Card("ZBLANK", 0)])
            @test !haskey(hdu.cards, "ZBLANK") && !any(isnan, hdu.data)
            values[3, 3] = NaN
            hdu = roundtrip(values, Card{<:Any}[Card("ZBLANK", 0)])
            @test hdu.cards["ZBLANK"] == -2147483647 && findall(isnan, hdu.data) == [CartesianIndex(3, 3)]
        end

        @testset "the seed of the dither (Sect. 10.2.1)" begin
            seed(image; kwds...) = FITSFiles.HDU(Z, image; kwds...).cards["ZDITHER0"]
            values = noise(Float32, 40, 30)
            #  it is from the bytes of the values: those of 1, 2, 3, and 4 are 3F800000, 40000000, 40400000, and 40800000, whose sum is 575
            @test seed(Float32[1 2; 3 4]) == 576
            @test seed(values) == seed(copy(values)) && seed(values) != seed(2values) && seed(values) in 1:10000
            @test seed(values; seed = 42) == 42
            @test_throws ArgumentError seed(values; seed = 0)

            roundtrip(values; seed = 42)
            original = read(path)
            #  the card of ZDITHER0 is replaced by another in the file
            function patched(card)
                bytes = copy(original)
                first_ = first(findfirst(Vector{UInt8}("ZDITHER0="), bytes))
                bytes[first_:first_ + 79] .= codeunits(rpad(card, 80))
                write(path, bytes)
            end
            for (card, message) in (("COMMENT", r"ZDITHER0, the seed of the dither of the quantized values, is missing"),
                    ("ZDITHER0=                20042", r"ZDITHER0 is 20042, but the seed of the dither is from 1 to 10000"))
                patched(card)
                #  (CFITSIO does not open a seed that is out of range)
                standard = card == "COMMENT" ? :cfitsio : :fitsv4
                card == "COMMENT" || @test_throws "whose ZDITHER0, 20042, is not from 1 to 10000" fits(path)
                hdu = (@test_logs (:warn, message) match_mode = :any fits(path; standard))[2]
                @test_throws ArgumentError write(IOBuffer(), [FITSFiles.HDU(Int16[], missing), hdu])
                data = hdu.data
                #  (a seed of 20042 is that of 42, and a missing seed is 1)
                @test (data == fits(IOBuffer(original); standard)[2].data) == (card != "COMMENT")
                @test_throws ArgumentError write(IOBuffer(), [FITSFiles.HDU(Int16[], missing), hdu])
                io = IOBuffer()
                @test_logs (:warn, message) match_mode = :any write(io, [FITSFiles.HDU(Int16[], missing), hdu]; strict = false)
                @test fits(IOBuffer(take!(io)); standard)[2].data ≈ data rtol = 1e-2
            end
            #  :fitsv4 reads a seed that has no value indicator, as :lenient does
            for card in ("ZDITHER0                    42", "ZDITHER0  42 / the seed")
                patched(card)
                hdu = (@test_logs (:warn, r"the record of \"ZDITHER0\" has none") match_mode = :any fits(path; standard = :fitsv4))[2]
                @test hdu.data == fits(IOBuffer(original); standard = :fitsv4)[2].data
                @test fits(path; standard = :lenient)[2].data == fits(IOBuffer(original); standard = :lenient)[2].data
                primary = FITSFiles.HDU(Int16[], missing)
                @test_throws ArgumentError write(IOBuffer(), [primary, hdu]; standard = :fitsv4)
                io = IOBuffer()
                write(io, [primary, hdu]; standard = :fitsv4, strict = false)
                @test occursin(rpad(card, 80), String(take!(io)))
            end
            #  a record that has no number is commentary
            patched("ZDITHER0  the seed")
            for standard in (:fitsv4, :lenient)
                @test fits(path; standard)[2].data != fits(IOBuffer(original); standard)[2].data
            end
            #  there is no seed without a dither
            hdu = roundtrip(values; dither = 0)
            @test !haskey(hdu.cards, "ZDITHER0")
        end

        @testset "a parameter that has no value indicator" begin
            path = joinpath(mktempdir(), "p.fits")
            primary = FITSFiles.HDU(Int16[], missing)
            io = IOBuffer()
            write(io, [primary, FITSFiles.HDU(Z, Int16.(reshape(1:1200, 40, 30)))])
            original = take!(io)
            data = fits(IOBuffer(original))[2].data
            function patched(card)
                bytes = copy(original)
                first_ = first(findfirst(Vector{UInt8}("ZVAL2   ="), bytes))
                bytes[first_:first_ + 79] .= codeunits(rpad(card, 80))
                write(path, bytes)
            end
            #  :fitsv4 reads the number of BYTEPIX, as :lenient does, and :cfitsio reads the record as commentary
            for (card, message) in (("ZVAL2                        2", "the record of \"ZVAL2\" has none"),
                    ("ZVAL2  2 / bytes", "the record of \"ZVAL2\" has none"), ("ZVAL2   =2", "The record of the keyword \"ZVAL2\" is not of the form"),
                    ("ZVAL2    = 2", "The record of the keyword \"ZVAL2\" is not of the form"))
                patched(card)
                logs, hdu = Test.collect_test_logs(() -> fits(path; standard = :fitsv4)[2])
                @test any(log -> occursin(message, log.message), logs)
                @test !any(log -> occursin("character strings", log.message), logs)
                @test hdu.data == data == fits(path; standard = :lenient)[2].data
                #  (a record with a misplaced value indicator is a value to :cfitsio)
                if startswith(card, "ZVAL2  ") && !occursin('=', card)
                    @test_throws Exception fits(path)[2].data
                else
                    @test fits(path)[2].data == data
                end
                @test_throws ArgumentError write(IOBuffer(), [primary, hdu]; standard = :fitsv4)
                io = IOBuffer()
                write(io, [primary, hdu]; standard = :fitsv4, strict = false)
                @test occursin(rpad(card, 80), String(take!(io)))
            end
            #  a record that has no number is commentary, and BYTEPIX is 4
            patched("ZVAL2  two")
            for standard in (:fitsv4, :lenient)
                @test_throws Exception fits(path; standard)[2].data
            end
            #  a name that has no value indicator is read as a string by :lenient, and is that of the place of its value for :fitsv4
            function renamed(key, card)
                bytes = copy(original)
                first_ = first(findfirst(Vector{UInt8}(rpad(key, 8) * "= "), bytes))
                bytes[first_:first_ + 79] .= codeunits(rpad(card, 80))
                write(path, bytes)
                bytes
            end
            for (key, card) in (("ZNAME2", "ZNAME2    'BYTEPIX'"), ("ZNAME2", "ZNAME2    'BYTEPIX' / name"),
                    ("ZNAME2", "COMMENT"), ("ZCMPTYPE", "ZCMPTYPE  'RICE_1  '"),
("TTYPE1", "TTYPE1    'COMPRESSED_DATA'"))
                bytes = renamed(key, card)
                for standard in (:fitsv4, :lenient)
                    logs, hdu = Test.collect_test_logs(() -> fits(path; standard)[2])
                    @test hdu.data == data
                    @test !any(log -> occursin("The default is read", log.message), logs)
                    io = IOBuffer()
                    write(io, [primary, hdu]; strict = false)
                    @test occursin(rpad(card, 80), String(take!(io)))
                end
            end
        end

        @testset "a file that is read is written as it is" begin
            for name in ("rice_int16", "rice_float32_dither1", "gzip1_float32")
                original = read(joinpath(dir, name * ".fits"))
                hdus = fits(joinpath(dir, name * ".fits"))
                io = IOBuffer()
                for hdu in hdus write(io, hdu) end
                @test take!(io) == original
            end
        end

        ####    The standard that is followed where cfitsio differs from the text

        #  the table of the tiles of the file, which is read as a binary table
        tiletable() = open(io -> (read(io, FITSFiles.HDU); read(io, FITSFiles.HDU; type = FITSFiles.Bintable, access = :memory).data), path)
        #  a floating-point image with an undefined pixel and pixels of 0.0
        function pixels(m, n)
            image = noise(Float32, m, n)
            image[2, 3] = NaN
            image[5, 1] = image[m, n] = 0
            image
        end

        @testset "standard = $standard" for standard in (:cfitsio, :fitsv4)
            image = pixels(700, 6)
            for dither in 0:2, compression in (Rice{Int32}(npix = 1), Gzip{Float32}(shuffle = true), FITSFiles.HCompress(scale = 2))
                #  (the second dither is not for a lossy H-compress)
                compression isa FITSFiles.HCompress && dither == 2 && continue
                tile = compression isa FITSFiles.HCompress ? (700, 6) : (700, 1)
                hdu = roundtrip(image; compression, dither, tile, standard)
                got = hdu.data
                @test isnan.(got) == isnan.(image) && hdu_maxdiff(got, image) < 5
                @test dither != 2 || got[5, 1] == got[700, 6] == 0
                #  the header records the standard, so a file is read without the keyword, and the integer of the undefined pixels is that of the standard
                @test hdu.cards["STANDARD"] == String(standard) && hdu.cards["ZBLANK"] == (standard == :cfitsio ? -2147483647 : -2147483648)
                @test isequal(fits(path; access = :memory)[2].data, got)
                #  the image that is restored has not the keyword
                @test !haskey(FITSFiles.HDU(hdu).cards, "STANDARD")
            end
            #  the HDU keeps its standard, so an edit is written with it
            hdu = roundtrip(image; standard)
            hdu.data[1] = 7
            edited = joinpath(dirname(path), "edited.fits")
            write(edited, [FITSFiles.HDU(Int16[], missing), hdu])
            again = fits(edited)[2]
            @test again.cards["STANDARD"] == String(standard) && hdu_maxdiff(again.data, hdu.data) < 5
        end

        @testset "the integers and the dither of the standard (Eqs. 13 to 16, Sects. 10.1.3 and 10.2.1)" begin
            #  the image is restored by the text of the standard, not by the reader of the package: the offset of a tile is from the number mod(row - 1 + ZDITHER0, 10000), and the numbers
            #  of a tile are started again at 500
            random = FITSFiles.ZRANDOM
            function restore(ints, row, seed, scale, zero_, dither)
                i0 = mod(row - 1 + seed, 10000)
                i1 = floor(Int, random[i0 + 1] * 500.0)
                map(ints) do integer
                    r = Float64(random[i1 + 1])
                    i1 += 1
                    if i1 == 500
                        i0 = mod(i0 + 1, 10000)
                        i1 = floor(Int, random[i0 + 1] * 500.0)
                    end
                    integer == -2147483648 ? NaN32 : dither == 2 && integer == -2147483647 ? 0.0f0 : Float32(fma(integer - r + 0.5, scale, zero_))
                end
            end
            image = pixels(1300, 3)
            for dither in 1:2
                hdu = roundtrip(image; dither, seed = 9999, standard = :fitsv4)
                table = tiletable()
                for row in 1:3
                    ints = FITSFiles.decode(Rice{Int32}(npix = 1300), Vector{UInt8}(table.COMPRESSED_DATA[row]))
                    @test isequal(restore(ints, row, 9999, table.ZSCALE[row], table.ZZERO[row], dither), hdu.data[:, row])
                    @test count(==(typemin(Int32)), ints) == count(isnan, image[:, row])
                    @test count(==(-2147483647), ints) == (dither == 2 ? count(==(0), image[:, row]) : 0)
                end
            end
            #  the dither of cfitsio begins one place earlier, and goes on past 500
            @test FITSFiles.ditherrandoms(600, 2, 1) != FITSFiles.ditherrandoms(600, 1, 1, FITSFiles.FITSv4())
            alike = 500 - floor(Int, random[2] * 500.0)
            cfitsio, text = FITSFiles.ditherrandoms(600, 2, 1), FITSFiles.ditherrandoms(600, 1, 1, FITSFiles.FITSv4())
            @test cfitsio[1:alike] == text[1:alike] && cfitsio[alike + 1] != text[alike + 1]
        end

        @testset "a file that has no STANDARD is read as cfitsio writes it" begin
            image = pixels(40, 3)
            hdu = roundtrip(image; standard = :fitsv4)
            values = hdu.data
            bytes = read(path)
            k = first(findfirst(Vector{UInt8}("STANDARD="), bytes))
            bytes[k:k + 7] = Vector{UInt8}("HIDDEN  ")
            write(path, bytes)
            #  (the other dither)
            @test !isequal(fits(path)[2].data, values) && isequal(fits(path; standard = :fitsv4)[2].data, values)
        end

        @testset "Rice of 64-bit integers (Table 37), which cfitsio does not have" begin
            large = Int64[i * j * 10^9 for i in 1:40, j in 1:5]
            @test_throws "standard = :fitsv4" FITSFiles.HDU(Z, large; compression = Rice{Int64}(npix = 1))
            hdu = roundtrip(large; compression = Rice{Int64}(npix = 1), standard = :fitsv4)
            @test hdu.cards["ZCMPTYPE"] == "RICE_1" && hdu.cards["ZVAL2"] == 8 && hdu.data == large
            #  written for cfitsio, the integers of 8 bytes are compressed by GZIP_2, and the others, and the quantized values, by Rice of 4 bytes
            source = joinpath(dirname(path), "source.fits")
            for (image, algorithm) in ((large, "GZIP_2"), (smooth(Int16, 40, 5), "RICE_1"), (pixels(40, 5), "RICE_1"))
                roundtrip(image; compression = Rice{Int64}(npix = 1), standard = :fitsv4)
                cp(path, source; force = true)
                write(path, fits(source); standard = :cfitsio)
                again = fits(path)[2]
                @test again.cards["ZCMPTYPE"] == algorithm && again.cards["STANDARD"] == "cfitsio"
                @test algorithm == "RICE_1" ? again.cards["ZVAL2"] == 4 : !haskey(again.cards, "ZNAME1")
                @test eltype(image) <: AbstractFloat ? hdu_maxdiff(again.data, image) < 5 : again.data == image
            end
        end

        @testset "the second dither with H-compress, and PLIO" begin
            image = pixels(40, 12)
            for standard in (:cfitsio, :fitsv4)
                @test_throws "keep the pixels of 0.0" FITSFiles.HDU(Z, image; compression = FITSFiles.HCompress(scale = 2), dither = 2, standard)
            end
            @test_throws "keep the pixels of 0.0" FITSFiles.HDU(Z, image; compression = FITSFiles.HCompress(), dither = 2)
            #  the standard keeps the pixels of 0.0 of a compression without loss
            hdu = roundtrip(image; compression = FITSFiles.HCompress(), dither = 2, tile = (40, 4), standard = :fitsv4)
            @test hdu.data[5, 1] == hdu.data[40, 12] == 0 && isnan(hdu.data[2, 3]) && hdu_maxdiff(hdu.data, image) < 5
            #  the unsigned 16-bit integers of PLIO are shifted for cfitsio only (see "each standard has its own behaviour")
            unsigned = UInt16[40000 2; 3 65535]
            @test roundtrip(unsigned; compression = PLIO(npix = 1)).data == unsigned
        end

        @testset "ZQUANTIZ = 'NONE' of cfitsio is not written for the standard (Sect. 10.2.1)" begin
            hdu = Base.CoreLogging.with_logger(() -> fits(joinpath(dir, "gzip1_float32_lossless.fits"))[2], Base.CoreLogging.NullLogger())
            values = Base.CoreLogging.with_logger(() -> hdu.data, Base.CoreLogging.NullLogger())
            Base.CoreLogging.with_logger(() -> write(path, [FITSFiles.HDU(Int16[], missing), hdu]; standard = :fitsv4), Base.CoreLogging.NullLogger())
            again = @test_logs fits(path)[2]
            @test !haskey(again.cards, "ZQUANTIZ") && again.cards["STANDARD"] == "fitsv4" && isequal(again.data, values)
        end

        ####    The algorithms of Sect. 10.4

        silently(f) = Base.CoreLogging.with_logger(f, Base.CoreLogging.NullLogger())
        #  the keywords of the parameters of the compression of a header
        algorithmkeys(hdu) = [card.key => card.value for card in hdu.cards if occursin(r"^Z(NAME|VAL)\d+$", card.key)]
        #  write the file of `path` again, with another standard
        function rewrite(standard)
            source = joinpath(dirname(path), "source.fits")
            cp(path, source; force = true)
            write(path, fits(source); standard)
            fits(path)[2]
        end

        @testset "a lossy H-compress is limited to the range of the image (Sect. 10.4.4)" begin
            #  the exact values of the tile are those of the transform, as 64-bit integers
            exact(bytes, smooth) = FITSFiles.decode!(Vector{Int64}(undef, 64 * 64), FITSFiles.HCompress(; smooth), bytes)
            for T in (UInt8, Int16, UInt16, Int32), smoothing in (false, true)
                #  a faint background near the least value of the type, and stars at the largest
                image = T[(i - 20)^2 + (j - 30)^2 < 20 ? typemax(T) : typemin(T) + T((7i + 3j) % 7) for i in 1:64, j in 1:64]
                compression = FITSFiles.HCompress(; scale = 4, smooth = smoothing)
                got = vec(roundtrip(image; compression, tile = (64, 64)).data)
                bytes = Vector{UInt8}(tiletable().COMPRESSED_DATA[1])
                #  the stored values are those of the image, less the BZERO of the unsigned integers
                zero_ = T == UInt16 ? 32768 : 0
                S = T == UInt16 ? Int16 : T
                values = exact(bytes, smoothing)
                @test any(value -> !(typemin(S) <= value <= typemax(S)), values)
                if T == Int32
                    #  cfitsio wraps the integers of 32 bits, and the standard does not
                    @test got == values .% Int32
                else
                    @test got == Int.(clamp.(values, S)) .+ zero_
                end
                #  :fitsv4 does not smooth, which Table 39 does not have
                plain = exact(bytes, false)
                text = vec(silently(() -> fits(path; standard = :fitsv4)[2].data))
                @test text == (T == Int32 ? clamp.(plain, Int32) : Int.(clamp.(plain, S)) .+ zero_)
            end
        end

        @testset "the default Rice is of the bytes of the pixels (BYTEPIX of Table 37)" begin
            for (T, bytepix) in ((UInt8, 1), (Int8, 1), (Int16, 2), (UInt16, 2), (Int32, 4)), standard in (:cfitsio, :fitsv4)
                image = T == Int8 ? Int8.(smooth(Int16, 20, 10) .- 100) : smooth(T, 20, 10)
                hdu = roundtrip(image; standard)
                @test hdu.cards["ZCMPTYPE"] == "RICE_1" && hdu.cards["ZVAL1"] == 32 && hdu.cards["ZVAL2"] == bytepix && hdu.data == image
            end
            @test roundtrip(noise(Float32, 20, 10)).cards["ZVAL2"] == 4
            #  cfitsio has no Rice of 64-bit integers, so their default is GZIP_2 for it
            large = Int64[i * j * 10^12 for i in 1:20, j in 1:5]
            for image in (large, UInt64.(large) .+ 0x8000000000000000)
                hdu = roundtrip(image)
                @test hdu.cards["ZCMPTYPE"] == "GZIP_2" && !haskey(hdu.cards, "ZNAME1") && hdu.data == image
                hdu = roundtrip(image; standard = :fitsv4)
                @test hdu.cards["ZCMPTYPE"] == "RICE_1" && hdu.cards["ZVAL2"] == 8 && hdu.data == image
            end
            @test FITSFiles.HDU(Z, FITSFiles.HDU(FITSFiles.Image, large)).cards["ZCMPTYPE"] == "GZIP_2"
            #  and an HDU that is made for the standard is written for cfitsio with GZIP_2
            roundtrip(large; standard = :fitsv4)
            again = rewrite(:cfitsio)
            @test again.cards["ZCMPTYPE"] == "GZIP_2" && again.data == large
        end

        @testset "the blocks of Rice are of 16 or 32 pixels for the standard (Table 37)" begin
            image = smooth(Int16, 70, 5)
            for blocksize in (16, 32)
                @test roundtrip(image; compression = Rice{Int16}(; blocksize, npix = 1), standard = :fitsv4).data == image
            end
            compression = Rice{Int16}(; blocksize = 64, npix = 1)
            @testthrows ArgumentError "16 or 32 pixels (Table 37), but it is 64" FITSFiles.HDU(Z, image; compression, standard = :fitsv4)
            made = FITSFiles.HDU(Z, image; compression)
            @testthrows ArgumentError "Table 37" write(IOBuffer(), made; standard = :fitsv4)
            #  a file that is read has its blocks made 32 when it is written for the standard
            @test roundtrip(image; compression).cards["ZVAL1"] == 64
            again = rewrite(:fitsv4)
            @test again.cards["ZVAL1"] == 32 && again.cards["ZVAL2"] == 2 && again.cards["STANDARD"] == "fitsv4" && again.data == image
        end

        @testset "the keywords of H-compress of the standard (Table 39)" begin
            image = smooth(Int32, 32, 32)
            znames(hdu) = [value for (key, value) in algorithmkeys(hdu) if startswith(key, "ZNAME")]
            @test znames(roundtrip(image; compression = FITSFiles.HCompress())) == ["SCALE", "SMOOTH"]
            @test znames(roundtrip(image; compression = FITSFiles.HCompress(), standard = :fitsv4)) == ["SCALE"]
            @testthrows ArgumentError "Table 39 has no SMOOTH" FITSFiles.HDU(Z, image; compression = FITSFiles.HCompress(; scale = 2, smooth = true), standard = :fitsv4)
            divisor = FITSFiles.HCompress(; divisor = 8, smooth = true)
            @testthrows ArgumentError "0.0 or larger (Table 39)" FITSFiles.HDU(Z, image; compression = divisor, standard = :fitsv4)
            @testthrows ArgumentError "Table 39" write(IOBuffer(), FITSFiles.HDU(Z, image; compression = divisor); standard = :fitsv4)
            #  a file of a divisor is written for the standard without loss, which keeps its pixels
            pixels_ = roundtrip(image; compression = divisor).data
            again = rewrite(:fitsv4)
            @test algorithmkeys(again) == ["ZNAME1" => "SCALE", "ZVAL1" => 0.0] && !haskey(again.cards, "ZMASKCMP") && again.data == pixels_
            #  and one of cfitsio's SMOOTH = 0 without it
            roundtrip(image; compression = FITSFiles.HCompress())
            again = rewrite(:fitsv4)
            @test znames(again) == ["SCALE"] && again.data == image
        end

        @testset "the tiles of H-compress of the standard have any size (Sect. 10.4.4)" begin
            compression = FITSFiles.HCompress()
            #  (tiles that cfitsio does not have: of fewer than 4 pixels, of a row of pixels, and last tiles of fewer than 4 pixels)
            for (shape, tile) in (((1, 1), (1, 1)), ((3, 3), (3, 3)), ((64, 1), (64, 1)), ((10, 9), (10, 4)), ((20, 10), (3, 10)), ((13, 13), (4, 4)))
                image = Int16[7i - 3j for i in 1:shape[1], j in 1:shape[2]]
                @testthrows ArgumentError "standard = :fitsv4" FITSFiles.HDU(Z, image; compression, tile)
                hdu = roundtrip(image; compression, tile, standard = :fitsv4)
                @test hdu.data == image && hdu.cards["ZCMPTYPE"] == "HCOMPRESS_1" && (hdu.cards["ZTILE1"], hdu.cards["ZTILE2"]) == tile
            end
            #  an image of one axis does not have two dimensions with either standard
            for standard in (:cfitsio, :fitsv4)
                @testthrows ArgumentError "two dimensions" FITSFiles.HDU(Z, Int16[1, 2, 3, 4, 5]; compression, standard)
            end
            #  a lossy compression of small tiles, with undefined pixels, and of quantized values
            lossy = FITSFiles.HCompress(; scale = 2)
            holes = Union{Missing, Int16}[smooth(Int16, 10, 9)[i, j] for i in 1:10, j in 1:9]
            holes[2, 3] = holes[10, 9] = missing
            got = roundtrip(holes, Card{<:Any}[Card("BLANK", -32768)]; compression = lossy, tile = (3, 4), standard = :fitsv4).data
            @test isequal(ismissing.(got), ismissing.(holes)) && maximum(abs(Int(a) - Int(b)) for (a, b) in zip(got, holes) if !ismissing(a)) <= 30
            #  a file that is read is compressed by Rice for cfitsio, which keeps its pixels, and has no masks
            again = rewrite(:cfitsio)
            @test again.cards["ZCMPTYPE"] == "RICE_1" && again.cards["ZVAL2"] == 2 && again.cards["STANDARD"] == "cfitsio" && !haskey(again.cards, "ZMASKCMP")
            @test isequal(again.data, got)
            values = noise(Float32, 10, 9); values[4, 4] = NaN
            got = roundtrip(values; compression, tile = (3, 4), standard = :fitsv4).data
            @test isnan(got[4, 4]) && hdu_maxdiff(got, values) < 2
            again = rewrite(:cfitsio)
            @test again.cards["ZCMPTYPE"] == "RICE_1" && again.cards["ZVAL2"] == 4 && isnan(again.data[4, 4]) && hdu_maxdiff(again.data, values) < 3
            #  tiles that cfitsio has are compressed by H-compress as before
            image = smooth(Int16, 10, 9)
            roundtrip(image; compression, tile = (10, 9), standard = :fitsv4)
            again = rewrite(:cfitsio)
            @test again.cards["ZCMPTYPE"] == "HCOMPRESS_1" && again.data == image
            #  an HDU that is made with small tiles is an error when it is written for cfitsio
            made = FITSFiles.HDU(Z, image; compression, tile = (10, 4), standard = :fitsv4)
            @testthrows ArgumentError "standard = :fitsv4" write(IOBuffer(), [FITSFiles.HDU(Int16[], missing), made]; standard = :cfitsio)
        end

        @testset "GZIP and PLIO have no parameters for the standard (Sects. 10.4.2 and 10.4.3)" begin
            image = smooth(Int16, 20, 10)
            stray = ["ZNAME1" => "NOISEBIT", "ZVAL1" => 4]
            for (compression, name) in ((Gzip{Int16}(), "GZIP_1"), (Gzip{Int16}(; shuffle = true), "GZIP_2"), (PLIO(; npix = 1), "PLIO_1"))
                hdu = roundtrip(image; compression)
                cards = getfield(hdu, :cards)
                k = findfirst(card -> card.key == "ZCMPTYPE", cards)
                splice!(cards, k + 1:k, [Card(key, value) for (key, value) in stray])
                hdu.data[1] = 7
                changed = copy(hdu.data)
                write(path, [FITSFiles.HDU(Int16[], missing), hdu])
                #  cfitsio's files keep them
                @test algorithmkeys(fits(path)[2]) == stray
                again = rewrite(:fitsv4)
                @test isempty(algorithmkeys(again)) && again.cards["ZCMPTYPE"] == name && again.data == changed
            end
        end

        #  the bytes of a file of a compressed image, whose ZCMPTYPE is another, and an image after it
        function relabelled(name)
            write(path, [FITSFiles.HDU(Int16[], missing), FITSFiles.HDU(Z, smooth(Int16, 20, 4)), FITSFiles.HDU(FITSFiles.Image, Int16[1, 2, 3])])
            bytes = read(path)
            k = findfirst(Vector{UInt8}("'RICE_1'  "), bytes)
            bytes[k] = Vector{UInt8}(rpad("'$name'", 10))
            write(path, bytes)
            bytes
        end
        readers(bytes) = (() -> fits(path), () -> fits(path; access = :memory), () -> fits(IOBuffer(bytes)), () -> fits(path; access = :mapped))
        serialized(hdus; kwds...) = (io = IOBuffer(); write(io, hdus; kwds...); take!(io))

        @testset "RICE_ONE of cfitsio is RICE_1" begin
            bytes = relabelled("RICE_ONE")
            for source in readers(bytes)
                hdus = source()
                @test hdus[2].data == smooth(Int16, 20, 4) && serialized(hdus) == bytes
            end
            #  the name is kept when the image is changed, since cfitsio has it, and is that of the standard when the image is written for it
            hdus = fits(path)
            hdus[2].data[1] = 7
            @test fits(IOBuffer(serialized(hdus)))[2].cards["ZCMPTYPE"] == "RICE_ONE"
            converted = fits(IOBuffer(serialized(fits(path); standard = :fitsv4)))[2]
            @test converted.cards["ZCMPTYPE"] == "RICE_1" && converted.data == smooth(Int16, 20, 4)
            #  the standard does not have the name
            text = fits(path; standard = :fitsv4)
            @testthrows ArgumentError "read as RICE_1 with standard = :cfitsio" text[2].data
        end

        @testset "each standard has its own behaviour" begin
            image = smooth(Int16, 20, 10)
            primary = FITSFiles.HDU(Int16[], missing)
            file(hdu; kwds...) = write(path, [primary, hdu]; kwds...)
            #  the file of an HDU whose cards are changed, which cfitsio's files have
            function altered(changes...)
                #  (the file is written again from data that are in memory)
                hdu = fits(path; access = :memory)[2]
                cards = getfield(hdu, :cards)
                for (key, value) in changes
                    cards[key] = value
                end
                hdu.data[1] += one(eltype(hdu.data))
                hdu.data[1] -= one(eltype(hdu.data))
                file(hdu)
            end

            @testset "the name RICE_ONE" begin
                relabelled("RICE_ONE")
                @test_logs (:warn, r"the name that cfitsio has for RICE_1") match_mode = :any fits(path; standard = :fitsv4)
                @test_logs fits(path)
                #  :lenient reads it, whatever the header records
                file(FITSFiles.HDU(Z, image); standard = :fitsv4)
                bytes = read(path)
                k = findfirst(Vector{UInt8}("'RICE_1'  "), bytes)
                bytes[k] = Vector{UInt8}("'RICE_ONE'")
                write(path, bytes)
                @test_logs (:warn, r"the name that cfitsio has") match_mode = :any fits(path)
                @testthrows ArgumentError "cannot be decompressed" silently(() -> fits(path))[2].data
                @test (@test_logs fits(path; standard = :lenient))[2].data == image
                @test (@test_logs fits(path; standard = :lenient, access = :memory))[2].data == image
            end

            @testset "SMOOTH and a negative SCALE of H-compress (Table 39)" begin
                pixels_ = smooth(Int32, 32, 32)
                plain = roundtrip(pixels_; compression = FITSFiles.HCompress(; scale = 8)).data
                smoothed = roundtrip(pixels_; compression = FITSFiles.HCompress(; scale = 8, smooth = true)).data
                @test smoothed != plain
                hdus = @test_logs (:warn, r"SMOOTH is 1, a parameter of cfitsio") match_mode = :any fits(path; standard = :fitsv4)
                @test silently(() -> hdus[2].data) == plain
                @test (@test_logs fits(path))[2].data == smoothed
                divided = roundtrip(pixels_; compression = FITSFiles.HCompress(; divisor = 8)).data
                hdus = @test_logs (:warn, r"SCALE is -8") match_mode = :any fits(path; standard = :fitsv4)
                @test silently(() -> hdus[2].data) == divided
                @test (@test_logs fits(path))[2].data == divided
            end

            @testset "numbers that are character strings (Tables 37 and 39)" begin
                roundtrip(image)
                altered("ZVAL1" => "32", "ZVAL2" => "2")
                @test (@test_logs fits(path))[2].data == image
                hdus = @test_logs (:warn, r"ZVAL1, ZVAL2 are character strings") match_mode = :any fits(path; standard = :fitsv4)
                @test silently(() -> hdus[2].data) == image
                converted = silently(() -> fits(IOBuffer(serialized(fits(path); standard = :fitsv4))))[2]
                @test (converted.cards["ZVAL1"], converted.cards["ZVAL2"]) == (32, 2) && converted.data == image
            end

            @testset "the column UNCOMPRESSED_DATA" begin
                cards = Card{<:Any}[Card("ZIMAGE", true), Card("ZBITPIX", 16), Card("ZNAXIS", 1), Card("ZNAXIS1", 3), Card("ZCMPTYPE", "RICE_1"), Card("ZNAME1", "BLOCKSIZE"), Card("ZVAL1", 32), Card("ZNAME2", "BYTEPIX"), Card("ZVAL2", 2)]
                table = (COMPRESSED_DATA = [UInt8[]], UNCOMPRESSED_DATA = [Int16[4, 5, 6]])
                write(path, [primary, FITSFiles.HDU(FITSFiles.Bintable, table, cards; variable = (; COMPRESSED_DATA = "P", UNCOMPRESSED_DATA = "P"))])
                @test (@test_logs fits(path))[2].data == [4, 5, 6]
                hdus = @test_logs (:warn, r"UNCOMPRESSED_DATA of cfitsio is not one of the columns") match_mode = :any fits(path; standard = :fitsv4)
                @testthrows inloop "read with standard = :cfitsio" hdus[2].data
                #  :lenient reads it, whatever the header records
                write(path, [primary, FITSFiles.HDU(FITSFiles.Bintable, table, [cards; Card("STANDARD", "fitsv4")]; variable = (; COMPRESSED_DATA = "P", UNCOMPRESSED_DATA = "P"))])
                @test (@test_logs fits(path; standard = :lenient))[2].data == [4, 5, 6]
            end

            @testset "the shift of the unsigned 16-bit integers of PLIO" begin
                high, low = UInt16[40000 32768; 50000 65535], UInt16[2 3; 4 32767]
                for unsigned in (high, low)
                    @test roundtrip(unsigned; compression = PLIO(npix = 1)).data == unsigned
                    hdus = @test_logs (:warn, r"cfitsio adds 32768") match_mode = :any fits(path; standard = :fitsv4)
                    if unsigned == high
                        @testthrows inloop "cfitsio shifts the integers" hdus[2].data
                    else
                        @test hdus[2].data == unsigned .+ 0x8000
                    end
                end
                #  the standard compresses the stored integers, which are not negative for the values of 32768 and more
                @test roundtrip(high; compression = PLIO(npix = 1), standard = :fitsv4).data == high
                @test (@test_logs fits(path))[2].data == high
                made = FITSFiles.HDU(Z, low; compression = PLIO(npix = 1), standard = :fitsv4)
                @testthrows ArgumentError "whose stored integers are negative" file(made)
            end

            @testset "Rice of 64-bit integers" begin
                large = Int64[typemax(Int64) 0; -1 7]
                file(FITSFiles.HDU(Z, large; compression = Rice{Int64}(npix = 1), standard = :fitsv4))
                @test_logs fits(path)
                @test_logs (:warn, r"BYTEPIX is 8, but cfitsio has no Rice") match_mode = :any fits(path; standard = :cfitsio)
                @test silently(() -> fits(path; standard = :cfitsio)[2].data) == large
            end
        end

        @testset "a file of an image of an algorithm that is not known is read (Table 36)" begin
            bytes = relabelled("FOO")
            @test_logs (:warn, r"ZCMPTYPE is \"FOO\"") match_mode = :any fits(path)
            for source in readers(bytes)
                hdus = silently(source)
                @test length(hdus) == 3 && size(hdus[2]) == (20, 4) && hdus[3].data == [1, 2, 3]
                @testthrows ArgumentError "cannot be decompressed: ZCMPTYPE is \"FOO\"" hdus[2].data
                @testthrows ArgumentError "cannot be decompressed" FITSFiles.HDU(hdus[2])
                @testthrows ArgumentError "Use strict = false" serialized(hdus)
                @test silently(() -> serialized(hdus; strict = false)) == bytes
            end
        end

        ####    The header of Sect. 10.1

        #  overwrite the card of the keyword `key` of the bytes of a file with `card`
        function patch!(bytes, key, card)
            k = first(findfirst(Vector{UInt8}(rpad(key, 8) * "="), bytes))
            bytes[k:k + 79] = codeunits(rpad(card, 80))
            bytes
        end
        framed(data, cards = missing; kwds...) = [FITSFiles.HDU(Int16[], missing), FITSFiles.HDU(Z, data, cards; kwds...), FITSFiles.HDU(FITSFiles.Image, Int16[1, 2, 3])]

        @testset "the WCS of a compressed image has the axes of the image (Sect. 10.1.1)" begin
            axescards(n) = Card{<:Any}[card for i in 1:n for card in (Card("CTYPE$i", "PIX$i"), Card("CRVAL$i", 10.0i), Card("CDELT$i", 2.0))]
            #  (the table of the tiles has 2 axes, and the image has fewer, as many, or more, than it, and more than the keywords of its WCS)
            for (shape, n) in (((10,), 1), ((10, 8), 2), ((10, 8, 3), 2))
                plain = fits(IOBuffer(serialized([FITSFiles.HDU(zeros(Int16, shape), axescards(n))])))[1]
                hdu = fits(IOBuffer(serialized(framed(zeros(Int16, shape), axescards(n)))))[2]
                pixel = collect(1.0:length(shape))
                for wcs in (hdu.wcs.default, FITSFiles.WCS(hdu), FITSFiles.HDU(hdu).wcs.default)
                    @test wcs.naxes == length(shape) && wcs(pixel) == plain.wcs.default(pixel)
                end
            end
            #  a WCS that is given to a compressed image
            spectrum = FITSFiles.WCS(; ctype = ["WAVE"], crpix = [1.0], crval = [500.0], cdelt = [0.5])
            hdu = fits(IOBuffer(serialized(framed(Float32.(1:10); wcs = spectrum))))[2]
            @test hdu.wcs.default.naxes == 1 && hdu.wcs.default([3.0]) == [501.0] && !haskey(hdu.cards, "CTYPE2")
        end

        @testset "a quantization or masks that are not known are a warning (Sects. 10.2.1 and 10.2.2)" begin
            floats = Float32[sin(i + j) for i in 1:40, j in 1:8]
            holes = Union{Missing, Int16}[i == 3 ? missing : Int16(i + j) for i in 1:40, j in 1:8]
            lossy = FITSFiles.HCompress(; scale = 2)
            for (hdus, key, old) in ((framed(floats), "ZQUANTIZ", "'SUBTRACTIVE_DITHER_1'"),
                    (framed(holes, Card{<:Any}[Card("BLANK", -1)]; compression = lossy, tile = (40, 8)), "ZMASKCMP", "'PLIO_1'  "))
                bytes = serialized(hdus)
                k = findfirst(Vector{UInt8}(old), bytes)
                bytes[k] = codeunits(rpad("'FOO'", length(k)))
                write(path, bytes)
                @test_logs (:warn, Regex("$key is \"FOO\"")) match_mode = :any fits(path)
                for source in readers(bytes)
                    got = silently(source)
                    @test length(got) == 3 && size(got[2]) == (40, 8) && got[3].data == [1, 2, 3]
                    @testthrows ArgumentError "cannot be decompressed: $key is \"FOO\"" got[2].data
                    @testthrows ArgumentError "Use strict = false" serialized(got)
                    @test silently(() -> serialized(got; strict = false)) == bytes
                end
                #  an HDU that is made from the cards is not compressed with what is not known
                cards = silently(() -> fits(path))[2].cards
                made = silently(() -> FITSFiles.HDU(Z, missing, cards))
                @testthrows ArgumentError "cannot be decompressed" silently(() -> serialized([FITSFiles.HDU(Int16[], missing), made]; strict = false))
            end
            #  an image that has no quantized values, or no masks, is read
            image = smooth(Int16, 20, 4)
            for key in ("ZQUANTIZ", "ZMASKCMP")
                bytes = patch!(serialized(framed(image)), "STANDARD", rpad(key, 8) * "= 'FOO'")
                @test silently(() -> fits(IOBuffer(bytes)))[2].data == image
            end
        end

        @testset "the name that cfitsio gives a compressed image is not restored by cfitsio" begin
            image = smooth(Int16, 20, 4)
            for (standard, name, restored) in ((:cfitsio, "COMPRESSED_IMAGE", nothing), (:cfitsio, "SCI", "SCI"),
                    (:fitsv4, "COMPRESSED_IMAGE", "COMPRESSED_IMAGE"), (:fitsv4, "SCI", "SCI"))
                hdu = fits(IOBuffer(serialized(framed(image, Card{<:Any}[Card("EXTNAME", name)]; standard))))[2]
                @test hdu.cards["EXTNAME"] == name && get(FITSFiles.HDU(hdu).cards, "EXTNAME", nothing) == restored
            end
        end

        @testset "an image of no axes has no data (Sect. 7.1.1)" begin
            #  (the table has rows, or none, and its bytes are copied)
            for image in (Int16[1, 2, 3], Int16[])
                bytes = silently(() -> serialized(framed(image); strict = false))
                patch!(bytes, "ZNAXIS", "ZNAXIS  =                    0")
                patch!(bytes, "ZNAXIS1", "")
                patch!(bytes, "ZTILE1", "")
                write(path, bytes)
                for source in (readers(bytes)..., () -> fits(IOBuffer(bytes); access = :memory))
                    got = silently(source)
                    @test ismissing(got[2].data) && size(got[2]) == () && got[3].data == [1, 2, 3]
                    restored = FITSFiles.HDU(got[2])
                    @test restored isa FITSFiles.HDU{FITSFiles.Image} && ismissing(restored.data) && restored.cards["NAXIS"] == 0
                    @test silently(() -> serialized(got; strict = false)) == bytes
                end
                @test ismissing(silently(() -> FITSFiles.HDU(Z, missing, fits(path)[2].cards)).data)
            end
        end

        @testset "the keywords of the original are of one HDU (Sect. 10.1.2)" begin
            image = smooth(Int16, 20, 4)
            cards = vcat(Card{<:Any}[card for card in FITSFiles.HDU(Z, image).cards], Card{<:Any}[Card("ZSIMPLE", true), Card("ZTENSION", "IMAGE")])
            both = @test_logs (:warn, r"ZSIMPLE of a primary array, and ZTENSION of an IMAGE extension") match_mode = :any FITSFiles.HDU(Z, image, cards)
            hdus = [FITSFiles.HDU(Int16[], missing), both]
            @testthrows ArgumentError "of an IMAGE extension" serialized(hdus)
            bytes = silently(() -> serialized(hdus; strict = false))
            got = silently(() -> fits(IOBuffer(bytes)))[2]
            @test got.data == image && FITSFiles.HDU(got) isa FITSFiles.HDU{FITSFiles.Primary}
        end

        ####    The undefined pixels of integer images

        #  the images of a file read into memory, whose data are compressed again when it is written
        inmemory(bytes; kwds...) = (fits(path; access = :memory, kwds...), fits(IOBuffer(bytes); kwds...))
        #  write an image of 8×4 pixels of the type `T`, whose tiles are its columns, which has the value `marks[1]` at (3, 2) and `marks[2]` at (5, 3)
        function tiled(T, marks, cards...; columns = (;))
            values = T[10j + i for i in 1:8, j in 1:4]
            values[3, 2], values[5, 3] = marks
            header = Card{<:Any}[Card("ZIMAGE", true), Card("ZBITPIX", 8sizeof(T)), Card("ZNAXIS", 2), Card("ZNAXIS1", 8), Card("ZNAXIS2", 4), Card("ZTILE1", 8), Card("ZTILE2", 1),
                Card("ZCMPTYPE", "GZIP_1"), cards...]
            data = merge((COMPRESSED_DATA = [FITSFiles.encode(Gzip{T}(), values[:, j]) for j in 1:4],), columns)
            write(path, serialized([FITSFiles.HDU(Int16[], missing), FITSFiles.HDU(FITSFiles.Bintable, data, header; variable = (COMPRESSED_DATA = "P",))]))
            values
        end
        undefinedat(data) = Tuple.(findall(ismissing, data))

        @testset "ZBLANK of an integer image is read as cfitsio reads it (Sect. 10.1.3)" begin
            first_, second = (3, 2), (5, 3)
            none = Tuple{Int, Int}[]
            for T in (UInt8, Int16, Int32)
                a, b = T == UInt8 ? (7, 9) : (-7, -9)
                #  (the pixels that are undefined for :cfitsio and for :fitsv4, the BLANK of the image that is restored by :cfitsio, and whether :cfitsio says what it does)
                for (cards, columns, cfitsio, fitsv4, restored, said) in (
                        ((Card("ZBLANK", a),), (;), [first_], none, a, true),
                        ((Card("BLANK", b), Card("ZBLANK", a)), (;), [first_], [second], a, true),
                        ((Card("BLANK", a), Card("ZBLANK", a)), (;), [first_], [first_], a, false),
                        ((), (ZBLANK = Int32[a, a, b, a],), [first_, second], none, Int(T <: Signed ? typemin(T) : typemax(T)), true),
                        ((Card("BLANK", b),), (ZBLANK = Int32[a, a, a, a],), [first_, second], [second], b, true),
                        ((Card("BLANK", b), Card("ZBLANK", a)), (ZBLANK = Int32[b, b, b, b],), [second], [second], b, true))
                    values = tiled(T, (a, b), cards...; columns)
                    bytes = read(path)
                    if said
                        @test_logs (:warn, r"pixels of ZBLANK are read as undefined, as cfitsio") fits(path)
                    else
                        @test_logs fits(path)
                    end
                    #  the standard has BLANK, so nothing is said of it
                    @test_logs fits(path; standard = :fitsv4)
                    for (standard, undefined) in ((:cfitsio, cfitsio), (:fitsv4, fitsv4))
                        hdus = silently(() -> fits(path; standard))
                        image = hdus[2].data
                        @test undefinedat(image) == undefined && all(k -> ismissing(image[k]) || image[k] == values[k], eachindex(values))
                        #  the restored image has the BLANK of the pixels, and no ZBLANK
                        plain = FITSFiles.HDU(hdus[2])
                        blank = standard == :cfitsio ? restored : get(hdus[2].cards, "BLANK", nothing)
                        @test isequal(plain.data, image) && get(plain.cards, "BLANK", nothing) == blank && !haskey(plain.cards, "ZBLANK")
                        #  an image that is not changed is copied
                        @test silently(() -> serialized(silently(() -> fits(path; standard)))) == bytes
                        #  one that is changed keeps BLANK and ZBLANK, but those of a column, which is not written, are BLANK, which both standards read the same
                        hdus[2].data[1] = 12
                        changed = serialized(hdus)
                        keys_ = isempty(columns) ? (get(hdus[2].cards, "BLANK", nothing), get(hdus[2].cards, "ZBLANK", nothing)) : (blank, nothing)
                        for other in (isempty(columns) ? (standard,) : (:cfitsio, :fitsv4))
                            again = silently(() -> fits(IOBuffer(changed); standard = other))[2]
                            @test isequal(again.data, hdus[2].data) && (get(again.cards, "BLANK", nothing), get(again.cards, "ZBLANK", nothing)) == keys_
                        end
                    end
                    #  an image that is read into memory, and compressed again, is written as it was read, but for the column, which is not written
                    for standard in (:cfitsio, :fitsv4)
                        isempty(columns) || continue
                        tiled(T, (a, b), cards..., Card("STANDARD", String(standard)))
                        bytes = read(path)
                        for hdus in silently(() -> inmemory(bytes))
                            @test silently(() -> serialized(hdus)) == bytes
                        end
                    end
                end
            end
        end

        @testset "ZBLANK of an integer image with another standard, BZERO, and range" begin
            none = Tuple{Int, Int}[]
            #  the pixels of an image that is converted stay undefined
            tiled(Int16, (-7, -9), Card("ZBLANK", -7))
            for (source, target) in ((:cfitsio, :fitsv4), (:fitsv4, :cfitsio))
                hdus = silently(() -> fits(path; standard = source))
                converted = fits(IOBuffer(serialized(hdus; standard = target)))[2]
                @test undefinedat(converted.data) == (source == :cfitsio ? [(3, 2)] : none) && !haskey(converted.cards, "ZBLANK")
            end
            #  an image that is read into memory and converted has BLANK only if the standards differ
            for (blank, kept) in ((-9, false), (-7, true))
                tiled(Int16, (-7, -9), Card("BLANK", blank), Card("ZBLANK", -7))
                for (source, target) in ((:cfitsio, :fitsv4), (:fitsv4, :cfitsio)), hdus in silently(() -> inmemory(read(path); standard = source))
                    converted = silently(() -> fits(IOBuffer(serialized(hdus; standard = target)); standard = target))[2]
                    @test isequal(converted.data, hdus[2].data) && haskey(converted.cards, "ZBLANK") == kept
                end
            end
            #  ZBLANK is of the values that are stored, which those of unsigned integers are offset from
            tiled(Int16, (-7, -9), Card("BZERO", 32768), Card("ZBLANK", -7))
            image = silently(() -> fits(path))[2].data
            @test undefinedat(image) == [(3, 2)] && image[1, 1] == 11 + 32768
            #  a ZBLANK that is not a value of the type is not used, rather than its low bits, and BLANK is
            for (cards, undefined) in (((Card("ZBLANK", 65529),), none), ((Card("BLANK", -9), Card("ZBLANK", 65529)), [(5, 3)]))
                tiled(Int16, (-7, -9), cards...)
                @test_logs (:warn, r"ZBLANK is 65529, which is not a value of the type Int16") fits(path)
                @test_logs fits(path; standard = :fitsv4)
                @test undefinedat(silently(() -> fits(path))[2].data) == undefined
                #  (and it is kept)
                tiled(Int16, (-7, -9), cards..., Card("STANDARD", "cfitsio"))
                bytes = read(path)
                for hdus in silently(() -> inmemory(bytes))
                    @test silently(() -> serialized(hdus)) == bytes
                end
            end
            #  an HDU that is made from cards that have ZBLANK is written with it, and with BLANK for the standard, which does not use ZBLANK
            cards = Card{<:Any}[card for card in FITSFiles.HDU(Z, Int16[1 2; 3 4]).cards]
            push!(cards, Card("ZBLANK", -7))
            values = Union{Missing, Int16}[1 missing; 3 4]
            made = @test_logs (:warn, r"pixels of ZBLANK are read as undefined") FITSFiles.HDU(Z, values, cards)
            written = silently(() -> fits(IOBuffer(serialized([FITSFiles.HDU(Int16[], missing), made]))))[2]
            @test isequal(written.data, values) && written.cards["ZBLANK"] == -7 && !haskey(written.cards, "BLANK")
            text = fits(IOBuffer(serialized([FITSFiles.HDU(Int16[], missing), made]; standard = :fitsv4)))[2]
            @test isequal(text.data, values) && text.cards["BLANK"] == -7 && !haskey(text.cards, "ZBLANK")
        end
    end

    @testset "an image that is read into memory is written as it was read, unless its data are changed" begin
        silently(f) = Base.CoreLogging.with_logger(f, Base.CoreLogging.NullLogger())
        serialized(hdus; kwds...) = (io = IOBuffer(); write(io, hdus; kwds...); take!(io))
        path = joinpath(mktempdir(), "a.fits")
        #  the bytes of the file of another program, whose header has no STANDARD: its card is taken away, and a blank card follows END
        function bare(bytes)
            isat(k, text) = view(bytes, k:k + length(text) - 1) == codeunits(text)
            k = first(k for k in 1:80:length(bytes) if isat(k, "STANDARD"))
            e = first(e for e in k:80:length(bytes) if isat(e, "END "))
            vcat(bytes[1:k - 1], bytes[k + 80:e + 79], fill(0x20, 80), bytes[e + 80:end])
        end
        ints = Int16[(i * j) % 97 for i in 1:20, j in 1:12]
        #  (quantized values are not those that are compressed again, so that the image would not be the same)
        floats = Float32[sin(i * j) + i / 10 for i in 1:20, j in 1:12]
        for values in (ints, floats)
            write(path, [FITSFiles.HDU(Int16[], missing), FITSFiles.HDU(FITSFiles.ZImage, values)])
            bytes = bare(read(path))
            write(path, bytes)
            for source in (() -> fits(path; access = :memory), () -> fits(IOBuffer(bytes)))
                hdus = source()
                #  before and after the data are accessed
                @test serialized(hdus) == bytes
                data = hdus[2].data
                @test serialized(hdus) == bytes && FITSFiles.mapdata(hdus[2]) === data
                #  data that are changed are compressed again, and so are those that are written with another standard
                converted = fits(IOBuffer(serialized(hdus; standard = :fitsv4)))[2]
                @test converted.cards["STANDARD"] == "fitsv4" && size(converted.data) == size(values)
                data[1] = 50
                changed = fits(IOBuffer(serialized(hdus)))[2]
                @test changed.cards["STANDARD"] == "cfitsio" && isapprox(changed.data[1], 50; atol = 1)
            end
        end
        #  the data do not depend on the file, which can be written over, and removed
        write(path, [FITSFiles.HDU(Int16[], missing), FITSFiles.HDU(FITSFiles.ZImage, floats)])
        bytes = bare(read(path))
        write(path, bytes)
        hdus = fits(path; access = :memory)
        write(path, hdus)
        @test read(path) == bytes
        rm(path)
        @test serialized(hdus) == bytes
        #  a fill that is not zeros is written as it is
        filled = copy(bytes)
        filled[end] = 0x01
        hdus = @test_logs (:warn, r"fill is written as it is") fits(IOBuffer(filled))
        @test serialized(hdus) == filled
        #  and a file that ends before the end of its data is an error when it is read
        @test_throws ArgumentError silently(() -> fits(IOBuffer(bytes[1:end - 2880])))
    end

    @testset "ZHECKSUM and ZDATASUM of an image that is compressed again (Sect. 10.1.1)" begin
        HDU, Image, ZImage, Card = FITSFiles.HDU, FITSFiles.Image, FITSFiles.ZImage, FITSFiles.Card
        #  the file of the HDUs, whose sums are those that the headers say when it is read
        function tofile(hdus; kwds...)
            file = joinpath(mktempdir(), "s.fits")
            write(file, hdus; kwds...)
            file
        end
        verified(hdu) = @test_logs min_level = FITSFiles.Logging.Warn fits(tofile([HDU(Int16[], missing), hdu]); checksum = true)
        original = fits(tofile([HDU(Int16[], missing), HDU(Image, Int16[i + j for i in 1:20, j in 1:10])]; checksum = true))[2]
        hdu = fits(tofile([HDU(Int16[], missing), HDU(ZImage, original)]))[2]
        @test hdu.cards["ZDATASUM"] == original.cards["DATASUM"] && hdu.cards["ZHECKSUM"] == original.cards["CHECKSUM"]
        verified(HDU(hdu))
        #  the sums of an image whose data were changed are those of the image that is restored
        hdu.data[1] = 1000
        for checksum in (false, true)
            changed = fits(tofile([HDU(Int16[], missing), hdu]; checksum))[2]
            @test changed.cards["ZDATASUM"] != original.cards["DATASUM"]
            verified(HDU(changed))
        end
        #  and those of a quantized image that was made, if they are asked for
        made = HDU(ZImage, Float32[sin(i / 3) + j for i in 1:20, j in 1:10], Card{<:Any}[Card("CHECKSUM", "x"), Card("DATASUM", "1")])
        verified(HDU(fits(tofile([HDU(Int16[], missing), made]; checksum = true))[2]))
    end

    @testset "a keyword standard that is not that which STANDARD records is a warning" begin
        HDU, ZImage, ZTable = FITSFiles.HDU, FITSFiles.ZImage, FITSFiles.ZTable
        Warn = FITSFiles.Logging.Warn
        bytes(hdus) = (io = IOBuffer(); write(io, hdus); take!(io))
        pixels = Float32[sinpi(i / 17) + j / 7 for i in 1:64, j in 1:16]
        table = (; x = Float32[sinpi(i / 17) for i in 1:100])
        for (type, data) in ((ZImage, pixels), (ZTable, table)), (made, other) in ((:cfitsio, :fitsv4), (:fitsv4, :cfitsio)), access in (:lazy, :memory)
            input = bytes([HDU(Int16[], missing), HDU(type, data; standard = made)])
            reread(; kwds...) = fits(IOBuffer(input); access, kwds...)
            message = Regex("STANDARD records that the HDU follows standard = :$made, but standard = :$other is given")
            hdus = @test_logs (:warn, message) match_mode = :any reread(standard = other)
            #  the keyword is followed, and an HDU that is not changed is written as it was read
            @test hdus[2].standard == FITSFiles.Standard(other)
            @test @test_logs(min_level = Warn, bytes(hdus)) == input
            #  the standard of the header, given or not, is no warning
            @test_logs min_level = Warn reread()
            @test_logs min_level = Warn reread(standard = made)
        end
        #  neither is a keyword for a header that records none, e.g., that of an image that is not compressed
        plain = bytes([HDU(Int16[1, 2])])
        for standard in (:cfitsio, :fitsv4)
            @test_logs min_level = Warn fits(IOBuffer(plain); standard)
        end
    end

    @testset "Rice block sizes of Table 37 with standard = :fitsv4" begin
        HDU, ZImage, Rice = FITSFiles.HDU, FITSFiles.ZImage, FITSFiles.Rice
        pixels = Int16[i + j for i in 1:64, j in 1:4]
        for blocksize in (8, 16, 32, 64)
            io = IOBuffer()
            write(io, [HDU(Int16[], missing), HDU(ZImage, pixels; compression = Rice{Int16}(; blocksize, npix = 1))])
            #  (a file that has no STANDARD, as those of others)
            input = take!(io)
            k = first(findfirst(Vector{UInt8}("STANDARD="), input))
            input[k:k + 7] = codeunits("HIDDEN  ")
            @test @test_logs(min_level = FITSFiles.Logging.Warn, fits(IOBuffer(input))[2].data) == pixels
            if blocksize in (16, 32)
                @test @test_logs(min_level = FITSFiles.Logging.Warn, fits(IOBuffer(input); standard = :fitsv4)[2].data) == pixels
            else
                hdus = @test_logs (:warn, Regex("block size of the Rice compression is $blocksize ")) match_mode = :any fits(IOBuffer(input); standard = :fitsv4)
                @test hdus[2].data == pixels
            end
        end
    end

    @testset "standard = :lenient reads whatever can be read, with no warnings" begin
        HDU, Image, ZImage, ZTable, Card = FITSFiles.HDU, FITSFiles.Image, FITSFiles.ZImage, FITSFiles.ZTable, FITSFiles.Card
        Warn = FITSFiles.Logging.Warn
        silently(f) = Base.CoreLogging.with_logger(f, Base.CoreLogging.NullLogger())
        bytes(hdus) = (io = IOBuffer(); silently(() -> write(io, hdus; strict = false)); take!(io))
        pixels = Float32[sinpi(i / 17) + j / 7 for i in 1:64, j in 1:16]
        table = (; x = Float32[sinpi(i / 17) for i in 1:100])
        bad = Card{<:Any}[Card("BUNIT", "BOGUS")]
        hdus = silently(() -> [HDU(Float32[1, 2], bad), HDU(Image, Float32[1, 2], bad), HDU(ZImage, pixels, bad; standard = :fitsv4), HDU(ZTable, table)])
        input = bytes(hdus)
        #  a number with a lower-case exponent, which is an invalid card with :fitsv4, and a unit of AIPS
        cards = Card{<:Any}[Card("EXPTIME", 1.5), Card("BUNIT", "JY")]
        lower = bytes([HDU(Float32[1], cards)])
        k = findfirst(codeunits("  1.5 "), lower)
        lower[k] = codeunits("1.5e3 ")
        path = joinpath(mktempdir(), "lenient.fits")
        write(path, input)
        for source in (() -> IOBuffer(input), () -> path), access in (:lazy, :memory)
            @test_logs (:warn, r"BUNIT") match_mode = :any fits(source(); access)
            read_ = @test_logs min_level = Warn fits(source(); access, standard = :lenient)
            #  each HDU has the standard of its header, and its data, which are read quietly when they are accessed
            @test [hdu.standard for hdu in read_[3:4]] == [FITSFiles.FITSv4(), FITSFiles.CFITSio()]
            @test @test_logs(min_level = Warn, isapprox(read_[3].data, pixels; atol = 0.1)) && @test_logs(min_level = Warn, size(read_[4].data.x) == (100,))
            #  what is not changed is written as it was read
            @test bytes(read_) == input
        end
        @test_logs min_level = Warn read(IOBuffer(input), HDU; standard = :lenient)
        @test_logs min_level = Warn fits(IOBuffer(lower); standard = :lenient)
        @test silently(() -> fits(IOBuffer(lower); standard = :lenient))[1].cards["EXPTIME"] == 1500
        #  data that are cut short cannot be read
        @test_throws ArgumentError fits(IOBuffer(input[1:2881]); standard = :lenient, access = :memory)
        #  the warnings of the checksums, which are asked for, are logged
        summed = IOBuffer()
        silently(() -> write(summed, [HDU(Int16[1, 2])]; checksum = true))
        wrong = take!(summed)
        wrong[2881] = 0x01
        @test_logs (:warn, r"DATASUM|CHECKSUM") match_mode = :any fits(IOBuffer(wrong); standard = :lenient, checksum = true)
        #  it is a keyword of reading
        @test_throws "keyword of `fits` and `read`" HDU(ZImage, pixels; standard = :lenient)
        @test_throws "keyword of `fits` and `read`" write(IOBuffer(), hdus[1]; standard = :lenient)
    end
end
