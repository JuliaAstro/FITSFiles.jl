@testset "WCS" begin

    cards(pairs...) = Card{<:Any}[Card(key, value) for (key, value) in pairs]
    transform(pairs...; version = ' ') = WCS(cards(pairs...), version)

    #  the RA---TAN and DEC--TAN image of Greisen & Calabretta (2002), Sect. 7.3.1, and the values of its Table 6
    tan = ("CTYPE1" => "RA---TAN", "CTYPE2" => "DEC--TAN", "CRPIX1" => 256.0, "CRPIX2" => 257.0, "CDELT1" => -0.003, "CDELT2" => 0.003,
        "CRVAL1" => 45.83, "CRVAL2" => 63.57, "LONPOLE" => 180.0)
    corners = (([1.0, 2.0], 47.503264, 62.795111), ([1.0, 512.0], 47.595581, 64.324332), ([511.0, 512.0], 44.064419, 64.324332))

    @testset "celestial" begin
        w = transform(tan...)
        @test w isa WCS && sprint(show, w) == "WCS(version ' ', 2 axes: \"RA---TAN\", \"DEC--TAN\")"
        for (pixel, α, δ) in corners
            world = w(pixel)
            @test world[1] ≈ α atol = 1e-5
            @test world[2] ≈ δ atol = 1e-5
            @test inverse(w)(world) ≈ pixel atol = 1e-6
        end
        #  the reference pixel is the reference value, and the inverse of the inverse is the transformation
        @test w([256.0, 257.0]) ≈ [45.83, 63.57] && inverse(inverse(w))([1.0, 2.0]) == w([1.0, 2.0])
        @test w([256, 257]) ≈ [45.83, 63.57]
        #  an HDU has the transformation of each version that it has
        hdu = HDU(Image, ones(Int16, 3, 3), cards(tan...))
        @test hdu.wcs.default([1.0, 2.0]) == w([1.0, 2.0]) && !haskey(hdu.wcs, :A) && isempty(HDU(Image, ones(Int16, 3, 3)).wcs)
        alternative = @test_logs (:warn, r"version 'A', but an alternative description") HDU(Image, ones(Int16, 3, 3), cards(("CTYPE1A" => "RA---TAN", "CTYPE2A" => "DEC--TAN", "CRPIX1A" => 256.0, "CRPIX2A" => 257.0, "CDELT1A" => -0.003,
            "CDELT2A" => 0.003, "CRVAL1A" => 45.83, "CRVAL2A" => 63.57, "LONPOLEA" => 180.0)...))
        @test !haskey(alternative.wcs, :default) && alternative.wcs.A([1.0, 2.0]) ≈ w([1.0, 2.0])
        #  the CD form has the scale
        cd = transform("CTYPE1" => "RA---TAN", "CTYPE2" => "DEC--TAN", "CRPIX1" => 256.0, "CRPIX2" => 257.0, "CD1_1" => -0.003, "CD2_2" => 0.003,
            "CRVAL1" => 45.83, "CRVAL2" => 63.57, "LONPOLE" => 180.0)
        @test cd([1.0, 2.0]) ≈ w([1.0, 2.0]) && cd([511.0, 512.0]) ≈ w([511.0, 512.0])
        #  the PC form has the rotation, and the rotation of an old header is CROTA, which is the same (Eq. 187 of Calabretta & Greisen 2002)
        ρ = 30.0
        λ = 0.003 / -0.003
        pc = transform(tan..., "PC1_1" => cosd(ρ), "PC1_2" => -λ * sind(ρ), "PC2_1" => sind(ρ) / λ, "PC2_2" => cosd(ρ))
        @test @test_logs((:warn, r"CROTAi is deprecated"), transform(tan..., "CROTA2" => ρ))([1.0, 2.0]) ≈ pc([1.0, 2.0])
        @test pc([1.0, 2.0]) != w([1.0, 2.0])
        @test @test_logs((:warn, r"CROTAi is deprecated"), transform(tan..., "CROTA2" => ρ))([300.0, 100.0]) ≈ pc([300.0, 100.0])
        #  the latitude axis can be first, and the other axes are linear axes that have the reference value
        swapped = transform("CTYPE2" => "RA---TAN", "CTYPE1" => "DEC--TAN", "CRPIX2" => 256.0, "CRPIX1" => 257.0, "CDELT2" => -0.003, "CDELT1" => 0.003,
            "CRVAL2" => 45.83, "CRVAL1" => 63.57, "LONPOLE" => 180.0)
        @test swapped([2.0, 1.0]) ≈ reverse(w([1.0, 2.0]))
        cube = transform(tan..., "CTYPE3" => "FREQ", "CRPIX3" => 5.0, "CDELT3" => 2.0, "CRVAL3" => 100.0, "CUNIT3" => "Hz")
        for (pixel, α, δ) in corners, p3 in (1.0, 5.0, 10.5)
            world = cube([pixel; p3])
            @test world[1] ≈ α atol = 1e-5
            @test world[2] ≈ δ atol = 1e-5
            @test world[3] ≈ 100 + 2 * (p3 - 5)
            @test inverse(cube)(world) ≈ [pixel; p3] atol = 1e-6
        end
        #  the celestial axes are not next to each other
        apart = transform("CTYPE1" => "RA---TAN", "CTYPE2" => "FREQ", "CTYPE3" => "DEC--TAN", "CRPIX1" => 256.0, "CRPIX2" => 5.0, "CRPIX3" => 257.0, "CDELT1" => -0.003,
            "CDELT2" => 2.0, "CDELT3" => 0.003, "CRVAL1" => 45.83, "CRVAL2" => 100.0, "CRVAL3" => 63.57, "LONPOLE" => 180.0)
        @test apart([1.0, 5.0, 2.0]) ≈ [w([1.0, 2.0])[1], 100.0, w([1.0, 2.0])[2]]
    end

    @testset "linear" begin
        #  the world coordinates are the reference value and the increment (Eqs. 9 to 11)
        w = transform("NAXIS" => 3, "CRPIX1" => 10.0, "CRPIX2" => 20.0, "CRPIX3" => 5.0, "CDELT1" => 2.0, "CDELT2" => -3.0, "CDELT3" => 0.5,
            "CRVAL1" => 100.0, "CRVAL2" => 200.0, "CRVAL3" => 300.0)
        @test w([10.0, 20.0, 5.0]) == [100.0, 200.0, 300.0] && w([11.0, 18.0, 9.0]) ≈ [102.0, 206.0, 302.0]
        @test inverse(w)([102.0, 206.0, 302.0]) ≈ [11.0, 18.0, 9.0]
        #  the matrix and the old header
        pc = transform("NAXIS" => 2, "CRPIX1" => 1.0, "CRPIX2" => 1.0, "PC1_2" => 0.5, "CDELT1" => 2.0, "CDELT2" => 4.0)
        @test pc([3.0, 2.0]) ≈ [2 * (2 + 0.5 * 1), 4 * 1]
        rotated = @test_logs (:warn, r"CROTAi is deprecated") transform("NAXIS" => 2, "CRPIX1" => 1.0, "CRPIX2" => 1.0, "CROTA2" => 90.0, "CDELT1" => 1.0, "CDELT2" => 1.0)
        @test rotated([2.0, 1.0]) ≈ [0.0, 1.0] atol = 1e-12
        #  one axis
        @test transform("NAXIS" => 1, "CRPIX1" => 1.0, "CDELT1" => 3.0, "CRVAL1" => 7.0)([4.0]) == [16.0]
        #  a keyword that is not a coordinate type, or an axis that has no coordinate type, is linear
        @test @test_logs(transform("NAXIS" => 2, "CTYPE1" => "STOKES", "CTYPE2" => "COMPLEX", "CRVAL1" => 1.0))([1.0, 1.0]) ≈ [2.0, 1.0]
        @test_throws ArgumentError("The WCS of version ' ' has no axes.") WCS(Card{<:Any}[], ' ')
    end

    @testset "projections" begin
        #  the reference pixel is the reference point of every projection (the coordinates of the fiducial point), and the inverse gives the pixel coordinates
        parameters = Dict("AZP" => ["PV2_1" => 0.5, "PV2_2" => 10.0], "SZP" => ["PV2_1" => 0.3, "PV2_2" => 10.0, "PV2_3" => 80.0],
            "SIN" => ["PV2_1" => 0.1, "PV2_2" => -0.1], "ZPN" => ["PV2_0" => 0.0, "PV2_1" => 1.0, "PV2_2" => 0.01, "PV2_3" => -0.001],
            "AIR" => ["PV2_1" => 80.0], "CYP" => ["PV2_1" => 2.0, "PV2_2" => 1.5], "CEA" => ["PV2_1" => 0.8], "COP" => ["PV2_1" => 45.0, "PV2_2" => 5.0],
            "COE" => ["PV2_1" => 45.0, "PV2_2" => 5.0], "COD" => ["PV2_1" => 45.0, "PV2_2" => 5.0], "COO" => ["PV2_1" => 45.0, "PV2_2" => 5.0],
            "BON" => ["PV2_1" => 30.0], "HPX" => ["PV2_1" => 4.0, "PV2_2" => 3.0])
        for code in ("AZP", "SZP", "TAN", "STG", "SIN", "ARC", "ZPN", "ZEA", "AIR", "CYP", "CEA", "CAR", "MER", "SFL", "PAR", "MOL", "AIT",
            "COP", "COE", "COD", "COO", "BON", "PCO", "TSC", "CSC", "QSC", "HPX", "XPH")
            w = transform("CTYPE1" => "RA---$code", "CTYPE2" => "DEC--$code", "CRPIX1" => 50.0, "CRPIX2" => 60.0, "CDELT1" => -0.1, "CDELT2" => 0.1,
                "CRVAL1" => 120.0, "CRVAL2" => 35.0, get(parameters, code, Pair{String, Float64}[])...)
            @test w([50.0, 60.0]) ≈ [120.0, 35.0] atol = 1e-8
            #  (the inverse of the COBE quadrilateralized spherical cube is approximate)
            for pixel in ([45.0, 55.0], [52.0, 63.0])
                @test inverse(w)(w(pixel)) ≈ pixel atol = code == "CSC" ? 5e-3 : 1e-6
            end
        end
        #  the cylindrical equidistant projection is the longitude and the latitude
        car = transform("CTYPE1" => "RA---CAR", "CTYPE2" => "DEC--CAR", "CRPIX1" => 1.0, "CRPIX2" => 1.0, "CDELT1" => 1.0, "CDELT2" => 1.0, "CRVAL1" => 10.0, "CRVAL2" => 0.0)
        @test car([6.0, 4.0]) ≈ [15.0, 3.0]
        #  the projections that are special cases of other projections are the same
        azp(μ) = transform("CTYPE1" => "RA---AZP", "CTYPE2" => "DEC--AZP", "CRPIX1" => 50.0, "CRPIX2" => 60.0, "CDELT1" => -0.1, "CDELT2" => 0.1, "CRVAL1" => 120.0, "CRVAL2" => 35.0, "PV2_1" => μ)
        gnomonic = transform("CTYPE1" => "RA---TAN", "CTYPE2" => "DEC--TAN", "CRPIX1" => 50.0, "CRPIX2" => 60.0, "CDELT1" => -0.1, "CDELT2" => 0.1, "CRVAL1" => 120.0, "CRVAL2" => 35.0)
        @test azp(0.0)([45.0, 55.0]) ≈ gnomonic([45.0, 55.0]) && azp(0.5)([45.0, 55.0]) != gnomonic([45.0, 55.0])
        equidistant(code, extra...) = transform("CTYPE1" => "RA---$code", "CTYPE2" => "DEC--$code", "CRPIX1" => 50.0, "CRPIX2" => 60.0, "CDELT1" => -0.1, "CDELT2" => 0.1,
            "CRVAL1" => 120.0, "CRVAL2" => 35.0, extra...)
        @test equidistant("ZPN", "PV2_1" => 1.0)([45.0, 55.0]) ≈ equidistant("ARC")([45.0, 55.0])
        #  the fiducial point, and the pole, are keywords and parameters of the longitude axis
        base = ("CTYPE1" => "RA---TAN", "CTYPE2" => "DEC--TAN", "CRPIX1" => 1.0, "CRPIX2" => 1.0, "CDELT1" => 0.01, "CDELT2" => 0.01, "CRVAL1" => 10.0, "CRVAL2" => 20.0)
        @test transform(base..., "PV1_3" => 170.0)([4.0, 5.0]) ≈ transform(base..., "LONPOLE" => 170.0)([4.0, 5.0])
        @test transform(base..., "LONPOLE" => 180.0)([4.0, 5.0]) != transform(base..., "LONPOLE" => 170.0)([4.0, 5.0])
        cylindrical = ("CTYPE1" => "RA---CAR", "CTYPE2" => "DEC--CAR", "CRPIX1" => 1.0, "CRPIX2" => 1.0, "CDELT1" => 1.0, "CDELT2" => 1.0, "CRVAL1" => 10.0, "CRVAL2" => 20.0)
        @test transform(cylindrical..., "PV1_4" => -90.0)([4.0, 5.0]) ≈ transform(cylindrical..., "LATPOLE" => -90.0)([4.0, 5.0])
        @test transform(cylindrical..., "LATPOLE" => -90.0)([4.0, 5.0]) != transform(cylindrical...)([4.0, 5.0])
        #  the parameters have precedence over the keywords (Calabretta & Greisen 2002, Sect. 2.5)
        @test transform(base..., "LONPOLE" => 150.0, "PV1_3" => 170.0)([4.0, 5.0]) == transform(base..., "PV1_3" => 170.0)([4.0, 5.0])
        @test transform(cylindrical..., "LATPOLE" => 90.0, "PV1_4" => -90.0)([4.0, 5.0]) == transform(cylindrical..., "PV1_4" => -90.0)([4.0, 5.0])
        @test transform(cylindrical..., "LATPOLE" => -90.0)([1.0, 1.0]) ≈ [10.0, 20.0] && transform(cylindrical...)([1.0, 1.0]) ≈ [10.0, 20.0]
        #  the reference pixel is the fiducial point only if PV1_0 is not zero, and is the origin of the projection otherwise
        shifted = transform(cylindrical..., "PV1_0" => 1.0, "PV1_1" => 5.0, "PV1_2" => 3.0)
        @test shifted([1.0, 1.0]) ≈ [10.0, 20.0] atol = 1e-8
        unshifted = transform(cylindrical..., "PV1_1" => 5.0, "PV1_2" => 3.0)
        @test unshifted([1.0, 1.0]) ≈ shifted([-4.0, -2.0]) && !(unshifted([1.0, 1.0]) ≈ [10.0, 20.0])
        #  the other celestial systems and the conic projections that have the latitude of the parameter
        galactic = transform("CTYPE1" => "GLON-TAN", "CTYPE2" => "GLAT-TAN", "CRPIX1" => 1.0, "CRPIX2" => 1.0, "CDELT1" => 0.01, "CDELT2" => 0.01, "CRVAL1" => 100.0, "CRVAL2" => 20.0)
        @test galactic([1.0, 1.0]) ≈ [100.0, 20.0]
        @test transform("CTYPE1" => "ELON-TAN", "CTYPE2" => "ELAT-TAN", "CRVAL1" => 10.0)([0.0, 0.0]) ≈ [10.0, 0.0] atol = 1e-8
        @test transform("CTYPE1" => "SOLN-TAN", "CTYPE2" => "SOLT-TAN")([0.0, 0.0]) ≈ [0.0, 0.0]
    end

    @testset "hdu.wcs" begin
        data = ones(Int16, 3, 3)
        both = (tan..., "CTYPE1A" => "GLON-CAR", "CTYPE2A" => "GLAT-CAR", "CRPIX1A" => 1.0, "CRPIX2A" => 1.0, "CRVAL1A" => 10.0)
        hdu = HDU(Image, data, cards(both...))
        #  the WCSs of the HDU are made when it is, and are the primary description, `default`, and the alternative descriptions, `A` to `Z`
        @test hdu.wcs isa NamedTuple && keys(hdu.wcs) == (:default, :A) && hdu.wcs.default isa WCS && hdu.wcs.A isa WCS
        @test hdu.wcs.default.version == ' ' && hdu.wcs.A.version == 'A' && wcsversions(hdu) == [' ', 'A']
        @test hdu.wcs.A([1.0, 1.0]) ≈ [10.0, 0.0] && hdu.wcs.default([1.0, 2.0]) == transform(tan...)([1.0, 2.0])
        #  a WCS has the keywords of its version, which it does not need the cards for, and the transformations
        @test hdu.wcs.A.ctype == ["GLON-CAR", "GLAT-CAR"] && hdu.wcs.A.crval == [10.0, 0.0] && hdu.wcs.default.crpix == [256.0, 257.0] && hdu.wcs.A.naxes == 2
        @test isnothing(hdu.wcs.default.cd) && linearmatrix(hdu.wcs.default) ≈ [-0.003 0.0; 0.0 0.003]
        @test inverse(hdu.wcs.A).ctype == hdu.wcs.A.ctype && inverse(hdu.wcs.A)([10.0, 0.0]) ≈ [1.0, 1.0]
        #  it is not made again when it is accessed, and it is not changed by the cards after it is made
        @test hdu.wcs === hdu.wcs && getfield(hdu, :wcs) === hdu.wcs
        #  an HDU that has no description has no WCS, and one that has only an alternative description has no default
        @test isempty(HDU(Image, data).wcs) && isempty(HDU(data).wcs) && isempty(HDU(Bintable, (a = [1.0, 2.0],)).wcs) && isempty(HDU().wcs)
        alternative = @test_logs (:warn, r"version 'B', but an alternative description must not be specified") HDU(Image, data, cards("CTYPE1B" => "GLON-CAR", "CTYPE2B" => "GLAT-CAR"))
        @test keys(alternative.wcs) == (:B,) && !haskey(alternative.wcs, :default)
        #  every type of HDU has them, and an HDU that is read, whose cards are not read again
        @test keys(HDU(data, cards(both...)).wcs) == (:default, :A) && keys(HDU(Primary, data, cards(both...)).wcs) == (:default, :A)
        @test keys(HDU(Image, missing, cards(both...)).wcs) == (:default, :A) && keys(HDU{Image}(cards(both...), data).wcs) == (:default, :A)
        bytes = let io = IOBuffer(); write(io, [HDU(), hdu]); take!(io) end
        for access in (:memory, :lazy)
            read_ = fits(IOBuffer(bytes); access)[2]
            @test keys(read_.wcs) == (:default, :A) && read_.wcs.default([1.0, 2.0]) ≈ hdu.wcs.default([1.0, 2.0]) && read_.wcs.A([1.0, 1.0]) ≈ [10.0, 0.0]
        end
        path = tempname()
        write(path, [HDU(), hdu])
        @test fits(path)[2].wcs.A.version == 'A'
        rm(path)
        #  the problems of the keywords are warned about once, when the header is read, and the WCS that cannot be made is a warning, and is not used, since a header is
        #  always read
        @test_logs (:warn, r"CRPIX1 must be a floating-point number") HDU(Image, data, cards(tan..., "CRPIX1" => "x"))
        conic = @test_logs (:warn, r"The WCS of version 'B' cannot be made: PV2_1 is required by the projection COP, but the header does not have it\. It is not used\.") HDU(
            Image, data, cards(both..., "CTYPE1B" => "RA---COP", "CTYPE2B" => "DEC--COP"))
        @test keys(conic.wcs) == (:default, :A)
    end

    @testset "keyword constructor" begin
        w = WCS(ctype = ["RA---TAN", "DEC--TAN"], crpix = [256.0, 257.0], cdelt = [-0.003, 0.003], crval = [45.83, 63.57], lonpole = 180.0)
        @test w.version == ' ' && w.naxes == 2 && w.cunit == ["", ""] && w.pc == [1.0 0; 0 1] && isnothing(w.cd) && w.radesys == "ICRS" && isnothing(w.equinox)
        @test w.ssysobs == "TOPOCENT" && w.velangl == 90.0 && isempty(w.pv) && isempty(w.ps) && w.crota == zeros(2)
        #  it is the transformation of the same keywords of a header
        @test w([1.0, 2.0]) ≈ transform(tan...)([1.0, 2.0]) && inverse(w)(w([5.0, 6.0])) ≈ [5.0, 6.0]
        #  the number of axes is that of the longest vector, or is given, and the defaults depend on the others
        @test WCS(crval = [1.0, 2.0, 3.0]).naxes == 3 && WCS(naxes = 4).crpix == zeros(4) && WCS(cd = [1.0 0; 0 2]).naxes == 2
        @test WCS(equinox = 1950.0, naxes = 1).radesys == "FK4" && WCS(equinox = 2000, naxes = 1).radesys == "FK5" && WCS(radesys = "FK4", naxes = 1).equinox == 1950.0
        @test WCS(radesys = "FK5", naxes = 1).equinox == 2000.0 && isnothing(WCS(radesys = "GAPPT", naxes = 1).equinox)
        @test WCS(dateobs = "2000-01-01", naxes = 1).mjdobs == 51544.0 && WCS(mjdobs = 5.0, dateobs = "2000-01-01", naxes = 1).mjdobs == 5.0
        @test WCS(pv = [(2, 1) => 45], ps = Dict((1, 0) => "x"), naxes = 2).pv == Dict((2, 1) => 45.0) && WCS(obsgeo = (1, 2, 3), naxes = 1).obsgeo == (1.0, 2.0, 3.0)
        @test WCS(version = 'A', naxes = 1).version == 'A'
        @test_throws ArgumentError("The WCS has no axes: give the number of axes, naxes, or a keyword of the axes.") WCS()
        @test_throws ArgumentError("The keyword crpix of the WCS has 1 elements, but it has 2 axes.") WCS(ctype = ["", ""], crpix = [1.0])
        @test_throws ArgumentError("The keyword pc of the WCS has the size (1, 1), but it has 2 axes.") WCS(naxes = 2, pc = ones(1, 1))
        @test_throws ArgumentError WCS(version = 'a', naxes = 1)
    end

    @testset "cards" begin
        #  the cards of a WCS are those that read the same keywords, for each form of the keywords
        function roundtrip(w)
            made = wcscards(w)
            again = FITSFiles.wcskeywords(made, w.version)
            @test values(again) == FITSFiles.keywordsof(w)
            made
        end
        keys_(cards) = [card.key for card in cards]
        w = WCS(ctype = ["RA---TAN", "DEC--TAN"], crpix = [256.0, 257.0], cdelt = [-0.003, 0.003], crval = [45.83, 63.57], lonpole = 180.0)
        @test keys_(roundtrip(w)) == ["WCSAXES", "CTYPE1", "CRPIX1", "CRVAL1", "CDELT1", "CTYPE2", "CRPIX2", "CRVAL2", "CDELT2", "LONPOLE"]
        @test wcscards(w)[1].value == 2 && wcscards(w)[2].value == "RA---TAN" && wcscards(w)[3].value == 256.0
        #  the matrices, the parameters, the version, and the others
        cd = roundtrip(WCS(ctype = ["RA---TAN", "DEC--TAN"], cd = [-0.003 0.0001; 0.0 0.003], crval = [1.0, 2.0], crpix = [3.0, 4.0]))
        @test "CD1_1" in keys_(cd) && "CD1_2" in keys_(cd) && !("CD2_1" in keys_(cd)) && !("CDELT1" in keys_(cd)) && !("PC1_1" in keys_(cd))
        pc = roundtrip(WCS(naxes = 2, pc = [0.8 -0.6; 0.6 0.8], cdelt = [0.1, 0.2], pv = [(2, 3) => 4.0, (2, 1) => 1.5], ps = [(1, 0) => "a b"]))
        @test keys_(pc) == ["WCSAXES", "CRPIX1", "CRVAL1", "CDELT1", "CRPIX2", "CRVAL2", "CDELT2", "PC1_1", "PC1_2", "PC2_1", "PC2_2", "PV2_1", "PV2_3", "PS1_0"]
        everything = WCS(version = 'B', name = "name", ctype = ["FREQ", "RA---SIN", "DEC--SIN"], cunit = ["Hz", "deg", "deg"], cname = ["f", "a", "d"],
            crder = [0.1, 0.0, 0.0], csyer = [0.0, 0.2, 0.0], crpix = [1.0, 2.0, 3.0], crval = [1e9, 10.0, 20.0], cdelt = [1e6, -1.0, 1.0],
            latpole = 30.0, lonpole = 160.0, equinox = 1950.0, restfrq = 1.4e9, restwav = 0.21, specsys = "LSRK", ssysobs = "BARYCENT", ssyssrc = "LSRD",
            velosys = 100.0, zsource = 0.1, velangl = 45.0, obsgeo = (1.0, 2.0, 3.0), dateobs = "2020-05-06", mjdobs = 1.0, mjdavg = 2.0, dateavg = "2020-05-07")
        every = roundtrip(everything)
        @test "WCSNAMEB" in keys_(every) && "CTYPE1B" in keys_(every) && "CRDER1B" in keys_(every) && "CSYER2B" in keys_(every) && "RADESYSB" in keys_(every)
        @test !("EQUINOXB" in keys_(every)) && "OBSGEO-X" in keys_(every) && "DATE-OBS" in keys_(every) && "MJD-OBS" in keys_(every) && "VELANGLB" in keys_(every)
        #  (the MJD-OBS of the DATE-OBS, and the frame and equinox of the defaults, are not written)
        defaults = roundtrip(WCS(naxes = 1, dateobs = "2000-01-01", equinox = 1950.0, radesys = "FK4"))
        @test !("MJD-OBS" in keys_(defaults)) && "RADESYS" in keys_(defaults) && !("EQUINOX" in keys_(defaults))
        roundtrip(WCS(naxes = 1, equinox = 1975.0, radesys = "FK4"))
        @test "EQUINOX" in keys_(wcscards(WCS(naxes = 1, equinox = 1975.0, radesys = "FK4")))
        #  the read WCSs are the same
        for pairs in (tan, ("CTYPE1" => "RA---COP", "CTYPE2" => "DEC--COP", "PV2_1" => 45.0, "PV2_2" => 5.0), ("CTYPE1" => "GLON-CAR", "CTYPE2" => "GLAT-CAR", "CRPIX1" => 1.0))
            roundtrip(transform(pairs...))
        end
        #  the deprecated rotation is not written
        rotated = @test_logs (:warn, r"CROTAi is deprecated") transform("CTYPE1" => "RA---TAN", "CTYPE2" => "DEC--TAN", "CROTA2" => 30.0, "CDELT1" => -1.0, "CDELT2" => 1.0)
        @test_throws ArgumentError("CROTAi is deprecated (Sect. 8.2), and is not written: the WCS of version ' ' must have the PCi_j or CDi_j matrix instead.") wcscards(rotated)
    end

    @testset "write" begin
        data = ones(Int16, 3, 3)
        w = WCS(ctype = ["RA---TAN", "DEC--TAN"], crpix = [256.0, 257.0], cdelt = [-0.003, 0.003], crval = [45.83, 63.57], lonpole = 180.0)
        bytes(hdus) = let io = IOBuffer(); write(io, hdus); take!(io) end
        #  the cards of a WCS that an HDU is given are made when it is written, and are not the cards of the HDU
        hdu = HDU(Image, data; wcs = w)
        @test keys(hdu.wcs) == (:default,) && hdu.wcs.default === w && !any(card -> card.key == "CTYPE1", hdu.cards)
        written = fits(IOBuffer(bytes([HDU(), hdu])))[2]
        @test [card.key for card in written.cards][end - 9:end] == ["WCSAXES", "CTYPE1", "CRPIX1", "CRVAL1", "CDELT1", "CTYPE2", "CRPIX2", "CRVAL2", "CDELT2", "LONPOLE"]
        @test FITSFiles.keywordsof(written.wcs.default) == FITSFiles.keywordsof(w) && written.wcs.default([1.0, 2.0]) ≈ w([1.0, 2.0])
        #  and a file is written as it is read, with the cards that it has
        original = bytes([HDU(), hdu])
        @test bytes(fits(IOBuffer(original))) == original
        @test bytes(fits(IOBuffer(original); access = :memory)) == original
        path = tempname()
        write(path, [HDU(), hdu])
        @test bytes(fits(path)) == original
        rm(path)
        #  a header whose cards are not written as they would be made is written as it is
        odd = HDU(Image, data, cards(tan..., "CRVAL1" => 45.83, "CUNIT1" => "deg"))
        @test bytes([HDU(), odd]) == bytes(fits(IOBuffer(bytes([HDU(), odd]))))
        @test [card.key for card in fits(IOBuffer(bytes([HDU(), odd])))[2].cards] == [card.key for card in odd.cards]
        #  the WCS of a version that is given replaces the cards of that version, at the place of the first of them, and the others stay
        header = cards(("CTYPE1" => "RA---TAN", "CTYPE2" => "DEC--TAN", "OBJECT" => "M31", "CRVAL1" => 1.0, "CTYPE1A" => "GLON-CAR", "CTYPE2A" => "GLAT-CAR")...)
        replaced = HDU(Image, data, header; wcs = WCS(ctype = ["RA---SIN", "DEC--SIN"], crval = [10.0, 20.0], crpix = [1.0, 1.0]))
        again = fits(IOBuffer(bytes([HDU(), replaced])))[2]
        keys_ = [card.key for card in again.cards]
        @test count(==("CRVAL1"), keys_) == 1 && count(==("CTYPE1"), keys_) == 1 && findfirst(==("WCSAXES"), keys_) < findfirst(==("OBJECT"), keys_)
        @test again.wcs.default.ctype == ["RA---SIN", "DEC--SIN"] && again.wcs.default.crval == [10.0, 20.0] && again.wcs.A.ctype == ["GLON-CAR", "GLAT-CAR"]
        @test keys(replaced.wcs) == (:default, :A) && replaced.wcs.A.ctype == ["GLON-CAR", "GLAT-CAR"]
        #  several WCSs, whose observation keywords are in the header once
        several = HDU(Image, data; wcs = (WCS(naxes = 2, obsgeo = (1.0, 2.0, 3.0)), WCS(version = 'A', naxes = 2, obsgeo = (1.0, 2.0, 3.0), crval = [1.0, 1.0])))
        @test keys(several.wcs) == (:default, :A)
        keys_ = [card.key for card in fits(IOBuffer(bytes([HDU(), several])))[2].cards]
        @test count(==("OBSGEO-X"), keys_) == 1 && "CRVAL1A" in keys_
        #  and an observation keyword that the header has with another value is replaced
        observed = HDU(Image, data, cards("OBSGEO-X" => 5.0, "DATE-OBS" => "2000-01-01"); wcs = WCS(naxes = 2, obsgeo = (1.0, 2.0, 3.0), dateobs = "2000-01-01"))
        again = fits(IOBuffer(bytes([HDU(), observed])))[2]
        @test again.wcs.default.obsgeo == (1.0, 2.0, 3.0) && count(card -> card.key == "OBSGEO-X", again.cards) == 1 && count(card -> card.key == "DATE-OBS", again.cards) == 1
        #  the cards of the WCS that are written are checked, and are an error if they are not valid, unless the check is turned off
        invalid = HDU(Image, data; wcs = WCS(cdelt = [0.0, 1.0]))
        @test_throws ArgumentError("CDELT1 must not be zero (Sect. 8.2). Use check = false to write it as it is.") bytes([HDU(), invalid])
        lenient = @test_logs (:warn, r"CDELT1 must not be zero") let io = IOBuffer(); write(io, [HDU(), invalid]; check = false); take!(io) end
        @test_logs (:warn, r"CDELT1 must not be zero") fits(IOBuffer(lenient))
        #  the keyword is checked
        for wcs in (1, "A", [1], (w, w), (a = 1,))
            @test_throws ArgumentError HDU(Image, data; wcs)
        end
        @test_throws ArgumentError("The keyword wcs has more than one WCS of the same version.") HDU(Image, data; wcs = [w, w])
        @test isempty(HDU(Image, data; wcs = nothing).wcs) && isempty(HDU(Image, data; wcs = ()).wcs) && keys(HDU(Image, data; wcs = [w]).wcs) == (:default,)
        @test keys(HDU(data; wcs = w).wcs) == (:default,) && keys(HDU(Image, missing; wcs = w).wcs) == (:default,)
    end

    @testset "spectral axes" begin
        c = 299792458.0
        axis(ctype, crval, cdelt, extra...; pixel = 1.0, unit = nothing) = transform("NAXIS" => 1, "CTYPE1" => ctype, "CRPIX1" => pixel, "CRVAL1" => crval, "CDELT1" => cdelt,
            (isnothing(unit) ? () : ("CUNIT1" => unit,))..., extra...)
        #  a linear axis is S = S_r + w (Eq. 4 of Paper III), and the logarithmic axis is S = S_r exp(w/S_r) (Eq. 5)
        @test @test_logs(axis("FREQ", 1.4e9, 1e6))([3.0]) ≈ [1.402e9]
        @test @test_logs(axis("WAVE-LOG", 5e-7, 1e-10))([3.0]) ≈ [5e-7 * exp(2e-10 / 5e-7)] && @test_logs(axis("FREQ-LOG", 1.4e9, 1e6))([1.0]) == [1.4e9]
        #  the closed forms of Table 5 of Paper III, where w is the intermediate coordinate that has the units of S
        νr, λr, zr, Zr, vr, w = 1.4e9, 0.21, 0.5, 1e7, 1e5, 1e3
        @test axis("FREQ-W2F", νr, 1e7)([2.0]) ≈ [νr^2 / (νr - 1e7)]                                                             # Eq. 48
        @test axis("WAVE-F2W", λr, 1e-3)([2.0]) ≈ [λr^2 / (λr - 1e-3)]                                                           # Eq. 52
        @test axis("ZOPT-F2W", zr, 0.01, "RESTWAV" => λr)([2.0]) ≈ [(zr * (1 + zr) + 0.01) / (1 + zr - 0.01)]                    # Eq. 56
        @test axis("VOPT-F2W", Zr, 1e5, "RESTWAV" => λr)([2.0]) ≈ [(Zr * (c + Zr) + c * 1e5) / (c + Zr - 1e5)]                   # Eq. 55
        Aλ = (c^2 - vr^2 + c * w) / ((c - vr) * sqrt(c^2 - vr^2))
        @test axis("VELO-W2V", vr, w, "RESTWAV" => λr)([2.0]) ≈ [c * (Aλ^2 - 1) / (Aλ^2 + 1)]                                    # Eqs. 49 and 50
        @test axis("VRAD-W2F", vr, w, "RESTFRQ" => 1.4e9)([2.0]) ≈ [(vr * (c - vr) + c * w) / (c - vr + w)]                      # Eq. 51
        #  the rest frequency and the rest wavelength are the same feature (Sect. 3.4.4)
        @test axis("VELO-W2V", vr, w, "RESTFRQ" => c / λr)([2.0]) ≈ axis("VELO-W2V", vr, w, "RESTWAV" => λr)([2.0])
        @test axis("VELO-F2V", vr, w, "RESTFRQ" => 1.4e9)([2.0]) ≈ axis("VELO-F2V", vr, w, "RESTWAV" => c / 1.4e9)([2.0])
        #  the coordinate has the reference value at the reference pixel, and the slope of the increment there (Eq. 43), for every algorithm code of a type of
        #  Table 1, with the air wavelength, and the other types, in the chain
        reference = Dict("FREQ" => (1.4e9, 1e5), "ENER" => (1e-24, 1e-28), "WAVN" => (5.0, 1e-3), "VRAD" => (1e5, 1e2), "WAVE" => (0.21, 1e-5), "VOPT" => (1e5, 1e2),
            "ZOPT" => (0.3, 1e-4), "AWAV" => (0.21, 1e-5), "VELO" => (1e5, 1e2), "BETA" => (0.01, 1e-5))
        associate = Dict("FREQ" => 'F', "ENER" => 'F', "WAVN" => 'F', "VRAD" => 'F', "WAVE" => 'W', "VOPT" => 'W', "ZOPT" => 'W', "AWAV" => 'A', "VELO" => 'V', "BETA" => 'V')
        count = 0
        for (type, (crval, cdelt)) in reference, x in "FWVA"
            x == associate[type] && continue
            w = axis("$type-$(x)2$(associate[type])", crval, cdelt, "RESTFRQ" => 1.42e9; pixel = 5.0)
            h = 1e-3
            @test w([5.0]) ≈ [crval] rtol = 1e-12
            @test (w([5.0 + h])[1] - w([5.0 - h])[1]) / 2h ≈ cdelt rtol = 1e-5
            @test inverse(w)(w([8.0])) ≈ [8.0] rtol = 1e-6
            count += 1
        end
        @test count == 30
        #  the units of CUNIT are those of the algorithm: the world coordinates are in the units of CUNIT too
        si = axis("FREQ-W2F", 1.4e9, 1e7)
        mhz = axis("FREQ-W2F", 1400.0, 10.0; unit = "MHz")
        @test mhz([3.0]) ≈ si([3.0]) ./ 1e6 && inverse(mhz)(mhz([3.0])) ≈ [3.0]
        angstrom = axis("WAVE-F2W", 2100.0, 10.0, "RESTFRQ" => 1.4e9; unit = "Angstrom")
        @test angstrom([4.0]) ≈ axis("WAVE-F2W", 2.1e-7, 1e-9, "RESTFRQ" => 1.4e9)([4.0]) .* 1e10
        kms = axis("VELO-F2V", 100.0, 1.0, "RESTFRQ" => 1.4e9; unit = "km/s")
        @test kms([4.0]) ≈ axis("VELO-F2V", 1e5, 1e3, "RESTFRQ" => 1.4e9)([4.0]) ./ 1e3
        ev = axis("ENER-W2F", 1.0, 0.001, "RESTFRQ" => 1.4e9; unit = "eV")
        @test ev([2.0]) ≈ axis("ENER-W2F", 1.602176634e-19, 1.602176634e-22, "RESTFRQ" => 1.4e9)([2.0]) ./ 1.602176634e-19
        #  (the dimensionless types are not scaled)
        @test axis("ZOPT-F2W", 0.5, 0.01, "RESTWAV" => 0.21; unit = "km/s")([2.0]) ≈ axis("ZOPT-F2W", 0.5, 0.01, "RESTWAV" => 0.21)([2.0])
        #  a spectral axis with the celestial axes of a cube
        cube = transform(tan..., "NAXIS" => 3, "CTYPE3" => "FREQ-W2F", "CRPIX3" => 1.0, "CRVAL3" => 1.4e9, "CDELT3" => 1e7)
        @test cube([1.0, 2.0, 3.0])[1:2] ≈ transform(tan...)([1.0, 2.0]) && cube([1.0, 2.0, 3.0])[3] ≈ axis("FREQ-W2F", 1.4e9, 1e7)([3.0])[1]
        @test inverse(cube)(cube([10.0, 20.0, 3.0])) ≈ [10.0, 20.0, 3.0]
        #  the axis that can be made in another version, or is a matrix of the CD form
        @test transform("NAXIS" => 1, "CTYPE1A" => "FREQ-W2F", "CRPIX1A" => 1.0, "CRVAL1A" => 1.4e9, "CDELT1A" => 1e7; version = 'A')([2.0]) ≈ si([2.0])
        cd = transform("NAXIS" => 1, "CTYPE1" => "FREQ-W2F", "CRPIX1" => 1.0, "CRVAL1" => 1.4e9, "CD1_1" => 1e7)
        @test cd([2.0]) ≈ si([2.0])
    end

    @testset "grating, prism, and grism axes" begin
        #  the wavelength of the grism equation (Eqs. 70, 71, 77, 81, and 83 of Paper III) of an axis whose coordinate is the wavelength, in Angstrom
        function grism(crval, cdelt, crpix, p; G, m, α, nr = 1.0, nrp = 0.0, ε = 0.0, θ = 0.0)
            λr = crval * 1e-10
            den = G * m / cosd(ε) - nrp * sind(α)
            γr = asind(G * m * λr / cosd(ε) - nr * sind(α))
            Γ = -tand(θ) + cdelt * (p - crpix) * 1e-10 * den / (cosd(γr) * cosd(θ)^2)
            γ = atand(Γ) + γr + θ
            1e10 * ((nr - nrp * λr) * sind(α) + sind(γ)) / den
        end
        axis(ctype, crval, cdelt, extra...; pixel = 1.0) = transform("NAXIS" => 1, "CTYPE1" => ctype, "CRPIX1" => pixel, "CRVAL1" => crval, "CDELT1" => cdelt, extra...)
        #  the examples of Figs. 3, 4, and 5 of Paper III (the parameters of the grating, the echelle, and the grism)
        fig3 = ("CUNIT1" => "Angstrom", "PV1_0" => 3.16e5, "PV1_1" => 1, "PV1_2" => 13.9)
        fig4 = ("CUNIT1" => "Angstrom", "PV1_0" => 3.16e5, "PV1_1" => 11, "PV1_2" => 64.8)
        fig5 = ("CUNIT1" => "Angstrom", "PV1_0" => 4.50e5, "PV1_1" => 1, "PV1_2" => 27.0, "PV1_3" => 1.765, "PV1_4" => -1.077e6)
        for (parameters, crval, cdelt, crpix, kwds) in ((fig3, 5225.2, -0.4334, 1801.7, (G = 3.16e5, m = 1, α = 13.9)), (fig4, 5136.8, -0.1287, 944.8, (G = 3.16e5, m = 11, α = 64.8)),
            (fig5, 7245.2, 2.956, 719.8, (G = 4.5e5, m = 1, α = 27.0, nr = 1.765, nrp = -1.077e6)))
            w = axis("AWAV-GRA", crval, cdelt, parameters...; pixel = crpix)
            @test w([crpix]) ≈ [crval] && inverse(w)([crval]) ≈ [crpix]
            for p in (1.0, 500.0, 2048.0)
                @test w([p]) ≈ [grism(crval, cdelt, crpix, p; kwds...)] rtol = 1e-12
                @test inverse(w)(w([p])) ≈ [p] rtol = 1e-9
            end
            #  and it is nearly linear (Eq. 79), with the increment at the reference pixel
            @test (w([crpix + 1e-3])[1] - w([crpix - 1e-3])[1]) / 2e-3 ≈ cdelt rtol = 1e-6
        end
        #  the detector angle θ and the angle ε of the normal, and the units of the axis (CUNIT of metres is the same as the Angstrom)
        tilted = axis("AWAV-GRA", 5225.2, -0.4334, "CUNIT1" => "Angstrom", "PV1_0" => 3.16e5, "PV1_1" => 1, "PV1_2" => 13.9, "PV1_5" => 5.0, "PV1_6" => 2.0; pixel = 1801.7)
        @test tilted([1.0]) ≈ [grism(5225.2, -0.4334, 1801.7, 1.0; G = 3.16e5, m = 1, α = 13.9, ε = 5.0, θ = 2.0)] rtol = 1e-12
        metres = axis("AWAV-GRA", 5225.2e-10, -0.4334e-10, "CUNIT1" => "m", "PV1_0" => 3.16e5, "PV1_1" => 1, "PV1_2" => 13.9; pixel = 1801.7)
        @test metres([1.0]) .* 1e10 ≈ axis("AWAV-GRA", 5225.2, -0.4334, fig3...; pixel = 1801.7)([1.0])
        #  the vacuum grism, and the other types, which are converted from the wavelength to the coordinate with the chain: the reference value, the increment (Eq. 79), and the
        #  inverse, for every type of Table 1
        reference = Dict("FREQ" => 5.99584916e14, "ENER" => 3.9728e-19, "WAVN" => 2e6, "VRAD" => 1e5, "WAVE" => 5e-7, "VOPT" => 1e5, "ZOPT" => 3e-4, "AWAV" => 5e-7, "VELO" => 1e5, "BETA" => 3e-4)
        count = 0
        for (type, crval) in reference, code in ("GRI", "GRA")
            w = axis("$type-$code", crval, crval * 1e-3, "RESTWAV" => 5e-7, "PV1_0" => 3.16e5, "PV1_1" => 1, "PV1_2" => 13.9; pixel = 5.0)
            #  (the conversions of the air wavelength and the vacuum wavelength of Eqs. 64 and 67 are not exact inverses, to 1 in 10⁸, which is a velocity of 3 m/s)
            air = code == "GRA" || type == "AWAV"
            tolerance = air ? (type in ("VRAD", "VOPT", "VELO") ? 1e-8 * 299792458.0 : type in ("ZOPT", "BETA") ? 1e-8 : 1e-8 * crval) : 1e-10 * crval
            @test w([5.0])[1] ≈ crval atol = tolerance
            @test (w([6.0])[1] - w([4.0])[1]) / 2 ≈ crval * 1e-3 rtol = 1e-4
            @test inverse(w)(w([8.0]))[1] ≈ 8.0 atol = (air ? 0.05 : 1e-6)
            count += 1
        end
        @test count == 20
        #  a prism has no grating (PV1_1 = 0), and the default parameters are those of Table 6
        prism = axis("WAVE-GRI", 5e-7, 1e-12, "PV1_2" => 30.0, "PV1_3" => 1.5, "PV1_4" => -1e5; pixel = 3.0)
        @test prism([3.0]) ≈ [5e-7]
        @test (prism([3.0 + 1e-3])[1] - prism([3.0 - 1e-3])[1]) / 2e-3 ≈ 1e-12 rtol = 1e-5
        #  a grism needs a dispersion, a rest value for the velocities, and a reference ray that exists
        @test_logs (:warn, r"CTYPE1 is \"WAVE-GRI\", the grism has no dispersion, since G m / cos ε - n'_r sin α is zero.*so the axis is read as a linear axis\.") axis(
            "WAVE-GRI", 5e-7, 1e-12)
        @test_logs (:warn, r"CTYPE1 is \"VELO-GRA\", the conversion of .* needs the rest frequency or wavelength") axis("VELO-GRA", 1e5, 1.0, "PV1_0" => 3.16e5, "PV1_1" => 1)
        @test_logs (:warn, r"CTYPE1 is \"WAVE-GRI\", DomainError") axis("WAVE-GRI", 5e-3, 1e-12, "PV1_0" => 3.16e5, "PV1_1" => 1, "PV1_2" => 13.9)
    end

    @testset "table lookup axes" begin
        #  the coordinate array of a table is the only cell of its column (Sect. 6.1.3)
        wcstable(columns...; extname = "WCS-TAB", cards...) = HDU(Bintable, NamedTuple(columns), Card{<:Any}[Card("EXTNAME", extname), (Card(string(key), value) for (key, value) in cards)...])
        wave = [4000.0, 4010.0, 4025.0, 4045.0]
        table = wcstable(:WAVELENGTH => [reshape(wave, 1, :)], :INDEX => [[1.0, 2.0, 4.0, 5.0]])
        image = @test_logs (:warn, r"cannot be made") HDU(Image, ones(Float32, 4), cards("CTYPE1" => "WAVE-TAB", "CUNIT1" => "Angstrom", "PS1_0" => "WCS-TAB", "PS1_1" => "WAVELENGTH"))

        #  the coordinate array has the pixel as its index, and it is interpolated linearly in between (Eq. 89) and extrapolated to the edges of the pixels (Sect. 6.1.2)
        w = WCS(image; tables = [table])
        @test w([1.0]) == [4000.0] && w([3.0]) == [4025.0] && w([2.5]) ≈ [4017.5] && w([0.6]) ≈ [3996.0] && w([4.5]) ≈ [4055.0]
        @test inverse(w)([4017.5]) ≈ [2.5] && inverse(w)([4045.0]) ≈ [4.0] && inverse(inverse(w))([2.5]) ≈ [4017.5]
        @test WCS(image; tables = table)([2.5]) == w([2.5])
        #  the algorithm of the axes has the inverse that has the keys of the other
        algorithm = FITSFiles.TableAlgorithm(FITSFiles.WC.TableLookup((Float64[],), reshape(wave, 1, :)))
        @test FITSFiles.WC.outputkeys(algorithm) == (:C1,) && FITSFiles.WC.outputkeys(FITSFiles.WC.inverse(algorithm)) == (:ψ1,) && FITSFiles.WC.inverse(FITSFiles.WC.inverse(algorithm)) === algorithm
        @test algorithm((ψ1 = 2.5,)) == (C1 = 4017.5,) && FITSFiles.WC.inverse(algorithm)((C1 = 4017.5,)) == (ψ1 = 2.5,)
        #  the pixel that is not in the table is not defined: NaN, and so is a coordinate that is not in it
        @test isnan(only(w([5.0]))) && isnan(only(w([0.0]))) && isnan(only(w([NaN])))
        @test isnan(only(inverse(w)([4100.0]))) && isnan(only(inverse(w)([3000.0]))) && isnan(only(inverse(w)([NaN])))

        #  the HDUs of a file that have the table after them, or before them, have the WCS, and an HDU alone does not have it
        for hdus in ([HDU(Primary), image, table], [HDU(Primary), table, image])
            io = IOBuffer()
            write(io, hdus)
            seekstart(io)
            got = fits(io)
            @test keys(got[findfirst(h -> h isa HDU{Image}, got)].wcs) == (:default,)
            @test got[findfirst(h -> h isa HDU{Image}, got)].wcs.default([2.5]) ≈ [4017.5]
            #  (and the file is written as it is)
            io2 = IOBuffer()
            write(io2, got)
            @test take!(io2) == take!(io)
        end
        @test_logs (:warn, r"The WCS of version ' ' cannot be made: CTYPE1 is \"WAVE-TAB\", whose coordinates are in a binary table of another HDU of the file, which is not given\. It is not used\.") HDU(
            Image, ones(Float32, 4), cards("CTYPE1" => "WAVE-TAB", "PS1_0" => "WCS-TAB", "PS1_1" => "WAVELENGTH"))
        io = IOBuffer()
        write(io, [HDU(Primary), image])
        seekstart(io)
        @test_logs (:warn, r"The WCS of version ' ' cannot be made: The file has no binary table with the EXTNAME \"WCS-TAB\", the EXTVER 1, and the EXTLEVEL 1 \(Sect\. 6\.1\.3\)") isempty(fits(io)[2].wcs)

        #  the reference value is added to the index, and the indexing vector (Eqs. 87 and 88), with the pixel scale
        indexed = WCS(; ctype = ["WAVE-TAB"], crpix = [1.0], crval = [1.0], cdelt = [0.5], ps = [(1, 0) => "WCS-TAB", (1, 1) => "WAVELENGTH", (1, 2) => "INDEX"], tables = [table])
        #  (the index is 1 + (p - 1) / 2, which is 1, 2, and 3, at the pixels 1, 3, and 5, and the index vector has 1, 2, 4, and 5 for the entries of the table)
        @test indexed([1.0]) == [4000.0] && indexed([3.0]) == [4010.0] && indexed([5.0]) ≈ [4017.5] && indexed([7.0]) ≈ [4025.0] && indexed([9.0]) ≈ [4045.0] && indexed([8.0]) ≈ [4035.0]
        @test inverse(indexed)([4035.0]) ≈ [8.0] && inverse(indexed)([4017.5]) ≈ [5.0]
        #  the table that is selected by the EXTVER and the EXTLEVEL, whose default values are 1, and the name of a column is not case sensitive
        other = wcstable(:wavelength => [reshape(wave .+ 1000.0, 1, :)]; EXTVER = 2, EXTLEVEL = 3)
        selected = WCS(; ctype = ["WAVE-TAB"], crpix = [1.0], crval = [1.0], ps = [(1, 0) => "WCS-TAB", (1, 1) => "Wavelength"], pv = [(1, 1) => 2.0, (1, 2) => 3.0], tables = [table, other])
        @test selected([2.0]) == [5010.0] && WCS(; ctype = ["WAVE-TAB"], crpix = [1.0], crval = [1.0], ps = [(1, 0) => "WCS-TAB", (1, 1) => "WAVELENGTH"], tables = [other, table])([2.0]) == [4010.0]

        #  the coordinate array of two axes that are not separable (Sect. 6.2): the array (2, 3, 2) of the axes 2 and 4 of a four-dimensional image
        C = zeros(2, 3, 2)
        for j in 1:3, k in 1:2
            C[1, j, k] = 10.0j + 0.5k
            C[2, j, k] = 100.0k + 2.0j
        end
        joint = wcstable(:COORDS => [C], :INDEX2 => [[10.0, 20.0, 30.0]], :INDEX4 => [[1.0, 2.0]])
        ps = [(2, 0) => "WCS-TAB", (4, 0) => "WCS-TAB", (2, 1) => "COORDS", (4, 1) => "COORDS", (2, 2) => "INDEX2", (4, 2) => "INDEX4"]
        w4 = WCS(; ctype = ["X", "TIME-TAB", "Y", "FREQ-TAB"], crpix = [1.0, 1.0, 1.0, 1.0], cdelt = [1.0, 10.0, 1.0, 1.0], crval = [0.0, 10.0, 0.0, 1.0], ps, pv = [(2, 3) => 1.0, (4, 3) => 2.0],
            tables = joint)
        @test w4([3.0, 1.0, 7.0, 2.0]) ≈ [2.0, C[1, 1, 2], 6.0, C[2, 1, 2]] && w4([3.0, 3.0, 7.0, 1.0]) ≈ [2.0, C[1, 3, 1], 6.0, C[2, 3, 1]]
        @test w4([3.0, 2.5, 7.0, 1.5]) ≈ [2.0, (C[1, 2, 1] + C[1, 3, 1] + C[1, 2, 2] + C[1, 3, 2]) / 4, 6.0, (C[2, 2, 1] + C[2, 3, 1] + C[2, 2, 2] + C[2, 3, 2]) / 4]
        @test inverse(w4)(w4([3.0, 2.3, 7.0, 1.4])) ≈ [3.0, 2.3, 7.0, 1.4] atol = 1e-6
        #  (the axes are in the order of PVi_3, and the others are linear)
        swapped = WCS(; ctype = ["TIME-TAB", "FREQ-TAB"], crpix = [1.0, 1.0], cdelt = [1.0, 10.0], crval = [1.0, 10.0], ps = [(1, 0) => "WCS-TAB", (2, 0) => "WCS-TAB", (1, 1) => "COORDS",
            (2, 1) => "COORDS", (1, 2) => "INDEX4", (2, 2) => "INDEX2"], pv = [(1, 3) => 2.0, (2, 3) => 1.0], tables = joint)
        @test swapped([2.0, 1.0]) ≈ [C[2, 1, 2], C[1, 1, 2]]

        #  a WCS that is given to an HDU has its cards when the HDU is written, and the table of a file is that of the cards
        hdu = HDU(Image, ones(Float32, 4); wcs = indexed)
        io = IOBuffer()
        write(io, [HDU(Primary), hdu, table])
        seekstart(io)
        got = fits(io)
        @test got[2].wcs.default.ctype == ["WAVE-TAB"] && got[2].wcs.default.ps == indexed.ps && got[2].wcs.default([5.0]) ≈ [4017.5]

        #  the parameters, the table, and the coordinate array that are not valid are errors, since the result of the lookup is undefined (Sect. 6.1.3)
        tab(; ps = [(1, 0) => "WCS-TAB", (1, 1) => "WAVELENGTH"], pv = Pair{Tuple{Int, Int}, Float64}[], tables = [table], ctype = ["WAVE-TAB"]) = WCS(; ctype, ps, pv, tables)
        @test_throws ArgumentError("PS1_0, the EXTNAME of the table of the -TAB axis 1, is required (Sect. 6.1.3), but the header does not have it.") tab(ps = [(1, 1) => "WAVELENGTH"])
        @test_throws ArgumentError("PS1_1, the column of the coordinate array of the -TAB axis 1, is required (Sect. 6.1.3), but the header does not have it.") tab(ps = [(1, 0) => "WCS-TAB"])
        @test_throws ArgumentError("PV1_1 is 1.5, which must be an integer.") tab(pv = [(1, 1) => 1.5])
        @test_throws ArgumentError("The file has no binary table with the EXTNAME \"OTHER\", the EXTVER 1, and the EXTLEVEL 1 (Sect. 6.1.3), which the -TAB axes need.") tab(
            ps = [(1, 0) => "OTHER", (1, 1) => "WAVELENGTH"])
        @test_throws ArgumentError("The file has no binary table with the EXTNAME \"WCS-TAB\", the EXTVER 2, and the EXTLEVEL 1 (Sect. 6.1.3), which the -TAB axes need.") tab(pv = [(1, 1) => 2.0])
        @test_throws ArgumentError("The file has more than one binary table with the EXTNAME \"WCS-TAB\", the EXTVER 1, and the EXTLEVEL 1 (Sect. 6.1.3), which the -TAB axes need.") tab(
            tables = [table, table])
        @test_throws ArgumentError("The binary table has no column with the TTYPE \"NONE\" (Sect. 6.1.3).") tab(ps = [(1, 0) => "WCS-TAB", (1, 1) => "NONE"])
        @test_throws ArgumentError("The binary table has no column with the TTYPE \"NONE\" (Sect. 6.1.3).") tab(ps = [(1, 0) => "WCS-TAB", (1, 1) => "WAVELENGTH", (1, 2) => "NONE"])
        @test_throws ArgumentError("The -TAB axes 1 of the coordinate array \"WAVELENGTH\" have PVi_3 of 2, which must be the axes 1 to 1 of the array (Sect. 6.1.3).") tab(pv = [(1, 3) => 2.0])
        @test_throws ArgumentError("The -TAB axes 1, 2 of the coordinate array \"WAVELENGTH\" have PVi_3 of 1, 1, which must be the axes 1 to 2 of the array (Sect. 6.1.3).") WCS(;
            ctype = ["WAVE-TAB", "WAVE-TAB"], ps = [(1, 0) => "WCS-TAB", (1, 1) => "WAVELENGTH", (2, 0) => "WCS-TAB", (2, 1) => "WAVELENGTH"], tables = [table])
        @test_throws ArgumentError("The coordinate array \"WAVELENGTH\" of the -TAB axes 1, 2 has the size (1, 4), but it must have the dimensions (M, K1, ..., KM) of M = 2 (Sect. 6.1.3).") WCS(;
            ctype = ["WAVE-TAB", "WAVE-TAB"], ps = [(1, 0) => "WCS-TAB", (1, 1) => "WAVELENGTH", (2, 0) => "WCS-TAB", (2, 1) => "WAVELENGTH"], pv = [(2, 3) => 2.0], tables = [table])
        #  (the index must have the length of the axis of the array)
        short = wcstable(:WAVELENGTH => [reshape(wave, 1, :)], :INDEX => [[1.0, 2.0]])
        @test_throws ArgumentError("The coordinate array \"WAVELENGTH\" of the -TAB axes 1: TableLookup: length(Ψ[1]) must equal size(C,2)") tab(
            ps = [(1, 0) => "WCS-TAB", (1, 1) => "WAVELENGTH", (1, 2) => "INDEX"], tables = [short])
        #  and the table must have one row, and real numbers
        rows = wcstable(:WAVELENGTH => [reshape(wave, 1, :), reshape(wave, 1, :)])
        @test_throws ArgumentError("The binary table must have only one row (Sect. 6.1.3), but it has 2.") tab(tables = [rows])
        text = wcstable(:WAVELENGTH => ["a"])
        @test_throws ArgumentError("The column \"WAVELENGTH\" of the binary table is not an array of real numbers.") tab(tables = [text])
        #  a table that is not a binary table is not a table of the lookup
        @test_throws ArgumentError tab(tables = [HDU(Image, ones(Float32, 4), Card{<:Any}[Card("EXTNAME", "WCS-TAB")])])


        #  a celestial axis that is looked up is the coordinate of the table, and not a projection
        sky = wcstable(:COORDS => [reshape([10.0, 11.0, 12.0], 1, 3)])
        @test WCS(; ctype = ["RA---TAB"], ps = [(1, 0) => "WCS-TAB", (1, 1) => "COORDS"], tables = [sky])([2.0]) == [11.0]
    end

    @testset "distortions" begin
        #  the SIP convention (Shupe et al. 2005): the polynomials of the pixel offsets from CRPIX correct the pixel coordinates before the linear transformation, and the
        #  coefficients are those of the Spitzer IRAC channel 4 of the paper
        sip = ["A_ORDER" => 2.0, "A_0_2" => 1.569e-5, "A_1_1" => 5.232e-5, "A_2_0" => 3.31e-5, "B_ORDER" => 2.0, "B_0_2" => 4.172e-5, "B_1_1" => 2.213e-5, "B_2_0" => -9.819e-7]
        cd = [-2.9e-4 1e-6; 2e-6 2.9e-4]
        w = WCS(; ctype = ["RA---TAN-SIP", "DEC--TAN-SIP"], crpix = [128.0, 128.0], crval = [45.0, 30.0], cd, sip)
        plain = WCS(; ctype = ["RA---TAN", "DEC--TAN"], crpix = [128.0, 128.0], crval = [45.0, 30.0], cd)
        f(u, v) = 1.569e-5v^2 + 5.232e-5u * v + 3.31e-5u^2
        g(u, v) = 4.172e-5v^2 + 2.213e-5u * v - 9.819e-7u^2
        for p in ([50.0, 200.0], [128.0, 128.0], [250.0, 10.0])
            u, v = p .- 128.0
            @test w(p) ≈ plain([p[1] + f(u, v), p[2] + g(u, v)]) atol = 1e-12
            @test inverse(w)(w(p)) ≈ p atol = 1e-6
        end
        #  (there is no correction at the reference pixel, and the keywords of a polynomial that are not there are zero)
        @test w([128.0, 128.0]) == plain([128.0, 128.0]) && w([50.0, 200.0]) != plain([50.0, 200.0])
        @test WCS(; ctype = ["RA---TAN-SIP", "DEC--TAN-SIP"], crpix = [128.0, 128.0], crval = [45.0, 30.0], cd, sip = ["A_ORDER" => 3.0, "A_3_0" => 1e-9, "B_ORDER" => 2.0])([200.0, 128.0]) ≈
            plain([200.0 + 1e-9 * 72.0^3, 128.0]) atol = 1e-12
        #  the pair of the axes can be any two, and the other axes are not corrected
        w3 = WCS(; ctype = ["FREQ", "RA---TAN-SIP", "DEC--TAN-SIP"], crpix = [1.0, 128.0, 128.0], crval = [1.4e9, 45.0, 30.0], cdelt = [1e6, 1.0, 1.0], pc = [1.0 0 0; 0 -2.9e-4 1e-6; 0 2e-6 2.9e-4],
            sip)
        @test w3([3.0, 50.0, 200.0])[2:3] ≈ w([50.0, 200.0]) && w3([3.0, 50.0, 200.0])[1] ≈ 1.402e9

        #  the keywords are read from the cards, are written with them, and are kept as they were
        keywords = ["CTYPE1" => "RA---TAN-SIP", "CTYPE2" => "DEC--TAN-SIP", "CRPIX1" => 128.0, "CRPIX2" => 128.0, "CRVAL1" => 45.0, "CRVAL2" => 30.0, "CD1_1" => -2.9e-4,
            "CD1_2" => 1e-6, "CD2_1" => 2e-6, "CD2_2" => 2.9e-4, "A_ORDER" => 2, "A_0_2" => 1.569e-5, "A_1_1" => 5.232e-5, "A_2_0" => 3.31e-5, "B_ORDER" => 2, "B_0_2" => 4.172e-5,
            "B_1_1" => 2.213e-5, "B_2_0" => -9.819e-7, "AP_ORDER" => 2, "AP_1_0" => 1e-3, "BP_ORDER" => 2]
        hdu = HDU(Image, ones(Float32, 4, 4), cards(keywords...))
        @test hdu.wcs.default.sip == Dict(sip..., "AP_ORDER" => 2.0, "AP_1_0" => 1e-3, "BP_ORDER" => 2.0) && hdu.wcs.default([50.0, 200.0]) ≈ w([50.0, 200.0])
        io = IOBuffer()
        write(io, [HDU(Primary), hdu])
        seekstart(io)
        @test getfield(fits(io)[2], :cards) == getfield(hdu, :cards)
        generated = FITSFiles.wcscards(w)
        @test [card.key for card in generated if occursin(r"^(A|B)_", card.key)] == ["A_ORDER", "A_0_2", "A_1_1", "A_2_0", "B_ORDER", "B_0_2", "B_1_1", "B_2_0"]
        @test generated[findfirst(c -> c.key == "A_ORDER", generated)].value == 2
        #  a WCS that is given to an HDU replaces the cards of the SIP keywords that the HDU has
        replaced = HDU(Image, ones(Float32, 4, 4), cards(keywords...); wcs = WCS(; ctype = ["RA---TAN-SIP", "DEC--TAN-SIP"], crpix = [128.0, 128.0], cd, sip = ["A_ORDER" => 2.0, "A_2_0" => 7e-5, "B_ORDER" => 2.0]))
        io = IOBuffer()
        write(io, [HDU(Primary), replaced])
        seekstart(io)
        @test fits(io)[2].wcs.default.sip == Dict("A_ORDER" => 2.0, "A_2_0" => 7e-5, "B_ORDER" => 2.0)

        #  the TPV convention: the polynomials of the parameters PVi_m correct the intermediate world coordinates, and the projection is the tangent plane, so the
        #  polynomials are the same, and the parameters of the latitude axis are the other way round, with the coefficients of the Palomar Transient Factory of WCSLIB
        pv1 = [1 => 1.0, 4 => -0.016169561788921, 5 => -0.0051747493874632, 6 => -0.00023850435805678, 7 => 0.00629760478963159, 8 => 0.00397207946734115, 9 => -0.00067729620645185,
            10 => 0.00050354679706662, 12 => -0.00097355342974408, 13 => -0.00102312736844768, 14 => 0.00025362356834782, 15 => -0.00020021192475813, 16 => -6.2162660705097e-05]
        pv2 = [1 => 1.0, 4 => -0.00074364565692291, 5 => 0.00018425002539649, 6 => 0.0219715919766664, 7 => -7.544977526374e-05, 8 => 0.00064935718511019, 9 => -0.00081219646536117,
            10 => -0.0105098433615178, 12 => -2.1755521894303e-05, 13 => -7.9010371768005e-05, 14 => -0.00015571170306733, 15 => 0.00016933561718011, 16 => 0.00186540574051853,
            3 => 0.001, 11 => 0.01]
        pv = [[(1, m) => v for (m, v) in pv1]; [(2, m) => v for (m, v) in pv2]]
        cd = [-2.9e-4 0.0; 0.0 2.9e-4]
        tpv = WCS(; ctype = ["RA---TPV", "DEC--TPV"], crpix = [1024.0, 1024.0], crval = [80.0, -14.0], cd, pv)
        tangent = WCS(; ctype = ["RA---TAN", "DEC--TAN"], crpix = [0.0, 0.0], crval = [80.0, -14.0])
        terms(x, y) = (1.0, x, y, hypot(x, y), x^2, x * y, y^2, x^3, x^2 * y, x * y^2, y^3, hypot(x, y)^3, x^4, x^3 * y, x^2 * y^2, x * y^3, y^4)
        polynomial(coefficients, x, y) = sum(get(coefficients, m, 0.0) * term for (m, term) in zip(0:16, terms(x, y)))
        for p in ([1.0, 1.0], [1024.0, 1024.0], [1500.0, 300.0])
            ξ, η = cd * (p .- 1024.0)
            @test tpv(p) ≈ tangent([polynomial(Dict(pv1), ξ, η), polynomial(Dict(pv2), η, ξ)]) atol = 1e-10
            @test inverse(tpv)(tpv(p)) ≈ p atol = 1e-6
        end
        #  (the keywords of the projection of the longitude axis are the coefficients, and the others are those of the header)
        @test WCS(; ctype = ["RA---TPV", "DEC--TPV"], crpix = [1024.0, 1024.0], crval = [80.0, -14.0], cd)([1500.0, 300.0]) ≈
            WCS(; ctype = ["RA---TAN", "DEC--TAN"], crpix = [1024.0, 1024.0], crval = [80.0, -14.0], cd)([1500.0, 300.0]) atol = 1e-12
        #  a TPV WCS is written with the code and the parameters
        @test any(card -> card.key == "CTYPE1" && card.value == "RA---TPV", FITSFiles.wcscards(tpv)) && count(card -> startswith(card.key, "PV"), FITSFiles.wcscards(tpv)) == length(pv)

        #  the SIP convention needs the orders, which must be 2 or more, and keywords that are not numbers are not used
        @test_throws ArgumentError("The SIP convention of the CTYPEs that end in -SIP needs A_ORDER, but the header does not have it.") WCS(; ctype = ["RA---TAN-SIP", "DEC--TAN-SIP"])
        @test_throws ArgumentError("A_ORDER is 1, which must be an integer of 2 or more (SIP convention).") WCS(; ctype = ["RA---TAN-SIP", "DEC--TAN-SIP"], sip = ["A_ORDER" => 1.0, "B_ORDER" => 2.0])
        @test_logs (:warn, r"A_ORDER must be an integer \(SIP convention\), but its value is \"two\"\. It is not used\.") (:warn, r"The WCS of version ' ' cannot be made: The SIP convention") HDU(
            Image, ones(Float32, 2, 2), cards("CTYPE1" => "RA---TAN-SIP", "CTYPE2" => "DEC--TAN-SIP", "A_ORDER" => "two", "B_ORDER" => 2))
    end

    @testset "distortions of Paper IV" begin
        #  a prior polynomial corrects the pixel coordinates, p' = p + δ(p) (Eq. 3), by the terms of Sect. 3.1: the offset and the scale, the auxiliary variable ρ = (a₀ + Σ aₙ p̂ₙ^bₙ)^b₀,
        #  and the terms κ p̂₁^λ₁ p̂₂^λ₂ ρ^μ
        fixed(; offset = 128.0) = ["NAXES" => 2, "OFFSET.1" => offset, "OFFSET.2" => offset, "SCALE.1" => 0.01, "SCALE.2" => 0.01]
        polynomial1 = vcat(fixed(), ["NTERMS" => 2, "TERM.1.COEFF" => 3.0, "TERM.1.VAR.1" => 2, "TERM.2.COEFF" => -2.0, "TERM.2.VAR.1" => 1, "TERM.2.VAR.2" => 1])
        polynomial2 = vcat(fixed(), ["NAUX" => 1, "AUX.1.COEFF.1" => 1, "AUX.1.COEFF.2" => 1, "AUX.1.POWER.1" => 2, "AUX.1.POWER.2" => 2, "AUX.1.POWER.0" => 0.5, "NTERMS" => 2,
            "TERM.1.AUX.1" => 3, "TERM.2.COEFF" => 0.5, "TERM.2.VAR.2" => 1, "TERM.2.AUX.1" => 1])
        pc = [0.9 0.1; -0.1 0.9]
        base = (; ctype = ["RA---TAN", "DEC--TAN"], crpix = [128.0, 128.0], crval = [45.0, 30.0], cdelt = [-0.01, 0.01])
        plain = WCS(; base..., pc)
        prior = WCS(; base..., pc, distortions = [(:prior, 1) => (code = "Polynomial", parameters = polynomial1, error = 0.25), (:prior, 2) => (code = "Polynomial", parameters = polynomial2)], dverr = 0.5)
        δ1(p) = (x = (p[1] - 128.0) * 0.01; y = (p[2] - 128.0) * 0.01; 3.0 * x^2 - 2.0 * x * y)
        δ2(p) = (x = (p[1] - 128.0) * 0.01; y = (p[2] - 128.0) * 0.01; ρ = hypot(x, y); ρ^3 + 0.5 * y * ρ)
        for p in ([50.0, 200.0], [128.0, 128.0], [250.0, 10.0])
            @test prior(p) ≈ plain([p[1] + δ1(p), p[2] + δ2(p)]) atol = 1e-12
            @test inverse(prior)(prior(p)) ≈ p atol = 1e-6
        end
        #  (the term is zero when a factor is, so x / ρ is defined at the origin, which is the reference pixel here)
        @test prior([128.0, 128.0]) == plain([128.0, 128.0])

        #  a sequent polynomial corrects the intermediate pixel coordinates q = M (p - r), which CDELT scales after it (Eq. 4)
        sequent = WCS(; base..., pc, distortions = [(:sequent, 1) => (code = "Polynomial", parameters = ["NAXES" => 2, "NTERMS" => 1, "TERM.1.COEFF" => 2e-3, "TERM.1.VAR.1" => 2]),
            (:sequent, 2) => (code = "Polynomial", parameters = ["NAXES" => 2, "AXIS.1" => 2, "AXIS.2" => 1, "NTERMS" => 1, "TERM.1.COEFF" => -1e-3, "TERM.1.VAR.2" => 1, "TERM.1.VAR.1" => 1])])
        for p in ([50.0, 200.0], [250.0, 10.0])
            q = pc * (p .- 128.0)
            corrected = [q[1] + 2e-3 * q[1]^2, q[2] - 1e-3 * q[1] * q[2]]
            @test sequent(p) ≈ plain(128.0 .+ pc \ corrected) atol = 1e-10
            @test inverse(sequent)(sequent(p)) ≈ p atol = 1e-6
        end
        #  (the matrix of the CD form has the scale, so q has it too)
        cdsequent = WCS(; ctype = base.ctype, crpix = base.crpix, crval = base.crval, cd = base.cdelt .* pc, distortions = [(:sequent, 1) => (code = "Polynomial", parameters = ["NAXES" => 2, "NTERMS" => 1,
            "TERM.1.COEFF" => 2.0, "TERM.1.VAR.1" => 2])])
        cdplain = WCS(; ctype = base.ctype, crpix = base.crpix, crval = base.crval, cd = base.cdelt .* pc)
        q = (base.cdelt .* pc) * ([50.0, 200.0] .- 128.0)
        @test cdsequent([50.0, 200.0]) ≈ cdplain(128.0 .+ (base.cdelt .* pc) \ [q[1] + 2.0 * q[1]^2, q[2]]) atol = 1e-10

        #  a lookup corrects the pixel coordinates by the distortion array of the image extension of the EXTNAME WCSDVARR and the EXTVER, which has the reference pixel, the step, and
        #  the image pixel of its axes, and is interpolated linearly (Sect. 3.4), where the array of the planar corrections is exact
        grid(f) = Float64[f(16.0 * (i - 1) + 1.0, 16.0 * (j - 1) + 1.0) for i in 1:5, j in 1:5]
        array(extver, f; cdelt = 16.0) = HDU(Image, grid(f), Card[Card("EXTNAME", "WCSDVARR"), Card("EXTVER", extver), Card("CRPIX1", 1.0), Card("CDELT1", cdelt), Card("CRVAL1", 1.0),
            Card("CRPIX2", 1.0), Card("CDELT2", 16.0), Card("CRVAL2", 1.0)])
        extension1, extension2 = array(1, (x, y) -> 0.01x + 0.02y - 0.5), array(2, (x, y) -> -0.02x + 0.005y + 1.0)
        lookup = ["CTYPE1" => "RA---TAN", "CTYPE2" => "DEC--TAN", "CRPIX1" => 33.0, "CRPIX2" => 33.0, "CRVAL1" => 45.0, "CRVAL2" => 30.0, "CDELT1" => -0.01, "CDELT2" => 0.01,
            "CPDIS1" => "Lookup", "CPERR1" => 1.5, "DP1" => "NAXES: 2", "CPDIS2" => "Lookup", "DP2" => "NAXES: 2", "DP2" => "EXTVER: 2", "DVERR" => 2.0]
        lookupcards = [cards(lookup...); Card{<:Any}[Card("DP2", "AXIS.1: 1"), Card("DP2", "AXIS.2: 2")]]
        lookupplain = WCS(; ctype = ["RA---TAN", "DEC--TAN"], crpix = [33.0, 33.0], crval = [45.0, 30.0], cdelt = [-0.01, 0.01])
        image = @test_logs (:warn, r"cannot be made") HDU(Image, ones(Float32, 65, 65), lookupcards)
        io = IOBuffer()
        write(io, [HDU(Primary), image, extension1, extension2])
        seekstart(io)
        got = fits(io)
        for hdus in (got, [HDU(Primary), extension2, image, extension1])
            hdu = hdus[findfirst(h -> h isa HDU{Image} && size(h) == (65, 65), hdus)]
            if hdus !== got
                hdu = HDU(Image, ones(Float32, 65, 65), lookupcards; wcs = WCS(hdu; tables = hdus))
            end
            w = hdu.wcs.default
            for p in ([1.0, 1.0], [20.5, 41.2], [65.0, 65.0])
                @test w(p) ≈ lookupplain([p[1] + 0.01p[1] + 0.02p[2] - 0.5, p[2] - 0.02p[1] + 0.005p[2] + 1.0]) atol = 1e-10
            end
            #  (the inverse is found from the corrected pixel, which must be in the array, since the corrections are not defined outside of it)
            @test inverse(w)(w([20.5, 41.2])) ≈ [20.5, 41.2] atol = 1e-6
        end
        #  the corrections of a lookup are not defined outside of the array (Sect. 2.2): the pixel is NaN
        @test all(isnan, WCS(; ctype = ["RA---TAN", "DEC--TAN"], crpix = [33.0, 33.0], crval = [45.0, 30.0], cdelt = [-0.01, 0.01],
            distortions = [(:prior, 1) => (code = "Lookup", parameters = ["NAXES" => 2]), (:prior, 2) => (code = "Lookup", parameters = ["NAXES" => 2, "EXTVER" => 2])],
            tables = [extension1, extension2])([100.0, 1.0]))

        #  the keywords are read from the cards as they are: the codes, the largest corrections, and the record-valued keywords, and are written with them
        d = got[2].wcs.default.distortions
        @test d[(:prior, 1)] == (code = "Lookup", error = 1.5, parameters = Dict("NAXES" => 2.0)) && d[(:prior, 2)].parameters == Dict("NAXES" => 2.0, "EXTVER" => 2.0, "AXIS.1" => 1.0, "AXIS.2" => 2.0)
        @test got[2].wcs.default.dverr == 2.0 && getfield(got[2], :cards) == getfield(image, :cards)
        generated = FITSFiles.wcscards(prior)
        @test [(card.key, card.value) for card in generated if startswith(card.key, "D") || startswith(card.key, "CP")][[1, 2, 3, 4, 5, 6, 7, end - 1, end]] ==
            [("CPDIS1", "Polynomial"), ("CPERR1", 0.25), ("DP1", "NAXES: 2"), ("DP1", "OFFSET.1: 128"), ("DP1", "OFFSET.2: 128"), ("DP1", "SCALE.1: 0.01"), ("DP1", "SCALE.2: 0.01"), ("DP2", "TERM.2.VAR.2: 1"), ("DVERR", 0.5)]
        hdu = HDU(Image, ones(Float32, 4, 4); wcs = prior)
        io = IOBuffer()
        write(io, [HDU(Primary), hdu])
        seekstart(io)
        read = fits(io)[2].wcs.default
        @test read.distortions == prior.distortions && read.dverr == 0.5 && read([50.0, 200.0]) ≈ prior([50.0, 200.0])
        #  a WCS that is given to an HDU replaces the cards of its distortions
        replaced = HDU(Image, ones(Float32, 4, 4), cards("CTYPE1" => "RA---TAN", "CTYPE2" => "DEC--TAN", "CPDIS1" => "Polynomial", "DP1" => "NAXES: 1", "CPDIS2" => "Polynomial");
            wcs = WCS(; base..., distortions = [(:sequent, 2) => (code = "Polynomial",)]))
        io = IOBuffer()
        write(io, [HDU(Primary), replaced])
        seekstart(io)
        @test keys(fits(io)[2].wcs.default.distortions) == Set([(:sequent, 2)])

        #  the fixed parameters have defaults, a distortion that has no independent variables is no correction, and a code that is not implemented is not used
        @test WCS(; base..., distortions = [(:prior, 1) => (code = "Polynomial",)])([50.0, 200.0]) == WCS(; base...)([50.0, 200.0])
        @test @test_logs((:warn, r"CPDIS1 is \"Cubic-spline\", a distortion function that is not implemented yet, so it is not used\."),
            WCS(; base..., distortions = [(:prior, 1) => (code = "Cubic-spline", parameters = ["NAXES" => 1])]))([50.0, 200.0]) == WCS(; base...)([50.0, 200.0])
        #  the parameters, the arrays, and the keys that are not valid
        @test_throws ArgumentError("DP1 has NAXES of 1.5, which must be a non-negative integer (Paper IV, Table 3).") WCS(; base..., distortions = [(:prior, 1) => (code = "Polynomial", parameters = ["NAXES" => 1.5])])
        @test_throws ArgumentError("DQ2 has the axes 1, 1 of its independent variables, which must be different axes of the 2 axes of the WCS (Paper IV, Sect. 2.5.1).") WCS(; base...,
            distortions = [(:sequent, 2) => (code = "Polynomial", parameters = ["NAXES" => 2, "AXIS.1" => 1, "AXIS.2" => 1])])
        @test_throws ArgumentError("DP1 has the axes 3 of its independent variables, which must be different axes of the 2 axes of the WCS (Paper IV, Sect. 2.5.1).") WCS(; base...,
            distortions = [(:prior, 1) => (code = "Polynomial", parameters = ["NAXES" => 1, "AXIS.1" => 3])])
        @test_throws ArgumentError("CPDIS1 is \"Lookup\", whose distortion array is in an image extension of another HDU of the file, which is not given.") WCS(; base...,
            distortions = [(:prior, 1) => (code = "Lookup", parameters = ["NAXES" => 2])])
        lookup1 = [(:prior, 1) => (code = "Lookup", parameters = ["NAXES" => 2])]
        @test_throws ArgumentError("The file has no image extension with the EXTNAME \"WCSDVARR\" and the EXTVER 3, which CPDIS1 needs (Paper IV, Sect. 3.4).") WCS(; base...,
            distortions = [(:prior, 1) => (code = "Lookup", parameters = ["NAXES" => 2, "EXTVER" => 3])], tables = [extension1])
        @test_throws ArgumentError("The file has more than one image extension with the EXTNAME \"WCSDVARR\" and the EXTVER 1, which CPDIS1 needs (Paper IV, Sect. 3.4).") WCS(; base...,
            distortions = lookup1, tables = [extension1, extension1])
        @test_throws ArgumentError("The distortion array of CPDIS1 has 2 axes, but DP1 has NAXES of 1 (Paper IV, Sect. 3.4).") WCS(; base...,
            distortions = [(:prior, 1) => (code = "Lookup", parameters = ["NAXES" => 1])], tables = [extension1])
        zero = @test_logs (:warn, r"CDELT1 must not be zero") array(1, (x, y) -> x; cdelt = 0.0)
        @test_throws ArgumentError("The distortion array of CPDIS1 has CDELT of 0, which must not be (Paper IV, Sect. 3.4).") WCS(; base..., distortions = lookup1, tables = [zero])
        @test_throws ArgumentError("The keys of the distortions of a WCS are (:prior, j) or (:sequent, i), for the axis j or i, but a key is (:before, 1).") WCS(; base..., distortions = [(:before, 1) => (code = "Polynomial",)])
        @test_throws ArgumentError WCS(; base..., distortions = [(:prior, 1) => "Polynomial"])
        #  the keywords that are not valid are not used, and a distortion that has no code is not used
        @test_logs (:warn, r"DP1 must be a record-valued keyword, 'field-specifier: float' \(Paper IV, Sect. 2.4.2\), but its value is \"NAXES 2\"\. It is not used\.") (:warn,
            r"CQERR1 must not be negative \(Paper IV, Sect. 2.5.3\), but its value is -1\.0\.") (:warn, r"has the CPERR or DP1 keywords of a distortion, but not CPDIS1") (:warn,
            r"has the CQERR or DQ2 keywords of a distortion, but not CQDIS2") HDU(Image, ones(Float32, 2, 2), cards("CTYPE1" => "RA---TAN", "CTYPE2" => "DEC--TAN", "DP1" => "NAXES 2", "CQDIS1" => "Polynomial",
            "CQERR1" => -1.0, "CPERR1" => 0.5, "DQ2" => "NAXES: 2"))
    end

    @testset "time" begin
        #  the cube of Example 1 of Paper VII (Table 6), whose third axis is the time in UTC, and the alternative description of it in TT
        keywords = ["TIMESYS" => "UTC", "TREFPOS" => "TOPOCENT", "MJDREF" => 54746.0, "OBSGEO-B" => -24.6157, "OBSGEO-L" => -70.3976, "OBSGEO-H" => 2530.0, "XPOSURE" => 1.0011,
            "CTYPE1" => "DEC--ZPN", "CTYPE2" => "RA---ZPN", "CRPIX1" => -448.2, "CRPIX2" => 2956.6, "CRVAL1" => 14.8289418840003, "CRVAL2" => 2.01824372640628, "CDELT1" => -9.48575432499806e-5,
            "CDELT2" => 9.48683176211164e-5, "PV1_1" => 1.0, "PV1_3" => 42.0, "CTYPE3" => "UTC", "CUNIT3" => "s", "CRPIX3" => 1.0, "CRVAL3" => 2375.341, "CDELT3" => 13.3629, "CSYER3" => 0.01,
            "CRDER3" => 0.0819, "CTYPE3A" => "TT", "CUNIT3A" => "s", "CRPIX3A" => 1.0, "CRVAL3A" => 2440.525, "CDELT3A" => 13.3629]
        header = cards(keywords...)
        w = WCS(header)
        @test w.time == Dict("TIMESYS" => "UTC", "TREFPOS" => "TOPOCENT", "MJDREF" => 54746.0, "OBSGEO-B" => -24.6157, "OBSGEO-L" => -70.3976, "OBSGEO-H" => 2530.0, "XPOSURE" => 1.0011)
        @test timeaxes(w) == [3] && timeaxes(WCS(header, 'A')) == [3] && timereference(w) == (54746, 0.0)
        #  (the time axis is linear: the elapsed time since the reference time, which is the reference value at the reference pixel)
        @test w([1.0, 1.0, 1.0])[3] == 2375.341 && w([1.0, 1.0, 12.0])[3] ≈ 2375.341 + 11 * 13.3629 && WCS(header, 'A')([1.0, 1.0, 3.0])[3] ≈ 2440.525 + 2 * 13.3629

        #  the MJD of a date is that of the proleptic Gregorian calendar (Sect. 9.1.1)
        @test FITSFiles.datetomjd.(["-99999-01-01", "-05001-03-01", "-04713-11-24T12:00:00", "+12000-12-31"]) == [-37202825, -2505459, -2400000.5, 3704334]

        #  the time keywords have the precedence of Sect. 9.2.2: MJDREF, JDREF, DATEREF, the single value, and the integer and fractional parts, and 0.0
        reference(pairs...) = timereference(WCS(; ctype = ["TIME"], time = pairs))
        @test reference() == (0, 0.0) && reference("MJDREF" => 54746.25) == (54746, 0.25) && reference("MJDREFI" => 54746, "MJDREFF" => 0.25) == (54746, 0.25)
        @test reference("MJDREF" => 1.5, "MJDREFI" => 54746, "MJDREFF" => 0.25) == (54746, 0.25) && reference("MJDREF" => 1.5, "MJDREFI" => 54746) == (1, 0.5) && reference("MJDREFI" => 54746) == (54746, 0.0) && reference("MJDREFF" => 0.5) == (0, 0.5)
        @test reference("JDREF" => 2454746.75)[1] == 54746 && reference("JDREF" => 2454746.75)[2] ≈ 0.25 && reference("JDREFI" => 2454746, "JDREFF" => 0.75)[2] ≈ 0.25
        @test reference("JDREF" => 2454746.75, "MJDREF" => 3.0, "DATEREF" => "2010-01-01") == (3, 0.0) && reference("JDREF" => 2400001.5, "DATEREF" => "2010-01-01") == (1, 0.0)
        @test reference("JDREF" => 1.5, "JDREFI" => 2454746, "JDREFF" => 0.75) == (54746, 0.25)
