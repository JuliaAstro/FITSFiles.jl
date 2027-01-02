@testset "Card syntaxes of keywords" begin
    typename = FITSFiles.typename
    #  an 80 byte image, since rpad counts a tab as of no width
    padded(text) = text * " "^(80 - ncodeunits(text))
    quiet(f) = Base.CoreLogging.with_logger(f, Base.CoreLogging.NullLogger())
    reading(text, standard) = quiet(() -> parse(Card, padded(text); standard))

    #  what each standard reads of a card: its type, its keyword, and the syntax of the card
    Comment, History, Invalid, Hierarch = FITSFiles.Comment, FITSFiles.History, FITSFiles.Invalid, FITSFiles.Hierarch
    Value, One = FITSFiles.Value, FITSFiles.Value{Int}
    for (text, expected) in (
        "KEY     = 1"        => ((One, "KEY", :fitsv4), (One, "KEY", :fitsv4), (One, "KEY", :fitsv4)),
        "key     = 1"        => ((One, "KEY", :cfitsio), (One, "KEY", :cfitsio), (One, "KEY", :cfitsio)),
        "KEY     =1"         => ((One, "KEY", :cfitsio), (One, "KEY", :cfitsio), (One, "KEY", :cfitsio)),
        "KEY=1"              => ((One, "KEY", :lenient), (Comment, "KEY", :cfitsio), (One, "KEY", :lenient)),
        "KE.Y    = 1"        => ((One, "KE.Y", :cfitsio), (One, "KE.Y", :cfitsio), (One, "KE.Y", :cfitsio)),
        "KÉY     = 1"        => ((One, "KÉY", :cfitsio), (One, "KÉY", :cfitsio), (One, "KÉY", :cfitsio)),
        "LONGKEYWORD = 1"    => ((One, "LONGKEYWORD", :cfitsio), (One, "LONGKEYWORD", :cfitsio), (One, "LONGKEYWORD", :cfitsio)),
        " KEY    = 1"        => ((One, "KEY", :lenient), (Invalid, " KEY", :lenient), (One, "KEY", :lenient)),
        "KE Y    = 1"        => ((Comment, "KE", :lenient), (Invalid, "KE Y", :lenient), (Comment, "KE", :lenient)),
        " END    = 1"        => ((Invalid, " END", :invalid), (Invalid, " END", :invalid), (Invalid, " END", :invalid)),
        "HIERARCH ESO DET = 1" => ((Hierarch{Int}, "ESO DET", :fitsv4), (Hierarch{Int}, "ESO DET", :fitsv4), (Hierarch{Int}, "ESO DET", :fitsv4)),
        "hierarch eso det = 1" => ((Hierarch{Int}, "eso det", :lenient), (Invalid, "hierarch", :lenient), (Hierarch{Int}, "eso det", :lenient)),
        "HIERARCH ÉSO = 1"   => ((Hierarch{Int}, "ÉSO", :cfitsio), (Hierarch{Int}, "ÉSO", :cfitsio), (Hierarch{Int}, "ÉSO", :cfitsio)),
        "comment a = b"      => ((Comment, "COMMENT", :cfitsio), (Comment, "COMMENT", :cfitsio), (Comment, "COMMENT", :cfitsio)),
        "comment = 1"        => ((Comment, "COMMENT", :cfitsio), (Comment, "COMMENT", :cfitsio), (Comment, "COMMENT", :cfitsio)),
        "history= 1"         => ((History, "HISTORY", :cfitsio), (History, "HISTORY", :cfitsio), (History, "HISTORY", :cfitsio)),
        "continue = 1"       => ((Comment, "CONTINUE", :cfitsio), (Comment, "CONTINUE", :cfitsio), (Comment, "CONTINUE", :cfitsio)),
        "CONTINUE= 1"        => ((Comment, "CONTINUE", :cfitsio), (Comment, "CONTINUE", :cfitsio), (Comment, "CONTINUE", :cfitsio)),
        "NOTE    see x=1"    => ((Comment, "NOTE", :fitsv4), (Comment, "NOTE", :fitsv4), (Comment, "NOTE", :fitsv4)),
        "HIERARCHD = 1"      => ((One, "HIERARCHD", :cfitsio), (One, "HIERARCHD", :cfitsio), (One, "HIERARCHD", :cfitsio)),
        #  a tab in the keyword field is read as a space
        "KEY\t    = 1"       => ((One, "KEY", :cfitsio), (One, "KEY", :cfitsio), (One, "KEY", :cfitsio)),
        "\tKEY    = 1"       => ((One, "KEY", :lenient), (Invalid, "\tKEY", :lenient), (One, "KEY", :lenient)),
        "KE\tY    = 1"       => ((Comment, "KE", :lenient), (Invalid, "KE\tY", :lenient), (Comment, "KE", :lenient)),
        "KEY\t= 1"           => ((One, "KEY", :lenient), (Comment, "KEY", :cfitsio), (One, "KEY", :lenient)),
        "HIERARCH ESO\tDET = 1" => ((Hierarch{Int}, "ESO DET", :cfitsio), (Hierarch{Int}, "ESO DET", :cfitsio), (Hierarch{Int}, "ESO DET", :cfitsio)),
        "HIERARCH\tESO DET = 1" => ((Hierarch{Int}, "ESO DET", :cfitsio), (Hierarch{Int}, "ESO DET", :cfitsio), (Hierarch{Int}, "ESO DET", :cfitsio)),
        "COMMENT\ttext"      => ((Comment, "COMMENT", :cfitsio), (Comment, "COMMENT", :cfitsio), (Comment, "COMMENT", :cfitsio)),
        #  another byte that is not printable ASCII is part of the name to CFITSIO, and a space to :lenient
        "DATE\x01   = 1"      => ((One, "DATE", :cfitsio), (One, "DATE\x01", :cfitsio), (One, "DATE", :cfitsio)),
        "\x01DATE   = 1"      => ((One, "DATE", :cfitsio), (One, "\x01DATE", :cfitsio), (One, "DATE", :cfitsio)),
        "DA\x01TE   = 1"      => ((Comment, "DA", :lenient), (One, "DA\x01TE", :cfitsio), (Comment, "DA", :lenient)),
        "DATE\x7f   = 1"      => ((One, "DATE", :cfitsio), (One, "DATE\x7f", :cfitsio), (One, "DATE", :cfitsio)),
        "DéTE    = 1"        => ((One, "DéTE", :cfitsio), (One, "DéTE", :cfitsio), (One, "DéTE", :cfitsio)),
        "COMMENT\x01 text"   => ((Comment, "COMMENT", :cfitsio), (Comment, "COMMENT\x01", :cfitsio), (Comment, "COMMENT", :cfitsio)),
        "HIERARCH ESO\x01 A = 1" => ((Hierarch{Int}, "ESO  A", :cfitsio), (Hierarch{Int}, "ESO\x01 A", :cfitsio), (Hierarch{Int}, "ESO  A", :cfitsio)),
        #  CFITSIO ends a card at a NUL, and refuses a name with such a byte after its eighth
        "DATE\0   = 1"       => ((One, "DATE", :lenient), (Invalid, "DATE\0", :lenient), (One, "DATE", :lenient)),
        "ABCDEFG\x01= 1"     => ((One, "ABCDEFG", :cfitsio), (One, "ABCDEFG\x01", :cfitsio), (One, "ABCDEFG", :cfitsio)),
        "ABCDEFGH\x01 = 1"   => ((One, "ABCDEFGH", :lenient), (Comment, "ABCDEFGH", :lenient), (One, "ABCDEFGH", :lenient)),
        "LONGKEYWé = 1"      => ((One, "LONGKEYWé", :lenient), (Invalid, "LONGKEYW", :lenient), (One, "LONGKEYWé", :lenient)),
        "HIERARCH ESO DET A\x01 = 1" => ((Hierarch{Int}, "ESO DET A", :lenient), (Comment, "HIERARCH", :lenient), (Hierarch{Int}, "ESO DET A", :lenient)))

        for (standard, (type, key, syntax)) in zip(keys(FITSFiles.SYNTAXES), expected)
            card = reading(text, standard)
            @test (typename(card), card.key, card.standard) == (type, key, syntax)
        end
    end

    #  a card is written as it was read, and keeps its meaning, e.g. a tab is not lost
    for text in ("COMMENT\ttext", "KEY\t    = 1", "KEY=1", "KEY\t= 1", "hierarch eso det = 1", "HIERARCH ÉSO = 1", " END    = 1",
                 "KE Y    = 1", "history= 1", "comment = 1", "DATE\x01   = 1", "DéTE    = 1", "HIERARCH ESO\x01 A = 1", "ABCDEFGH\x01 = 1",
"DATE\0   = 1", "É\t", "É = 1\t"), standard in keys(FITSFiles.SYNTAXES)
        card = quiet(() -> parse(Card, padded(text); standard))
        @test FITSFiles.card_image(card) == padded(text)
        again = reading(FITSFiles.card_image(reading(text, standard)), standard)
        @test isequal((typename(again), again.key, again.value), (typename(reading(text, standard)), reading(text, standard).key, reading(text, standard).value))
    end
    for text in ("bCONTINUE=1", "continue_=1")
        @test reading(text, :cfitsio).value == 1
        @test FITSFiles.card_image(reading(text, :cfitsio)) == padded(text)
    end

    #  a parsed card that has a byte that is not ASCII is written as it was read, whatever it is, e.g., a comment that has one
    for text in ("key     = 1 / é", "KEY     =1 / é", "DATE\n   = 'é'", "\n       = 1 / é")
        @test FITSFiles.card_image(reading(text, :cfitsio)) == padded(text)
    end

    #  what the writers do not give is recorded by the format: the columns of the keyword and of the equals sign, lower case letters, tabs, control
    #  characters, and a missing quote
    for text in ("KEY     =1", "KEY=1", " KEY    = t", "key     = 1.5d3 / c", "LONGKEYWORD = 1", "KEY     =\t1", "KEY     =/ c",
                 "KEY     = 'a\tb' / x\ty", "KEY     = 'open", "HIERARCHk= '1", "CONTINUE  \t'", "CONTINUE    '", "CONTINUE  \t'B",
                 "KEY     = 1 / \0x", "KEY     = 1.0 / [m/s] é", "key     = 'é' / é", " .ke\n  = 'é'"), standard in keys(FITSFiles.SYNTAXES)
        card = quiet(() -> parse(Card, padded(text); standard))
        @test FITSFiles.card_image(card) == padded(text)
        @test FITSFiles.card_image(copy(card)) == padded(text)
    end
    format = quiet(() -> parse(Card, padded("key     =\t1"))).format
    @test (format.kbeg, format.equl, format.lower, format.blanks, format.closed) == (1, 9, 0x07, [(10, 0x09)], true)
    format = quiet(() -> parse(Card, padded(" KEY    = 'a"); standard = :lenient)).format
    @test (format.kbeg, format.equl, format.closed) == (2, 9, false)
    format = parse(Card, padded("KEY     = 1")).format
    @test (format.kbeg, format.equl, format.lower, format.blanks, format.closed) == (1, 0, 0, [], true)

    #  bytes that are not ASCII are kept, and, if they are not UTF-8, are ? in the strings
    @test quiet(() -> parse(Card, padded("KEY     = 'é' / é"))).value == "é"
    @test quiet(() -> parse(Card, padded("KEY     = 'é' / é"))).comment == "é"
    for bytes in ([codeunits("KEY     = '"); 0xe9; codeunits("' / "); 0xc3], [codeunits("D"); 0xe9; codeunits("TE    = 1")],
                  [codeunits("COMMENT caf"); 0xe9])
        text = padded(String(copy(bytes)))
        for standard in keys(FITSFiles.SYNTAXES)
            card = quiet(() -> parse(Card, text; standard))
            @test codeunits(FITSFiles.card_image(card)) == codeunits(text)
            @test isvalid(card.key) && isvalid(card.comment) && (!(card.value isa AbstractString) || isvalid(card.value))
        end
    end

    #  a changed card is written in the standard form
    for (text, image) in (("key     =\t1", "KEY     = 2"), ("KEY     =1", "KEY     = 2"), ("continue_x = 1 / é", "HIERARCH CONTINUE_X = 2       / ?"))
        card = quiet(() -> FITSFiles.setvalue!(parse(Card, padded(text)), 2))
        @test FITSFiles.card_image(card) == padded(image)
    end

    #  a card that does not have the syntax of the standard is a warning, except with :lenient
    @test_logs (:warn, r"does not have the syntax of standard = :fitsv4 .* it has the syntax of :cfitsio") parse(Card, padded("key     = 1"); standard = :fitsv4)
    @test_logs (:warn, r"standard = :cfitsio .* it has the syntax of :lenient") parse(Card, padded(" KEY    = 1"))
    @test_logs (:warn, r"no standard reads it") parse(Card, padded("KEY     = 1 000"))
    @test_logs parse(Card, padded("key     = 1"))
    @test_logs parse(Card, padded(" KEY    = 1"); standard = :lenient)
    @test_logs parse(Card, padded("KEY     = 1"); standard = :fitsv4)
    @test_logs (:warn, r"does not have the syntax of standard = :fitsv4") parse(Card, padded("KEY     =1"); standard = :fitsv4)
    #  so is a tab in the keyword field, and commentary that CFITSIO reads a value from
    @test_logs (:warn, r"has a tab in the keyword field") parse(Card, padded("KEY\t    = 1"))
    @test_logs (:warn, r"CFITSIO reads a value") parse(Card, padded("NOTE    see x=1"))
    @test_logs parse(Card, padded("NOTE    see x=1"); standard = :fitsv4)
    @test_logs parse(Card, padded("NOTE    see x=1"); standard = :lenient)
    @test_logs parse(Card, padded("KEY\t    = 1"); standard = :lenient)
    @test_logs parse(Card, padded("COMMENT a\tb = c"))
    @test_logs parse(Card, padded("HISTORY \t= 1"))

    #  :fitsv4 reads a record that is not of the FITS Standard as :lenient does, also one that is commentary to the FITS Standard
    @test quiet(() -> parse(Card, padded("key     = 1"); standard = :fitsv4)).value == 1
    @test quiet(() -> parse(Card, padded("KEY     =1"); standard = :fitsv4)).value == 1
    @test typename(parse(Card, padded("NOTE    see x=1"); standard = :fitsv4)) == Comment
    for (text, value) in (("NAXIS1  =4", 4), ("BITPIX  =8", 8), ("SIMPLE  =T", true))
        card = quiet(() -> parse(Card, padded(text); standard = :fitsv4))
        @test card.value === value && card.standard == :cfitsio && FITSFiles.card_image(card) == padded(text)
    end

    #  the card that follows another
    @test typename(parse(Card, padded("CONTINUE  'a'"), nothing)) == Comment
    @test parse(Card, padded("key     = 1"), nothing).value == 1

    #  a card that is made records its syntax, and is warned about if it is not that of the standard
    @test Card("KEY", 1).standard == :fitsv4
    @test copy(reading("key     = 1", :cfitsio)).standard == :cfitsio
    @test Card("HIERARCH ESO DET", 1).standard == :fitsv4
    @test (@test_logs Card("HIERARCH", "eso.det", 1, "")).standard == :cfitsio
    @test_logs (:warn, r"does not have the syntax of standard = :fitsv4") Card("HIERARCH", "eso.det", 1, ""; standard = :fitsv4)
    @test_logs (:warn, r"has a tab") Card("KEY\t", 1)
    @test_logs Card("KEY\t", 1; standard = :lenient)
    @test_logs Card("KEY", 1; standard = :fitsv4)
    @test_throws ArgumentError Card("KE\tY", 1)
    for make in (() -> Card("KEY", 1; standard = :astropy), () -> parse(Card, padded("KEY     = 1"); standard = :astropy),
                 () -> parse(Card, padded("KEY     = 1"), nothing; standard = :astropy))
        @test_throws ArgumentError make()
    end

    @test_logs (:warn, r"not printable ASCII in the keyword field") parse(Card, padded("DATE\x01   = 1"))
