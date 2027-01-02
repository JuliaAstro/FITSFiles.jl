@testset "Headers that CFITSIO does not open" begin
using Logging: with_logger, NullLogger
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
    #  a tab that reaches the number
    reaching(key) = altered(key) do r
        j = findnext(isdigit, r, 11) - 1
        r[1:j-1] * "\t" * r[j+1:end]
    end
    setting(key, text) = altered(_ -> value(key, text), key)
    without(key) = records -> filter(r -> rstrip(r[1:8]) != key, records)
    #  a second record of a keyword, with another value, before or after its own
    copied(key, text, later) = records -> (j = at(records, key); insert!(copy(records), j + later, record(rpad(key, 8) * "= " * text)))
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
            ("tab after ZPCOUNT", packed, after("ZPCOUNT")),
            ("tab before BITPIX", primary, before("BITPIX")),
            ("tab before NAXIS1", primary, before("NAXIS1")),
            ("ZVAL1 missing", zipped, without("ZVAL1")),
            ("ZPCOUNT missing", packed, without("ZPCOUNT")))
        file = changed(change, bytes)
        @test_throws ArgumentError reading(file)
        @test_throws ArgumentError reading(file; standard = :cfitsio)
        @test length(reading(file; standard = :lenient)) == length(reading(bytes))
        @test length(reading(file; standard = :fitsv4)) == length(reading(bytes))
    end

    @testset "read with :cfitsio: $name" for (name, bytes, change) in (
            ("tab after SIMPLE", primary, after("SIMPLE")),
            ("tab that reaches BITPIX", primary, reaching("BITPIX")),
            ("tab that reaches NAXIS1", primary, reaching("NAXIS1")),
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
        @test Base.CoreLogging.with_logger(() -> rewritten(hdus; strict = false), Base.CoreLogging.NullLogger()) == file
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
        @test Base.CoreLogging.with_logger(() -> rewritten(quiet; strict = false), Base.CoreLogging.NullLogger()) == file
    end
    @test_throws ArgumentError reading(changed(setting("BITPIX", "16.5"), primary); standard = :lenient)

    @testset "an IMAGE extension with more than one group" begin
        file = changed(setting("GCOUNT", "2"), image)
        file = vcat(file[1:end-2880], reinterpret(UInt8, hton.(Int16[1, 3, 2, 4, 5, 6, 7, 8])), zeros(UInt8, 2864))
        hdus = @test_logs (:warn, r"GCOUNT is 2") match_mode = :any fits(IOBuffer(file))
        @test hdus[2] isa HDU{Image}
        @test hdus[2].data == Int16[1 2; 3 4]
        @test_throws ArgumentError rewritten(hdus)
        @test Base.CoreLogging.with_logger(() -> rewritten(hdus; strict = false), Base.CoreLogging.NullLogger()) == file
        @test reading(file; standard = :fitsv4)[2] isa HDU{Conform}
        @test reading(file; standard = :lenient)[2] isa HDU{Conform}
        @test_throws ArgumentError HDU(Image, Int16[1 2; 3 4], [Card("GCOUNT", 2)])
    end

    #  the data are all there, but CFITSIO cannot read them
    short = primary[1:2880+8]
    hdus = @test_logs (:warn, r"before the end of the last data block") match_mode = :any fits(IOBuffer(short))
    @test hdus[1].data == Int16[1 2; 3 4]
    @testset "the parameters of a compression are taken by their places, as CFITSIO takes them: $key" for key in ("ZNAME1", "ZNAME2")
        file = changed(without(key), zipped)
        for standard in (:cfitsio, :fitsv4)
            hdus = @test_logs (:warn, Regex("$key is missing")) match_mode = :any fits(IOBuffer(file); standard)
            @test hdus[2].data == Int16[1 2; 3 4]
            @test_throws ArgumentError rewritten(hdus; strict = true)
        end
        hdus = @test_logs fits(IOBuffer(file); standard = :lenient)
        @test hdus[2].data == Int16[1 2; 3 4]
    end

    @testset "a compressed table without the ZCTYPn of a column: $key" for key in ("ZCTYP1", "ZCTYP2")
        both = bytesof(HDU(Primary), HDU(ZTable, (x = Int16[1, 2], y = Int16[3, 4])), HDU(Image, Int16[5 6]))
        records = [String(both[i:i+79]) for i in 1:80:length(both)-79]
        j = findfirst(r -> rstrip(r[1:8]) == key, records)
        file = copy(both)
        file[80(j-1)+1:80j] = codeunits(record("COMMENT"))
        for standard in (:cfitsio, :fitsv4, :lenient), access in (:lazy, :memory)
            hdus = reading(file; standard, access)
            #  the file and its other HDUs are read, but not the data of the table, whose algorithm is not known
            @test hdus[3].data == Int16[5 6] && size(hdus[2]) == (4, 2)
            @test_throws "$key is missing" hdus[2].data
            @test rewritten(hdus; strict = false) == file
        end
        @test_logs (:warn, Regex("$key is missing")) match_mode = :any fits(IOBuffer(file))
        @test_throws ArgumentError rewritten(reading(file))
    end

    @testset "a size with a tab is written as it is: $key" for key in ("BITPIX", "NAXIS", "NAXIS1", "NAXIS2", "PCOUNT", "GCOUNT")
        for bytes in (image, bintable, ascii, zipped, packed), standard in (:fitsv4, :lenient)
            file = changed(after(key), bytes)
            @test rewritten(reading(file; standard); strict = false) == file
        end
        @test_throws ArgumentError rewritten(reading(changed(after(key), bintable); standard = :fitsv4))
    end

    #  A file of random groups of GCOUNT groups of PCOUNT parameters and an array of M values, without some keywords, with the PTYPEn if `named`
    padded(bytes, fill_ = 0x00) = vcat(bytes, fill(fill_, mod(-length(bytes), 2880)))
    headed(records) = padded(codeunits(join([records; record("END")])), 0x20)
    function groups(G, P, M; named = true, missing_ = (), following = false)
        records = [value("SIMPLE", "T"), value("BITPIX", "16"), value("NAXIS", "2"), value("NAXIS1", "0"), value("NAXIS2", "$M"),
            value("GROUPS", "T"), value("PCOUNT", "$P"), value("GCOUNT", "$G")]
        named && append!(records, [record(rpad("PTYPE$j", 8) * "= 'p$j'") for j in 1:P])
        filter!(r -> !(rstrip(r[1:8]) in missing_), records)
        stored = Int16[(g + k) % 100 + 1 for g in 1:G for k in 1:P+M]
        bytes = vcat(headed(records), padded(collect(reinterpret(UInt8, hton.(stored)))))
        extension = [record("XTENSION= 'IMAGE   '"), value("BITPIX", "8"), value("NAXIS", "0"), value("PCOUNT", "0"), value("GCOUNT", "1")]
        following ? vcat(bytes, headed(extension)) : bytes
    end

    @testset "random groups without $(join(missing_, " and ")), $label" for (label, missing_, G, P, M, options, message) in (
            ("from the size", ("PCOUNT",), 1440, 2, 3, (;), "the number that the size of the data fits"),
            ("from the size, before an extension", ("PCOUNT",), 1440, 2, 3, (; following = true), "the number that the size of the data fits"),
            ("from the PTYPEn", ("PCOUNT",), 3, 2, 3, (;), "the number of the last PTYPEn"),
            ("none", ("PCOUNT",), 3, 0, 3, (;), "since there are no PTYPEn"),
            ("from the size", ("GCOUNT",), 4, 2, 2000, (;), "the number that the size of the data fits"),
            ("counted", ("GCOUNT",), 700, 2, 3, (;), "up to the last byte of the data that is not zero"),
            ("counted, before an extension", ("GCOUNT",), 700, 2, 3, (; following = true), "up to the last byte of the data that is not zero"),
            ("of one block", ("GCOUNT",), 3, 2, 3, (;), "up to the last byte of the data that is not zero"))
        file = groups(G, P, M; missing_, options...)
        whole = reading(groups(G, P, M; options...))
        for standard in (:cfitsio, :fitsv4), access in (:lazy, :memory)
            hdus = @test_logs (:warn, Regex(message)) match_mode = :any fits(IOBuffer(file); standard, access)
            @test length(hdus) == length(whole) && size(hdus[1]) == size(whole[1])
            @test_throws "$(only(missing_)) is missing" rewritten(hdus)
            @test rewritten(hdus; strict = false) == file
            @test hdus[1].data == whole[1].data
            @test rewritten(hdus; strict = false) == file
        end
        @test reading(file; standard = :lenient)[1].data == whole[1].data
        @test @test_logs(fits(IOBuffer(file); standard = :lenient))[1].data == whole[1].data
    end

    @testset "random groups without PCOUNT and GCOUNT" begin
        #  the parameters are those of the PTYPEn, and the groups are then found from the size of the data
        file = groups(3, 2, 3; missing_ = ("PCOUNT", "GCOUNT"))
        hdus = @test_logs (:warn, r"PCOUNT is missing") (:warn, r"GCOUNT is missing") match_mode = :any fits(IOBuffer(file))
        @test size(hdus[1]) == (3, 3) && hdus[1].data == reading(groups(3, 2, 3))[1].data
        @test rewritten(hdus; strict = false) == file
        #  with no PTYPEn, there are no parameters and one group, as CFITSIO reads it
        unnamed = groups(3, 2, 3; named = false, missing_ = ("PCOUNT", "GCOUNT"))
        hdus = @test_logs (:warn, r"PCOUNT is missing") (:warn, r"It is read as 1, as cfitsio reads it") match_mode = :any fits(IOBuffer(unnamed))
        @test size(hdus[1]) == (1, 3)
        @test rewritten(hdus; strict = false) == unnamed
        #  data that do not fit the size, and no count that does
        @test_throws "PCOUNT is missing" reading(groups(1440, 2, 3; missing_ = ("PCOUNT",))[1:2880+2880])
    end

    @testset "random groups without GCOUNT whose data are zeros" begin
        file = groups(700, 2, 3; missing_ = ("GCOUNT",))
        file[2881:end] .= 0x00
        #  the fewest groups that end in the last block
        hdus = @test_logs (:warn, r"It is read as 577") match_mode = :any fits(IOBuffer(file))
        @test size(hdus[1]) == (577, 3)
        @test rewritten(hdus; strict = false) == file
    end

    #  what CFITSIO 4.8.0 does not open
    seeded = bytesof(HDU(Primary), HDU(ZImage, Float32[10sin(j) + k for j = 1:64, k = 1:4]))
    @testset "a seed of the dither out of range is rejected with :cfitsio only: $seed" for seed in (-1, 0, 10001)
        file = changed(setting("ZDITHER0", "$seed"), seeded)
        @test_throws "whose ZDITHER0, $seed, is not from 1 to 10000" reading(file)
        @test all(standard -> length(reading(file; standard)) == 2, (:fitsv4, :lenient))
        #  (the values are dithered or not)
        integers = changed(records -> [records; value("ZDITHER0", "$seed")], zipped)
        @test_throws "whose ZDITHER0, $seed" reading(integers)
    end

    @testset "an empty axis with tiles of 1 pixel is rejected with :cfitsio only: $key" for (key, change) in (
            ("ZNAXIS1", records -> setting("ZTILE1", "1")(setting("ZNAXIS1", "0")(records))),
            ("ZNAXIS2", setting("ZNAXIS2", "0")))
        file = changed(change, zipped)
        @test_throws "whose $key is 0" reading(file)
        @test all(standard -> length(reading(file; standard)) == 2, (:fitsv4, :lenient))
    end
    @test length(reading(changed(setting("ZNAXIS1", "0"), zipped))) == 2

    strings = (s = ["abcdefgh", "ij"],)
    @testset "a TDISPn narrower than the strings is a warning with :cfitsio only: $name" for (name, hdu) in (
            ("ASCII table", HDU(Table, strings)), ("binary table", HDU(Bintable, strings)),
            ("variable-length strings", HDU(Bintable, strings; variable = (s = 'P',))), ("compressed table", HDU(ZTable, strings)))
        bytes = bytesof(HDU(Primary), hdu)
        shown(text) = changed(records -> [records; record("TDISP1  = '$text'")], bytes)
        narrow = shown("A3      ")
        hdus = @test_logs (:warn, r"TDISP1, A3, is narrower than the strings of field 1") match_mode = :any fits(IOBuffer(narrow))
        @test hdus[2].data.s == strings.s
        @test rewritten(hdus) == narrow
        @test_logs fits(IOBuffer(shown("A8      ")))
        for standard in (:fitsv4, :lenient)
            logs, _ = Test.collect_test_logs(() -> fits(IOBuffer(narrow); standard))
            @test !any(log -> occursin("is narrower", log.message), logs)
        end
    end

    @testset "a blank value of a keyword that does not size the data is as if it were not there: $key" for (key, hdu, data) in (
            ("PCOUNT", image, Int16[1 2; 3 4]), ("PCOUNT", bintable, (x = Int16[1, 2], y = Int16[3, 4])),
            ("ZTILE1", zipped, Int16[1 2; 3 4]), ("ZNAME1", zipped, Int16[1 2; 3 4]))
            #  (the records of the keywords that the header does not have are added)
        file = changed(setting(key, " "), hdu)
        for standard in (:cfitsio, :fitsv4, :lenient)
            hdus = reading(file; standard)
            @test typeof(hdus[2]) == typeof(reading(hdu)[2])
            @test hdus[2].data == data
            #  the file is written as it is with strict = false, and is refused without it
            @test_throws ArgumentError with_logger(() -> rewritten(hdus), NullLogger())
            @test with_logger(() -> rewritten(hdus; strict = false), NullLogger()) == file
        end
        @test_logs (:warn, Regex(key)) match_mode = :any fits(IOBuffer(file))
    end

    @testset "a blank $key that the header does not have is read, with a warning" for (key, bytes) in (
            ("ZQUANTIZ", zipped), ("ZMASKCMP", zipped), ("PSCAL1", bytesof(HDU(Random, (p = Int16[1, 2], data = Int16[1 2; 3 4])))),
            ("PZERO1", bytesof(HDU(Random, (p = Int16[1, 2], data = Int16[1 2; 3 4])))))
        file = changed(records -> [filter(r -> rstrip(r[1:8]) != key, records); value(key, " ")], bytes)
        for standard in (:cfitsio, :fitsv4, :lenient)
            @test length(reading(file; standard)) == length(reading(bytes))
            hdu = reading(file; standard)[end]
            @test hdu.data == reading(bytes)[end].data
            @test with_logger(() -> rewritten(reading(file; standard); strict = false), NullLogger()) == file
        end
        @test_logs (:warn, Regex(key)) match_mode = :any fits(IOBuffer(file))
    end

    #  the PCOUNT of the last header without a value, without a value indicator, or removed
    blankcount = setting("PCOUNT", " ")
    bare = altered(r -> r[1:8] * "  " * r[11:80], "PCOUNT")
    @testset "PCOUNT is found from the heap of $name" for (name, hdu) in (
            ("a binary table", HDU(Bintable, (x = [Int32[1, 2], Int32[3, 4, 5]],))),
            ("a binary table of bits and strings", HDU(Bintable, (b = [trues(9), falses(3)], s = ["ab", "cdefg"]); variable = (b = 'P', s = 'Q'))),
            ("a binary table with a heap of blocks", HDU(Bintable, (x = [collect(Int32, 1:n) for n in (700, 900, 5)],))),
            ("a binary table of empty arrays", HDU(Bintable, (x = [Int32[], Int32[]],); variable = (x = 'P',))),
            ("a binary table of no rows", HDU(Bintable, (x = Vector{Int32}[],); variable = (x = 'P',))),
            ("a compressed image", HDU(ZImage, reshape(Int16.(1:200), 20, 10))),
            ("a compressed table", HDU(ZTable, (x = Int16.(1:50),))))
        two = bytesof(HDU(Primary), hdu)
        tail = bytesof(HDU(Primary), hdu, HDU(Image, Int16[5, 6]))[length(two)+1:end]
        data = reading(two)[2].data
        for change in (blankcount, bare, without("PCOUNT")), standard in (:cfitsio, :fitsv4, :lenient)
            change === bare || change === blankcount || standard != :cfitsio || continue
            file = vcat(changed(change, two), tail)
            hdus = reading(file; standard)
            @test length(hdus) == 3 && isequal(hdus[2].data, data) && hdus[3].data == Int16[5, 6]
            @test with_logger(() -> rewritten(reading(file; standard); strict = false), NullLogger()) == file
        end
        logs, _ = Test.collect_test_logs(() -> fits(IOBuffer(changed(blankcount, two))))
        @test any(log -> occursin("the bytes of the heap that the array descriptors give", log.message), logs)
        @test !any(log -> occursin("requires GCOUNT", log.message), logs)
    end

    @testset "data that are changed are written with the PCOUNT of the heap: $name" for (name, change) in (
            ("blank", blankcount), ("removed", without("PCOUNT")))
        file = changed(change, bytesof(HDU(Primary), HDU(Bintable, (x = [Int32[1, 2], Int32[3]],))))
        hdus = reading(file; standard = :fitsv4)
        hdus[2].data.x[1][1] = 7
        written = with_logger(() -> rewritten(hdus; strict = false), NullLogger())
        @test reading(written)[2].data.x == [Int32[7, 2], Int32[3]]
    end

    twofold = bytesof(HDU(Random, (p = Float32.(1:600), q = Float32.(1:600), data = reshape(Float32.(1:1800), 600, 3))))
    @testset "of two $key of random groups, that which the data fit is read: $other" for (key, other) in (("PCOUNT", 700), ("GCOUNT", 5), ("GCOUNT", 900)),
            later in (false, true)
        file = changed(copied(key, lpad(other, 20), later), twofold)
        data = reading(twofold)[1].data
        for standard in (:cfitsio, :fitsv4, :lenient)
            hdu = reading(file; standard)[1]
            @test hdu.data == data && size(hdu)[1] == 600
            @test with_logger(() -> rewritten(reading(file; standard); strict = false), NullLogger()) == file
            hdus = reading(file; standard)
            first(hdus[1].data)[1] = 7
            written = with_logger(() -> rewritten(hdus; strict = false), NullLogger())
            @test reading(written)[1].data == hdus[1].data
        end
        @test_logs (:warn, Regex("$key.*more than once")) match_mode = :any fits(IOBuffer(file))
    end

    @testset "a ZTILELEN that is a number of another kind is read: $text" for text in ("'2'", "2.0")
        file = changed(setting("ZTILELEN", text), packed)
        @test with_logger(() -> reading(file)[2].data, NullLogger()) == (x = Int16[1, 2], y = Int16[3, 4])
    end

    @testset "a name of more than 8 characters that is not printable is rejected in the header of an array: $byte" for byte in (0x01, 0xe9)
        card = Vector{UInt8}(record("HIERARCH LONGNAME WORD = 5"))
        card[20] = byte
        named(bytes) = changed(records -> [records; String(copy(card))], bytes)
        for hdu in (primary, image)
            @test_throws "a name of more than 8 characters" reading(named(hdu))
            @test all(standard -> length(with_logger(() -> reading(named(hdu); standard), NullLogger())) == length(reading(hdu)), (:fitsv4, :lenient))
        end
        @test length(with_logger(() -> reading(named(bintable)), NullLogger())) == 2
    end

    @testset "what has a tab before its value, or no value, at the place of a keyword is rejected: $name" for (name, bytes, change) in (
            ("a tab before SIMPLE", primary, altered(r -> r[1:10] * "\t" * r[12:end], "SIMPLE")),
            ("a tab before TFORM1", bintable, altered(r -> r[1:10] * "\t" * r[11:79], "TFORM1")),
            ("a tab before ZCMPTYPE", zipped, altered(r -> r[1:10] * "\t" * r[11:79], "ZCMPTYPE")),
            ("GCOUNT without a value indicator", bintable, altered(r -> r[1:8] * " " * r[10:end], "GCOUNT")),
            ("TFIELDS without a value", bintable, setting("TFIELDS", " ")),
            ("XTENSION without a value", image, setting("XTENSION", " ")))
        @test_throws ArgumentError reading(changed(change, bytes))
    end

    #  CFITSIO opens an ASCII table with no fields, so it is read so, with a warning
    @testset "TFIELDS of an ASCII table without a value indicator" begin
        hdu = [HDU(Primary), HDU(Table, (x = Int32[1, 2], y = Int32[3, 4]))]
        file = changed(altered(r -> r[1:8] * " " * r[10:end], "TFIELDS"), bytesof(hdu...))
        @test reading(file)[2].data == NamedTuple()
        @test with_logger(() -> rewritten(reading(file); strict = false), NullLogger()) == file
        @test_logs (:warn, r"TFIELDS") match_mode = :any fits(IOBuffer(file))
    end

    #  CFITSIO reads other values, so they are read, with a warning
    @testset "a warning of what CFITSIO reads as other values: $name" for (name, bytes, change) in (
            ("lower-case ZIMAGE", zipped, lowered("ZIMAGE")),
            ("a tab after ZDITHER0", seeded, after("ZDITHER0")))
        @test_logs (:warn, r"CFITSIO reads other values") match_mode = :any fits(IOBuffer(changed(change, bytes)))
    end

    #  a buffer over a view is in memory, so its length is known
    @testset "random groups without $gone in a buffer over a view" for (gone, G, message) in (
            ("GCOUNT", 700, r"up to the last byte of the data that is not zero"), ("PCOUNT", 1440, r"the size of the data fits"))
        file = groups(G, 2, 3; named = false, missing_ = (gone,))
        hdus = @test_logs (:warn, message) match_mode = :any fits(IOBuffer(view(file, 1:length(file))))
        @test size(hdus[1]) == (G, 3)
        @test rewritten(hdus; strict = false) == file
    end

    #  a `Base.Filesystem.File` does not say how many bytes are left in it
    @testset "random groups without $gone in a stream of unknown length" for (gone, groups_, message) in (
            ("GCOUNT", 1, r"It is read as 1, as cfitsio reads it"), ("PCOUNT", 3, r"the number of the last PTYPEn"))
        path = joinpath(mktempdir(), "groups.fits")
        write(path, groups(3, 2, 3; missing_ = (gone,)))
        io = Base.Filesystem.open(path, Base.Filesystem.JL_O_RDONLY)
        try
            hdu = @test_logs (:warn, message) match_mode = :any read(io, HDU)
            @test size(hdu) == (groups_, 3) && length(hdu.data.p2) == groups_
        finally
            close(io)
        end
    end

    @testset "random groups that are made, whose $gone card is removed" for gone in ("PCOUNT", "GCOUNT")
        data = (p1 = Int16[1, 2], data = Int16[1 2 3; 4 5 6])
        for (hdu, shape) in ((HDU(Random, data), (2, 3)), (HDU(Random), (0,)))
            filter!(card -> card.key != gone, hdu.cards)
            @test size(hdu) == shape
            @test_throws "$gone is missing" bytesof(hdu)
            buffer = IOBuffer()
            @test_logs (:warn, Regex("$gone is missing")) match_mode = :any write(buffer, hdu; strict = false)
            @test size(reading(take!(buffer))[1]) == shape
        end
    end

    #  CFITSIO runs out of memory on these, which is why they are read
    @testset "a tab after NAXIS1 of $name is a warning" for (name, bytes) in (("a table", ascii), ("a compressed table", packed))
        @test_logs (:warn, r"which CFITSIO runs out of memory on") match_mode = :any fits(IOBuffer(changed(after("NAXIS1"), bytes)))
    end

    @testset "the copy of $key that fits the rows is read: $name" for (name, key, text, bytes) in (
            ("a binary table", "TFORM1", "'1J      '", bintable),
            ("an ASCII table", "TBCOL2", lpad("99", 20), ascii),
            ("an ASCII table", "TFORM2", "'I99     '", ascii),
            ("a compressed image", "TFORM1", "'1J      '", zipped),
            ("a compressed table", "ZFORM1", "'1J      '", packed),
            ("a compressed table", "TFORM1", "'1J      '", packed)), later in (false, true)
        file = changed(copied(key, text, later), bytes)
        data = reading(bytes)[2].data
        for standard in (:cfitsio, :fitsv4, :lenient)
            @test reading(file; standard)[2].data == data
            @test with_logger(() -> rewritten(reading(file; standard); strict = false), NullLogger()) == file
        end
        @test_logs (:warn, Regex("$key.*more than once")) match_mode = :any fits(IOBuffer(file))
    end

    @testset "data that are changed are written with the copy that is read" begin
        file = changed(copied("TFORM1", "'1J      '", false), bintable)
        hdus = reading(file)
        hdus[2].data.x[1] = 7
        @test reading(with_logger(() -> rewritten(hdus; strict = false), NullLogger()))[2].data == (x = [7, 2], y = [3, 4])
    end

    @testset "another keyword that is repeated in $name is left to its place" for (name, bytes) in (
            ("an ASCII table", ascii), ("a binary table", bintable))
        for key in ("PCOUNT", "GCOUNT", "NAXIS1"), later in (false, true)
            file = changed(copied(key, lpad("3", 20), later), bytes)
            #  (the header may be refused, but not with an error that is not expected)
            @test try reading(file; standard = :lenient); true catch e; e isa ArgumentError end
        end
    end

    #  copies of the same width, or that are both within the row, are not told apart
    @testset "the first copy of $key is read when the rows do not tell them apart" for (key, text, bytes) in (
            ("TFORM1", "'1E      '", bytesof(HDU(Primary), HDU(Bintable, (x = Int32[1, 2], y = Int32[3, 4])))),
            ("TBCOL1", lpad("2", 20), ascii))
        data = reading(bytes)[2].data
        @test reading(changed(copied(key, text, true), bytes))[2].data == data
        @test reading(changed(copied(key, text, false), bytes))[2].data != data
    end

    @testset "a size that is a string is read as its number, and other text is left" begin
        @test FITSFiles.counted("2.0") === 2
        @test FITSFiles.counted("abc") == "abc"
    end
end
