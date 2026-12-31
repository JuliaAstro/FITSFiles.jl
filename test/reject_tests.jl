@testset "Headers that CFITSIO does not open" begin
    record(text) = text * " "^(80 - ncodeunits(text))
    value(key, text) = record(rpad(key, 8) * "= " * lpad(text, 20))
    bytesof(hdus...) = (buffer = IOBuffer(); write(buffer, collect(hdus)); take!(buffer))
    rewritten(hdus; kwds...) = (buffer = IOBuffer(); write(buffer, hdus; kwds...); take!(buffer))
    reading(bytes; kwds...) = Base.CoreLogging.with_logger(() -> fits(IOBuffer(bytes); kwds...), Base.CoreLogging.NullLogger())
    #  the file with the records of its last header changed by `f`
    function changed(f, bytes)
        records = [String(bytes[i:i+79]) for i in 1:80:length(bytes)-79]
        start = findlast(r -> startswith(r, "SIMPLE  ") || startswith(r, "XTENSION"), records)
        stop = findnext(startswith("END     "), records, start)
        header = join([f(records[start:stop-1]); record("END")])
        vcat(bytes[1:80(start-1)], codeunits(header * " "^mod(-sizeof(header), 2880)), bytes[2880cld(80stop, 2880)+1:end])
    end
    at(records, key) = findfirst(r -> rstrip(r[1:8]) == key, records)
    #  the records with the record of a keyword changed by `f`
    function altered(f, key)
        records -> begin
            new = copy(records)
            j = at(new, key)
            new[j] = f(new[j])
            new
        end
    end
    #  the number with a tab after it, or before it
    after(key) = altered(r -> r[1:30] * "\t" * r[32:end], key)
    before(key) = altered(r -> r[1:10] * "\t" * r[12:end], key)
    lowered(key) = altered(r -> lowercase(r[1:8]) * r[9:end], key)
    setting(key, text) = altered(_ -> value(key, text), key)
    without(key) = records -> filter(r -> rstrip(r[1:8]) != key, records)
    function swapped(a, b)
        records -> begin
            new = copy(records)
            i, j = at(new, a), at(new, b)
            new[i], new[j] = new[j], new[i]
            new
        end
    end

    primary = bytesof(HDU(Primary, Int16[1 2; 3 4]))
    image = bytesof(HDU(Primary), HDU(Image, Int16[1 2; 3 4]))
    bintable = bytesof(HDU(Primary), HDU(Bintable, (x = Int16[1, 2], y = Int16[3, 4])))
    ascii = bytesof(HDU(Primary), HDU(Table, (x = [1, 2], y = [3, 4])))
    zipped = bytesof(HDU(Primary), HDU(ZImage, Int16[1 2; 3 4]))
    packed = bytesof(HDU(Primary), HDU(ZTable, (x = Int16[1, 2], y = Int16[3, 4])))

    @testset "rejected with :cfitsio only: $name" for (name, bytes, change) in (
            ("BITPIX after NAXIS", primary, swapped("BITPIX", "NAXIS")),
            ("NAXIS2 before NAXIS1", primary, swapped("NAXIS1", "NAXIS2")),
            ("SIMPLE not first", primary, swapped("SIMPLE", "BITPIX")),
            ("TFIELDS before PCOUNT", bintable, swapped("TFIELDS", "PCOUNT")),
            ("TFIELDS missing", bintable, without("TFIELDS")),
            ("NAXIS1 wider", bintable, setting("NAXIS1", "6")),
            ("lower-case BITPIX", primary, lowered("BITPIX")),
            ("lower-case NAXIS1", primary, lowered("NAXIS1")),
            ("lower-case TFORM1", bintable, lowered("TFORM1")),
            ("lower-case TBCOL1", ascii, lowered("TBCOL1")),
            ("lower-case TFORM1 of a compressed table", packed, lowered("TFORM1")),
            ("lower-case TTYPE1 of a compressed image", zipped, lowered("TTYPE1")),
            ("tab after BITPIX", primary, after("BITPIX")),
            ("tab after NAXIS1", image, after("NAXIS1")),
            ("tab after GCOUNT", bintable, after("GCOUNT")),
            ("tab after TBCOL1", ascii, after("TBCOL1")),
            ("tab after ZBITPIX", zipped, after("ZBITPIX")),
            ("tab after ZVAL1", zipped, after("ZVAL1")),
            ("tab after ZTILELEN", packed, after("ZTILELEN")),
            ("tab after ZPCOUNT", packed, after("ZPCOUNT")))
        file = changed(change, bytes)
        @test_throws ArgumentError reading(file)
        @test_throws ArgumentError reading(file; standard = :cfitsio)
        @test length(reading(file; standard = :lenient)) == length(reading(bytes))
        @test length(reading(file; standard = :fitsv4)) == length(reading(bytes))
    end

    @testset "read with :cfitsio: $name" for (name, bytes, change) in (
            ("tab after SIMPLE", primary, after("SIMPLE")),
            ("tab before BITPIX", primary, before("BITPIX")),
            ("tab before NAXIS1", primary, before("NAXIS1")),
            ("PCOUNT and GCOUNT of an image out of order", image, swapped("PCOUNT", "GCOUNT")),
            ("tab after NAXIS1 of a table", bintable, after("NAXIS1")),
            ("tab after ZTILE1", zipped, after("ZTILE1")),
            ("lower-case ZBITPIX", zipped, lowered("ZBITPIX")),
            ("lower-case TTYPE1", bintable, lowered("TTYPE1")))
        file = changed(change, bytes)
        @test length(reading(file)) == length(reading(bytes))
    end

    #  CFITSIO reads other values of a quantized image without the name of the column of its scales, so it is read, with a warning
    floats = Float32[10sin(j) + k for j = 1:64, k = 1:4]
    quantized = bytesof(HDU(Primary), HDU(ZImage, floats))
    values = reading(quantized)[2].data
    renamed = changed(lowered("TTYPE2"), quantized)
    hdus = @test_logs (:warn, r"of the column ZSCALE") match_mode = :any fits(IOBuffer(renamed))
    @test hdus[2].data == values
    @test_throws ArgumentError reading(changed(lowered("TTYPE3"), quantized))

    #  CFITSIO runs out of memory on such a table, so it is read, with a warning
    @test_logs (:warn, r"runs out of memory") match_mode = :any fits(IOBuffer(changed(after("NAXIS1"), bintable)))

    @testset "a mandatory card that :fitsv4 does not read is read, with a warning: $name" for (name, change) in (
            ("tab after BITPIX", after("BITPIX")), ("tab after NAXIS1", after("NAXIS1")),
            ("lower-case BITPIX", lowered("BITPIX")), ("tab after SIMPLE", after("SIMPLE")))
        file = changed(change, primary)
        hdus = @test_logs (:warn, r"not of the form of a keyword record") match_mode = :any fits(IOBuffer(file); standard = :fitsv4)
        @test hdus[1].data == Int16[1 2; 3 4]
        @test size(hdus[1]) == (2, 2)
        @test_throws ArgumentError rewritten(hdus)
        @test Base.CoreLogging.with_logger(() -> rewritten(hdus; check = false), Base.CoreLogging.NullLogger()) == file
    end

    @testset "a whole number that is not an integer: $key = $text" for (key, text) in (
            ("BITPIX", "16.0"), ("BITPIX", "'16'"), ("NAXIS1", "2.0"), ("NAXIS1", "'2'"))
        file = changed(setting(key, text), primary)
        @test_throws ArgumentError reading(file)
        hdus = @test_logs (:warn, Regex("$key must be an integer")) match_mode = :any fits(IOBuffer(file); standard = :fitsv4)
        @test hdus[1].data == Int16[1 2; 3 4]
        @test size(hdus[1]) == (2, 2)
        quiet = @test_logs fits(IOBuffer(file); standard = :lenient)
        @test quiet[1].data == Int16[1 2; 3 4]
        @test_throws ArgumentError rewritten(quiet)
        @test Base.CoreLogging.with_logger(() -> rewritten(quiet; check = false), Base.CoreLogging.NullLogger()) == file
    end
    @test_throws ArgumentError reading(changed(setting("BITPIX", "16.5"), primary); standard = :lenient)

    @testset "an IMAGE extension with more than one group" begin
        file = changed(setting("GCOUNT", "2"), image)
        file = vcat(file[1:end-2880], reinterpret(UInt8, hton.(Int16[1, 3, 2, 4, 5, 6, 7, 8])), zeros(UInt8, 2864))
        hdus = @test_logs (:warn, r"GCOUNT is 2") match_mode = :any fits(IOBuffer(file))
        @test hdus[2] isa HDU{Image}
        @test hdus[2].data == Int16[1 2; 3 4]
        @test_throws ArgumentError rewritten(hdus)
        @test Base.CoreLogging.with_logger(() -> rewritten(hdus; check = false), Base.CoreLogging.NullLogger()) == file
        @test reading(file; standard = :fitsv4)[2] isa HDU{Conform}
        @test reading(file; standard = :lenient)[2] isa HDU{Conform}
        @test_throws ArgumentError HDU(Image, Int16[1 2; 3 4], [Card("GCOUNT", 2)])
    end

    #  the data are all there, but CFITSIO cannot read them
    short = primary[1:2880+8]
    hdus = @test_logs (:warn, r"before the end of the last data block") match_mode = :any fits(IOBuffer(short))
    @test hdus[1].data == Int16[1 2; 3 4]
end