@test_logs parse(Card, padded("DATE\x01   = 1"); standard = :lenient)

#  a card whose value is changed is 80 bytes, and is read as the card that was written
for text in ("DATE\x01   = 1", "DéTE    = 1", "HIERARCH ESO DÉT = 1", "HIERARCH ESO\x01 A = 1", "KE.Y    = 1", "LONGKEYWORD = 1",
             "continue_x = 1", "continued = 1")
    card = quiet(() -> FITSFiles.setvalue!(parse(Card, padded(text)), 2))
    image = FITSFiles.card_image(card)
    @test ncodeunits(image) == 80
    again = reading(image, :cfitsio)
    @test (again.key, again.value) == (card.key, 2)
end
#  a name that begins with CONTINUE is commentary, unless it follows HIERARCH
card = @test_logs (:warn, r"begins with CONTINUE") FITSFiles.setvalue!(parse(Card, padded("continue_x = 1")), 2)
@test FITSFiles.card_image(card) == padded("HIERARCH CONTINUE_X = 2")

#  a header is read with the standard, which warns of what other readers may read otherwise, and is written as it was read
    function header(texts...)
        text = join(padded.(["SIMPLE  =                    T", "BITPIX  =                    8", "NAXIS   =                    0",
                             texts..., "END"]))
        Vector{UInt8}(text * " "^(2880 - ncodeunits(text)))
    end
    function written(hdus)
        buffer = IOBuffer()
        write(buffer, hdus; strict = false)
        take!(buffer)
    end
    for (text, key, pattern) in (("KEY\t    = 1", "KEY", r"keyword field of \"KEY\" has a tab"),
            ("COMMENT\ttext", "COMMENT", r"keyword field of \"COMMENT\" has a tab"),
            ("NOTE    see x=1", "NOTE", r"CFITSIO reads a value from the commentary of \"NOTE\""))
        bytes = header(text)
        hdus = @test_logs (:warn, pattern) fits(IOBuffer(bytes))
        @test hdus[1].cards[4].key == key
        @test written(hdus) == bytes
        #  the warning is of the read, not of the write
        @test_logs write(IOBuffer(), hdus)
        @test (@test_logs fits(IOBuffer(bytes); standard = :lenient))[1].cards[4].key == key
    end
    #  a card with a tab is not of the form of the FITS Standard, and the tab is not lost
    for text in ("KEY\t    = 1", "COMMENT\ttext")
        bytes = header(text)
        hdus = @test_logs (:warn, r"not of the form of a keyword record") fits(IOBuffer(bytes); standard = :fitsv4)
        @test written(hdus) == bytes
        @test_throws ArgumentError write(IOBuffer(), hdus)
    end
    #  what CFITSIO does not read is not used
    for text in (" KEY    = 1", "KE Y    = 1", "hierarch eso det = 1")
        bytes = header(text)
        hdus = @test_logs (:warn, r"not of the form of a keyword record") fits(IOBuffer(bytes))
        @test typename(hdus[1].cards[4]) == Invalid
        @test written(hdus) == bytes
    end
    #  a name with a byte that is not printable ASCII is read as CFITSIO reads it, and, like a string that has one, is a warning, and is written
