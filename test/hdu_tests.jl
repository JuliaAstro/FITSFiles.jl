@testset "HDU" begin
    ####    Test mandatory keyword verification    ####

    #  an HDU type that raises an error when its mandatory keywords are verified
    struct ProbeHDU <: FITSFiles.AbstractHDU end
    FITSFiles.verify!(::FITSFiles.Standard, ::Type{ProbeHDU}, cards::FITSFiles.Cards, mankeys::AbstractDict, reskeys::AbstractDict) =
        error("verified $(sort(collect(keys(mankeys))))")

    #  the verification of the cards of a header, with its mandatory and reserved keywords
    function verified(type, cards)
        mankeys, reskeys = FITSFiles.getreservedkeys(cards)
        FITSFiles.verify!(FITSFiles.Standard(:cfitsio), type, cards, mankeys, reskeys)
    end

    #  the generic method returns the cards, and leaves the keywords unchanged.
    cards = Card{<:Any}[Card("SIMPLE", true), Card("BITPIX", 16), Card("NAXIS", 0)]
    mankeys = Dict{AbstractString, FITSFiles.ValueType}("BITPIX" => 16)
    reskeys = Dict{AbstractString, FITSFiles.ValueType}("BSCALE" => 2.5)
    @test FITSFiles.verify!(FITSFiles.Standard(:cfitsio), FITSFiles.Primary, cards, mankeys, reskeys) === cards
    @test mankeys == Dict("BITPIX" => 16) && reskeys == Dict("BSCALE" => 2.5)

    #  the values of the keywords that the standard requires to be integers must be integers (Sects. 4.4.1, 4.4.2,
    #  6.1.1, 7.2.1, 7.3.1, 7.3.2, 8.2, 9.2.2, and 10), even if the value of a floating-point number is a whole number.
    #  Each type of HDU verifies the keywords that it defines, and all of them verify the common keywords.
    common = ["BITPIX", "NAXIS", "NAXIS1", "NAXIS12", "PCOUNT", "GCOUNT"]
    #  the data are read without these, so a value that is not an integer is a warning, and is read as its integer or not
    #  used (see standard_tests.jl)
    counts = ["EXTVER", "EXTLEVEL", "WCSAXES", "WCSAXESA"]
    for (value, result) in ((2.0, "It is read as 2."), ("3", "It is read as 3."), (2.5, "so it is not used."),
        ("two", "so it is not used."), (true, "so it is not used."), (missing, "so it is not used.")), key in counts
        keys = Dict{AbstractString, FITSFiles.ValueType}(key => value)
        message = "$key must be an integer, but its value is $(repr(value))" *
            (startswith(result, "so") ? ", " : ". ") * result
        @test_logs (:warn, message) FITSFiles.verifytypes!(FITSFiles.COMMONTYPES, keys)
        @test get(keys, key, nothing) === (value === 2.0 ? 2 : isequal(value, "3") ? 3 : nothing)
    end
    #  the times are not read from an MJDREFI or a JDREFI that is not an integer, so it is a warning too
for value in (2.5, "3", "two", true, missing), key in ("MJDREFI", "JDREFI")
    keys = Dict{AbstractString, FITSFiles.ValueType}(key => value)
    message = "$key must be an integer, but its value is $(repr(value)), so it is not used."
    @test_logs (:warn, message) FITSFiles.verifytypes!(FITSFiles.COMMONTYPES, keys)
    @test !haskey(keys, key)
