@testset "WCS" begin

    cards(pairs...) = Card{<:Any}[Card(key, value) for (key, value) in pairs]
    transform(pairs...; version = ' ') = WCS(WCSKeywords(cards(pairs...), version))

    #  the RA---TAN and DEC--TAN image of Greisen & Calabretta (2002), Sect. 7.3.1, and the values of its Table 6
    tan = ("CTYPE1" => "RA---TAN", "CTYPE2" => "DEC--TAN", "CRPIX1" => 256.0, "CRPIX2" => 257.0, "CDELT1" => -0.003, "CDELT2" => 0.003,
        "CRVAL1" => 45.83, "CRVAL2" => 63.57, "LONPOLE" => 180.0)
    corners = (([1.0, 2.0], 47.503264, 62.795111), ([1.0, 512.0], 47.595581, 64.324332), ([511.0, 512.0], 44.064419, 64.324332))

    @testset "celestial" begin
        w = transform(tan...)
        @test w isa WCS && sprint(show, w) == "WCS(WCSKeywords(version ' ', 2 axes: \"RA---TAN\", \"DEC--TAN\"))"
        for (pixel, α, δ) in corners
            world = w(pixel)
            @test world[1] ≈ α atol = 1e-5
            @test world[2] ≈ δ atol = 1e-5
            @test inverse(w)(world) ≈ pixel atol = 1e-6
        end
        #  the reference pixel is the reference value, and the inverse of the inverse is the transformation
        @test w([256.0, 257.0]) ≈ [45.83, 63.57] && inverse(inverse(w))([1.0, 2.0]) == w([1.0, 2.0])
        @test w([256, 257]) ≈ [45.83, 63.57]
        #  an HDU has the transformation of a version, and nothing if it has no such version
        hdu = HDU(Image, ones(Int16, 3, 3), cards(tan...))
        @test wcs(hdu)([1.0, 2.0]) == w([1.0, 2.0]) && isnothing(wcs(hdu, 'A')) && isnothing(wcs(HDU(Image, ones(Int16, 3, 3))))
        alternative = HDU(Image, ones(Int16, 3, 3), cards(("CTYPE1A" => "RA---TAN", "CTYPE2A" => "DEC--TAN", "CRPIX1A" => 256.0, "CRPIX2A" => 257.0, "CDELT1A" => -0.003,
            "CDELT2A" => 0.003, "CRVAL1A" => 45.83, "CRVAL2A" => 63.57, "LONPOLEA" => 180.0)...))
        @test isnothing(wcs(alternative)) && wcs(alternative, 'A')([1.0, 2.0]) ≈ w([1.0, 2.0])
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
        @test_throws ArgumentError("The WCS of version ' ' has no axes.") WCS(WCSKeywords(Card{<:Any}[], ' '))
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
        tan(μ) = transform("CTYPE1" => "RA---AZP", "CTYPE2" => "DEC--AZP", "CRPIX1" => 50.0, "CRPIX2" => 60.0, "CDELT1" => -0.1, "CDELT2" => 0.1, "CRVAL1" => 120.0, "CRVAL2" => 35.0, "PV2_1" => μ)
        gnomonic = transform("CTYPE1" => "RA---TAN", "CTYPE2" => "DEC--TAN", "CRPIX1" => 50.0, "CRPIX2" => 60.0, "CDELT1" => -0.1, "CDELT2" => 0.1, "CRVAL1" => 120.0, "CRVAL2" => 35.0)
        @test tan(0.0)([45.0, 55.0]) ≈ gnomonic([45.0, 55.0]) && tan(0.5)([45.0, 55.0]) != gnomonic([45.0, 55.0])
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
        @test transform(cylindrical..., "LATPOLE" => -90.0)([1.0, 1.0]) ≈ [10.0, 20.0] && transform(cylindrical...)([1.0, 1.0]) ≈ [10.0, 20.0]
        shifted = transform(cylindrical..., "PV1_1" => 5.0, "PV1_2" => 3.0)
        @test shifted([1.0, 1.0]) ≈ [10.0, 20.0] atol = 1e-8
        #  the other celestial systems and the conic projections that have the latitude of the parameter
        galactic = transform("CTYPE1" => "GLON-TAN", "CTYPE2" => "GLAT-TAN", "CRPIX1" => 1.0, "CRPIX2" => 1.0, "CDELT1" => 0.01, "CDELT2" => 0.01, "CRVAL1" => 100.0, "CRVAL2" => 20.0)
        @test galactic([1.0, 1.0]) ≈ [100.0, 20.0]
        @test transform("CTYPE1" => "ELON-TAN", "CTYPE2" => "ELAT-TAN", "CRVAL1" => 10.0)([0.0, 0.0]) ≈ [10.0, 0.0] atol = 1e-8
        @test transform("CTYPE1" => "SOLN-TAN", "CTYPE2" => "SOLT-TAN")([0.0, 0.0]) ≈ [0.0, 0.0]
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
        #  the non-linear spectral axes and the distortions are not implemented yet, and are linear
        w = @test_logs (:warn, r"CTYPE1 is \"FREQ-F2W\", whose algorithm code F2W is not implemented yet, so the axis is read as a linear axis\.") transform(
            "NAXIS" => 1, "CTYPE1" => "FREQ-F2W", "CRVAL1" => 3.0, "CRPIX1" => 1.0)
        @test w([2.0]) == [4.0]
        @test_logs (:warn, r"CTYPE1 is \"RA---TAN-SIP\", which has a convention of a distortion that is not implemented yet, so it is not used\.") (:warn,
            r"CTYPE2 is \"DEC--TAN-SIP\", which has a convention") transform("CTYPE1" => "RA---TAN-SIP", "CTYPE2" => "DEC--TAN-SIP", "CRPIX1" => 1.0, "CRPIX2" => 1.0)
    end
end
