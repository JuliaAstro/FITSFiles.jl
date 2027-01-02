@testset "WCS keywords" begin
    wcskeywords = FITSFiles.wcskeywords

    #  the cards of the keywords and the values
    cards(pairs...) = Card{<:Any}[Card(key, value) for (key, value) in pairs]
    keywords(pairs...; version = ' ') = wcskeywords(cards(pairs...), version)
    warned(regex, pairs...; version = ' ') = @test_logs (:warn, regex) match_mode = :any wcskeywords(cards(pairs...), version)

    @testset "defaults" begin
        #  a header that has no WCS keyword has the default values of Sect. 8 for the axes of the array
        @test isempty(wcsversions(cards("NAXIS" => 2, "OBJECT" => "M31")))
        w = @test_logs keywords("NAXIS" => 3)
        @test w.version == ' ' && w.name == "" && w.naxes == 3
        @test w.ctype == ["", "", ""] && w.cunit == ["", "", ""] && w.cname == ["", "", ""]
        @test w.crpix == zeros(3) && w.crval == zeros(3) && w.cdelt == ones(3) && w.crder == zeros(3) && w.csyer == zeros(3) && w.crota == zeros(3)
        @test w.pc == [1.0 0 0; 0 1 0; 0 0 1] && isnothing(w.cd) && linearmatrix(w) == [1.0 0 0; 0 1 0; 0 0 1]
        @test isempty(w.pv) && isempty(w.ps)
        @test isnothing(w.lonpole) && isnothing(w.latpole) && isnothing(w.equinox) && w.radesys == "ICRS"
        @test isnothing(w.restfrq) && isnothing(w.restwav) && isnothing(w.specsys) && w.ssysobs == "TOPOCENT" && isnothing(w.ssyssrc)
        @test isnothing(w.velosys) && isnothing(w.zsource) && w.velangl == 90.0 && isnothing(w.obsgeo)
        @test isnothing(w.mjdobs) && isnothing(w.dateobs) && isnothing(w.mjdavg) && isnothing(w.dateavg)
        #  and a header that has no NAXIS has no axes
        @test keywords().naxes == 0
        #  the version is a blank or a letter
        for version in ('a', '1', '?')
            @test_throws ArgumentError("The version of a WCS is a blank, for the primary description, or a letter from A to Z, but it is $(repr(version)) (Sect. 8.2.1).") wcskeywords(cards(), version)
        end
    end

    @testset "versions" begin
        pairs = ("CTYPE1" => "RA---TAN", "CTYPE2" => "DEC--TAN", "CRPIX1" => 256.0, "CRPIX2" => 257, "CDELT1" => -0.003f0, "CDELT2" => 0.003,
            "CRVAL1" => 45.83, "CRVAL2" => 63.57, "LONPOLE" => 180.0, "CUNIT1" => "deg", "CUNIT2" => "deg", "WCSNAME" => "Equatorial",
            "CTYPE1A" => "GLON-CAR", "CTYPE2A" => "GLAT-CAR", "CD1_1A" => 1.0, "CD2_2A" => 2.0, "CD2_1A" => 0.5, "WCSNAMEA" => "Galactic", "CRVAL1B" => 1.0)
        hdu = @test_logs HDU(Image, ones(Int16, 3, 3), cards(pairs...))
        @test wcsversions(hdu) == [' ', 'A', 'B']
        @test wcsversions(cards(pairs...)) == [' ', 'A', 'B']
        w = wcskeywords(hdu)
        @test w.ctype == ["RA---TAN", "DEC--TAN"] && w.crpix == [256.0, 257.0] && w.cdelt == [Float64(-0.003f0), 0.003] && w.crval == [45.83, 63.57]
        @test w.cunit == ["deg", "deg"] && w.name == "Equatorial" && w.lonpole == 180.0 && w.naxes == 2
        @test isnothing(w.cd) && linearmatrix(w) == [Float64(-0.003f0) 0; 0 0.003]
        a = wcskeywords(hdu, 'A')
        @test a.version == 'A' && a.ctype == ["GLON-CAR", "GLAT-CAR"] && a.name == "Galactic" && a.crval == [0.0, 0.0] && isnothing(a.lonpole)
        #  the CDi_ja form has the elements that the header does not have as zeros, and does not use CDELT
        @test a.cd == [1.0 0.0; 0.5 2.0] && linearmatrix(a) == [1.0 0.0; 0.5 2.0] && linearmatrix(a) !== a.cd
        @test wcskeywords(hdu, 'B').crval == [1.0, 0.0]
        #  a header that has an alternative description without the primary description is a warning, and an error to write
        alone = @test_logs (:warn, r"alternative description must not be specified unless the primary") HDU(Image, ones(Int16, 3, 3), cards("CTYPE1A" => "FREQ", "CRVAL1B" => 1.0))
        @test wcsversions(alone) == ['A', 'B']
        @testthrows ArgumentError r"The header has the WCS of version 'A' and 'B', but an alternative description must not be specified unless the primary description is also specified \(Sect. 8.2.1\)\. Use strict = false" write(IOBuffer(), alone)
        #  and the primary description without the alternative is not
        @test @test_logs(HDU(Image, ones(Int16, 3, 3), cards("CTYPE1" => "FREQ", "CTYPE1A" => "WAVE"))) isa HDU
        #  the keywords that are not the WCS keywords, i.e., the axes that have a leading zero or more than 2 digits, are not read
        @test isempty(wcsversions(cards("CTYPE01" => "a", "CTYPE100" => "b", "PV1_100" => 1, "PC1_1_2" => 1, "CRPIX1AB" => 2, "OBJECT" => "M31")))
    end

    @testset "axes" begin
        #  WCSAXES is the number of axes, which can be more than NAXIS, and otherwise it is NAXIS or the largest axis of the keywords
        @test keywords("NAXIS" => 2, "WCSAXES" => 4).naxes == 4
        @test keywords("NAXIS" => 2, "CRPIX5" => 1.0).naxes == 5
        @test keywords("NAXIS" => 2, "PC1_3" => 1.0).naxes == 3
        @test keywords("NAXIS" => 2, "PV6_1" => 1.0).naxes == 6
        @test keywords("NAXIS" => 4, "CRPIX1" => 1.0).naxes == 4
        @test keywords("CTYPE2" => "a").naxes == 2
        #  a keyword whose axis is more than WCSAXES is not used
        w = warned(r"CRPIX3 has an axis that is more than the 2 axes of the WCS \(WCSAXES, Sect. 8.2\). It is not used.", "WCSAXES" => 2, "CRPIX3" => 5.0, "CRPIX2" => 4.0)
        @test w.naxes == 2 && w.crpix == [0.0, 4.0]
        w = warned(r"PC1_3 has an axis", "WCSAXES" => 2, "PC1_3" => 5.0)
        @test w.pc == [1.0 0; 0 1]
        warned(r"PV3_1A has an axis", "WCSAXES" => 2, "WCSAXESA" => 2, "PV3_1A" => 1.0; version = 'A')
        #  WCSAXES is a positive integer that precedes the other keywords of the WCS
        w = warned(r"WCSAXES must be a positive integer \(Sect. 8.2\), but its value is 0\. It is read as the number of axes of the keywords\.", "WCSAXES" => 0, "CRPIX2" => 1.0)
        @test w.naxes == 2
        warned(r"WCSAXES must be an integer, but its value is 2.0. It is read as 2.", "WCSAXES" => 2.0, "CRPIX2" => 1.0)
        #  one that is not a whole number, or is more than the axes that an array has, is one warning, and the axes are those of the keywords
        for value in ("two", 1.5)
            w = @test_logs (:warn, r"WCSAXES must be an integer, but its value is .+\. It is read as the number of axes of the keywords\.") keywords(
                "WCSAXES" => value, "CRPIX2" => 1.0)
            @test w.naxes == 2
        end
        for value in (1000, big(10)^20)
            w = @test_logs (:warn, r"WCSAXES must be at most 999, the most axes that an array has, but its value is 10+\. It is read as the number of axes of the keywords\.") keywords(
                "WCSAXES" => value, "CRPIX2" => 1.0)
            @test w.naxes == 2
        end
        warned(r"WCSAXES must precede the other keywords of the WCS \(Sect. 8.2\), but keyword 3 of the header follows 2 of them", "CRPIX1" => 1.0, "CRPIX2" => 1.0, "WCSAXES" => 2)
        warned(r"WCSAXESA must precede", "CRPIX1A" => 1.0, "WCSAXESA" => 1; version = 'A')
        @test_logs keywords("OBJECT" => "M31", "WCSAXES" => 2, "CRPIX1" => 1.0)
    end

    @testset "matrices" begin
        #  PCi_ja has the identity as the default, and CDELTi the increment, which gives the matrix of the linear transformation
        w = @test_logs keywords("NAXIS" => 2, "PC1_2" => 0.5, "PC2_1" => -0.5, "CDELT1" => 2.0, "CDELT2" => 4)
        @test w.pc == [1.0 0.5; -0.5 1.0] && w.cdelt == [2.0, 4.0] && linearmatrix(w) == [2.0 1.0; -2.0 4.0]
        w = @test_logs keywords("NAXIS" => 2, "CD1_1" => 2.0, "CD2_2" => 3.0, "CDELT1" => 100.0)
        @test w.cd == [2.0 0.0; 0.0 3.0] && linearmatrix(w) == [2.0 0.0; 0.0 3.0]
        #  the two forms are not together, and the matrix is not singular, and CDELT is not 0
        w = warned(r"CDi_j and PCi_j keywords, but they are alternative forms of the matrix, which must not appear together \(Sect. 8.2\). The CD form is used\.",
            "NAXIS" => 2, "PC1_1" => 1.0, "CD1_1" => 2.0, "CD2_2" => 1.0)
        @test linearmatrix(w) == [2.0 0.0; 0.0 1.0]
        warned(r"CDi_jA and PCi_jA keywords", "NAXIS" => 2, "PC1_1A" => 1.0, "CD1_1A" => 2.0, "CD2_2A" => 1.0; version = 'A')
        warned(r"The CDi_j matrix must not be singular \(Sect. 8.2\), but its determinant is 0.0. It is read as it is.", "NAXIS" => 2, "CD1_1" => 1.0)
        warned(r"The PCi_jA matrix must not be singular", "NAXIS" => 2, "PC1_1A" => 1.0, "PC2_1A" => 1.0, "PC1_2A" => 1.0, "PC2_2A" => 1.0; version = 'A')
        warned(r"The PCi_j matrix must not be singular", "NAXIS" => 2, "PC1_1" => 1.0, "PC2_1" => 1.0, "PC1_2" => 1.0, "PC2_2" => 1.0)
        warned(r"CDELT2 must not be zero \(Sect. 8.2\). It is read as it is.", "NAXIS" => 2, "CDELT2" => 0)
        warned(r"CDELT1A must not be zero", "NAXIS" => 1, "CDELT1A" => 0.0; version = 'A')
        #  the rotation is deprecated, and is not with the matrix or the parameters, and has no version code
        w = warned(r"CROTAi is deprecated, and the PCi_j or CDi_j keywords should be used instead \(Sect. 8.2\)\.", "NAXIS" => 2, "CROTA2" => 30.0)
        @test w.crota == [0.0, 30.0]
        warned(r"CROTAi must not be used with the PCi_j, PVi_m, or PSi_m keywords \(Sect. 8.2, Table 22\)\. It is read as it is\.", "NAXIS" => 2, "CROTA2" => 30.0, "PC1_1" => 1.0)
        warned(r"CROTAi must not be used with the PCi_j, PVi_m, or PSi_m keywords", "NAXIS" => 2, "CROTA2" => 30.0, "PV1_1" => 1.0)
        warned(r"CROTAi must not be used with the PCi_j, PVi_m, or PSi_m keywords", "NAXIS" => 2, "CROTA2" => 30.0, "PS1_1" => "a")
        @test keywords("NAXIS" => 2, "CROTA2" => 30.0; version = 'A').crota == zeros(2)
        #  the parameters
        w = @test_logs keywords("NAXIS" => 2, "PV2_1" => 0.5f0, "PV2_0" => 1, "PV1_99" => -2.5, "PS1_0" => "table", "PS2_10" => "x")
        @test w.pv == Dict((2, 1) => 0.5, (2, 0) => 1.0, (1, 99) => -2.5) && w.ps == Dict((1, 0) => "table", (2, 10) => "x")
        #  the errors of the coordinates are not negative
        w = @test_logs keywords("NAXIS" => 2, "CRDER1" => 0.1, "CSYER2" => 0.2)
        @test w.crder == [0.1, 0.0] && w.csyer == [0.0, 0.2]
        warned(r"CRDER1 must not be negative \(Sect. 8.2\), but its value is -0.1\. It is read as it is\.", "NAXIS" => 1, "CRDER1" => -0.1)
        warned(r"CSYER1A must not be negative", "NAXIS" => 1, "CSYER1A" => -1; version = 'A')
    end

    @testset "types of the values" begin
        #  a value that is not of its type is a warning, and the keyword is the default value
        w = warned(r"CRPIX1 must be a floating-point number, but its value is \"x\"\. It is read as 0\.0\.", "NAXIS" => 1, "CRPIX1" => "x")
        @test w.crpix == [0.0]
        @test warned(r"CRVAL1 must be a floating-point number, but its value is true\. It is read as 0\.0\.", "NAXIS" => 1, "CRVAL1" => true).crval == [0.0]
        @test warned(r"CDELT1 must be a floating-point number, but its value is \"x\"\. It is read as 1\.0\.", "NAXIS" => 1, "CDELT1" => "x").cdelt == [1.0]
        @test warned(r"PC1_2 must be a floating-point number, but its value is \"x\"\. It is read as 0\.0\.", "NAXIS" => 2, "PC1_2" => "x").pc == [1.0 0; 0 1]
        @test warned(r"PC2_2 must be a floating-point number, but its value is \"x\"\. It is read as 1\.0\.", "NAXIS" => 2, "PC2_2" => "x").pc == [1.0 0; 0 1]
        warned(r"CD1_1 must be a floating-point number", "NAXIS" => 1, "CD1_1" => "x")
        warned(r"PV1_1 must be a floating-point number", "NAXIS" => 1, "PV1_1" => "x")
        warned(r"CROTA1 must be a floating-point number", "NAXIS" => 1, "CROTA1" => "x")
        warned(r"CRDER1 must be a floating-point number", "NAXIS" => 1, "CRDER1" => "x")
        @test warned(r"CTYPE1 must be a character string, but its value is 5\. It is read as \"\"\.", "NAXIS" => 1, "CTYPE1" => 5).ctype == [""]
        warned(r"CUNIT1 must be a character string", "NAXIS" => 1, "CUNIT1" => 5)
        warned(r"CNAME1 must be a character string", "NAXIS" => 1, "CNAME1" => 5)
        warned(r"PS1_1 must be a character string", "NAXIS" => 1, "PS1_1" => 5)
        warned(r"WCSNAME must be a character string", "WCSNAME" => 5)
        warned(r"LONPOLE must be a floating-point number, but its value is \"x\"\. It is read as nothing\.", "LONPOLE" => "x")
        warned(r"RADESYS must be a character string", "RADESYS" => 5)
        warned(r"EQUINOXA must be a floating-point number", "EQUINOXA" => "x"; version = 'A')
        #  the keywords that have no version code
        warned(r"DATE-OBS must be a character string, but its value is 5\. It is not used\.", "DATE-OBS" => 5)
        warned(r"MJD-OBS must be a floating-point number, but its value is \"x\"\. It is not used\.", "MJD-OBS" => "x")
        warned(r"OBSGEO-X must be a floating-point number", "OBSGEO-X" => "x")
        #  and a value that is a string is stripped
        @test keywords("NAXIS" => 1, "CTYPE1" => "FREQ    ", "CUNIT1" => " Hz ").ctype == ["FREQ"]
    end

    @testset "celestial" begin
        #  the reference frame is FK4 before the equinox 1984, FK5 after it, and ICRS if it has no equinox (Sect. 8.3)
        @test keywords("EQUINOX" => 1950.0).radesys == "FK4" && keywords("EQUINOX" => 2000).radesys == "FK5" && keywords("EQUINOX" => 1984.0).radesys == "FK5"
        @test keywords("EQUINOX" => 1950.0).equinox == 1950.0 && keywords("LATPOLE" => 90).latpole == 90.0
        #  and the equinox is that of the reference frame if it is not given (Calabretta & Greisen 2002, Sect. 3.1)
        @test keywords("RADESYS" => "FK4").equinox == 1950.0 && keywords("RADESYS" => "FK4-NO-E").equinox == 1950.0 && keywords("RADESYS" => "FK5").equinox == 2000.0
        @test isnothing(keywords("RADESYS" => "ICRS").equinox) && isnothing(keywords("RADESYS" => "GAPPT").equinox) && isnothing(keywords().equinox)
        @test keywords("RADESYS" => "FK5", "EQUINOX" => 1975.0).equinox == 1975.0
        @test keywords("EQUINOX" => 2000, "RADESYS" => "ICRS").radesys == "ICRS"
        @test keywords("EQUINOXA" => 1950, "RADESYSA" => "FK5"; version = 'A').radesys == "FK5"
        @test keywords("EQUINOXA" => 1950; version = 'A').radesys == "FK4" && keywords("EQUINOXA" => 1950).radesys == "ICRS"
        for system in ("ICRS", "FK5", "FK4", "FK4-NO-E", "GAPPT")
            @test @test_logs(keywords("RADESYS" => system)).radesys == system
        end
        warned(r"RADESYS must be one of ICRS, FK5, FK4, FK4-NO-E, or GAPPT \(Table 24 of the standard\), but its value is \"J2000\"\. It is read as it is\.", "RADESYS" => "J2000")
        warned(r"EQUINOX must not be negative \(Sect. 8.3\), but its value is -1\.0\. It is read as it is\.", "EQUINOX" => -1.0)
        warned(r"EQUINOXA must not be negative", "EQUINOXA" => -1.0; version = 'A')
        #  the deprecated keywords are read for the primary description, with a warning
        w = @test_logs (:warn, r"EPOCH is deprecated, and EQUINOX should be used instead") (:warn, r"RADECSYS is deprecated, and RADESYS should be used instead") keywords("EPOCH" => 1950.0, "RADECSYS" => "FK4-NO-E")
        @test w.equinox == 1950.0 && w.radesys == "FK4-NO-E"
        @test @test_logs((:warn, r"RESTFREQ is deprecated, and RESTFRQ should be used instead"), keywords("RESTFREQ" => 1.4e9)).restfrq == 1.4e9
        @test isnothing(keywords("EPOCH" => 1950.0; version = 'A').equinox) && isequal(wcsversions(cards("EPOCH" => 1950.0)), [' '])
        @test keywords("EPOCH" => 1950.0, "EQUINOX" => 2000.0).equinox == 2000.0
        #  the date of the observation, which is the Modified Julian Date of the date, if the header has a DATE-OBS only
        w = @test_logs keywords("DATE-OBS" => "2000-01-01T12:00:00")
        @test w.dateobs == "2000-01-01T12:00:00" && w.mjdobs == 51544.5
        @test keywords("DATE-OBS" => "2000-01-01T12:00:00", "MJD-OBS" => 51000.0).mjdobs == 51000.0
        @test keywords("MJD-OBS" => 51000).mjdobs == 51000.0 && isnothing(keywords("MJD-OBS" => 51000).dateobs)
        @test isnothing(keywords("DATE-OBS" => "01/01/00").mjdobs) && keywords("DATE-OBS" => "01/01/00").dateobs == "01/01/00"
    end

    @testset "dates" begin
        #  the Modified Julian Date of the dates of the standard (Sect. 9.1.1)
        mjd(text) = FITSFiles.datetomjd(text)
        @test mjd("2000-01-01") == 51544.0 && mjd("2000-01-01T00:00:00") == 51544.0 && mjd("2000-01-01T12:00:00") == 51544.5
        @test mjd("1858-11-17") == 0.0 && mjd("1858-11-17T06:30:00.0") == 0.2708333333333333 && mjd("1858-11-16") == -1.0
        @test mjd("2000-02-29") == 51603.0 && mjd("2000-03-01") == 51604.0 && mjd("1900-03-01") == 15079.0 && mjd("2024-12-31T23:59:59.5") ≈ 60675.99999421296
        @test mjd(" 2000-01-01 ") == 51544.0 && mjd("-0001-01-01") == mjd("-0001-01-01")
        for text in ("01/01/00", "2000-13-01", "2000-00-01", "2000-01-32", "2000-01-00", "2000/01/01", "2000-01-01T12:00", "x", "")
            @test isnothing(mjd(text))
        end
    end

    @testset "spectral" begin
        w = @test_logs keywords("RESTFRQ" => 1.42e9, "RESTWAV" => 0.21, "SPECSYS" => "LSRK", "SSYSOBS" => "BARYCENT", "SSYSSRC" => "GALACTOC", "VELOSYS" => 1.0e3,
            "ZSOURCE" => 0.01, "VELANGL" => 45, "OBSGEO-X" => 1.0e6, "OBSGEO-Y" => 2.0e6, "OBSGEO-Z" => 3.0e6, "MJD-AVG" => 55000.5, "DATE-AVG" => "2009-06-18T12:00:00")
        @test w.restfrq == 1.42e9 && w.restwav == 0.21 && w.specsys == "LSRK" && w.ssysobs == "BARYCENT" && w.ssyssrc == "GALACTOC"
        @test w.velosys == 1.0e3 && w.zsource == 0.01 && w.velangl == 45.0 && w.obsgeo == (1.0e6, 2.0e6, 3.0e6) && w.mjdavg == 55000.5 && w.dateavg == "2009-06-18T12:00:00"
        #  the position is the three coordinates
        @test isnothing(keywords("OBSGEO-X" => 1.0, "OBSGEO-Y" => 2.0).obsgeo)
        for system in ("TOPOCENT", "GEOCENTR", "BARYCENT", "HELIOCEN", "LSRK", "LSRD", "GALACTOC", "LOCALGRP", "CMBDIPOL", "SOURCE")
            @test @test_logs(keywords("SPECSYS" => system, "SSYSOBS" => system)).specsys == system
        end
        @test @test_logs(keywords("SSYSSRC" => "LSRD")).ssyssrc == "LSRD"
        warned(r"SPECSYS must be one of TOPOCENT, GEOCENTR, BARYCENT, HELIOCEN, LSRK, LSRD, GALACTOC, LOCALGRP, CMBDIPOL, or SOURCE \(Table 27 of the standard\), but its value is \"LSR\"\. It is read as it is\.", "SPECSYS" => "LSR")
        warned(r"SSYSOBSA must be one of", "SSYSOBSA" => "x"; version = 'A')
        warned(r"SSYSSRC must be one of TOPOCENT, GEOCENTR, BARYCENT, HELIOCEN, LSRK, LSRD, GALACTOC, LOCALGRP, or CMBDIPOL \(Table 27 of the standard\), but its value is \"SOURCE\"", "SSYSSRC" => "SOURCE")
    end

    @testset "headers" begin
        #  the HDUs that have an array have the keywords verified: they are warned when they are made or read, and an error when they are written
        for type in (Primary, Image)
            data = ones(Int16, 2, 2)
            @test_logs (:warn, r"CDELT1 must not be zero") match_mode = :any HDU(type, data, cards("CDELT1" => 0.0, "CTYPE1" => "RA---TAN"))
            hdu = @test_logs (:warn, r"CDELT1 must not be zero") match_mode = :any HDU(type, data, cards("CDELT1" => 0.0))
            @testthrows ArgumentError r"CDELT1 must not be zero \(Sect. 8.2\)\. Use strict = false to write it as it is\.$" write(IOBuffer(), hdu)
            io = IOBuffer()
            @test_logs (:warn, r"CDELT1 must not be zero") match_mode = :any write(io, hdu; strict = false)
            again = @test_logs (:warn, r"CDELT1 must not be zero") match_mode = :any read(IOBuffer(take!(io)), HDU)
            @test (@test_logs (:warn, r"CDELT1 must not be zero") wcskeywords(again)).cdelt[1] == 0.0
            #  a header that is standard is read and written as it is
            hdu = @test_logs HDU(type, data, cards("CTYPE1" => "RA---TAN", "CTYPE2" => "DEC--TAN", "CDELT1" => -1.0, "CDELT2" => 1.0))
            @test hdu isa HDU{type} && wcsversions(hdu) == [' '] && wcskeywords(hdu).ctype == ["RA---TAN", "DEC--TAN"]
            @test read(IOBuffer(let io = IOBuffer(); write(io, hdu); take!(io) end), HDU) isa HDU{type}
        end
    end
end
