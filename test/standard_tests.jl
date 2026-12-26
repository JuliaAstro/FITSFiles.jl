####    What the standards :cfitsio, :fitsv4, and :lenient take

using Logging

#  The bytes of the records of a header, or of the data, filled to a block
#  (`rpad` does not count a tab)
card(image) = image * " "^(80 - ncodeunits(image))
fill_(bytes, byte = 0x00) = vcat(bytes, fill(byte, mod(-length(bytes), 2880)))
block(images...) = fill_(Vector{UInt8}(join(card.((images..., "END")))), 0x20)

val(key, value) = rpad(key, 8) * "= " * lpad(value, 20)
str(key, value) = rpad(key, 8) * "= " * rpad("'" * rpad(value, 8) * "'", 20)

primary(images...) = block(val("SIMPLE", "T"), val("BITPIX", 8), val("NAXIS", 0), images...)
extension(name, shape, images...; pcount = 0) = block(str("XTENSION", name), val("BITPIX", 8), val("NAXIS", length(shape)),
	(val("NAXIS$j", n) for (j, n) in enumerate(shape))..., val("PCOUNT", pcount), val("GCOUNT", 1), images...)

bintable(forms, row, rows, images...; kwds...) = extension("BINTABLE", (row, rows), val("TFIELDS", length(forms)),
	(str("TFORM$j", form) for (j, form) in enumerate(forms))..., images...; kwds...)
asciitable(forms, columns, row, rows, images...) = extension("TABLE", (row, rows), val("TFIELDS", length(forms)),
	(str("TFORM$j", form) for (j, form) in enumerate(forms))..., (val("TBCOL$j", n) for (j, n) in enumerate(columns))..., images...)

file(header, data = UInt8[]; byte = 0x00) = vcat(primary(), header, fill_(Vector{UInt8}(data), byte))

#  The HDUs that are read from the bytes, and the warnings of reading them, and of reading their data
function logged(bytes; standard = nothing)
	logger = Test.TestLogger(min_level = Logging.Warn)
	hdus = with_logger(logger) do
		hdus = fits(IOBuffer(bytes); standard)
		foreach(hdu -> hdu.data, hdus)
		hdus
	end
	hdus, join((string(log.message) for log in logger.logs), "\n")
end

#  The bytes that are written from the HDUs
written(hdus; kwds...) = (io = IOBuffer(); write(io, hdus; kwds...); take!(io))

