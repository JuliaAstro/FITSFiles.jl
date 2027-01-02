@testset "Units" begin
    #  the value of a card with its units.
    withunits(card) = isnothing(card.units) ? card.value : card.value * card.units

    ####    Test the ASCII FITS strings of units    ####

    #  the units are written as ASCII strings of the FITS standard, i.e., Tables 3, 4, and 5.
    for (unit, text) in ((u"m", "m"), (u"km/s", "km s-1"), (u"μm", "um"), (u"nm", "nm"), (u"Å", "Angstrom"),
                         (u"°", "deg"), (u"Ω", "Ohm"), (u"kΩ", "kOhm"), (u"arcsecond", "arcsec"),
                         (u"arcminute", "arcmin"), (u"Msun", "solMass"), (u"Lsun", "solLum"),
                         (u"Rsun", "solRad"), (u"kg*m^2/s^2", "kg m2 s-2"), (u"m^(1/2)", "m**(1/2)"),
                         (u"m^(-3/2)", "m**(-3/2)"), (u"pc", "pc"), (u"Mpc", "Mpc"), (u"Jy", "Jy"),
                         (u"mJy", "mJy"), (u"yr", "yr"), (u"hr", "h"), (u"minute", "min"), (u"d", "d"),
                         (u"ly", "lyr"), (u"mas", "mas"), (u"keV", "keV"), (u"erg", "erg"), (u"GHz", "GHz"),
                         (u"Jy/sr", "Jy sr-1"), (u"km/s/Mpc", "km Mpc-1 s-1"), (u"cm^-3", "cm-3"),
                         (u"s^-1", "s-1"), (u"AU", "AU"), (u"Gauss", "G"), (u"K", "K"), (u"rad", "rad"))
        @test FITSFiles.formunit(unit) == text
        @test isascii(FITSFiles.formunit(unit))
    end

    #  a quantity without units has an empty string.
    @test FITSFiles.formunit(Unitful.NoUnits) == ""

    #  an affine unit has no name in the FITS standard, and is an error instead of the units of its scale.
    @test_throws ArgumentError FITSFiles.formunit(u"°C")
    @test_throws "has no FITS name" FITSFiles.formunit(u"°F")
    @test_throws ArgumentError Card("KEY", 20.0 * u"°C", "c")

    ####    Test the units of a card    ####

    #  the units of a card value are written in ASCII at the beginning of the comment.
    for (value, text) in ((1.5f0 * u"km/s", "[km s-1] c"), (5 * u"°", "[deg] c"), (2.5 * u"Å", "[Angstrom] c"),
                          (3.0f0 * u"μm", "[um] c"), ((1.0f0 + 2.0f0im) * u"Ω", "[Ohm] c"),
                          (2.5 * u"erg/s/cm^2/Å", "[Angstrom-1 erg cm-2 s-1] c"),
                          (2.5f0 * u"Msun", "[solMass] c"), (1 * u"arcsecond", "[arcsec] c"))
        card = Card("KEY", value, "c")
        @test isascii(repr(card))
        @test occursin("/ $text", repr(card))
        @test parse(Card, repr(card); units = false).comment == text
        card = Card("HIERARCH", "ESO A", value, "c")
        @test isascii(repr(card))
        @test occursin("/ $text", repr(card))
        @test parse(Card, repr(card); units = false).comment == text
    end

    #  the units are written without a comment, with other padding, and when the value is set.
    @test parse(Card, repr(Card("KEY", 5 * u"°")); units = false).comment == "[deg]"
    @test parse(Card, repr(Card("KEY", 5 * u"°", "c"; upad = 3)); units = false).comment == "[deg]   c"
    @test isascii(repr(FITSFiles.setvalue!(Card("KEY", 5), 5.0f0 * u"Å")))
    @test parse(Card, repr(FITSFiles.setvalue!(Card("KEY", 5, "c"), 5.0f0 * u"Å")); units = false).comment == "[Angstrom] c"
    @test parse(Card, repr(FITSFiles.setvalue!(Card("HIERARCH", "ESO A", 5, "c"), 5.0f0 * u"°")); units = false).comment == "[deg] c"

    #  the value does not change.
    @test withunits(parse(Card, repr(Card("KEY", 1.5f0 * u"km/s", "c")))) === 1.5f0 * u"km/s"
    @test parse(Card, repr(Card("KEY", 1.5f0 * u"km/s", "c")); units = false).value === 1.5f0
    ####    Test the parsing of FITS unit strings    ####

    #  the units of the FITS standard, with the powers and the separators of Table 6.
    for (text, unit) in (("m", u"m"), ("km s-1", u"km/s"), ("km/s", u"km/s"), ("km/s/Mpc", u"km/s/Mpc"),
                         ("m2", u"m^2"), ("m**2", u"m^2"), ("m^2", u"m^2"), ("m**-2", u"m^-2"),
                         ("m-2", u"m^-2"), ("m+2", u"m^2"), ("m**(1/2)", u"m^(1/2)"), ("m^(3/2)", u"m^(3/2)"),
                         ("m**(1.5)", u"m^(3/2)"), ("m**(-1/2)", u"m^(-1/2)"), ("kg m2 s-2", u"kg*m^2/s^2"),
                         ("kg.m.s-2", u"kg*m/s^2"), ("kg*m/s**2", u"kg*m/s^2"), ("kg m s-2", u"kg*m/s^2"),
                         ("um", u"μm"), ("us", u"μs"), ("u", u"u"), ("deg", u"°"), ("arcsec", u"arcsecond"),
                         ("arcmin", u"arcminute"), ("Angstrom", u"Å"), ("Ohm", u"Ω"), ("kOhm", u"kΩ"),
                         ("h", u"hr"), ("min", u"minute"), ("d", u"d"), ("a", u"yr"), ("yr", u"yr"),
                         ("solMass", u"Msun"), ("solLum", u"Lsun"), ("solRad", u"Rsun"), ("lyr", u"ly"),
                         ("pc", u"pc"), ("kpc", u"kpc"), ("Jy", u"Jy"), ("mJy", u"mJy"), ("G", u"Gauss"),
                         ("barn", u"b"), ("eV", u"eV"), ("keV", u"keV"), ("mas", u"mas"), ("Hz", u"Hz"),
                         ("GHz", u"GHz"), ("H", u"H"), ("K", u"K"), ("rad", u"rad"), ("erg", u"erg"),
                         ("erg/s/cm**2/Angstrom", u"erg/s/cm^2/Å"), ("(m/s)**2", u"m^2/s^2"),
                         ("sqrt(m)", u"m^(1/2)"), ("m (s)", u"m*s"), (" m  s ", u"m*s"),
                         ("m/s*K", u"m/s*K"), ("m/s/K", u"m/s/K"), ("h2", u"hr^2"))
        @test FITSFiles.parseunit(text) == unit
    end

    #  the units of counting that are not in Unitful.
    for (text, name) in (("pix", "pix"), ("pixel", "pix"), ("ct", "ct"), ("count", "ct"), ("ph", "ph"),
                         ("photon", "ph"), ("adu", "adu"), ("beam", "beam"), ("chan", "chan"),
                         ("bin", "bin"), ("voxel", "voxel"), ("bit", "bit"), ("byte", "byte"), ("kbit", "kbit"))
        @test FITSFiles.formunit(FITSFiles.parseunit(text)) == name
    end
    @test FITSFiles.formunit(FITSFiles.parseunit("Jy/beam")) == "beam-1 Jy"
    @test FITSFiles.formunit(FITSFiles.parseunit("ct/s")) == "ct s-1"
    @test ustrip(uconvert(FITSFiles.parseunit("bit"), 1 * FITSFiles.parseunit("byte"))) == 8
    @test_throws Unitful.DimensionError 1 * FITSFiles.parseunit("pix") + 1 * FITSFiles.parseunit("ct")

    #  a scale factor returns a quantity.
    for (text, scale, expected) in (("10**3 m", 1000.0, u"m"), ("10^-3 Jy", 0.001, u"Jy"), ("10+3 m", 1000.0, u"m"),
                                    ("10-3 s", 0.001, u"s"), ("10**3 km s-1", 1000.0, u"km/s"))
        quantity = FITSFiles.parseunit(text)
        @test ustrip(quantity) ≈ scale
        @test Unitful.unit(quantity) == expected
    end

    #  a division may begin the string, and a power may be a number in parentheses without ** or ^.
    @test FITSFiles.parseunit("/m3") == u"m^-3"
    @test FITSFiles.parseunit("/ m") == u"m^-1"
    @test FITSFiles.parseunit("/m3 s") == u"s/m^3"
    @test FITSFiles.parseunit("/(m s)") == u"m^-1*s^-1"
    @test FITSFiles.parseunit("m(2)") == u"m^2"
    @test FITSFiles.parseunit("m(-2)") == u"m^-2"
    @test FITSFiles.parseunit("m(1.5)") == u"m^(3//2)"
    @test FITSFiles.parseunit("m(3/2)") == u"m^(3//2)"
    @test FITSFiles.parseunit("J(m s)") === nothing
    @test FITSFiles.parseunit("m(3/") === nothing
    @test FITSFiles.parseunit("m (2)") === nothing

    #  a string that is not a unit string, or has an unknown unit, is nothing.
    for text in ("", " ", "foo", "m/", "/", "m**", "m-", "m 2", "m s-", "log(m)/s", "log(log(m))", "log()", "log(foo)", "2 log(m)", "exp(m)", "c", "%", "m/s2/", "m**(1/", "m**(a)", "(m", "m)", "m s)", "10", "10**", "10**3", "m,s",
                 "m[s]", "m_s", "1 m", "m\$s", "m;s", "pc.", ".pc", "Mpc/", "m s -1", "k", "mmm", "dd", "ZYeV")
        @test FITSFiles.parseunit(text) === nothing
    end

    #  the name of a unit is not a physical constant, a Julia name, or an expression.
    for text in ("h*c", "c0", "ħ", "pi", "Inf", "NaN", "e", "im", "println", "1+1", "m^2+1", "u\"m\"")
        @test FITSFiles.parseunit(text) === nothing
    end

    #  the units of the standard are written and parsed as the same units.
    for unit in (u"m", u"km/s", u"μm", u"Å", u"°", u"Ω", u"kΩ", u"arcsecond", u"arcminute", u"Msun", u"Lsun", u"Rsun",
                 u"kg*m^2/s^2", u"m^(1/2)", u"m^(-3/2)", u"pc", u"Mpc", u"Jy", u"mJy", u"yr", u"hr", u"minute", u"d",
                 u"ly", u"mas", u"keV", u"erg", u"GHz", u"Jy/sr", u"km/s/Mpc", u"cm^-3", u"s^-1", u"AU", u"Gauss", u"K",
                 u"rad", u"erg/s/cm^2/Å")
        @test FITSFiles.parseunit(FITSFiles.formunit(unit)) == unit
    end

    ####    Test the units that are read from a comment    ####

    #  the units at the beginning of the comment of a number are the units of the value.
    for (img, value, comment) in (("K       = 5 / [km s-1] a velocity", 5 * u"km/s", "a velocity"),
                                  ("K       = 5 / [km/s]", 5 * u"km/s", ""),
                                  ("K       = 1.5 / [m] c", 1.5f0 * u"m", "c"),
                                  ("K       = 1.2345678901D0 / [pc]   c", 1.2345678901 * u"pc", "c"),
                                  ("K       = (1.0, 2.0) / [Jy] c", (1.0f0 + 2.0f0im) * u"Jy", "c"),
                                  ("K       = 1200. / [s] exposure time", 1200.0f0 * u"s", "exposure time"),
                                  ("K       = 5 / [Angstrom-1 erg cm-2 s-1] flux", 5 * u"erg/s/cm^2/Å", "flux"),
                                  ("K       = 5 / [pix] c", 5 * FITSFiles.FITSUnits.pix, "c"),
                                  ("K       = 5 / [Jy/beam] c", 5 * u"Jy" / FITSFiles.FITSUnits.beam, "c"),
                                  ("K       = 5 / [deg]", 5 * u"°", ""),
                                  ("HIERARCH ESO A = 2.5 / [um] c", 2.5f0 * u"μm", "c"))
        card = parse(Card, rpad(img, 80))
        @test withunits(card) === value
        @test card.value === ustrip(value)
        @test card.units == unit(value)
        @test card.comment == comment
        @test card isa Card{<:Union{Value{typeof(ustrip(value))}, Hierarch{typeof(ustrip(value))}}}
        #  the units are written in the form of the standard and read again.
        again = parse(Card, repr(card))
        @test withunits(again) === value
        @test again.comment == comment
        @test repr(again) == repr(card)
        #  the units are not read if not asked for.
        text = parse(Card, rpad(img, 80); units = false)
        @test typeof(text.value) <: Real || typeof(text.value) <: Complex
        @test startswith(text.comment, "[")
    end

    #  the image of a card is the same, if the units are written as they were.
    for img in ("K       = 5 / [km s-1] a velocity", "K       = 5 / [m]", "K       = 5 / [m]   c",
                "K       =                  1.5 / [Jy] c", "K       = (1.0, 2.0)           / [Jy] c")
        img = rpad(img, 80)
        @test repr(parse(Card, img)) == img
    end

    #  text in the brackets that is not a unit string is a comment, and so is a scale factor.
    for img in ("K       = 5 / [see note] c", "K       = 5 / [foo] c", "K       = 5 / [] c", "K       = 5 / [ ] c",
                "K       = 5 / [10**3 m] c", "K       = 5 / [m c", "K       = 5 / m c", "K       = 5 / c [m]",
                "K       = 5 / [Suns] c", "K       = 5 / [mags] c", "K       = 5 / [exp(m)] c", "K       = 5 / [log(10**3 m)] c")
        card = parse(Card, rpad(img, 80))
        @test card.value === 5
        @test card.comment == strip(split(img, "/ ")[2])
        @test repr(card) == rpad(img, 80)
    end

    #  only the first brackets are units.
    card = parse(Card, rpad("K       = 5 / [m s] [c]", 80))
    @test (withunits(card), card.comment) === (5 * u"m*s", "[c]")

    #  the values that are not numbers, and the mandatory keywords, have no units.
    for img in ("K       = 'a string' / [m] c", "K       = T / [m] c", "K       = / [m] c", "K       = / [m]",
                "CONTINUE  'a string' / [m] c")
        card = parse(Card, rpad(img, 80))
        @test !(card.value isa Unitful.Quantity)
        @test occursin("[m]", card.comment)
        @test repr(card) == rpad(img, 80)
    end
    for img in ("NAXIS1  =                    5 / [pixel] length", "NAXIS   = 2 / [m]", "BITPIX  = 16 / [bit]",
                "PCOUNT  = 0 / [m]", "GCOUNT  = 1 / [m]")
        card = parse(Card, rpad(img, 80))
        @test !(card.value isa Unitful.Quantity)
        @test occursin("[", card.comment)
        @test repr(card) == rpad(img, 80)
    end

    #  the units of a card can be set, and are removed, with the value.
    card = parse(Card, rpad("K       = 5 / [m]   a comment", 80))
    @test withunits(FITSFiles.setvalue!(card, 7 * u"m")) === 7 * u"m"
    @test withunits(FITSFiles.setvalue!(card, 7 * u"km")) === 7 * u"km"
    @test withunits(FITSFiles.setvalue!(card, 7)) === 7 * u"m"
    @test withunits(FITSFiles.setvalue!(card, 7.5f0)) === 7.5f0 * u"m"
    @test withunits(FITSFiles.setvalue!(card, 2.0 + 1.0im)) === (2.0 + 1.0im) * u"m"
    @test FITSFiles.setvalue!(card, 5) === card
    @test repr(FITSFiles.setvalue!(card, 7)) == rpad("K       = 7 / [m]   a comment", 80)
    #  a value of another type has no units.
    for value in ("a string", true, missing)
        @test isequal(FITSFiles.setvalue!(card, value).value, value)
        @test !occursin("[m]", repr(FITSFiles.setvalue!(card, value)))
    end
    #  a card that is created has units that are kept.
    @test withunits(FITSFiles.setvalue!(Card("KEY", 5.0f0 * u"km/s", "c"), 7.5f0)) === 7.5f0 * u"km/s"
    @test occursin("[km s-1] c", repr(FITSFiles.setvalue!(Card("KEY", 5.0f0 * u"km/s", "c"), 7.5f0)))
    @test withunits(FITSFiles.setvalue!(Card("HIERARCH", "ESO A", 5.0f0 * u"km/s", "c"), 7.5f0)) === 7.5f0 * u"km/s"
    #  a card without units is not changed.
    @test FITSFiles.setvalue!(Card("KEY", 5, "c"), 7).value === 7
    @test parse(Card, repr(FITSFiles.setvalue!(card, 7 * u"km"))).comment == "a comment"
    @test FITSFiles.setvalue!(card, 7 * u"m") !== card

    #  the dictionaries of mandatory and reserved keywords have values without units.
    header(images...) = IOBuffer(rpad(join(rpad.([images...; "END"], 80)), 2880))
    cards, mankeys, reskeys = read(header("SIMPLE  =                    T", "BITPIX  =                   16",
        "NAXIS   =                    0", "BZERO   = 32768. / [adu] zero", "EXPTIME = 10. / [s] exposure"), Card)
    @test cards["BZERO"] === 32768.0f0
    @test units(cards, "BZERO") == FITSFiles.FITSUnits.adu
    @test cards["EXPTIME"] === 10.0f0
    @test units(cards, "EXPTIME") == u"s"
    @test units(cards, "NAXIS") === nothing
    @test_throws KeyError units(cards, "NONE")
    @test units(cards[4]) == FITSFiles.FITSUnits.adu
    @test reskeys["BZERO"] === 32768.0f0
    cards, mankeys, reskeys = read(header("SIMPLE  =                    T", "BZERO   = 32768. / [adu] zero"), Card; units = false)
    @test cards["BZERO"] === 32768.0f0
    @test cards[2].comment == "[adu] zero"
    hdu = read(header("SIMPLE  =                    T", "BITPIX  =                   16", "NAXIS   =                    0",
        "BZERO   = 32768. / [adu] zero"), HDU)
    @test getfield(hdu, :cards)[4].value === 32768.0f0
    @test getfield(hdu, :cards)[4].units == FITSFiles.FITSUnits.adu
    hdus = fits(header("SIMPLE  =                    T", "BITPIX  =                   16", "NAXIS   =                    0",
        "BZERO   = 32768. / [adu] zero"); units = false)
    @test getfield(hdus[1], :cards)[4].value === 32768.0f0

    ####    Test the units of a card    ####

    #  a quantity is split into the value and the units of a card, which has the type of the value.
    for (value, T) in ((1.5f0 * u"km/s", Float32), (5 * u"m", Int), (2.5 * u"Å", Float64),
                       ((1.0f0 + 2.0f0im) * u"Jy", ComplexF32))
        for card in (Card("KEY", value, "c"), Card(Value{typeof(ustrip(value))}, "KEY", value, "c", FITSFiles.CardFormat()),
                     Card("HIERARCH", "ESO A", value, "c"))
            @test card.value === ustrip(value)
            @test card.units == unit(value)
            @test units(card) == unit(value)
            @test card isa Card{<:Union{Value{T}, Hierarch{T}}}
            @test !(card.value isa Unitful.Quantity)
        end
        @test Card(Value{T}, "KEY", ustrip(value), unit(value), "c", FITSFiles.CardFormat()).units == unit(value)
    end

    #  a value without units, and a quantity without units, have no units.
    for value in (5, 1.5f0, 1.5 + 2.0im, "a string", true, missing, 5 * Unitful.NoUnits)
        card = Card("KEY", value)
        @test isnothing(card.units)
        @test isnothing(units(card))
        @test isequal(card.value, value isa Unitful.Quantity ? ustrip(value) : value)
    end
    @test isnothing(Card("KEY").units) && isnothing(Card().units) && isnothing(Card("END").units)
    @test isnothing(Card("COMMENT", "text").units) && isnothing(Card("HISTORY", "text").units)

    #  the cards of a list have the values and the units, which are not part of the values.
    cards = Card{<:Any}[Card("A", 1.5f0 * u"km/s"), Card("B", 2), Card("HIERARCH", "ESO C", 3.5 * u"m", "")]
    @test (cards["A"], cards["B"], cards["ESO C"]) === (1.5f0, 2, 3.5)
    @test (units(cards, "A"), units(cards, "B"), units(cards, "eso c")) == (u"km/s", nothing, u"m")
    @test get(cards, "A") === 1.5f0
    @test get(cards, ("A", "B", "NONE"), (0.0f0, 0, 0)) == (1.5f0, 2, 0)
    @test cards["A"] * units(cards, "A") === 1.5f0 * u"km/s"

    #  the units that the precompile workloads parse are not in the caches of the package when it is loaded: the units of the package are registered when it is loaded, so a string such as
    #  "m" was not a unit while it was compiled, and the cached `nothing` would be the unit of the string for good (this is the first test of the caches, since the next one empties them).
    @testset "caches are not those of the precompilation" begin
        for (text, unit) in (("m", u"m"), ("m/s", u"m/s"), ("deg", u"°"), ("Hz", u"Hz"), ("J", u"J"), ("m-1", u"m^-1"))
            @test FITSFiles.parseunit(text) == unit
        end
    end

    #  the unit of a string is cached, including a string that is not a unit string, and the cache is bounded.
    @testset "parseunit cache" begin
        empty!(FITSFiles.PARSEUNIT_CACHE)
        unit = FITSFiles.parseunit("km/s")
        @test FITSFiles.PARSEUNIT_CACHE["km/s"] === unit && FITSFiles.parseunit(" km/s ") === unit
        @test FITSFiles.parseunit("foo") === nothing && haskey(FITSFiles.PARSEUNIT_CACHE, "foo")
        @test FITSFiles.parseunit("foo") === nothing
        @test FITSFiles.parseunit("km/s") == u"km/s"
        for i in 1:(FITSFiles.PARSEUNIT_CACHE_SIZE + 5)
            @test FITSFiles.parseunit("m$(i)") == u"m"^i
        end
        @test length(FITSFiles.PARSEUNIT_CACHE) <= FITSFiles.PARSEUNIT_CACHE_SIZE
        @test FITSFiles.parseunit("km/s") == u"km/s"
    end

    #  the caches of the units are used by several threads at once.
    @testset "threads" begin
        names = ["m", "s", "kg", "Hz", "J", "W", "K", "mol", "rad", "deg", "arcsec", "Jy", "pc", "AU", "eV", "erg", "km", "Mpc"]
        texts = [a * "/" * b for a in names for b in names if a != b]
        empty!(FITSFiles.UNIT_CACHE); empty!(FITSFiles.PARSEUNIT_CACHE)
        units = Vector{Any}(undef, length(texts))
        Threads.@threads for i in eachindex(texts)
            units[i] = FITSFiles.parseunit(texts[i])
        end
        @test all(!isnothing, units)
        @test all(i -> units[i] == FITSFiles.parseunit(texts[i]), eachindex(texts))
        @test FITSFiles.unitname("km") == FITSFiles.parseunit("km") && isnothing(FITSFiles.unitname("foo"))
        @test haskey(FITSFiles.UNIT_CACHE, "foo") && isnothing(FITSFiles.UNIT_CACHE["foo"])
    end

    ####    Test the units of Tables 3 and 4 of the FITS standard    ####

    #  the year is the Julian year of 365.25 days, and not the are of Unitful, and takes the prefixes of the standard.
    @testset "annum, rayleigh, debye, magnitude, and Sun" begin
        parse_ = FITSFiles.parseunit
        @test parse_("a") == u"yr" && ustrip(uconvert(u"s", 1 * parse_("a"))) == 31557600
        for (text, factor) in (("ka", 1e3), ("Ma", 1e6), ("Ga", 1e9), ("ma", 1e-3), ("da", 0.1), ("daa", 10.0), ("ha", 100.0))
            @test dimension(parse_(text)) == dimension(u"s")
            @test ustrip(uconvert(u"yr", 1 * parse_(text))) ≈ factor
        end
        #  Pa is the pascal, and not the peta-year, and Gyr is the Julian year.
        @test parse_("Pa") == u"Pa" && dimension(parse_("Pa")) == dimension(u"Pa")
        @test parse_("Gyr") == u"Gyr" && parse_("kyr") == u"kyr"
        #  the rayleigh is 10^10/(4π) photons m^-2 s^-1 sr^-1, and is not the Rankine of Unitful.
        R, ph = parse_("R"), parse_("ph")
        @test dimension(R) != dimension(u"Ra") && dimension(R) == dimension(ph / (u"m^2" * u"s" * u"sr"))
        @test ustrip(uconvert(ph / (u"m^2" * u"s" * u"sr"), 1 * R)) ≈ 1e10 / (4π)
        @test ustrip(uconvert(parse_("ph") / (u"m^2" * u"s" * u"sr"), 1 * parse_("kR"))) ≈ 1e13 / (4π)
        @test ustrip(uconvert(parse_("R"), 1 * parse_("mR"))) ≈ 1e-3
        #  the debye is 10^-29/3 C m, and has no prefixes.
        D = parse_("D")
        @test dimension(D) == dimension(u"C*m") && ustrip(uconvert(u"C*m", 1 * D)) ≈ 1e-29 / 3
        @test parse_("mD") === nothing && parse_("kD") === nothing
        #  the magnitude takes the prefixes, and the Sun does not.
        mag, Sun = parse_("mag"), parse_("Sun")
        @test mag isa Unitful.Units && Sun isa Unitful.Units && dimension(mag) != dimension(Sun)
        @test ustrip(uconvert(mag, 1 * parse_("mmag"))) ≈ 1e-3 && ustrip(uconvert(mag, 1 * parse_("kmag"))) ≈ 1e3
        @test parse_("mSun") === nothing && parse_("kSun") === nothing
        #  the units are in the products and the quotients, and are written as they were read.
        for text in ("R", "kR", "mag", "mmag", "D", "Sun", "yr", "kyr", "Myr", "D/m", "R/Sun", "mag/pix", "mag Sun-1")
            unit = parse_(text)
            @test unit !== nothing
            @test parse_(FITSFiles.formunit(unit)) == unit
        end
        @test FITSFiles.formunit(parse_("a")) == "yr" && FITSFiles.formunit(parse_("Ma")) == "Myr"
    end

    #  every unit of Tables 3 and 4 is a unit that converts to the SI unit of the Notes column of the standard.
    @testset "table of units" begin
        parse_ = FITSFiles.parseunit
        for text in ("m", "g", "kg", "s", "rad", "sr", "K", "A", "mol", "cd", "Hz", "J", "W", "V", "N", "Pa", "C", "Ohm", "S", "F",
            "Wb", "T", "H", "lm", "lx", "deg", "arcmin", "arcsec", "mas", "min", "h", "d", "a", "yr", "eV", "erg", "Ry", "solMass", "u",
            "solLum", "Angstrom", "solRad", "AU", "lyr", "pc", "count", "ct", "photon", "ph", "Jy", "mag", "R", "G", "pixel", "pix",
            "barn", "D", "Sun", "chan", "bin", "voxel", "bit", "byte", "adu", "beam")
            @test parse_(text) isa Unitful.Units
        end
        for (text, unit, factor) in (("deg", "rad", pi / 180), ("arcmin", "deg", 1 / 60), ("arcsec", "deg", 1 / 3600),
            ("mas", "deg", 1 / 3.6e6), ("min", "s", 60), ("h", "s", 3600), ("d", "s", 86400), ("yr", "s", 31557600),
            ("a", "s", 31557600), ("eV", "J", 1.6021765e-19), ("erg", "J", 1e-7), ("u", "kg", 1.6605387e-27),
            ("solMass", "kg", 1.9891e30), ("solLum", "W", 3.8268e26), ("Angstrom", "m", 1e-10), ("solRad", "m", 6.9599e8),
            ("AU", "m", 1.49598e11), ("lyr", "m", 9.46073e15), ("pc", "m", 3.0857e16), ("G", "T", 1e-4), ("barn", "m2", 1e-28),
            ("Jy", "W m-2 Hz-1", 1e-26), ("Ry", "eV", 13.605692), ("g", "kg", 1e-3))
            @test ustrip(uconvert(parse_(unit), 1 * parse_(text))) ≈ factor rtol = 2e-3
        end
        #  the prefixes of Table 5 are those of the units that take them, and are not compound.
        for prefix in ("da", "h", "k", "M", "G", "Y", "d", "m", "u", "p", "a", "y")
            for unit in ("m", "eV", "pc", "Jy", "yr", "a", "G", "barn", "bit", "byte", "mag", "R")
                prefix == "a" && unit == "a" && continue
                @test parse_(prefix * unit) isa Unitful.Units
            end
        end
        for text in ("ZYeV", "kkm", "mum", "daks", "Pyr2x")
            @test parse_(text) === nothing
        end
    end

    #  log(x) and ln(x) of Table 6 are logarithmic units whose reference is x, whatever the dimension of x is
    @testset "logarithms of units" begin
        for (text, base) in (("log", 10), ("ln", ℯ)), unit in ("Hz", "m", "K", "solMass", "ct", "m/s", "erg.cm-2.s-1", "V")
            card = Card("A", 2.5, "[$text($unit)] c")
            @test card.comment == "c" && occursin("[$text($unit)] c", repr(card))
            level = card.value * units(card)
            @test Unitful.linear(level) ≈ base^2.5 * FITSFiles.parseunit(unit)
            @test ustrip(level) ≈ 2.5 && ustrip.([1.0, 2.0] .* units(card)) ≈ [1.0, 2.0]
            #  a level is a value with its unit, and the card that is read is written as it was
            made = Card("A", level, "c")
            @test made.value ≈ 2.5 && units(made) === units(card)
            @test repr(parse(Card, repr(card))) == repr(card) && units(parse(Card, repr(card))) === units(card)
        end
        #  a logarithm of a unit that has a scale factor is a units string, but not the units of a card
        @test Unitful.linear(1.0 * FITSFiles.parseunit("log(10+3 Jy)")) ≈ 1.0e4u"Jy"
        #  and the units strings of the keywords of the units, which exp(x) is too
        for string in ("log(Hz)", "ln(Jy)", "exp(m)")
            @test_logs HDU(Primary, Float32[1], Card{<:Any}[Card("BUNIT", string)])
        end
        for string in ("log(foo)", "exp(foo)")
            @test_logs (:warn, r"BUNIT must be a units string") HDU(Primary, Float32[1], Card{<:Any}[Card("BUNIT", string)])
        end
    end

    #  the units string of a comment is written as it is read or made, and not as the name of the unit, while the units are the same
    @testset "the spelling of units" begin
        image(unit, value = "1.0") = rpad("X       =                  $value / [$unit] t", 80)
        for text in ("a", "photon", "pixel", "count", "sqrt(Hz)", " km/s ", "(kg m)/s2", "/m3", "Ea", "GsolMass", "log(count)")
            card = parse(Card, image(text))
            @test !isnothing(units(card)) && string(card) == image(text) && string(copy(card)) == image(text)
            #  another value has the units of the card, and another unit has its own name
            @test string(FITSFiles.setvalue!(card, 2.0)) == image(text, "2.0")
            @test string(FITSFiles.setvalue!(card, 2.0 * units(card))) == image(text, "2.0")
            @test string(FITSFiles.setvalue!(card, 2.0u"s")) == image("s", "2.0")
            #  a card that is made with the string keeps it too
            @test string(Card("X", 1.0, "[$text] t")) == image(text)
        end
        #  a quantity has the name of its unit
        @test string(Card("X", 1.0u"yr", "t")) == image("yr")
        #  the units that are read with units = false are read from the comment when the value is set
        card = parse(Card, image("a"); units = false)
        @test string(FITSFiles.setvalue!(card, 2.0)) == image("a", "2.0")
        hierarch = rpad("HIERARCH ESO X = 1.0 / [photon] t", 80)
        @test string(parse(Card, hierarch)) == hierarch
        #  a file that is read and written is the same file
        cards = ["SIMPLE  =                    T", "BITPIX  =                    8", "NAXIS   =                    0",
            "EXPTIME =                  1.0 / [a] t", "END"]
        bytes = Vector{UInt8}(rpad(join(rpad.(cards, 80)), 2880))
        io = IOBuffer()
        write(io, fits(IOBuffer(bytes)))
        @test take!(io) == bytes
    end

    #  other names of units are read after they are registered, but are not units of the Standard
    @testset "registered names" begin
        #  (those of the Standard, which does not know the names of AIPS)
        unit_(text) = FITSFiles.follow(() -> FITSFiles.parseunit(text), FITSFiles.FITSv4())
        try
            @test unit_("DEGREES") === nothing
            @test FITSFiles.register!("DEGREES" => "deg", "SEC" => "s", "M" => "m", "RAD" => "rad", "METER" => "m") === nothing
            FITSFiles.register!(Dict("MILLIBARS" => "10**2 Pa", "arc seconds" => "arcsec", "VEL" => "m/s", "^16 /M^2" => "10**16 m-2"))
            @test unit_("DEGREES") === u"°" && unit_("DEGREES/SEC") === unit_("deg/s") && unit_("M/SEC") === unit_("m/s")
            @test unit_("RAD/METER**2") === unit_("rad/m2") && unit_("SEC2") === unit_("s2") && unit_("SEC-1") === unit_("s-1")
            @test unit_("kg/VEL") === unit_("kg/(m/s)") && unit_("VEL2") === unit_("(m/s)**2") && unit_("log(SEC)") === unit_("log(s)")
            @test unit_("MILLIBARS") == 100u"Pa" && unit_("arc seconds") === unit_("arcsec") && unit_("^16 /M^2") == unit_("10**16 m-2")
            #  names are case-sensitive, and a whole string is not a name in a string
            @test all(isnothing, unit_.(("Degrees", "sec s", "MDEGREES", "kg arc seconds", "M SECONDS")))

            #  a card has the unit, and is written with the name, until the unit is changed
            image(unit, value = "1.0") = rpad("X       =                  $value / [$unit] t", 80)
            card = parse(Card, image("DEGREES/SEC"))
            @test units(card) === unit_("deg/s") && string(card) == image("DEGREES/SEC")
            @test string(Card("X", 1.0, "[DEGREES/SEC] t")) == image("DEGREES/SEC")
            @test string(FITSFiles.setvalue!(card, 2.0)) == image("DEGREES/SEC", "2.0")
            @test string(FITSFiles.setvalue!(card, 2.0u"s")) == image("s", "2.0")
            #  a scale factor is not the unit of a card
            @test isnothing(units(parse(Card, image("MILLIBARS"))))

            #  a registered name is not a unit of the Standard in BUNIT and TUNITn
            cards = Card{<:Any}[Card("BUNIT", "DEGREES")]
            hdu = @test_logs (:warn, r"BUNIT must be a units string") HDU(Primary, Float32[1], cards; standard = :fitsv4)
            @test_throws ArgumentError write(IOBuffer(), hdu)
            @test_logs (:warn, r"BUNIT must be a units string") match_mode = :any write(IOBuffer(), hdu; strict = false)

            #  a unit of the Standard, and another meaning of a name, are errors, and none of the names is registered
            for pair in ("S" => "s", "m" => "km", "log" => "m", "" => "s", "FOO" => "BAR", "DEGREES" => "rad")
                @test_throws ArgumentError FITSFiles.register!("AA" => "m", pair)
                @test unit_("AA") === nothing
            end
            @test_throws ArgumentError FITSFiles.register!("AA" => "m", "AA" => "s")
            @test FITSFiles.register!("DEGREES" => "deg") === nothing
        finally
            empty!(FITSFiles.UNIT_ALIASES)
        end
        @test unit_("DEGREES") === nothing
    end
