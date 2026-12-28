@testset "Card numbers" begin
    ###  Regression tests: numbers  ###

    #  a floating-point number is a Float32 only if no precision is lost.
    @test FITSFiles.parsenumber("1.489") === 1.489
    @test FITSFiles.parsenumber("-99.9") === -99.9
    @test FITSFiles.parsenumber("1.5E-5") === 1.5e-5
    @test FITSFiles.parsenumber("1E5") === 1.0f5
    @test FITSFiles.parsenumber("1234567.891") === 1234567.891
    @test FITSFiles.parsenumber("12345678901.5") === 12345678901.5
    @test FITSFiles.parsenumber("1.23456789012E5") === 1.23456789012e5
    @test FITSFiles.parsenumber("1.0E50") === 1.0e50
    @test FITSFiles.parsenumber("1.0D5") === 1.0e5
    @test FITSFiles.parsenumber("123") === 123
    @test parse(Card, rpad("KEY     =          1234567.891", 80)).value === 1234567.891

    #  a number that is exact in single precision is a Float32, and otherwise a Float64, so that the text of a number is not changed to
    #  the nearest number of a Float32, e.g., 266.400000 is not 266.39999f0.
    @test FITSFiles.parsenumber("0.5") === 0.5f0
    @test FITSFiles.parsenumber("1.0") === 1.0f0
    @test FITSFiles.parsenumber("1.0E2") === 100.0f0
    @test FITSFiles.parsenumber("0.1") === 0.1
    @test FITSFiles.parsenumber("1E30") === 1.0e30
    @test FITSFiles.parsenumber("266.400000") === 266.4
    @test parse(Card, rpad("CRVAL1  =           266.400000", 80)).value === 266.4
    @test Float64(FITSFiles.parsenumber("266.400000")) == parse(Float64, "266.400000")
    #  the text of a Float32 that is not exact in double precision is read as the Float64 of the text, which is not the Float32, and the text
    #  of a Float32 that is exact is read as the Float32
    for x in (0.1f0, 266.4f0, 1.489f0)
        card = parse(Card, repr(Card("K", x)))
        @test card.value isa Float64 && card.value == parse(Float64, string(x)) && card.value != x
    end
    for x in (0.5f0, 1.0f0, 100.0f0, 0.15625f0)
        @test parse(Card, repr(Card("K", x))).value === x
    end

    #  complex numbers with E exponents are single precision.
    @test parse(Card, rpad("KEY     = (1.0E3, -2.0E1)", 80)).value === 1000.0f0 - 20.0f0im

    #  a complex number has the smallest type that holds both of its parts.
    @test FITSFiles.parsecomplex("123", "45") === Complex(123, 45)
    @test FITSFiles.parsecomplex("1.5", "-2.5") === 1.5f0 - 2.5f0im
    @test FITSFiles.parsecomplex("1.5", "2") === 1.5f0 + 2.0f0im
    @test FITSFiles.parsecomplex("1.0D3", "2.0") === 1000.0 + 2.0im
    @test FITSFiles.parsecomplex("1.23456789012E0", "1.0E0") === 1.23456789012 + 1.0im
    @test FITSFiles.parsecomplex("1.0E3", "1.0E50") === 1000.0 + 1.0e50im

    #  non-finite values cannot be represented.
    for value in (NaN, Inf, -Inf, NaN32, Inf32, complex(1.0, NaN))
        @test_throws "Value is not finite." Card("KEY", value)
        @test_throws "Value is not finite." Card("HIERARCH", "ESO A", value, "")
    end

    #  a long Float64 without an exponent is truncated to fit the fixed-format field.
    card = Card("KEY", -0.00012345678901234567)
    @test repr(card) == rpad("KEY     = -0.00012345678901234", 80)
    @test parse(Card, repr(card)).value === -0.00012345678901234
    #  a long exponent form is truncated by the excess length, not by one character.
    card = Card("KEY", -1.2345678901234567e-100)
    @test repr(card) == rpad("KEY     = -1.234567890123D-100", 80)
    @test parse(Card, repr(card)).value === -1.234567890123e-100

    ###  Regression tests: large integers  ###

    #  an integer has the smallest type that holds it.
    @test FITSFiles.parsenumber("9223372036854775807") === typemax(Int64)
    @test FITSFiles.parsenumber("9223372036854775808") === Int128(typemax(Int64)) + 1
    @test FITSFiles.parsenumber("-170141183460469231731687303715884105728") === typemin(Int128)
    @test FITSFiles.parsenumber("170141183460469231731687303715884105728") ==
          big(typemax(Int128)) + 1
    @test FITSFiles.parsenumber("170141183460469231731687303715884105728") isa BigInt
    @test FITSFiles.parsenumber("-12345678901234567890123456789012345678901234567890") ==
          -big"12345678901234567890123456789012345678901234567890"

    #  a card with an integer that does not fit in 128 bits is read and written.
    img = rpad("KEY     = 12345678901234567890123456789012345678901234567890 / a comment", 80)
    card = parse(Card, img)
    @test card.value == big"12345678901234567890123456789012345678901234567890"
    @test card.comment == "a comment"
    @test parse(Card, repr(card)).value == card.value
    @test parse(Card, repr(Card("KEY", big(10)^60))).value == big(10)^60

    #  a complex number can have large integer parts.
    @test FITSFiles.parsecomplex("12345678901234567890123456789012345678901234567890", "1") ==
          complex(big"12345678901234567890123456789012345678901234567890", 1)
    #  A mantissa with more than one integer digit is written with all of its digits, since the
    #  exponent form has one digit before the decimal point.
    @testset "exponent precision" begin
        for (text, vfmt) in (("56.53E+13", "%.3E"), ("33.65D-31", "%.3e|-"), ("-99E+15", "%.1E"), ("0.5E3", "%.1E|-"),
            (".5E3", "%.1E|-"), ("1.500E3", "%.3E|-"), ("0.00E0", "%.2E|-"), ("12E3", "%.1E|-"), ("123.456E+10", "%.5E"),
            ("0012.5D1", "%08.2e|-"), ("1.5E+3", "%.1E"))
            @test FITSFiles.realfmt(text) == vfmt
        end
        for text in ("56.53E+13", "33.65D-31", "-99E+15", "-16D+1", "123.456E+10", "99.99999E-5", "0012.5D1", "-52.25D-8",
            "66.55D+25", "-68.24D+35", "12E3", "999.9E-9")
            value = FITSFiles.parsenumber(text)
            written = FITSFiles.printfmt(FITSFiles.realfmt(text), value)
            @test FITSFiles.parsenumber(written) == value
            @test FITSFiles.parsenumber(FITSFiles.printfmt(FITSFiles.complexfmt("(" * text * ", " * text * ")"), complex(value, value))[2:(end-1)] |>
                  x -> first(split(x, ",")) |> strip) == value
        end
    end

    #  The parts of a complex number are integers only if both are integers, and otherwise floats that hold the
    #  integer parts exactly.
    @testset "complex parts" begin
        @test FITSFiles.parsecomplex("1", "2") === Complex(1, 2)
        @test FITSFiles.parsecomplex("1.5", "2.5") === ComplexF32(1.5, 2.5)
        @test FITSFiles.parsecomplex("1", "2.5") === ComplexF32(1, 2.5)
        @test FITSFiles.parsecomplex("1.5D0", "2") === ComplexF64(1.5, 2)
        @test FITSFiles.parsecomplex("756478251", "121.804") === ComplexF64(756478251, 121.804)
        @test real(FITSFiles.parsecomplex("756478251", "121.804")) == 756478251
        @test FITSFiles.parsecomplex("2.5", "3847950226") isa ComplexF64
        @test FITSFiles.parsecomplex("16777216", "1.5") isa ComplexF32
        @test FITSFiles.parsecomplex("16777217", "1.5") isa ComplexF64
        @test real(FITSFiles.parsecomplex("9007199254740993", "1.5")) == 9007199254740993
        @test FITSFiles.parsecomplex("9007199254740993", "1.5") isa Complex{BigFloat}
        @test FITSFiles.parsecomplex("12345678901234567890123456789012345678901234567890", "1") isa Complex{BigInt}
        @test FITSFiles.parsecomplex("123456789012345678901234567890", "1") isa Complex{Int128}
        for image in ("KEY     = (756478251, 121.804)", "KEY     = (+3847950226 ,-348.731) / c",
            "HIERARCH ESO A = (756478251, 121.804)")
            card = parse(Card, rpad(image, 80))
            @test real(card.value) == parse(Int, match(r"\(\+?(\d+)", image)[1])
            @test repr(card) == rpad(image, 80)
        end
    end

    #  The text of a value with a format is read as the value only if no digits are lost.
    @testset "readsas" begin
        #  the text is read as the value.
        for (vfmt, value) in (("%.2f", 2.5), ("%d", 12), ("%03d", 7), ("%+d", 5), ("%5.1f", 2.5), ("%e", 1.5), ("%s", 1.5),
            ("%.2E|-", 1.5e10), ("%.3E", 1.234e-5), ("%.2f", 1.5f0), ("%.1f", 0.1f0), ("%.2e", 1.5), ("%.1e|-", 3.0e8),
            ("%d", big(10)^30), ("%d", Int128(10)^20), ("%.3f", Float16(1.5)), ("%x", 5),
            ("(%d, %d)", 1 + 2im), ("(%.1f, %.1f)", 1.5 + 2.5im), ("( %.1f , %.1f )", 1.5f0 + 2.5f0im))
            @test FITSFiles.readsas(vfmt, value)
        end
        #  the text is another value, since digits are lost.
        for (vfmt, value) in (("%.1f", 2.567), ("%.0f", 2.5), ("%.2f", 1.2345678901234567), ("%o", 8), ("%.1E", 1.25e10),
            ("%.1f", 0.12f0), ("(%.1f, %.1f)", 1.55 + 2.5im), ("(%.1f, %.1f)", 1.5 + 2.55im), ("%.2f", 1.0e-5))
            @test !FITSFiles.readsas(vfmt, value)
        end
        #  the format cannot be written for the value.
        for (vfmt, value) in (("%d", 2.5), ("%d", 1.5f0), ("(%d, %d)", 1.5 + 2im), ("%q", 1))
            @test !FITSFiles.readsas(vfmt, value)
        end
        #  the text is not a number.
        for (vfmt, value) in (("%x", 255), ("%c", 65), ("%x", 3735928559), ("(%x, %x)", 255 + 10im), ("(%c, %c)", 65 + 66im))
            @test !FITSFiles.readsas(vfmt, value)
        end
        #  a complex format that does not give two numbers in parentheses is not a number.
        @test !FITSFiles.readsas("(%.1f)", 1.5 + 2.5im)
        #  the format is kept for a value that is read as the value, and is dropped for another value.
        @test FITSFiles.keepfmt("%.2f", 2.5) == "%.2f" && FITSFiles.keepfmt("%.2f", 2.567) == ""
        @test FITSFiles.keepfmt("%x", 255) == "" && FITSFiles.keepfmt("%d", 255) == "%d"
    end

    #  A card that is not changed is written as it is read, whatever the form of its number is
    @testset "numbers are written as they are read" begin
        texts = (".5", "-.5", "+.5", "5.", "+5", "-0", "+0", "007", "-007", "0.50", "00.5", "-0.0", "1E5", "1E+5", "1E05", "1E005",
            "1.0E+005", "56.53E+13", "10.E3", "0.5E1", ".5E3", "0.05E1", "1.D5", "3.14159265358979323846", "1.0000000000000000000001",
            "(.5, 1.)", "(1, 007)", "(-0, +5)", "(1.0E5, -.5)", "( 3.14159265358979323846 , 1E05 )")
        for text in texts, image in ("MYKEY   = " * lpad(text, 20), "MYKEY   = " * text * " / [m] c", "HIERARCH ESO A = " * text)
            image = rpad(image, 80)
            @test repr(parse(Card, image)) == image
            @test repr(copy(parse(Card, image))) == image
        end
        #  a changed value has the printf format of the number, if it is written with it without a loss of digits
        changed(text, value) = strip(repr(FITSFiles.setvalue!(parse(Card, rpad("MYKEY   = " * lpad(text, 20), 80)), value))[11:end])
        @test changed("56.53E+13", 1.5e3) == "1.500E+03"
        @test changed(".5", 0.7) == "0.7"
        @test changed("007", 12) == "012"
        @test changed("3.14159265358979323846", 2.5) == "2.50000000000000000000"
        @test changed("-0", 0) == "-0" && changed("-0", 1) == "1"
        @test changed("-0.0", 0.0) == "0.0"
    end
end
