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
			@test with_logger(() -> written(hdus; strict = false), NullLogger()) == primary(image)
		end
		#  a value indicator without a space is commentary text in the standard, which :fitsv4 reads with a warning
		hdus, log = logged(primary("GAIN    =1"); standard = :fitsv4)
		@test hdus[1].cards["GAIN"] == 1 && occursin("not of the form of a keyword record", log)

		#  a logical in lower case is read by :lenient, which cfitsio does not read
		bytes = primary("FLAG    =                    t")
		hdus, log = logged(bytes)
		@test occursin("not of the form of a keyword record", log)
		hdus, log = logged(bytes; standard = :lenient)
		@test hdus[1].cards["FLAG"] === true && isempty(log)
		@test with_logger(() -> written(hdus; strict = false), NullLogger()) == bytes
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
		@test_throws ArgumentError logged(bytes)
		hdus, log = logged(bytes; standard = :lenient)
		@test isempty(log) && written(hdus) == bytes
		compressed = String(written([HDU(Primary), HDU(ZTable, hdus[2])]))
		@test occursin("ZFORM1  = '1B", compressed) && !occursin("tform1", compressed)
	end

	@testset "cards that are not of the form of :fitsv4" begin
		#  the card is read as :lenient reads it, with a warning, and the header is not written
		hdus = @test_logs (:warn, r"not of the form of a keyword record") fits(IOBuffer(primary("MYSCALE = 2.0e+00")); standard = :fitsv4)
		@test hdus[1].cards["MYSCALE"] == 2 && getfield(hdus[1], :cards)[4].standard == :cfitsio
		@test_throws ArgumentError written(hdus)
		@test written(hdus; strict = false) == primary("MYSCALE = 2.0e+00")
		for record in ("myscale = 2", "  MYSCALE = 2")
			hdus, log = logged(primary(record); standard = :fitsv4)
			@test hdus[1].cards["MYSCALE"] == 2 && !isempty(log)
		end
		#  a mandatory keyword with no value indicator has its value too
		bytes = block(val("SIMPLE", "T"), val("BITPIX", 8), val("NAXIS", 1), "NAXIS1  =4")
		hdus, log = logged(vcat(bytes, fill_(UInt8[1, 2, 3, 4])); standard = :fitsv4)
		@test hdus[1].data == [1, 2, 3, 4] && occursin("not of the form of a keyword record", log)
		#  and one with no equals sign
		bytes = vcat(block(val("SIMPLE", "T"), val("BITPIX", 8), val("NAXIS", 1), "NAXIS1     4"), fill_(UInt8[1, 2, 3, 4]))
		hdus, log = logged(bytes; standard = :fitsv4)
		@test hdus[1].data == [1, 2, 3, 4] && occursin("the record of \"NAXIS1\" has none", log)
		@test_throws ArgumentError written(hdus; standard = :fitsv4)
		@test written(hdus; standard = :fitsv4, strict = false) == bytes
		@test_throws ArgumentError logged(bytes)
		#  a record that is commentary text to every standard is one that it has
		@test_logs fits(IOBuffer(primary("GAIN    is =1")); standard = :fitsv4)
	end

	@testset "a string that has no value indicator is read as one that has" begin
		primary = FITSFiles.HDU(Int16[], missing)
		table = FITSFiles.HDU((flux = Float32[1, 2], name = ["ab", "cd"]), Card[Card("EXTNAME", "SCI")])
		image = FITSFiles.HDU(FITSFiles.Image, Float32[1, 2], Card[Card("BUNIT", "Jy")])
		#  the record of `key` without its value indicator, with a comment
		function unmarked(hdu, key)
			bytes = written([primary, hdu])
			first_ = first(findfirst(Vector{UInt8}(rpad(key, 8) * "= "), bytes))
			text = strip(split(String(bytes[first_ + 10:first_ + 79]), "/")[1])
			bytes[first_:first_ + 79] .= codeunits(rpad(rpad(key, 10) * text * " / a comment", 80))
			bytes
		end
		same(a, b) = a isa NamedTuple ? keys(a) == keys(b) && all(map(==, values(a), values(b))) : a == b
		#  (the mandatory strings and the names of the columns are read with :fitsv4 too, with a warning)
		for (hdu, key, standards) in ((table, "XTENSION", (:fitsv4, :lenient)), (table, "TFORM1", (:fitsv4, :lenient)),
				(table, "TTYPE1", (:fitsv4, :lenient)), (image, "XTENSION", (:fitsv4, :lenient)))
			bytes = unmarked(hdu, key)
			for standard in standards
				hdus, log = logged(bytes; standard)
				original = logged(written([primary, hdu]); standard)[1]
				@test typeof(hdus[2]) == typeof(original[2]) && same(hdus[2].data, original[2].data)
				@test occursin("the record of \"$key\" has none", log) == (standard == :fitsv4)
				@test written(hdus; strict = false) == bytes
			end
		end
		keys_ = FITSFiles.silence(() -> FITSFiles.getreservedkeys(logged(unmarked(table, "EXTNAME"); standard = :lenient)[1][2].cards)[2])
		@test keys_["EXTNAME"] == "SCI"
		keys_ = FITSFiles.silence(() -> FITSFiles.getreservedkeys(logged(unmarked(image, "BUNIT"); standard = :lenient)[1][2].cards)[2])
		@test keys_["BUNIT"] == "Jy"
	end

	#  the bytes of a file of an HDU after a primary HDU, with the card of `key` replaced
	function replaced(hdu, key, card)
		bytes = written([FITSFiles.HDU(Int16[], missing), hdu])
		first_ = first(findfirst(Vector{UInt8}(rpad(key, 8) * "= "), bytes))
		#  (padded by bytes, as a control character has no width)
		bytes[first_:first_ + 79] .= codeunits(card * " "^(80 - ncodeunits(card)))
		bytes
	end

	@testset "a name that has no value indicator is found by :lenient" begin
		image = FITSFiles.HDU(FITSFiles.Image, Float32[1, 2], Card[Card("EXTNAME", "SCI"), Card("EXTVER", 2)])
		bytes = replaced(image, "EXTNAME", "EXTNAME    'SCI'")
		bytes[first(findfirst(Vector{UInt8}("EXTVER  = "), bytes)) + 8] = UInt8(' ')
		path = joinpath(mktempdir(), "n.fits")
		write(path, bytes)
		for access in (:lazy, :memory), source in (() -> path, () -> IOBuffer(bytes))
			hdus = fits(source(); standard = :lenient, access)
			@test hdus["sci"] === hdus[2] === hdus["SCI", 2] === get(hdus, "SCI")
			@test FITSFiles.extname(hdus[2]) == "SCI" && FITSFiles.extver(hdus[2]) == 2
			@test written(hdus; strict = false) == bytes
		end
		#  :fitsv4 finds it too, with a warning, and the record is commentary to :cfitsio, which gives the HDU no name
		hdus, log = logged(bytes; standard = :fitsv4)
		@test hdus["SCI"] === hdus[2] && FITSFiles.extver(hdus[2]) == 2 && occursin("EXTNAME", log)
		@test written(hdus; strict = false) == bytes
		@test_throws KeyError logged(bytes)[1]["SCI"]
	end

	@testset "a name and a version are taken from a record with no value indicator by :fitsv4 and :lenient" begin
		hdu = FITSFiles.HDU(FITSFiles.Image, Int16[1, 2], Card[Card("EXTNAME", "SCI"), Card("EXTVER", 2)])
		for (key, record, found) in (("EXTNAME", "EXTNAME    'SCI'", ("", 2)), ("EXTVER", "EXTVER     2", ("SCI", 1)))
			bytes = replaced(hdu, key, record)
			for (standard, expected) in ((:cfitsio, found), (:fitsv4, ("SCI", 2)), (:lenient, ("SCI", 2)))
				hdus = logged(bytes; standard)[1]
				@test (FITSFiles.extname(hdus[2]), FITSFiles.extver(hdus[2])) == expected
				@test written(hdus; strict = false) == bytes
			end
		end
	end

	@testset "a record with a misplaced value indicator, or none, is read by :fitsv4 as by :lenient" begin
		primary = FITSFiles.HDU(Int16[], missing)
		table = FITSFiles.HDU((flux = Float32[1, 2],), missing)
		image = FITSFiles.HDU(FITSFiles.Image, Int16[1, 2], Card[Card("BSCALE", 2.0), Card("EXTNAME", "SCI")])
		contents(data::NamedTuple) = (keys(data), map(collect, values(data)))
		contents(data) = collect(data)
		for (hdu, key, text) in ((table, "TTYPE1", "'flux'"), (image, "BSCALE", "2.0"), (image, "EXTNAME", "'SCI'"))
			original = logged(written([primary, hdu]))[1][2]
			#  (the last has a control character in the place of the value indicator, which is read as a space)
			for record in (rpad(key, 8) * "=" * text, rpad(key, 8) * " = " * text, rpad(key, 11) * text, rpad(key, 8) * "\x01 " * text),
					standard in (:fitsv4, :lenient)
				bytes = replaced(hdu, key, record)
				hdus, log = logged(bytes; standard)
				@test contents(hdus[2].data) == contents(original.data)
				@test FITSFiles.extname(hdus[2]) == FITSFiles.extname(original)
				@test standard == :lenient ? isempty(log) : occursin(key, log)
				@test written(hdus; strict = false) == bytes
			end
		end
	end

	@testset "a copy of an HDU whose records have no value indicator" begin
		Image, Column = FITSFiles.Image, NamedTuple{(:flux,)}
		values(data::NamedTuple) = collect(data.flux)
		values(data) = collect(data)
		for (hdu, key, card) in (
				(FITSFiles.HDU(Image, Int16[1, 2], Card[Card("BLANK", 2)]), "BLANK", "BLANK      2 / undefined"),
				(FITSFiles.HDU(Image, Int16[1, 2], Card[Card("BSCALE", 2.0)]), "BSCALE", "BSCALE     2.0"),
				(FITSFiles.HDU(Column((Int16[1, 2],)), Card[Card("TSCAL1", 2.0)]), "TSCAL1", "TSCAL1     2.0"),
				(FITSFiles.HDU(Column((Int16[1, 2],)), Card[Card("TNULL1", 2)]), "TNULL1", "TNULL1     2"))
			bytes = replaced(hdu, key, card)
			for standard in (:cfitsio, :lenient), access in (:lazy, :memory)
				read_, data = with_logger(NullLogger()) do
					read_ = fits(IOBuffer(bytes); standard, access)[2]
					(read_, read_.data)
				end
				copy_ = with_logger(() -> FITSFiles.HDU(FITSFiles.typeofhdu(read_), data, read_.cards), NullLogger())
				again = logged(written([FITSFiles.HDU(Int16[], missing), copy_]); standard)[1][2]
				@test isequal(values(again.data), values(data))
			end
		end
	end

	@testset "the fill of an extension of an unknown type is written as it is read" begin
		table = FITSFiles.HDU(FITSFiles.Table, (flux = Float32[1, 2],), missing)
		bytes = written([FITSFiles.HDU(Int16[], missing), table])
		bytes[first(findfirst(Vector{UInt8}("XTENSION= 'TABLE"), bytes)) + 10] = UInt8('\t')
		for standard in (:cfitsio, :fitsv4, :lenient)
			hdus = logged(bytes; standard)[1]
			@test FITSFiles.typeofhdu(hdus[2]) == FITSFiles.Conform
			@test written(hdus; strict = false) == bytes
		end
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

	@testset "a keyword with a value that is repeated with another: $first_" for (first_, second) in (
			("OBJECT  = 'M31'", "OBJECT  = 'M33'"), ("MYKEY   = 1", "MYKEY   = 2"), ("HIERARCH ESO DET GAIN = 1", "HIERARCH ESO DET GAIN = 2"),
			("EXTNAME = 'a'", "EXTNAME = "))
		bytes = primary(first_, second)
		hdus, log = logged(bytes; standard = :fitsv4)
		@test occursin("more than once with different values", log)
		#  it is read as it is, and is written only with strict = false
		@test_throws ArgumentError written(hdus; standard = :fitsv4)
		@test written(hdus; standard = :fitsv4, strict = false) == bytes
		for standard in (:cfitsio, :lenient)
			@test !occursin("more than once", logged(bytes; standard)[2])
		end
		#  copies with the same value are not indeterminate, but should not be repeated
		hdus, log = logged(primary(first_, first_); standard = :fitsv4)
		@test occursin("more than once, but should not", log) && !occursin("indeterminate", log)
		@test written(hdus; standard = :fitsv4) == primary(first_, first_)
	end

	@testset "commentary may be repeated" begin
		@test isempty(logged(primary("COMMENT one", "COMMENT two", "HISTORY one", "HISTORY two"); standard = :fitsv4)[2])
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
		@test occursin("The file ends 100 bytes before", logged(bytes)[2])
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
			#  the standard reads them with a warning, and does not write them
			hdus, log = logged(bytes; standard = :fitsv4)
			@test hdus[2].data[1] == [9] && occursin("the format codes are upper case", log)
			@test_throws ArgumentError written(hdus)
			@test written(hdus; strict = false) == bytes
		end
		bytes = file(asciitable(["i4"], [1], 4, 1), codeunits("  12"); byte = 0x20)
		@test logged(bytes)[1][2].data[1] == [12]
		hdus, log = logged(bytes; standard = :fitsv4)
		@test hdus[2].data[1] == [12] && occursin("It is read as \"I4\"", log)
		@test_throws ArgumentError written(hdus)
	end

	@testset "control characters in commentary" begin
		#  cfitsio takes a tab, which the standard does not, and neither takes another control character
		for image in ("COMMENT a\tb", "COMMENT ends in a tab\t", "HISTORY a tab\t", "MYKEY   no indicator\t")
			bytes = primary(image)
			hdus, log = logged(bytes)
			@test isempty(log) && written(hdus) == bytes
			hdus, log = logged(bytes; standard = :fitsv4)
			@test occursin("not of the form of a keyword record", log)
			@test_throws ArgumentError written(hdus)
			@test written(hdus; strict = false) == bytes
		end
		for image in ("HISTORY nul\0", "        bell\a", "MYKEY   no indicator\x01", "CONTINUE  delete\x7f", "COMMENT escape\e[0m")
			bytes = primary(image)
			for standard in (:cfitsio, :fitsv4)
				hdus, log = logged(bytes; standard)
				@test occursin("not of the form of a keyword record", log)
				@test_throws ArgumentError written(hdus)
				@test written(hdus; strict = false) == bytes
			end
			@test isempty(logged(bytes; standard = :lenient)[2])
		end
	end

	@testset "cards of another type of HDU" begin
		image = HDU(Image, zeros(Int16, 2, 3), Card{<:Any}[Card("BSCALE", 2.0), Card("BUNIT", "m"), Card("OBJECT", "M31")])
		columns = (a = Int32[1, 2],)
		#  the keywords of the structure and of the data of the cards are left out, and the others are kept
		for type in (Bintable, Table, ZTable), standard in (:cfitsio, :fitsv4)
			hdu = HDU(type, columns, image.cards; standard)
			back, log = logged(written([HDU(Primary), hdu]); standard)
			@test back[2] isa HDU{type} && back[2].data.a == columns.a && isempty(log)
			@test back[2].cards["OBJECT"] == "M31" && !haskey(back[2].cards, "BSCALE") && !haskey(back[2].cards, "BUNIT")
		end
		table = HDU(Table, columns, Card{<:Any}[Card("EXTNAME", "A")])
		binary = HDU(Bintable, columns, table.cards)
		@test binary.cards["XTENSION"] == "BINTABLE" && binary.cards["EXTNAME"] == "A" && binary.cards["TTYPE1"] == "a" && !haskey(binary.cards, "TBCOL1")
		for source in (binary, table, HDU(Random, (data = Int16[1 2; 3 4],)), HDU(ZImage, zeros(Int16, 8, 8)), HDU(ZTable, columns)), type in (Primary, Image)
			hdu = HDU(type, Int16[1, 2], source.cards)
			back = logged(written(type == Primary ? [hdu] : [HDU(Primary), hdu]))[1][end]
			@test back isa HDU{type} && back.data == [1, 2]
			@test !any(key -> haskey(back.cards, key), ("TFIELDS", "TFORM1", "TTYPE1", "ZIMAGE", "ZTABLE", "ZCMPTYPE", "GROUPS"))
		end
		#  a primary array does not have the keywords of an extension, nor an IMAGE extension those of a primary array, and the axes are those of the data
		primaryhdu = HDU(Primary, zeros(Int16, 2, 2))
		made = with_logger(() -> HDU(Image, Int16[1, 2], primaryhdu.cards), NullLogger())
		@test !haskey(made.cards, "SIMPLE") && !haskey(made.cards, "NAXIS2")
		made = with_logger(() -> HDU(Primary, Int16[1, 2], image.cards), NullLogger())
		@test !haskey(made.cards, "XTENSION") && !haskey(made.cards, "NAXIS2") && made.cards["BUNIT"] == "m"
		@test logged(written([made]))[1][1].data == 2.0f0 .* [1, 2]
		#  the keywords of a compressed table are those of the table that was compressed
		compressed = HDU(ZTable, (a = Int32.(1:200),))
		made = HDU(Bintable, columns, compressed.cards)
		@test !haskey(made.cards, "ZTABLE") && made.cards["TFORM1"] == "1J"
		@test logged(written([HDU(Primary), made]))[1][2].data.a == columns.a
		#  without data, the cards say what the data are
		for (type, source) in ((Image, binary), (Primary, table), (Bintable, image), (Table, binary), (ZTable, image))
			@test_throws ArgumentError HDU(type, missing, source.cards)
		end
		@test HDU(Image, missing, primaryhdu.cards).cards["XTENSION"] == "IMAGE   "
		other = Card{<:Any}[Card("XTENSION", "FOREIGN"), Card("BITPIX", 8), Card("NAXIS", 0)]
		for (cards, name) in ((HDU(ZImage, zeros(Int16, 8, 8)).cards, "a compressed image"), (HDU(Random, (data = Int16[1 2; 3 4],)).cards, "random groups"),
			(other, "another extension"))
			@test_throws "The cards are those of $name" HDU(Bintable, missing, cards)
		end
		#  random groups that are made with the cards of others have the BITPIX of their data
		groups = HDU(Random, (data = Int16[1 2; 3 4],))
		made = @test_logs (:warn, "BITPIX set to -32.") match_mode=:any HDU(Random, (data = Float32[1 2; 3 4],), groups.cards)
		@test made.cards["BITPIX"] == -32
	end

	@testset "what cfitsio cannot read" begin
		saw(f) = (logger = Test.TestLogger(min_level = Logging.Warn); with_logger(f, logger); join((string(log.message) for log in logger.logs), "\n"))
		image = zeros(Int16, 8, 8)
		for (type, data) in ((ZImage, image), (ZTable, (a = Int32.(1:200),)))
			options = (; compression = "NOCOMPRESS")
			options = type === ZImage ? (; compression = FITSFiles.NoCompression{Int16}()) : options
			@test occursin("cfitsio", saw(() -> HDU(type, data; options...)))
			@test isempty(saw(() -> HDU(type, data; options..., standard = :fitsv4)))
			bytes = written([HDU(Primary), with_logger(() -> HDU(type, data; options...), NullLogger())])
			@test occursin("cannot read", logged(bytes)[2])
			bytes = written([HDU(Primary), HDU(type, data; options..., standard = :fitsv4)])
			@test isempty(logged(bytes; standard = :fitsv4)[2])
		end
		#  the unsigned integers of 16 bits with undefined pixels that PLIO_1 compresses
		unsigned = Union{Missing, UInt16}[1 2; 3 missing]
		cards = Card{<:Any}[Card("BLANK", 32767)]
		plio, rice = FITSFiles.PLIO(; npix = 1), FITSFiles.Rice{Int16}(; npix = 1)
		made = with_logger(() -> HDU(ZImage, unsigned, cards; compression = plio), NullLogger())
		@test occursin("cfitsio reads as numbers", saw(() -> HDU(ZImage, unsigned, cards; compression = plio)))
		@test occursin("cfitsio reads as numbers", logged(written([HDU(Primary), made]))[2])
		for (data, compression) in ((UInt16[1 2; 3 4], plio), (unsigned, rice), (Union{Missing, Int16}[1 2; 3 missing], plio))
			@test isempty(saw(() -> HDU(ZImage, data, eltype(data) >: Missing ? cards : Card{<:Any}[]; compression)))
		end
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
		bytes = vcat(block(val("SIMPLE", "T"), val("BITPIX", 8), val("NAXIS", 1), val("NAXIS1", 2), str("BLANK", "2")), fill_(UInt8[1, 2]))
		#  cfitsio does not use a BLANK of an image that is a string
		hdus, log = logged(bytes)
		@test hdus[1].data == [1, 2] && occursin("BLANK is the string", log)
		@test written(hdus) == bytes
		#  the standard reads the number, with a warning
		hdus, log = logged(bytes; standard = :fitsv4)
		@test isequal(hdus[1].data, [1, missing]) && occursin("BLANK is the string", log)
		@test_throws ArgumentError written(hdus)
	end

	@testset "a BSCALE or BZERO that is a string" begin
		scaled(images...; bitpix = 16, data = hton.(Int16[1, 2, 3])) = vcat(block(val("SIMPLE", "T"), val("BITPIX", bitpix), val("NAXIS", 1),
			val("NAXIS1", 3), images...), fill_(collect(reinterpret(UInt8, data))))
		#  cfitsio does not use it, whatever the string is, and reads the stored values, which are written as they are
		for image in (str("BSCALE", "2"), str("BSCALE", "2.5"), str("BSCALE", "two"), str("BZERO", "10"), str("BZERO", "32768"), str("BZERO", ""))
			bytes = scaled(image)
			hdus, log = logged(bytes)
			@test hdus[1].data == [1, 2, 3] && eltype(hdus[1].data) == Int16 && occursin("As cfitsio does, it is not used", log)
			@test @test_logs(written(hdus)) == bytes
			mktempdir() do dir
				path = joinpath(dir, "scaled.fits")
				write(path, bytes)
				for access in (:memory, :lazy, :mapped)
					read_ = with_logger(() -> fits(path; access), NullLogger())
					@test read_[1].data == [1, 2, 3] && written(read_) == bytes
				end
			end
		end
		floats = scaled(str("BSCALE", "2"); bitpix = -32, data = hton.(Float32[1, 2, 3]))
		hdus, _ = logged(floats)
		@test hdus[1].data == Float32[1, 2, 3] && written(hdus) == floats
		#  a number is used with the other, which is a string
		@test logged(scaled(str("BSCALE", "2"), val("BZERO", 10)))[1][1].data == [11, 12, 13]
		@test logged(scaled(val("BSCALE", 2), str("BZERO", "10")))[1][1].data == [2, 4, 6]
		#  data that are changed are the stored values
		bytes = scaled(str("BSCALE", "2"))
		hdus, _ = logged(bytes)
		hdus[1].data[1] = 7
		@test written(hdus) == scaled(str("BSCALE", "2"); data = hton.(Int16[7, 2, 3]))

		#  the standard reads the number with a warning, and :lenient without one, whose data are written as they were read
		hdus, log = logged(bytes; standard = :fitsv4)
		@test hdus[1].data == [2, 4, 6] && occursin("BSCALE is the string", log)
		@test_throws ArgumentError written(hdus)
		for image in (str("BSCALE", "2"), str("BSCALE", "2.5"), str("BZERO", "32768"))
			hdus, log = logged(scaled(image); standard = :lenient)
			@test hdus[1].data != [1, 2, 3] && isempty(log)
			@test written(hdus) == scaled(image)
		end
		#  (a changed array is the physical values, so the card of the scale is written as a number, which every standard reads)
		for (image, key, value, changed) in ((str("BSCALE", "2"), "BSCALE", 2, [8, 4, 6]), (str("BZERO", "32768"), "BZERO", 32768, [8, 32770, 32771]))
			hdus, _ = logged(scaled(image); standard = :lenient)
			hdus[1].data[1] = 8
			again, log = logged(written(hdus))
			@test again[1].data == changed && again[1].cards[key] == value && isempty(log)
		end

		#  the compressed image of the data that were not scaled does not have it, since cfitsio reads the number of a compressed image
		hdus, _ = logged(bytes)
		compressed = with_logger(() -> written([HDU(Primary), HDU(ZImage, hdus[1])]), NullLogger())
		again, log = logged(compressed)
		@test again[2].data == [1, 2, 3] && !haskey(again[2].cards, "BSCALE") && isempty(log)

		#  nor is that of the array of random groups used
		groups = vcat(block(val("SIMPLE", "T"), val("BITPIX", 16), val("NAXIS", 2), val("NAXIS1", 0), val("NAXIS2", 3), val("GROUPS", "T"),
			val("PCOUNT", 1), val("GCOUNT", 1), str("BSCALE", "2")), fill_(collect(reinterpret(UInt8, hton.(Int16[7, 1, 2, 3])))))
		hdus, log = logged(groups)
		@test hdus[1].data.data == [1 2 3] && occursin("As cfitsio does, it is not used", log) && written(hdus) == groups
		hdus, _ = logged(groups; standard = :lenient)
		@test hdus[1].data.data == [2 4 6] && written(hdus) == groups
	end

	@testset "a BLANK that is not an integer" begin
		bytes = vcat(block(val("SIMPLE", "T"), val("BITPIX", 8), val("NAXIS", 1), val("NAXIS1", 2), val("BLANK", 1.5)), fill_(UInt8[1, 2]))
		for standard in (:cfitsio, :fitsv4)
			hdus, log = logged(bytes; standard)
			@test hdus[1].data == [1, 2] && occursin("BLANK must be an integer", log)
		end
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
				@test quiet(() -> written(hdus; strict = false)) == bytes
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
			@test quiet(() -> written(hdus; strict = false)) == bytes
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

		#  cfitsio does not read an exponent letter in lower case, which the standard does not have either
		for form in ("E8.2", "F8.2", "D8.2"), text in (" 1.50e02", " 1.50d02")
			bytes = column(form, 8, text)
			@test_throws ArgumentError logged(bytes)
			hdus, log = logged(bytes; standard = :fitsv4)
			@test hdus[2].data[1] == [150.0] && occursin("is not a number of the standard", log)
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
			@test quiet(() -> written(hdus; strict = false)) == bytes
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
			@test quiet(() -> written(hdus; strict = false)) == bytes
		end
	end


	#  The bytes of a file, with records of the header of its second HDU replaced or added
	function edited(bytes, images...)
		bytes = copy(bytes)
		for image in images
			records = 2881:80:length(bytes)-79
			last_ = records[findfirst(i -> String(bytes[i:i+7]) == "END     ", records)]
			i = findfirst(i -> i < last_ && rstrip(String(bytes[i:i+7])) == rstrip(first(image, 8)), records)
			if isnothing(i)
				bytes[last_:last_+159] = codeunits(card(image) * card("END"))
			else
				bytes[records[i]:records[i]+79] = codeunits(card(image))
			end
		end
		bytes
	end

	#  The data of the second HDU, whatever is warned of
	second(bytes; standard = nothing) = logged(bytes; standard)[1][2].data

	#  An image of 16-bit integers 1, 2, 3 whose header has the records
	short(images...) = vcat(block(val("SIMPLE", "T"), val("BITPIX", 16), val("NAXIS", 1), val("NAXIS1", 3), images...),
		fill_(collect(reinterpret(UInt8, hton.(Int16[1, 2, 3])))))

	@testset "data that are scaled are not scaled again" begin
		for standard in (:cfitsio, :fitsv4, :lenient), type in (Primary, Image)
			source = logged(short(val("BSCALE", 2)); standard)[1][1]
			@test source.data == [2, 4, 6]
			cards = type === Primary ? source.cards : filter(card -> card.key != "SIMPLE", source.cards)
			made = HDU(type, source.data, cards; standard = standard == :lenient ? :cfitsio : standard)
			hdus = type === Primary ? [made] : [HDU(Primary), made]
			again = logged(written(hdus); standard)[1][end]
			@test again.data == [2, 4, 6] && again.cards["BITPIX"] == 16
		end
		for (bitpix, data) in ((16, Int16[1, 2, 3]), (-32, Float32[1, 2, 3]))
			bytes = vcat(block(val("SIMPLE", "T"), val("BITPIX", bitpix), val("NAXIS", 1), val("NAXIS1", 3), val("BSCALE", 2)),
				fill_(collect(reinterpret(UInt8, hton.(data)))))
			source = logged(bytes)[1][1]
			compressed = with_logger(() -> written([HDU(Primary), HDU(ZImage, source)]), NullLogger())
			image = logged(compressed)[1][2]
			@test image.data == [2, 4, 6]
			restored = with_logger(() -> HDU(image), NullLogger())
			@test logged(written([restored]))[1][1].data == [2, 4, 6]
		end
	end

	@testset "scales, zeros, and undefined values that cfitsio does not use" begin
		#  of an image that is not compressed
		for (image, message) in (("BSCALE  =                2.0d0", "lower case d"), (str("BSCALE", "2"), "is the string"),
			(val("bscale", 2), "in lower case"), (val("BSCALE", "2\t"), "followed by a tab"), (val("BSCALE", "T"), "must be a number"),
			(str("BSCALE", "two"), "is the string"), (str("BLANK", "2"), "is the string"), (val("blank", 2), "in lower case"),
			(val("BLANK", "2.0"), "not written as an integer"), ("BLANK      2", "commentary text"), ("BSCALE    2", "commentary text"))
			bytes = short(image)
			hdus, log = logged(bytes)
			@test hdus[1].data == [1, 2, 3] && eltype(hdus[1].data) == Int16 && occursin(message, log)
			if message == "must be a number"
				@test_throws ArgumentError written(hdus)
			end
			@test with_logger(() -> written(hdus; strict = message != "must be a number"), NullLogger()) == bytes
		end
		#  of the columns of the tables
		for (images, message) in (((str("TSCAL1", "2"),), "is the string"), ((str("TZERO1", "10"),), "is the string"),
			((val("tscal1", 2),), "in lower case"), ((val("TZERO1", "1d1"),), "lower case d"), ((val("TZERO1", "T"),), "must be a number"),
			((str("TNULL1", "2"),), "is the string"), (("TNULL1     2",), "commentary text"))
			bytes = file(bintable(["1I"], 2, 3, images...), reinterpret(UInt8, hton.(Int16[1, 2, 3])))
			hdus, log = logged(bytes)
			@test hdus[2].data[1] == [1, 2, 3] && occursin(message, log)
			@test with_logger(() -> written(hdus; strict = message != "must be a number"), NullLogger()) == bytes
		end
		for images in ((str("TSCAL1", "2"),), (str("TZERO1", "10"),), (val("tscal1", 2),), (val("TSCAL1", "2d0"),), (val("TSCAL1", "T"),))
			bytes = file(asciitable(["I2"], [1], 2, 1, images...), "12"; byte = 0x20)
			@test second(bytes)[1] == [12]
		end
		#  the standard reads a number that is a string, and :lenient reads every number
		for image in (str("BSCALE", "2"), val("BSCALE", "2\t"), val("bscale", 2), "BSCALE  =                2.0d0")
			@test logged(short(image); standard = :lenient)[1][1].data == [2, 4, 6]
		end
		@test logged(short(str("BSCALE", "2")); standard = :fitsv4)[1][1].data == [2, 4, 6]
		#  a number that the standard does not have is a warning, and is read as :lenient reads it
		for image in ("BSCALE  =                2.0e0", val("BSCALE", "2\t"))
			hdus, log = logged(short(image); standard = :fitsv4)
			@test hdus[1].data == [2, 4, 6] && occursin("not of the form of a keyword record", log)
		end
		#  an HDU that is made of the data and the cards does not apply what they were read without
		for image in (str("BSCALE", "2"), val("bscale", 2), str("BLANK", "2"))
			source = logged(short(image))[1][1]
			made = with_logger(() -> HDU(Primary, source.data, source.cards), NullLogger())
			@test logged(written([made]))[1][1].data == [1, 2, 3]
		end
	end

	@testset "compressed images that cfitsio reads" begin
		integers = written([HDU(Primary), HDU(ZImage, Int16[1, 2, 3])])
		#  cfitsio uses these of a compressed image
		for image in (str("BSCALE", "2"), val("bscale", 2))
			@test second(edited(integers, image)) == [2, 4, 6]
		end
		@test isequal(second(edited(integers, val("BLANK", "2.0"))), [1, missing, 3])
		#  numbers that are in a string
		for (key, value) in (("ZBITPIX", "16"), ("ZNAXIS", "1"), ("ZNAXIS1", "3"), ("ZTILE1", "3"), ("THEAP", "8"))
			bytes = edited(integers, str(key, value))
			hdus, log = logged(bytes)
			@test hdus[2].data == [1, 2, 3] && size(hdus[2]) == (3,) && isempty(log)
			@test with_logger(() -> HDU(hdus[2]).data, NullLogger()) == [1, 2, 3]
			hdus, log = logged(bytes; standard = :fitsv4)
			@test hdus[2].data == [1, 2, 3] && occursin("$key is the string", log)
		end
		#  names in lower case, which cfitsio does not read
		for standard in (:cfitsio, :fitsv4)
			hdus, log = logged(edited(integers, str("ZCMPTYPE", "rice_1")); standard)
			@test hdus[2].data == [1, 2, 3] && occursin("upper case", log)
		end
		#  the BSCALE of a quantized image
		floats = Float32[1, 2, 3]
		quantized = written([HDU(Primary), HDU(ZImage, floats)])
		plain = second(quantized)
		scaled = edited(quantized, val("BSCALE", 2))
		hdus, log = logged(scaled)
		@test hdus[2].data == plain && occursin("quantized", log)
		@test second(scaled; standard = :fitsv4) == 2 .* plain
		restored = with_logger(() -> HDU(hdus[2]), NullLogger())
		@test !haskey(restored.cards, "BSCALE") && restored.data == plain
	end

	@testset "a NUL ends a string of an ASCII table" begin
		bytes = file(asciitable(["A4"], [1], 4, 1), "a\0cd"; byte = 0x20)
		hdus, log = logged(bytes)
		@test hdus[2].data[1] == ["a"] && written(hdus) == bytes
		hdus, log = logged(bytes; standard = :fitsv4)
		@test hdus[2].data[1] == ["a\0cd"] && occursin("not all ASCII text", log)
	end

	@testset "random groups that are scaled are made again" begin
		header(bitpix, images...) = block(val("SIMPLE", "T"), val("BITPIX", bitpix), val("NAXIS", 2), val("NAXIS1", 0), val("NAXIS2", 2),
			val("GROUPS", "T"), val("PCOUNT", 1), val("GCOUNT", 2), str("PTYPE1", "a"), images...)
		for (bitpix, T) in ((16, Int16), (-32, Float32)),
				images in ((val("BSCALE", 2),), (val("PSCAL1", 2),), (val("BSCALE", 2), val("PSCAL1", 3), val("PZERO1", 1))),
				record in (false, true)
			bytes = vcat(header(bitpix, images...), fill_(collect(reinterpret(UInt8, hton.(T[1, 2, 3, 4, 5, 6])))))
			source = fits(IOBuffer(bytes); record)[1]
			made = with_logger(() -> HDU(Random, source.data, source.cards), NullLogger())
			@test fits(IOBuffer(written([made])); record)[1].data == source.data
		end
	end

	@testset "a BLANK such as 2.0 is used by :lenient" begin
		bytes = short(val("BLANK", "2.0"))
		integers = written([HDU(Primary), HDU(ZImage, Int16[1, 2, 3])])
		@test isequal(logged(bytes; standard = :lenient)[1][1].data, [1, missing, 3])
		@test isequal(second(edited(integers, val("BLANK", "2.0")); standard = :lenient), [1, missing, 3])
		source = logged(bytes; standard = :lenient)[1][1]
		source.data[1] = 3
		@test isequal(logged(written([source]))[1][1].data, [3, missing, 3])
	end

	@testset "a repeated scale or zero is not used by a copy" begin
		bytes = short(val("BSCALE", 2), str("BSCALE", "3"))
		for standard in (:cfitsio, :lenient)
			source = logged(bytes; standard)[1][1]
			made = with_logger(() -> HDU(Primary, source.data, source.cards), NullLogger())
			compressed = with_logger(() -> HDU(ZImage, source), NullLogger())
			@test logged(written([made]; strict = false))[1][1].data == source.data
			@test logged(written([HDU(Primary), compressed]; strict = false))[1][2].data == source.data
		end
	end

	@testset "a copy writes a number that the standard does not have in its form" begin
		for image in ("BSCALE  =                2.0d0", val("BSCALE", "2\t"))
			source = logged(short(image); standard = :fitsv4)[1][1]
			made = @test_logs (:warn, r"not of the form of a keyword record.*written in that form") HDU(Primary, source.data, source.cards;
				standard = :fitsv4)
			hdus, log = logged(written([made]); standard = :fitsv4)
			@test hdus[1].data == [2, 4, 6] && isempty(log)
		end
	end

	@testset "a copy keeps the card of the undefined values of the data" begin
		values = Union{Missing, Int16}[1, missing, 3]
		records = [(column1 = value,) for value in values]
		cards = Card{<:Any}[Card("TNULL1", "2")]
		#  cfitsio does not use a TNULLn that is a string, but the data have undefined values, so it is written as a number
		for data in ((column1 = values,), records)
			made = HDU(Bintable, data, cards)
			again = logged(written([HDU(Primary), made]))[1][2]
			@test isequal(again.data.column1, values) && again.cards["TNULL1"] == 2
		end
		#  and without them it is left out
		for data in ((column1 = Int16[1, 2, 3],), [(column1 = value,) for value in Int16[1, 2, 3]])
			made = @test_logs (:warn, r"TNULL1 is the string") HDU(Bintable, data, cards)
			@test !haskey(made.cards, "TNULL1")
		end
		#  random groups, as arrays and as records, whose array is their last value
		groups = [(a = Int16(1), data = Union{Missing, Int16}[1, missing]), (a = Int16(2), data = Union{Missing, Int16}[3, 4])]
		made = HDU(Random, groups, Card{<:Any}[Card("BLANK", "-99")])
		@test made.cards["BLANK"] == -99
		#  the standard reads the string, so it is written as a number, with a warning
		made = @test_logs (:warn, r"TNULL1 is \"2\", which is written as a number") HDU(Bintable, (column1 = values,), cards;
			standard = :fitsv4)
		@test made.cards["TNULL1"] == 2
		#  and a compressed image of the data of an HDU that has it has the number
		bytes = short(str("BLANK", "2"))
		source = logged(bytes; standard = :fitsv4)[1][1]
		compressed = with_logger(() -> HDU(ZImage, source; standard = :fitsv4), NullLogger())
		@test isequal(logged(written([HDU(Primary), compressed]); standard = :fitsv4)[1][2].data, [1, missing, 3])
	end

	@testset "a primary array that is made with the cards of an extension" begin
		data = Int16[1 2; 3 4]
		image = logged(written([HDU(Primary), HDU(Image, data, Card{<:Any}[Card("OBJECT", "x"), Card("INHERIT", true)])]))[1][2]
		for standard in (:cfitsio, :fitsv4)
			made = HDU(Primary, image.data, image.cards; standard)
			@test !any(key -> haskey(made.cards, key), ("XTENSION", "PCOUNT", "GCOUNT", "INHERIT"))
			hdus, log = logged(written([made]); standard)
			@test hdus[1] isa HDU{Primary} && hdus[1].data == data && hdus[1].cards["OBJECT"] == "x" && isempty(log)
		end
	end

	@testset "compressed images of 64-bit integers, which cfitsio does not have" begin
		values = Int64[10i + j for i in 1:4, j in 1:3]
		for data in (values, UInt64.(values))
			made = @test_logs (:warn, r"cfitsio has no compressed images of them") HDU(ZImage, data)
			bytes = with_logger(() -> written([HDU(Primary), made]), NullLogger())
			hdus, log = logged(bytes)
			@test hdus[2].data == data && occursin("cfitsio has no compressed images of them", log)
			made = @test_logs HDU(ZImage, data; standard = :fitsv4)
			hdus, log = logged(written([HDU(Primary), made]); standard = :fitsv4)
			@test hdus[2].data == data && isempty(log)
		end
		@test_logs HDU(ZImage, Int32.(values))
	end

	@testset "a compressed image that is made with the cards of another" begin
		compressed(image) = logged(written([HDU(Primary), image]))[1][2]
		kept(hdu) = [(card.key, card.value) for card in hdu.cards if occursin(r"^Z(CMPTYPE|TILE\d|QUANTIZ|DITHER0|NAME\d|VAL\d)$|^FZQVALUE$", card.key)]
		values = Float32[sin(i) + j for i in 1:12, j in 1:8]
		integers = Int16[mod(3i + 5j, 100) for i in 1:12, j in 1:8]
		for (data, keywords) in ((values, (compression = FITSFiles.Gzip{Float32}(; shuffle = true), quantize = 0, tile = (12, 4))),
				(values, (compression = FITSFiles.NoCompression{Float32}(),)),
				(values, (compression = FITSFiles.Gzip{Float32}(), quantize = 16.0, dither = 2, seed = 7)),
				(integers, (compression = FITSFiles.PLIO(; npix = 1), tile = (6, 2))),
				(integers, (compression = FITSFiles.HCompress(),)),
				(integers, (compression = FITSFiles.Rice{Int16}(; blocksize = 16, npix = 1),)))
			source = compressed(HDU(ZImage, data; keywords...))
			copied = compressed(HDU(ZImage, source.data, source.cards))
			#  (quantized values are quantized again, so they are not the same)
			@test kept(copied) == kept(source)
			@test maximum(abs, copied.data .- source.data) <= (haskey(source.cards, "ZQUANTIZ") ? 0.05 : 0)
		end

		lossless = compressed(HDU(ZImage, values; compression = FITSFiles.Gzip{Float32}(), quantize = 0, tile = (12, 4)))
		@test lossless.data == values
		#  keywords that are given are followed
		@test haskey(compressed(HDU(ZImage, values, lossless.cards; quantize = 8)).cards, "ZQUANTIZ")
		#  a compression that cannot keep the values without loss quantizes them
		copied = compressed(HDU(ZImage, values, lossless.cards; compression = FITSFiles.Rice{Int32}(; npix = 1)))
		@test copied.cards["ZCMPTYPE"] == "RICE_1" && haskey(copied.cards, "ZQUANTIZ")
		#  the tiles are those of an image of the same size
		@test compressed(HDU(ZImage, values[1:6, :], lossless.cards)).cards["ZTILE2"] == 1
		#  an algorithm that cannot compress the data is replaced by the default
		source = compressed(HDU(ZImage, integers; compression = FITSFiles.PLIO(; npix = 1)))
		@test compressed(HDU(ZImage, values, source.cards)).cards["ZCMPTYPE"] == "RICE_1"
		@test compressed(HDU(ZImage, UInt32.(integers), source.cards)).cards["ZCMPTYPE"] == "RICE_1"
		source = compressed(HDU(ZImage, integers; compression = FITSFiles.HCompress()))
		for shape in ((3, 32), (96,))
			copied = compressed(HDU(ZImage, reshape(integers, shape), source.cards))
			@test copied.cards["ZCMPTYPE"] == "RICE_1" && copied.data == reshape(integers, shape)
		end
		#  with :fitsv4, the tiles of H-compress have any size, and a divisor, which it does not have, is left out, so the copy is without loss
		source = logged(written([HDU(Primary), HDU(ZImage, integers; compression = FITSFiles.HCompress(), tile = (12, 2), standard = :fitsv4)]); standard = :fitsv4)[1][2]
		copied = logged(written([HDU(Primary), HDU(ZImage, integers, source.cards; standard = :fitsv4)]); standard = :fitsv4)[1][2]
		@test copied.cards["ZCMPTYPE"] == "HCOMPRESS_1" && copied.cards["ZTILE2"] == 2 && copied.data == integers
		source = compressed(HDU(ZImage, integers; compression = FITSFiles.HCompress(; divisor = 4)))
		made = with_logger(() -> HDU(ZImage, integers, source.cards; standard = :fitsv4), NullLogger())
		copied = logged(written([HDU(Primary), made]); standard = :fitsv4)[1][2]
		@test source.cards["ZVAL1"] == -4 && copied.cards["ZCMPTYPE"] == "HCOMPRESS_1" && copied.cards["ZVAL1"] == 0 && copied.data == integers
		#  the Rice of 64-bit integers, which cfitsio does not have
		long = Int64.(integers)
		source = logged(written([HDU(Primary), HDU(ZImage, long; standard = :fitsv4)]); standard = :fitsv4)[1][2]
		made = with_logger(() -> HDU(ZImage, long, source.cards; standard = :cfitsio), NullLogger())
		@test made.cards["ZCMPTYPE"] == "GZIP_2"
	end

	@testset "arrays of a compressed table that are not in the file" begin
		#  the descriptors of two arrays of 11 and 0 bits, of which the first has no compressed bytes, as cfitsio writes them
		big(T, values...) = collect(reinterpret(UInt8, hton.(T[values...])))
		descriptors = vcat(big(Int32, 11, 0, 0, 0), big(Int64, 0, 0, 0, 0))
		heap = FITSFiles.encode(FITSFiles.Gzip{UInt8}(), descriptors)
		n = length(heap)
		header = bintable(("1QB($n)",), 16, 1, str("TTYPE1", "bits"), val("ZTABLE", "T"), val("ZTILELEN", 2), val("ZNAXIS1", 8), val("ZNAXIS2", 2),
			val("ZPCOUNT", 2), str("ZFORM1", "1PX(11)"), str("ZCTYP1", "GZIP_1"); pcount = n)
		bytes = file(header, vcat(big(Int64, n, 0), heap))
		hdus, log = logged(bytes)
		@test hdus[2].data.bits == [BitVector(), BitVector()]
		@test occursin("Arrays of the column 1 of the tile 1 have elements, but no compressed bytes", log) && occursin("(1 of 2)", log)
		@test written(hdus) == bytes
	end

	@testset "limits of the data of a column that are not numbers are not used" begin
		for header in (asciitable(("I4",), (1,), 4, 1, str("TDMIN1", "abc")), bintable(("1J",), 4, 1, str("TLMAX1", "abc")))
			key = occursin("TDMIN1", String(copy(header))) ? "TDMIN1" : "TLMAX1"
			hdus, log = logged(file(header, Vector{UInt8}("  12"); byte = key == "TDMIN1" ? 0x20 : 0x00))
			@test occursin("$key must be a number, but its value is \"abc\", so it is not used.", log)
		end
	end

	@testset "a THEAP that is not an integer and has no heap" begin
		for theap in (str("THEAP", "abc"), val("THEAP", 2.5), val("THEAP", "T"), val("THEAP", "(1, 2)"))
			bytes = file(bintable(("1J",), 4, 1, theap), UInt8[0, 0, 0, 7])
			hdus, log = logged(bytes)
			@test occursin("THEAP must be an integer", log) && hdus[2].data[1] == [7]
			@test_throws ArgumentError written(hdus)
			@test with_logger(() -> written(hdus; strict = false), NullLogger()) == bytes
			hdus[2].data[1][1] = 8
			changed = with_logger(() -> written(hdus; strict = false), NullLogger())
			@test logged(changed)[1][2].data[1] == [8]
		end
	end

	@testset "text after the END keyword" begin
		for image in ("END     junk", "END     = 1")
			bytes = fill_(Vector{UInt8}(join(card.((val("SIMPLE", "T"), val("BITPIX", 8), val("NAXIS", 0), image)))), 0x20)
			hdus, log = logged(bytes)
			@test occursin("The END keyword has text in bytes 9 to 80", log)
			@test written(hdus) == primary()
		end
	end

	@testset "a BLANK that is not a value of the data" begin
		bytes = vcat(block(val("SIMPLE", "T"), val("BITPIX", 8), val("NAXIS", 1), val("NAXIS1", 2), val("BLANK", 300)), fill_(UInt8[1, 2]))
		hdus, log = logged(bytes)
		@test occursin("BLANK, 300, is not a value of the UInt8", log) && hdus[1].data == [1, 2]
		@test with_logger(() -> written(hdus; strict = false), NullLogger()) == bytes
		made = with_logger(() -> HDU(Primary, Union{UInt8, Missing}[1, missing], [Card("BLANK", 300)]), NullLogger())
		@test_throws ArgumentError with_logger(() -> written([made]; strict = false), NullLogger())
	end

	@testset "scaled data of a stream that are not changed are written as they were read" begin
		be(values...) = reduce(vcat, [collect(reinterpret(UInt8, [hton(v)])) for v in values])
		for (bitpix, data) in ((-32, be(1f0, 2f0, 3f0)), (64, be(1, 2, typemax(Int64))), (16, be(Int16(1), Int16(2), Int16(3)))),
			(scale, zero) in ((0.0, 1.0), (0.1, 0.3), (1.0, 0.1))
			bytes = vcat(block(val("SIMPLE", "T"), val("BITPIX", bitpix), val("NAXIS", 1), val("NAXIS1", 3), val("BSCALE", scale),
				val("BZERO", zero)), fill_(data))
			hdus, _ = logged(bytes)
			@test with_logger(() -> written(hdus), NullLogger()) == bytes
		end
	end

	@testset "a scale card that is changed is not that of the data" begin
		values = reduce(vcat, [collect(reinterpret(UInt8, [hton(v)])) for v in (1f0, 2f0, 3f0)])
		bytes = vcat(block(val("SIMPLE", "T"), val("BITPIX", -32), val("NAXIS", 1), val("NAXIS1", 3), val("BSCALE", 2.0)), fill_(values))
		mktemp() do path, io
			write(io, bytes); close(io)
			for source in (path, IOBuffer(bytes))
				hdus = fits(source)
				@test hdus[1].data == [2, 4, 6]
				getfield(hdus[1], :cards)["BSCALE"] = 3.0
				@test_throws ArgumentError written(hdus)
			end
		end
	end

	@testset "numbers of an ASCII table that cfitsio reads" begin
		bytes = file(asciitable(("I4", "F6.1", "E8.2", "F4.1"), (1, 5, 11, 19), 22, 1), Vector{UInt8}(" 1.51,5   1.5E       -"); byte = 0x20)
		for standard in (nothing, :fitsv4)
			hdus, log = logged(bytes; standard)
			@test [only(column) for column in hdus[2].data] == [1, 1.5, 1.5, 0]
			@test occursin("has a fraction, which an integer field does not have", log)
			@test occursin("is not a number of the standard", log) == (standard == :fitsv4)
			@test written(hdus) == bytes
		end
	end

	@testset "checksums of data that are changed" begin
		for (hdus, change!) in (([HDU(Primary, Int16[1, 2, 3])], hdus -> hdus[1].data[1] = 9),
				([HDU(Random, (a = Int16[1, 2], data = Int16[1 2; 3 4]))], hdus -> hdus[1].data.a[1] = 9),
				([HDU(Primary), HDU(Image, Float32[1 2])], hdus -> hdus[2].data[1] = 9),
				([HDU(Primary), HDU(Bintable, (a = Int32[1, 2],))], hdus -> hdus[2].data.a[1] = 9),
				([HDU(Primary), HDU(ZImage, Int16[1 2; 3 4])], hdus -> hdus[2].data[1] = 9))
			mktemp() do path, io
				close(io)
				write(path, hdus; checksum = true)
				for source in (path, IOBuffer(read(path)))
					made = fits(source)
					foreach(hdu -> hdu.data, made)
					@test written(made) == read(path)
					change!(made)
					bytes = written(made)
					@test_logs min_level = Logging.Warn foreach(hdu -> hdu.data, fits(IOBuffer(bytes); checksum = true))
				end
			end
		end
	end

	@testset "keywords without a value that give the type of the HDU" begin
		for key in ("PCOUNT", "GCOUNT")
			counts = (val("PCOUNT", key == "PCOUNT" ? "" : 0), val("GCOUNT", key == "GCOUNT" ? "" : 1))
			header = block(str("XTENSION", "IMAGE"), val("BITPIX", 8), val("NAXIS", 1), val("NAXIS1", 2), counts...)
			#  CFITSIO takes a PCOUNT without a value for none, and cannot read the data without that of GCOUNT
			if key == "GCOUNT"
				@test_throws ArgumentError logged(file(header, UInt8[1, 2]))
			else
				hdus, log = logged(file(header, UInt8[1, 2]))
				@test occursin("PCOUNT must be an integer, but its value is missing, so it is not used", log)
				@test hdus[end].data == UInt8[1, 2]
			end
		end
		header = block(val("SIMPLE", "T"), val("BITPIX", 8), val("NAXIS", 2), val("NAXIS1", ""), val("NAXIS2", 2), val("GROUPS", "T"),
			val("PCOUNT", 1), val("GCOUNT", 1))
		@test_throws ArgumentError logged(vcat(header, fill_(UInt8[1, 2, 3])))
	end

	@testset "a THEAP of random groups is not used" begin
		for theap in (val("THEAP", 1.5), str("THEAP", "abc"), val("THEAP", ""), val("THEAP", -1))
			header = block(val("SIMPLE", "T"), val("BITPIX", 8), val("NAXIS", 2), val("NAXIS1", 0), val("NAXIS2", 2), val("GROUPS", "T"),
				val("PCOUNT", 1), val("GCOUNT", 1), theap)
			bytes = vcat(header, fill_(UInt8[1, 2, 3]))
			hdus, _ = logged(bytes)
			@test hdus[1].data.param1 == [1] && written(hdus) == bytes
		end
	end

	@testset "reserved keywords of another type" begin
		for (bytes, message) in ((file(bintable(("1J",), 4, 1, val("ZIMAGE", 1.5)), zeros(UInt8, 4)), "ZIMAGE must be a logical"),
				(file(asciitable(("I4",), (1,), 4, 1, val("INHERIT", 1.5)), Vector{UInt8}("  12"); byte = 0x20), "INHERIT must be a logical"),
				(file(extension("IMAGE", (2,), val("XTENSION", 1.5)), UInt8[1, 2]), "\"XTENSION\" appears more than once"),
				(img(val("BLANK", "T")), "BLANK must be an integer, but its value is true"))
			hdus, log = logged(bytes)
			@test occursin(message, log)
			@test_throws ArgumentError written(hdus)
		end
	end

	@testset "integers that an Int does not hold" begin
		huge = "99999999999999999999"
		for image in (val("BLANK", huge), val("EXTVER", "1E300"), val("WCSAXES", huge), val("THEAP", huge))
			header = block(str("XTENSION", "IMAGE"), val("BITPIX", 16), val("NAXIS", 1), val("NAXIS1", 1), val("PCOUNT", 0), val("GCOUNT", 1), image)
			bytes = file(header, UInt8[0, 1])
			hdus, _ = logged(bytes)
			@test hdus[2].data == [1] && with_logger(() -> written(hdus; strict = false), NullLogger()) == bytes
			@test with_logger(() -> hdus[2].wcs, NullLogger()) isa Any
		end
		#  an undefined value that is not one of the column is not used, and the heap is after the rows if PCOUNT is 0
		for image in (val("TNULL1", huge), val("THEAP", huge))
			bytes = file(bintable(("1J",), 4, 1, image), UInt8[0, 0, 0, 7])
			hdus, _ = logged(bytes)
			@test hdus[2].data[1] == [7] && with_logger(() -> written(hdus; strict = false), NullLogger()) == bytes
		end
		bytes = file(bintable(("1J",), 4, 1, val("THEAP", huge); pcount = 4), zeros(UInt8, 8))
		@test_throws ArgumentError logged(bytes)
	end

	@testset "the sizes of compressed HDUs are integers that an Int holds" begin
		image = written([HDU(Primary), HDU(FITSFiles.ZImage, Int16[1 2; 3 4])])
		table = written([HDU(Primary), HDU(FITSFiles.ZTable, (a = Int32[1:4;],))])
		change(bytes, key, value) = (at = first(findfirst(codeunits(rpad(key, 8) * "="), bytes));
			[bytes[1:at-1]; codeunits(card(val(key, value))); bytes[at+80:end]])
		for (bytes, keys) in ((image, ("ZNAXIS", "ZNAXIS1", "ZTILE1")), (table, ("ZNAXIS1", "ZNAXIS2", "ZTILELEN", "ZPCOUNT")))
			for key in keys
				@test_throws ArgumentError logged(change(bytes, key, "99999999999999999999"))
			end
		end
		#  a row of the table has the bytes of its fields
		hdus, log = logged(change(table, "ZNAXIS1", 6))
		@test occursin("ZNAXIS1 is 6, but the fields ZFORMn of the table have 4 bytes", log)
		@test_throws ArgumentError written(hdus)
	end

	@testset "sizes that the file does not bound" begin
		compressed(data) = written([HDU(Primary), HDU(FITSFiles.ZImage, data)])
		image = compressed(Int16[1 2; 3 4])
		table = written([HDU(Primary), HDU(FITSFiles.ZTable, (a = Int32[1:4;],))])
		change(bytes, pairs...) = foldl((made, (key, value)) -> (at = first(findfirst(codeunits(rpad(key, 8) * "="), made));
			[made[1:at-1]; codeunits(card(val(key, value))); made[at+80:end]]), pairs; init = bytes)
		#  the tiles are the rows of the table, which is seen before the image is made
		@test_throws ArgumentError logged(change(image, "ZNAXIS1" => 10^15))
		#  and data that are more than the memory holds are not made
		@test_throws ArgumentError logged(change(image, "ZNAXIS1" => 10^15, "ZTILE1" => 10^15))
		@test_throws ArgumentError logged(change(table, "ZNAXIS1" => 10^15))
		#  the blocks of the data of a file are at positions that an Int holds
		for nrows in (typemax(Int), typemax(Int) - 2880)
			@test_throws ArgumentError logged(file(asciitable(("I1",), (1,), 1, nrows), Vector{UInt8}("1"); byte = 0x20))
		end
		#  the rows of the table after the tiles of the image are not read
		hdus, log = logged(change(compressed(Int16[1 2; 3 4]), "ZNAXIS2" => 1))
		@test occursin("NAXIS2 of the compressed image is 2, but the image has 1 tiles", log) && hdus[2].data == reshape(Int16[1, 3], 2, 1)
		@test_throws ArgumentError written(hdus)
	end

	@testset "a column of tiles that is not of arrays" begin
		bytes = written([HDU(Primary), HDU(FITSFiles.ZImage, Float32[1 2; 3 4] ./ 7)])
		#  TFORM1 = '1PB' as a column of logicals
		bytes[first(findfirst(codeunits("TFORM1  = '1PB"), bytes)) + 11] = UInt8('L')
		@test_throws "must be an array (Sect. 10.1.3)" logged(bytes; standard = :fitsv4)
		@test_throws "does not open" logged(bytes)
		#  TFORM2 = '1D' of ZSCALE as a column of no numbers
		ramp = Float32[mod(7i + 3j * j, 50) / 7 for i in 1:40, j in 1:6]
		bytes = written([HDU(Primary), HDU(FITSFiles.ZImage, ramp)])
		bytes[first(findfirst(codeunits("TFORM2  = '1D"), bytes)) + 11] = UInt8('0')
		@test_throws "ZSCALE of the compressed image has no value" logged(bytes; standard = :fitsv4)
	end

	@testset "a binary table without TFIELDS" begin
		header = block(str("XTENSION", "BINTABLE"), val("BITPIX", 8), val("NAXIS", 2), val("NAXIS1", 0), val("NAXIS2", 0), val("PCOUNT", 0),
			val("GCOUNT", 1))
		bytes = vcat(primary(), header)
		@test_throws ArgumentError logged(bytes)
		hdus, log = logged(bytes; standard = :fitsv4)
		@test occursin("TFIELDS is missing, but it is a mandatory keyword of a BINTABLE extension", log)
		@test_throws ArgumentError written(hdus)
		@test with_logger(() -> written(hdus; strict = false), NullLogger()) == bytes
	end

	@testset "bytes that are not ASCII" begin
		#  a header of one pixel of 16 bits that is 1, with the records, one byte of which may not be of a character
		pixel(images...; head = (val("SIMPLE", "T"), val("BITPIX", 16), val("NAXIS", 1), val("NAXIS1", 1))) =
			vcat(block(head..., images...), fill_(UInt8[0x00, 0x01]))
		required = (val("SIMPLE", "T"), val("BITPIX", 16) * " / \xb5m", val("NAXIS", 1), val("NAXIS1", 1) * " / µm")
		for (standard, stored) in ((:cfitsio, 101), (:lenient, 101))
			#  cfitsio reads the value of a record with such bytes in its comment, which is written as it was read
			for bytes in (pixel(; head = required), pixel(val("BZERO", 100) * " / \xb5m"))
				hdus, log = logged(bytes; standard)
				@test occursin("not of the form of a keyword record", log) == (standard == :cfitsio) && hdus[1].data[1] in (1, stored)
				@test_throws ArgumentError written(hdus)
				@test with_logger(() -> written(hdus; strict = false), NullLogger()) == bytes
			end
			hdus, _ = logged(pixel(val("BZERO", 100) * " / \xb5m", "OBJECT  = 'caf\xe9'"); standard)
			@test hdus[1].data == [101] && hdus[1, "OBJECT"] == "caf?"
		end
		#  the standard does not have them, and reads the values of such records with a warning
		@test logged(pixel(val("BZERO", 100) * " / \xb5m"); standard = :fitsv4)[1][1].data == [101]
		@test logged(pixel(; head = required); standard = :fitsv4)[1][1].data == [1]
		#  bytes that are not of a character are nowhere an error of their own
		for record in ("CTYPE1  = 'RA\xb5--TAN'", "STANDARD= 'cfits\xff'", "OB\xffECT  = 1", "NAXIS\xff1 = 1", "COMMENT caf\xe9",
			"HIERARCH a\xff = 1", val("BZERO", "1\xff"), "DATE    = '\xff'"), standard in (:cfitsio, :fitsv4, :lenient)
			bytes = pixel(record)
			hdus = logged(bytes; standard)[1]
			@test with_logger(() -> (hdus[1].wcs; written(hdus; strict = false)), NullLogger()) == bytes
		end
		#  an XTENSION with such a byte is not that of an extension of the standard
		bytes = vcat(primary(), extension("IMAG\xff", (0,)))
		hdus = logged(bytes)[1]
		@test with_logger(() -> written(hdus; strict = false), NullLogger()) == bytes
	end

	@testset "a header with neither SIMPLE nor XTENSION" begin
		@test_throws ArgumentError logged(block(val("BITPIX", 8), val("NAXIS", 0)))
	end

	@testset "a WCS of a table whose TFIELDS is not a number" begin
		bytes = vcat(primary(), block(str("XTENSION", "TABLE"), val("BITPIX", 8), val("NAXIS", 2), val("NAXIS1", 0), val("NAXIS2", 0),
			val("PCOUNT", 0), val("GCOUNT", 1), str("TFIELDS", "none")))
		@test_throws ArgumentError with_logger(() -> fits(IOBuffer(bytes))[2].wcs, NullLogger())
	end

	@testset "a TDIMn of one dimension" begin
		for (form, row, data) in (("2I", 4, zeros(UInt8, 4)), ("2A", 2, Vector{UInt8}("ab")))
			bytes = file(bintable((form,), row, 1, str("TDIM1", "(3)")), data)
			hdus, log = logged(bytes)
			@test occursin("TDIM1, 3, has 3 elements, more than the 2 of TFORM1", log)
			@test_throws ArgumentError written(hdus)
			@test with_logger(() -> written(hdus; strict = false), NullLogger()) == bytes
		end
		#  and an array of variable length that is shorter than the dimension, which is said when it is read
		bytes = file(bintable(("1PB",), 8, 1, str("TDIM1", "(3)"); pcount = 2), vcat(reinterpret(UInt8, hton.(Int32[2, 0])), UInt8[1, 2]))
		@test occursin("has 3 elements, but 1 of its arrays has fewer", logged(bytes)[2])
	end

	@testset "the counts of a compressed IMAGE extension" begin
		image = HDU(FITSFiles.Image, Int16[1 2; 3 4])
		for (key, keyword, count) in (("ZPCOUNT", "PCOUNT", 0), ("ZGCOUNT", "GCOUNT", 1))
			bytes = written([HDU(Primary), HDU(FITSFiles.ZImage, image)])
			bytes[first(findfirst(codeunits(rpad(key, 8) * "="), bytes)) + 29] = UInt8('5')
			hdus, log = logged(bytes)
			@test occursin("$key is 5, but that of an IMAGE extension is $count", log)
			@test_throws ArgumentError written(hdus)
			@test with_logger(() -> HDU(hdus[2]).cards[keyword], NullLogger()) == count
		end
	end

	@testset "celestial axes in another unit of angle than degrees" begin
		axes = (val("BITPIX", 8), val("NAXIS", 2), val("NAXIS1", 1), val("NAXIS2", 1), str("CTYPE1", "RA---TAN"), str("CTYPE2", "DEC--TAN"),
			str("CUNIT1", "arcsec"), str("CUNIT2", "arcsec"), val("CRVAL1", 36000.0), val("CRVAL2", 72000.0), val("CDELT1", 3600.0), val("CDELT2", 3600.0))
		bytes = vcat(block(val("SIMPLE", "T"), axes...), fill_(UInt8[1]))
		hdus, log = logged(bytes)
		@test occursin("CUNIT1 is \"arcsec\", but celestial coordinates are in degrees", log)
		wcs = hdus[1].wcs.default
		@test wcs.cunit == ["deg", "deg"] && wcs.crval == [10.0, 20.0] && wcs.cdelt == [1.0, 1.0] && wcs([0.0, 0.0]) ≈ [10.0, 20.0]
		@test written(hdus) == bytes

		#  a unit that is not of angle is read as degrees
		bytes = vcat(block(val("SIMPLE", "T"), axes[1:6]..., str("CUNIT1", "m"), axes[8:end]...), fill_(UInt8[1]))
		hdus, log = logged(bytes)
		@test occursin("CUNIT1 is \"m\", but celestial coordinates are in degrees", log)
		@test hdus[1].wcs.default.crval == [36000.0, 20.0]
		@test written(hdus) == bytes
	end

	@testset "FELO of AIPS without a frame" begin
		cards = [Card("CTYPE1", "FELO"), Card("CUNIT1", "m/s"), Card("CRVAL1", 1e5), Card("CDELT1", 2e3), Card("CRPIX1", 50.0), Card("RESTFRQ", 1.42040575e9)]
		wcs = HDU(Primary, zeros(UInt8, 1), cards).wcs.default
		@test wcs.ctype == ["VOPT-F2W"] && wcs([1.0]) ≈ [2032.0143516305]
	end

	@testset "parameters of a WCS with other numbers than 0 to 99" begin
		for key in ("PV2_01", "PV2_100", "PS100_1", "PC01_1")
			bytes = file(extension("IMAGE", (2,), val(key, 1.0)), UInt8[1, 2])
			hdus, log = logged(bytes)
			@test occursin("$key is not a keyword of a WCS", log)
			@test_throws ArgumentError written(hdus)
			@test with_logger(() -> written(hdus; strict = false), NullLogger()) == bytes
		end
	end

	@testset "a copy of a conforming extension" begin
		for (header, data) in ((extension("FOREIGN", (2,)), UInt8[1, 2]), (extension("FOREIGN", (2,); pcount = 2), UInt8[1, 2, 3, 4]),
			(extension("FOREIGN", (2, 2)), UInt8[1, 2, 3, 4]))
			bytes = file(header, data)
			hdus = logged(bytes)[1]
			copied = HDU(FITSFiles.Conform, hdus[2].data, hdus[2].cards)
			@test written([hdus[1], copied]) == bytes
			#  data of another shape than the cards have their own shape, without the parameters of the heap
			other = HDU(FITSFiles.Conform, UInt8[5, 6, 7], hdus[2].cards)
			@test size(other) == (3,) && other.cards["PCOUNT"] == 0 && fits(IOBuffer(written([hdus[1], other])))[2].data == [5, 6, 7]
		end
		@test_throws ArgumentError HDU(FITSFiles.Conform, ["a"], [Card("XTENSION", "FOREIGN")])
	end

	#  the bytes with the card of the key in the header of the first extension replaced, or added
	function recarded(bytes, key, value)
		bytes = copy(bytes)
		found = findfirst(codeunits(rpad(key, 8) * "="), bytes)
		at = first(isnothing(found) ? findnext(codeunits(rpad("END", 80)), bytes, 2881) : found)
		bytes[at:(at + 79)] = codeunits(rpad(rpad(key, 8) * "= " * value, 80))
		isnothing(found) && (bytes[(at + 80):(at + 159)] = codeunits(rpad("END", 80)))
		bytes
	end
	quietly(f) = with_logger(f, NullLogger())

	@testset "a compressed table whose keywords are written otherwise is restored" begin
		table = written([HDU(Primary), HDU(FITSFiles.ZTable, (a = Int32[1, 2], b = Float32[1, 2]))])
		#  (a scale or a zero that is a string is not used by cfitsio, and is read as the number otherwise)
		for (key, value, cfitsio, others) in (("TSCAL1", "'2'", [1, 2], [2, 4]), ("TZERO1", "'5'", [1, 2], [6, 7]), ("TSCAL1", "2", [2, 4], [2, 4]),
				("TSCAL1", "'abc'", [1, 2], [1, 2]), ("TSCAL1", "", [1, 2], [1, 2]), ("TDMIN1", "'1'", [1, 2], [1, 2]),
				("ZNAXIS1", "'8'", nothing, [1, 2]), ("ZNAXIS2", "2.0", nothing, [1, 2])), standard in (:cfitsio, :fitsv4, :lenient)
			bytes = recarded(table, key, value)
			a = standard == :cfitsio ? cfitsio : others
			load(source) = quietly(() -> fits(IOBuffer(source); standard)[2])
			#  (cfitsio does not restore a table whose size is not an integer)
			isnothing(a) && (@test_throws "is not an integer" load(bytes); continue)
			@test quietly(() -> load(bytes).data.a) == a
			restored = quietly(() -> HDU(Bintable, load(bytes)))
			@test quietly(() -> restored.data.a) == a && restored.cards["NAXIS1"] === 8 && restored.cards["NAXIS2"] === 2
			#  it is compressed again, from the bytes of the table
			again = quietly(() -> HDU(FITSFiles.ZTable, restored; tilelen = 1))
			@test quietly(() -> again.data.a) == a
			@test quietly(() -> load(written([HDU(Primary), again]; strict = false)).data.a) == a
			#  and a table whose data are changed is written
			changed = quietly() do
				hdu = load(bytes)
				hdu.data.a[1] = hdu.data.a[2]
				load(written([HDU(Primary), hdu]; strict = false)).data.a
			end
			@test changed == [a[2], a[2]]
		end
		#  a format in lower case, which :lenient reads
		restored = quietly(() -> HDU(Bintable, fits(IOBuffer(recarded(table, "ZFORM1", "'1j'")); standard = :lenient)[2]))
		@test restored.cards["TFORM1"] == "1j" && restored.data.a == [1, 2]
		#  a zero of a compressed image that is not a number is not that of the image that is restored
		image = written([HDU(Primary), HDU(FITSFiles.ZImage, Int16[1 2; 3 4])])
		for standard in (:cfitsio, :fitsv4, :lenient)
			restored = quietly(() -> HDU(Image, fits(IOBuffer(recarded(image, "BZERO", "'abc'")); standard)[2]))
			@test restored.data == [1 2; 3 4]
		end
	end

	@testset "the keywords of the columns of the compressed bytes of an image" begin
		#  the integers are in COMPRESSED_DATA, and the small floating-point image is in GZIP_COMPRESSED_DATA
		for (image, column) in ((Int16[1 2; 3 4], 1), (Float32[1.5 2.5; 3.5 4.5], 2)),
				(root, value, scales) in (("TSCAL", "2", true), ("TZERO", "5", true), ("TSCAL", "1", false), ("TSCAL", "'2'", false),
					("TNULL", "0", false), ("TDIM", "'(2,2)'", false)), standard in (:cfitsio, :fitsv4, :lenient)
			bytes = recarded(written([HDU(Primary), HDU(FITSFiles.ZImage, image)]), "$root$column", value)
			hdus, log = logged(bytes; standard)
			@test hdus[2].data == image
			@test occursin("holds the compressed bytes", log) == (scales && standard != :lenient)
			scales && standard != :lenient && @test_throws ArgumentError quietly(() -> written(hdus))
			@test quietly(() -> written(hdus; strict = false)) == bytes
		end
	end

	@testset "a copy whose keyword has a value of another kind" begin
		for value in ("abc", missing, 1.0 + 2.0im)
			value === missing ||
				@test_throws ArgumentError with_logger(() -> HDU(Bintable, (a = [1.5],), [Card("TSCAL1", value)]), NullLogger())
			@test with_logger(() -> HDU(Bintable, (a = [1.5],), [Card("TDMAX1", value)]), NullLogger()) isa HDU
		end
		#  a keyword without a value is left out, with a warning
		hdu = @test_logs (:warn, r"TSCAL1 must be a number, but its value is missing, so it is not used") match_mode = :any HDU(
			Bintable, (a = [1.5],), [Card("TSCAL1", missing)])
		@test hdu.data == (a = [1.5],)
		#  the compressed table of a table whose format is in lower case, which :lenient reads
		bytes = written([HDU(Primary), HDU(FITSFiles.ZTable, (a = Int32[1, 2],))])
		bytes[first(findfirst(codeunits("ZFORM1  = '1J"), bytes)) + 12] = UInt8('j')
		hdus = logged(bytes; standard = :lenient)[1]
		@test HDU(FITSFiles.ZTable, hdus[2].data, hdus[2].cards).data == (a = Int32[1, 2],)
		#  a ZTHEAP that is a string, and a FZALGOR and a ZHECKSUM with no value
		made = HDU(FITSFiles.ZTable, (a = Int32[1, 2],))
		for card in (Card("ZTHEAP", "8"), Card("FZALGOR", missing), Card("ZHECKSUM", missing))
			cards = [filter(c -> c.key != card.key, made.cards); card]
			@test with_logger(() -> HDU(FITSFiles.ZTable, (a = Int32[1, 2],), cards), NullLogger()) isa HDU
		end
	end

	@testset "a parameter of a compression without a value" begin
		bytes = written([HDU(Primary), HDU(FITSFiles.ZImage, Int16[1 2; 3 4])])
		at = first(findfirst(codeunits("ZVAL1   ="), bytes))
		bytes[at+10:at+79] .= UInt8(' ')
		#  CFITSIO does not open it
		@test_throws "does not have ZVAL1 with a value" logged(bytes)
		hdus, log = logged(bytes; standard = :fitsv4)
		@test occursin("ZVAL1 has no value", log) && hdus[2].data == Int16[1 2; 3 4]
	end

	@testset "an HDU that is made with BLANK has no warning" begin
		for type in (Primary, Image, FITSFiles.ZImage)
			@test_logs min_level = Logging.Warn HDU(type, Int16[1 2; 3 4], [Card("BLANK", -1)])
		end
	end

	@testset "the integers of a header are those of an Int64" begin
		huge = "99999999999999999999"
		for (image, named) in ((val("BIG", huge), "\"BIG\""), (val("BIG", "-" * huge), "\"BIG\""),
				(rpad("BIG", 8) * "= (1, $huge)", "\"BIG\""), ("HIERARCH ESO A = $huge", "\"ESO A\""))
			hdus, log = logged(primary(image))
			@test occursin("The integer value of $named is beyond those of an Int64", log)
			@test_throws ArgumentError written(hdus)
			@test with_logger(() -> written(hdus; strict = false), NullLogger()) == primary(image)
			@test isempty(logged(primary(image); standard = :lenient)[2])
		end
		@test_logs (:warn, r"\"BIG\" is beyond those of an Int64") HDU(Primary, Int16[1], [Card("BIG", big(10)^20)])
		#  the limits of an Int64 are integers of a header
		@test isempty(logged(primary(val("A", typemax(Int64)), val("B", typemin(Int64))))[2])
		#  the offsets of the unsigned 64-bit integers are 2^63
		made = [HDU(Primary, UInt64[1, typemax(UInt64)]), HDU(Bintable, (a = UInt64[1, typemax(UInt64)],))]
		hdus, log = logged(written(made))
		@test isempty(log) && hdus[1].data == [1, typemax(UInt64)] && hdus[2].data.a == [1, typemax(UInt64)]
		hdus, log = logged(written([HDU(Random, (UInt64[1, 2], UInt64[5 6; 7 8]))]))
		@test isempty(log) && hdus[1].data.param1 == [1, 2]
	end

	@testset "more parameters of random groups than the file holds" begin
		groups(pcount, gcount, bytes) = vcat(block(val("SIMPLE", "T"), val("BITPIX", 8), val("NAXIS", 2), val("NAXIS1", 0), val("NAXIS2", 2),
			val("GROUPS", "T"), val("PCOUNT", pcount), val("GCOUNT", gcount)), zeros(UInt8, bytes))
		for bytes in (groups(999999999, 1, 2880), groups(999999999, 0, 0), groups("999999999.0", 1, 2880), groups(typemax(Int64), 1, 2880))
			for standard in (nothing, :lenient)
				@test_throws ArgumentError logged(bytes; standard)
			end
			mktemp() do path, io
				write(io, bytes); close(io)
				@test_throws ArgumentError fits(path)
			end
		end
		#  as many as the file holds are read
		hdus, log = logged(groups(1500, 1, 2880))
		@test length(hdus[1].data) == 1501 && isempty(log)
	end

	#  the bytes with the card of `key`, which is in the header once, replaced
	function changed(bytes, key, card)
		start = first(findfirst(Vector{UInt8}(rpad(key, 8) * "= "), bytes))
		out = copy(bytes)
		out[start:start + 79] .= codeunits(card * " "^(80 - ncodeunits(card)))
		out
	end

	@testset "a tab that CFITSIO reads other values after is warned about by :cfitsio" begin
		table = written([HDU(Int16[], missing), HDU(ZTable, (a = Int32[1, 2],))])
		images = written([HDU(Int16[], missing), HDU(ZImage, Int16[1 2; 3 4])])
		groups = vcat(block(val("SIMPLE", "T"), val("BITPIX", 16), val("NAXIS", 2), val("NAXIS1", 0), val("NAXIS2", 2),
			val("GROUPS", "T"), val("PCOUNT", 0), val("GCOUNT", 1)), fill_(UInt8[0, 1, 0, 2]))
		for (bytes, key) in ((table, "ZTABLE"), (images, "ZIMAGE"), (groups, "GROUPS"))
			before = changed(bytes, key, rpad(key, 8) * "= \t" * lpad("T", 19))
			hdus, log = logged(before)
			@test occursin("The value of $key follows a tab", log) && written(hdus) == before
			#  CFITSIO reads the value that a tab follows
			hdus, log = logged(changed(bytes, key, val(key, "T") * "\t"))
			@test !occursin("tab", log)
		end
	end

	@testset "the size of a compressed table that is not an integer is refused by :cfitsio" begin
		bytes = written([HDU(Int16[], missing), HDU(ZTable, (a = Int32[1, 2],))])
		for (key, value) in (("ZNAXIS1", "4"), ("ZNAXIS2", "2")), card in (val(key, value * ".0"), str(key, value))
			altered = changed(bytes, key, card)
			@test_throws "whose $key is not an integer" logged(altered)
			for standard in (:fitsv4, :lenient)
				hdus, log = logged(altered; standard)
				@test hdus[2].data.a == [1, 2]
			end
		end
		#  CFITSIO reads those of a compressed image
		images = written([HDU(Int16[], missing), HDU(ZImage, Int16[1 2; 3 4])])
		@test logged(changed(images, "ZNAXIS1", val("ZNAXIS1", "2.0")))[1][2].data == Int16[1 2; 3 4]
	end

	@testset "fields with no name, or an odd one, are warned about by :fitsv4" begin
		#  (an odd name of an ASCII table is warned about when it is read)
		for (type, odd) in ((Bintable, "The name of \"TTYPE2\" should be of letters"), (ZTable, "The name of \"TTYPE2\" should be of letters"),
				(Table, "has characters other than letters"))
			bytes = written([HDU(Int16[], missing), HDU(type, (a = Int32[1, 2], b = Int32[3, 4]))]; standard = :fitsv4)
			hdus, log = logged(bytes; standard = :fitsv4)
			@test isempty(log)
			for (card, message) in ((str("TTYPE2", ""), "\"TTYPE2\" is missing or blank"), (str("TTYPE2", "x-y"), odd),
					("COMMENT", "\"TTYPE2\" is missing or blank"))
				#  (a card that is commentary leaves the field with no name)
				altered = changed(bytes, "TTYPE2", card)
				hdus, log = logged(altered; standard = :fitsv4)
				@test occursin(message, log) && written(hdus) == altered
				@test !occursin(r"should have a name|underscores only", logged(altered; standard = :cfitsio)[2])
			end
		end
	end

	@testset "a scale of floating-point data is warned about by :fitsv4" begin
		message = "should not be used with floating-point data"
		for (type, key) in ((Primary, "BITPIX"), (Image, "BITPIX"), (ZImage, "ZBITPIX")), name in ("BSCALE", "BZERO")
			hdu = HDU(type, Float32[1 2; 3 4], Card[Card(name, name == "BSCALE" ? 1.0 : 0.0)])
			bytes = written(type == Primary ? [hdu] : [HDU(Int16[], missing), hdu]; standard = :fitsv4)
			hdus, log = logged(bytes; standard = :fitsv4)
			@test occursin("\"$name\" $message, whose $key is -32", log)
			@test !occursin(message, logged(bytes; standard = :cfitsio)[2])
		end
		#  a scale of integers is what it is for
		bytes = written([HDU(Primary, Int16[1, 2], Card[Card("BSCALE", 2.0)])]; standard = :fitsv4)
		@test !occursin(message, logged(bytes; standard = :fitsv4)[2])
	end

	@testset "the sums of only some of the HDUs are warned about by :fitsv4" begin
		message = "CHECKSUM or DATASUM, unlike the HDUs before it"
		plain = [HDU(Primary, Int16[1]), HDU(Bintable, (a = Int32[1],))]
		summed = logged(written(plain; checksum = true); standard = :fitsv4)[1]
		for (hdus, word) in (([summed[1], plain[2]], "lacks"), ([plain[1], summed[2]], "has"))
			bytes = vcat(written(hdus[1:1]), written([HDU(Int16[], missing), hdus[2]])[2881:end])
			log = logged(bytes; standard = :fitsv4)[2]
			@test occursin("HDU 2 of a FITS file $word $message", log)
			@test !occursin(message, logged(bytes)[2])
			@test_logs (:warn, Regex(message)) match_mode=:any written(hdus; standard = :fitsv4)
			#  the sums are written to every HDU
			@test_logs min_level=Logging.Warn written(hdus; standard = :fitsv4, checksum = true)
		end
		@test !occursin(message, logged(written(plain; checksum = true); standard = :fitsv4)[2])
	end

	#  the bytes with the cards added before the last END, whose header has room for them
	function added(bytes, images...)
		start = first(findlast(Vector{UInt8}(card("END")), bytes))
		out = copy(bytes)
		out[start:start + 80 * length(images) + 79] .= codeunits(join(card.((images..., "END"))))
		out
	end

	#  the value of the card of `key` in the bytes, without its comment
	function valueof_(bytes, key)
		start = first(findfirst(Vector{UInt8}(rpad(key, 8) * "= "), bytes))
		strip(first(split(String(bytes[start + 10:start + 79]), '/')))
	end

	@testset "the mandatory keywords of the compressed types are in fixed format" begin
		images = written([HDU(Int16[], missing), HDU(ZImage, Int16[1 2; 3 4])])
		table = written([HDU(Int16[], missing), HDU(ZTable, (a = Int32[1, 2],))])
		for (bytes, keys) in ((images, ("ZIMAGE", "ZBITPIX", "ZNAXIS", "ZNAXIS1", "ZNAXIS2", "ZCMPTYPE")),
				(table, ("ZTABLE", "ZTILELEN", "ZNAXIS1", "ZNAXIS2", "ZPCOUNT", "ZFORM1", "ZCTYP1"))), key in keys
			value = valueof_(bytes, key)
			altered = changed(bytes, key, rpad(key, 8) * (startswith(value, "'") ? "=    " : "= ") * value)
			message = "The value of $key is not in fixed format"
			@test !occursin("fixed format", logged(bytes; standard = :fitsv4)[2])
			for standard in (:cfitsio, :fitsv4)
				hdus, log = logged(altered; standard)
				@test occursin(message, log)
				@test_throws message written(hdus)
				@test written(hdus; strict = false) == altered
			end
			@test isempty(logged(altered; standard = :lenient)[2])
		end
	end

	@testset "shuffled logical, bit, and character columns are warned about by :fitsv4" begin
		message = "columns must not be shuffled"
		fixed = (a = ["ab", "cd"], l = [true, false], x = [trues(3), falses(3)])
		#  (the arrays of a column in the heap are read only by the standard that wrote them)
		arrays = (v = [[true], [true, false]],)
		for (columns, writes, others) in ((fixed, :cfitsio, (:cfitsio, :lenient)), (arrays, :fitsv4, (:lenient,)))
			bytes = written([HDU(Int16[], missing), HDU(ZTable, columns)]; standard = writes)
			@test !occursin(message, logged(bytes; standard = :fitsv4)[2])
			for j in 1:length(columns)
				altered = changed(bytes, "ZCTYP$j", str("ZCTYP$j", "GZIP_2"))
				hdus, log = logged(altered; standard = :fitsv4)
				@test occursin("ZCTYP$j is 'GZIP_2'", log) && occursin(message, log)
				@test getproperty(hdus[2].data, keys(columns)[j]) == columns[j]
				@test written(hdus; strict = false) == altered
				for standard in others
					hdus, log = logged(altered; standard)
					@test !occursin(message, log) && getproperty(hdus[2].data, keys(columns)[j]) == columns[j]
				end
			end
		end
		#  the bytes of the numbers are what GZIP_2 is for
		numbers = written([HDU(Int16[], missing), HDU(ZTable, (i = Int16[1, 2], f = Float32[1, 2]); compression = "GZIP_2")])
		@test !occursin(message, logged(numbers; standard = :fitsv4)[2])
	end

	@testset "a badly formed date of another DATE keyword is warned about by :fitsv4" begin
		for (key, value) in (("DATEXYZ", "2020-13-45"), ("DATE-MAP", "2020/01/01"), ("DATEMOD", "2020-1-1"))
			bytes = primary(str(key, value))
			hdus, log = logged(bytes; standard = :fitsv4)
			@test occursin("$key must be a date", log) && written(hdus; strict = false) == bytes
			@test isempty(logged(bytes; standard = :cfitsio)[2]) && isempty(logged(bytes; standard = :lenient)[2])
		end
		#  a date of a form of DATE-OBS, and a value that has no date in it
		for value in ("2020-01-31", "2020-01-31T01:02:03", "31/12/99", "yesterday", "version 1.2")
			@test isempty(logged(primary(str("DATEXYZ", value)); standard = :fitsv4)[2])
		end
		#  a compressed HDU is warned about once
		bytes = added(written([HDU(Int16[], missing), HDU(ZImage, Int16[1 2; 3 4])]), str("DATEXYZ", "2020-13-45"))
		@test count("DATEXYZ must be a date", logged(bytes; standard = :fitsv4)[2]) == 1
	end

	@testset "a wrong ZTENSION or ZSIMPLE is warned about by :fitsv4" begin
		data = Int16[1 2; 3 4]
		image = written([HDU(Int16[], missing), HDU(ZImage, data)])
		primary_ = written([HDU(Int16[], missing), HDU(ZImage, data, Card[Card("ZSIMPLE", true)])])
		for (bytes, message) in ((added(image, str("ZTENSION", "TABLE")), "ZTENSION is \"TABLE\""),
				(changed(primary_, "ZSIMPLE", val("ZSIMPLE", "F")), "ZSIMPLE is F"))
			hdus, log = logged(bytes; standard = :fitsv4)
			@test occursin(message, log) && hdus[2].data == data && written(hdus; strict = false) == bytes
			for standard in (:cfitsio, :lenient)
				@test !occursin(message, logged(bytes; standard)[2])
			end
		end
		for name in ("IMAGE", "IUEIMAGE")
			@test !occursin("ZTENSION", logged(added(image, str("ZTENSION", name)); standard = :fitsv4)[2])
		end
	end

	@testset "a directive of the compression of the wrong type is warned about" begin
		bytes = written([HDU(Int16[], missing), HDU(Bintable, (a = Int32[1, 2],))])
		for (key, image) in (("FZTILELN", str("FZTILELN", "x")), ("FZALGOR", val("FZALGOR", 5)), ("FZALG1", val("FZALG1", 5)))
			altered = added(bytes, image)
			for standard in (:cfitsio, :fitsv4)
				hdus, log = logged(altered; standard)
				@test occursin("$key must be", log) && hdus[2].data.a == [1, 2]
				@test written(hdus; strict = false) == altered
			end
			@test isempty(logged(altered; standard = :lenient)[2])
		end
		right = added(bytes, val("FZTILELN", 2), str("FZALGOR", "RICE_1"), str("FZALG1", "GZIP_1"))
		@test isempty(logged(right; standard = :fitsv4)[2])
	end

	@testset "a GCOUNT of an ASCII table that is not 1 is read as 1, but not by :cfitsio" begin
		x = Int32.(1:2000)
		bytes = written([HDU(Int16[], missing), HDU(Table, (a = x,)), HDU(Image, Int16[1, 2])])
		for count_ in (0, 2)
			altered = changed(bytes, "GCOUNT", val("GCOUNT", count_))
			@test_throws "GCOUNT must be the integer 1, but its value is $count_." logged(altered)
			hdus, log = logged(altered; standard = :fitsv4)
			@test occursin("GCOUNT must be the integer 1, but its value is $count_. It is read as 1.", log)
			@test length(hdus) == 3 && hdus[2].data.a == x && hdus[3].data == Int16[1, 2]
			@test written(hdus; strict = false) == altered
			hdus, log = logged(altered; standard = :lenient)
			@test isempty(log) && length(hdus) == 3 && hdus[2].data.a == x && hdus[3].data == Int16[1, 2]
		end
	end

	@testset "a keyword that a type of HDU does not have is warned about by :fitsv4" begin
		image = written([HDU(Int16[], missing), HDU(Image, Int16[1 2; 3 4])])
		table = written([HDU(Int16[], missing), HDU(Table, (a = Int32[1, 2],))])
		bintable = written([HDU(Int16[], missing), HDU(Bintable, (a = Int32[1, 2],))])
		cases = ((["PCOUNT", "GCOUNT"], primary(val("PCOUNT", 0), val("GCOUNT", 1))), (["TFIELDS"], primary(val("TFIELDS", 1))),
			(["PTYPE1"], primary(str("PTYPE1", "a"))), (["TFORM1", "THEAP"], added(image, str("TFORM1", "1J"), val("THEAP", 0))),
			(["GROUPS"], added(image, val("GROUPS", "F"))), (["THEAP", "TDIM1"], added(table, val("THEAP", 0), str("TDIM1", "(1)"))),
			(["TBCOL1", "GROUPS"], added(bintable, val("TBCOL1", 1), val("GROUPS", "F"))))
		for (keys, altered) in cases
			message = join(repr.(keys), ", ") * (length(keys) == 1 ? " is a keyword" : " are keywords")
			hdus, log = logged(altered; standard = :fitsv4)
			@test occursin(message, log) && written(hdus; strict = false) == altered
			@test_throws "does not have" written(hdus)
			for standard in (:cfitsio, :lenient)
				@test !occursin("does not have", logged(altered; standard)[2])
			end
		end
		#  the keywords of sizes are those of an extension, and of random groups
		for bytes in (image, table, bintable, written([HDU(Random, (data = Float32[1 2; 3 4], a = [1.0f0, 2.0f0]))]))
			@test !occursin("does not have", logged(bytes; standard = :fitsv4)[2])
		end
	end

	@testset "the keywords of the time are reserved" begin
		bytes = written([HDU(Int16[], missing), HDU(Image, Int16[1 2; 3 4])])
		for (key, first_, second) in (("TIMESYS", "U&", "TC"), ("TREFPOS", "TOPO&", "CENTER"), ("TIMEUNIT", "&", "s"), ("TREFDIR", "RA,&", "DEC"),
				("PLEPHEM", "DE4&", "05"), ("OBSORBIT", "http://a&", "/b"), ("TRPOS1", "TOPO&", "CENTER"), ("TRDIR1", "RA,&", "DEC"))
			altered = added(bytes, str(key, first_), "CONTINUE  '$second'")
			hdus, log = logged(altered; standard = :fitsv4)
			@test occursin("The string of \"$key\" is continued with CONTINUE", log) && written(hdus; strict = false) == altered
			@test !occursin("continued with CONTINUE", logged(altered; standard = :cfitsio)[2])
			@test isempty(logged(altered; standard = :lenient)[2])
		end
		altered = added(bytes, "OBSORBIT  'a'")
		@test occursin("the record of \"OBSORBIT\" has none", logged(altered; standard = :fitsv4)[2])
		@test isempty(logged(altered; standard = :cfitsio)[2])
		@test isempty(logged(altered; standard = :lenient)[2])
	end

	@testset "a directive of the compression with a value that it does not take is warned about by :fitsv4" begin
		bytes = written([HDU(Int16[], missing), HDU(Bintable, (a = Int32[1, 2],))])
		for (image, message) in ((str("FZALGOR", "FOO"), "FZALGOR is \"FOO\""), (str("FZALG1", "PLIO_1"), "FZALG1 is \"PLIO_1\""),
				(val("FZTILELN", 0), "FZTILELN is 0"), (val("FZTILELN", -5), "FZTILELN is -5"))
			altered = added(bytes, image)
			hdus, log = logged(altered; standard = :fitsv4)
			@test occursin(message, log) && hdus[2].data.a == [1, 2] && written(hdus; strict = false) == altered
			for standard in (:cfitsio, :lenient)
				@test !occursin(message, logged(altered; standard)[2])
			end
		end
		for name in ("RICE_1", "GZIP_1", "GZIP_2", "NOCOMPRESS", "gzip_1")
			@test isempty(logged(added(bytes, str("FZALGOR", name), str("FZALG1", name), val("FZTILELN", 1)); standard = :fitsv4)[2])
		end
	end

	@testset "a ZFORMn or ZCTYPn beyond TFIELDS is warned about by :fitsv4" begin
		bytes = written([HDU(Int16[], missing), HDU(ZTable, (a = Int32[1, 2], b = Int16[3, 4]); standard = :fitsv4)]; standard = :fitsv4)
		altered = added(bytes, str("ZFORM3", "1J"), str("ZCTYP3", "GZIP_1"))
		hdus, log = logged(altered; standard = :fitsv4)
		@test occursin("\"ZFORM3\", \"ZCTYP3\" are beyond TFIELDS 2", log) && hdus[2].data.a == [1, 2]
		@test written(hdus; strict = false) == altered
		@test isempty(logged(altered; standard = :lenient)[2])
	end

	@testset "the formats of the columns of a compressed image are checked by :fitsv4" begin
		pixels = Float32[mod(37i + 11j^2, 101) for i in 1:64, j in 1:4]
		bytes = written([HDU(Int16[], missing), HDU(ZImage, pixels; standard = :fitsv4)]; standard = :fitsv4)
		@test isempty(logged(bytes; standard = :fitsv4)[2])
		#  scales of other formats of the same width are read as the formats say, and the file is written back only with strict = false
		for (key, number, name, form) in (("TFORM2", 2, "ZSCALE", "1K"), ("TFORM2", 2, "ZSCALE", "2E"), ("TFORM3", 3, "ZZERO", "1K"), ("TFORM3", 3, "ZZERO", "2E"))
			altered = changed(bytes, key, str(key, form))
			hdus, log = logged(altered; standard = :fitsv4)
			@test occursin("$name has the format \"$form\"", log) && written(hdus; strict = false) == altered
			@test_throws "$name has the format" written(hdus)
			for standard in (:cfitsio, :lenient)
				@test !occursin("has the format", logged(altered; standard)[2])
			end
		end
		checked(name, form) = FITSFiles.verifycolumns(Card[Card("TTYPE1", name), Card("TFORM1", form)], Dict("TFIELDS" => 1))
		for (name, right, wrong) in (("COMPRESSED_DATA", ("1PB(10)", "1QI(10)", "1PJ"), ("1D", "1PE(3)", "1PK")),
				("ZSCALE", ("D", "1D", "1E"), ("1K", "2D", "1PD(1)", "0D")), ("ZZERO", ("1D", "E"), ("1J", "2E")),
				("ZBLANK", ("1B", "1I", "1J", "K"), ("1D", "2J", "1PJ(1)")), ("zblank", ("1J",), ("1E",)),
				("NULL_PIXEL_MASK", ("1PB(5)", "PI", "1QJ(5)", "8B", "100B"), ("1J", "B", "1PE(3)", "1D")), ("OTHER", ("1D", "8A"), ()))
			for form in right
				@test_logs checked(name, form)
			end
			for form in wrong
				@test_logs (:warn, Regex("^$(uppercase(name)) has the format")) checked(name, form)
			end
		end
	end

	@testset "a leading space in a date or a value of the time is warned about by :fitsv4" begin
		for (key, value, message) in (("DATE", " 2020-01-01", "begins with a space"), ("DATE-OBS", " 2020-01-01T12:00:00", "begins with a space"),
				("DATE-END", " 31/12/99", "begins with a space"), ("DATEREF", " 2020-01-01", "begins with a space"), ("DATEXYZ", " 2020-01-01", "begins with a space"),
				("TREFPOS", " TOPOCENTER", "begins with a space"), ("TREFDIR", " RA,DEC", "begins with a space"), ("TIMEUNIT", " s", "begins with a space"),
				("TIMESYS", " UTC", "is not a time scale"))
			bytes = primary(str(key, value))
			hdus, log = logged(bytes; standard = :fitsv4)
			@test occursin("$key is \"$value\", which $message", log)
			@test written(hdus; strict = false) == bytes
			for standard in (:cfitsio, :lenient)
				@test isempty(logged(bytes; standard)[2])
			end
			@test isempty(logged(primary(str(key, lstrip(value))); standard = :fitsv4)[2])
		end
		#  a text that has no date in it may begin with a space, and so may other strings
		@test isempty(logged(primary(str("DATEXYZ", " none"), str("OBJECT", " M31")); standard = :fitsv4)[2])
		#  TIMESYS, which only should be a time scale of Table 30, does not stop a write
		@test_throws "begins with a space" written(logged(primary(str("DATE", " 2020-01-01")); standard = :fitsv4)[1])
		bytes = primary(str("TIMESYS", " UTC"))
		@test (@test_logs (:warn, r"^TIMESYS") match_mode = :any written(logged(bytes; standard = :fitsv4)[1])) == bytes
	end

	@testset "the keywords of the coordinates of random groups are checked by :fitsv4" begin
		bytes = written([HDU(Random, (UU = Int16[1, 2], data = reshape(Int16.(1:8), 2, 2, 2)); standard = :fitsv4)]; standard = :fitsv4)
		@test isempty(logged(bytes; standard = :fitsv4)[2])
		for (card, message) in ((val("EPOCH", "2000.0"), "EPOCH is deprecated"), (str("RADECSYS", "FK5"), "RADECSYS is deprecated"),
				(val("RESTFREQ", "1.0E9"), "RESTFREQ is deprecated"), (str("EQUINOX", "2000"), "EQUINOX must be a floating-point number"),
				(val("EQUINOX", "-1.0"), "EQUINOX must not be negative"), (val("WCSAXESA", 2), "alternative description"))
			altered = added(bytes, card, "COMMENT")
			hdus, log = logged(altered; standard = :fitsv4)
			@test occursin(message, log) && written(hdus; strict = false) == altered
			for standard in (:cfitsio, :lenient)
				@test isempty(logged(altered; standard)[2])
			end
		end
		#  a keyword of the time is warned about once
		for standard in (:cfitsio, :fitsv4)
			log = logged(added(bytes, str("TIMEUNIT", "x"), "COMMENT"); standard)[2]
			@test count("TIMEUNIT must be one of", log) == 1
		end
	end

	#  Fields of a header with the second of two copies of a keyword that is not of its type
	@testset "a copy of TFORMn that is not a form is not chosen" begin
		for bytes in (file(bintable(["1B"], 1, 2, val("TFORM1", 5)), [3, 4]), file(asciitable(["I2"], [1], 2, 1, val("TFORM1", 5)), "12"; byte = 0x20))
			hdus, log = logged(bytes)
			@test length(hdus[2].data) >= 1 && written(hdus; strict = false) == bytes
		end
		#  nor are the copies of an HDU that is not a table
		bytes = file(extension("IMAGE", (2,), str("TFORM1", "1B"), str("TFORM1", "2B")), [3, 4])
		hdus, log = logged(bytes)
		@test hdus[2].data == [3, 4] && written(hdus; strict = false) == bytes
		#  and TDISPn of an HDU that has no strings is not compared with a width
		bytes = file(extension("IMAGE", (2,), val("TFIELDS", 1), str("TFORM1", "8A"), str("TDISP1", "A2")), [3, 4])
		@test !occursin("is narrower than the strings", logged(bytes)[2])
	end

	@testset "a PCOUNT or GCOUNT of random groups in lower case is warned about by :cfitsio" begin
		plain = written([HDU(Random, (UU = Int16[1, 2], data = reshape(Int16.(1:8), 2, 2, 2)))])
		for key in ("PCOUNT", "GCOUNT")
			bytes = copy(plain)
			at = first(findfirst(codeunits(key), bytes))
			bytes[at:at+ncodeunits(key)-1] .= codeunits(lowercase(key))
			hdus, log = logged(bytes)
			@test occursin("The keyword $key is in lower case, so CFITSIO reads other values", log)
			@test written(hdus; strict = false) == bytes
		end
	end

	@testset "a scale of a record without a value indicator that is not a number is not used" begin
		bytes = primary("BZERO    none")
		for standard in (:fitsv4, :lenient)
			hdus, log = logged(bytes; standard)
			@test occursin("BZERO must be a number", log) == (standard === :fitsv4)
			@test written(hdus; strict = false) == bytes
		end
	end

	@testset "BLOCKED and the keywords of the time reference are warned about by :fitsv4" begin
		for (cards, messages) in (((val("BLOCKED", "T"),), ("BLOCKED is deprecated",)),
				((str("TREFPOS", "BARYCENT"), str("TIMESYS", "UTC")), ("which should only be used with TIMESYS of", "TREFDIR", "PLEPHEM")))
			bytes = primary(cards...)
			hdus, log = logged(bytes; standard = :fitsv4)
			@test all(message -> occursin(message, log), messages) && written(hdus; strict = false) == bytes
			@test isempty(logged(bytes)[2])
		end
	end

	@testset "a tile of no pixels is warned about, and its image is not decompressed" begin
		hdus = [HDU(Primary), HDU(ZImage, reshape(Int16.(1:4), 2, 2))]
		bytes = written(hdus)
		at = first(findfirst(codeunits("ZTILE1  ="), bytes))
		bytes[at:at+79] .= codeunits(card(val("ZTILE1", 0)))
		for standard in (:fitsv4, :lenient)
			logger = Test.TestLogger(min_level = Logging.Warn)
			read_ = with_logger(() -> fits(IOBuffer(bytes); standard), logger)
			log = join((string(entry.message) for entry in logger.logs), "\n")
			@test occursin("its image cannot be decompressed", log) == (standard === :fitsv4)
			@test_throws "1 pixel or more on each axis" with_logger(() -> read_[2].data, NullLogger())
		end
	end

	@testset "the keywords of a heap and of a compression that has no parameters" begin
		bytes = written([HDU(Primary), HDU(ZTable, HDU(Bintable, (x = Int32[1, 2],)))])
		@test occursin("that had no heap (Sect. 10.3.4)", logged(added(bytes, val("ZTHEAP", 8), "COMMENT"); standard = :fitsv4)[2])
		altered = copy(bytes)
		at = first(findfirst(codeunits("ZPCOUNT ="), altered))
		altered[at:at+79] .= codeunits(card(val("ZPCOUNT", 4)))
		@test occursin("so it had no heap (Sect. 10.3.1)", logged(altered; standard = :fitsv4)[2])
		bytes = written([HDU(Primary), HDU(ZImage, reshape(Int16.(1:4), 2, 2); compression = FITSFiles.Gzip{Int16}())])
		altered = added(bytes, str("ZNAME1", "BLOCKSIZE"), val("ZVAL1", 32))
		@test occursin("has no parameters", logged(altered; standard = :fitsv4)[2])
	end

	#  the data unit has a block that the arrays do not reach, which the count is to include
	@testset "a PCOUNT without a value of a table whose data unit has more blocks than its arrays fill" begin
		whole = written([HDU(Primary), HDU(Bintable, (x = [Int32[1, 2], Int32[3]],))])
		bytes = vcat(whole, zeros(UInt8, 2880))
		at = first(findfirst(codeunits("PCOUNT  ="), bytes))
		bytes[at:at+79] .= codeunits(card("PCOUNT  ="))
		for standard in (:cfitsio, :fitsv4, :lenient)
			hdus, log = logged(bytes; standard)
			@test occursin("PCOUNT is missing or has no value", log) == (standard !== :lenient)
			@test hdus[2].data.x == [Int32[1, 2], Int32[3]]
			@test written(hdus; strict = false) == bytes
		end
	end

	@testset "a card that cannot be read takes a new value with its comment" begin
		card_ = with_logger(() -> parse(Card, card("KEY     =  1 2 / twice")), NullLogger())
		@test card_ isa Card{Invalid}
		@test FITSFiles.setvalue!(card_, card_.value) === card_
		changed = FITSFiles.setvalue!(card_, 3)
		@test !(changed isa Card{Invalid}) && changed.key == "KEY" && changed.value == 3
	end

	@testset "a scale that is not a number, of a record that the standard does not have, is left out of an HDU that is made" begin
		cards = [with_logger(() -> parse(Card, card("bzero   = 'abc'")), NullLogger())]
		hdu = @test_logs (:warn, r"The record of BZERO .* so it is left out") match_mode = :any HDU(Int16[1, 2], cards; standard = :fitsv4)
		@test !haskey(hdu.cards, "BZERO")
	end
end
