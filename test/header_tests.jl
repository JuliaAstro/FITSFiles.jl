@testset "Header" begin
    ####    Test the values of continued strings    ####

    header(images...) = IOBuffer(rpad(join(rpad.([images...; "END"], 80)), 2880))
    cards, mankeys, reskeys = read(header(
        "SIMPLE  =                    T",
        "OBJECT  = 'first part &'",
        "CONTINUE  'second part&'",
        "CONTINUE  'third part' / the comment",
        "KEY2    = 'single'",
        "KEY3    = 'abc&'",
        "KEY4    =                    1",
        "TELESCOP= 'a long &'",
        "CONTINUE  'name'",
        "CONTINUE  'orphan'"), Card)

    #  the cards are not joined.
    @test length(cards) == 10
    @test cards[2].value == "first part "
    @test cards[3].value == "second part"
    @test FITSFiles.typename(cards[end]) == Comment

    #  the value of a continued string is the value of the joined cards.
    joined = "first part second partthird part"
    @test cards["OBJECT"] == joined
    @test cards["object"] == joined
    @test get(cards, "OBJECT") == joined
    @test get(cards, "OBJECT", "default") == joined
    @test get(cards, ("OBJECT", "KEY2", "NONE"), ("a", "b", "c")) == (joined, "single", "c")
    @test cards["TELESCOP"] == "a long name"

    #  the values of other cards are not changed.
    @test cards["KEY2"] == "single"
    @test cards["KEY4"] == 1
    @test cards["SIMPLE"] == true
    @test get(cards, "NONE", "default") == "default"
    @test_throws KeyError cards["NONE"]

    #  an ampersand that is not followed by a CONTINUE card is part of the string.
    @test cards["KEY3"] == "abc&"

    #  the value of a card is the value of the card, unless it is a continued string.
    @test FITSFiles.joinvalue(cards, 2) == joined
    @test FITSFiles.joinvalue(cards, 3) == "second part"
    @test FITSFiles.joinvalue(cards, 5) == "single"
    @test FITSFiles.joinvalue(cards, 7) == 1

    #  the dictionaries of mandatory and reserved keywords have the joined values.
    @test reskeys["TELESCOP"] == "a long name"
    @test mankeys["SIMPLE"] == true
    @test ismissing(mankeys["END"])
    @test FITSFiles.getreservedkeys(cards)[2]["TELESCOP"] == "a long name"
    @test !haskey(FITSFiles.getreservedkeys(cards)[1], "END")

    #  a mandatory keyword that is a continued string.
    cards2, mankeys2, _ = read(header("XTENSION= 'BIN&'", "CONTINUE  'TABLE'"), Card)
    @test mankeys2["XTENSION"] == "BINTABLE"
    @test length(cards2) == 2

    #  the values of cards that are not continued are not joined with the following cards.
    cards3 = Card{<:Any}[Card("KEY", "a"), Card("COMMENT", "b")]
    @test cards3["KEY"] == "a"

    #  the keywords of the card are the keywords of the list.
    comment = "a comment that is continued on the next card"
    list = Card{<:Any}[Card("OBJECT", "old", comment), Card("COMMENT", "b")]
    FITSFiles.setvalue!(list, "OBJECT", repeat("a", 60))
    @test length(list) == 2 && list[1].comment == "a com"
    list = Card{<:Any}[Card("OBJECT", "old", comment), Card("COMMENT", "b")]
    FITSFiles.setvalue!(list, "OBJECT", repeat("a", 60); truncate = false)
    @test length(list) > 2 && list["OBJECT"] == repeat("a", 60)
    ####    Test that HIERARCH keywords are read with other characters than those of a keyword    ####

    images = ["SIMPLE  =                    T", "BITPIX  =                    8", "NAXIS   =                    0",
              "HIERARCH ESO DET CHIP1 ID = 'ccd44' / ESO style", "HIERARCH key.subkey = 'value' / dotted key",
              "HIERARCH eso det gain = 2.5 / lowercase key", "HIERARCH ESO DET (X) = 1 / parentheses", "HIERARCH  key.sub2 = 3 / two spaces"]
    #  they are read with a warning with standard = :fitsv4, since they do not follow the convention, and cfitsio takes them.
    hdu = @test_logs (:warn, r"\"key.subkey\", \"eso det gain\", \"ESO DET \(X\)\", and 1 more have other characters") fits(header(images...); standard = :fitsv4)[1]
    @test_logs fits(header(images...))
    @test hdu.cards["ESO DET CHIP1 ID"] == "ccd44"
    @test hdu.cards["key.subkey"] == "value" && hdu.cards["KEY.SUBKEY"] == "value"
    @test hdu.cards["ESO DET GAIN"] == 2.5f0 && hdu.cards["ESO DET (X)"] == 1 && hdu.cards["KEY.SUB2"] == 3

    #  writing them is an error, unless strict is false or the standard is :cfitsio, and the header is then written as it is read.
    bytes = take!(header(images...))
    io = IOBuffer()
    @testthrows ArgumentError "does not allow with standard = :fitsv4" write(io, hdu)
    @testthrows ArgumentError "does not allow with standard = :fitsv4" write(io, [hdu])
    mktempdir() do dir
        file = joinpath(dir, "hierarch.fits")
        @testthrows ArgumentError "does not allow with standard = :fitsv4" write(file, [hdu])
        @test !isfile(file)
        write(file, [hdu]; standard = :cfitsio)
        @test read(file) == bytes
    end
    take!(io)
    write(io, hdu; standard = :cfitsio)
    @test take!(io) == bytes
    @test_logs (:warn, r"does not allow with standard = :fitsv4") write(io, hdu; strict = false)
    @test take!(io) == bytes

    #  a card that is made with such a keyword is not written with :fitsv4, and one with the characters of a keyword is written.
    card = @test_logs Card("HIERARCH", "key.subkey", 1, "")
    made = @test_logs (:warn, r"\"key.subkey\" has other characters") HDU(Int16[1 2; 3 4], Card{<:Any}[card]; standard = :fitsv4)
    @testthrows ArgumentError "The HIERARCH keyword \"key.subkey\" has other characters" write(io, made)
    @test_logs write(io, made; standard = :cfitsio)
    @test take!(io)[1:2880] == Vector{UInt8}(rpad(join(repr.(made.cards)) * rpad("END", 80), 2880))
    @test_logs write(io, @test_logs(HDU(Int16[1 2; 3 4], Card{<:Any}[Card("HIERARCH", "eso det gain", 1, "")]; standard = :fitsv4)))
    take!(io)

    #  an HDU of every type that is made with such a keyword is warned about once, and is written only with strict = false, which warns.
    image = Int16[i + j for i in 1:8, j in 1:4]
    cards() = Card{<:Any}[Card("HIERARCH", "key.subkey", 1, "")]
    for (type, args, kwds) in (
            (Primary, (image,), (;)), (Image, (image,), (;)), (Primary, (missing,), (;)),
            (Bintable, ((a = Int32[1, 2],),), (;)), (Table, ((a = [1, 2],),), (;)), (Random, ((UU = Float32[1, 2], data = Float32[1 2; 3 4]),), (;)),
            (ZImage, (image,), (compression = FITSFiles.Rice{Int16}(; npix = 1),)), (ZTable, ((a = Int32[1, 2],),), (;)))
        hdu_ = @test_logs (:warn, r"\"key.subkey\" has other characters") HDU(type, args..., cards(); standard = :fitsv4, kwds...)
        list = type in (Primary, Random) ? [hdu_] : [HDU(Primary; standard = :fitsv4), hdu_]
        @testthrows ArgumentError "does not allow with standard = :fitsv4" write(io, list)
        take!(io)
        @test_logs (:warn, r"does not allow with standard = :fitsv4") write(io, list; strict = false)
        back = @test_logs (:warn, r"\"key.subkey\" has other characters") fits(IOBuffer(take!(io)); standard = :fitsv4)
        @test back[end].cards["key.subkey"] == 1
        #  (a compressed table whose data are read and changed is compressed again when it is written)
        if type === ZTable
            back[end].data.a[1] = 7
            @test_logs (:warn, r"does not allow with standard = :fitsv4") write(io, back; strict = false)
            take!(io)
        end
    end

    #  the value of a lenient keyword can be changed, and the keyword is kept, without a warning, since no card is made.
    @test_logs (hdu.cards["KEY.SUBKEY"] = "other")
    write(io, hdu; standard = :cfitsio)
    changed = @test_logs (:warn, r"have other characters") fits(IOBuffer(take!(io)); standard = :fitsv4)[1]
    @test changed.cards["key.subkey"] == "other"
    @test repr(changed.cards[5]) == rpad("HIERARCH key.subkey = 'other' / dotted key", 80)

    ####    Test the numbers that each standard reads    ####

    images = ["SIMPLE  =                    T", "BITPIX  =                   16", "NAXIS   =                    0",
              "BZERO   = 1.0e1", "EXPTIME = 1.5d0 / seconds", "HIERARCH ESO A = 2.5e0"]

    #  a lower case exponent letter is not of the FITS Standard, so :fitsv4 reads the number as :lenient does, and the cards say their syntax.
    cards, mankeys, reskeys = read(header(images...), Card; standard = :fitsv4)
    @test [card.value for card in cards[4:6]] == [10, 1.5, 2.5]
    @test all(card -> card.standard == :cfitsio, cards[4:6])

    #  the numbers are read with the default standard, :cfitsio.
    cards, mankeys, reskeys = read(header(images...), Card)
    @test cards["BZERO"] == 10.0f0
    @test cards["EXPTIME"] == 1.5
    @test cards["ESO A"] == 2.5f0
    @test reskeys["BZERO"] == 10.0f0
    @test cards[5].comment == "seconds"
    @test FITSFiles.typename.(cards[4:6]) == [Value{Float32}, Value{Float64}, Hierarch{Float32}]

    #  so are those of the HDUs and of the FITS file.
    hdu = read(header(images...), HDU)
    @test getfield(hdu, :cards)[4].value === 10.0f0
    hdus = fits(header(images...))
    @test length(hdus) == 1
    @test getfield(hdus[1], :cards)[5].value === 1.5

    ####    Test the replacement of the value of a list of cards    ####

    chain(text; kwds...) = collect(Card("OBJECT", text, "the object"; kwds...))
    long = "The quick brown fox jumps over the lazy dog while the weather stays cloudy overnight with a low"
    images(cards) = [rpad(rstrip(repr(c)), 80) for c in cards]

    #  a string that does not fit replaces the card with the cards of a long string, in the same place.
    cards = Card{<:Any}[Card("SIMPLE", true), Card("OBJECT", "old", "the object"), Card("EXPTIME", 10.0f0)]
    cards["OBJECT"] = long
    @test length(cards) > 4
    @test cards[1].key == "SIMPLE" && cards[end].key == "EXPTIME" && cards[end].value === 10.0f0
    @test [c.key for c in cards[2:end-1]] == ["OBJECT"; fill("CONTINUE", length(cards)-3)]
    @test cards["OBJECT"] == long
    @test FITSFiles.setvalue!(cards, "OBJECT", long) === cards

    #  a card that is a string or a number replaces the cards of the string that is continued.
    for value in ("short", 5, 1.5f0, missing, true)
        cards = Card{<:Any}[Card("SIMPLE", true); chain(long); Card("EXPTIME", 10.0f0)]
        n = length(cards)
        cards["OBJECT"] = value
        @test length(cards) == 3
        @test [c.key for c in cards] == ["SIMPLE", "OBJECT", "EXPTIME"]
        @test isequal(cards["OBJECT"], value)
        @test cards["EXPTIME"] === 10.0f0
    end
    cards = Card{<:Any}[Card("SIMPLE", true); chain(long); Card("EXPTIME", 10.0f0)]
    cards["OBJECT"] = "another " * long
    @test [c.key for c in cards][[1, end]] == ["SIMPLE", "EXPTIME"]
    @test count(c -> c.key == "CONTINUE", cards) == length(cards) - 3
    @test cards["OBJECT"] == "another " * long

    #  a string that is the last card of the list, or the only one, is replaced.
    cards = Card{<:Any}[chain(long)...]
    cards["OBJECT"] = "short"
    @test length(cards) == 1 && cards["OBJECT"] == "short"
    cards = Card{<:Any}[Card("OBJECT", "old", "c")]
    cards["OBJECT"] = long
    @test cards["OBJECT"] == long && length(cards) > 1 && cards[end].key == "CONTINUE"

    #  setting the value that the cards have leaves the cards as they are, including their pieces.
    cards = Card{<:Any}[Card("SIMPLE", true); chain(long; splitat = nothing); Card("EXPTIME", 10.0f0)]
    before = images(cards)
    cards["OBJECT"] = long
    @test images(cards) == before
    cards["OBJECT"] = long * "   "
    @test images(cards) == before
    cards["EXPTIME"] = 10.0f0
    @test images(cards) == before
    #  setvalue! replaces the cards, which splits the string again.
    FITSFiles.setvalue!(cards, "OBJECT", long)
    @test images(cards) != before
    @test cards["OBJECT"] == long
    @test length(cards) == length(before) - length(chain(long; splitat = nothing)) + length(chain(long)) &&
          cards[1].key == "SIMPLE" && cards[end].key == "EXPTIME"
    FITSFiles.setvalue!(cards, "OBJECT", long; splitat = nothing)
    @test images(cards) == before

    #  a keyword that is not in the list is an error, and other keywords are not changed.
    @test_throws KeyError (cards["NONE"] = long)
    @test_throws KeyError FITSFiles.setvalue!(cards, "NONE", long)
    @test images(cards) == before
    cards["object"] = "short"
    @test cards["OBJECT"] == "short" && length(cards) == 3

    @testset "lookups by key" begin
        #  a keyword is the same without regard to the case of either, also if the keyword of the card is not in upper case, which the constructors of a card make, but not the one of its fields
        card = Card("OBJECT", "x")
        lower = Card(FITSFiles.typename(card), "object", card.value, card.units, card.comment, card.format)
        @test lower.key == "object"
        for c in (card, lower)
            @test FITSFiles.samekey(c, "OBJECT") && !FITSFiles.samekey(c, "OBJECTS") && !FITSFiles.samekey(c, "OBJEC") && !FITSFiles.samekey(c, "OBJECX")
        end
        #  the cards of a long list are found, the first of a repeated keyword, and not the others
        long = Card{<:Any}[Card("K$j", j) for j in 1:1000]
        insert!(long, 500, Card("KEY", "first"))
        push!(long, Card("KEY", "second"))
        push!(long, lower)
        @test findfirst("KEY", long) == 500 && findfirst("key", long) == 500 && findfirst("K1000", long) == 1001 && findfirst("k1", long) == 1 && ismissing(findfirst("K1001", long))
        @test findall("KEY", long) == [500, 1002] && findall("object", long) == [1003] && isempty(findall("NOPE", long))
        @test long["key"] == "first" && long["K1000"] == 1000 && long["OBJECT"] == "x" && get(long, "key") == "first" && get(long, "NOPE", 0) == 0
        @test haskey(long, "Key") && haskey(long, "K1000") && !haskey(long, "K1001") && !haskey(long, "") && FITSFiles.units(long, "K3") === nothing
        @test_throws KeyError long["NOPE"]
        @test_throws KeyError FITSFiles.units(long, "NOPE")
        @test FITSFiles.getall(long, "key") == ["first", "second"]
        #  a lookup in a long list does not make a string for each card, which took 480 kB for the 1000 cards of this list, and is 300 bytes
        long["K1000"]; haskey(long, "K1000"); findfirst("K1000", long); get(long, "K1000"); findall("K1000", long)
        @test (@allocated long["K1000"]) < 10_000 && (@allocated haskey(long, "K1000")) < 10_000 && (@allocated findfirst("K1000", long)) < 10_000
        @test (@allocated get(long, "k1000", 0)) < 10_000 && (@allocated findall("K1000", long)) < 10_000
    end

    #  The values of the cards with a list of keywords are the values of the first cards, and have the types of the cards.
    @testset "get with a list of keys" begin
        cards = Card{<:Any}[Card("BITPIX", 16), Card("BZERO", 1.5), Card("OBJECT", "NGC"), Card("HISTORY", "a"),
            Card("OBJECT", "second"), Card("HISTORY", "b"), Card("LONG", repeat("word ", 30))..., Card("COMMENT", "c")]
        @test get(cards, ["BITPIX", "BZERO"], [0, 0]) == (16, 1.5)
        @test get(cards, ["BZERO"], [0]) == (1.5,) && get(cards, ["OBJECT"], [0]) == ("NGC",)
        @test get(cards, ("BITPIX", "BZERO", "NOPE", "OBJECT"), (0, 0.0, "default", "")) == (16, 1.5, "default", "NGC")
        @test typeof.(get(cards, ["BITPIX", "BZERO", "OBJECT"], [0, 0, 0])) == (Int, Float64, String)
        @test get(cards, ["bitpix", "Bzero"], [0, 0]) == (16, 1.5)
        @test get(cards, ["NOPE", "NONE"], [1, 2.5]) == (1, 2.5) && get(cards, String[], Int[]) == ()
        #  a repeated keyword is the first card, as for a single key.
        @test get(cards, ["OBJECT", "HISTORY"], ["", ""]) == ("NGC", "a") && get(cards, "OBJECT") == "NGC"
        @test length(get(cards, ["LONG"], [""])[1]) >= 149
        @test_throws DimensionMismatch get(cards, ["A", "B"], [0])
        #  the keys are strings, so that indexes are those of Base.get for an array, which is not ambiguous with this method
        @test get(cards, (2,), (0,)) == cards[2] && get(cards, (99,), (0,)) == (0,) && get(cards, (1, 2), [0]) == [0] && get(cards, (), (0,)) == (0,)
    end

    #  All the cards with a keyword, in the order of the header.
    @testset "findall and getall" begin
        cards = Card{<:Any}[Card("BITPIX", 16), Card("OBJECT", "NGC"), Card("HISTORY", "a"), Card("OBJECT", "second"),
            Card("HISTORY", "b"), Card("COMMENT", "c"), Card("HISTORY", "d"), Card("LONG", repeat("word ", 30))..., Card("N", 1)]
        @test findall("HISTORY", cards) == [3, 5, 7] && findall("history", cards) == [3, 5, 7]
        @test findall("OBJECT", cards) == [2, 4] && findall("BITPIX", cards) == [1] && isempty(findall("NOPE", cards))
        @test FITSFiles.getall(cards, "HISTORY") == ["a", "b", "d"] && FITSFiles.getall(cards, "OBJECT") == ["NGC", "second"]
        @test FITSFiles.getall(cards, "BITPIX") == [16] && isempty(FITSFiles.getall(cards, "NOPE"))
        @test FITSFiles.getall(cards, "N") == [1] && FITSFiles.getall(cards, "COMMENT") == ["c"]
        #  the value of a continued string is joined, and the CONTINUE cards are not values of the string.
        @test length(FITSFiles.getall(cards, "LONG")) == 1 && length(only(FITSFiles.getall(cards, "LONG"))) >= 149
        @test length(FITSFiles.getall(cards, "CONTINUE")) == length(findall("CONTINUE", cards)) > 1
        #  a list of keys is the tuple of the vectors, in the order of the keys.
        @test FITSFiles.getall(cards, ["HISTORY", "OBJECT", "NOPE"]) == (["a", "b", "d"], ["NGC", "second"], [])
        @test FITSFiles.getall(cards, ("OBJECT",)) == (["NGC", "second"],) && FITSFiles.getall(cards, String[]) == ()
        @test FITSFiles.getall(Card{<:Any}[], "A") == []
        #  the value of the first card is the first value.
        @test first(FITSFiles.getall(cards, "OBJECT")) == get(cards, "OBJECT") == cards["OBJECT"]
    end

    ####    Test the end of the header (Sect. 3.3.1)    ####

    @testset "End of the header" begin
        card(text) = rpad(text, 80)
        simple, bitpix, naxis = card("SIMPLE  =                    T"), card("BITPIX  =                    8"), card("NAXIS   =                    0")
        #  the header ends with the END keyword in its last block, which is read without more bytes after it
        block = rpad(join([simple, bitpix, naxis, card("END")]), 2880)
        cards, _ = read(IOBuffer(block), Card)
        @test length(cards) == 3
        @test length(read(IOBuffer(block * "more bytes"), Card)[1]) == 3
        #  a header that has no END keyword is an error, which says how far the file goes, and the HDU read is the same
        message(n, plural) = "The header has no END keyword: the file ends after $n header block$plural, and the last header " *
            "block must have it (Sect. 3.3.1)."
        noend = rpad(join([simple, bitpix, naxis]), 2880)
        @test_throws ArgumentError(message(1, "")) read(IOBuffer(noend), Card)
        @test_throws ArgumentError(message(1, "")) read(IOBuffer(noend), HDU)
        @test_throws ArgumentError(message(2, "s")) read(IOBuffer(noend * rpad(card("HISTORY a"), 2880)), Card)
        @test_throws ArgumentError(message(0, "s")) read(IOBuffer(UInt8[]), Card)
        #  an END keyword that is in a later block ends it
        later = noend * rpad(join([card("HISTORY a"), card("END")]), 2880)
        @test length(read(IOBuffer(later), Card)[1]) == 3 + 33 + 1  # the blank cards that fill the first block, and HISTORY
        #  and a block that is cut before it has it is not the end of a header
        @test_throws ArgumentError("The header has no END keyword: the file ends after 100 bytes of header block 1, and the " *
            "last header block must have it (Sect. 3.3.1).") read(IOBuffer(codeunits(noend)[1:100]), Card)
        @test_throws ArgumentError("The header has no END keyword: the file ends after 1000 bytes of header block 2, and " *
            "the last header block must have it (Sect. 3.3.1).") read(IOBuffer([codeunits(noend); codeunits(noend)[1:1000]]), Card)
        #  the records after END are filled with spaces, and bytes that are not spaces are a warning, and are not read
        warning = "The header has bytes after the END keyword that are not ASCII spaces (Sect. 3.3.1). They are not read, and " *
            "are written as spaces."
        junk = rpad(join([simple, bitpix, naxis, card("END"), card("JUNK    = 3")]), 2880)
        @test length((@test_logs (:warn, warning) read(IOBuffer(junk), Card))[1]) == 3
        @test_logs (:warn, warning) read(IOBuffer(junk), HDU)
        endblock = join([simple, bitpix, naxis, card("END")])
        zeroed = endblock * "\0"^(2880 - length(endblock))
        @test_logs (:warn, warning) read(IOBuffer(zeroed), Card)
        trailing = codeunits(rpad(join([simple, bitpix, naxis, card("END")]), 2880))
        for j in (321, 1000, 2880)
            changed = copy(trailing)
            changed[j] = UInt8('x')
            @test_logs (:warn, warning) read(IOBuffer(changed), Card)
        end
        @test_logs read(IOBuffer(trailing), Card)
        #  the header is written with spaces after END, so a file that is read and written does not have the bytes
        written_ = (io = IOBuffer(); write(io, (@test_logs (:warn, warning) read(IOBuffer(junk), HDU))); take!(io))
        @test written_[1:2880] == codeunits(rpad(join([simple, bitpix, naxis, card("END")]), 2880))
        #  a header block is 2880 bytes, so a file that ends in the block that has END is cut short, and the header is read
        short = (n, size) -> "Header block $n, which has the END keyword, has only $size of the 2880 bytes of a block " *
            "(Sect. 3.3.1), so the file ends in the header. The header is read as it is."
        @test length((@test_logs (:warn, short(1, 2000)) read(IOBuffer(codeunits(block)[1:2000]), Card))[1]) == 3
        @test length((@test_logs (:warn, short(2, 1500)) read(IOBuffer([codeunits(noend); codeunits(rpad(join([card("HISTORY a"),
            card("END")]), 2880))[1:1500]]), Card))[1]) == 3 + 33 + 1
        @test_logs (:warn, short(1, 500)) read(IOBuffer(codeunits(block)[1:500]), HDU)
        #  and the data that it says it has are an error, as they are for a file that is cut short
        data = codeunits(rpad(join([simple, card("BITPIX  =                   16"), card("NAXIS   =                    1"),
            card("NAXIS1  =                    3"), card("END")]), 2880))
        logs, error_ = Test.collect_test_logs() do
            try read(IOBuffer(data[1:2000]), HDU) catch e e end
        end
        @test error_ == ArgumentError("The data of the HDU is 6 bytes, as its header says, but the file has only 0 of them.")
        @test length(logs) == 1 && logs[1].message == short(1, 2000)
        #  a file with the blocks of zeros after the last HDU does not have another header
        @test_throws ArgumentError(message(1, "")) read(IOBuffer(zeros(UInt8, 2880)), HDU)
    end

end
