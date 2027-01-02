@testset "Mandatory keywords" begin
    bytesof(hdus) = (buffer = IOBuffer(); write(buffer, hdus); take!(buffer))
    reading(bytes; kwds...) = fits(IOBuffer(bytes); kwds...)
    rewritten(hdus; kwds...) = (buffer = IOBuffer(); write(buffer, hdus; kwds...); take!(buffer))
    #  the file with the records of its last header changed by `f`
    function changed(f, bytes)
        records = [String(bytes[i:i+79]) for i in 1:80:length(bytes)-79]
        start = findlast(r -> startswith(r, "SIMPLE  ") || startswith(r, "XTENSION"), records)
        stop = findnext(startswith("END     "), records, start)
        header = join([f(records[start:stop-1]); rpad("END", 80)])
        vcat(bytes[1:80(start-1)], codeunits(header * " "^mod(-sizeof(header), 2880)), bytes[2880cld(80stop, 2880)+1:end])
    end
    named(record) = rstrip(record[1:8])
    at(records, key) = findfirst(r -> named(r) == key, records)
    record(key, value) = rpad(rpad(key, 8) * "= " * (startswith(value, "'") ? rpad(value, 20) : lpad(value, 20)), 80)
    without(key) = records -> filter(r -> named(r) != key, records)
    setting(key, value) = records -> (j = at(records, key); isnothing(j) ? [records; record(key, value)] :
        [records[1:j-1]; record(key, value); records[j+1:end]])
    appended(key, value) = records -> [records; record(key, value)]
    function swapped(a, b)
        records -> begin
            i, j = at(records, a), at(records, b)
            new = copy(records)
            new[i], new[j] = records[j], records[i]
            new
        end
    end
    #  a string one byte, or a number one column, to the right of its fixed format
    function shifted(key)
        records -> begin
            j = at(records, key)
            value = strip(records[j][11:30])
            new = copy(records)
            new[j] = rpad(records[j][1:10] * (startswith(value, "'") ? " " * value : value), 80)
            new
        end
    end
    #  a record that has no value indicator
    function bare(key)
        records -> begin
            j = at(records, key)
            new = copy(records)
            new[j] = records[j][1:8] * "  " * records[j][11:80]
            new
        end
    end

    x = Int16[1 2; 3 4]
    conform = bytesof([HDU(Primary), HDU(Conform, x, Card{<:Any}[Card("XTENSION", "MYEXT")])])
    image = bytesof([HDU(Primary), HDU(Image, x)])
    table = bytesof([HDU(Primary), HDU(Table, (a = [1, 2], b = [3, 4]))])
    bintable = bytesof([HDU(Primary), HDU(Bintable, (a = Int32[1, 2], b = Int32[3, 4]))])
    groups = bytesof([HDU(Random, (a = Int16[1, 2], data = x))])
    zimage = bytesof([HDU(Primary), HDU(ZImage, x)])
    ztable = bytesof([HDU(Primary), HDU(ZTable, (a = Int32.(1:100), b = Int32.(1:100)))])
    standards = (:cfitsio, :fitsv4, :lenient)

    @testset "presence" begin
        for (bytes, key, message) in ((conform, "BITPIX", "BITPIX is missing, but it is a mandatory keyword of an extension"),
            (conform, "NAXIS", "NAXIS is missing"), (conform, "NAXIS2", "NAXIS2 is missing, but NAXIS is 2."),
            (image, "BITPIX", "BITPIX is missing, but it is a mandatory keyword of an IMAGE extension"),
            (table, "TFORM1", "TFORM1 is missing, but TFIELDS is 2."), (table, "TBCOL2", "TBCOL2 is missing, but TFIELDS is 2."),
            (bintable, "TFORM2", "TFORM2 is missing, but TFIELDS is 2."),
            (zimage, "ZCMPTYPE", "ZCMPTYPE is missing"), (zimage, "ZNAXIS1", "ZNAXIS1 is missing, but ZNAXIS is 2."),
            (ztable, "ZTILELEN", "ZTILELEN is missing"), (ztable, "ZFORM1", "ZFORM1 is missing, but TFIELDS is 2."))
            for standard in standards
                @testthrows ArgumentError message reading(changed(without(key), bytes); standard)
            end
        end
        #  a number of fields that is beyond those of the header is an error at the first field that is missing
        for (bytes, key) in ((table, "TFORM3"), (bintable, "TFORM3"), (ztable, "TFORM3"))
            for count in ("1000000000000", "99999999999999999999"), standard in standards
                @testthrows ArgumentError "$key is missing, but TFIELDS is $count." reading(changed(setting("TFIELDS", count), bytes); standard)
            end
        end
        #  a keyword that has a value to be read with is a warning, and the header is not written
        for (bytes, key) in ((conform, "PCOUNT"), (image, "GCOUNT"), (table, "PCOUNT"), (bintable, "GCOUNT"))
            damaged = changed(without(key), bytes)
            hdus = @test_logs (:warn, Regex("$key is missing")) match_mode = :any reading(damaged; standard = :fitsv4)
            @testthrows ArgumentError "$key is missing" rewritten(hdus)
            @test @test_logs((:warn, Regex("$key is missing")), match_mode = :any, rewritten(hdus; strict = false)) == damaged
        end
        #  CFITSIO does not open a table without them
        for (bytes, key) in ((table, "PCOUNT"), (bintable, "GCOUNT"))
            @test_throws ArgumentError reading(changed(without(key), bytes))
        end
        #  a lower case keyword is not of the standard, so CFITSIO does not open the file, and :fitsv4 reads it with a warning
        lower = changed(rs -> [startswith(r, "NAXIS   ") ? "naxis" * r[6:end] : r for r in rs], conform)
        @test @test_logs((:warn, r"not of the form of a keyword record"), match_mode = :any, reading(lower; standard = :fitsv4))[2].data == x
        @test_throws ArgumentError reading(lower)
        @test reading(lower; standard = :lenient)[2].data == x
    end

    @testset "order and fixed format" begin
        #  the order of the keywords of random groups ends at the last NAXISn (Table 12)
        damaged = changed(swapped("PCOUNT", "GCOUNT"), groups)
        @test_logs reading(damaged)
        @test_logs reading(damaged; standard = :fitsv4)
        for bytes in (table, conform)
            damaged = changed(appended("INHERIT", "T") ∘ appended("OBJECT", "'x'"), bytes)
            @test_logs (:warn, r"INHERIT must be the keyword immediately after") match_mode = :any reading(damaged)
        end
        for (bytes, key) in ((table, "TBCOL1"), (table, "TFORM1"), (bintable, "TFORM2"))
            damaged = changed(shifted(key), bytes)
            hdus = @test_logs (:warn, Regex("The value of $key is not in fixed format")) match_mode = :any reading(damaged)
            @testthrows ArgumentError "not in fixed format" rewritten(hdus)
        end
    end

    @testset "repeated keywords" begin
        #  the first of the cards is used, as cfitsio does, and the header is written as it is
        for (bytes, key, value) in ((image, "NAXIS1", "1"), (image, "BITPIX", "8"), (bintable, "NAXIS2", "1"),
            (bintable, "TFIELDS", "1"), (table, "TBCOL2", "1"), (groups, "GCOUNT", "1"), (zimage, "ZNAXIS1", "1"),
            (zimage, "ZBITPIX", "8"), (ztable, "ZNAXIS2", "7"))
            damaged = changed(appended(key, value), bytes)
            expected = reading(bytes)[end].data
            for standard in standards
                hdus = standard == :lenient ? (@test_logs reading(damaged; standard)) :
                    (@test_logs (:warn, r"more than once") match_mode = :any reading(damaged; standard))
                @test isequal(hdus[end].data, expected)
            end
            hdus = @test_logs (:warn, r"more than once") match_mode = :any reading(damaged)
            @test @test_logs((:warn, r"more than once"), match_mode = :any, rewritten(hdus; strict = false)) == damaged
        end
    end

    @testset "records without a value" begin
        for (bytes, key) in ((image, "GCOUNT"), (conform, "BITPIX"), (conform, "NAXIS"), (bintable, "TFIELDS"), (table, "NAXIS1"),
            (groups, "NAXIS"), (zimage, "ZBITPIX"), (zimage, "NAXIS"), (zimage, "PCOUNT"), (ztable, "PCOUNT"))
            damaged = changed(bare(key), bytes)
            hdus = @test_logs reading(damaged; standard = :lenient)
            @test isequal(hdus[end].data, reading(bytes)[end].data)
            @test size(hdus[end]) == size(reading(bytes)[end])
            @test occursin("Int", sprint(show, MIME"text/plain"(), hdus))
            @test rewritten(hdus; strict = false) == damaged
        end
        #  the record is not a number to the other standards, so a table whose PCOUNT is one is written from its bytes
        damaged = changed(bare("PCOUNT"), bintable)
        hdus = @test_logs (:warn,) match_mode = :any reading(damaged)
        @test @test_logs((:warn,), match_mode = :any, rewritten(hdus; strict = false)) == damaged
    end

    @testset "types and values" begin
        floats = bytesof([HDU(Primary), HDU(ZImage, Float32[1 2; 3 4])])
        for (bytes, change, message) in ((conform, appended("INHERIT", "'abc     '"), r"INHERIT must be a logical"),
            (zimage, setting("ZVAL2", "T"), r"BYTEPIX must be an integer"),
            (floats, appended("BLANK", "0"), r"BLANK is for integer data"),
            (image, setting("PCOUNT", "8"), r"an IMAGE extension has PCOUNT 0 and GCOUNT 1"))
            damaged = changed(change, bytes)
            hdus = @test_logs (:warn, message) match_mode = :any reading(damaged)
            @testthrows ArgumentError message rewritten(hdus)
        end
        arrays = bytesof([HDU(Primary), HDU(Bintable, (a = Int16[1 2; 3 4],))])
        damaged = changed(appended("TDIM1", "'        '"), arrays)
        @test_logs (:warn, r"TDIM1 is not of the form") match_mode = :any reading(damaged)[2].data
    end

    @testset "column limits" begin
        for type in (Bintable, Table)
            cards = Card{<:Any}[Card("TSCAL1", 2), Card("TZERO1", 1), Card("TDMAX1", 9.0)]
            #  the integers of the data that are made with a scale are the stored values, whose physical values are 3 and 17
            hdus = [HDU(Primary), HDU(type, (a = Int32[1, 8],), cards)]
            @testthrows ArgumentError "TDMAX of field a, 9.0, is less than the largest value" rewritten(hdus)
            bytes = @test_logs (:warn, r"TDMAX of field a") match_mode = :any rewritten(hdus; strict = false)
            @test_logs (:warn, r"TDMAX of field a, 9.0, is less than the largest value of the field, 17.0") match_mode = :any reading(bytes)[2].data
            #  a file whose data are not changed is written as it is, and one whose data are changed is checked
            @test rewritten(reading(bytes)) == bytes
            #  values within the limits are written
            within = [HDU(Primary), HDU(type, (a = Int32[1, 4],), cards)]
            @test_logs rewritten(within)
        end
    end

    @testset "column limits of the forms of data" begin
        scaled(tscal, tzero) = Card{<:Any}[Card("TSCAL1", tscal), Card("TZERO1", tzero), Card("TDMAX1", 9.0)]
        refused(hdus) = @testthrows ArgumentError "TDMAX of field" rewritten(hdus)

        #  tuples of columns, records, and columns with undefined values
        for type in (Bintable, Table), (within, outside) in (
                ((Int32[1, 4],), (Int32[1, 8],)),
                ([(a = Int32(1),), (a = Int32(4),)], [(a = Int32(1),), (a = Int32(8),)]),
                ([(Int32(1),), (Int32(4),)], [(Int32(1),), (Int32(8),)]),
                ((a = [missing, Int32(4)],), (a = [missing, Int32(8)],)))
            cards = [scaled(2, 1); Card("TNULL1", type == Table ? "" : -1)]
            refused([HDU(Primary), HDU(type, outside, cards)])
            @test_logs rewritten([HDU(Primary), HDU(type, within, cards)])
        end

        #  the rows of a table, whose fields the cards describe
        described(form, more...) = Card{<:Any}[Card("XTENSION", "TABLE"), Card("BITPIX", 8), Card("NAXIS", 2), Card("NAXIS1", 5),
            Card("NAXIS2", 2), Card("PCOUNT", 0), Card("GCOUNT", 1), Card("TFIELDS", 1), Card("TFORM1", form), Card("TBCOL1", 1),
            more...]
        ofrows(rows, cards) = [HDU(Primary), HDU(Table, rows, cards)]
        cards = described("I5", Card("TDMIN1", 1), Card("TDMAX1", 9))
        @test_logs rewritten(ofrows(["    1", "    4"], cards))
        refused(ofrows(["    1", "   17"], cards))
        @testthrows ArgumentError "TDMIN of field" rewritten(ofrows(["    0", "    4"], cards))
        @test_logs (:warn, r"TDMAX of field") match_mode = :any rewritten(ofrows(["    1", "   17"], cards); strict = false)
        #  the physical values are those of TSCAL1 and TZERO1, and a real number without a point has the decimals of the format
        refused(ofrows(["    1", "    8"], described("I5", Card("TSCAL1", 2), Card("TZERO1", 1), Card("TDMAX1", 9.0))))
        real = described("F5.1", Card("TDMAX1", 9.0))
        @test_logs rewritten(ofrows(["   17", "  4.0"], real))
        refused(ofrows(["  170", "  4.0"], real))
        #  undefined values, text that is not a number, and short rows
        @test_logs rewritten(ofrows(["   99", "    4"], described("I5", Card("TNULL1", "   99"), Card("TDMAX1", 9))))
        @test_logs rewritten(ofrows(["  abc", "4"], cards))
        @test_logs rewritten(ofrows(["  abc", "  xyz"], described("A5", Card("TDMAX1", 9))))

        #  a column of a file that has physical values, which are changed
        hdus = reading(rewritten([HDU(Primary), HDU(Bintable, (a = Float32[1, 4],), scaled(0.5, 1.0))]))
        hdus[2].data.a[2] = 17
        refused(hdus)

        #  records of a file that are scaled, with a field that is not
        cards = [scaled(0.5, 1.0); Card("TDMAX2", 9)]
        bytes = rewritten([HDU(Primary), HDU(Bintable, (a = Float32[1, 4], b = Int32[1, 4]), cards)])
        for changed in ((a = 17.0, b = Int32(4)), (a = 4.0, b = Int32(17)))
            hdus = reading(bytes; record = true)
            hdus[2].data[2] = changed
            refused(hdus)
        end
    end

    @testset "whole numbers of compressed data" begin
        for (bytes, key, value) in ((zimage, "ZBITPIX", "16.0"), (zimage, "ZNAXIS", "2.0"), (zimage, "ZNAXIS1", "2.0"), (zimage, "ZTILE1", "2.0"),
                (ztable, "ZNAXIS1", "8.0"), (ztable, "ZNAXIS2", "100.0"))
            file = changed(setting(key, value), bytes)
            for standard in (:cfitsio, :lenient)
                #  (cfitsio does not restore a compressed table whose size is not an integer)
                bytes === ztable && standard == :cfitsio && (@testthrows ArgumentError "is not an integer" reading(file; standard); continue)
                hdus = @test_logs reading(file; standard)
                @test hdus[2].data == reading(bytes)[2].data
                @test rewritten(hdus) == file
            end
            message = "$key is $value, but its value is an integer (Sect. 4.2). It is read as $(chopsuffix(value, ".0"))."
            hdus = @test_logs (:warn, message) match_mode = :any reading(file; standard = :fitsv4)
            @testthrows ArgumentError "$key is $value" rewritten(hdus)
            @test rewritten(hdus; strict = false) == file
        end
        @testthrows ArgumentError "ZNAXIS1 must be an integer" reading(changed(setting("ZNAXIS1", "2.5"), zimage))
    end

    @testset "keywords beyond their count" begin
        for (bytes, key) in ((image, "NAXIS3"), (table, "TBCOL7"), (zimage, "ZNAXIS3"), (zimage, "ZTILE3"), (ztable, "ZNAXIS3"))
            file = changed(appended(key, "'a'"), bytes)
            hdus = @test_logs (:warn, "$key must be an integer, but its value is \"a\", so it is not used.") match_mode = :any reading(file)
            @testthrows ArgumentError "$key must be an integer" rewritten(hdus)
            @test rewritten(hdus; strict = false) == file
        end
        for (bytes, key) in ((zimage, "ZNAXIS3"), (zimage, "ZTILE3"), (ztable, "ZNAXIS3"))
            @test_logs (:warn, "$key is beyond ZNAXIS 2, and is not used.") match_mode = :any reading(changed(appended(key, "4"), bytes))
        end
        #  the name of an algorithm of a field beyond TFIELDS
        @test_logs reading(changed(appended("ZCTYP7", "'a'"), ztable))
    end

    @testset "names of extensions" begin
        named_(name, bytes) = changed(setting("XTENSION", "'$(rpad(name, 8))'"), bytes)
        #  cfitsio skips the blanks before a name, and reads IMAGE in any case
        for (bytes, name, type) in ((image, " IMAGE", Image), (image, "image", Image), (table, " TABLE", Table), (bintable, " BINTABLE", Bintable))
            file = named_(name, bytes)
            hdus = @test_logs reading(file)
            @test hdus[2] isa HDU{type}
            @test hdus[2].data == reading(bytes)[2].data
            @test rewritten(hdus) == file
            hdus = @test_logs (:warn, r"XTENSION is ") match_mode = :any reading(file; standard = :fitsv4)
            @test hdus[2] isa HDU{Conform}
        end
        for (bytes, name, type) in ((image, "image", Image), (table, "table", Table), (bintable, "bintable", Bintable))
            hdus = @test_logs reading(named_(name, bytes); standard = :lenient)
            @test hdus[2] isa HDU{type}
        end
        for (bytes, name) in ((table, "table"), (bintable, "bintable"), (image, ""), (table, ""), (bintable, "")), standard in (:cfitsio, :fitsv4)
            file = named_(name, bytes)
            hdus = @test_logs (:warn, r"XTENSION is ") match_mode = :any reading(file; standard)
            @test hdus[2] isa HDU{Conform}
            @testthrows ArgumentError "XTENSION is " rewritten(hdus)
            #  (the header and the data, but not the fill, which of a conforming extension that is read from a stream is zeros)
            kept = length(file) - 2880 + 6
            @test rewritten(hdus; strict = false)[1:kept] == file[1:kept]
        end
    end

    @testset "XTENSION in a primary header" begin
        file = changed(appended("XTENSION", "'IMAGE   '"), bytesof([HDU(Primary, x)]))
        hdus = @test_logs (:warn, r"XTENSION must not appear in the primary header") match_mode = :any reading(file)
        @test hdus[1] isa HDU{Primary}
        @test hdus[1].data == x
        @testthrows ArgumentError "XTENSION must not appear" rewritten(hdus)
        @test rewritten(hdus; strict = false) == file
        @test HDU(x, Card{<:Any}[Card("SIMPLE", true), Card("XTENSION", "IMAGE")]) isa HDU{Primary}
    end

    @testset "scales of 0" begin
        for (bytes, key, zero_) in ((bytesof([HDU(Primary, x)]), "BSCALE", "BZERO"), (table, "TSCAL1", "TZERO1"), (bintable, "TSCAL1", "TZERO1"))
            file = changed(appended(key, "0.0"), bytes)
            message = "$key is 0, so every physical value is its $zero_, and the stored values cannot be written from them. It is read as it is."
            hdus = @test_logs (:warn, message) match_mode = :any reading(file)
            @test rewritten(hdus) == file
        end
        hdus = @test_logs (:warn, r"TSCAL1 is 0") match_mode = :any reading(changed(appended("TSCAL1", "0.0"), bintable))
        hdus[2].data.a[1] = 7
        @testthrows ArgumentError "since TSCAL is 0" rewritten(hdus)
    end

    @testset "keywords of arrays in a binary table" begin
        for (key, value) in (("BUNIT", "'Jy'"), ("DATAMIN", "1.0"), ("DATAMAX", "2.0"))
            file = changed(appended(key, value), bintable)
            hdus = @test_logs (:warn, r"must not be used in a BINTABLE") match_mode = :any reading(file)
            @testthrows ArgumentError "$key must not be used in a BINTABLE" rewritten(hdus)
            @test rewritten(hdus; strict = false) == file
        end
    end

    @testset "GROUPS that is not a logical" begin
        for value in ("1", "'T'")
            file = changed(setting("GROUPS", value), groups)
            for standard in (:cfitsio, :fitsv4)
                hdus = @test_logs (:warn, r"GROUPS must be a logical") match_mode = :any reading(file; standard)
                @test hdus[1] isa HDU{Random}
                @test rewritten(hdus; strict = false) == file
            end
            hdus = @test_logs reading(file; standard = :lenient)
            @test hdus[1] isa HDU{Random}
        end
    end

    @testset "keywords of an HDU that is made" begin
        made = (cards -> HDU(Primary, x, cards), cards -> HDU(Image, x, cards), cards -> HDU(Conform, x, [Card("XTENSION", "MYEXT"); cards]),
            cards -> HDU(Random, (a = Int16[1, 2], data = x), [Card("PTYPE1", "a"); cards]), cards -> HDU(Table, (a = [1, 2],), cards),
            cards -> HDU(Bintable, (a = Int32[1, 2],), cards), cards -> HDU(ZImage, x, cards), cards -> HDU(ZTable, (a = Int32[1, 2],), cards))
        for make in made, (key, value, message) in (("EXTNAME", 5, r"EXTNAME must be a character string"), ("EXTLEVEL", 0, r"EXTLEVEL must be 1 or more"),
                ("DATE", "junk", r"DATE must be a date"), ("BLANK", 100000, r"BLANK"))
            @test_logs (:warn, message) match_mode = :any make(Card{<:Any}[Card(key, value)])
        end
        for (bytes, type) in ((image, Image), (table, Table), (bintable, Bintable), (zimage, ZImage), (ztable, ZTable))
            hdu = reading(bytes)[2]
            @test_logs HDU(type, hdu.data, hdu.cards)
        end
    end
end