end
blankable = ["PCOUNT", "THEAP", "TNULL1", "TNULL12", "ZTILE1", "ZDITHER0", "ZPCOUNT", "ZGCOUNT", "ZBLANK",
        "ZTILELEN", "ZTHEAP"]
    integerkeys = [
        FITSFiles.Primary => ["BLANK"], FITSFiles.Conform => ["BLANK"], Image => ["BLANK"], Random => ["BLANK"],
        Table => ["TFIELDS", "TBCOL3"], Bintable => ["TFIELDS", "THEAP", "TNULL1", "TNULL12"],
        FITSFiles.ZImage => ["ZBITPIX", "ZNAXIS", "ZNAXIS2", "ZTILE1", "ZDITHER0", "ZPCOUNT", "ZGCOUNT", "ZBLANK", "BLANK"],
        FITSFiles.ZTable => ["ZNAXIS1", "ZNAXIS2", "ZPCOUNT", "ZTILELEN", "ZTHEAP"]]
    for (type, keys) in integerkeys, key in [common; keys]
        for value in (2.5, 3.0, "two", true, missing)
            #  (a BLANK of an array that is not a number is a warning, since the data are read without it)
            key == "BLANK" && !(value isa AbstractFloat) && continue
            cards = Card{<:Any}[Card("SIMPLE", true), Card(key, value)]
            #  (a blank value of a keyword that does not size the header is a warning, and the keyword is not used)
            if value === missing && key in blankable
                message = "$key must be an integer, but its value is missing, so it is not used."
                @test_logs (:warn, message) match_mode = :any try verified(type, cards) catch e; e isa ArgumentError || rethrow() end
            else
                @test_throws ArgumentError("$key must be an integer, but its value is $(repr(value)).") verified(
                    type, cards)
            end
        end
    end

    #  the structure keywords of each type of HDU have the values that the standard defines for it (Sects. 4.4.1,
    #  6.1.1, 7.1.1, 7.2.1, and 7.3.1). The header is given as pairs, and a value of nothing removes the keyword.
    structures = Dict(
        FITSFiles.Primary => ["SIMPLE" => true, "BITPIX" => 16, "NAXIS" => 2, "NAXIS1" => 3, "NAXIS2" => 4],
        FITSFiles.Conform => ["SIMPLE" => true, "BITPIX" => 16, "NAXIS" => 2, "NAXIS1" => 3, "NAXIS2" => 4],
        Image => ["XTENSION" => "IMAGE", "BITPIX" => -32, "NAXIS" => 2, "NAXIS1" => 3, "NAXIS2" => 4, "PCOUNT" => 0,
            "GCOUNT" => 1],
        Random => ["SIMPLE" => true, "BITPIX" => 16, "NAXIS" => 3, "NAXIS1" => 0, "NAXIS2" => 2, "NAXIS3" => 4,
            "GROUPS" => true, "PCOUNT" => 3, "GCOUNT" => 10],
        Table => ["XTENSION" => "TABLE", "BITPIX" => 8, "NAXIS" => 2, "NAXIS1" => 20, "NAXIS2" => 3, "PCOUNT" => 0,
            "GCOUNT" => 1],
        Bintable => ["XTENSION" => "BINTABLE", "BITPIX" => 8, "NAXIS" => 2, "NAXIS1" => 20, "NAXIS2" => 3,
            "PCOUNT" => 100, "GCOUNT" => 1])
    function structureheader(type, changes...)
        pairs = [get(Dict(changes), key, value) for (key, value) in structures[type]]
        names = first.(structures[type])
        extra = [key => value for (key, value) in changes if !(key in names) && !isnothing(value)]
        Card{<:Any}[Card(key, value) for (key, value) in [[(k, v) for (k, v) in zip(names, pairs) if !isnothing(v)];
            extra]]
    end
    function invalidstructure(type, message, changes...)
        @test_throws ArgumentError(message) verified(type, structureheader(type, changes...))
    end
    for type in Base.keys(structures)
        cards = structureheader(type)
        @test verified(type, cards) === cards
    end
    bitpixmessage = "BITPIX must be one of 8, 16, 32, 64, -32, or -64, but its value is"
    for type in (FITSFiles.Primary, FITSFiles.Conform, Image, Random)
        invalidstructure(type, "$bitpixmessage 17.", "BITPIX" => 17)
        invalidstructure(type, "$bitpixmessage 0.", "BITPIX" => 0)
        invalidstructure(type, "NAXIS2 must be non-negative, but its value is -4.", "NAXIS2" => -4)
    end
    for type in (FITSFiles.Primary, FITSFiles.Conform, Image)
        invalidstructure(type, "NAXIS must be an integer from 0 to 999, but its value is -1.", "NAXIS" => -1)
        invalidstructure(type, "NAXIS must be an integer from 0 to 999, but its value is 1000.", "NAXIS" => 1000)
        invalidstructure(type, "NAXIS2 is missing, but NAXIS is 2.", "NAXIS2" => nothing)
        invalidstructure(type, "NAXIS1 must be non-negative, but its value is -4.", "NAXIS1" => -4)
        invalidstructure(type, "NAXIS1 is missing, but NAXIS is 2.", "NAXIS1" => nothing, "NAXIS2" => nothing)
        #  the axes of an array of no axes, and a header with no NAXIS, are not used
        cards = structureheader(type, "NAXIS" => 0)
        if type === Image
            #  and they are keywords between NAXIS and PCOUNT, which the mandatory keywords of an IMAGE header do not have
            @test_logs (:warn, r"Keyword 4 of the header is NAXIS1, but the Standard requires PCOUNT") (:warn,
                r"NAXIS1 is beyond NAXIS 0") (:warn, r"NAXIS2 is beyond NAXIS 0") verified(type, cards)
        else
            @test_logs (:warn, r"NAXIS1 is beyond NAXIS 0") (:warn, r"NAXIS2 is beyond NAXIS 0") verified(type, cards)
        end
        #  except that the cards of a conforming header are not the mandatory keywords in order, and a primary or IMAGE
        #  header must have NAXIS
        cards = structureheader(type, "NAXIS" => nothing)
        if type === Image
            @test_throws ArgumentError("NAXIS is missing, but it is a mandatory keyword of an IMAGE extension (Sect. 7.1.1).") verified(type, cards)
        elseif type === FITSFiles.Primary
            @test_throws ArgumentError("NAXIS is missing, but it is a mandatory keyword of the primary header (Sect. 4.4.1.1).") verified(type, cards)
        else
            @test_throws ArgumentError("NAXIS is missing, but it is a mandatory keyword of the primary header (Sect. 4.4.1.1).") verified(type, cards)
        end
    end
    invalidstructure(Image, "PCOUNT must be the integer 0, but its value is 3.", "PCOUNT" => 3)
    invalidstructure(Image, "GCOUNT must be the integer 1, but its value is 2.", "GCOUNT" => 2)
    invalidstructure(Random, "NAXIS3 is missing, but NAXIS is 3.", "NAXIS3" => nothing)
    invalidstructure(Random, "NAXIS must be an integer from 1 to 999, but its value is 0.", "NAXIS" => 0)
    invalidstructure(Random, "NAXIS1 must be the integer 0, but its value is 4.", "NAXIS1" => 4)
    invalidstructure(Random, "PCOUNT must be non-negative, but its value is -1.", "PCOUNT" => -1)
    invalidstructure(Random, "GCOUNT must be non-negative, but its value is -1.", "GCOUNT" => -1)
    @test verified(Random, structureheader(Random, "GCOUNT" => 0)) isa Any
    for type in (Table, Bintable)
        invalidstructure(type, "BITPIX must be the integer 8, but its value is 16.", "BITPIX" => 16)
        invalidstructure(type, "NAXIS must be the integer 2, but its value is 3.", "NAXIS" => 3)
        header = type === Table ? "a TABLE extension (Sect. 7.2.1)" : "a BINTABLE extension (Sect. 7.3.1)"
        invalidstructure(type, "NAXIS2 is missing, but it is a mandatory keyword of $header.", "NAXIS2" => nothing)
        invalidstructure(type, "NAXIS1 must be non-negative, but its value is -1.", "NAXIS1" => -1)
        invalidstructure(type, "GCOUNT must be the integer 1, but its value is 2.", "GCOUNT" => 2)
    end
    invalidstructure(Table, "PCOUNT must be the integer 0, but its value is 1.", "PCOUNT" => 1)
    invalidstructure(Bintable, "PCOUNT must be non-negative, but its value is -1.", "PCOUNT" => -1)
    @test verified(Bintable, structureheader(Bintable, "PCOUNT" => 0)) isa Any
    #  a whole floating-point value of MJDREFI or JDREFI is a warning (Sect. 9.2.2), and is read as it is
    for key in ("MJDREFI", "JDREFI")
        cards = structureheader(Bintable, "TFIELDS" => 0, key => 3.0)
        @test (@test_logs (:warn, "$key must be an integer, but its value is 3.0. It is read as it is.") verified(Bintable,
            cards)) === cards
    end

    #  the HDU types are independent: a keyword of one type is not verified by another type (a ZImage is a binary table, so it is verified as one), and the other
    #  keywords are not checked
    others = Dict(FITSFiles.Primary => ["TFIELDS", "THEAP", "TNULL1", "ZBITPIX"], Image => ["TBCOL1", "ZNAXIS"],
        Random => ["TFIELDS"], Table => ["BLANK", "THEAP", "TNULL1", "ZTHEAP"],
        Bintable => ["BLANK", "TBCOL1", "ZTILELEN"], FITSFiles.ZImage => ["ZTHEAP"],
        FITSFiles.ZTable => ["BLANK", "ZBLANK"])
    for (type, keys) in others, key in [keys; "BSCALE"; "EQUINOX"; "NAXISX"; "OBJECT"]
        cards = Card{<:Any}[Card(key, 2.5)]
        @test verified(type, cards) === cards
    end
    cards = Card{<:Any}[Card("TNULL1", "NULL")]
    @test verified(Table, cards) === cards
    @test_throws ArgumentError("TNULL1 must be an integer, but its value is \"NULL\".") verified(Bintable, cards)

    #  verifytypes! verifies the keywords of the dictionaries that are in the table, and an indexed keyword is listed with n
    dict(pairs...) = Dict{AbstractString, FITSFiles.ValueType}(pairs...)
    types = Dict{String, Tuple}("BITPIX" => FITSFiles.INTEGER, "NAXISn" => FITSFiles.INTEGER, "DATAMIN" => FITSFiles.LIMIT,
        "MJDREFI" => FITSFiles.COMMONTYPES["MJDREFI"])
    @test FITSFiles.verifytypes!(types, dict("BITPIX" => 8, "NAXIS1" => 0, "NAXIS" => 1.5, "OBJECT" => 1)) === nothing
    @test FITSFiles.verifytypes!(types, dict()) === nothing
    @test_throws ArgumentError("NAXIS2 must be an integer, but its value is 2.5.") FITSFiles.verifytypes!(types, dict("NAXIS2" => 2.5))
    @test_logs (:warn, "MJDREFI must be an integer, but its value is 2.5, so it is not used.") FITSFiles.verifytypes!(types, dict("MJDREFI" => 2.5))
    #  each rule of a keyword is applied until one does not use the value
    for (value, message) in (("two", "DATAMIN must be a number, but its value is \"two\", so it is not used."),
        (true, "DATAMIN must be a number, but its value is true, so it is not used."))
        keys = dict("DATAMIN" => value)
        @test_logs (:warn, message) FITSFiles.verifytypes!(types, keys)
        @test !haskey(keys, "DATAMIN")
    end
    #  an integer is a floating-point number without its decimal point (Sect. 4.2.4)
    whole = dict("DATAMIN" => 2)
    @test_logs FITSFiles.verifytypes!(types, whole)
    @test whole["DATAMIN"] === 2

    #  the keywords that are verified are in the dictionary of the mandatory or of the reserved keywords that
    #  the verify! method of the type verifies
    for (key, mandatory) in ["BITPIX" => true, "NAXIS3" => true, "PCOUNT" => true, "GCOUNT" => true, "TFIELDS" => true,
        "TBCOL2" => true, "THEAP" => true, "ZBITPIX" => true, "ZNAXIS1" => true, "ZPCOUNT" => true, "ZTILELEN" => true,
        "EXTVER" => false, "EXTLEVEL" => false, "WCSAXES" => false, "MJDREFI" => false, "JDREFI" => false,
        "BLANK" => false, "TNULL3" => false, "ZTILE2" => false, "ZDITHER0" => false, "ZGCOUNT" => false,
        "ZBLANK" => false, "ZTHEAP" => false]
        mankeys, reskeys = FITSFiles.getreservedkeys(Card{<:Any}[Card(key, 3)])
        @test haskey(mandatory ? mankeys : reskeys, key)
    end

    #  mandatory keywords are verified before the data format is created when an HDU is read,
    #  written, or created without data. The data format of ProbeHDU is not defined.
    header = join(rpad.(["SIMPLE  =                    T", "BITPIX  = sixteen", "NAXIS   = 0", "END"], 80))
    io = IOBuffer(rpad(header, 2880))
    @test_throws r"verified .*\"BITPIX\".*\"NAXIS\".*\"SIMPLE\"" read(io, HDU; type = ProbeHDU)
    cards = Card{<:Any}[Card("BITPIX", 16)]
    @test_throws r"verified .*\"BITPIX\"" write(IOBuffer(), HDU{ProbeHDU}(cards, missing))
    @test_throws r"verified .*\"BITPIX\"" HDU(ProbeHDU, missing, cards)

    #  the format of the data is created before the header is corrected to match the data.
    @test_throws MethodError HDU(ProbeHDU, [1, 2, 3], cards)

    ####    Test the keywords of the fields and the heap of a table    ####

    @testset "verifyfields! and verifyheap!" begin
        cards = Card{<:Any}[Card("TFIELDS", 2)]
        keys(pairs...) = Dict{AbstractString, FITSFiles.ValueType}(pairs...)
        ok = keys("TFIELDS" => 2, "TFORM1" => "I4", "TFORM2" => "F5.1", "TBCOL1" => 1, "TBCOL2" => 5)

        #  the cards are returned unchanged, and a header without TFIELDS is not verified (Sects. 7.2.1, 7.3.1)
        @test FITSFiles.verifyfields!(Table, cards, ok) === cards
        @test FITSFiles.verifyfields!(Bintable, cards, keys("TFORM3" => "I4")) === cards
        @test FITSFiles.verifyfields!(Bintable, cards, keys("TFIELDS" => 0)) === cards

        #  TFIELDS is not negative
        for type in (Table, Bintable)
            @test_throws ArgumentError("TFIELDS must be non-negative, but its value is -1.") FITSFiles.verifyfields!(
                type, cards, keys("TFIELDS" => -1))
        end
        @test FITSFiles.verifyfields!(Bintable, cards, delete!(copy(ok), "TBCOL2")) === cards

        #  the first column of a row of an ASCII table is 1
        @test_throws ArgumentError FITSFiles.verifyfields!(Table, cards, merge(ok, keys("TBCOL1" => 0)))
        @test FITSFiles.verifyfields!(Bintable, cards, merge(ok, keys("TBCOL1" => 0))) === cards

        #  more than 999 fields, and keywords of fields that are beyond TFIELDS, are warnings
        for type in (Table, Bintable)
            @test_logs (:warn, r"TFIELDS 1000 is more than the maximum of 999") FITSFiles.verifyfields!(
                type, cards, keys("TFIELDS" => 1000, [("TFORM$j" => "I4") for j = 1:1000]..., [("TBCOL$j" => j) for j = 1:1000]...))
            @test_logs (:warn, r"TFORM3 is beyond TFIELDS 2") FITSFiles.verifyfields!(type, cards, merge(ok, keys("TFORM3" => "I4")))
        end
        @test_logs (:warn, r"TBCOL3 is beyond TFIELDS 2") FITSFiles.verifyfields!(
            Table, cards, merge(ok, keys("TBCOL3" => 9)))
        @test_logs FITSFiles.verifyfields!(Bintable, cards, merge(ok, keys("TBCOL3" => 9)))

        #  the heap starts at the end of the main data table or later, and within PCOUNT bytes of it (Sect. 7.3.2)
        table = keys("NAXIS1" => 8, "NAXIS2" => 3, "PCOUNT" => 10)
        @test_logs FITSFiles.verifyheap!(cards, table)
        @test_logs FITSFiles.verifyheap!(cards, merge(table, keys("THEAP" => 24)))
        @test_logs FITSFiles.verifyheap!(cards, merge(table, keys("THEAP" => 34)))
        @test_logs (:warn, r"THEAP 23 is less than NAXIS1\*NAXIS2, 24") FITSFiles.verifyheap!(
            cards, merge(table, keys("THEAP" => 23)))
        @test_logs (:warn, r"THEAP 35 is more than NAXIS1\*NAXIS2 \+ PCOUNT, 34") FITSFiles.verifyheap!(
            cards, merge(table, keys("THEAP" => 35)))
        @test FITSFiles.verifyheap!(cards, merge(table, keys("THEAP" => 23))) === cards
    end

    ####    Test the correction of the shape and the counts    ####

    @testset "verifyshape! and verifycounts!" begin
        keys(cards) = Dict{AbstractString, FITSFiles.ValueType}(c.key => c.value for c in cards)
        header(cards...) = Card{<:Any}[cards...]
        format(type, shape, param = 0, group = 1) =
            FITSFiles.DataFormat(type, prod(shape), shape, param, group, 0)

        #  a header that matches the format is not changed, and has no warning.
        cards = header(Card("BITPIX", 16), Card("NAXIS", 2), Card("NAXIS1", 3), Card("NAXIS2", 4))
        fmt = format(Int16, (3, 4))
        @test_logs FITSFiles.verifyshape!(cards, keys(cards), fmt) === cards
        @test (cards["BITPIX"], cards["NAXIS"], cards["NAXIS1"], cards["NAXIS2"]) == (16, 2, 3, 4)

        #  BITPIX and the NAXIS keywords are set to the format.
        fmt = format(Float32, (5,))
        @test_logs (:warn, "BITPIX set to -32.") (:warn, "NAXIS1:1 set to (5,)") FITSFiles.verifyshape!(
            cards, keys(cards), fmt)
        @test (cards["BITPIX"], cards["NAXIS"], cards["NAXIS1"]) == (-32, 1, 5)

        #  random groups have NAXIS1 = 0 and the shape begins at NAXIS2.
        cards = header(Card("BITPIX", 16), Card("NAXIS", 3), Card("NAXIS1", 0), Card("NAXIS2", 4), Card("NAXIS3", 5))
        @test_logs (:warn, "NAXIS2:3 set to (2, 3)") FITSFiles.verifyshape!(
            Random, cards, keys(cards), format(Int16, (2, 3)))
        @test (cards["NAXIS"], cards["NAXIS1"], cards["NAXIS2"], cards["NAXIS3"]) == (3, 0, 2, 3)

        #  a header without NAXIS1 is not changed
        cards = header(Card("BITPIX", 16), Card("NAXIS", 0))
        @test_logs FITSFiles.verifyshape!(cards, keys(cards), format(Int16, ())) === cards

        #  the keywords that the header does not have, e.g., NAXIS and NAXIS2 when it has NAXIS1, are added
        cards = header(Card("NAXIS1", 5))
        @test_logs (:warn, "NAXIS1:2 set to (2, 3)") FITSFiles.verifyshape!(cards, keys(cards), format(Int16, (2, 3)))
        @test (cards["NAXIS"], cards["NAXIS1"], cards["NAXIS2"]) == (2, 2, 3)
        cards = header(Card("NAXIS", 2), Card("NAXIS1", 2))
        @test_logs (:warn, "NAXIS1:2 set to (2, 3)") FITSFiles.verifyshape!(cards, keys(cards), format(Int16, (2, 3)))
        @test (cards["NAXIS"], cards["NAXIS1"], cards["NAXIS2"]) == (2, 2, 3)
        cards = header(Card("NAXIS", 2), Card("NAXIS1", 2), Card("NAXIS2", 3))
        @test_logs FITSFiles.verifyshape!(cards, keys(cards), format(Int16, (2, 3))) === cards
        #  an HDU that is made from data and a header that has NAXIS1 and not NAXIS has the keywords of the data
        for (type, data) in (FITSFiles.Primary => Int16[1 2; 3 4], Image => Int16[1 2; 3 4], Table => (a = [1], b = [2]),
            Bintable => (a = Int16[1], b = Int16[2]))
            hdu = @test_logs (:warn, r"^NAXIS1:2 set to \(") HDU(type, data, Card{<:Any}[Card("NAXIS1", 1)])
            @test getfield(hdu, :cards)["NAXIS"] == 2 && getfield(hdu, :cards)["NAXIS1"] != 1
        end

        #  PCOUNT and GCOUNT are set to the format, and only when they are in the header.
        cards = header(Card("PCOUNT", 0), Card("GCOUNT", 1))
        @test_logs (:warn, "PCOUNT set to 7") (:warn, "GCOUNT set to 2") FITSFiles.verifycounts!(
            cards, keys(cards), format(Int16, (3,), 7, 2))
        @test (cards["PCOUNT"], cards["GCOUNT"]) == (7, 2)
        cards = header(Card("BITPIX", 16))
        @test_logs FITSFiles.verifycounts!(cards, keys(cards), format(Int16, (3,), 7, 2)) === cards
        @test length(cards) == 1
    end

    ####    Test the arrangement of the required cards    ####

    @testset "a list of cards of one type" begin
        #  [Card("A", 1), Card("B", 2)] is a Vector{Card{Value{Int64}}}, not a Vector{Card}, and it is a list of cards for every HDU, as a list of cards of several types is
        cards = [Card("TNULL1", -99), Card("EXTVER", 2)]
        @test !(cards isa Vector{Card}) && cards isa FITSFiles.Cards
        for (type, data) in ((Primary, missing), (Primary, Int16[1 2]), (Image, Int16[1 2; 3 4]), (Bintable, (a = Int16[1, 2],)), (Table, (a = Int16[1, 2],)),
                (FITSFiles.ZTable, (a = Int16[1, 2],)))
            hdu = HDU(type, data, cards)
            @test hdu.cards["EXTVER"] == 2 && hdu.cards["TNULL1"] == -99
        end
        @test HDU(cards).cards["EXTVER"] == 2 && HDU(Int16[1, 2], cards).cards["EXTVER"] == 2
        #  a single card is a list of one card, and the cards that are given are not changed
        @test HDU(Image, Int16[1, 2], Card("OBJECT", "x")).cards["OBJECT"] == "x"
        @test cards == [Card("TNULL1", -99), Card("EXTVER", 2)]
        #  the list is written, shown, and searched
        buffer = IOBuffer()
        write(buffer, cards)
        @test length(take!(buffer)) == 2880 && cards["EXTVER"] == 2 && haskey(cards, "TNULL1")
        @test repr(cards) == join((repr(card) for card in cards), "\n")
        #  a value of the type of the cards is set, and a value that needs another type of card is an error that says so, and leaves the cards as they are
        cards["EXTVER"] = 3
        FITSFiles.setvalue!(cards, "TNULL1", -98)
        @test cards["EXTVER"] == 3 && cards["TNULL1"] == -98
        @testthrows ArgumentError r"The value \"text\" of EXTVER needs a card of the type Card{Value{String}}, but the list of cards is a Vector{Card{Value{Int64}}}.* Make the list of cards with Card\[\.\.\.\]" cards["EXTVER"] = "text"
        @testthrows ArgumentError r"The value 7.5 of TNULL1 needs a card of the type Card{Value{Float64}}" FITSFiles.setvalue!(cards, "TNULL1", 7.5)
        @test [card.key for card in cards] == ["TNULL1", "EXTVER"] && cards["EXTVER"] == 3 && cards["TNULL1"] == -98
        #  a list of cards of several types has cards of any type
        mixed = Card[Card("TNULL1", -99), Card("EXTVER", 2)]
        mixed["EXTVER"] = "text"
        @test mixed["EXTVER"] == "text"
    end

    @testset "popat! and write of the cards of a long string and of END" begin
        long = "abcdefghij" ^ 12
        longcards() = Card[Card("OBJECT", "x"); Card("LONG", long); Card("AFTER", 1)]
        @test [card.key for card in longcards()] == ["OBJECT", "LONG", "CONTINUE", "AFTER"]
        #  the CONTINUE cards of the string are removed with its card, which is returned, and a card that is not a string has no CONTINUE cards after it
        kards = longcards()
        card = popat!(kards, "LONG")
        @test card.key == "LONG" && [card.key for card in kards] == ["OBJECT", "AFTER"]
        @test popat!(kards, "OBJECT").key == "OBJECT" && [card.key for card in kards] == ["AFTER"]
        @test popat!(kards, "NOPE") == Card() && popat!(kards, "NOPE", :default) === :default && length(kards) == 1
        #  the last card of a string is also removed
        kards = longcards()[1:3]
        popat!(kards, "LONG")
        @test [card.key for card in kards] == ["OBJECT"]
        #  a required card of a long string is moved with its CONTINUE cards
        kards = FITSFiles.arrangecards!(longcards(), ["AFTER" => 0, "LONG" => "", "NEW" => 2])
        @test [card.key for card in kards] == ["AFTER", "LONG", "CONTINUE", "NEW", "OBJECT"] && FITSFiles.joinvalue(kards, 2) == long
        #  the END card of the list is not written, since the END card is appended
        header = Card[Card("SIMPLE", true), Card("BITPIX", 16), Card("NAXIS", 0), Card("END")]
        buffer = IOBuffer()
        write(buffer, header)
        bytes = take!(buffer)
        @test length(bytes) == 2880 && count("END     ", String(copy(bytes))) == 1 && String(bytes[3*80+1:4*80]) == rpad("END", 80)
        written = IOBuffer()
        write(written, header[1:3])
        @test take!(written) == bytes
        #  a full header block of cards and an END card is one block of cards, and the END card makes no more blocks
        full = Card[Card("K$j", j) for j in 1:35]
        buffer = IOBuffer()
        write(buffer, [full; Card("END")])
        @test length(take!(buffer)) == 2880
        write(buffer, [full[1:34]; Card("END")])
        @test length(take!(buffer)) == 2880
        write(buffer, [full; Card("END")])
        write(buffer, [full[1:34]; Card("END")]; )
        @test length(take!(buffer)) == 2 * 2880
        #  the cards that are read are written as they are read
        text = (write(buffer, header); String(take!(buffer)))
        reread, = read(IOBuffer(codeunits(text)), Card)
        write(buffer, reread)
        @test String(take!(buffer)) == text
    end

    @testset "arrangecards!" begin
        format = FITSFiles.DataFormat(Int16, 6, (2, 3), 0, 1, 0)

        #  the required cards are first and in order, a card of the deck keeps its comment and layout, and
        #  the other cards follow in order. The END card is removed.
        naxis2 = Card("NAXIS2", 3, "rows")
        cards = Card{<:Any}[Card("COMMENT", "text"), naxis2, Card("EXTRA", 1.5),
            Card("BITPIX", 16), Card("END")]
        kards = FITSFiles.arrangecards!(cards, ["SIMPLE" => true; FITSFiles.shapekeys(Primary, format)])
        @test [c.key for c in kards] == ["SIMPLE", "BITPIX", "NAXIS", "NAXIS1", "NAXIS2", "COMMENT", "EXTRA"]
        @test (kards[1].value, kards[2].value, kards[3].value, kards[4].value, kards[5].value) ==
            (true, 16, 2, 2, 3)
        @test kards[5].comment == "rows" && kards[5] === naxis2

        #  the keys of the shape begin at NAXIS2 for random groups, whose NAXIS1 is 0
        for type in (Primary, Image, FITSFiles.Conform)
            @test FITSFiles.shapekeys(type, format) == ["BITPIX" => 16, "NAXIS" => 2, "NAXIS1" => 2, "NAXIS2" => 3]
            @test FITSFiles.shapekeys(type, FITSFiles.DataFormat(Float32, 1, (), 0, 1, 0)) == ["BITPIX" => -32, "NAXIS" => 0]
        end
        @test FITSFiles.shapekeys(Random, format) ==
            ["BITPIX" => 16, "NAXIS" => 3, "NAXIS1" => 0, "NAXIS2" => 2, "NAXIS3" => 3]
        @test FITSFiles.shapekeys(Random, FITSFiles.DataFormat(Float32, 1, (), 0, 1, 0)) ==
            ["BITPIX" => -32, "NAXIS" => 1, "NAXIS1" => 0]

        #  the keys of a table are the length of a row and the number of rows, or zero
        table = FITSFiles.DataFormat(UInt8, 12, (4, 3), 0, 1, 0)
        @test FITSFiles.tablekeys(Table, table, 2) == ["XTENSION" => "TABLE", "BITPIX" => 8, "NAXIS" => 2,
            "NAXIS1" => 4, "NAXIS2" => 3, "PCOUNT" => 0, "GCOUNT" => 1, "TFIELDS" => 2]
        @test FITSFiles.tablekeys(Bintable, format, 0)[4:5] == ["NAXIS1" => 2, "NAXIS2" => 3]
        @test FITSFiles.tablekeys(Bintable, FITSFiles.DataFormat(UInt8, 0, (), 0, 1, 0), 0)[4:5] ==
            ["NAXIS1" => 0, "NAXIS2" => 0]

        #  the extension type is padded to 8 characters by the card, as the standard requires
        kards = FITSFiles.arrangecards!(Card{<:Any}[], FITSFiles.tablekeys(Table, table, 0))
        @test kards[1].value == "TABLE   " && length(kards) == 8

        #  the types of HDU: the first card is SIMPLE or XTENSION, and the random group cards are in order
        fmt = FITSFiles.DataFormat(Int16, 6, (2, 3), 0, 1, 0)
        for (type, field, first) in ((Primary, FITSFiles.PrimaryField(Int16, 0f0, 1f0, nothing, nothing, nothing), "SIMPLE"),
            (Image, FITSFiles.ImageField(Int16, 0f0, 1f0, nothing, nothing, nothing), "XTENSION"),
            (FITSFiles.Conform, FITSFiles.ConformField(), "SIMPLE"))
            #  the header of a Conform HDU has SIMPLE = F, since one that has neither it nor an XTENSION is read as another type of HDU
            given = type === FITSFiles.Conform ? Card{<:Any}[Card("SIMPLE", false)] : Card{<:Any}[]
            kards = FITSFiles.createcards!(type, fmt, field, given)
            #  an IMAGE header has PCOUNT of 0 and GCOUNT of 1 (Sect. 7.1.1)
            @test [c.key for c in kards] == [first, "BITPIX", "NAXIS", "NAXIS1", "NAXIS2", (type === Image ? ["PCOUNT", "GCOUNT"] : [])...]
        end
        @testthrows ArgumentError r"have SIMPLE = F, or an XTENSION" FITSFiles.createcards!(FITSFiles.Conform, fmt, FITSFiles.ConformField(), Card{<:Any}[])
    end

    ####    Test the padding of the XTENSION value    ####

    @testset "verifyfixed" begin
        free(text) = parse(Card, rpad(text, 80))
        required = ["SIMPLE", "BITPIX", "NAXIS", "NAXIS1", "NAXIS2"]
        @test !free("NAXIS1  = 5").format.fixd && Card("BITPIX", 16).format.fixd
        #  the required keywords whose values are not in fixed format are named, once each, in the order of the cards, and the other cards are not
        cards = Card{<:Any}[Card("SIMPLE", true), Card("BITPIX", 16), free("NAXIS2  = 5"), Card("OBJECT", "x"), free("NAXIS1  = 5"), free("NAXIS2  = 6"), free("OTHER   = 1")]
        @test_logs (:warn, r"The value of NAXIS2, NAXIS1 is not in fixed format \(Sect\. 4\.4\.1\): a fixed-format value is right-justified in bytes 11 to 30") FITSFiles.verifyfixed(cards, required)
        @test (@test_logs match_mode = :any FITSFiles.verifyfixed(cards, required)) === cards
        #  the keyword of the card is the keyword without regard to its case, and the cards that are in fixed format are not named
        lower = free("NAXIS1  = 5")
        lower = Card(FITSFiles.typename(lower), "naxis1", lower.value, lower.units, lower.comment, lower.format)
        @test_logs (:warn, r"The value of NAXIS1 is not in fixed format") FITSFiles.verifyfixed(Card{<:Any}[Card("SIMPLE", true), lower], required)
        @test_logs FITSFiles.verifyfixed(Card{<:Any}[Card("SIMPLE", true), Card("BITPIX", 16), Card("NAXIS1", 5), free("OTHER   = 1")], required)
        @test_logs FITSFiles.verifyfixed(Card{<:Any}[], required)
        #  the cards are not made into strings, which took 240 kB for 1000 cards
        long = Card{<:Any}[Card("K$j", j) for j in 1:1000]
        FITSFiles.verifyfixed(long, required)
        @test (@allocated FITSFiles.verifyfixed(long, required)) < 1000
    end

    @testset "verifyxtension!" begin
        card(text) = parse(Card, rpad(text, 80))

        #  a value that is padded to 8 characters is not changed, and a card without XTENSION is not changed.
        for value in ("IMAGE   ", "TABLE   ", "BINTABLE")
            cards = Card{<:Any}[card("XTENSION= '$value'"), Card("BITPIX", 8)]
            @test_logs FITSFiles.verifyxtension!(cards) === cards
            @test cards[1].value == rstrip(value) && cards[1].format.vend - cards[1].format.vbeg == 9
        end
        cards = Card{<:Any}[Card("SIMPLE", true), Card("BITPIX", 8)]
        @test_logs FITSFiles.verifyxtension!(cards) === cards
        @test length(cards) == 2
        @test_logs FITSFiles.verifyxtension!(Card{<:Any}[Card("XTENSION", "TABLE")])

        #  a value that is shorter than 8 characters is a warning, and the cards are not changed.
        for (text, value) in (("'IMAGE'", "IMAGE"), ("'TABLE  '", "TABLE"), ("'TABLE'", "TABLE"))
            cards = Card{<:Any}[card("XTENSION= $text"), Card("BITPIX", 8, "bits")]
            before = copy(cards)
            @test_logs (:warn, "The XTENSION value '$value' is not padded to 8 characters.") FITSFiles.verifyxtension!(cards)
            @test cards == before && cards[1].value == value
            @test repr(cards[1]) == rpad("XTENSION= $text", 80)
        end

        #  an HDU that is read with the value is written as it was read.
        header = ["XTENSION= 'IMAGE'", "BITPIX  =                    8", "NAXIS   =                    0",
            "PCOUNT  =                    0", "GCOUNT  =                    1", "END"]
        buffer = IOBuffer(join(rpad.(header, 80)) * " "^(2880 - 80length(header)))
        hdu = @test_logs (:warn, r"XTENSION value 'IMAGE' is not padded") read(buffer, HDU)
        @test hdu.cards[1].value == "IMAGE"
        io = IOBuffer()
        write(io, hdu; strict = false)
        @test String(take!(io))[1:80] == rpad("XTENSION= 'IMAGE'", 80)
    end

    ####    Test the image array functions    ####

    @testset "ImageField" begin
        mankeys(pairs...) = Dict{AbstractString, FITSFiles.ValueType}(
            "BITPIX" => 16, "NAXIS" => 2, "NAXIS1" => 3, "NAXIS2" => 4, pairs...)

        #  the data format is the same for the types that have an image array
        formats = [FITSFiles.DataFormat(type, missing, mankeys()) for type in (Primary, Image, FITSFiles.Conform)]
        @test all(f -> (f.type, f.leng, f.shape, f.param, f.group, f.heap) == (Int16, 12, (3, 4), 0, 1, 0), formats)
        @test FITSFiles.DataFormat(Image, missing, mankeys("PCOUNT" => 2, "THEAP" => 5)).heap == 5
        @test FITSFiles.DataFormat(Primary, ones(Float32, 2, 5), mankeys()) ==
            FITSFiles.DataFormat(Image, ones(Float32, 2, 5), mankeys())
        @test FITSFiles.DataFormat(Image, ones(Float32, 2, 5), mankeys()).shape == (2, 5)

        #  the defaults of the scale and the offset are 1.0 and 0.0 (Sect. 4.4.2.5), and a missing value
        #  is for integer data only
        format = FITSFiles.DataFormat(Image, missing, mankeys())
        field = FITSFiles.FieldFormat(Image, format, mankeys(), missing)
        @test (field.type, field.zero, field.scale, field.miss, field.dmin, field.dmax) ==
            (Int16, 0, 1, nothing, nothing, nothing)
        for type in (Primary, Image)
            field = FITSFiles.FieldFormat(type, format, mankeys("BZERO" => 32768, "BSCALE" => 2.5, "BLANK" => -32768,
                "DATAMIN" => 1.5, "DATAMAX" => 9.5), ones(Int16, 3, 4))
            @test (field.zero, field.scale, field.miss, field.dmin, field.dmax) == (32768, 2.5, -32768, 1.5, 9.5)
            @test field isa (type === Primary ? FITSFiles.PrimaryField : FITSFiles.ImageField)
        end
        format = FITSFiles.DataFormat(Image, missing, mankeys("BITPIX" => -32))
        @test isnothing(FITSFiles.FieldFormat(Image, format, mankeys("BITPIX" => -32, "BLANK" => 0), missing).miss)

        #  the data of a header is zeros, or missing if there are no axes
        @test FITSFiles.zerosarray(formats[1]) == zeros(Int16, 3, 4)
        @test FITSFiles.createdata(Image, formats[1], FITSFiles.FieldFormat(Image, formats[1], mankeys(), missing)) == zeros(Int16, 3, 4)
        @test FITSFiles.createdata(Primary, formats[1], FITSFiles.FieldFormat(Primary, formats[1], mankeys(), missing)) == zeros(Int16, 3, 4)
        @test ismissing(FITSFiles.zerosarray(FITSFiles.DataFormat(Int16, 1, (), 0, 1, 0)))
    end

    ####    Test the undefined (missing) values    ####

    @testset "setmissing, unsetmissing, and scaled" begin
        #  the raw values equal to BLANK or TNULLn are missing, whether or not any value is equal
        @test isequal(FITSFiles.setmissing(Int16[1, -1, 3], -1), [1, missing, 3])
        @test eltype(FITSFiles.setmissing(Int16[1, 2], -1)) == Union{Int16, Missing}
        @test FITSFiles.setmissing(Int16[1, -1], nothing) == Int16[1, -1]
        @test ismissing(FITSFiles.setmissing(Int16(-1), -1))
        @test FITSFiles.setmissing(Int16(2), -1) == 2

        #  the missing values are written as BLANK or TNULLn, and as NaN for floating-point data
        data = Union{Int16, Missing}[1, missing, 3]
        @test FITSFiles.unsetmissing(data, -1, Int16) == Int16[1, -1, 3]
        @test FITSFiles.unsetmissing(data[[1, 3]], nothing, Int16) == Int16[1, 3]
        @test FITSFiles.unsetmissing(Int16[1, 2], nothing, Int16) == Int16[1, 2]
        @test FITSFiles.unsetmissing(missing, -1, Int16) === Int16(-1)
        @test FITSFiles.unsetmissing(fill(missing, 2), -1, Int16) == Int16[-1, -1]
        @test isequal(FITSFiles.unsetmissing(Union{Float32, Missing}[1, missing], nothing, Float32), Float32[1, NaN])
        @test_throws ArgumentError FITSFiles.unsetmissing(data, nothing, Int16)

        #  scaling is of the raw values, and a missing value stays missing
        @test isequal(FITSFiles.scaled(data, 2.0f0, 10.0f0), Union{Float32, Missing}[12, missing, 16])
        @test ismissing(FITSFiles.scaled(missing, 2.0f0, 10.0f0))
        @test FITSFiles.scaled(Int16[1, 3], 2.0f0, 10.0f0) == Float32[12, 16]
        @test eltype(FITSFiles.scaled(Int16[1, 3], 2.0f0, 10.0f0)) == Float32
    end

    @testset "BLANK of an image and TNULLn of a binary table" begin
        cards(x...) = Card{<:Any}[x...]
        bytes(hdu) = (io = IOBuffer(); write(io, hdu); take!(io))
        reread(hdu; kwds...) = read(IOBuffer(bytes(hdu)), HDU; kwds...)

        #  BLANK is compared with the raw values, before BZERO and BSCALE (Sect. 4.4.2.5)
        raw = Int16[1 -32768; 3 4]
        hdu = HDU(raw, cards(Card("BLANK", -32768), Card("BZERO", 32768), Card("BSCALE", 1)))
        @test isequal(reread(hdu).data, Union{Float32, Missing}[32769 missing; 32771 32772])
        @test isequal(reread(hdu; scale = false).data, [1 missing; 3 4])

        #  the missing values are written as BLANK, and the file is the same as the file with the raw values
        data = Union{Int16, Missing}[1 missing; 3 4]
        @test bytes(HDU(data, cards(Card("BLANK", -32768)))) == bytes(HDU(raw, cards(Card("BLANK", -32768))))
        @test_throws ArgumentError bytes(HDU(data))

        #  the undefined value of floating-point data is NaN, which needs no BLANK
        hdu = HDU(Union{Float32, Missing}[1 missing; 3 4])
        @test isequal(reread(hdu).data, Float32[1 NaN; 3 4])

        #  TNULLn is compared with the raw values of an integer column, before TZEROn and TSCALn (Sect. 7.3.2)
        columns = (a = Union{Int16, Missing}[1, missing, 3], b = [1.5, 2.5, 3.5])
        records = [(a = Int16(1), b = 1.5), (a = missing, b = 2.5), (a = Int16(3), b = 3.5)]
        table = cards(Card("TNULL1", -1))
        hdu = HDU(Bintable, columns, table)
        @test isequal(reread(hdu).data, columns)
        @test isequal(reread(hdu; record = true).data, records)
        @test bytes(HDU(Bintable, records, table)) == bytes(hdu)
        @test bytes(hdu) == bytes(HDU(Bintable, (a = Int16[1, -1, 3], b = [1.5, 2.5, 3.5]), table))
        @test_throws ArgumentError bytes(HDU(Bintable, columns))
    end

    ####    Test the values of a row    ####

    @testset "getcell, getparam, getgroup, and flatten" begin
        field = (; name = "m")
        records = [(m = [1, 2],), (m = [3, 4],)]
        columns = (m = [1 2; 3 4],)
        @test FITSFiles.getcell(Bintable, records, field, 2) == [3, 4]
        @test FITSFiles.getcell(Bintable, columns, field, 2) == [3, 4]
        @test FITSFiles.getcell(Bintable, (m = ["a", "bb"],), field, 2) == "bb"
        @test FITSFiles.getcell(Bintable, [(m = 1.5,), (m = 2.5,)], field, 2) == 2.5

        @test FITSFiles.flatten([1 2; 3 4]) == [1, 3, 2, 4]
        @test FITSFiles.flatten(3) === 3 && FITSFiles.flatten("text") == "text"
        @test ndims(FITSFiles.flatten(ones(2, 2, 2))) == 1

        #  a table has one value for each row of a column, and random groups have the parameters of a name
        #  at the index of the field
        @test FITSFiles.tablecell([(m = "a",), (m = "bb",)], 1, field, 2) == "bb"
        @test FITSFiles.tablecell((m = ["a", "bb"],), 1, field, 2) == "bb"
        @test FITSFiles.tablecell((["a", "bb"],), 1, field, 2) == "bb"
        @test FITSFiles.tablecell([(x = 1, m = "a"), (m = "bb", x = 2)], 1, field, 2) == "bb"
        @test FITSFiles.tablecell((x = [1, 2], m = ["a", "bb"]), 1, field, 2) == "bb"
        @test FITSFiles.tablecell([("a", 1), ("bb", 2)], 1, field, 2) == "bb"
        param = (; name = "m", index = 2)
        @test FITSFiles.getparam([(m = 1.5,), (m = 2.5,)], param, 2, 1) == 2.5
        @test FITSFiles.getparam([(m = [1 2; 3 4],)], param, 1, 1) == 3
        @test FITSFiles.getparam((m = [1.5, 2.5],), param, 2, 1) == 2.5
        @test FITSFiles.getparam((m = [1 2; 3 4],), param, 2, 1) == 4
        format = FITSFiles.DataFormat(Float32, 6, (2, 3), 0, 2, 0)
        @test FITSFiles.getgroup([(m = [1 2 3; 4 5 6],)], param, 1, format) == [1, 4, 2, 5, 3, 6]
        @test FITSFiles.getgroup((m = [1 2 3; 4 5 6],), param, 2, format) == [4, 5, 6]

        #  a table that is written from columns is the same as one that is written from records
        bytes(hdu) = (io = IOBuffer(); write(io, hdu); take!(io))
        columns = (a = Int32[1, 2, 3], b = [1.5, 2.5, 3.5], c = ["x", "yy", "zzz"])
        records = [(a = Int32(1), b = 1.5, c = "x"), (a = Int32(2), b = 2.5, c = "yy"), (a = Int32(3), b = 3.5, c = "zzz")]
        @test bytes(HDU(Bintable, columns)) == bytes(HDU(Bintable, records))
    end

    ####    Test the fill of the last data block (Sects. 3.3.2, 6.2, 7.2.3, and 7.3.3)    ####

    @testset "verifyfill" begin
        written(hdu) = (io = IOBuffer(); write(io, hdu); take!(io))
        reading(bytes) = read(IOBuffer(bytes), HDU)
        table = HDU(Table, [(a = 1, b = 2.0), (a = 2, b = 3.0)], Card{<:Any}[Card("TFIELDS", 2), Card("TTYPE1", "a"),
            Card("TFORM1", "I4"), Card("TBCOL1", 1), Card("TTYPE2", "b"), Card("TFORM2", "F6.1"), Card("TBCOL2", 5)])
        hdus = [HDU(Primary, Int16[1 2 3; 4 5 6]) => ("zeros", "Sect. 3.3.2"),
            HDU(Image, Int16[1 2 3; 4 5 6]) => ("zeros", "Sect. 3.3.2"),
            HDU(Random, (a = Int16[1, 3], data = Int16[10 11 12; 20 21 22])) => ("zeros", "Sect. 6.2"),
            HDU(Bintable, (a = Int32[1, 2, 3], b = [1.5, 2.5, 3.5])) => ("zeros", "Sect. 7.3.3"),
            table => ("ASCII spaces", "Sect. 7.2.3")]
        for (hdu, (name, section)) in hdus
            bytes = written(hdu)
            #  the bytes of a table are kept with its data, so its fill is kept too
            kept = FITSFiles.typeofhdu(hdu) <: Union{Table, Bintable}
            warning = "The fill of the last data block of the HDU is not all $name ($section). The data are read as they " *
                "are, and the fill is " * (kept ? "written as it is." : "not kept: it is written as $name.")
            #  the fill is zeros, or spaces for an ASCII table, and the HDU is read without a warning
            original = @test_logs reading(bytes)
            #  a byte of the fill that is another is a warning, whichever it is, and the fill is written as it should be
            for j in (length(bytes), length(bytes) - 100, 2880 + 2880 - 2000)
                changed = copy(bytes)
                changed[j] = changed[j] ⊻ 0x55
                again = @test_logs (:warn, warning) reading(changed)
                @test isequal(again.data, original.data) && getfield(again, :cards) == getfield(original, :cards)
                @test written(again) == (kept ? changed : bytes)
            end
        end
        #  the fill of an ASCII table is not zeros, and the fill of the other HDUs is not spaces
        tablebytes = written(table)
        @test_logs (:warn, r"not all ASCII spaces \(Sect. 7.2.3\)") reading([tablebytes[1:end-1]; 0x00])
        primarybytes = written(HDU(Primary, Int16[1 2 3; 4 5 6]))
        @test_logs (:warn, r"not all zeros \(Sect. 3.3.2\)") reading([primarybytes[1:end-1]; 0x20])
        #  the data that are read at once do not keep the fill, so they are written with the fill of the standard
        changed = copy(primarybytes)
        changed[end] = 0x01
        @test @test_logs((:warn, r"not all zeros"), written(reading(changed))) == primarybytes
        #  data that fill the last block have no fill, and a file that ends after the data does not have it
        @test_logs reading(written(HDU(Primary, zeros(Int16, 1440))))
        @test_logs reading(written(HDU(Primary, zeros(Int16, 1441))))
        @test_logs (:warn, r"before the end of the last data block") reading(primarybytes[1:2880+12])
        @test_logs (:warn, r"before the end of the last data block") reading(primarybytes[1:2880+12+5])
        @test_logs (:warn, r"not all zeros") (:warn, r"before the end of the last data block") reading([primarybytes[1:2880+12+5]; 0x01])
        #  an HDU without data has no fill, and the fill of a file of HDUs is verified for each
        @test_logs reading(written(HDU(Primary)))
        mktemp() do path, io
            write(io, [HDU(Primary), hdus[2][1], hdus[4][1]]); close(io)
            @test_logs fits(path)
            bytes = read(path)
            bytes[2880 + 2880 + 2880 - 1] ⊻= 0x01
            write(path, bytes)
            file = @test_logs (:warn, r"The fill of the last data block of the HDU is not all zeros \(Sect. 3.3.2\)") fits(path)
            @test length(file) == 3
        end
    end

    ####    Test the keywords of the cards of an HDU that is made from data    ####

    @testset "verifycards!" begin
        image, groups = Int16[1 2 3; 4 5 6], (a = Int16[1, 3], data = Int16[10 11 12; 20 21 22])
        made = [HDU(Primary, image), HDU(Image, image), HDU(Random, groups)]
        datas = (image, image, groups)
        #  a value that cannot be used is an error of an HDU that is made, and not a MethodError or an InexactError
        for (type, data) in zip((Primary, Image, Random), datas)
            @test_throws ArgumentError("BSCALE must be a number, but its value is \"two\".") HDU(type, data,
                Card{<:Any}[Card("BSCALE", "two")])
            @test_throws ArgumentError("BZERO must be a number, but its value is true.") HDU(type, data,
                Card{<:Any}[Card("OBJECT", "x"), Card("BZERO", true)])
            @test_throws ArgumentError("BLANK must be an integer, but its value is 2.5.") HDU(type, data,
                Card{<:Any}[Card("BLANK", 2.5)])
            @test_throws ArgumentError("BLANK must be an integer, but its value is 2.5.") HDU(type, data,
                Card{<:Any}[Card("BLANK", 2.5)]; record = false)
            #  and the others are warnings, as they are for a read
            @test_logs HDU(type, data, Card{<:Any}[Card("DATAMIN", 3)])
            @test_logs (:warn, "BUNIT must be a units string (Sect. 4.3), but its value is \"furlongs/fortnight^x\". It is " *
                "read as it is.") HDU(type, data, Card{<:Any}[Card("BUNIT", "furlongs/fortnight^x")])
            @test_logs (:warn, "ORIGIN must be a character string, but its value is 3. It is read as it is.") HDU(type, data,
                Card{<:Any}[Card("ORIGIN", 3)])
            #  cards that are valid are not a warning, and their order is not, since the header is arranged
            @test_logs HDU(type, data, Card{<:Any}[Card("BSCALE", 2.0), Card("OBJECT", "NGC 1275"), Card("BUNIT", "m/s")])
        end
        #  the keywords of the first card are made from the data, so cards of the wrong place or the wrong value are not verified
        @test_logs (:warn, r"BITPIX set to") HDU(Primary, image, Card{<:Any}[Card("OBJECT", "x"), Card("BITPIX", 32),
            Card("SIMPLE", true)])
        @test_logs (:warn, r"BITPIX set to") HDU(Image, image, Card{<:Any}[Card("OBJECT", "x"), Card("BITPIX", 32),
            Card("XTENSION", "IMAGE")])
        #  the keywords of random groups that are the parameters are verified, too
        @test_throws ArgumentError("PSCAL1 must be a number, but its value is \"x\".") HDU(Random, groups,
            Card{<:Any}[Card("PSCAL1", "x")])
        @test_logs (:warn, "PSCAL9 is beyond PCOUNT 1, and is not used.") HDU(Random, groups, Card{<:Any}[Card("PSCAL9", 2.0)])
        #  the HDUs of the other types are made as they were
        table = HDU(Bintable, (a = Int32[1, 2, 3],), Card{<:Any}[Card("TTYPE1", "a")])
        @test table isa HDU{Bintable}
    end

    ####    Test the mandatory and reserved keywords of the HDUs    ####

    @testset "MANDATORYKEYS and RESERVEDKEYS" begin
        mandatory = [
        "BITPIX", "END", "GCOUNT", "GROUPS", "NAXIS", "PCOUNT", "SIMPLE", "TBCOL", "TFIELDS", "TFORM", "THEAP",
        "XTENSION", "ZBITPIX", "ZCMPTYPE", "ZCTYP", "ZFORM", "ZIMAGE", "ZNAXIS", "ZPCOUNT", "ZTABLE", "ZTILELEN"]
        reserved = [
        "AUTHOR", "BLANK", "BLOCKED", "BSCALE", "BUNIT", "BZERO", "CHECKSUM", "DATAMAX", "DATAMIN", "DATASUM",
        "DATE", "DATE-AVG", "DATE-BEG", "DATE-END", "DATE-OBS", "DATEREF", "EPOCH", "EQUINOX", "EXTEND", "EXTLEVEL", "EXTNAME", "EXTVER", "FZALG", "FZALGOR",
        "FZTILELN", "INHERIT", "INSTRUME", "JDREFI", "MJDREFI", "OBJECT", "OBSERVER", "ORIGIN", "PSCAL", "PTYPE",
        "PZERO", "REFERENC", "TBCOL", "TDIM", "TDISP", "TDMAX", "TDMIN", "TELESCOP", "TFIELDS", "TFORM", "TLMAX",
        "TLMIN", "TNULL", "TSCAL", "TTYPE", "TUNIT", "TZERO", "WCSAXES", "ZBITPIX", "ZBLANK", "ZBLOCKED", "ZCMPTYPE",
        "ZDATASUM", "ZDITHER0", "ZEXTEND", "ZGCOUNT", "ZHECKSUM", "ZIMAGE", "ZMASKCMP", "ZNAME", "ZNAXIS", "ZPCOUNT", "ZQUANTIZ",
        "ZSIMPLE", "ZTENSION", "ZTHEAP", "ZTILE", "ZVAL", "ZCTYP", "ZFORM", "ZTABLE", "ZTILELEN",
        #  those of the time, the observation, and a phase axis (Sects. 9.2 to 9.6)
        "BEPOCH", "CPERI", "CZPHS", "JDREF", "JDREFF", "JEPOCH", "MJD-AVG", "MJD-BEG", "MJD-END", "MJD-OBS", "MJDREF", "MJDREFF", "OBSGEO-B", "OBSGEO-H",
        "OBSGEO-L", "OBSGEO-X", "OBSGEO-Y", "OBSGEO-Z", "OBSORBIT", "PLEPHEM", "TELAPSE", "TIMEDEL", "TIMEOFFS", "TIMEPIXR", "TIMESYS", "TIMEUNIT", "TIMRDER",
        "TIMSYER", "TRDIR", "TREFDIR", "TREFPOS", "TRPOS", "TSTART", "TSTOP", "XPOSURE"]
        #  the types of HDUs add the roots of their keywords, in their files, to those of the HDUs, which are each once
        @test allunique(FITSFiles.MANDATORYKEYS) && allunique(FITSFiles.RESERVEDKEYS)
        @test sort(FITSFiles.MANDATORYKEYS) == sort(mandatory) && sort(FITSFiles.RESERVEDKEYS) == sort(reserved)
        #  the keywords of each type of HDU are sorted into the mandatory and the reserved
        cards = Card{<:Any}[Card("SIMPLE", true), Card("BITPIX", 16), Card("GROUPS", true), Card("PCOUNT", 2), Card("PTYPE1", "A"),
            Card("BSCALE", 2.0), Card("INHERIT", true), Card("TFORM3", "A4"), Card("TDIM2", "(2,3)"), Card("ZTILE1", 4),
            Card("FZALGOR", "RICE_1"), Card("OBJECT", "x"), Card("NOTAKEY", 1)]
        mankeys, reskeys = FITSFiles.getreservedkeys(cards)
        @test sort(collect(keys(mankeys))) == ["BITPIX", "GROUPS", "PCOUNT", "SIMPLE", "TFORM3"]
        @test sort(collect(keys(reskeys))) == ["BSCALE", "FZALGOR", "INHERIT", "OBJECT", "PTYPE1", "TDIM2", "TFORM3", "ZTILE1"]
        #  a keyword is a root, or a root and an index from 1 to 999 without leading zeros (Sect. 4.1.2.1), or a root and the version letter of a WCS (Sect. 8.1), and not a keyword
        #  that has a root somewhere in its name, e.g., END in EXTEND, DATE-END, and ZEXTEND, NAXIS in MYNAXIS and NAXISX, or SIMPLE in ZSIMPLE
        keywords(texts...) = FITSFiles.getreservedkeys(Card{<:Any}[Card(text, 1) for text in texts])
        mankeys, reskeys = keywords("NAXIS", "NAXIS1", "NAXIS999", "NAXIS1000", "NAXIS01", "NAXIS0", "MYNAXIS", "NAXISX", "XNAXIS1", "TFORM1", "TFORM001", "BITPIX", "BITPIX1")
        @test sort(collect(keys(mankeys))) == ["BITPIX", "BITPIX1", "NAXIS", "NAXIS0", "NAXIS1", "NAXIS999", "TFORM1"]
        mankeys, reskeys = keywords("EXTEND", "ZEXTEND", "DATE-END", "ZSIMPLE", "ZGCOUNT", "ZTHEAP", "SIMPLE", "ZTILELEN")
        @test sort(collect(keys(mankeys))) == ["SIMPLE", "ZTILELEN"] && "EXTEND" in keys(reskeys) && "ZEXTEND" in keys(reskeys) && "DATE-END" in keys(reskeys)
        #  the dates of Sect. 9.1.1 and the alternate versions of the WCS keywords are reserved
        mankeys, reskeys = keywords("DATE-BEG", "DATE-AVG", "DATEREF", "WCSAXES", "WCSAXESA", "WCSAXES1", "EQUINOXB", "DATEX", "ZDITHER0", "ZDITHER1")
        @test sort(collect(keys(reskeys))) == ["DATE-AVG", "DATE-BEG", "DATEREF", "EQUINOXB", "WCSAXES", "WCSAXES1", "WCSAXESA", "ZDITHER0"]
        #  the index of a keyword has no leading zeros (Sect. 4.1.2.1), so a keyword that has them is an ordinary keyword (an index of 0 is left to the verification of its type of HDU), with a warning when it is read, and an error when it is written
        zeros = Card{<:Any}[Card("NAXIS01", 3), Card("TFORM001", "1J"), Card("ZDITHER0", 1), Card("MYKEY01", 1), Card("DATE007", "x"), Card("NAXIS0", 2), Card("NAXIS1", 2), Card("ZTILELEN", 5)]
        @test_logs (:warn, r"^NAXIS01 is the keyword NAXIS with the index 01, but the index of a keyword is a positive integer without leading zeros \(Sect\. 4\.1\.2\.1\)\.") (
            :warn, r"^TFORM001 is the keyword TFORM with the index 001") (:warn, r"^DATE007 is the keyword DATE with the index 007,") FITSFiles.verifyindexes(zeros)
        image = @test_logs (:warn, r"NAXIS01 is the keyword NAXIS") match_mode = :any HDU(Image, Int16[1 2; 3 4], Card{<:Any}[Card("NAXIS01", 3), Card("OBJECT", "x")])
        @test image.cards["NAXIS01"] == 3 && image.cards["NAXIS"] == 2
        @testthrows ArgumentError r"NAXIS01 is the keyword NAXIS with the index 01.* Use strict = false to write it as it is\.$" write(IOBuffer(), [HDU(Int16[1 2], missing), image])
    end

    ####    Test the verification that each type of HDU has of its own    ####

    @testset "verifymandatory and verifyrows" begin
        #  the order of the mandatory keywords of a Conform HDU is that of a primary HDU
        simple, bitpix, naxis = Card("SIMPLE", false), Card("BITPIX", 16), Card("NAXIS", 0)
        cards = Card{<:Any}[simple, bitpix, naxis]
        mankeys, reskeys = FITSFiles.getreservedkeys(cards)
        @test_logs FITSFiles.verifymandatory(FITSFiles.Conform, cards, mankeys, reskeys)
        misordered = Card{<:Any}[Card("OBJECT", "x"), simple, bitpix, naxis]
        @test_logs (:warn, r"Keyword 1 of the header is OBJECT, but the Standard requires SIMPLE") FITSFiles.verifymandatory(
            FITSFiles.Conform, misordered, mankeys, reskeys)
        #  and the tables verify the structure of their rows, each with its own function
        for (type, xtension) in ((Table, "TABLE"), (Bintable, "BINTABLE"))
            ok = Dict{AbstractString, FITSFiles.ValueType}("BITPIX" => 8, "NAXIS" => 2, "NAXIS1" => 20, "NAXIS2" => 3)
            @test isnothing(FITSFiles.verifyrows(type, ok))
            @test_throws ArgumentError("BITPIX must be the integer 8, but its value is 16.") FITSFiles.verifyrows(
                type, merge(ok, Dict{AbstractString, FITSFiles.ValueType}("BITPIX" => 16)))
            @test_throws ArgumentError("NAXIS must be the integer 2, but its value is 1.") FITSFiles.verifyrows(
                type, merge(ok, Dict{AbstractString, FITSFiles.ValueType}("NAXIS" => 1)))
            @test_throws ArgumentError("NAXIS2 is missing, but NAXIS is 2.") FITSFiles.verifyrows(
                type, delete!(copy(ok), "NAXIS2"))
        end
    end

    ####    Test what each type of HDU says of how it is shown and compared    ####

    @testset "firstaxis and primarytype" begin
        #  the axes of the data begin at NAXIS1, and at NAXIS2 for random groups, whose NAXIS1 is 0
        for type in (Primary, Image, Table, Bintable, FITSFiles.Conform, FITSFiles.ZImage, FITSFiles.ZTable)
            @test FITSFiles.firstaxis(type) == 1
        end
        @test FITSFiles.firstaxis(Random) == 2
        random = HDU(Random, (a = Int16[1, 3], data = Int16[10 11 12; 20 21 22]))
        @test occursin("3", sprint(show, MIME"text/plain"(), random)) && !occursin("2 × 3", sprint(show, MIME"text/plain"(), random))
        @test occursin("2 × 3", sprint(show, MIME"text/plain"(), HDU(Primary, Int16[10 11 12; 20 21 22])))
        #  a header that begins with SIMPLE is an IMAGE for the comparison of the names, and random groups are not
        @test FITSFiles.primarytype(Primary) == "IMAGE" && FITSFiles.primarytype(FITSFiles.Conform) == "IMAGE"
        @test FITSFiles.primarytype(Random) == "GROUPS"
    end

    @testset "namedata" begin
        #  tuples of the parameters followed by the data are named for random groups, the columns and the records of tuples of a binary table are named by
        #  its fields, and the tuples of the other HDUs are unchanged
        one = HDU(Random, (Int16[1, 3], Int16[10 11 12; 20 21 22]))
        @test keys(one.data) == (:param1, :data) && one.data.param1 == Int16[1, 3]
        many = HDU(Random, [(Int16(1), Int16[1, 2, 3]), (Int16(3), Int16[4, 5, 6])])
        @test keys(many.data[1]) == (:param1, :data) && many.data[2].data == Int16[4, 5, 6]
        columns = (Int32[1, 2], [1.5, 2.5])
        named = HDU(Bintable, columns).data
        @test named isa NamedTuple && keys(named) == (:column1, :column2) && named.column1 == columns[1] && named.column2 == columns[2]
        @test HDU(Bintable, [(1, "a"), (2, "b")]).data == [(column1 = 1, column2 = "a"), (column1 = 2, column2 = "b")]
        @test FITSFiles.namedata(Primary, columns, nothing, nothing) === columns
    end
    ####    Test the problems that are warnings when a file is read, and errors when it is written    ####

    @testset "readarray" begin
        #  an array is read from the bytes of the data, which are big-endian, into the array that it is
        bytes = UInt8[0, 1, 0, 2, 0, 3, 0, 4, 0, 5, 0, 6]
        for io in (IOBuffer(bytes), IOBuffer(bytes), let (path, file) = mktemp(); write(file, bytes); close(file); open(path) end)
            @test FITSFiles.readarray(io, Int16, (3, 2)) == Int16[1 4; 2 5; 3 6]
        end
        @test FITSFiles.readarray(IOBuffer(UInt8[]), Int16, (0, 3)) == zeros(Int16, 0, 3)
        io = IOBuffer(bytes); read(io, 2)
        @test FITSFiles.readarray(io, Int16, (5,)) == Int16[2, 3, 4, 5, 6]
        #  an error says that the file is shorter than the header says, with the bytes that it has if they are known
        @test_throws ArgumentError("The data of the HDU is 14 bytes, as its header says, but the file has only 12 of them.") FITSFiles.readarray(
            IOBuffer(bytes), Int16, (7,))
        #  and without them if they are not known, as for a stream
        struct Stream <: IO io::IOBuffer end
        Base.read(s::Stream, ::Type{UInt8}) = read(s.io, UInt8)
        Base.eof(s::Stream) = eof(s.io)
        @test FITSFiles.readarray(Stream(IOBuffer(bytes)), Int16, (3, 2)) == Int16[1 4; 2 5; 3 6]
        @test_throws ArgumentError("The data of the HDU is 14 bytes, as its header says, but the file has only fewer of them.") FITSFiles.readarray(
            Stream(IOBuffer(bytes)), Int16, (7,))
    end

    @testset "problem" begin
        #  a problem is a warning, with its consequence, when it is not written
        @test_logs (:warn, "A problem.") FITSFiles.problem("A problem.")
        @test_logs (:warn, "A problem. It is read as it is.") FITSFiles.problem("A problem."; consequence = "It is read as it is.")
        #  and an error when it is written, which says how to write it as it is, or what that writes if the data are written from memory
        for mode in (:eager, :raw, :file)
            task_local_storage(FITSFiles.STRICTWRITE, mode) do
                @test_throws ArgumentError("A problem. Use strict = false to write it as it is.") FITSFiles.problem("A problem.")
                @test_throws ArgumentError("A problem. Use strict = false to write it as it is.") FITSFiles.problem("A problem."; consequence = "It is read as it is.")
                lost = mode == :eager ? ", where the bytes are zeros" : " as it is"
                @test_throws ArgumentError("A problem. Use strict = false to write it$lost.") FITSFiles.problem("A problem."; lost = "the bytes are zeros")
            end
        end
        #  a message that ends with the sentence of how it is read has that sentence as its consequence, which an error of a write does not say
        @test_logs (:warn, "A problem. It is read as it is.") FITSFiles.problem("A problem. It is read as it is.")
        @test_logs (:warn, "A problem. It is read as 0. And more.") FITSFiles.problem("A problem. It is read as 0.", consequence = "And more.")
        task_local_storage(FITSFiles.STRICTWRITE, :eager) do
            @test_throws ArgumentError("A problem. Use strict = false to write it as it is.") FITSFiles.problem("A problem. It is read as it is.")
            @test_throws ArgumentError("A problem has two sentences. Use strict = false to write it as it is.") FITSFiles.problem(
                "A problem has two sentences. It is read as 1, and is not used.")
        end
        #  unless strict is false, and the flag is only set for the time of the write
        task_local_storage(FITSFiles.STRICTWRITE, nothing) do
            @test_logs (:warn, "A problem.") FITSFiles.problem("A problem.")
        end
        @test_logs (:warn, "A problem.") FITSFiles.problem("A problem.")
        #  a write is strict unless strict is false, whatever the type of the HDU and the data, and only for the time that it is written
        hdu = HDU(Primary, Int16[1 2; 3 4])
        cards = getfield(hdu, :cards)
        swapped = [cards[1], cards[3], cards[2], cards[4:end]...]
        bad = HDU{Primary}(Card{<:Any}[swapped...], getfield(hdu, :data))
        @testthrows ArgumentError r"Keyword 2 of the header is NAXIS, but the Standard requires BITPIX .*Use strict = false to write it as it is\.$" write(IOBuffer(), bad)
        io = IOBuffer()
        @test_logs (:warn, r"Keyword 2 of the header is NAXIS") write(io, bad; strict = false)
        @test length(take!(io)) == 2880 * 2
    end

    @testset "Conform cards" begin
        #  the cards of a Conform HDU have SIMPLE = F or an XTENSION, since a header with neither is read as a primary HDU
        @testthrows ArgumentError r"have SIMPLE = F, or an XTENSION" HDU(FITSFiles.Conform)
        @testthrows ArgumentError r"have SIMPLE = F, or an XTENSION" HDU(FITSFiles.Conform, missing, Card{<:Any}[Card("BITPIX", 8)])
        @testthrows ArgumentError r"have SIMPLE = F, or an XTENSION" HDU(FITSFiles.Conform, missing, Card{<:Any}[Card("SIMPLE", true)])
        hdu = @test_logs (:warn, r"SIMPLE is F") HDU(FITSFiles.Conform, missing, Card{<:Any}[Card("SIMPLE", false)])
        @test hdu.cards["SIMPLE"] === false && hdu.cards["BITPIX"] == 32
        #  and one with an XTENSION is arranged with its mandatory keywords
        hdu = @test_logs (:warn, r"PCOUNT is missing") (:warn, r"GCOUNT is missing") HDU(FITSFiles.Conform, missing,
            Card{<:Any}[Card("XTENSION", "FOREIGN"), Card("BITPIX", 8)])
        @test [card.key for card in hdu.cards[1:5]] == ["XTENSION", "BITPIX", "NAXIS", "PCOUNT", "GCOUNT"]
    end

    @testset "Conform without data" begin
        #  a Conform HDU that has no data is written as its header, with the checksum too, which writes the data that are missing
        hdu = HDU(FITSFiles.Conform, missing, Card{<:Any}[Card("XTENSION", "FOREIGN"), Card("BITPIX", 8), Card("NAXIS", 0), Card("PCOUNT", 0),
            Card("GCOUNT", 1)])
        @test ismissing(hdu.data)
        plain, summed = IOBuffer(), IOBuffer()
        write(plain, hdu)
        write(summed, hdu; checksum = true)
        @test length(take!(plain)) == 2880 && length(take!(summed)) == 2880
    end

    @testset "a PCOUNT or GCOUNT without a value in the cards of an HDU that is made is that of the data" begin
        written(hdu) = (io = IOBuffer(); write(io, [HDU(Primary), hdu]); take!(io))
        counts = [Card("PCOUNT", missing), Card("GCOUNT", missing)]
        for (type, data) in ((Image, Int16[1 2; 3 4]), (Bintable, (a = Int32[1, 2],)), (Bintable, (a = [Int32[1, 2], Int32[3]],)),
                (Table, (a = Int32[1, 2],)))
            for given in (counts[1:1], counts[2:2], counts)
                @test written(HDU(type, data, given)) == written(HDU(type, data)) && ismissing(given[1].value)
            end
            @test written(HDU(data, [Card("XTENSION", String(rstrip(String(written(HDU(type, data))[2892:2899])))); counts])) ==
                written(HDU(type, data))
        end
        @test HDU(Primary, Int16[1 2], counts).cards == HDU(Primary, Int16[1 2]).cards
        @test HDU(Bintable, missing, counts).cards["GCOUNT"] == 1
    end

end