#  only with strict = false
for (text, key) in (("DATE\x01   = 1", "DATE\x01"), ("DéTE    = 1", "DéTE"), ("HIERARCH ESO\x01 A = 1", "ESO\x01 A"))
    bytes = header(text)
    hdus = @test_logs (:warn, r"not of the form of a keyword record") fits(IOBuffer(bytes))
    @test hdus[1].cards[key] == 1
    @test !haskey(hdus[1].cards, "DATE")
    @test written(hdus) == bytes
    @test_throws ArgumentError write(IOBuffer(), hdus)
    hdus[1].cards[key] = 2
    @test length(written(hdus)) == 2880
end
#  CFITSIO does not open the header of an array with a name of more than 8 characters that is not printable
bytes = header("LONGKEYWORD\x01 = 1")
@test_throws ArgumentError fits(IOBuffer(bytes))
#  (the :fitsv4 and :lenient standards read it)
for standard in (:fitsv4, :lenient)
    hdus = quiet(() -> fits(IOBuffer(bytes); standard))
    @test haskey(hdus[1].cards, "LONGKEYWORD")
    @test quiet(() -> written(hdus)) == bytes
end
#  what CFITSIO reads of such a name is not used
for text in ("DATE\0   = 1",)
    bytes = header(text)
    hdus = @test_logs (:warn, r"not of the form of a keyword record") fits(IOBuffer(bytes))
    @test !haskey(hdus[1].cards, "LONGKEYWORD") && !haskey(hdus[1].cards, "DATE")
    @test written(hdus) == bytes
end
for text in ("comment = 1", "key     = 1", "KE.Y    = 1", "LONGKEYWORD = 1")
        bytes = header(text)
        hdus = @test_logs fits(IOBuffer(bytes))
        @test written(hdus) == bytes
    end
    #  the reader of the cards of a header
    cards = quiet(() -> read(IOBuffer(header("key     = 1")), Card))[1]
    @test typename(cards[4]) == One
    cards = quiet(() -> read(IOBuffer(header("key     = 1")), Card; standard = :fitsv4))[1]
    @test typename(cards[4]) == One && cards[4].standard == :cfitsio
    @test_throws ArgumentError read(IOBuffer(header("KEY     = 1")), Card; standard = :astropy)
end