end

@testset "Units of AIPS in BUNIT and TUNITn (standard = :cfitsio)" begin
    quietly(f) = @test_logs min_level = FITSFiles.Logging.Warn f()
    bytes(hdus; kwds...) = (io = IOBuffer(); write(io, hdus; kwds...); take!(io))
    reread(data; kwds...) = fits(IOBuffer(data); access = :memory, kwds...)
    primary = HDU(Primary)

    ####    Test each of the units in a binary table    ####

    for unit in sort!(collect(keys(FITSFiles.AIPSUNITS)))
        cards = Card{<:Any}[Card("TUNIT1", unit)]
        data = quietly(() -> bytes([primary, HDU(Bintable, (; x = Float32[1, 2]), cards)]))
        @test quietly(() -> reread(data))[2].cards["TUNIT1"] == unit
        @test_logs (:warn, r"TUNIT1 must be a units string") match_mode = :any reread(data; standard = :fitsv4)
        @testthrows ArgumentError "TUNIT1 must be a units string" bytes(reread(data); standard = :fitsv4)
    end

    ####    Test the types of HDU that have BUNIT or TUNITn    ####

    bunit = Card{<:Any}[Card("BUNIT", "JY")]
    tunit = Card{<:Any}[Card("TUNIT1", "DEGREES")]
    random = (; DATE = Float32[0.5, 1.0], data = zeros(Float32, 2, 1))
    for (key, make) in (("BUNIT", kwds -> HDU(Primary, Float32[1, 2], bunit; kwds...)),
                        ("BUNIT", kwds -> HDU(Random, random, bunit; kwds...)),
                        ("BUNIT", kwds -> HDU(Image, Float32[1, 2], bunit; kwds...)),
                        ("BUNIT", kwds -> HDU(ZImage, Int16[1 2; 3 4], bunit; kwds...)),
                        ("TUNIT1", kwds -> HDU(Table, (; x = [1, 2]), tunit; kwds...)),
                        ("TUNIT1", kwds -> HDU(Bintable, (; x = Float32[1, 2]), tunit; kwds...)),
                        ("TUNIT1", kwds -> HDU(ZTable, (; x = Float32[1, 2]), tunit; kwds...)))
        hdu = quietly(() -> make((;)))
        hdus = hdu isa HDU{<:Union{Primary, Random}} ? [hdu] : [primary, hdu]
        data = quietly(() -> bytes(hdus))
        #  an HDU that is read is written as it was read, from its bytes and from its data in memory
        for access in (:memory, :lazy)
            path = joinpath(mktempdir(), "aips.fits")
            write(path, data)
            again = quietly(() -> fits(path; access))
            @test quietly(() -> bytes(again)) == data
        end
        #  the Standard does not have the unit
        @testthrows ArgumentError "$key must be a units string" bytes(hdus; standard = :fitsv4)
        @test_logs (:warn, Regex("$key must be a units string")) match_mode = :any reread(data; standard = :fitsv4)
        @test_logs (:warn, Regex("$key must be a units string")) match_mode = :any bytes(hdus; standard = :fitsv4, strict = false)
    end

    #  an HDU that is made for the Standard is written for it
    hdu = @test_logs (:warn, r"BUNIT must be a units string") HDU(Primary, Float32[1], bunit; standard = :fitsv4)
    @testthrows ArgumentError "BUNIT must be a units string" bytes([hdu])
    @test quietly(() -> bytes([hdu]; standard = :cfitsio)) isa Vector{UInt8}

    #  BUNIT of a compressed image is verified as that of an image is, when it is made, read, and written
    for (value, message) in (("BOGUS", "BUNIT must be a units string"), (5, "BUNIT must be a character string"))
        cards = Card{<:Any}[Card("BUNIT", value)]
        hdu = @test_logs (:warn, Regex(message)) HDU(ZImage, Int16[1 2; 3 4], cards)
        @testthrows ArgumentError message bytes([primary, hdu])
        data = @test_logs (:warn, Regex(message)) match_mode = :any bytes([primary, hdu]; strict = false)
        read_ = @test_logs (:warn, Regex(message)) match_mode = :any reread(data)
        @testthrows ArgumentError message bytes(read_)
        @test @test_logs((:warn, Regex(message)), match_mode = :any, bytes(read_; strict = false)) == data
    end

    #  random groups that are made from their data take the keyword too
    @test quietly(() -> HDU(Random, random, bunit; standard = :cfitsio)).standard isa FITSFiles.CFITSio
    hdu = @test_logs (:warn, r"BUNIT must be a units string") HDU(Random, random, bunit; standard = :fitsv4)
    @test hdu.standard isa FITSFiles.FITSv4
    @testthrows ArgumentError "BUNIT must be a units string" bytes([hdu])

    #  an HDU that is made from cards only
    cards = Card{<:Any}[Card("SIMPLE", true), Card("BITPIX", 8), Card("NAXIS", 0), Card("BUNIT", "UNCALIB")]
    quietly(() -> HDU(Primary, missing, cards))
    @test_logs (:warn, r"BUNIT must be a units string") HDU(Primary, missing, cards; standard = :fitsv4)

    #  other strings that are not units, and other spellings of the names, are not units for either standard
    for unit in ("jy", "Degrees", "JY/BEAM", "BOGUS")
        hdu = @test_logs (:warn, r"BUNIT must be a units string") HDU(Primary, Float32[1], Card{<:Any}[Card("BUNIT", unit)])
        @testthrows ArgumentError "BUNIT must be a units string" bytes([hdu])
    end

    ####    Test the units that are registered for cfitsio    ####

    strictly(f) = FITSFiles.follow(f, FITSFiles.FITSv4())
    for (text, unit) in (("JY", u"Jy"), ("SECONDS", u"s"), ("DAYS", u"d"), ("SEC/SEC", Unitful.NoUnits), ("HZ", u"Hz"), ("HZ/SEC", u"Hz/s"),
                         ("DEGREES", u"°"), ("DEG/DAY", u"°/d"), ("M/SEC", u"m/s"), ("METERS", u"m"), ("METERS/SEC", u"m/s"), ("CM", u"cm"),
                         ("ARCSEC", u"arcsecond"), ("Kelvin/Jy", u"K/Jy"), ("RAD/METER**2", u"rad/m^2"), ("MILLIBARS", 100.0u"Pa"),
                         ("UNCALIB", nothing), ("TURNS", nothing), ("CENTIGRADE", nothing))
        @test FITSFiles.parseunit(text) == unit
        @test strictly(() -> FITSFiles.parseunit(text)) === nothing
    end
    #  (every unit of AIPS that is one of the Standard is read)
    @test all(pair -> isnothing(pair.second) || !isnothing(FITSFiles.parseunit(pair.first)), FITSFiles.AIPSUNITS)
    @test strictly(() -> FITSFiles.parseunit("km/s")) == u"km/s"
    @test FITSFiles.parseunit(DQ, "DEGREES") == DQ.us"deg"
    @test strictly(() -> FITSFiles.parseunit(DQ, "DEGREES")) === nothing
    #  (they are whole units strings)
    @test all(isnothing, FITSFiles.parseunit.(("Degrees", "DEGREES/JY", "JY/beam", "SEC", "DEG")))

    #  a card has the unit, and is written as it is read or made
    image = rpad("RATE    =                  3.5 / [DEGREES] slew", 80)
    for card in (parse(Card, image), parse(Card, image, nothing), Card("RATE", 3.5, "[DEGREES] slew"),
                 FITSFiles.setvalue!(Card("RATE", 1.0, "[DEGREES] slew"), 3.5), read(IOBuffer(rpad(image * rpad("END", 80), 2880)), Card)[1][1])
        @test card.units == u"°" && card.comment == "slew" && card.value == 3.5
        @test occursin("/ [DEGREES] slew", string(card))
    end
    @test Card("HIERARCH", "ESO A", 3.5, "[DEGREES] slew").units == u"°"

    #  a name that is registered by register! comes before that of AIPS
    try
        FITSFiles.register!("JY" => "mJy")
        @test FITSFiles.parseunit("JY") == u"mJy"
        @test strictly(() -> FITSFiles.parseunit("JY")) == u"mJy"
    finally
        empty!(FITSFiles.UNIT_ALIASES)
    end

    ####    Test the standard of the cards that are read with a file and of the HDUs that are made of others    ####

    header = Card{<:Any}[Card("RATE", 3.5, "[DEGREES] slew")]
    data = bytes([HDU(Primary, Float32[1], header)])
    @test reread(data)[1].cards[end].units == u"°"
    @test isnothing(reread(data; standard = :fitsv4)[1].cards[end].units)
    @test bytes(reread(data; standard = :fitsv4); standard = :fitsv4) == data

    #  the image of a compressed image and the table of a compressed table of the Standard are of the Standard, and so are their compressed HDUs
    image = quietly(() -> HDU(ZImage, Int32[1 2; 3 4]; standard = :fitsv4))
    table = quietly(() -> HDU(ZTable, (; x = Float32[1, 2]); standard = :fitsv4))
    for (compressed, plain, back) in ((image, HDU(Image, image), ZImage), (table, HDU(Bintable, table), ZTable))
        @test plain.standard isa FITSFiles.FITSv4
        @test HDU(back, plain).standard isa FITSFiles.FITSv4
        hdus = reread(bytes([primary, compressed]))
        @test HDU(back === ZImage ? Image : Bintable, hdus[2]).standard isa FITSFiles.FITSv4
    end
    for (compressed, kind) in ((HDU(ZImage, Int32[1 2; 3 4]), Image), (HDU(ZTable, (; x = Float32[1, 2])), Bintable))
        @test HDU(kind, compressed).standard isa FITSFiles.CFITSio
    end
    #  the units of CUNITn are those of the standard of the HDU
    frequency = Card{<:Any}[Card("CTYPE1", "FREQ"), Card("CUNIT1", "HZ"), Card("CRVAL1", 1.4e9), Card("CDELT1", 1.0e6), Card("CRPIX1", 1.0)]
    for (kwds, known) in (((;), true), ((; standard = :fitsv4), false))
        hdu = quietly(() -> HDU(Primary, Float32[1, 2], frequency; kwds...))
        @test hdu.wcs.default.cunit[1] == "HZ"
        @test FITSFiles.follow(() -> !isnothing(FITSFiles.parseunit(hdu.wcs.default.cunit[1])), hdu.standard) == known
    end
    #  so a spectral axis in a unit of AIPS has its unit with cfitsio, and a warning with the Standard
    spectral = Card{<:Any}[Card("CTYPE1", "WAVE-F2W"), Card("RESTFRQ", 1.4e9), Card("CUNIT1", "METERS"), Card("CRVAL1", 1.0), Card("CDELT1", 0.1), Card("CRPIX1", 1.0)]
    quietly(() -> HDU(Primary, Float32[1, 2], spectral))
    @test_logs (:warn, r"CUNIT1 is \"METERS\", which is not a unit") match_mode = :any HDU(Primary, Float32[1, 2], spectral; standard = :fitsv4)
    @test FITSFiles.governing() isa FITSFiles.CFITSio
end