@testset "Standards" begin

	@testset "cards that other readers take" begin
		for (image, key, value) in (("BSCALE  = 2.0e+00", "BSCALE", 2.0), ("object  = 'x       '", "OBJECT", "x"),
			("EXPTIME =                  1.0\t/ seconds", "EXPTIME", 1.0), ("OBSERVER= 'abc", "OBSERVER", "abc"),
			("GAIN    =1", "GAIN", 1))
			bytes = primary(image)
			hdus, log = logged(bytes)
			@test hdus[1].cards[key] == value
			@test isempty(log)
			#  the card is written as it is read
			@test written(hdus) == bytes
		end
	end

	@testset "cards that the standard does not have" begin
		for image in ("MYSCALE = 2.0e+00", "object  = 'x       '", "EXPTIME =                  1.0\t/ seconds", "OBSERVER= 'abc")
			hdus, log = logged(primary(image); standard = :fitsv4)
			@test occursin("not of the form of a keyword record", log)
			@test_throws ArgumentError written(hdus)
			@test with_logger(() -> written(hdus; check = false), NullLogger()) == primary(image)
		end
		#  a value indicator without a space is commentary text in the standard
		hdus, log = logged(primary("GAIN    =1"); standard = :fitsv4)
		@test hdus[1].cards["GAIN"] != 1 && isempty(log)

		#  a logical in lower case is read by :lenient, which cfitsio does not read
		bytes = primary("FLAG    =                    t")
		hdus, log = logged(bytes)
		@test occursin("not of the form of a keyword record", log)
		hdus, log = logged(bytes; standard = :lenient)
		@test hdus[1].cards["FLAG"] === true && isempty(log)
		@test with_logger(() -> written(hdus; check = false), NullLogger()) == bytes
	end

	@testset "a changed card is written in the form of the standard" begin
		hdus, _ = logged(primary("object  = 'x       '"))
		hdus[1].cards["OBJECT"] = "y"
		@test occursin("OBJECT  = 'y", String(written(hdus)))

		#  the text of a commentary card keeps the format of the card, and not its image
		hdus, _ = logged(primary("history made"))
		record = only(c for c in hdus[1].cards if c.key == "HISTORY")
		@test repr(record) == card("history made")
		@test repr(FITSFiles.setvalue!(record, "made again")) == card("HISTORY made again")

		#  nor does a card that is renamed, e.g., as TFORMn is to ZFORMn when a table is compressed
		bytes = file(extension("BINTABLE", (1, 2), val("TFIELDS", 1), "tform1  = '1B      '"), [3, 4])
		hdus, log = logged(bytes)
		@test isempty(log) && written(hdus) == bytes
		compressed = String(written([HDU(Primary), HDU(ZTable, hdus[2])]))
		@test occursin("ZFORM1  = '1B", compressed) && !occursin("tform1", compressed)
	end

	@testset "cards that are not strict with :fitsv4" begin
		#  the card is read, since `strict` is false, and the standard does not have it
		hdus = @test_logs (:warn, r"not of the form of a keyword record") fits(IOBuffer(primary("MYSCALE = 2.0e+00")); standard = :fitsv4, strict = false)
		@test hdus[1].cards["MYSCALE"] == 2
		@test_throws ArgumentError written(hdus)
		#  a record that is commentary text to the standard is one that it has
		@test_logs fits(IOBuffer(primary("GAIN    =1")); standard = :fitsv4, strict = false)
	end

	@testset "HIERARCH" begin
		bytes = primary("HIERARCH eso det.gain = 2.5")
		hdus, log = logged(bytes)
		@test hdus[1].cards["ESO DET.GAIN"] == 2.5 && isempty(log)
		@test written(hdus) == bytes
		hdus, log = logged(bytes; standard = :fitsv4)
		@test occursin("has other characters", log)
		#  a HIERARCH keyword of the characters of the convention is that of the standard
		@test isempty(logged(primary("HIERARCH ESO DET GAIN = 2.5"); standard = :fitsv4)[2])
	end

	@testset "records that the standard does not allow" begin
		for standard in (:cfitsio, :fitsv4)
			_, log = logged(primary(val("CRVAL01", 1.0)); standard)
			@test occursin("CRVAL01", log)
			_, log = logged(primary(val("BITPIX", 8)); standard)
			@test occursin("more than once", log)
		end
		bytes = primary("OBJECT  = 'long&'", "CONTINUE  'string'")
		@test isempty(logged(bytes)[2])
		@test occursin("continued with CONTINUE", logged(bytes; standard = :fitsv4)[2])
		@test isempty(logged(primary("MYKEY   = 'long&'", "CONTINUE  'string'"); standard = :fitsv4)[2])
	end

	@testset "the keywords of a compressed table that are given" begin
		for (key, value) in (("ZTILELEN", 500), ("ZNAXIS1", 4), ("ZNAXIS2", 130), ("ZPCOUNT", 0), ("ZFORM1", "1J"), ("ZCTYP1", "GZIP_1"))
			hdu = HDU(ZTable, (a = Int32.(1:130),), Card{<:Any}[Card(key, value)])
			back, log = logged(written([HDU(Primary), hdu]))
			@test count(card -> card.key == key, back[2].cards) == 1 && isempty(log)
		end
	end

	@testset "a last block that is short" begin
		bytes = file(extension("IMAGE", (2,)), [1, 2])[1:(end - 100)]
		@test occursin("The file ends 100 bytes before", logged(bytes; standard = :fitsv4)[2])
		@test isempty(logged(bytes)[2])
		@test isempty(logged(bytes; standard = :lenient)[2])
	end

	@testset "the older names of XTENSION" begin
		bytes = file(extension("IUEIMAGE", (2,)), [1, 2])
		hdus, log = logged(bytes)
		@test hdus[2] isa HDU{Image} && hdus[2].data == [1, 2] && isempty(log)
		@test written(hdus) == bytes
		for name in ("A3DTABLE", "3DTABLE")
			bytes = file(extension(name, (1, 2), val("TFIELDS", 1), str("TFORM1", "1B")), [3, 4])
			hdus, log = logged(bytes)
			@test hdus[2] isa HDU{Bintable} && hdus[2].data[1] == [3, 4] && isempty(log)
			@test written(hdus) == bytes
			@test logged(bytes; standard = :fitsv4)[1][2] isa HDU{Conform}
		end
	end

	@testset "the forms of TFORMn" begin
		for form in ("1j", " 1J")
			bytes = file(bintable([form], 4, 1), [0, 0, 0, 9])
			hdus, log = logged(bytes)
			@test hdus[2].data[1] == [9] && isempty(log)
			@test written(hdus) == bytes
			@test_throws ArgumentError logged(bytes; standard = :fitsv4)
		end
		bytes = file(asciitable(["i4"], [1], 4, 1), codeunits("  12"); byte = 0x20)
		@test logged(bytes)[1][2].data[1] == [12]
		@test_throws ArgumentError logged(bytes; standard = :fitsv4)
	end

	@testset "strings of a fixed width" begin
		bytes = file(bintable(["8A4"], 8, 2), codeunits("abcdefghijklmnop"))
		hdus, log = logged(bytes)
		@test hdus[2].data[1] == ["abcd" "efgh"; "ijkl" "mnop"] && isempty(log)
		@test written(hdus) == bytes
		hdus[2].data[1][2, 1] = "wxyz"
		@test written(hdus) == file(bintable(["8A4"], 8, 2), codeunits("abcdefghwxyzmnop"))
		@test logged(bytes; standard = :fitsv4)[1][2].data[1] == ["abcdefgh", "ijklmnop"]
	end

	@testset "numbers in strings" begin
		bytes = vcat(block(val("SIMPLE", "T"), val("BITPIX", 8), val("NAXIS", 1), val("NAXIS1", 2), str("BSCALE", "2")), fill_(UInt8[1, 2]))
		hdus, log = logged(bytes)
		@test hdus[1].data == [2, 4] && isempty(log)
		@test written(hdus) == bytes
		#  the standard does not have them, so they are read with a warning
		hdus, log = logged(bytes; standard = :fitsv4)
		@test hdus[1].data == [2, 4] && occursin("BSCALE is the string", log)
		@test_throws ArgumentError written(hdus)
	end

	@testset "a BLANK that is not an integer" begin
		bytes = vcat(block(val("SIMPLE", "T"), val("BITPIX", 8), val("NAXIS", 1), val("NAXIS1", 2), val("BLANK", 1.5)), fill_(UInt8[1, 2]))
		@test_throws ArgumentError logged(bytes)
		hdus, log = logged(bytes; standard = :lenient)
		@test hdus[1].data == [1, 2] && isempty(log)
	end

	@testset "spaces in a numeric field of an ASCII table" begin
		bytes = file(asciitable(["I4"], [1], 4, 1), codeunits("1 2 "); byte = 0x20)
		hdus, log = logged(bytes)
		@test hdus[2].data[1] == [12] && isempty(log)
		#  (a table whose data are read is written from them, and one whose data are not read is copied)
		mktempdir() do dir
			path = joinpath(dir, "spaces.fits")
			write(path, bytes)
			@test written(fits(path)) == bytes
		end
		hdus, log = logged(bytes; standard = :fitsv4)
		@test hdus[2].data[1] == [12] && occursin("has spaces inside it", log)
	end

	@testset "the arrays of a binary table" begin
		descriptor = [0, 0, 0, 2, 0, 0, 0, 0]
		bytes = file(bintable(["1PB(1)"], 8, 1; pcount = 2), [descriptor; 5; 6])
		hdus, log = logged(bytes)
		@test hdus[2].data[1] == [[5, 6]] && occursin("has 2 elements, more than", log)
		@test isempty(logged(file(bintable(["1PB(2)"], 8, 1; pcount = 2), [descriptor; 5; 6]))[2])

		@test occursin("are not all 0", logged(file(bintable(["3X"], 1, 1), [0b10100001]))[2])
		@test isempty(logged(file(bintable(["3X"], 1, 1), [0b10100000]))[2])

		for key in ("BSCALE", "BLANK")
			bytes = file(bintable(["1B"], 1, 1, val(key, 2)), [1])
			@test occursin("$key must not be used in a BINTABLE", logged(bytes)[2])
		end
	end

	@testset "the conventions that are not in the standard" begin
		axes(code) = (val("WCSAXES", 2), str("CTYPE1", "RA---$code"), str("CTYPE2", "DEC--$code"))
		for (images, name) in ((axes("TPV"), "TPV"), (axes("TAN-SIP"), "SIP"))
			bytes = vcat(primary(), extension("IMAGE", (2, 2), images...), fill_(zeros(UInt8, 4)))
			@test occursin("does not define", logged(bytes; standard = :fitsv4)[2])
			@test !occursin("does not define", logged(bytes)[2])
		end
	end

	@testset "the coordinate types of AIPS" begin
		image(images...) = vcat(block(val("SIMPLE", "T"), val("BITPIX", 8), val("NAXIS", 2), val("NAXIS1", 2), val("NAXIS2", 2), images...),
			fill_(zeros(UInt8, 4)))
		bytes = image(str("CTYPE1", "RA---NCP"), str("CTYPE2", "DEC--NCP"), val("CRVAL1", 10.0), val("CRVAL2", 30.0))
		hdus, log = logged(bytes)
		wcs = hdus[1].wcs.default
		@test wcs.ctype == ["RA---SIN", "DEC--SIN"]
		@test wcs.pv[(2, 1)] == 0 && wcs.pv[(2, 2)] ≈ sqrt(3)
		@test written(hdus) == bytes
		@test isempty(logged(bytes; standard = :fitsv4)[1][1].wcs)

		for (ctype, velref, expected, frame) in (("FELO-HEL", 2, "VOPT-F2W", "BARYCENT"), ("VELO-LSR", 257, "VRAD", "LSRK"),
			("VELO-OBS", 3, "VOPT", "TOPOCENT"), ("FREQ-LSR", 1, "FREQ", "LSRK"))
			bytes = image(str("CTYPE1", ctype), val("CRVAL1", 1000.0), val("VELREF", velref), val("RESTFREQ", "1.42E9"))
			hdus, _ = logged(bytes)
			wcs = hdus[1].wcs.default
			@test wcs.ctype[1] == expected && wcs.specsys == frame
			@test written(hdus) == bytes
		end
	end

	img(images...; data = UInt8[1, 2]) = file(extension("IMAGE", (2,), images...), data)
	column(form, width, text) = file(asciitable([form], [1], width, 1), codeunits(text); byte = 0x20)
	strict(bytes; standard) = first(logged(bytes; standard))
	quiet(f) = with_logger(f, NullLogger())

	@testset "INHERIT is part of the standard" begin
		for standard in (:cfitsio, :fitsv4)
			hdus, log = logged(img(val("INHERIT", "T")); standard)
			@test isempty(log)
		end
		#  an HDU that is made has it after the mandatory keywords
		inherit = Card[Card("INHERIT", true)]
		table = () -> HDU(Bintable, (a = [1, 2],), inherit)
		for made in (table, () -> HDU(ZImage, Int16[1 2; 3 4], inherit), () -> HDU(ZTable, table()))
			bytes = written([HDU(Primary), made()])
			hdus, log = logged(bytes)
			@test isempty(log) && written(hdus) == bytes
		end
	end

	@testset "integers that the data are read without" begin
		for (image, key, message) in ((str("EXTVER", "2"), "EXTVER", "It is read as 2."), (val("EXTVER", "2.0"), "EXTVER", "It is read as 2."),
			(str("EXTLEVEL", "a"), "EXTLEVEL", "it is not used"), (val("WCSAXES", "1.0"), "WCSAXES", "It is read as 1."))
			bytes = img(image)
			for standard in (nothing, :fitsv4)
				hdus, log = logged(bytes; standard)
				@test hdus[2].data == [1, 2] && occursin("$key must be an integer", log) && occursin(message, log)
				@test_throws ArgumentError written(hdus)
				@test quiet(() -> written(hdus; check = false)) == bytes
			end
			hdus, log = logged(bytes; standard = :lenient)
			@test isempty(log)
		end
		hdus, _ = logged(img(str("EXTVER", "2")))
		@test FITSFiles.extver(hdus[2]) == 2
	end

	@testset "BLANK and the limits of the data that are words" begin
		compressed = written([HDU(Primary), HDU(ZImage, Int16[1 2; 3 4])])
		#  the card of the keyword, which is added before END of the second header
		function added(bytes, image)
			start = first(i for i in 2881:80:length(bytes) if String(bytes[i:i+7]) == "END     ")
			out = copy(bytes)
			out[start:start+159] = codeunits(card(image) * card("END"))
			out
		end
		for key in ("BLANK", "DATAMIN", "DATAMAX"), bytes in (img(str(key, "none")), added(compressed, str(key, "none")))
			hdus, log = logged(bytes)
			@test occursin("$key must be", log) && occursin("so it is not used", log)
			@test_throws ArgumentError written(hdus)
			@test quiet(() -> written(hdus; check = false)) == bytes
			hdus, log = logged(bytes; standard = :lenient)
			@test isempty(log)
		end
		#  a number in a string of a compressed image, which was a MethodError with :fitsv4
		bytes = added(compressed, str("BSCALE", "2"))
		hdus, log = logged(bytes)
		@test hdus[2].data == [2 4; 6 8] && isempty(log)
		hdus, log = logged(bytes; standard = :fitsv4)
		@test hdus[2].data == [2 4; 6 8] && occursin("BSCALE is the string", log)
	end

	@testset "formats and exponents of an ASCII table" begin
		#  cfitsio reads a format of real numbers without decimals, and the standard does not have it
		bytes = column("F8", 8, "     1.5")
		hdus, log = logged(bytes)
		@test hdus[2].data[1] == [1.5] && isempty(log) && written(hdus) == bytes
		hdus, log = logged(bytes; standard = :fitsv4)
		@test hdus[2].data[1] == [1.5] && count("TFORM1 is \"F8\"", log) == 1
		@test_throws ArgumentError written(hdus)

		#  neither cfitsio nor the standard reads an exponent letter in lower case
		for form in ("E8.2", "F8.2", "D8.2"), text in (" 1.50e02", " 1.50d02")
			bytes = column(form, 8, text)
			for standard in (:cfitsio, :fitsv4)
				@test_throws ArgumentError logged(bytes; standard)
			end
			hdus, log = logged(bytes; standard = :lenient)
			@test hdus[2].data[1] == [150.0] && isempty(log) && written(hdus) == bytes
		end
	end

	@testset "a table of a stream that is not changed is written as it was read" begin
		#  an exponent without its letter, and a logical that is not T, F, or 0
		for bytes in (column("E8.2", 8, "  1.5+02"), file(bintable(["2L"], 2, 1), codeunits("xy")))
			hdus, _ = logged(bytes)
			@test written(hdus) == bytes
		end
	end

	@testset "ZFORMn and ZCTYPn in lower case" begin
		for (key, value) in (("ZFORM1", "1j"), ("ZCTYP1", "rice_1"))
			bytes = written([HDU(Primary), HDU(ZTable, HDU(Bintable, (a = Int32[7, 8],)))])
			start = first(i for i in 2881:80:length(bytes) if String(bytes[i:i+7]) == rpad(key, 8))
			@test occursin("'$(uppercase(value))", String(bytes[start:start+79]))
			bytes[start:start+79] = codeunits(card(str(key, value)))
			for standard in (:cfitsio, :fitsv4)
				@test_throws ArgumentError logged(bytes; standard)
			end
			hdus, log = logged(bytes; standard = :lenient)
			@test hdus[2].data.a == [7, 8] && isempty(log)
			@test_throws ArgumentError written(hdus)
			@test quiet(() -> written(hdus; check = false)) == bytes
		end
	end

	@testset "keywords that an extension or a table does not have" begin
		for key in ("EXTEND", "BLOCKED")
			hdus, log = logged(file(extension("FOREIGN", (2,), val(key, "T")), UInt8[1, 2]))
			@test occursin("$key must not appear in an extension header", log)
			@test_throws ArgumentError written(hdus)
		end
		bytes = written([HDU(Primary), HDU(ZTable, HDU(Bintable, (a = Int32[7, 8],)))])
		start = first(i for i in 2881:80:length(bytes) if String(bytes[i:i+7]) == "END     ")
		bytes[start:start+159] = codeunits(card(val("BSCALE", 2)) * card("END"))
		hdus, log = logged(bytes)
		@test occursin("BSCALE must not be used", log)
	end

	@testset "a header whose coordinates have a problem is not made again" begin
		type = str("CTYPE1", "X")
		for images in ((type, val("CD1_1", "1.0"), val("PC1_1", "1.0")), (type, val("CD1_1", "0.0")), (type, val("WCSAXES", 1)),
			(val("WCSAXES", 1), type, val("CRVAL2", "1.0")), (type, str("EQUINOX", "J2000")))
			bytes = img(images...)
			hdus, _ = logged(bytes)
			@test_throws ArgumentError written(hdus)
			@test quiet(() -> written(hdus; check = false)) == bytes
		end
	end
end