#  the parts are not added into one number, so a fraction keeps its precision
@test reference("MJDREFI" => 54746, "MJDREFF" => 1e-12) == (54746, 1e-12) && reference("JDREFI" => 2454746, "JDREFF" => 0.5 + 2^-40) == (54746, 2^-40)
@test reference("DATEREF" => "2012-04-30T12:00:00") == (56047, 0.5) && reference("DATEREF" => "not a date") == (0, 0.0)

        #  the keywords are written with the cards, in the order of the standard, and the phase axis has its zero point and period
        generated = FITSFiles.wcscards(WCS(; ctype = ["PHASE", "UTC"], cunit = ["deg", "s"], time = ["TIMESYS" => "TT", "TIMEUNIT" => "d", "MJDREFI" => 55197, "MJDREFF" => 0.5, "TREFPOS" => "BARYCENTER", "TSTART" => 1.5],
            phase = [(:period, 1) => 0.5, (:zero, 1) => 2.0]))
        @test [(card.key, card.value) for card in generated if card.key in ("TIMESYS", "MJDREFI", "MJDREFF", "TREFPOS", "TIMEUNIT", "TSTART", "CZPHS1", "CPERI1")] ==
            [("TIMESYS", "TT"), ("MJDREFI", 55197), ("MJDREFF", 0.5), ("TREFPOS", "BARYCENTER"), ("TIMEUNIT", "d"), ("TSTART", 1.5), ("CZPHS1", 2.0), ("CPERI1", 0.5)]
        phased = HDU(Image, ones(Float32, 4, 4), cards("CTYPE1" => "PHASE", "CTYPE2" => "TT", "CZPHS1" => 2.0, "CPERI1" => 0.5, "TIMESYS" => "TT", "MJDREFI" => 55197, "MJDREFF" => 0.5))
        @test phased.wcs.default.phase == Dict((:zero, 1) => 2.0, (:period, 1) => 0.5) && timeaxes(phased.wcs.default) == [2] && phased.wcs.default.time["MJDREFI"] == 55197.0
        io = IOBuffer()
        write(io, [HDU(Primary), phased])
        seekstart(io)
        @test getfield(fits(io)[2], :cards) == getfield(phased, :cards)
        #  a WCS that is given to an HDU is written with them
        given = HDU(Image, ones(Float32, 4, 4); wcs = WCS(; ctype = ["PHASE", "TT"], time = ["TIMESYS" => "TT"], phase = [(:zero, 1) => 2.0]))
        io = IOBuffer()
        write(io, [HDU(Primary), given])
        seekstart(io)
        read = fits(io)[2].wcs.default
        @test read.time == Dict("TIMESYS" => "TT") && read.phase == Dict((:zero, 1) => 2.0)

        #  the time scales of Table 30, with a realization, and TIME, are time axes, and the others are not
        @test timeaxes(WCS(; ctype = ["TT(TAI)", "time", "FREQ", "UT1", "GPS"])) == [1, 2, 4, 5] && isempty(timeaxes(WCS(; ctype = ["FREQ", "TIMELAG"])))

        #  the keywords that are not valid are read as they are or are not used, with a warning
        @test_logs (:warn, r"has the time axes 1 and 2, but an image has at most one time axis \(Sect\. 9\.8\.2\)") (:warn, r"TIMESYS must be a character string, but its value is 5\. It is not used\.") (:warn, r"MJDREFI must be an integer, but its value is 5\.5\. It is not used\.") (:warn,
            r"TSTART must be a floating-point number, but its value is \"soon\"\. It is not used\.") (:warn, r"TREFPOS must be one of the reference positions of Table 31 of the standard, .* but its value is \"MOON\"\. It is read as it is\.") (:warn,
            r"TIMEUNIT must be one of s, d, a, cy, min, h, yr, ta, or Ba \(Table 34 of the standard\), but its value is \"fortnight\"\.") (:warn, r"TIMEPIXR must be from 0\.0 to 1\.0 \(Sect\. 9\.4\.2\), but its value is 2\.0\.") (:warn,
            r"TIMEOFFS must be used in a table and not in an image") (:warn, r"TIMEDEL must be used in a table") (:warn, r"TIMEPIXR must be used in a table") WCS(cards("TIMESYS" => 5, "MJDREFI" => 5.5, "TSTART" => "soon", "TREFPOS" => "MOON",
            "TIMEUNIT" => "fortnight", "TIMEPIXR" => 2.0, "TIMEOFFS" => 1.0, "TIMEDEL" => 0.1, "CTYPE1" => "UTC", "CTYPE2" => "TT"))
        @test_throws ArgumentError("\"TIMEZONE\" is not a global time keyword of a WCS (Sect. 9): TIMESYS, MJDREF, MJDREFI, MJDREFF, JDREF, JDREFI, JDREFF, DATEREF, TREFPOS, TREFDIR, PLEPHEM, TIMEUNIT, TIMEOFFS, TIMSYER, TIMRDER, TIMEDEL, TIMEPIXR, DATE-BEG, DATE-END, MJD-BEG, MJD-END, TSTART, TSTOP, XPOSURE, TELAPSE, JEPOCH, BEPOCH, OBSGEO-B, OBSGEO-L, OBSGEO-H or OBSORBIT.") WCS(; ctype = ["TIME"], time = ["TIMEZONE" => "UTC"])
        @test_throws ArgumentError("The time keyword TIMESYS of a WCS is a character string, but it is 5.") WCS(; ctype = ["TIME"], time = ["TIMESYS" => 5])
        @test_throws ArgumentError("The time keyword MJDREFI of a WCS is an integer, but it is 5.5.") WCS(; ctype = ["TIME"], time = ["MJDREFI" => 5.5])
        @test_throws ArgumentError("The time keyword TSTART of a WCS is a floating-point number, but it is \"soon\".") WCS(; ctype = ["TIME"], time = ["TSTART" => "soon"])
        @test_throws ArgumentError("The keys of the phase keywords of a WCS are (:zero, i) for CZPHSia and (:period, i) for CPERIia, but a key is (:start, 1).") WCS(; ctype = ["PHASE"], phase = [(:start, 1) => 1.0])
    end

    @testset "time keywords of every header" begin
        primary(pairs...) = HDU(Primary, missing, cards(pairs...))
        image(pairs...) = HDU(Image, ones(Int16, 3), cards(pairs...))
        table(pairs...) = HDU(Table, (a = Float32[1],), cards(pairs...))
        #  (a binary table that is made from data is warned of when it is made, and when it is read again)
        function binary(pairs...)
            buffer = IOBuffer()
            hdu = HDU(Bintable, (a = Float32[1],), cards(pairs...))
            @testthrows ArgumentError r"Use check = false" write(IOBuffer(), [HDU(Primary), hdu])
            Base.CoreLogging.with_logger(() -> write(buffer, [HDU(Primary), hdu]; check = false), Base.CoreLogging.NullLogger())
            seekstart(buffer)
            fits(buffer)
        end

        #  (Sect. 9) each problem is one warning, with or without a WCS
        for (pattern, pairs) in (r"TIMESYS must be a character string" => ["TIMESYS" => 5],
                r"TIMESYS must be a time scale, e\.g\., 'UTC', and not 'TIME' \(Sect\. 9\.2\.1\)" => ["TIMESYS" => "time"],
                r"MJDREF must be a floating-point number" => ["MJDREF" => "soon"],
                r"TSTART must be a floating-point number" => ["TSTART" => "soon"],
                r"MJD-OBS must be a floating-point number" => ["MJD-OBS" => "soon"],
                r"TREFPOS must be one of the reference positions" => ["TREFPOS" => "barycenter"],
                r"TREFDIR must be the names of the longitude and the latitude, separated by a comma \(Sect\. 9\.2\.4\)" => ["TREFDIR" => "RA_OBJ"],
                r"TIMEUNIT must be one of" => ["TIMEUNIT" => "weeks"],
                r"only one set of coordinates is allowed \(Sect\. 9\.2\.3\)" => ["OBSGEO-X" => 1.0, "OBSGEO-B" => 1.0]),
                make in (primary, image, table)
            @test_logs (:warn, pattern) make(pairs...)
        end
        for (pattern, pairs) in (r"TREFPOS must be" => ["TREFPOS" => "MOON"], r"TIMEUNIT must be" => ["TIMEUNIT" => "weeks"])
            @test_logs (:warn, pattern) (:warn, pattern) binary(pairs...)
        end
        for make in (primary, image, table)
            @test_logs make("TIMESYS" => "TT", "MJDREF" => 55197.0, "TREFPOS" => "BARYCENTER", "TREFDIR" => "RA_OBJ, DEC_OBJ", "OBSGEO-X" => 1.0, "TSTART" => missing)
        end

        #  TIMEOFFS, TIMEDEL, and TIMEPIXR are for tables, and TRPOSn and TRDIRn are those of the columns (Sects. 9.2 and 9.4)
        @test_logs table("TIMEOFFS" => 1.0, "TIMEDEL" => 0.1, "TIMEPIXR" => 0.0, "TRPOS1" => "GEOCENTER", "TRDIR1" => "RA,DEC")
        @test_logs (:warn, r"TIMEDEL must be used in a table") primary("TIMEDEL" => 0.1)
        @test_logs (:warn, r"TRPOS1 must be one of the reference positions") table("TRPOS1" => "MOON")
        @test_logs (:warn, r"TRDIR1 must be the names") table("TRDIR1" => "RA")
        @test_logs (:warn, r"TRPOS1 must be a character string") table("TRPOS1" => 5)
        @test_logs (:warn, r"TRPOS1 must be one of") (:warn, r"TRPOS1 must be one of") binary("TRPOS1" => "MOON")

        #  they are warnings when a file is read, and errors when it is written, unless check = false
        for hdus in (() -> [primary("TREFPOS" => "MOON")], () -> [HDU(Primary), table("TREFPOS" => "MOON")])
            made = @test_logs (:warn, r"TREFPOS") hdus()
            @testthrows ArgumentError r"TREFPOS .* Use check = false" write(IOBuffer(), made)
            buffer = IOBuffer()
            write(buffer, made; check = false)
            seekstart(buffer)
            @test_logs (:warn, r"TREFPOS") fits(buffer)
        end
    end

    @testset "TNX and ZPX" begin
        #  the string of the WAT cards of an axis is joined from the cards without anything between them, so a number or a name is divided between them
        chunks(text; width = 61) = [text[i:min(i + width - 1, end)] for i in 1:width:length(text)]
        wat(axis, text; width = 61) = [(axis, k) => chunk for (k, chunk) in enumerate(chunks(text; width))]
        cd = [-7e-5 1e-6; 2e-6 7e-5]
        limits = "-0.3 0.3 -0.2 0.2"
        polynomial(type, kind; xterms = 2) = "$type. 3. 3. $xterms. $limits " * kind
        #  the surfaces are evaluated by the recurrence relations of the registry: x₀ = 1, x₁ = x, and (Chebyshev) x_{k+1} = 2 x x_k - x_{k-1} or (Legendre) (k + 1) x_{k+1} = (2k + 1) x x_k - k x_{k-1}
        function basis(type, x, count)
            values = [1.0, x]
            for k in 1:count - 2
                push!(values, type == 1 ? 2x * values[k + 1] - values[k] : ((2k + 1) * x * values[k + 1] - k * values[k]) / (k + 1))
            end
            values[1:count]
        end
        function surface(type, coefficients, ξ, η; order = 3)
            m = 0
            total = 0.0
            for n in 0:order - 1, i in 0:order - 1
                i + n <= order - 1 || continue
                m += 1
                x, y = type == 3 ? (ξ, η) : ((2ξ - (0.3 + -0.3)) / (0.3 - -0.3), (2η - (0.2 + -0.2)) / (0.2 - -0.2))
                total += coefficients[m] * (type == 3 ? ξ^i * η^n : basis(type, x, order)[i + 1] * basis(type, y, order)[n + 1])
            end
            total
        end
        clng, clat = [1e-4, 2e-3, -1e-3, 5e-4, 3e-3, -2e-3], [-2e-4, 1e-3, 4e-3, -3e-3, 2e-3, 1e-3]
        plain = WCS(; ctype = ["RA---TAN", "DEC--TAN"], crpix = [0.0, 0.0], crval = [310.0, 20.0])
        for (lngtype, lattype) in ((3, 3), (2, 1), (1, 2))
            numbers(c) = join(c, " ")
            w = WCS(; ctype = ["RA---TNX", "DEC--TNX"], crpix = [100.0, 100.0], crval = [310.0, 20.0], cd,
                wat = [wat(0, "system=image"); wat(1, "wtype=tnx axtype=ra lngcor = \"" * polynomial(lngtype, numbers(clng)) * "\""); wat(2, "wtype=tnx axtype=dec latcor = \"" * polynomial(lattype, numbers(clat)) * "\"")])
            for p in ([120.0, 80.0], [100.0, 100.0], [60.0, 130.0])
                ξ, η = cd * (p .- 100.0)
                @test w(p) ≈ plain([ξ + surface(lngtype, clng, ξ, η), η + surface(lattype, clat, ξ, η)]) atol = 1e-9
                @test inverse(w)(w(p)) ≈ p atol = 1e-4
            end
        end

        #  the cross terms are none (the terms that have one power of zero), all of them, or half of them, in the order that has m as the faster index
        @test FITSFiles.watterms(3, 3, 2) == [(0, 0), (1, 0), (2, 0), (0, 1), (1, 1), (0, 2)] && length(FITSFiles.watterms(3, 3, 1)) == 9 && FITSFiles.watterms(3, 2, 0) == [(0, 0), (1, 0), (2, 0), (0, 1)]
        @test length(FITSFiles.watterms(4, 4, 2)) == 10 && length(FITSFiles.watterms(4, 4, 0)) == 7
        #  (the polynomials are expanded in the monomials)
        @test FITSFiles.orthogonalmonomials(1, 4) == [[1.0], [0.0, 1.0], [-1.0, 0.0, 2.0], [0.0, -3.0, 0.0, 4.0]]
        @test FITSFiles.orthogonalmonomials(2, 4) ≈ [[1.0], [0.0, 1.0], [-0.5, 0.0, 1.5], [0.0, -1.5, 0.0, 2.5]]

        #  the ZPX projection is the zenithal polynomial of the coefficients projp0 to projp5, which are the parameters PVi_m (Paper II), and a name is divided between the cards
        projp = "projp0=0. projp1=1. projp2=0. projp3=337.74 projp4=0. projp5=632052."
        zlat = "wtype=zpx axtype=dec " * projp * " latcor = \"" * polynomial(3, join(clat, " ")) * "\""
        zlng = "wtype=zpx axtype=ra " * projp * " lngcor = \"" * polynomial(3, join(clng, " ")) * "\""
        @test join(last.(wat(2, zlat; width = 68))) == zlat && any(i -> zlat[i] != ' ' && zlat[i + 1] != ' ', 68:68:length(zlat) - 1)
        zpx = WCS(; ctype = ["RA---ZPX", "DEC--ZPX"], crpix = [100.0, 100.0], crval = [320.0, 36.0], cd = [-5e-5 1e-7; 2e-7 5e-5], wat = [wat(1, zlng; width = 68); wat(2, zlat; width = 68)])
        zpn = WCS(; ctype = ["RA---ZPN", "DEC--ZPN"], crpix = [0.0, 0.0], crval = [320.0, 36.0], pv = [(2, 0) => 0.0, (2, 1) => 1.0, (2, 2) => 0.0, (2, 3) => 337.74, (2, 4) => 0.0, (2, 5) => 632052.0])
        for p in ([120.0, 80.0], [60.0, 130.0])
            ξ, η = [-5e-5 1e-7; 2e-7 5e-5] * (p .- 100.0)
            @test zpx(p) ≈ zpn([ξ + surface(3, clng, ξ, η), η + surface(3, clat, ξ, η)]) atol = 1e-9
            @test inverse(zpx)(zpx(p)) ≈ p atol = 1e-4
        end

        #  a projp that is not a number is an error, and a card of the WAT convention that is not a string is not used
        bad = replace(zlat, "projp1=1." => "projp1=abc")
        @test_throws ArgumentError("projp1 of WAT2 is \"abc\", which must be a number.") WCS(; ctype = ["RA---ZPX", "DEC--ZPX"], crpix = [100.0, 100.0], crval = [320.0, 36.0], cd = [-5e-5 1e-7; 2e-7 5e-5],
            wat = [wat(1, zlng; width = 68); wat(2, bad; width = 68)])
        @test_logs (:warn, r"WAT1_001 must be a character string \(WAT convention\), but its value is 5\. It is not used\.") WCS(cards("CTYPE1" => "RA---TAN", "CTYPE2" => "DEC--TAN", "WAT1_001" => 5))

        #  the cards are read as they are, and written with them; the lines of the string are not stripped
        wats = [wat(1, "wtype=tnx axtype=ra lngcor = \"" * polynomial(2, join(clng, " ")) * "\""); wat(2, "wtype=tnx axtype=dec latcor = \"" * polynomial(2, join(clat, " ")) * "\"")]
        header = [cards("CTYPE1" => "RA---TNX", "CTYPE2" => "DEC--TNX", "CRPIX1" => 100.0, "CRPIX2" => 100.0, "CRVAL1" => 310.0, "CRVAL2" => 20.0, "CD1_1" => -7e-5, "CD1_2" => 1e-6, "CD2_1" => 2e-6,
            "CD2_2" => 7e-5, "WAT0_001" => "system=image"); [Card("WAT$(axis)_$(lpad(k, 3, '0'))", chunk) for ((axis, k), chunk) in wats]]
        hdu = HDU(Image, ones(Float32, 4, 4), header)
        @test hdu.wcs.default.wat == Dict(Dict(wats)..., (0, 1) => "system=image")
        tnx = WCS(; ctype = ["RA---TNX", "DEC--TNX"], crpix = [100.0, 100.0], crval = [310.0, 20.0], cd, wat = wats)
        @test hdu.wcs.default([120.0, 80.0]) ≈ tnx([120.0, 80.0])
        io = IOBuffer()
        write(io, [HDU(Primary), hdu])
        seekstart(io)
        @test getfield(fits(io)[2], :cards) == getfield(hdu, :cards)
        @test [card.key for card in FITSFiles.wcscards(tnx) if startswith(card.key, "WAT")] == ["WAT$(axis)_$(lpad(k, 3, '0'))" for ((axis, k), _) in sort(wats)]
        #  a WCS that is given to an HDU replaces the cards of the string
        replaced = HDU(Image, ones(Float32, 4, 4), header; wcs = WCS(; ctype = ["RA---TNX", "DEC--TNX"], crpix = [100.0, 100.0], crval = [310.0, 20.0], cd, wat = [(1, 1) => "wtype=tnx lngcor = \"3. 2. 2. 0. -1 1 -1 1 0 1e-3 2e-3\""]))
        io = IOBuffer()
        write(io, [HDU(Primary), replaced])
        seekstart(io)
        @test fits(io)[2].wcs.default.wat == Dict((1, 1) => "wtype=tnx lngcor = \"3. 2. 2. 0. -1 1 -1 1 0 1e-3 2e-3\"")

        #  an axis that has no surface is not corrected, and a header that has no string is a tangent plane or a zenithal polynomial
        no = WCS(; ctype = ["RA---TNX", "DEC--TNX"], crpix = [100.0, 100.0], crval = [310.0, 20.0], cd)
        @test no([120.0, 80.0]) ≈ plain(cd * ([120.0, 80.0] .- 100.0)) atol = 1e-9
        onlylat = WCS(; ctype = ["RA---TNX", "DEC--TNX"], crpix = [100.0, 100.0], crval = [310.0, 20.0], cd, wat = wat(2, "latcor = \"3. 2. 2. 0. -1 1 -1 1 0.0 0.0 1e-3\""))
        ξ, η = cd * ([120.0, 80.0] .- 100.0)
        @test onlylat([120.0, 80.0]) ≈ plain([ξ, η + 1e-3 * η]) atol = 1e-9

        #  the strings, the surfaces, and the projection coefficients that are not valid are errors
        tnxwat(text) = WCS(; ctype = ["RA---TNX", "DEC--TNX"], cd, wat = wat(1, text))
        @test_throws ArgumentError("The lngcor of WAT1 has 3 numbers, but a surface has at least the type, the orders, the cross terms, and the limits.") tnxwat("lngcor = \"3. 2. 2\"")
        @test_throws ArgumentError("The lngcor of WAT1 has the type, orders, and cross terms 3.5, 2.0, 2.0, 0.0, which must be integers.") tnxwat("lngcor = \"3.5 2. 2. 0. -1 1 -1 1 0 1 1\"")
        @test_throws ArgumentError("The lngcor of WAT1 has the type 4, the orders 2 and 2, and the cross terms 0, but the type is 1, 2, or 3, the orders are 1 or more, and the cross terms are 0, 1, or 2.") tnxwat(
            "lngcor = \"4. 2. 2. 0. -1 1 -1 1 0 1 1\"")
        @test_throws ArgumentError("The lngcor of WAT1 has 2 coefficients, but its orders 2 and 2 and cross terms 0 have 3.") tnxwat("lngcor = \"3. 2. 2. 0. -1 1 -1 1 0 1\"")
        @test_throws ArgumentError("The lngcor of WAT1 has the same minimum and maximum limit, which normalize the variables.") tnxwat("lngcor = \"2. 2. 2. 0. 1 1 -1 1 0 1 1\"")
        @test_throws ArgumentError("projp3 of WAT2 is \"x\", which must be a number.") WCS(; ctype = ["RA---ZPX", "DEC--ZPX"], cd, wat = wat(2, "projp3=x"))
        @test_logs (:warn, r"WAT1_001 must be a character string \(WAT convention\), but its value is 5\. It is not used\.") WCS(cards("CTYPE1" => "RA---TNX", "CTYPE2" => "DEC--TNX", "WAT1_001" => 5, "CD1_1" => 1.0, "CD2_2" => 1.0))
    end

    @testset "table columns" begin
        #  the image in a column of a binary table has the keywords of an image with the axis as a prefix and the column as a suffix (Table 2 of Paper I), and the alternative descriptions have
        #  the version code in place of a character of the name
        celestial = Card{<:Any}[Card("WCAX2", 2), Card("1CTYP2", "RA---TAN"), Card("2CTYP2", "DEC--TAN"), Card("1CUNI2", "deg"), Card("2CUNI2", "deg"), Card("1CRPX2", 5.0), Card("2CRPX2", 6.0),
            Card("1CRVL2", 45.0), Card("2CRVL2", 30.0), Card("1CDLT2", -0.01), Card("2CDLT2", 0.01), Card("12PC2", 0.1), Card("21PC2", -0.1), Card("LONP2", 180.0), Card("WCSN2", "sky"),
            Card("1CNA2", "right ascension"), Card("1CRD2", 0.1), Card("2CSY2", 0.2), Card("OBSGX2", 1.0e6), Card("OBSGY2", 2.0e6), Card("OBSGZ2", 3.0e6), Card("DOBS2", "2020-01-02"),
            Card("1CTY2A", "GLON-CAR"), Card("2CTY2A", "GLAT-CAR"), Card("1CRV2A", 10.0), Card("2CRV2A", 20.0), Card("1CDE2A", -1.0), Card("2CDE2A", 1.0), Card("1CRP2A", 1.0), Card("2CRP2A", 1.0),
            Card("1CUN2A", "deg"), Card("2CUN2A", "deg"), Card("WCSN2A", "galactic")]
        data = (id = Int32[1, 2], image = [ones(Float32, 3, 3), ones(Float32, 3, 3)], x = Float32[1, 2], y = Float32[3, 4])
        table = HDU(Bintable, data, celestial)
        @test keys(table.wcs) == (:image,) && keys(table.wcs.image) == (:default, :A)
        w = table.wcs.image.default
        image = WCS(; ctype = ["RA---TAN", "DEC--TAN"], cunit = ["deg", "deg"], crpix = [5.0, 6.0], crval = [45.0, 30.0], cdelt = [-0.01, 0.01], pc = [1.0 0.1; -0.1 1.0], lonpole = 180.0,
            name = "sky", cname = ["right ascension", ""], crder = [0.1, 0.0], csyer = [0.0, 0.2], obsgeo = (1.0e6, 2.0e6, 3.0e6), dateobs = "2020-01-02", columns = [2])
        @test FITSFiles.keywordsof(w) == FITSFiles.keywordsof(image) && w([3.0, 2.0]) == image([3.0, 2.0]) && w.columns == [2]
        a = table.wcs.image.A
        @test a.ctype == ["GLON-CAR", "GLAT-CAR"] && a.crval == [10.0, 20.0] && a.cdelt == [-1.0, 1.0] && a.name == "galactic" && a.version == 'A' && a([1.0, 1.0]) ≈ [10.0, 20.0]
        #  (the cards are kept as they were read)
        io = IOBuffer()
        write(io, [HDU(Primary), table])
        seekstart(io)
        got = fits(io)[2]
        @test getfield(got, :cards) == getfield(table, :cards) && keys(got.wcs.image) == (:default, :A) && got.wcs.image.default([3.0, 2.0]) == w([3.0, 2.0])
        @test_throws ArgumentError("The WCS of version ' ' that is given to the pixel list of a table has the columns [2], but it has 2 axes, and their columns must be different and in order, as the keyword columns of the WCS (WCS(; columns = [3, 5], ...)).") HDU(Bintable, data; wcs = image)

        #  the matrix, the parameters, and the CD form have the axes as two digits and the column, and the parameters have the number
        zenithal = Card{<:Any}[Card("1CTYP1", "RA---ZPN"), Card("2CTYP1", "DEC--ZPN"), Card("1CRPX1", 1.0), Card("2CRPX1", 1.0), Card("1CRVL1", 10.0), Card("2CRVL1", 20.0), Card("11CD1", -0.01),
            Card("22CD1", 0.01), Card("2V1_1", 1.0), Card("2PV1_3", 0.5), Card("2S1_0", "text"), Card("2PS1_1", "other")]
        zpn = HDU(Bintable, (a = [ones(Float32, 2, 2)],), zenithal).wcs.a.default
        @test zpn.pv == Dict((2, 1) => 1.0, (2, 3) => 0.5) && zpn.ps == Dict((2, 0) => "text", (2, 1) => "other") && zpn.cd == [-0.01 0.0; 0.0 0.01]
        @test zpn([2.0, 3.0]) ≈ WCS(; ctype = ["RA---ZPN", "DEC--ZPN"], crpix = [1.0, 1.0], crval = [10.0, 20.0], cd = [-0.01 0.0; 0.0 0.01], pv = [(2, 1) => 1.0, (2, 3) => 0.5])([2.0, 3.0])

        #  the axes of a pixel list are the columns of the coordinates, whose keywords have the column, and the matrix has the columns, in order
        pixels = Card{<:Any}[Card("TCTYP3", "RA---TAN"), Card("TCTYP5", "DEC--TAN"), Card("TCUNI3", "deg"), Card("TCUNI5", "deg"), Card("TCRPX3", 100.0), Card("TCRPX5", 100.0), Card("TCRVL3", 80.0),
            Card("TCRVL5", -14.0), Card("TCDLT3", -0.001), Card("TCDLT5", 0.001), Card("TPC3_5", 0.1), Card("TP5_3", -0.1), Card("TP3_3", 1.0), Card("TP5_5", 1.0), Card("LONP3", 180.0),
            Card("TWCS3", "plate"), Card("TCTY3A", "GLON-CAR"), Card("TCTY5A", "GLAT-CAR"), Card("TCDE3A", -1.0), Card("TCDE5A", 1.0), Card("TCRV3A", 5.0), Card("TCRV5A", 6.0)]
        list = HDU(Bintable, (a = Float32[1], b = Float32[2], x = Float32[3], c = Float32[4], y = Float32[5]), pixels)
        @test keys(list.wcs) == (:default, :A)
        p = list.wcs.default
        @test p.columns == [3, 5] && p.naxes == 2 && p.ctype == ["RA---TAN", "DEC--TAN"] && p.name == "plate" && p.lonpole == 180.0 && p.pc == [1.0 0.1; -0.1 1.0]
        @test p([100.0, 100.0]) == [80.0, -14.0] && p([101.0, 99.0]) ≈ WCS(; ctype = ["RA---TAN", "DEC--TAN"], crpix = [100.0, 100.0], crval = [80.0, -14.0], cdelt = [-0.001, 0.001], pc = [1.0 0.1; -0.1 1.0],
            lonpole = 180.0)([101.0, 99.0])
        @test list.wcs.A.columns == [3, 5] && list.wcs.A.crval == [5.0, 6.0] && list.wcs.A.cdelt == [-1.0, 1.0]
        #  the name of the description of a pixel list is WCSNna, and TWCSna and WCSna are read too (erratum 3 of Paper I)
        for key in ("WCSN3", "TWCS3", "WCS3")
            @test HDU(Bintable, (a = Float32[1], b = Float32[2], x = Float32[3]), Card{<:Any}[Card("TCTYP3", "FREQ"), Card(key, "named")]).wcs.default.name == "named"
        end
        @test HDU(Bintable, (a = Float32[1], b = Float32[2], x = Float32[3]), Card{<:Any}[Card("TCTYP3", "FREQ"), Card("TCTY3A", "WAVE"), Card("WCSN3A", "alternative")]).wcs.A.name == "alternative"
        #  (the table of ASCII text has them too, and the cd form of the matrix)
        ascii = HDU(Table, (a = Float32[1, 2], b = Float32[3, 4]), Card{<:Any}[Card("TCTYP1", "RA---TAN"), Card("TCTYP2", "DEC--TAN"), Card("TCRPX1", 1.0), Card("TCRPX2", 1.0), Card("TCRVL1", 10.0),
            Card("TCRVL2", 20.0), Card("TCD1_1", -0.01), Card("TCD2_2", 0.01), Card("TV2_1", 1.0), Card("TS2_0", "x")])
        @test ascii.wcs.default.cd == [-0.01 0.0; 0.0 0.01] && ascii.wcs.default.pv == Dict((2, 1) => 1.0) && ascii.wcs.default.ps == Dict((2, 0) => "x") && ascii.wcs.default.columns == [1, 2]

        #  a column that has no name has the number, and a table that has no keywords has no WCS
        @test keys(FITSFiles.makecolumnwcs(Card{<:Any}[Card("1CTYP4", "FREQ")], ())) == (:column4,)
        @test isempty(HDU(Bintable, data).wcs) && isempty(HDU(Table, (a = Float32[1],)).wcs)
        #  the keywords that are shared by the two forms do not make a WCS by themselves
        @test isempty(HDU(Bintable, data, Card{<:Any}[Card("LONP2", 180.0), Card("EQUI3", 2000.0)]).wcs)
        #  a WCS that cannot be made is a warning, and is not used
        @test_logs (:warn, r"The WCS of version ' ' of the pixel list cannot be made: PV2_1 is required by the projection COP") (:warn,
            r"The WCS of version ' ' of the column image cannot be made: PV2_1 is required by the projection COP") HDU(Bintable, data, Card{<:Any}[Card("1CTYP2", "RA---COP"), Card("2CTYP2", "DEC--COP"),
            Card("TCTYP3", "RA---COP"), Card("TCTYP4", "DEC--COP")]).wcs
    end

    @testset "cards of the WCSs of tables" begin
        #  a WCS is given to a table as `hdu.wcs` has it: the WCSs of the pixel list, and those of the image of a column under its name, and the cards, which have the column and the axis
        #  in their names (Table 22 of the standard), are made when the table is written, and read as the WCS has them
        data = (id = Int32[1, 2], image = [ones(Float32, 3, 3), ones(Float32, 3, 3)], x = Float32[1, 2], y = Float32[3, 4])
        shared = (obsgeo = (1.0e6, 2.0e6, 3.0e6), dateobs = "2020-01-02", time = ["TIMESYS" => "TT", "TREFPOS" => "BARYCENTER", "TREFDIR" => "RA,DEC"])
        sky = (ctype = ["RA---TAN", "DEC--TAN"], cunit = ["deg", "deg"], crpix = [5.0, 6.0], crval = [45.0, 30.0], cdelt = [-0.01, 0.01], pc = [1.0 0.1; -0.1 1.0], lonpole = 180.0,
            name = "sky", cname = ["right ascension", ""], crder = [0.1, 0.0], csyer = [0.0, 0.2])
        reread(hdu) = (io = IOBuffer(); write(io, [HDU(Primary), hdu]); seekstart(io); fits(io)[2])
        names(hdu, first) = (keys = [card.key for card in getfield(hdu, :cards)]; keys[findfirst(==(first), keys):end])
        same(a, b) = FITSFiles.keywordsof(a) == FITSFiles.keywordsof(b)
        card(hdu, key) = getfield(hdu, :cards)[key]
        image = WCS(; sky..., shared...)
        galactic = WCS(; version = 'A', ctype = ["GLON-CAR", "GLAT-CAR"], crval = [10.0, 20.0], cdelt = [-1.0, 1.0], crpix = [1.0, 1.0], name = "galactic", shared...)
        table = HDU(Bintable, data; wcs = (; image = (image, galactic)))
        @test keys(table.wcs) == (:image,) && keys(table.wcs.image) == (:default, :A) && table.wcs.image.default.columns == [2] && table.wcs.image.A.columns == [2]
        read = reread(table)
        @test names(read, "WCAX2") == ["WCAX2", "WCSN2", "1CTYP2", "1CUNI2", "1CNA2", "1CRPX2", "1CRVL2", "1CDLT2", "1CRD2", "2CTYP2", "2CUNI2", "2CRPX2", "2CRVL2", "2CDLT2", "2CSY2", "12PC2", "21PC2",
            "LONP2", "OBSGX2", "OBSGY2", "OBSGZ2", "DOBS2", "TIMESYS", "TRPOS2", "TRDIR2", "WCAX2A", "WCSN2A", "1CTY2A", "1CRP2A", "1CRV2A", "1CDE2A", "2CTY2A", "2CRP2A", "2CRV2A", "2CDE2A"]
        @test keys(read.wcs.image) == (:default, :A) && same(read.wcs.image.default, table.wcs.image.default) && same(read.wcs.image.A, table.wcs.image.A) && read.wcs.image.default([3.0, 2.0]) == image([3.0, 2.0])
        @test card(read, "1CNA2") == "right ascension" && card(read, "WCSN2A") == "galactic" && card(read, "TRPOS2") == "BARYCENTER" && card(read, "TRDIR2") == "RA,DEC" && card(read, "12PC2") == 0.1
        #  (a table that was read and is not changed is written as it was read)
        @test getfield(reread(read), :cards) == getfield(read, :cards)
        #  the cards of the version that a WCS replaces are replaced at their place, and the cards of the other versions and the other columns stay
        other = HDU(Bintable, data, Card{<:Any}[Card("1CTYP2", "FREQ"), Card("OTHER", 1), Card("1CRVL2", 1.0e9), Card("1CTY2A", "WAVE"), Card("1CTYP3", "TIME")]; wcs = (; image = WCS(; version = ' ', ctype = ["VELO"],
            crval = [3.0], crpix = [1.0], columns = [2])))
        @test keys(other.wcs) == (:image, :x) && keys(other.wcs.image) == (:default, :A)
        replaced = reread(other)
        @test card(replaced, "1CTYP2") == "VELO" && card(replaced, "1CRVL2") == 3.0 && card(replaced, "OTHER") == 1 && card(replaced, "1CTY2A") == "WAVE" && card(replaced, "1CTYP3") == "TIME" && count(==("1CRVL2"), [c.key for c in getfield(replaced, :cards)]) == 1

        #  the pixel list has the keywords of the columns of its axes, as T and the name for an axis and the matrix, parameter, and the other keywords that have the column of the first axis
        pixels = (version = ' ', columns = [3, 5], ctype = ["RA---TAN", "DEC--TAN"], crpix = [100.0, 100.0], crval = [80.0, -14.0], cdelt = [-0.001, 0.001], pc = [1.0 0.1; -0.1 1.0],
            lonpole = 180.0, name = "plate", ps = [(1, 0) => "x"], pv = [(2, 1) => 3.0], time = ["TIMESYS" => "UTC"])
        p = WCS(; pixels...)
        pa = WCS(; version = 'A', columns = [3, 5], ctype = ["GLON-CAR", "GLAT-CAR"], cd = [-1.0 0.0; 0.0 1.0], time = ["TIMESYS" => "UTC"])
        columns = (a = Float32[1], b = Float32[2], x = Float32[3], c = Float32[4], y = Float32[5])
        list = HDU(Bintable, columns; wcs = (p, pa))
        @test keys(list.wcs) == (:default, :A) && list.wcs.default === p
        read = reread(list)
        @test names(read, "WCSN3") == ["WCSN3", "TCTYP3", "TCRPX3", "TCRVL3", "TCDLT3", "TCTYP5", "TCRPX5", "TCRVL5", "TCDLT5", "TP3_5", "TP5_3", "TV5_1", "TS3_0", "LONP3", "TIMESYS", "TCTY3A", "TCRP3A",
            "TCRV3A", "TCTY5A", "TCRP5A", "TCRV5A", "TC3_3A", "TC5_5A"]
        @test same(read.wcs.default, p) && same(read.wcs.A, pa) && read.wcs.default([101.0, 99.0]) == p([101.0, 99.0]) && card(read, "TS3_0") == "x" && card(read, "TV5_1") == 3.0
        @test getfield(reread(read), :cards) == getfield(read, :cards)
        #  (the same WCSs are given as a vector or a NamedTuple, and to a table of ASCII text, which has no images in its columns)
        @test same(HDU(Bintable, columns; wcs = [p, pa]).wcs.A, pa) && same(HDU(Bintable, columns; wcs = (default = p, A = pa)).wcs.default, p) && same(reread(HDU(Bintable, columns; wcs = p)).wcs.default, p)
        ascii = reread(HDU(Table, (a = Float32[1, 2], b = Float32[3, 4]); wcs = WCS(; version = ' ', columns = [1, 2], ctype = ["RA---TAN", "DEC--TAN"], crpix = [1.0, 1.0], crval = [10.0, 20.0], cdelt = [-0.01, 0.01])))
        @test names(ascii, "TCTYP1") == ["TCTYP1", "TCRPX1", "TCRVL1", "TCDLT1", "TCTYP2", "TCRPX2", "TCRVL2", "TCDLT2"] && ascii.wcs.default.columns == [1, 2] && ascii.wcs.default([1.0, 1.0]) ≈ [10.0, 20.0]
        @test_throws ArgumentError("The WCS of the image of the column image is given to a table of ASCII text, which has no images in its columns.") HDU(Table, (a = Float32[1, 2], image = Float32[3, 4]); wcs = (; image = image))
        #  (the name of a column that has no name is `column` and its number)
        @test keys(HDU(Bintable, (a = [ones(Float32, 2, 2)],); wcs = (; column1 = WCS(; ctype = ["FREQ"]))).wcs) in ((:column1,), (:a,))

        #  the key of a keyword in a form, and the keyword that a key is, which are inverse: the image, the image of a column, and the pixel list, with the axes, the parameters, and the
        #  version (Table 22 of the standard)
        image, bintable, list = FITSFiles.ImageForm(), FITSFiles.BintableForm(2), FITSFiles.PixelListForm([3, 5])
        for (name, i, j, version, keys) in (("CTYPE", 1, 0, ' ', ("CTYPE1", "1CTYP2", "TCTYP3")), ("CTYPE", 2, 0, 'A', ("CTYPE2A", "2CTY2A", "TCTY5A")), ("CNAME", 2, 0, ' ', ("CNAME2", "2CNA2", "TCNA5")),
            ("CRPIX", 1, 0, 'B', ("CRPIX1B", "1CRP2B", "TCRP3B")), ("CDELT", 2, 0, ' ', ("CDELT2", "2CDLT2", "TCDLT5")), ("CZPHS", 1, 0, ' ', ("CZPHS1", "1CZPH2", "TCZPH3")),
            ("CPERI", 1, 0, 'A', ("CPERI1A", "1CPR2A", "TCPR3A")), ("PC", 1, 2, ' ', ("PC1_2", "12PC2", "TP3_5")), ("CD", 2, 1, 'A', ("CD2_1A", "21CD2A", "TC5_3A")),
            ("PV", 2, 3, ' ', ("PV2_3", "2V2_3", "TV5_3")), ("PS", 1, 0, 'A', ("PS1_0A", "1S2_0A", "TS3_0A")), ("LONPOLE", 0, 0, ' ', ("LONPOLE", "LONP2", "LONP3")),
            ("RESTFRQ", 0, 0, 'A', ("RESTFRQA", "RFRQ2A", "RFRQ3A")), ("WCSNAME", 0, 0, 'B', ("WCSNAMEB", "WCSN2B", "WCSN3B")))
            for (form, expected) in zip((image, bintable, list), keys)
                @test FITSFiles.key(form, name, i, j, version) == expected
                card = parse(form, expected)
                @test (card.name, card.i, card.j, card.version) == (name, i, j, version)
            end
        end
        #  (the keywords that have no version code are the same in an image, and have the column in a table, and a pixel list has no WCSAXES)
        @test [FITSFiles.key(form, "OBSGEO-X", 0, 0, ' ') for form in (image, bintable, list)] == ["OBSGEO-X", "OBSGX2", "OBSGX3"]
        @test [FITSFiles.key(form, "TREFPOS", 0, 0, ' ') for form in (image, bintable, list)] == ["TREFPOS", "TRPOS2", "TRPOS3"] && FITSFiles.key(FITSFiles.PixelListForm([3, 5], 5), "TREFDIR", 0, 0, ' ') == "TRDIR5"
        @test FITSFiles.key(image, "WCSAXES", 0, 0, 'A') == "WCSAXESA" && FITSFiles.key(bintable, "WCSAXES", 0, 0, 'A') == "WCAX2A" && isnothing(FITSFiles.key(list, "WCSAXES", 0, 0, 'A'))
        @test FITSFiles.key(image, "A_2_0", 0, 0, ' ') == "A_2_0" && FITSFiles.key(image, "TIMESYS", 0, 0, ' ') == "TIMESYS" && FITSFiles.key(bintable, "TIMESYS", 0, 0, ' ') == "TIMESYS"
        @test_throws ArgumentError FITSFiles.key(bintable, "A_2_0", 0, 0, ' ')
        #  (the column of the keyword is in the card, and a key that is not a keyword of the form is nothing, as are the keys of the other forms)
        @test parse(bintable, "1CTYP7").column == 7 && parse(bintable, "LONP4").column == 4 && parse(FITSFiles.PixelListForm(), "TCTYP7").i == 7 && parse(list, "TCTYP5").i == 2 && parse(list, "TP3_5").j == 2
        @test all(isnothing, parse(form, key) for (form, key) in ((image, "NAXIS1"), (image, "1CTYP2"), (bintable, "CTYPE1"), (bintable, "TTYPE2"), (list, "CTYPE1"), (list, "EXTNAME")))
        @test parse(image, "CROTA2").name == "CROTA" && parse(image, "EPOCH").name == "EPOCH" && parse(image, "CTYPE1", 5).index == 5
        @test_throws ArgumentError("The keyword PV2_12A of the WCS of version 'A' is 2V123_12A in the image of column 123, which has more than eight characters (9): the column number is too long for it.") FITSFiles.key(
            FITSFiles.BintableForm(123), "PV", 2, 12, 'A')

        #  the WCSs that cannot be given, or written, are errors
        @test_throws ArgumentError("The table has no column named \"nothere\" (TTYPEn), which the keyword wcs gives a WCS of its image.") HDU(Bintable, data; wcs = (; nothere = image))
        @test_throws ArgumentError("The WCS of version ' ' that is given as the image of column \"image\" has the columns [3], but its column is 2.") HDU(Bintable, data; wcs = (; image = WCS(; sky..., columns = [3])))
        @test_throws ArgumentError("The WCS of version ' ' that is given to the pixel list of a table has the columns [5, 3], but it has 2 axes, and their columns must be different and in order, as the keyword columns of the WCS (WCS(; columns = [3, 5], ...)).") HDU(Bintable, columns; wcs = WCS(; pixels..., columns = [5, 3]))
        @test_throws ArgumentError HDU(Bintable, columns; wcs = [p, p])
        @test_throws ArgumentError HDU(Bintable, data; wcs = (; image = (image, image)))
        @test_throws ArgumentError HDU(Bintable, data; wcs = 5)
        @test_throws ArgumentError("The WCS of version ' ' has the SIP, WAT, or Paper IV distortions, which have no keywords in a table (Table 22 of the standard).") wcscards(WCS(; ctype = ["RA---TAN-SIP", "DEC--TAN-SIP"], sip = ["A_ORDER" => 2, "B_ORDER" => 2], columns = [2]); form = FITSFiles.BintableForm(2))
        @test_throws ArgumentError write(IOBuffer(), [HDU(Primary), HDU(Bintable, data; wcs = (; image = WCS(; sky..., sip = ["A_ORDER" => 2])))])
        @test_throws ArgumentError("The keyword PV2_12A of the WCS of version 'A' is 2V123_12A in the image of column 123, which has more than eight characters (9): the column number is too long for it.") wcscards(
            WCS(; version = 'A', ctype = ["RA---TAN", "DEC--TAN"], pv = [(2, 12) => 1.0], columns = [123]); form = FITSFiles.BintableForm(123))
        #  (the global keywords of the time have one value in a table)
        two = (id = Int32[1], a = [ones(Float32, 2, 2)], b = [ones(Float32, 2, 2)])
        @test_throws ArgumentError("The WCSs of the header have the global keyword TIMESYS with the values \"TT\" and \"TAI\", but it has one value.") write(IOBuffer(), [HDU(Primary),
            HDU(Bintable, two; wcs = (; a = WCS(; ctype = ["TT"], time = ["TIMESYS" => "TT"]), b = WCS(; ctype = ["TAI"], time = ["TIMESYS" => "TAI"])))])
    end

    @testset "table lookup axes of tables" begin
        #  the -TAB axis of the image in the cell of a column, or of a pixel list, has its coordinates in the binary table of another HDU, as for an image (Sect. 6.1.3), and the WCS is made
        #  when all of the HDUs of the file are read, whatever their order
        lookup = HDU(Bintable, (WAVELENGTH = [reshape([4000.0, 4010.0, 4025.0, 4045.0], 1, :)], INDEX = [[1.0, 2.0, 4.0, 5.0]]), Card{<:Any}[Card("EXTNAME", "WCS-TAB")])
        #  (a table alone does not have the lookup, which is a warning that the file does not have)
        spectra, list = FITSFiles.Logging.with_logger(FITSFiles.Logging.NullLogger()) do
            HDU(Bintable, (id = Int32[1, 2], spec = [ones(Float32, 4), ones(Float32, 4)]), Card{<:Any}[Card("1CTYP2", "WAVE-TAB"), Card("1CUNI2", "Angstrom"), Card("1S2_0", "WCS-TAB"),
                Card("1S2_1", "WAVELENGTH")]), HDU(Bintable, (a = Float32[1, 2], b = Float32[3, 4], x = Float32[5, 6]), Card{<:Any}[Card("TCTYP3", "WAVE-TAB"), Card("TS3_0", "WCS-TAB"),
                Card("TS3_1", "WAVELENGTH"), Card("TS3_2", "INDEX")])
        end
        for hdus in ([HDU(Primary), spectra, list, lookup], [HDU(Primary), lookup, spectra, list])
            io = IOBuffer()
            write(io, hdus)
            seekstart(io)
            got = fits(io)
            spec = got[findfirst(h -> haskey(getfield(h, :cards), "1CTYP2"), got)]
            pixels = got[findfirst(h -> haskey(getfield(h, :cards), "TCTYP3"), got)]
            @test keys(spec.wcs) == (:spec,) && spec.wcs.spec.default([2.5]) ≈ [4017.5] && FITSFiles.inverse(spec.wcs.spec.default)([4017.5]) ≈ [2.5] && spec.wcs.spec.default.columns == [2]
            @test keys(pixels.wcs) == (:default,) && pixels.wcs.default([1.0]) ≈ [4000.0] && pixels.wcs.default([3.0]) ≈ [4017.5] && pixels.wcs.default([4.0]) ≈ [4025.0] && pixels.wcs.default.columns == [3]
            #  (and the file is written as it is)
            io2 = IOBuffer()
            write(io2, got)
            seekstart(io2)
            @test take!(io2) == take!(io)
        end
        #  the table alone does not have the lookup, and the table of a file that has no such table does not have it, which is a warning
        @test_logs (:warn, r"The WCS of version ' ' of the column spec cannot be made: CTYPE1 is \"WAVE-TAB\", whose coordinates are in a binary table of another HDU of the file, which is not given") HDU(Bintable,
            (id = Int32[1], spec = [ones(Float32, 4)]), Card{<:Any}[Card("1CTYP2", "WAVE-TAB"), Card("1S2_0", "WCS-TAB"), Card("1S2_1", "WAVELENGTH")])
        io = IOBuffer()
        write(io, [HDU(Primary), spectra])
        seekstart(io)
        @test_logs (:warn, r"The WCS of version ' ' of the column spec cannot be made: The file has no binary table with the EXTNAME \"WCS-TAB\"") @test isempty(fits(io)[2].wcs)
        #  the WCS that is given to a table has the table of the lookup, and has its cards written
        w = WCS(; ctype = ["WAVE-TAB"], cunit = ["Angstrom"], ps = [(1, 0) => "WCS-TAB", (1, 1) => "WAVELENGTH"], tables = lookup, columns = [2])
        given = HDU(Bintable, (id = Int32[1, 2], spec = [ones(Float32, 4), ones(Float32, 4)]); wcs = (; spec = w))
        @test given.wcs.spec.default([2.5]) ≈ [4017.5]
        io = IOBuffer()
        write(io, [HDU(Primary), given, lookup])
        seekstart(io)
        @test fits(io)[2].wcs.spec.default([2.5]) ≈ [4017.5]
    end

    @testset "cross references of table columns" begin
        #  an image in one column may refer to the coordinate system of an image in another column of the same row (Paper I, Sect. 3.5): WCSTna is the target, WCSXna the reference, and the
        #  coordinate system is the one that the other column has, as the version and the column of the reference
        data = (id = Int32[1, 2], spec = [ones(Float32, 4), ones(Float32, 4)], sky = [ones(Float32, 4), ones(Float32, 4)], noise = [ones(Float32, 4), ones(Float32, 4)])
        target = Card{<:Any}[Card("1CTYP2", "FREQ"), Card("1CRPX2", 1.0), Card("1CRVL2", 1.0e9), Card("1CDLT2", 1.0e6), Card("1CUNI2", "Hz"), Card("1CTY2B", "WAVE"), Card("1CRV2B", 0.3),
            Card("1CDE2B", 1.0e-3), Card("WCST2", "XREF1"), Card("WCST2B", "XREF2"), Card("WCSX3", "XREF1"), Card("WCSX4A", "XREF2")]
        reread(hdu) = (io = IOBuffer(); write(io, [HDU(Primary), hdu]); seekstart(io); fits(io)[2])
        table = HDU(Bintable, data, target)
        @test keys(table.wcs) == (:spec, :sky, :noise) && keys(table.wcs.spec) == (:default, :B) && keys(table.wcs.sky) == (:default,) && keys(table.wcs.noise) == (:A,)
        spec, sky, noise = table.wcs.spec.default, table.wcs.sky.default, table.wcs.noise.A
        #  (the WCS of the reference has the version and the column of the reference, and the keywords and transformation of the target)
        @test sky.ctype == ["FREQ"] && sky.cunit == ["Hz"] && sky.columns == [3] && sky.version == ' ' && sky([2.0]) == spec([2.0]) && sky([2.0]) ≈ [1.001e9]
        @test noise.ctype == ["WAVE"] && noise.version == 'A' && noise.columns == [4] && noise([2.0]) == table.wcs.spec.B([2.0]) && table.wcs.spec.B.columns == [2]
        #  the target keeps its label, and the cards are written as they are read, with the reference and not the keywords of the target
        got = reread(table)
        @test getfield(got, :cards) == getfield(table, :cards) && keys(got.wcs.sky) == (:default,) && got.wcs.sky.default([2.0]) == sky([2.0])
        @test !haskey(getfield(got, :cards), "1CTYP3") && getfield(got, :cards)["WCSX3"] == "XREF1"
        #  a WCS that is given to the column of a reference replaces it, and has its own cards, so the reference is not written, and the target keeps its label
        own = reread(HDU(Bintable, data, target; wcs = (; sky = WCS(; ctype = ["TIME"], crpix = [1.0], columns = [3]))))
        @test getfield(own, :cards)["1CTYP3"] == "TIME" && !haskey(getfield(own, :cards), "WCSX3") && getfield(own, :cards)["WCST2"] == "XREF1" && own.wcs.sky.default.ctype == ["TIME"]
        #  the target that is changed has the label too
        changed = reread(HDU(Bintable, data, target; wcs = (; spec = WCS(; ctype = ["VELO"], crpix = [1.0], columns = [2]))))
        @test getfield(changed, :cards)["1CTYP2"] == "VELO" && getfield(changed, :cards)["WCST2"] == "XREF1" && getfield(changed, :cards)["WCST2B"] == "XREF2"

        #  the references that cannot be followed are warnings, and the WCS is not used
        problem(cards...) = HDU(Bintable, data, Card{<:Any}[target[1:5]..., cards...])
        @test_logs (:warn, r"The WCS of version ' ' of the column sky cannot be made: WCSX3 is \"NOPE\", but no WCSTna has that value, which names the target coordinate system \(Paper I, Sect\. 3\.5\)") problem(Card("WCST2", "XREF1"), Card("WCSX3", "NOPE"))
        @test_logs (:warn, r"WCSX3 is \"X\", which more than one WCSTna has, but the target coordinate system must be one") problem(Card("WCST2", "X"), Card("WCST4", "X"), Card("WCSX3", "X"))
        @test_logs (:warn, r"WCSX3 refers to itself \(Paper I, Sect\. 3\.5\)") problem(Card("WCST3", "X"), Card("WCSX3", "X"))
        @test_logs (:warn, r"WCSX3 refers to the coordinate system of the column 4, which is itself a cross reference") problem(Card("WCST4", "X"), Card("WCSX4", "Y"), Card("WCST2", "Y"), Card("WCSX3", "X"))
        @test_logs (:warn, r"WCSX3 must be a character string, but its value is 5") problem(Card("WCST2", "X"), Card("WCSX3", 5))
        #  (a reference that has other keywords of its version is read as they are, with a warning)
        @test_logs (:warn, r"WCSX3 must not be combined with the other keywords of its version \(Paper I, Sect\. 3\.5\), which are used") FITSFiles.wcskeywords(Card{<:Any}[Card("1CTYP3", "TIME"), Card("WCST2", "X"),
            Card("WCSX3", "X")], ' '; form = FITSFiles.BintableForm(3))
        @test FITSFiles.parse(FITSFiles.BintableForm(), "WCSX12B").column == 12 && isnothing(parse(FITSFiles.BintableForm(), "WCST12B")) && isnothing(parse(FITSFiles.PixelListForm(), "WCSX3"))
    end

    @testset "keywords that are columns of tables" begin
        #  a keyword of a binary table may be a column that has its value in each row (the Green Bank convention, Appendix L), which has precedence over the keyword of the header: the column
        #  1CRVL2 is the reference value of the images of the column 2 in each row, and the column 2V3_X is the array of the parameters m = 0, 1, ... of the axis 2 of the images of the column 3
        header = Card{<:Any}[Card("1CTYP2", "FREQ"), Card("1CRPX2", 1.0), Card("1CDLT2", 1.0e6), Card("1CRVL2", 5.0), Card("1CTYP4", "FREQ"), Card("1CRPX4", 1.0), Card("1CRVL4", 1.0e9),
            Card("1CDLT4", 1.0e6), Card("1CTYP3", "RA---ZPN"), Card("2CTYP3", "DEC--ZPN"), Card("1CDLT3", -0.01), Card("2CDLT3", 0.01), Card("1CRPX3", 1.0), Card("2CRPX3", 1.0)]
        data = NamedTuple{(:id, :spec, :sky, :flux, Symbol("1CRVL2"), Symbol("2V3_X"), Symbol("DATE-OBS"))}((Int32[1, 2], [ones(Float32, 4) for _ in 1:2], [ones(Float32, 2, 2) for _ in 1:2],
            [ones(Float32, 4) for _ in 1:2], [1.0e9, 2.0e9], [Float32[0, 1, 0.1], Float32[0, 1, 0.2]], ["2020-01-01", "2020-01-02"]))
        table = HDU(Bintable, data, header)
        #  (the version of the keywords that are in each row is not a WCS of the header, which the others are, and the keyword that is a column of the observation does not make one)
        @test :spec ∉ keys(table.wcs) && :sky ∉ keys(table.wcs) && keys(table.wcs) == (:flux,)
        #  the images have the values of their row
        for (row, crval, date, parameter) in ((1, 1.0e9, "2020-01-01", 0.1), (2, 2.0e9, "2020-01-02", 0.2))
            w = WCS(table, :spec, row)
            @test w.crval == [crval] && w.cdelt == [1.0e6] && w.ctype == ["FREQ"] && w.columns == [2] && w([3.0]) ≈ [crval + 2.0e6] && w.dateobs == date
            @test WCS(table, 2, row).crval == [crval] && WCS(table, "spec", row)([1.0]) ≈ [crval]
            z = WCS(table, :sky, row)
            @test z.pv == Dict((2, 0) => 0.0, (2, 1) => 1.0, (2, 2) => Float64(Float32(parameter))) && z.columns == [3]
        end
        #  (the transformation depends on the row, since the parameter does)
        @test WCS(table, :sky, 1)([2.0, 2.0]) != WCS(table, :sky, 2)([2.0, 2.0])
        #  the column that is not a keyword of the header has its value, and the keyword of the header that is not a column keeps its value
        @test WCS(table, :flux, 2).crval == [1.0e9] && WCS(table, :flux, 2).dateobs == "2020-01-02"
        #  the rows and the columns that the table does not have are errors
        @test_throws ArgumentError("The row 3 is not one of the 2 rows of the table.") WCS(table, :spec, 3)
        @test_throws ArgumentError("The row 0 is not one of the 2 rows of the table.") WCS(table, :spec, 0)
        @test_throws ArgumentError("The table has no column named \"nothere\" (TTYPEn).") WCS(table, :nothere, 1)
        @test_throws ArgumentError("The column 9 is not one of the 7 columns of the table.") WCS(table, 9, 1)
        @test_throws ArgumentError("The WCS of the image in the cell of a row is that of a binary table, and the HDU is a Image.") WCS(HDU(Image, ones(Float32, 2, 2)), 1, 1)
        #  the names of the columns that are keywords
        @test FITSFiles.rowkeyword("1CRVL2") == (2, ' ') && FITSFiles.rowkeyword("1CRV2B") == (2, 'B') && FITSFiles.rowkeyword("2V3_XA") == (3, 'A') && FITSFiles.rowkeyword("2V3_X") == (3, ' ') && isnothing(FITSFiles.rowkeyword("FLUX"))
        @test isnothing(parse(FITSFiles.BintableForm(), "")) && isnothing(parse(FITSFiles.PixelListForm(), "")) && !FITSFiles.wcsrowname("") && isnothing(FITSFiles.rowkeyword(""))
        @test FITSFiles.wcsrowname("DATE-OBS") && FITSFiles.wcsrowname("DOBS3") && FITSFiles.wcsrowname("TIMESYS") && FITSFiles.wcsrowname("TRPOS2") && !FITSFiles.wcsrowname("FLUX")
    end

    @testset "reference frames of spectral coordinates" begin
        c = 299792458.0
        #  the radio velocity of a frequency, for the rest frequency of the line
        ν0 = 1.42040575e9
        radio(ν) = c * (1 - ν / ν0)
        #  the cube of two celestial axes and a frequency at a position, in the frame of the header, whose plane has the frame of the observation
        cube(ra, dec; specsys = "HELIOCEN", ssysobs = specsys, ctype = "FREQ", crval = ν0, cdelt = 1.0e4, date = "2020-06-01T00:00:00", kwargs...) = WCS(; ctype = ["RA---TAN", "DEC--TAN", ctype],
            crpix = [1.0, 1.0, 1.0], crval = [ra, dec, crval], cdelt = [-0.01, 0.01, cdelt], cunit = ["deg", "deg", ""], restfrq = ν0, specsys, ssysobs, dateobs = date, kwargs...)
        galacticcube(l, b; kwargs...) = WCS(; ctype = ["GLON-TAN", "GLAT-TAN", "FREQ"], crpix = [1.0, 1.0, 1.0], crval = [l, b, ν0], cdelt = [-0.01, 0.01, 1.0e4], cunit = ["deg", "deg", ""],
            restfrq = ν0, specsys = "HELIOCEN", ssysobs = "HELIOCEN", dateobs = "2020-06-01T00:00:00", kwargs...)
        #  the radio velocity that the frames of the Sun give toward the apex of the motion of the Sun, the first order change of 20 km/s, 16.55 km/s, 220 km/s and the like, to the second order
        shifted(w, frame, p = [1.0, 1.0, 1.0]) = radio(reframe(w, frame)(p)[3]) - radio(w(p)[3])
        doppler(β) = c * (1 - sqrt((1 - β) / (1 + β)))
        apex = (15 * (18 + 3 / 60 + 50.29 / 3600), 30 + 16.8 / 3600)
        @test shifted(cube(apex...), "LSRK") ≈ 20.0e3 atol = 5.0
        @test shifted(cube(apex...), "BARYCENT") ≈ 0.0 atol = 20.0
        #  (the dynamical local standard of rest is the motion (9, 12, 7) km/s in galactic coordinates, the Galactic center the local standard of rest and 220 km/s, the Local Group 300 km/s toward
        #  l = 90°, b = 0, and the microwave background 368 km/s toward l = 263.85°, b = 48.25° from the barycenter)
        @test shifted(galacticcube(rad2deg(atan(12, 9)), rad2deg(asin(7 / sqrt(274)))), "LSRD") ≈ doppler(sqrt(274) * 1.0e3 / c) atol = 5.0
        @test shifted(galacticcube(90.0, 0.0), "GALACTOC") ≈ doppler(232.0e3 / c) atol = 30.0
        @test shifted(galacticcube(90.0, 0.0), "LOCALGRP") ≈ doppler(300.0e3 / c) atol = 30.0
        @test shifted(galacticcube(263.85, 48.25; specsys = "BARYCENT"), "CMBDIPOL") ≈ doppler(368.0e3 / c) atol = 1.0
        #  (and the other way, which is the inverse, and no change in the direction that the motion is perpendicular to)
        @test shifted(reframe(cube(apex...), "LSRK"), "HELIOCEN") ≈ -shifted(cube(apex...), "LSRK") atol = 1.0e-3
        #  the motion of the Earth is that of the ephemeris: the velocity is the 30.29 km/s of the perihelion in January, and 29.29 km/s of the aphelion in July, and that of the Sun is
        #  within 20 m/s of the barycenter, and the rotation of the Earth at the equator is 465 m/s, and none on the axis
        speed(w, frame) = FITSFiles.framevelocity(frame, w, FITSFiles.framedates(w))
        jan, jul = cube(apex...; date = "2020-01-04T00:00:00"), cube(apex...; date = "2020-07-04T12:00:00")
        @test sqrt(sum(abs2, speed(jan, "GEOCENTR"))) ≈ 30.29e3 atol = 60.0
        @test sqrt(sum(abs2, speed(jul, "GEOCENTR"))) ≈ 29.29e3 atol = 60.0
        @test sqrt(sum(abs2, speed(jan, "HELIOCEN"))) < 20.0
        equator, pole = cube(apex...; specsys = "TOPOCENT", obsgeo = (6378137.0, 0.0, 0.0)), cube(apex...; specsys = "TOPOCENT", obsgeo = (0.0, 0.0, 6356752.0))
        @test sqrt(sum(abs2, speed(equator, "TOPOCENT") - speed(equator, "GEOCENTR"))) ≈ 465.1 atol = 0.1
        @test sqrt(sum(abs2, speed(pole, "TOPOCENT") - speed(pole, "GEOCENTR"))) < 1.0e-6
        @test speed(cube(apex...), "BARYCENT") == zeros(3)

        #  the plane of the image has the frame of the observation, so the coordinate is constant over it in that frame, and varies in another frame: the header gives the reference value in
        #  LSRK at the reference point, the plane is the heliocentric frequency, and the world coordinate in the frame of the plane has no variation
        plane = cube(apex...; specsys = "LSRK", ssysobs = "HELIOCEN")
        sample = [[1.0, 1.0, 3.0], [8.0, 6.0, 3.0], [-4.0, 9.0, 3.0]]
        inplane = [reframe(plane, "HELIOCEN")(p)[3] for p in sample]
        @test inplane[1] == inplane[2] == inplane[3] && inplane[1] != plane(sample[1])[3]
        @test length(unique(reframe(plane, "BARYCENT")(p)[3] for p in sample)) == 3 && length(unique(reframe(cube(apex...), "LSRK")(p)[3] for p in sample)) == 3
        #  (a frame of the plane is that of the keywords at the reference point, and a frame of the header is the same as it, so there is no shift)
        @test reframe(cube(apex...), "HELIOCEN") === cube(apex...) || reframe(plane, "LSRK") === plane
        w = cube(apex...)
        @test reframe(w, "HELIOCEN") === w
        #  the inverse of the reframed WCS is the transformation of the world coordinates in the frame to the pixels
        for frame in ("LSRK", "BARYCENT", "GEOCENTR", "LOCALGRP")
            r = reframe(w, frame)
            @test inverse(r)(r([4.0, 7.0, 2.5])) ≈ [4.0, 7.0, 2.5] && r.specsys == frame && w.specsys == "HELIOCEN" && inverse(inverse(r))([4.0, 7.0, 2.5]) ≈ r([4.0, 7.0, 2.5])
        end

        #  the types of the spectral coordinate: the coordinate is that of the type of the frequency that the Doppler shift gives, through the conversions of Table 1 of Paper III
        h = 6.62607015e-34
        types = ("FREQ" => (S -> S, ν -> ν, 1.4204e9, 1.0e4), "ENER" => (S -> S / h, ν -> h * ν, 9.41e-25, 1.0e-30), "WAVN" => (S -> S * c, ν -> ν / c, 4.7378, 1.0e-3),
            "WAVE" => (S -> c / S, ν -> c / ν, 0.211, 1.0e-6), "VRAD" => (S -> ν0 * (1 - S / c), ν -> c * (1 - ν / ν0), 5.0e3, 100.0), "VOPT" => (S -> c / (c / ν0 * (1 + S / c)), ν -> c * (c / ν / (c / ν0) - 1), 5.0e3, 100.0),
            "ZOPT" => (S -> c / (c / ν0 * (1 + S)), ν -> c / ν / (c / ν0) - 1, 0.0167, 1.0e-4), "VELO" => (S -> ν0 * sqrt((c - S) / (c + S)), ν -> c * (ν0^2 - ν^2) / (ν0^2 + ν^2), 5.0e3, 100.0),
            "BETA" => (S -> ν0 * sqrt((1 - S) / (1 + S)), ν -> (ν0^2 - ν^2) / (ν0^2 + ν^2), 0.0167, 1.0e-4))
        p = [3.0, 5.0, 2.0]
        factor = reframe(cube(apex...), "LSRK")(p)[3] / cube(apex...)(p)[3]
        for (ctype, (toν, fromν, crval, cdelt)) in types
            typed = cube(apex...; ctype, crval, cdelt)
            @test reframe(typed, "LSRK")(p)[3] ≈ fromν(factor * toν(typed(p)[3])) rtol = 1.0e-9
        end
        #  (the air wavelength is that of the vacuum wavelength through the dispersion of the air, so it is the shift of the frequency, and the inverse is the same)
        air = cube(apex...; ctype = "AWAV", crval = 0.2109, cdelt = 1.0e-6)
        @test inverse(reframe(air, "LSRK"))(reframe(air, "LSRK")(p)) ≈ p && reframe(air, "LSRK")(p)[3] > air(p)[3] && air(p)[3] < 0.2111
        #  (the units of the coordinate are those of CUNIT)
        gigahertz = WCS(; ctype = ["RA---TAN", "DEC--TAN", "FREQ"], crpix = [1.0, 1.0, 1.0], crval = [apex..., 1.4204], cdelt = [-0.01, 0.01, 1.0e-5], cunit = ["deg", "deg", "GHz"], specsys = "HELIOCEN", ssysobs = "HELIOCEN",
            dateobs = "2020-06-01T00:00:00")
        @test reframe(gigahertz, "LSRK")(p)[3] ≈ 1.0e-9 * factor * gigahertz(p)[3] * 1.0e9 rtol = 1.0e-9

        #  the frame of the source has the redshift in the frame, which is a factor of the frequency, 1 + z, whatever the position
        source = cube(apex...; specsys = "BARYCENT", zsource = 0.1, ssyssrc = "BARYCENT")
        @test reframe(source, "SOURCE")(p)[3] ≈ 1.1 * source(p)[3] rtol = 1.0e-12
        @test reframe(cube(apex...; specsys = "SOURCE", zsource = 0.1, ssyssrc = "BARYCENT", ssysobs = "BARYCENT"), "BARYCENT")(p)[3] ≈ source(p)[3] / 1.1 rtol = 1.0e-12
        #  the time of the date, in UTC, TAI, or TT, and the MJD-AVG, which has the precedence over the DATE-OBS, give the ephemeris of the time (TAI is 37 s, and TT 69.184 s, from UTC in 2020)
        utc = FITSFiles.framedates(cube(apex...))
        tai = FITSFiles.framedates(cube(apex...; time = ["TIMESYS" => "TAI"]))
        tt = FITSFiles.framedates(cube(apex...; time = ["TIMESYS" => "TT"]))
        @test utc.tt[1] == 2400000.5
        @test (utc.tt[2] - tai.tt[2]) * 86400 ≈ 37.0 atol = 1.0e-3
        @test (utc.tt[2] - tt.tt[2]) * 86400 ≈ 69.184 atol = 1.0e-3
        @test FITSFiles.framedates(cube(apex...; mjdavg = 58000.5)).tt[2] ≈ 58000.5 + 69.184 / 86400 atol = 1.0e-9

        #  the frames, and the keywords, that cannot be used are errors
        @test_throws ArgumentError("The WCS does not have SPECSYS, the reference frame of its spectral coordinate.") reframe(WCS(; ctype = ["RA---TAN", "DEC--TAN", "FREQ"]), "LSRK")
        @test_throws ArgumentError("The reference frame \"FOO\" is not one of the frames that have a velocity: TOPOCENT, GEOCENTR, HELIOCEN, LSRK, LSRD, GALACTOC, LOCALGRP, BARYCENT or CMBDIPOL.") reframe(w, "FOO")
        @test_throws ArgumentError("The velocity of the frames of the Earth and the Sun needs the date of the observation, MJD-AVG, DATE-AVG, MJD-OBS, or DATE-OBS, which the WCS does not have.") reframe(
            WCS(; ctype = ["RA---TAN", "DEC--TAN", "FREQ"], restfrq = ν0, specsys = "HELIOCEN"), "LSRK")
        @test_throws ArgumentError("The velocity of the topocentric frame needs the position of the observatory, OBSGEO-X, OBSGEO-Y, and OBSGEO-Z, which the WCS does not have.") reframe(cube(apex...; specsys = "TOPOCENT"), "BARYCENT")
        @test_throws ArgumentError("The source frame needs the redshift ZSOURCEa and its frame SSYSSRCa, which the WCS does not have.") reframe(w, "SOURCE")
        @test_throws ArgumentError("The date of the observation is in the time scale \"GPS\", but the velocity of the frames needs UTC, TAI, TT, or TDB.") reframe(cube(apex...; time = ["TIMESYS" => "GPS"]), "LSRK")
        @test_throws ArgumentError("The WCS has no spectral axis, whose CTYPE is one of AWAV, BETA, ENER, FREQ, VELO, VOPT, VRAD, WAVE, WAVN or ZOPT.") reframe(WCS(; ctype = ["RA---TAN", "DEC--TAN"], specsys = "HELIOCEN"), "LSRK")
        @test_throws ArgumentError("The WCS has no celestial axes, whose directions give the velocity of the frames.") reframe(WCS(; ctype = ["FREQ"], specsys = "HELIOCEN", dateobs = "2020-06-01"), "LSRK")
        twice = FITSFiles.Logging.with_logger(FITSFiles.Logging.NullLogger()) do
            WCS(; ctype = ["FREQ", "DEC--TAN", "WAVE"], specsys = "HELIOCEN")
        end
        @test_throws ArgumentError("The WCS has the spectral axes 1 and 3, but the frame is that of one of them.") reframe(twice, "LSRK")
        @test_throws ArgumentError("The equatorial coordinates are FK4 of the equinox 1950.0 but they must be ICRS, or FK5 of the equinox 2000, to give the direction of the source.") reframe(cube(apex...; radesys = "FK4"), "LSRK")
        @test_throws ArgumentError("The celestial axes are \"ELON\" and \"ELAT\", but they must be equatorial (RA and DEC) or galactic (GLON and GLAT) to give the direction of the source.") reframe(WCS(;
            ctype = ["ELON-TAN", "ELAT-TAN", "FREQ"], specsys = "HELIOCEN", dateobs = "2020-06-01"), "LSRK")
        @test reframe(cube(apex...; radesys = "FK5", equinox = 2000.0), "LSRK") isa WCS
        #  the keywords of the result are not those of its transformation, so it is not written
        io = IOBuffer()
        @test_throws ArgumentError write(io, [HDU(Primary), HDU(Image, ones(Float32, 2, 2, 2); wcs = reframe(w, "LSRK"))])
        @test_throws ArgumentError wcscards(reframe(w, "LSRK"))
    end

    @testset "time scales of the alternative descriptions" begin
        #  TDB and TCB cannot be combined with the other time scales, and LOCAL is by itself, in the descriptions of an image (Sect. 9.8.2)
        timecards(scales...; timesys = nothing) = vcat(Card{<:Any}[Card("CTYPE1" * strip(string(v)), t) for (v, t) in zip(" ABC", scales)],
            isnothing(timesys) ? Card{<:Any}[] : Card{<:Any}[Card("TIMESYS", timesys)])
        made(scales...; kwds...) = HDU(Image, zeros(Float32, 3), timecards(scales...; kwds...))
        for scales in (("TT", "TDB"), ("UTC", "TCB"), ("TT(TAI)", "TDB"), ("TT", "LOCAL"), ("TDB", "LOCAL"), ("TIME", "TDB"))
            @test_logs (:warn, r"cannot be combined with the others, and LOCAL is by itself, in the alternative descriptions of an image \(Sect\. 9\.8\.2\)") made(scales...)
        end
        #  (TIME has the scale of TIMESYS)
        @test_logs (:warn, r"has the time scale TDB, and that of version 'A' has TT") made("TIME", "TT"; timesys = "TDB")
        @test_logs made("TIME", "TT"; timesys = "UTC")
        #  the others are not in conflict: TDB with TCB or ET, TT with the others, a scale with itself, and LOCAL with LOCAL
        for scales in (("TDB", "TCB"), ("TDB", "ET"), ("TT", "UTC", "TCG"), ("TT", "TT(TAI)"), ("LOCAL", "LOCAL"), ("TT", "ET"))
            @test_logs made(scales...)
        end
        #  it is an error to write them, unless the check is turned off
        hdu = @test_logs (:warn, r"cannot be combined") made("TT", "TDB")
        @testthrows ArgumentError r"cannot be combined with the others" write(IOBuffer(), hdu; check = true)
        @test_logs (:warn, r"cannot be combined") write(IOBuffer(), hdu; check = false)
    end

    @testset "time scales and units of time axes" begin
        #  the world coordinate of a time axis is the time since the reference time, which is the same number of days in every scale, so the coordinate in another scale is the time of the
        #  same instant since it: UTC has the leap seconds, TAI is 37 s ahead of it in 2020, TT is 32.184 s ahead of TAI, and GPS is 19 s behind TAI
        series(ctype = "UTC"; mjdref = 58849.0, kwargs...) = WCS(; ctype = [ctype], crpix = [1.0], crval = [0.0], cdelt = [1.0], cunit = ["s"], time = ["MJDREF" => mjdref], kwargs...)
        utc = series()
        elapsed(w, t) = only(w([t + 1.0]))
        @test elapsed(retime(utc; scale = "TAI"), 0.0) ≈ 37.0 atol = 1.0e-6
        @test elapsed(retime(utc; scale = "TT"), 0.0) ≈ 69.184 atol = 1.0e-6
        @test elapsed(retime(utc; scale = "GPS"), 0.0) ≈ 18.0 atol = 1.0e-6
        #  UTC is defined by SOFA from 1960-01-01, so the time before it cannot be converted, which is an error, and not the failed assertion of SOFA
        for scale in ("TAI", "TT", "UT1")
            @testthrows ArgumentError r"The Modified Julian Date 30000\.0\d* is before 1960-01-01 \(36934\), from which the UTC of SOFA is defined" retime(series(; mjdref = 30000.0); scale, dut1 = 0.1)([1.0])
        end
        @testthrows ArgumentError r"before 1960-01-01" retime(series("TAI"; mjdref = 30000.0); scale = "UTC")([1.0])
        @test 0.9 < elapsed(retime(series(; mjdref = 36934.0); scale = "TAI"), 0.0) < 1.5
        @test elapsed(retime(utc; scale = "TAI"), 100.0) ≈ 137.0 atol = 1.0e-6
        #  (the synonyms, the realizations, and the scale of TIMESYS are the same scales)
        for (name, canonical) in (("IAT", "TAI"), ("TDT", "TT"), ("ET", "TT"), ("tt(TAI)", "TT"), ("TT(BIPM08)", "TT"))
            @test elapsed(retime(utc; scale = name), 5.0) == elapsed(retime(utc; scale = canonical), 5.0)
        end
        @test elapsed(retime(series("TT(TAI)"); scale = "UTC"), 69.184) ≈ 0.0 atol = 1.0e-6
        @test elapsed(retime(series("GMT"); scale = "TAI"), 0.0) ≈ 37.0 atol = 1.0e-6
        #  the leap second of the end of 2016: the offset of the TT from the UTC is 68.184 s before it, and 69.184 s after
        leap = series(; mjdref = 57753.0)
        @test elapsed(retime(leap; scale = "TT"), 0.0) ≈ 68.184 atol = 1.0e-6
        @test elapsed(retime(leap; scale = "TT"), 2 * 86400.0) ≈ 2 * 86400.0 + 69.184 atol = 1.0e-6
        #  the geocentric coordinate time runs faster than the terrestrial time by LG = 6.969290134e-10 (Sect. 4.1.1), from 1977-01-01 (JD 2443144.5003725), and the barycentric
        #  one is TCB = TDB + LB (JD − 2443144.5003725) 86400 − TDB0, with LB = 1.550519768e-8, TDB0 = −6.55e-5 s
        tt = series("TT")
        jd = 2400000.5 + 58849.0
        @test elapsed(retime(tt; scale = "TCG"), 0.0) ≈ 6.969290134e-10 * 86400 * (jd - 2443144.5003725) atol = 1.0e-9
        @test elapsed(retime(series("TDB"); scale = "TCB"), 0.0) ≈ 1.550519768e-8 * 86400 * (jd - 2443144.5003725) + 6.55e-5 atol = 1.0e-4
        #  the difference TDB − TT is the annual term 1.657 ms sin g, within 2 ms (g = 357.53° + 0.98560028° (JD − 2451545)), and the topocentric terms are of microseconds
        for day in (0.0, 91.0, 182.0, 273.0)
            g = deg2rad(357.53 + 0.98560028 * (jd + day - 2451545.0))
            @test elapsed(retime(series("TT"; mjdref = 58849.0 + day); scale = "TDB"), 0.0) ≈ 0.001657 * sin(g) + 0.000014 * sin(2g) atol = 5.0e-5
        end
        geocentric, topocentric = retime(tt; scale = "TDB"), retime(series("TT"; obsgeo = (6378137.0, 0.0, 0.0)); scale = "TDB")
        @test 0.0 < abs(elapsed(topocentric, 0.0) - elapsed(geocentric, 0.0)) < 3.0e-6
        #  UT1 needs UT1 − UTC in seconds
        @test elapsed(retime(utc; scale = "UT1", dut1 = -0.2), 0.0) ≈ -0.2 atol = 1.0e-9
        @test elapsed(retime(series("UT1"); scale = "UTC", dut1 = -0.2), 0.0) ≈ 0.2 atol = 1.0e-9
        @test_throws ArgumentError("The conversion of UT1 needs UT1 − UTC in seconds, dut1, which the keywords of the WCS do not have.") retime(utc; scale = "UT1")(Float64[1.0])
        @test_throws ArgumentError("The conversion of UT1 needs UT1 − UTC in seconds, dut1, which the keywords of the WCS do not have.") retime(series("UT1"); scale = "UTC")([1.0])
        #  the units of Table 34: the day and the minute are 86400 s and 60 s, the year and the century are 365.25 days and 100 of them
        @test elapsed(retime(utc; unit = "d"), 86400.0) ≈ 1.0 && elapsed(retime(utc; unit = "min"), 120.0) ≈ 2.0 && elapsed(retime(utc; unit = "h"), 7200.0) ≈ 2.0
        @test elapsed(retime(utc; unit = "a"), 365.25 * 86400) ≈ 1.0 && elapsed(retime(utc; unit = "yr"), 365.25 * 86400) ≈ 1.0 && elapsed(retime(utc; unit = "cy"), 36525.0 * 86400) ≈ 1.0
        @test elapsed(retime(utc; unit = "ta"), 365.24219040211236 * 86400) ≈ 1.0 && elapsed(retime(utc; unit = "Ba"), 365.2421987817 * 86400) ≈ 1.0
        #  (the unit and the scale together, from the unit of the keywords, CUNIT, or TIMEUNIT, to the one that is asked for, which is the time of the instant since the reference time)
        days = series(; cunit = ["d"])
        @test elapsed(retime(days; unit = "s"), 1.0) ≈ 86400.0
        @test elapsed(retime(series(; cunit = [""], time = ["MJDREF" => 58849.0, "TIMEUNIT" => "h"]); unit = "min"), 2.0) ≈ 120.0
        @test elapsed(retime(utc; scale = "TT", unit = "d"), 0.0) ≈ 69.184 / 86400 atol = 1.0e-12
        @test retime(utc; unit = "d").cunit == ["d"] && retime(utc; scale = "TT").ctype == ["TT"] && retime(utc; scale = "TT").cunit == ["s"]
        @test retime(utc) === utc
        #  the inverse is the transformation of the coordinates in the scale and the unit to the pixels, for the scales, and the axes of the other coordinates
        for scale in ("TAI", "TT", "GPS", "TCG", "TDB", "TCB"), unit in ("s", "d")
            r = retime(utc; scale, unit)
            @test inverse(r)(r([4.5])) ≈ [4.5] && inverse(inverse(r))([4.5]) ≈ r([4.5])
        end
        #  the time axis of a cube, whose coordinate type is TIME, has the scale TIMESYS (UTC), which the result has
        cube(extra...) = WCS(; ctype = ["RA---TAN", "DEC--TAN", "TIME"], crpix = [1.0, 1.0, 1.0], crval = [10.0, 20.0, 5.0], cdelt = [-0.01, 0.01, 2.0], cunit = ["deg", "deg", "s"],
            time = ["MJDREF" => 58849.0, extra...])
        c = cube()
        r = retime(c; scale = "TT")
        @test r.time["TIMESYS"] == "TT" && r.ctype[3] == "TIME"
        @test r([1.0, 1.0, 3.0])[3] ≈ 5.0 + 4.0 + 69.184 atol = 1.0e-6
        @test r([1.0, 1.0, 3.0])[1:2] == c([1.0, 1.0, 3.0])[1:2]
        @test retime(cube("TIMESYS" => "TAI"); scale = "UTC")([1.0, 1.0, 1.0])[3] ≈ 5.0 - 37.0 atol = 1.0e-6
        @test timeaxes(r) == [3] && timereference(r) == timereference(c)

        #  the reference position of the time: the time at another position is the time plus the light time between them, (r_A - r_B) · n / c, for the unit vector n to the source, so a source
        #  at the longitude of the Earth in the ecliptic, whose heliocentric longitude was 100.2° on 2020-01-01 and distance 0.98330 AU (the light time of 1 AU is 499.00478 s), has the light time of
        #  the distance of the Earth from the Sun to the Sun, and its antipode has the opposite sign
        function equatorial(λ, β = 0.0)
            ε = deg2rad(23.439291)
            x, y, z = cosd(β) * cosd(λ), cosd(β) * sind(λ), sind(β)
            (mod(rad2deg(atan(cos(ε) * y - sin(ε) * z, x)), 360), rad2deg(asin(sin(ε) * y + cos(ε) * z)))
        end
        earth = WCS(; ctype = ["TT"], crpix = [1.0], crval = [0.0], cdelt = [1.0], cunit = ["s"], time = ["MJDREF" => 58849.0, "TREFPOS" => "GEOCENTER"])
        sun = elapsed(retime(earth; position = "HELIOCENTER", direction = equatorial(100.2)), 0.0)
        @test sun ≈ 499.00478 * 0.98330 atol = 0.3
        @test elapsed(retime(earth; position = "BARYCENTER", direction = equatorial(100.2)), 0.0) ≈ sun atol = 6.0
        @test elapsed(retime(earth; position = "BARYCENTER", direction = equatorial(280.2)), 0.0) == -elapsed(retime(earth; position = "BARYCENTER", direction = equatorial(100.2)), 0.0)
        @test abs(elapsed(retime(earth; position = "BARYCENTER", direction = equatorial(190.2)), 0.0)) < 6.0
        @test abs(elapsed(retime(earth; position = "EMBARYCENTER", direction = equatorial(100.2)), 0.0)) < 0.0165
        #  (the light time of the observatory is the position of the observatory, which the pole has on the axis of the Earth, the celestial pole to the precession and the nutation, 0.3° in 2020)
        pole = WCS(; ctype = ["TT"], crpix = [1.0], crval = [0.0], cdelt = [1.0], cunit = ["s"], time = ["MJDREF" => 58849.0], obsgeo = (0.0, 0.0, 6356752.0))
        @test elapsed(retime(pole; position = "GEOCENTER", direction = (123.0, 30.0)), 0.0) ≈ 6356752.0 * sind(30.0) / 299792458.0 atol = 2.0e-4
        @test elapsed(retime(pole; position = "GEOCENTER", direction = (123.0, -90.0)), 0.0) ≈ -6356752.0 / 299792458.0 atol = 2.0e-4
        @test abs(elapsed(retime(series("TT"; obsgeo = (6378137.0, 0.0, 0.0)); position = "GEOCENTER", direction = (50.0, 20.0)), 0.0)) <= 6378137.0 / 299792458.0
        #  (the first three characters of the name are the significant ones, and the position of the keywords, TREFPOS, is the start, which the result has changed)
        @test elapsed(retime(earth; position = "BAR", direction = (10.0, 20.0)), 0.0) == elapsed(retime(earth; position = "BARYCENTER", direction = [10.0, 20.0]), 0.0)
        @test retime(earth; position = "bary", direction = (1.0, 2.0)).time["TREFPOS"] == "BARYCENTER" && earth.time["TREFPOS"] == "GEOCENTER" && retime(earth; position = "GEOCENTER") !== earth
        #  (a position that is the same does not need the direction, and a position needs one if it is not)
        @test elapsed(retime(earth; position = "GEOCENTER"), 3.0) == 3.0
        #  the scale and the position are both converted, and the inverse is the one of the positions as well
        direction = equatorial(100.2)
        both = retime(series("UTC"; obsgeo = (6378137.0, 0.0, 0.0)); scale = "TDB", position = "BARYCENTER", direction)
        steps = retime(retime(series("UTC"; obsgeo = (6378137.0, 0.0, 0.0)); position = "BARYCENTER", direction); scale = "TDB")
        @test elapsed(both, 0.0) ≈ elapsed(steps, 0.0) atol = 1.0e-6
        for position in ("TOPOCENTER", "GEOCENTER", "BARYCENTER", "HELIOCENTER", "EMBARYCENTER"), scale in ("UTC", "TDB")
            r = retime(series("UTC"; obsgeo = (6378137.0, 0.0, 0.0), time = ["MJDREF" => 58849.0, "TREFPOS" => "TOPOCENTER"]); scale, position, direction)
            @test inverse(r)(r([1234.5])) ≈ [1234.5] atol = 1.0e-9
        end
        #  the direction that is not given is the celestial reference value of the WCS
        celestial = WCS(; ctype = ["RA---TAN", "DEC--TAN", "TT"], crpix = [1.0, 1.0, 1.0], crval = [equatorial(100.2)..., 0.0], cdelt = [-0.01, 0.01, 1.0], cunit = ["deg", "deg", "s"],
            time = ["MJDREF" => 58849.0, "TREFPOS" => "GEOCENTER"])
        @test retime(celestial; position = "BARYCENTER")([1.0, 1.0, 1.0])[3] == elapsed(retime(earth; position = "BARYCENTER", direction = equatorial(100.2)), 0.0)
        @test_throws ArgumentError("The WCS has no celestial axes, whose directions give the reference direction of the time.") retime(earth; position = "BARYCENTER")
        @test_throws ArgumentError("The direction is the longitude and the latitude in degrees of the ICRS, (longitude, latitude), but it is \"north\".") retime(earth; position = "BARYCENTER", direction = "north")
        @test_throws ArgumentError("The time reference position TOPOCENTER needs the position of the observatory, OBSGEO-X, OBSGEO-Y, and OBSGEO-Z, which the WCS does not have.") retime(series("TT");
            position = "GEOCENTER", direction = (1.0, 2.0))([1.0])
        for name in ("JUPITER", "RELOCATABLE", "CUSTOM", "GALACTIC")
            @test_throws ArgumentError("The time reference position $(repr(name)) has no position: the positions are BARYCENTER, EMBARYCENTER, GEOCENTER, HELIOCENTER and TOPOCENTER.") retime(earth; position = name)
        end
        @test_throws ArgumentError("The time reference position \"FOO\" is not one of Table 3 of Paper VII: the positions that the conversion knows are BARYCENTER, EMBARYCENTER, GEOCENTER, HELIOCENTER and TOPOCENTER.") retime(earth; position = "FOO")

        #  the WCS and the scales that cannot be converted are errors
        @test_throws ArgumentError("The WCS has no time axis, whose CTYPE is TIME or one of the time scales of Table 30 of the standard.") retime(WCS(; ctype = ["FREQ"]); scale = "TT")
        @test_throws ArgumentError("The time scale LOCAL is a local clock, with no conversion to another time scale (Sect. 4.1.1 of Paper VII).") retime(utc; scale = "LOCAL")
        @test_throws ArgumentError("The time scale LOCAL is a local clock, with no conversion to another time scale (Sect. 4.1.1 of Paper VII).") retime(series("LOCAL"); scale = "TT")
        @test_throws ArgumentError("The time scale \"FOO\" is not one that has a conversion: TAI, TT, GPS, UTC, UT1, TCG, TDB, TCB, ET, GMT, IAT or TDT.") retime(utc; scale = "FOO")
        @test_throws ArgumentError("The unit $(repr("fortnight")) is not one of Ba, a, cy, d, h, min, s, ta or yr (Table 34 of the standard).") retime(utc; unit = "fortnight")
        @test_throws ArgumentError("The unit of the time axis is \"fortnight\", but it must be one of Ba, a, cy, d, h, min, s, ta or yr (Table 34 of the standard).") retime(series(; cunit = ["fortnight"]); unit = "s")
        #  the keywords of the result are not those of its transformation, so it cannot be written, which the cards of a WCS would be
        @test_throws ArgumentError write(IOBuffer(), [HDU(Primary), HDU(Image, ones(Float32, 2); wcs = retime(utc; scale = "TT"))])
        @test_throws ArgumentError wcscards(retime(utc; unit = "d"))
        #  (and a reframed and a retimed WCS are both derived)
        @test_throws ArgumentError wcscards(retime(reframe(WCS(; ctype = ["RA---TAN", "DEC--TAN", "FREQ", "UTC"], crval = [10.0, 20.0, 1.4e9, 0.0], specsys = "BARYCENT", ssysobs = "BARYCENT", dateobs = "2020-01-01",
            time = ["MJDREF" => 58849.0]), "HELIOCEN"); scale = "TT"))
    end

    @testset "versions of tables that cannot be made" begin
        #  a version that cannot be made, e.g., a projection that needs a parameter, is a warning when the table is read, once, and the tables that the file has are not made again with
        #  the other HDUs of the file (-TAB axes)
        lookup = HDU(Bintable, (WAVELENGTH = [reshape([4000.0, 4010.0, 4025.0, 4045.0], 1, :)],), Card{<:Any}[Card("EXTNAME", "WCS-TAB")])
        broken = FITSFiles.Logging.with_logger(FITSFiles.Logging.NullLogger()) do
            HDU(Bintable, (id = Int32[1], image = [ones(Float32, 2, 2)]), Card{<:Any}[Card("1CTYP2", "RA---COP"), Card("2CTYP2", "DEC--COP"), Card("1CTYP2A", "FREQ")])
        end
        @test isempty(broken.wcs) || keys(broken.wcs) == (:image,)
        io = IOBuffer()
        write(io, [HDU(Primary), broken, lookup])
        seekstart(io)
        got = @test_logs (:warn, r"The WCS of version ' ' of the column image cannot be made: PV2_1 is required by the projection COP") fits(io)
        @test length(got) == 3 && !haskey(getfield(got[2], :wcs), :default)
    end

    @testset "keywords that have no valid value" begin
        #  the random and the systematic errors are not negative, and are read as they are with a warning
        @test_logs (:warn, r"CRDER1 must not be negative \(Sect\. 8\.2\), but its value is -1\.0\. It is read as it is\.") (:warn, r"CSYER2 must not be negative \(Sect\. 8\.2\), but its value is -0\.5") WCS(
            cards("CTYPE1" => "LINEAR", "CTYPE2" => "LINEAR", "CRDER1" => -1.0, "CSYER2" => -0.5))
        #  the independent variables of a distortion of Paper IV are different axes of the WCS
        @test_throws ArgumentError("DP1 has the axes 1, 1 of its independent variables, which must be different axes of the 2 axes of the WCS (Paper IV, Sect. 2.5.1).") WCS(; ctype = ["LINEAR", "LINEAR"],
            distortions = [(:prior, 1) => (code = "Polynomial", parameters = ["NAXES" => 2, "AXIS.1" => 1, "AXIS.2" => 1])])
        @test_throws ArgumentError("DQ2 has the axes 1, 3 of its independent variables, which must be different axes of the 2 axes of the WCS (Paper IV, Sect. 2.5.1).") WCS(; ctype = ["LINEAR", "LINEAR"],
            distortions = [(:sequent, 2) => (code = "Polynomial", parameters = ["NAXES" => 2, "AXIS.1" => 1, "AXIS.2" => 3])])
        #  the data of a table that is not a NamedTuple have no columns to read the keywords of a row or the coordinates of a table from
        records = HDU(Bintable, [(a = 1.0f0, b = 2.0f0)], Card{<:Any}[Card("1CTYP1", "FREQ")])
        @test_throws ArgumentError("The table does not have its columns as a NamedTuple, which the keywords that are columns need.") WCS(records, 1, 1)
        lookup = HDU(Bintable, [(WAVELENGTH = Float64[4000.0, 4010.0],)], Card{<:Any}[Card("EXTNAME", "WCS-TAB")])
        @test_throws ArgumentError("The binary table of the -TAB axes does not have its columns as a NamedTuple, which is the data of a table that is not structured as records.") WCS(
            cards("CTYPE1" => "WAVE-TAB", "PS1_0" => "WCS-TAB", "PS1_1" => "WAVELENGTH"); tables = lookup)
    end

    @testset "time keywords of tables" begin
        #  a column has its own reference position and direction (TRPOSn and TRDIRn, Sects. 9.2.3 and 9.2.4), which override those of the header, and the zero point and the period of
        #  a phase axis (iCZPHn and iCPERn, and iCZPna and iCPRna of an alternative description), and the keywords of a table, TIMEOFFS, TIMEDEL, and TIMEPIXR, are allowed
        data = (id = Int32[1, 2], phase = [ones(Float32, 3, 3), ones(Float32, 3, 3)], time = [ones(Float32, 3, 3), ones(Float32, 3, 3)])
        timed = Card{<:Any}[Card("1CTYP2", "PHASE"), Card("2CTYP2", "TT"), Card("1CZPH2", 2.0), Card("1CPER2", 0.5), Card("1CTY2A", "PHASE"), Card("2CTY2A", "TT"), Card("1CZP2A", 3.0),
            Card("1CPR2A", 0.25), Card("1CTYP3", "UTC"), Card("TIMESYS", "TT"), Card("MJDREFI", 55197), Card("MJDREFF", 0.5), Card("TREFPOS", "TOPOCENTER"), Card("TRPOS2", "BARYCENTER"),
            Card("TRDIR2", "RA,DEC"), Card("TIMEOFFS", 1.0), Card("TIMEDEL", 0.1), Card("TIMEPIXR", 0.5)]
        table = HDU(Bintable, data, timed)
        w, a, t = table.wcs.phase.default, table.wcs.phase.A, table.wcs.time.default
        @test w.phase == Dict((:zero, 1) => 2.0, (:period, 1) => 0.5) && a.phase == Dict((:zero, 1) => 3.0, (:period, 1) => 0.25) && timeaxes(w) == [2]
        @test w.time["TREFPOS"] == "BARYCENTER" && w.time["TREFDIR"] == "RA,DEC" && a.time["TREFPOS"] == "BARYCENTER"
        @test w.time["TIMEOFFS"] == 1.0 && w.time["TIMEDEL"] == 0.1 && w.time["TIMEPIXR"] == 0.5 && w.time["MJDREFI"] == 55197.0 && timereference(w) == (55197, 0.5)
        #  (the column that has no TRPOSn has TREFPOS, and the keywords are kept as they were read)
        @test t.time["TREFPOS"] == "TOPOCENTER" && !haskey(t.time, "TREFDIR") && timeaxes(t) == [1]
        io = IOBuffer()
        write(io, [HDU(Primary), table])
        seekstart(io)
        @test getfield(fits(io)[2], :cards) == getfield(table, :cards)
        #  the table has no warnings for the keywords of a table, and the image has
        @test_logs FITSFiles.wcskeywords(Card{<:Any}[Card("1CTYP2", "TT"), Card("TIMEDEL", 0.1), Card("TIMEOFFS", 1.0)], ' '; form = FITSFiles.BintableForm(2))
        @test_logs (:warn, r"TIMEDEL must be used in a table and not in an image") FITSFiles.wcskeywords(Card{<:Any}[Card("CTYPE1", "TT"), Card("TIMEDEL", 0.1)], ' ')
        #  the keywords of a column that are not valid are problems, which name the keyword of the column
        @test_logs (:warn, r"TRPOS2 must be one of the reference positions of Table 31 of the standard, .* but its value is \"MOON\"") FITSFiles.wcskeywords(Card{<:Any}[Card("1CTYP2", "TT"),
            Card("TRPOS2", "MOON"), Card("TREFPOS", "TOPOCENTER")], ' '; form = FITSFiles.BintableForm(2))
        @test_logs (:warn, r"TRDIR2 must be a character string, but its value is 5\. It is not used\.") FITSFiles.wcskeywords(Card{<:Any}[Card("1CTYP2", "TT"), Card("TRDIR2", 5)], ' ';
            form = FITSFiles.BintableForm(2))

        #  the columns of a pixel list are the axes, and the keywords of the column of the time axis, TRPOSn, TCZPHn, and TCPERn, and TCZPna and TCPRna, have its number, so the phase axis
        #  is renumbered with the others, and there may be more than one time axis, since each column has a time frame
        list = HDU(Bintable, (a = Float32[1], b = Float32[2], x = Float32[3], c = Float32[4], y = Float32[5]), Card{<:Any}[Card("TCTYP3", "UTC"), Card("TCTYP5", "PHASE"), Card("TCZPH5", 1.0),
            Card("TCPER5", 2.0), Card("TCTY3A", "UTC"), Card("TCTY5A", "PHASE"), Card("TCZP5A", 4.0), Card("TCPR5A", 8.0), Card("TRPOS3", "GEOCENTER"), Card("TREFPOS", "TOPOCENTER")])
        @test list.wcs.default.phase == Dict((:zero, 2) => 1.0, (:period, 2) => 2.0) && list.wcs.A.phase == Dict((:zero, 2) => 4.0, (:period, 2) => 8.0) && list.wcs.default.time["TREFPOS"] == "GEOCENTER"
        @test_logs HDU(Table, (a = Float32[1], b = Float32[2]), Card{<:Any}[Card("TCTYP1", "UTC"), Card("TCTYP2", "TT"), Card("TIMEDEL", 0.1)])
        @test timeaxes(HDU(Table, (a = Float32[1], b = Float32[2]), Card{<:Any}[Card("TCTYP1", "UTC"), Card("TCTYP2", "TT")]).wcs.default) == [1, 2]
    end

    @testset "errata of Papers I to III" begin
        #  the default of LONPOLEa is φ0 for δ0 ≥ θ0 and φ0 + 180° for δ0 < θ0, where φ0 is PVi_1a of the longitude axis (erratum 1 of Paper II), shown by the cylindrical
        #  projection, whose fiducial point is (0°, 0°), with the native longitude of the fiducial point 30° from the origin
        function cylindrical(δ0; extra...)
            WCS(; ctype = ["RA---CAR", "DEC--CAR"], crpix = [1.0, 1.0], crval = [100.0, δ0], pv = [(1, 1) => 30.0], extra...)
        end
        @test cylindrical(-20.0)([5.0, 7.0]) ≈ cylindrical(-20.0; lonpole = 210.0)([5.0, 7.0]) atol = 1e-12
        @test cylindrical(-20.0)([5.0, 7.0]) != cylindrical(-20.0; lonpole = 150.0)([5.0, 7.0])
        @test cylindrical(20.0)([5.0, 7.0]) ≈ cylindrical(20.0; lonpole = 30.0)([5.0, 7.0]) atol = 1e-12
        @test cylindrical(0.0)([5.0, 7.0]) ≈ cylindrical(0.0; lonpole = 30.0)([5.0, 7.0]) atol = 1e-12
        #  (and the fiducial point of a zenithal projection is the pole, θ0 = 90°, so δ0 < θ0 and the default is φ0 + 180° = 180°)
        @test WCS(; ctype = ["RA---TAN", "DEC--TAN"], crpix = [1.0, 1.0], crval = [100.0, 40.0])([3.0, 2.0]) ≈
            WCS(; ctype = ["RA---TAN", "DEC--TAN"], crpix = [1.0, 1.0], crval = [100.0, 40.0], lonpole = 180.0)([3.0, 2.0]) atol = 1e-12
        #  LATPOLEa has no default in the standard when δ0 = θ0 = 0 and φp - φ0 = ±90° (WCSLIB, and so WorldCoordinates, has 90°), and any value of it in [-90°, 90°] is valid, and a value outside is ±90° (erratum 6)
        degenerate(latpole) = WCS(; ctype = ["RA---CAR", "DEC--CAR"], crpix = [1.0, 1.0], crval = [100.0, 0.0], lonpole = 90.0, latpole)
        @test WCS(; ctype = ["RA---CAR", "DEC--CAR"], crpix = [1.0, 1.0], crval = [100.0, 0.0], lonpole = 90.0)([4.0, 5.0]) ≈ degenerate(90.0)([4.0, 5.0]) atol = 1e-12
        @test degenerate(120.0)([4.0, 5.0]) ≈ degenerate(90.0)([4.0, 5.0]) atol = 1e-12
        @test degenerate(-200.0)([4.0, 5.0]) ≈ degenerate(-90.0)([4.0, 5.0]) atol = 1e-12
        @test degenerate(30.0)([4.0, 5.0]) != degenerate(90.0)([4.0, 5.0])
    end

    @testset "points that are not valid are NaN" begin
        #  a pixel that is outside of the projection, or a position that the projection does not map, or that is not a number, is NaN, as it is in WCSLIB, and not an error
        sin = WCS(; ctype = ["RA---SIN", "DEC--SIN"], crpix = [1.0, 1.0], crval = [120.0, -35.0], cdelt = [-1.0, 1.0])
        @test all(isfinite, sin([10.0, 10.0])) && all(isnan, sin([1000.0, 10.0])) && all(isnan, sin([NaN, 10.0])) && all(isnan, sin([Inf, 10.0]))
        tan = WCS(; ctype = ["RA---TAN", "DEC--TAN"], crpix = [1.0, 1.0], crval = [120.0, -35.0], cdelt = [-0.1, 0.1])
        back = inverse(tan)
        @test all(isfinite, back([120.0, -35.0])) && all(isnan, back([300.0, 35.0])) && all(isnan, back([300.0, -55.0]))   # (the opposite point, and the horizon)
        @test all(isnan, back([10.0, 95.0])) && all(isnan, back([10.0, -95.0])) && all(isnan, back([Inf, 10.0])) && all(isnan, back([NaN, 10.0]))
        #  (a cylindrical projection has the longitudes of 180° or more from the reference invalid only if they are beyond 180° of the native longitude)
        car = WCS(; ctype = ["RA---CAR", "DEC--CAR"], crpix = [1.0, 1.0], crval = [0.0, 0.0], cdelt = [-1.0, 1.0])
        @test all(isfinite, car([100.0, 10.0])) && all(isnan, car([400.0, 10.0])) && all(isnan, car([10.0, 200.0]))
        #  a position outside of the domain of a logarithm, an arcsine, or a fractional power, and a pixel that is too far to round, are NaN
        logarithmic = WCS(; ctype = ["WAVE-LOG"], cunit = ["nm"], crpix = [1.0], crval = [500.0], cdelt = [1.0])
        @test all(isfinite, inverse(logarithmic)([510.0])) && all(isnan, inverse(logarithmic)([-5.0]))
        grism = WCS(; ctype = ["WAVE-GRI"], cunit = ["nm"], crpix = [1.0], crval = [500.0], cdelt = [1.0], pv = [(1, 0) => 4.5e5, (1, 1) => 1.0, (1, 2) => 27.0])
        @test all(isfinite, inverse(grism)([510.0])) && all(isnan, inverse(grism)([5000.0]))
        power = WCS(; ctype = ["X", "Y"], distortions = [(:prior, 1) => (code = "Polynomial", parameters = ["NAXES" => 2, "NAUX" => 1, "AUX.1.COEFF.1" => 1.0,
            "AUX.1.POWER.1" => 0.5, "NTERMS" => 1, "TERM.1.COEFF" => 1.0, "TERM.1.AUX.1" => 1])])
        @test all(isfinite, power([4.0, 1.0])) && all(isnan, power([-4.0, 1.0]))
        hpx = WCS(; ctype = ["RA---HPX", "DEC--HPX"], crpix = [1.0, 1.0], cdelt = [-1.0, 1.0])
        @test all(isnan, hpx([-1e300, -1000.0]))
    end

    @testset "DSS plate solution" begin
        #  the header of the object IC418 of the Digitized Sky Survey, which has no WCS keywords, and the values of the translation (Paper IV, Sect. 5.2) that WCSLIB gives
        dss = ["PPO3" => 177500.0, "PPO6" => 177500.0, "XPIXELSZ" => 15.0295, "YPIXELSZ" => 15.0, "CNPIX1" => 6498, "CNPIX2" => 19120, "PLTRAH" => 5, "PLTRAM" => 22, "PLTRAS" => 16.12,
            "PLTDECSN" => "-", "PLTDECD" => 14, "PLTDECM" => 57, "PLTDECS" => 10.8,
            "AMDX1" => 67.1586924213, "AMDX2" => -0.319046525929, "AMDX3" => -307.222397476, "AMDX4" => -2.94727512097e-5, "AMDX5" => 3.57034551060e-5, "AMDX6" => -7.81953205318e-6,
            "AMDX7" => 0.0, "AMDX8" => 2.01662503008e-6, "AMDX9" => -6.78953469514e-8, "AMDX10" => 2.32375502821e-6, "AMDX11" => -5.70870090870e-8, "AMDX12" => 0.0, "AMDX13" => 0.0,
            "AMDX14" => 1.0, "AMDY1" => 67.1648535547, "AMDY2" => 0.317194761999, "AMDY3" => 295.118096783, "AMDY4" => 1.99924027359e-6, "AMDY5" => -5.19116622905e-5,
            "AMDY6" => 1.19237255768e-5, "AMDY7" => 0.0, "AMDY8" => 2.02173052273e-6, "AMDY9" => -6.68994178481e-8, "AMDY10" => 2.11529862425e-6, "AMDY11" => -6.66974464403e-8,
            "AMDY12" => 0.0, "AMDY13" => 0.0]
        header = cards(dss...)
        hdu = HDU(Image, ones(Float32, 4, 4), header)
        w = hdu.wcs.default
        @test keys(hdu.wcs) == (:default,) && w.ctype == ["RA---TAN", "DEC--TAN"] && w.cunit == ["deg", "deg"] && w.radesys == "FK5" && w.equinox == 2000.0
        @test w.crpix ≈ [5009.62946648, -7580.52942578] atol = 1e-6
        @test w.crval ≈ [80.5671666667, -14.953] atol = 1e-9
        @test w.pc ≈ [0.0150286420582 7.12554775909e-5; -7.09812292194e-5 0.0150005197625] atol = 1e-12
        @test w.cdelt ≈ [-0.0186562573103, 0.0186562573103] atol = 1e-12
        #  the world coordinates are those of the polynomials of the plate (Eqs. 27 to 32), which is evaluated here from the keywords of the plate: the tangent plane of the standard
        #  coordinates (ξ, η) = (Ξ, H) / 3600 about the center of the plate
        d = Dict(dss)
        Xc, Yc, Rx, Ry = d["PPO3"] / 1000, d["PPO6"] / 1000, d["XPIXELSZ"] / 1000, d["YPIXELSZ"] / 1000
        A, B = [d["AMDX$m"] for m in 1:13], [d["AMDY$m"] for m in 1:13]
        function plate(p)
            X = Xc - Rx * (p[1] + d["CNPIX1"] - 0.5)
            Y = Ry * (p[2] + d["CNPIX2"] - 0.5) - Yc
            Ξ = A[1] * X + A[2] * Y + A[3] + A[4] * X^2 + A[5] * X * Y + A[6] * Y^2 + A[7] * (X^2 + Y^2) + A[8] * X^3 + A[9] * X^2 * Y + A[10] * X * Y^2 + A[11] * Y^3 +
                A[12] * X * (X^2 + Y^2) + A[13] * X * (X^2 + Y^2)^2
            H = B[1] * Y + B[2] * X + B[3] + B[4] * Y^2 + B[5] * X * Y + B[6] * X^2 + B[7] * (X^2 + Y^2) + B[8] * Y^3 + B[9] * X * Y^2 + B[10] * X^2 * Y + B[11] * X^3 +
                B[12] * Y * (X^2 + Y^2) + B[13] * Y * (X^2 + Y^2)^2
            ξ, η = deg2rad(Ξ / 3600), deg2rad(H / 3600)
            α0, δ0 = w.crval
            α = α0 + atand(ξ / cosd(δ0), 1 - η * tand(δ0))
            δ = atand((η + tand(δ0)) * cosd(α - α0), 1 - η * tand(δ0))
            [α, δ]
        end
        for p in ([100.0, 100.0], [1.0, 1.0], [800.0, 600.0])
            @test w(p) ≈ plate(p) atol = 1e-9
            @test inverse(w)(w(p)) ≈ p atol = 1e-6
        end
        #  the cards of the plate are kept as they are, and the WCS is not written
        io = IOBuffer()
        write(io, [HDU(Primary), hdu])
        seekstart(io)
        got = fits(io)[2]
        @test getfield(got, :cards) == getfield(hdu, :cards) && got.wcs.default([100.0, 100.0]) == w([100.0, 100.0])
        #  the sign of the declination is the sign, the other keywords of the plate are all needed, and a header that has keywords of the linear transformation is that WCS
        north = HDU(Image, ones(Float32, 4, 4), cards(replace(dss, ("PLTDECSN" => "-") => ("PLTDECSN" => "+"))...)).wcs.default
        @test north.crval ≈ [80.5671666667, 14.953] atol = 1e-9
        @test isempty(HDU(Image, ones(Float32, 4, 4), cards(filter(p -> p[1] != "AMDY3", dss)...)).wcs) && isempty(HDU(Image, ones(Float32, 4, 4), cards(filter(p -> p[1] != "PLTDECSN", dss)...)).wcs)
        standard = HDU(Image, ones(Float32, 4, 4), cards("CTYPE1" => "RA---TAN", "CTYPE2" => "DEC--TAN", dss...)).wcs.default
        @test standard.ctype == ["RA---TAN", "DEC--TAN"] && standard.crpix == [0.0, 0.0] && isempty(standard.distortions)
    end

    @testset "errors and warnings" begin








        #  a parameter that has no default is an error, and a code that is not a projection, and the axes that are not a pair
        @test_throws ArgumentError("PV2_1 is required by the projection COP, but the header does not have it.") transform(
            "CTYPE1" => "RA---COP", "CTYPE2" => "DEC--COP")
        @test_throws ArgumentError("The algorithm code F2W of CTYPE1, \"RA---F2W\", is not a celestial projection of Table 23 of the standard.") transform(
            "CTYPE1" => "RA---F2W", "CTYPE2" => "DEC--F2W")
        @test_logs (:warn, r"The CTYPEs \"RA---TAN\" are not one pair of a longitude axis and a latitude axis with the same algorithm code") transform(
            "NAXIS" => 2, "CTYPE1" => "RA---TAN", "CRPIX1" => 1.0)
        @test_logs (:warn, r"The CTYPEs \"RA---TAN\", \"DEC--SIN\" are not one pair") transform("CTYPE1" => "RA---TAN", "CTYPE2" => "DEC--SIN")
        @test_logs (:warn, r"are not one pair") transform("CTYPE1" => "RA---TAN", "CTYPE2" => "DEC--TAN", "CTYPE3" => "GLON-TAN")
        #  and a linear axis that has the type of a celestial one is linear
        @test @test_logs((:warn, r"are not one pair"), transform("CTYPE1" => "RA---TAN", "CTYPE2" => "FREQ"))([2.0, 3.0]) ≈ [2.0, 3.0] atol = 1e-12 |> identity
        #  a spectral axis whose algorithm code or keywords are not valid is linear, with a warning
        @test @test_logs((:warn, r"CTYPE1 is \"FREQ-F2W\", whose algorithm code F2W is not an algorithm of FREQ, which is linearly related to ν, the variable that the last letter of the code must be"),
            transform("NAXIS" => 1, "CTYPE1" => "FREQ-F2W", "CRVAL1" => 3.0, "CRPIX1" => 1.0))([2.0]) == [4.0]
        @test_logs (:warn, r"CTYPE1 is \"ZOPT-F2V\", whose algorithm code F2V is not an algorithm of ZOPT") transform("NAXIS" => 1, "CTYPE1" => "ZOPT-F2V", "CRVAL1" => 3.0)
        @test_logs (:warn, r"CTYPE1 is \"VELO-F2V\", the conversion of (v and ν|ν and v) needs the rest frequency or wavelength of the spectral feature, but the header does not have RESTFRQ or RESTWAV, so the axis is read as a linear axis\.") transform(
            "NAXIS" => 1, "CTYPE1" => "VELO-F2V", "CRVAL1" => 1e5, "CRPIX1" => 1.0)
        @test_logs (:warn, r"whose logarithmic algorithm needs a reference value that is not zero") transform("NAXIS" => 1, "CTYPE1" => "WAVE-LOG")
        @test_logs (:warn, r"CUNIT1 is \"m\", which is not a unit of 𝐓.*, the dimension of the spectral coordinate type of CTYPE1.*It is read as Hz\.") transform(
            "NAXIS" => 1, "CTYPE1" => "FREQ-W2F", "CUNIT1" => "m", "CRVAL1" => 1.4e9)
        @test_logs (:warn, r"CUNIT1 is \"nonsense\"") transform("NAXIS" => 1, "CTYPE1" => "FREQ-W2F", "CUNIT1" => "nonsense", "CRVAL1" => 1.4e9)
        #  the table lookup needs the table of another HDU
        @test_throws ArgumentError("CTYPE1 is \"FREQ-TAB\", whose coordinates are in a binary table of another HDU of the file, which is not given.") transform(
            "NAXIS" => 1, "CTYPE1" => "FREQ-TAB", "CRVAL1" => 3.0, "CRPIX1" => 1.0)
        #  and the conventions of the distortions that are not implemented yet are linear
        @test_logs (:warn, r"CTYPE1 is \"RA---TAN-ZPX\", which has a convention of a distortion that is not implemented yet, so it is not used\.") (:warn,
            r"CTYPE2 is \"DEC--TAN-ZPX\", which has a convention") transform("CTYPE1" => "RA---TAN-ZPX", "CTYPE2" => "DEC--TAN-ZPX", "CRPIX1" => 1.0, "CRPIX2" => 1.0)
        #  (the suffix -SIP is that of both of the axes of a celestial system)
        @test_logs (:warn, r"are not one pair") (:warn, r"CTYPE1 is \"RA---TAN-SIP\", which has a convention of a distortion") transform(
            "CTYPE1" => "RA---TAN-SIP", "CTYPE2" => "FREQ", "CRPIX1" => 1.0, "CRPIX2" => 1.0)
        @test_logs (:warn, r"CTYPE1 is \"RA---TAN-SIP\", which has a convention") transform(
            "CTYPE1" => "RA---TAN-SIP", "CTYPE2" => "DEC--TAN", "CRPIX1" => 1.0, "CRPIX2" => 1.0, "A_ORDER" => 2, "B_ORDER" => 2)
    end

    @testset "a WCS replaces cards that cannot make one" begin
        #  the number of axes is more than an array has
        wcs = HDU(Image, Int16[1, 2], Card[Card("CTYPE1", "X")]).wcs
        cards = Card{<:Any}[Card("WCSAXES", big(10)^30), Card("CTYPE1", "Y")]
        written = FITSFiles.writewcs(FITSFiles.Image, cards, wcs)
        @test written["WCSAXES"] == 1 && written["CTYPE1"] == "X"
        #  the cross reference of the image in a column is to a coordinate system that the table does not have, so the keywords cannot be read
        cards = Card{<:Any}[Card("TTYPE2", "image"), Card("TFORM2", "2E"), Card("WCSX2", "nowhere")]
        wcs = (; image = (; default = WCS(; version = ' ', ctype = ["VELO"], columns = [2])))
        written = FITSFiles.writewcs(FITSFiles.Bintable, cards, wcs)
        @test !haskey(written, "WCSX2") && written["1CTYP2"] == "VELO"
    end
end
