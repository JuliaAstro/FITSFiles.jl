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
            (bintable, "TFORM2", "TFORM2 is missing, but TFIELDS is 2."), (groups, "PCOUNT", "PCOUNT is missing"),
            (zimage, "ZCMPTYPE", "ZCMPTYPE is missing"), (zimage, "ZNAXIS1", "ZNAXIS1 is missing, but ZNAXIS is 2."),
            (ztable, "ZTILELEN", "ZTILELEN is missing"), (ztable, "ZFORM1", "ZFORM1 is missing, but TFIELDS is 2."),
            (ztable, "ZCTYP1", "ZCTYP1 is missing, but TFIELDS is 2"))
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
            hdus = @test_logs (:warn, Regex("$key is missing")) match_mode = :any reading(damaged)
            @testthrows ArgumentError "$key is missing" rewritten(hdus)
            @test @test_logs((:warn, Regex("$key is missing")), match_mode = :any, rewritten(hdus; check = false)) == damaged
        end
        #  a lower case keyword is not the keyword with :fitsv4
        lower = changed(rs -> [startswith(r, "NAXIS   ") ? "naxis" * r[6:end] : r for r in rs], conform)
        @testthrows ArgumentError "NAXIS is missing" reading(lower; standard = :fitsv4)
        @test reading(lower)[2].data == x
    end

    @testset "order and fixed format" begin
        damaged = changed(swapped("PCOUNT", "GCOUNT"), groups)
        @test_logs reading(damaged)
        @test_logs (:warn, r"GROUPS, PCOUNT, and GCOUNT are not in that order") reading(damaged; standard = :fitsv4)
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
            @test @test_logs((:warn, r"more than once"), match_mode = :any, rewritten(hdus; check = false)) == damaged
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
            @test rewritten(hdus; check = false) == damaged
        end
        #  the record is not a number to the other standards, so a table whose PCOUNT is one is written from its bytes
        damaged = changed(bare("PCOUNT"), bintable)
        hdus = @test_logs (:warn,) match_mode = :any reading(damaged)
        @test @test_logs((:warn,), match_mode = :any, rewritten(hdus; check = false)) == damaged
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
            bytes = @test_logs (:warn, r"TDMAX of field a") match_mode = :any rewritten(hdus; check = false)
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
        cards = Card{<:Any}[Card("XTENSION", "TABLE"), Card("BITPIX", 8), Card("NAXIS", 2), Card("NAXIS1", 5), Card("NAXIS2", 2),
            Card("PCOUNT", 0), Card("GCOUNT", 1), Card("TFIELDS", 1), Card("TFORM1", "I5"), Card("TBCOL1", 1), Card("TDMAX1", 9)]
        @test_logs rewritten([HDU(Primary), HDU(Table, ["    1", "    4"], cards)])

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
end
