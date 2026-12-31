@testset "Card value patterns of the standards" begin
    typename = FITSFiles.typename
    padded(text) = text * " "^(80 - ncodeunits(text))
    quiet(f) = Base.CoreLogging.with_logger(f, Base.CoreLogging.NullLogger())
    reading(text, standard) = quiet(() -> parse(Card, padded(text); standard))
    STANDARDS = (:fitsv4, :cfitsio, :lenient)

    #  the value of each form, and the syntax of its card, or nothing if no standard reads a value
    for (text, expected) in (
        "KEY     = 1"            => (1, :fitsv4),
        "KEY     = 1 / c"        => (1, :fitsv4),
        "KEY     = TRUE"         => (true, :cfitsio),
        "KEY     = FALSE / c"    => (false, :cfitsio),
        "KEY     = true"         => (true, :lenient),
        "KEY     = t"            => (true, :lenient),
        "KEY     = 1 text"       => (1, :cfitsio),
        "KEY     = T text"       => (true, :cfitsio),
        "KEY     = 'abc' text"   => ("abc", :cfitsio),
        "KEY     = 'abc'text"    => nothing,
        "KEY     = 'abc"         => ("abc", :cfitsio),
        "KEY     = 1.5e2"        => (150, :cfitsio),
        "KEY     = 1.5d2"        => (150, :cfitsio),
        "KEY     = 1\t"          => (1, :cfitsio),
        "KEY     = \t1"          => (1, :cfitsio),
        "KEY     = \tT"          => (true, :cfitsio),
        "KEY     = (1.5d0, 2)"   => (1.5 + 2im, :cfitsio),
        "KEY     = 1 / a\tb"     => (1, :cfitsio),
        "KEY     = 1 000"        => nothing,
        "KEY     = 1.5 E2"       => nothing,
        "KEY     = + 1"          => nothing,
        "KEY     = 0x10"         => nothing,
        "KEY     = FOO"          => nothing,
        "KEY     = TRUEST"       => nothing,
        "KEY     = 'a'b'"        => nothing,
    )
        cards = map(standard -> reading(text, standard), STANDARDS)
        if isnothing(expected)
            @test all(card -> typename(card) == FITSFiles.Invalid, cards)
            continue
        end
        value, syntax = expected
        first_ = findfirst(==(syntax), STANDARDS)
        for (j, card) in enumerate(cards)
            @test card.standard === syntax
            #  (a standard reads the syntaxes that are as strict as it, or stricter)
            j < first_ ? @test(typename(card) == FITSFiles.Invalid) : @test(card.value == value)
            @test repr(card) == padded(text)
        end
    end

    #  a comment may follow a value without a slash, and units may begin it
    for (text, (value, comment)) in (
        "KEY     = 1 some text"      => (1, "some text"),
        "KEY     = 1    [m] text"    => (1, "text"),
        "KEY     = (1, 2) text"      => (1 + 2im, "text"),
        "KEY     = 'abc'    text"    => ("abc", "text"),
        "HIERARCH ESO A = 1 text"    => (1, "text"),
        "HIERARCH ESO A = TRUE text" => (true, "text"),
    )
        card = reading(text, :cfitsio)
        @test (card.value, card.comment) == (value, comment)
        @test repr(card) == padded(text)
        #  with a new value, the comment follows a slash
        new = value isa AbstractString ? "other" : value isa Bool ? false : 7
        edited = FITSFiles.setvalue!(copy(card), new)
        @test occursin(" / ", repr(edited))
        @test parse(Card, repr(edited)).value == new
        @test parse(Card, repr(edited)).comment == comment
    end

    #  renaming keeps a comment that has no slash
    card = reading("KEY     = 1 text", :cfitsio)
    hdu = HDU(Primary, missing, [card])
    renamed = FITSFiles.rename(card, "OTHER")
    @test (renamed.value, renamed.comment) == (1, "text")
    @test parse(Card, repr(renamed); standard = :cfitsio).comment == "text"

    #  a new value of a logical that is a word
    card = reading("KEY     = TRUE / c", :cfitsio)
    @test reading(rstrip(repr(FITSFiles.setvalue!(copy(card), false))), :cfitsio).value == false
    card = reading("KEY     = FALSE", :cfitsio)
    @test reading(rstrip(repr(FITSFiles.setvalue!(copy(card), true))), :cfitsio).value == true

    #  a name that has a control character and a byte that is not ASCII, and a value that a tab follows
    name = "/key\x01écomment =1\t/\tc"
    for standard in (:cfitsio, :lenient)
        @test typename(reading(name, standard)) <: FITSFiles.Value
        @test reading(name, standard).value == 1
    end
    @test typename(reading(name, :fitsv4)) == FITSFiles.Invalid

    #  the patterns of CFITSIO and of a lenient read are those of groups of the FITS Standard
    for pattern in (FITSFiles.VALUE_CFITSIO, FITSFiles.VALUE_LENIENT)
        @test FITSFiles.groupindexes(pattern) == FITSFiles.VALUE_GROUPS
    end

    #  (the functions that make these patterns run only when the package is precompiled)
    for (field, value, hierarch) in ((FITSFiles.cfitsiofield, FITSFiles.VALUE_CFITSIO, FITSFiles.HIERARCH_CFITSIO),
            (FITSFiles.lenientfield, FITSFiles.VALUE_LENIENT, FITSFiles.HIERARCH_LENIENT))
        @test value.pattern == "^" * field(FITSFiles.CONTINUEDSTRING)
        @test hierarch.pattern == "^" * FITSFiles.HIERARCH_FIELD * field(FITSFiles.PLAINSTRING)
    end
end
