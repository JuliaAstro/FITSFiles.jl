@testset "FITS" begin

    #  test fits with IO type


    #  test fits with fieldnames


    #  test fits with scale keyword


    #  test fits with record keyword



    ####    Test the structure of a file (Sects. 3.1 and 3.4.3)

    @testset "file structure" begin
        primary, image = HDU(Primary, Int16[1 2 3; 4 5 6]), HDU(Image, Float32[1.5 2.5; -1 7])
        table, empty = HDU(Bintable, (a = Int32[1, 2, 3], b = [1.5, 2.5, 3.5])), HDU(Primary)
        #  the files that are read are not all standard, so the HDUs are written with the check turned off, as they are read (see `problem`)
        written(hdus; check = false) = (buffer = IOBuffer(); write(buffer, hdus; check); take!(buffer))
        first_ = r"The first HDU of a FITS file must be the primary HDU, which has SIMPLE \(Sect. 3.1\)"
        later(j) = Regex("HDU $j of a FITS file has SIMPLE, but only the first HDU is a primary HDU")

        #  a primary HDU, with or without data, is followed by extensions, in any order
        for hdus in ([primary], [empty], [primary, image], [empty, image, table], [primary, table, image, table])
            bytes = @test_logs written(hdus)
            file = @test_logs fits(IOBuffer(bytes))
            @test length(file) == length(hdus) && typeof.(file) == typeof.(hdus)
        end
        #  the data of the HDUs are read from a buffer, where an HDU is read from the beginning of the next
        file = fits(IOBuffer(written([primary, image, table])))
        @test file[1].data == [1 2 3; 4 5 6] && file[2].data == [1.5 2.5; -1 7]
        @test file[3].data.a == [1, 2, 3] && file[3].data.b == [1.5, 2.5, 3.5]
        mktemp() do path, io
            write(io, [primary, image, table])
            close(io)
            @test_logs fits(path)
        end

        #  the first HDU is the primary HDU, and the HDUs after it are not
        for (hdus, message) in (([image], first_), ([image, table], first_), ([table, image], first_),
            ([primary, primary], later(2)), ([empty, image, primary], later(3)), ([primary, empty], later(2)))
            bytes = @test_logs (:warn, message) written(hdus)
            @test length(@test_logs((:warn, message), fits(IOBuffer(bytes)))) == length(hdus)
        end
        @test_logs (:warn, first_) (:warn, later(2)) written([image, primary])
        @test_logs (:warn, later(2)) (:warn, later(3)) written([primary, primary, empty])
        #  the HDUs are written and read as they are
        bytes = @test_logs (:warn, first_) written([image, table])
        file = @test_logs (:warn, first_) fits(IOBuffer(bytes))
        @test typeof.(file) == [typeof(image), typeof(table)]
        mktemp() do path, io
            @test_logs (:warn, later(2)) write(io, [primary, primary]; check = false)
            close(io)
            @test_logs (:warn, later(2)) fits(path)
        end

        #  an HDU of a file that does not conform is a primary HDU, since its header begins with SIMPLE
        simplef = rpad("SIMPLE  =                    F", 80)
        header = join(rpad.([simplef[1:end], "BITPIX  =                    8", "NAXIS   =                    0", "END"], 80))
        bytes = Vector{UInt8}(codeunits(rpad(header, 2880)))
        file = @test_logs (:warn, r"SIMPLE is F") fits(IOBuffer(bytes))
        @test length(file) == 1 && file[1] isa HDU{FITSFiles.Conform}
        extension = @test_logs (:warn, first_) written([image])
        @test_logs (:warn, r"SIMPLE is F") fits(IOBuffer([bytes; extension]))
        #  a file does not have to have HDUs
        @test isempty(@test_logs fits(IOBuffer(UInt8[])))

        #  the HDUs are written to a file by its name, and are the HDUs that are read from it
        mktemp() do path, io
            close(io)
            @test_logs write(path, [primary, image, table])
            file = @test_logs fits(path)
            @test typeof.(file) == [typeof(primary), typeof(image), typeof(table)]
            @test file[1].data == [1 2 3; 4 5 6] && file[2].data == [1.5 2.5; -1 7] && file[3].data.a == [1, 2, 3]
            #  the keywords are the keywords of the write of the HDUs
            @test_logs write(path, [empty, image]; checksum = true)
            @test_logs fits(path; checksum = true)
            #  and the file is verified like a vector
            @test_logs (:warn, first_) write(path, [image, table]; check = false)
            @test length(@test_logs((:warn, first_), fits(path))) == 2
        end
    end

    ####    Test the names of the extensions (Sect. 4.4.2.6)    ####

    @testset "extension names" begin
        data = Int16[1 2]
        extension(cards...) = HDU(Image, data, Card{<:Any}[cards...])
        sci, sci2 = extension(Card("EXTNAME", "SCI")), extension(Card("EXTNAME", "SCI"), Card("EXTVER", 2))
        #  the files that are read are not all standard, so the HDUs are written with the check turned off, as they are read (see `problem`)
        written(hdus; check = false) = (buffer = IOBuffer(); write(buffer, hdus; check); take!(buffer))
        captured(f) = mktemp() do path, io
            redirect_stdout(f, io)
            close(io)
            read(path, String)
        end

        #  the name, the version, and the level, with the values of the standard if the keywords are absent
        plain = HDU(Image, data)
        @test (FITSFiles.extname(plain), FITSFiles.extver(plain), FITSFiles.extlevel(plain)) == ("", 1, 1)
        @test (FITSFiles.extname(sci), FITSFiles.extver(sci), FITSFiles.extlevel(sci)) == ("SCI", 1, 1)
        hdu = extension(Card("EXTNAME", "ERR   "), Card("EXTVER", 3), Card("EXTLEVEL", 2))
        @test (FITSFiles.extname(hdu), FITSFiles.extver(hdu), FITSFiles.extlevel(hdu)) == ("ERR", 3, 2)

        #  the version is the version of the HDU that is displayed, and is 1 if it is absent
        for (hdu, version) in ((plain, 1), (sci, 1), (sci2, 2), (hdu, 3))
            shown = sprint(show, MIME("text/plain"), hdu)
            @test occursin(Regex("Image\\s+[A-Z]*\\s+$version\\s+\\d+\\s+Int16"), shown)
            @test occursin(Regex("Image\\s+[A-Z]*\\s+$version\\s+\\d+\\s+Int16"), captured(() -> FITSFiles.info(hdu, 2)))
        end
        shown = sprint(show, MIME("text/plain"), HDU[HDU(Primary, data), sci, sci2])
        @test occursin(r"2\s+Image\s+SCI\s+1\s", shown) && occursin(r"3\s+Image\s+SCI\s+2\s", shown)
        @test occursin(r"3\s+Image\s+SCI\s+2\s", captured(() -> FITSFiles.info(HDU[HDU(Primary, data), sci, sci2])))

        #  an HDU is found by its name, without regard to the case, and by its version
        hdus = HDU[HDU(Primary, data), sci, sci2, extension(Card("EXTNAME", "ERR"))]
        @test hdus["SCI"] === sci && hdus["sci"] === sci && hdus[:SCI] === sci
        @test hdus["SCI", 1] === sci && hdus["SCI", 2] === sci2 && hdus["err", 1] === hdus[4] && hdus[:sci, 2] === sci2
        @test_throws KeyError("NONE") hdus["NONE"]
        @test_throws KeyError(("SCI", 3)) hdus["SCI", 3]
        @test_throws KeyError(("ERR", 2)) hdus["ERR", 2]

        #  the combination of the type, the name, the version, and the level is unique, as is recommended
        repeated = r"HDU 3 of a FITS file has the same type IMAGE, EXTNAME \"SCI\", EXTVER 1, and EXTLEVEL 1 as HDU 2 \(Sect. 4.4.2.6\)"
        for hdus in (HDU[HDU(Primary, data), sci, sci2], HDU[HDU(Primary, data), sci, extension(Card("EXTNAME", "SCI"), Card("EXTLEVEL", 2))],
            HDU[HDU(Primary, data), sci, HDU(Bintable, (a = Int32[1],), Card{<:Any}[Card("EXTNAME", "SCI")])],
            HDU[HDU(Primary, data), sci, plain, plain], HDU[HDU(Primary, data), plain, plain])
            bytes = @test_logs written(hdus)
            @test length(@test_logs(fits(IOBuffer(bytes)))) == length(hdus)
        end
        for hdus in (HDU[HDU(Primary, data), sci, extension(Card("EXTNAME", "SCI"), Card("EXTVER", 1), Card("EXTLEVEL", 1))],
            HDU[HDU(Primary, data), sci, extension(Card("EXTNAME", "SCI   "))])
            bytes = @test_logs (:warn, repeated) written(hdus)
            @test length(@test_logs((:warn, repeated), fits(IOBuffer(bytes)))) == 3
        end
        #  the primary array is equivalent to an IMAGE extension, and a table of the same name is not
        primary = HDU(Primary, data, Card{<:Any}[Card("EXTNAME", "SCI")])
        @test_logs (:warn, r"HDU 2 of a FITS file has the same type IMAGE, EXTNAME \"SCI\", EXTVER 1, and EXTLEVEL 1 as HDU 1") written(HDU[primary, sci])
        #  random groups are not an IMAGE, so an IMAGE extension and a table of the same name are not repeats of them
        groups = HDU(Random, (a = Int16[1, 3], data = Int16[10 11 12; 20 21 22]), Card{<:Any}[Card("EXTNAME", "SCI")])
        @test_logs written(HDU[groups, sci])
        @test_logs written(HDU[groups, HDU(Bintable, (a = Int32[1],), Card{<:Any}[Card("EXTNAME", "SCI")])])
        #  and only the keywords that are there are compared
        named = extension(Card("EXTVER", 2))
        @test_logs written(HDU[HDU(Primary, data), named, extension(Card("EXTVER", 3))])
        @test_logs (:warn, r"HDU 3 of a FITS file has the same type IMAGE, EXTNAME \"\", EXTVER 2, and EXTLEVEL 1 as HDU 2") written(HDU[HDU(Primary, data), named, named])
    end

    ####    Test the inheritance of the primary header (Sect. 4.4.2.6 and Appendix K)    ####

    @testset "inheritance of the primary header" begin
        #  a null primary HDU with keywords to inherit, and keywords that are not inherited
        nullprimary = HDU(Primary, missing, Card{<:Any}[Card("EXTEND", true), Card("OBSERVER", "Hubble"), Card("TELESCOP", "HST"), Card("BSCALE", 2.0),
            Card("DATASUM", "123"), Card("CHECKSUM", "abc"), Card("COMMENT", "a note"), Card("HISTORY", "a step"), Card("DATE-OBS", "2020-01-01")])
        image(cards...) = HDU(Image, Int16[1 2], Card{<:Any}[cards...])
        inheriting, own, noinherit, plain = image(Card("INHERIT", true)), image(Card("INHERIT", true), Card("OBSERVER", "Me"), Card("BSCALE", 1.0)),
            image(Card("INHERIT", false)), image()
        hdus = HDU[nullprimary, inheriting, own, noinherit, plain]

        #  the keywords of the primary HDU are looked up after those of the extension, without regard to the case of the key
        @test hdus[2, "OBSERVER"] == "Hubble" && hdus[2, "telescop"] == "HST" && hdus[2, "DATE-OBS"] == "2020-01-01" && hdus[2, "BSCALE"] == 2.0
        @test get(hdus, 2, "OBSERVER", "") == "Hubble" && haskey(hdus, 2, "observer")
        @test get(hdus, 2, "FILTER", "none") == "none" && !haskey(hdus, 2, "FILTER")
        @test_throws KeyError("FILTER") hdus[2, "FILTER"]

        #  the keyword of the extension has priority
        @test hdus[3, "OBSERVER"] == "Me" && hdus[3, "BSCALE"] == 1.0 && hdus[3, "TELESCOP"] == "HST"

        #  an extension that has INHERIT = F, or no INHERIT, does not inherit, and neither does the primary HDU
        for j in (4, 5)
            @test !haskey(hdus, j, "OBSERVER") && get(hdus, j, "OBSERVER", missing) === missing
            @test_throws KeyError("OBSERVER") hdus[j, "OBSERVER"]
        end
        @test hdus[1, "OBSERVER"] == "Hubble" && !haskey(hdus, 1, "FILTER")

        #  the keywords of the primary array, the checksums, and the commentary cards are not inherited, but those of the extension are found
        for key in ("SIMPLE", "EXTEND", "DATASUM", "CHECKSUM", "COMMENT", "HISTORY")
            @test haskey(nullprimary.cards, key) && !haskey(hdus, 2, key)
        end
        @test hdus[2, "BITPIX"] == 16 && hdus[2, "NAXIS"] == 2 && hdus[2, "NAXIS2"] == 2 && rstrip(hdus[2, "XTENSION"]) == "IMAGE"
        #  the axes of a primary array, and the keywords of random groups, are not inherited, either
        arrayprimary = HDU(Primary, reshape(Int16[1, 2, 3, 4, 5, 6, 7, 8], 2, 2, 2), Card{<:Any}[Card("OBSERVER", "Hubble")])
        groups = HDU(Random, (a = Int16[1, 3], data = Int16[10 11 12; 20 21 22]), Card{<:Any}[Card("OBSERVER", "Hubble")])
        for primary in (arrayprimary, groups)
            file = HDU[primary, inheriting]
            @test file[2, "OBSERVER"] == "Hubble" && !haskey(file, 2, "NAXIS3") && !haskey(file, 2, "GROUPS") && get(file, 2, "NAXIS3", 0) == 0
        end
        @test haskey(arrayprimary.cards, "NAXIS3") && haskey(groups.cards, "GROUPS")

        #  the HDUs are not changed, so what is written is what was read, with no inherited cards in the extension
        @test !haskey(inheriting.cards, "OBSERVER") && !haskey(nullprimary.cards, "INHERIT")
        buffer = IOBuffer()
        write(buffer, hdus)
        bytes = take!(buffer)
        again = fits(IOBuffer(bytes))
        @test again[2, "OBSERVER"] == "Hubble" && !haskey(again[2].cards, "OBSERVER")
        buffer = IOBuffer()
        write(buffer, again)
        @test take!(buffer) == bytes

        #  INHERIT should only be used with a null primary array (Appendix K), which is a warning when the file is written and when it is read, and not an error
        arrayed = HDU[arrayprimary, inheriting, noinherit, own]
        warning = r"HDU 2 of a FITS file has INHERIT = T, but the primary HDU has an array, whose NAXIS is 3"
        buffer = IOBuffer()
        @test_logs (:warn, warning) (:warn, r"HDU 4 of a FITS file has INHERIT = T, but the primary HDU has an array, whose NAXIS is 3") write(buffer, arrayed)
        @test_logs (:warn, warning) (:warn, r"HDU 4 of a FITS file has INHERIT = T") fits(IOBuffer(take!(buffer)))
        #  and no warning for a null primary array, for an extension that does not inherit, or for a primary HDU that is the only HDU
        @test_logs write(IOBuffer(), hdus)
        @test_logs write(IOBuffer(), HDU[arrayprimary, noinherit, plain])
        @test_logs write(IOBuffer(), HDU[arrayprimary])

        #  the WCSs of an extension that inherits use the keywords of the observation of the primary header, and not those of the axes
        observed = HDU(Primary, missing, Card{<:Any}[Card("RADESYS", "FK4"), Card("EQUINOX", 1950.0), Card("DATE-OBS", "2020-01-01"), Card("TIMESYS", "TT"), Card("MJDREF", 55197.0)])
        sky(cards...) = HDU(Image, Int16[1 2; 3 4], Card{<:Any}[cards...,
            Card("CTYPE1", "RA---TAN"), Card("CTYPE2", "DEC--TAN"), Card("CRPIX1", 1.0), Card("CRPIX2", 1.0), Card("CRVAL1", 10.0), Card("CRVAL2", 20.0),
            Card("CDELT1", -0.1), Card("CDELT2", 0.1)])
        skies = HDU[observed, sky(Card("INHERIT", true)), sky(Card("INHERIT", true), Card("RADESYS", "ICRS")), sky(Card("INHERIT", false)), sky()]
        buffer = IOBuffer()
        write(buffer, skies)
        bytes = take!(buffer)
        file = fits(IOBuffer(bytes))
        wcs(hdu) = hdu.wcs.default
        @test (wcs(file[2]).radesys, wcs(file[2]).equinox, wcs(file[2]).dateobs) == ("FK4", 1950.0, "2020-01-01")
        @test wcs(file[2]).time["TIMESYS"] == "TT" && wcs(file[2]).time["MJDREF"] == 55197.0
        #  the keyword of the extension has priority, and the other extensions do not inherit
        @test wcs(file[3]).radesys == "ICRS" && wcs(file[3]).dateobs == "2020-01-01"
        for j in (4, 5)
            @test wcs(file[j]).radesys != "FK4" && wcs(file[j]).equinox != 1950.0 && isnothing(wcs(file[j]).dateobs) && !haskey(wcs(file[j]).time, "TIMESYS")
        end
        #  the cards of the axes are the extension's, and the keywords of an axis are not inherited
        @test wcs(file[2]).crval == [10.0, 20.0]
        for key in ("CTYPE1", "CRVAL2", "PC1_2", "PV2_1", "CD1_1", "CROTA2", "WCSAXES", "WCSAXESA", "LONPOLE", "LATPOLEA", "DVERR", "A_2_0", "WAT1_001")
            @test !FITSFiles.inheritswcs(key)
        end
        for key in ("RADESYS", "EQUINOXA", "SPECSYSB", "VELOSYS", "EPOCH", "DATE-OBS", "MJD-AVG", "OBSGEO-X", "TIMESYS", "MJDREFI", "DATE-BEG")
            @test FITSFiles.inheritswcs(key)
        end
        #  the WCSs that inherit are not written to the extension, so a file is written as it was read, and the extension has its own cards only
        @test !any(haskey(file[2].cards, key) for key in ("RADESYS", "EQUINOX", "DATE-OBS", "TIMESYS", "MJDREF"))
        buffer = IOBuffer()
        write(buffer, file)
        @test take!(buffer) == bytes
        #  an extension that is written alone has the keywords that its WCSs inherited, so that they are the same when it is read
        alone = HDU[HDU(Primary, missing), file[2]]
        buffer = IOBuffer()
        write(buffer, alone)
        written = fits(IOBuffer(take!(buffer)))
        @test written[2].cards["RADESYS"] == "FK4" && written[2].cards["DATE-OBS"] == "2020-01-01" && (wcs(written[2]).radesys, wcs(written[2]).equinox) == ("FK4", 1950.0)

        #  a file whose first HDU is not a primary HDU has nothing to inherit
        extensions = HDU[inheriting, own]
        @test !haskey(extensions, 1, "OBSERVER") && !haskey(extensions, 2, "TELESCOP") && extensions[2, "OBSERVER"] == "Me"
        @test_throws BoundsError hdus[6, "OBSERVER"]
    end

    ####    Test the special records after the last HDU (Sect. 3.5)    ####

    @testset "Special records" begin
        #  the files that are read are not all standard, so the HDUs are written with the check turned off, as they are read (see `problem`)
        written(hdus; check = false) = (io = IOBuffer(); write(io, hdus; check); take!(io))
        primary, image = HDU(Primary, Int16[1 2 3; 4 5 6]), HDU(Image, Float32[1.5 2.5; -1 7])
        bytes = written(HDU[primary, image])
        #  the HDUs of a file that ends with the last of them are read without a warning
        @test length(@test_logs fits(IOBuffer(bytes))) == 2
        #  and the blocks that follow the last HDU, whatever they are, are special records, which are not read
        for extra in (zeros(UInt8, 2880), fill(UInt8('x'), 2880), zeros(UInt8, 3 * 2880), fill(UInt8(' '), 100),
            [codeunits(rpad("JUNK = 3", 2880)); zeros(UInt8, 12)])
            file = @test_logs (:warn, "The $(length(extra)) bytes after HDU 2 of the file are special records (Sect. 3.5 of " *
                "the standard), because they do not begin with XTENSION. They are not read, and are not written.") fits(IOBuffer([bytes; extra]))
            @test length(file) == 2 && file[1] isa HDU{Primary} && file[2] isa HDU{Image}
            @test file[2].data == Float32[1.5 2.5; -1 7]
        end
        #  as they are for a file that is opened
        mktemp() do path, io
            write(io, [bytes; zeros(UInt8, 2880)]); close(io)
            file = @test_logs (:warn, r"The 2880 bytes after HDU 2 of the file are special records") fits(path)
            @test length(file) == 2 && file[2].data == Float32[1.5 2.5; -1 7]
        end
        #  the first HDU is always read, and an HDU that begins with SIMPLE is an HDU in the wrong place, and not a record
        twoprimaries = @test_logs (:warn, r"HDU 2 of a FITS file has SIMPLE") written(HDU[primary, primary])
        @test length(@test_logs((:warn, r"HDU 2 of a FITS file has SIMPLE"), fits(IOBuffer(twoprimaries)))) == 2
        @test_throws ArgumentError fits(IOBuffer(zeros(UInt8, 2880)))
    end

    ####    Test the vectors of HDUs of one type of HDU, e.g., the `Vector{HDU{Primary}}` of `[HDU(data, cards)]`    ####

    @testset "concrete vectors of HDUs" begin
        data = reshape(Float32[1:100;], 5, 20)
        cards = Card{<:Any}[Card("FLTKEY", 1.0, "floating point keyword"), Card("STRKEY", "string value")]
        hdus = [HDU(data, cards)]
        @test hdus isa Vector{HDU{Primary}}
        scimage = HDU(Image, data, Card{<:Any}[Card("EXTNAME", "SCI")])

        #  a vector of one type of HDU is written to a file and to a buffer, whichever the type is, and read as it was written
        path = joinpath(mktempdir(), "roundtrip.fits")
        write(path, hdus)
        back = fits(path)
        @test length(back) == 1 && back[1] isa HDU{Primary} && back[1].data == data
        io = IOBuffer()
        write(io, hdus)
        seekstart(io)
        @test fits(io)[1].data == data
        write(path, [HDU(data, cards), HDU(Image, data, cards)])
        back = fits(path)
        @test FITSFiles.typeofhdu.(back) == [Primary, Image] && back[2].data == data
        #  a vector of the same type that is not a Vector, e.g., a view, is written too, and the keywords of the write are those of the HDU
        io = IOBuffer()
        write(io, view(HDU[HDU(data, cards), scimage], 1:2))
        @test fits(IOBuffer(take!(io)))[2].data == data
        io = IOBuffer()
        write(io, view([HDU(data, cards)], 1:1); checksum = true)
        @test haskey(fits(IOBuffer(take!(io)))[1].cards, "CHECKSUM")
        write(path, [HDU(data, cards)]; checksum = true)
        @test haskey(fits(path)[1].cards, "CHECKSUM")

        #  the functions of the vectors of HDUs are for the vectors of one type of HDU, as they are for the vector of HDU
        images = [scimage]
        @test images isa Vector{HDU{Image}}
        for vector in (images, HDU[scimage], view(HDU[scimage], 1:1))
            @test haskey(vector, Image) && !haskey(vector, Primary)
            @test vector[Image] === scimage && vector["SCI"] === scimage && vector["SCI", 1] === scimage
            @test_throws KeyError vector[Primary]
            @test_throws KeyError vector["OTHER"]
            @test get(vector, "SCI") === scimage && isnothing(get(vector, "OTHER"))
            @test get(vector, "OTHER", "sci") === scimage
            @test get(vector, ["SCI", "OTHER"], ["x", "y"]) == [scimage, nothing] && get(vector, ("OTHER",), ("sci",)) == [scimage]
            @test findfirst("EXTNAME", vector) === findfirst("EXTNAME", HDU[scimage])
            @test findfirst("EXTNAME", vcat(vector, [HDU(Image, data, Card{<:Any}[Card("EXTNAME", "extname")])])) == 2
        end
        #  get is the first HDU of the name, and the fallback name is only for a name that has no HDU, also in a list of names; the lengths of the names and the fallbacks are the same,
        #  and the indexes of an array are those of Base.get, which is not ambiguous with the method for names
        errimage = HDU(Image, data, Card{<:Any}[Card("EXTNAME", "ERR")])
        second = HDU(Image, data .+ Int16(1), Card{<:Any}[Card("EXTNAME", "sci")])
        many = HDU[HDU(data, cards), scimage, errimage, second]
        @test get(many, "SCI") === scimage && get(many, "sci", "ERR") === scimage && get(many, :SCI, :ERR) === scimage
        @test get(many, "OTHER", "ERR") === errimage && isnothing(get(many, "OTHER", "NONE")) && isnothing(get(many, "OTHER"))
        @test get(many, ["SCI", "OTHER", "ERR"], ["ERR", "ERR", "SCI"]) == [scimage, errimage, errimage]
        @test get(many, ("OTHER", :SCI), ("SCI", :ERR)) == [scimage, scimage] && get(many, String[], String[]) == []
        @test_throws DimensionMismatch get(many, ["SCI", "ERR"], ["ERR"])
        @test get(many, (2,), (0,)) === scimage && get(many, (99,), (0,)) == (0,)
        @test sprint(show, MIME("text/plain"), images) == sprint(show, MIME("text/plain"), HDU[scimage])
        @test occursin("Image", sprint(show, MIME("text/plain"), images)) && occursin("SCI", sprint(show, MIME("text/plain"), images))
        @test sprint(show, MIME("text/plain"), hdus) == sprint(show, MIME("text/plain"), HDU[HDU(data, cards)])
        @test_nowarn redirect_stdout(devnull) do; info(images); info(hdus); end
        #  the vectors of HDUs that are the types of HDU of a file are those of the vector of HDU
        file = fits(IOBuffer(let io = IOBuffer(); write(io, [HDU(data, cards), scimage]); take!(io) end))
        @test haskey(file, Image) && file["SCI"].data == data && file[Image].data == data
    end

    ####    Test the data that are not read, which a file is scanned for, and are copied as they are when they are written    ####

    @testset "lazy data" begin
        dir = mktempdir()
        primary, image = HDU(Primary, Int16[1 2 3; 4 5 6]), HDU(Image, Float32[1.5 2.5; -1 7])
        table = HDU(Table, (a = [1, 22], b = [2.5, -3.25], c = ["xy", "z"]), Card{<:Any}[Card("EXTNAME", "CAT")])
        bintable = HDU(Bintable, (a = Int32[1, 2, 3], b = [1.5, 2.5, 3.5], c = ["x", "yy", "zzz"], v = [[1.0], [2.0, 3.0], Float64[]]))
        groups = HDU(Random, (a = Int16[1, 3], data = Int16[10 11 12; 20 21 22]))
        islazy(hdu) = getfield(hdu, :data) isa FITSFiles.LazyArray
        bytesof(hdus; kwds...) = (io = IOBuffer(); write(io, hdus; kwds...); take!(io))
        newfile(name, hdus) = (path = joinpath(dir, name); write(path, hdus); path)

        #  the data of the HDUs of a file are not read, and are written as they are in the file, whatever the type of HDU is
        for (name, hdus) in (("a.fits", [primary, image, table, bintable]), ("b.fits", [groups]), ("c.fits", [HDU(Primary), table]))
            path = newfile(name, hdus)
            lazy = fits(path)
            @test count(islazy, lazy) == count(hdu -> !ismissing(getfield(hdu, :data)), lazy) && any(islazy, lazy)
            original = read(path)
            @test bytesof(lazy) == original
            other = joinpath(dir, "copy_" * name)
            write(other, lazy)
            @test read(other) == original
            #  the data are the data that were written, and are not changed by being written
            @test fits(other)[end].data == fits(IOBuffer(original))[end].data
            #  the checksums are those of the data that are read
            eager = fits(IOBuffer(original))
            @test bytesof(lazy; checksum = true) == bytesof(eager; checksum = true)
        end

        #  the HDUs of a file are scanned without reading their data, and the size is that of the header
        path = newfile("d.fits", [primary, HDU(Image, reshape(Float32[1:6;], 3, 2))])
        lazy = fits(path)
        @test islazy(lazy[2]) && size(lazy[2]) == (3, 2)
        #  the fill after data that are not read is that of the file, whatever it is, with a warning, so the file is written as it was read,
        #  and data that are read at once are written with the fill of the type of HDU, unless they are those of a table, whose bytes are kept
        for hdus in ([primary], [HDU(Primary), table]), access in (:lazy, :mapped, :memory)
            path = newfile("e.fits", hdus)
            bytes = read(path)
            correct = copy(bytes)
            bytes[end] = 0x55
            bytes[end-7] = 0xaa
            write(path, bytes)
            kept = access != :memory || last(hdus) === table
            file = @test_logs (:warn, kept ? r"and the fill is written as it is\." : r"and the fill is not kept") fits(path; access)
            @test bytesof(file) == (kept ? bytes : correct)
        end

        #  the data that are accessed are read once, and are kept, so that a change to them is not lost, and is written from memory, with the other
        #  HDUs, that are not accessed, copied from the file
        kept = newfile("kept.fits", [primary, image, table])
        original = read(kept)
        file = fits(kept)
        @test file[1].data === file[1].data && file[3].data.a === file[3].data.a
        @test islazy(file[1]) && bytesof(file) == original
        file[1].data[1, 2] = 99
        file[3].data.a[1] = 7
        changed = fits(IOBuffer(bytesof(file)))
        @test changed[1].data == [1 99 3; 4 5 6] && changed[3].data.a == [7, 22]
        @test changed[2].data == image.data && changed[3].data.b == table.data.b
        #  (the data of random groups are kept too)
        file = fits(newfile("kept_groups.fits", [groups]))
        @test file[1].data.data === file[1].data.data
        file[1].data.data[1, 2] = 0
        @test fits(IOBuffer(bytesof(file)))[1].data.data[1, 2] == 0
        file = fits(kept)
        file[1].data[1, 2] = 99
        #  (the file that is written is of the data that were changed, and the HDU is read from the file that was written, whatever access)
        other = joinpath(dir, "kept_copy.fits")
        write(other, file)
        @test read(other) == bytesof(file) && fits(other)[1].data == changed[1].data
        #  the file is written again with the data that were changed, which are not read again, and the changes can be made again
        file[1].data[1, 2] = 2
        @test bytesof(file[1:1]) == bytesof([primary])
        #  data that are accessed and are not changed are copied from the file as they are, with the fill that the file has, and the data that are
        #  accessed with a changed header are written from memory
        for hdus in ([primary], [HDU(Primary), table])
            path = newfile("fill.fits", hdus)
            bytes = read(path)
            bytes[end] = 0x55
            write(path, bytes)
            file = @test_logs (:warn, r"and the fill is written as it is\.") fits(path)
            @test file[end].data == fits(IOBuffer(bytes))[end].data && bytesof(file) == bytes
            data = file[end].data
            data isa AbstractArray ? (data[1] = 0) : (data.a[1] = 5)
            @test bytesof(file) != bytes && bytes[end] == 0x55 && bytesof(file)[end] == (file[end] isa HDU{Primary} ? 0x00 : 0x20)
        end
        path = newfile("fill.fits", [primary])
        file = fits(path)
        @test file[1].data == primary.data
        file[1].cards["BITPIX"] = 32
        written = fits(IOBuffer(bytesof(file)))
        @test written[1].data == primary.data && eltype(written[1].data) == Int32
        #  a compressed image and table that are changed are compressed again, and are copied as they are if they are not
        zpath = newfile("zkept.fits", [HDU(Primary), HDU(ZImage, Int16[1 2 3; 4 5 6]), HDU(ZTable, (a = Int32[1, 2, 3],))])
        original = read(zpath)
        file = fits(zpath)
        file[2].data, file[3].data
        @test bytesof(file) == original
        file[2].data[1, 1] = 9
        file[3].data.a[2] = 20
        changed = fits(IOBuffer(bytesof(file)))
        @test typeof.(changed) == [HDU{Primary}, HDU{ZImage}, HDU{ZTable}] && changed[2].data == [9 2 3; 4 5 6] && changed[3].data.a == [1, 20, 3]
        #  the data of an HDU that was changed are written to the file that they were read from, since they are not read from it
        path = newfile("same.fits", [primary])
        file = fits(path)
        file[1].data[1] = 42
        write(path, file)
        @test fits(path)[1].data[1] == 42
        #  but the data that are accessed and are not changed are, as the data that are not read are
        file = fits(path)
        file[1].data
        @testthrows ArgumentError r"are not read, or are not changed since they were read" write(path, file)
        #  the data are changed, and are not those that the header describes, in which an HDU that is resized is an error
        file = fits(newfile("resize.fits", [HDU(Primary, Int16[1, 2, 3])]))
        push!(file[1].data, 4)
        @testthrows ArgumentError "4 values, but the header counts 3" write(IOBuffer(), file[1])

        #  a file that ends in the fill is filled with that of the type of HDU
        for (hdus, fill) in (([primary], 0x00), ([HDU(Primary), table], 0x20))
            path = newfile("e2.fits", hdus)
            bytes = read(path)
            write(path, bytes[1:end-10])
            @test bytesof(fits(path)) == bytes && bytes[end] == fill
        end

        #  the header may be changed, but not the size and the type of the data
        path = newfile("f.fits", [HDU(Primary), table])
        lazy = fits(path)
        cards = copy(getfield(lazy[2], :cards))
        push!(cards, Card("OBJECT", "changed"))
        changed = HDU{Table}(cards, getfield(lazy[2], :data))
        again = fits(IOBuffer(bytesof([lazy[1], changed])))
        @test again[2].cards["OBJECT"] == "changed" && again[2].data == fits(path)[2].data
        for (key, value) in ("NAXIS2" => 1, "NAXIS1" => 40)
            cards = copy(getfield(lazy[2], :cards))
            cards[key] = value
            @testthrows ArgumentError r"The header of the HDU has a data format that is not that of the data of the file that were not read" bytesof(
                [lazy[1], HDU{Table}(cards, getfield(lazy[2], :data))])
        end

        #  the file must not have been modified since it was read, which is an error, and the data of a file that does not exist are not read
        path = newfile("g.fits", [primary, image])
        lazy = fits(path)
        sleep(0.05)
        touch(path)
        @testthrows ArgumentError r"has been modified since the HDU was read, so the data are not those that the header describes" bytesof(lazy)
        @testthrows ArgumentError r"has been modified since the HDU was read" lazy[2].data
        @testthrows ArgumentError r"has been modified since the HDU was read" write(joinpath(dir, "h.fits"), lazy)
        rm(path)
        @testthrows ArgumentError r"which the data of the HDU are read from, does not exist" bytesof(lazy)
        @testthrows ArgumentError r"does not exist" lazy[2].data
        #  the HDU that has no lazy data is written, and so is a file that has no data
        @test bytesof([HDU(Primary)]) == bytesof(fits(IOBuffer(bytesof([HDU(Primary)]))))

        #  a vector of HDUs is not written to the file that the data are read from, which opening for writing would empty, and the file is as it was
        path = newfile("i.fits", [primary, image, table])
        original = read(path)
        lazy = fits(path)
        @testthrows ArgumentError r"The data of HDU 1 are not read, or are not changed since they were read, and are read from .*i\.fits, which opening it for writing empties\. Write to another file\." write(path, lazy)
        @testthrows ArgumentError r"The data of HDU 2 are not read" write(path, [HDU(Primary), lazy[2]])
        @test read(path) == original && bytesof(fits(path)) == original
        #  but is to another file, and the file is written with the HDUs that have no lazy data, which modifies the file that the data of the others
        #  are read from
        other = joinpath(dir, "j.fits")
        write(other, lazy)
        @test read(other) == original
        write(path, [primary, image])
        @test fits(path)[2].data == image.data
        @testthrows ArgumentError r"has been modified since the HDU was read" bytesof(lazy)

        #  the data that are not in the file are an error, which says how many bytes the file has
        path = newfile("k.fits", [HDU(Primary, zeros(Int16, 1000))])
        open(path, "r+") do io
            truncate(io, 2880 + 500)
        end
        lazy = fits(path)
        @testthrows ArgumentError r"The data of the HDU are 2000 bytes, as its header says, but the file has only 500 of them" bytesof(lazy)

        #  the file is found when the directory is changed, since the name of the file is its absolute path
        path = newfile("l.fits", [primary, image])
        original = read(path)
        lazy = cd(() -> fits("l.fits"), dir)
        @test bytesof(lazy) == original && lazy[2].data == image.data

        #  the files of the sample data are written as they are
        sample = joinpath(@__DIR__, "data", "int32_large.fits")
        @test bytesof(fits(sample)) == bytesof(fits(IOBuffer(read(sample))))
        @test bytesof(fits(sample)) == read(sample)
    end

    @testset "strict writes of a file" begin
        primary, image = HDU(Primary, Int16[1 2 3; 4 5 6]), HDU(Image, Float32[1.5 2.5; -1 7])
        #  the order of the HDUs is an error when they are written, before anything is written, unless the check is turned off
        for hdus in ([image, primary], [primary, primary])
            io = IOBuffer()
            @testthrows ArgumentError r"of a FITS file .*Use check = false to write it as it is\.$" write(io, hdus)
            @test isempty(take!(io))
            @test_logs (:warn, r"of a FITS file") (:warn, r"of a FITS file") match_mode = :any write(io, hdus; check = false)
            @test length(take!(io)) == 4 * 2880
        end
        #  and a file is not changed, or left empty, or with some of the HDUs, by a write that fails, and there is no other file left
        mktempdir() do dir
            path = joinpath(dir, "file.fits")
            write(path, [primary, image])
            before = read(path)
            @testthrows ArgumentError r"The first HDU of a FITS file must be the primary HDU" write(path, [image, primary])
            @test read(path) == before && readdir(dir) == ["file.fits"]
            @testthrows ArgumentError r"The first HDU of a FITS file must be the primary HDU" write(joinpath(dir, "new.fits"), [image])
            @test readdir(dir) == ["file.fits"]
            @test_logs (:warn, r"The first HDU of a FITS file must be the primary HDU") write(joinpath(dir, "new.fits"), [image]; check = false)
            @test readdir(dir) == ["file.fits", "new.fits"] && length(@test_logs((:warn, r"The first HDU"), fits(joinpath(dir, "new.fits")))) == 1
            write(path, [primary, image, image])
            @test length(read(path)) > length(before) && readdir(dir) == ["file.fits", "new.fits"]
        end
        #  the names of the HDUs that are the same are a recommendation, which is a warning
        named = HDU(Image, Float32[1 2], Card{<:Any}[Card("EXTNAME", "SCI")])
        @test_logs (:warn, r"HDU 3 of a FITS file has the same type IMAGE, EXTNAME \"SCI\"") write(IOBuffer(), [primary, named, named])
    end

    ####    Test the conforming extensions that have no axes, whose bytes PCOUNT counts (Eq. 2)    ####

    @testset "extensions with no axes" begin
        header(cards) = (text = join(rpad.([cards; "END"], 80)); rpad(text, 2880 * cld(length(text), 2880)))
        block(bytes) = [bytes; zeros(UInt8, 2880 * cld(length(bytes), 2880) - length(bytes))]
        value(key, n) = rpad(key, 8) * "= " * lpad(n, 20)
        foreign(n) = ["XTENSION= 'FOREIGN '", value("BITPIX", 8), value("NAXIS", 0), value("PCOUNT", n), value("GCOUNT", 1)]
        image = HDU(Image, Int16[1 2; 3 4])
        buffer = IOBuffer()
        write(buffer, [HDU(Primary), image])
        #  a file of one byte, which is a vector and not an array of no axes, and one of more than a block, with the HDU after them
        files = [UInt8['x'], rand(UInt8, 3000)]
        bytes = take!(buffer)
        content = [bytes[1:2880]; reduce(vcat, [[codeunits(header(foreign(length(file)))); block(file)] for file in files]); bytes[2881:end]]
        check(hdus) = length(hdus) == 4 && all(hdus[j + 1].data == files[j] && size(hdus[j + 1]) == () for j in 1:2) &&
            hdus[4].data == image.data
        written(hdus) = (io = IOBuffer(); write(io, hdus); take!(io))
        hdus = @test_logs fits(IOBuffer(content))
        @test check(hdus) && hdus[2].data isa Vector{UInt8} && written(hdus) == content
        mktemp() do path, io
            write(io, content); close(io)
            for access in (:lazy, :memory, :mapped)
                hdus = @test_logs fits(path; access)
                @test check(hdus) && written(hdus) == content
            end
        end
        #  an HDU that is made from the cards of an extension has its mandatory keywords in order (Sect. 4.4.1.2), and no SIMPLE, and the
        #  data that its header counts, which are read as they are written
        made = [HDU(Card[Card("EXTNAME", "a.txt"), Card("PCOUNT", 5), Card("NAXIS", 0), Card("BITPIX", 8), Card("XTENSION", "FOREIGN")]),
            HDU(Card[Card("XTENSION", "DUMP"), Card("BITPIX", 16), Card("NAXIS", 1), Card("NAXIS1", 3)])]
        @test [card.key for card in made[1].cards] == ["XTENSION", "BITPIX", "NAXIS", "PCOUNT", "GCOUNT", "EXTNAME"]
        @test [card.key for card in made[2].cards] == ["XTENSION", "BITPIX", "NAXIS", "NAXIS1", "PCOUNT", "GCOUNT"]
        @test made[1].data == zeros(UInt8, 5) && made[2].data == zeros(Int16, 3)
        file = @test_logs written([HDU(Primary); made])
        hdus = @test_logs fits(IOBuffer(file))
        @test hdus[2].data == made[1].data && hdus[3].data == made[2].data && written(hdus) == file
    end

    ####    Test data whose size is not that of the header    ####

    @testset "resized data" begin
        columns = (a = Int32[1, 2], b = [1.5, 2.5])
        made = [HDU(Primary, Int16[1, 2, 3]), HDU(Image, Float32[1, 2, 3]), HDU(Bintable, columns)]
        buffer = IOBuffer()
        write(buffer, made)
        file = take!(buffer)
        #  the data of the HDUs that are read into memory, or are made, can be resized, but their headers say what their size is, so they
        #  are not written, even if the check is turned off
        for hdus in (fits(IOBuffer(file)), made)
            push!(hdus[1].data, 4)
            pop!(hdus[2].data)
            push!(hdus[3].data.a, 3)
            for (hdu, message) in zip(hdus, ("4 values, but the header counts 3", "2 values, but the header counts 3",
                    "3 and 2 rows, but the table has NAXIS2 = 2"))
                for check in (true, false)
                    io = IOBuffer()
                    @testthrows ArgumentError message write(io, hdu; check)
                    @test isempty(take!(io))
                end
            end
            push!(hdus[3].data.b, 3.5)
            @testthrows ArgumentError "3 rows, but the table has NAXIS2 = 2" write(IOBuffer(), hdus[3])
        end
        #  and so are the records of a table, and the data of a conforming HDU
        records = fits(IOBuffer(file); record = true)[3]
        pop!(records.data)
        @testthrows ArgumentError "1 rows, but the table has NAXIS2 = 2" write(IOBuffer(), records)
        conform = HDU(Card[Card("XTENSION", "DUMP"), Card("BITPIX", 8), Card("NAXIS", 1), Card("NAXIS1", 3)])
        push!(conform.data, 0x01)
        @testthrows ArgumentError "4 values, but the header counts 3" write(IOBuffer(), conform)
        #  an extension that has no groups has no data, and is written as it is made
        empty = HDU(Card[Card("XTENSION", "DUMP"), Card("BITPIX", 8), Card("NAXIS", 1), Card("NAXIS1", 3), Card("PCOUNT", 0), Card("GCOUNT", 0)])
        io = IOBuffer()
        write(io, empty)
        @test ismissing(empty.data) && length(take!(io)) == 2880
    end

end
