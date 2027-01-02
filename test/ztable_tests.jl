# Tile-compressed tables (FITS Standard 4.0, Sect. 10.3). The files in test/data/ztable were written by the cfitsio library (generate.jl there), and each has the table that was compressed,
# NAME.expected.fits.

@testset "ZTable" begin
    using FITSFiles: Card, ZTable, HDU, Bintable
    dir = joinpath(@__DIR__, "data", "ztable")
    compressed(name) = fits(joinpath(dir, name * ".fits"))[2]
    expected(name) = fits(joinpath(dir, name * ".expected.fits"))[2]
    #  a column of a tile that fails raises its exception in the task of a thread, so with more than one thread it is the exception of the task, or of the tasks
    inloop = Union{ArgumentError, TaskFailedException, CompositeException}
    sametable(a, b) = keys(a) == keys(b) && all(isequal(collect(a[k]), collect(b[k])) for k in keys(b))

    @testset "tables of cfitsio" begin
        for name in ("default", "tiles", "rice", "gzip1", "gzip2", "mixed", "wide", "wide_gzip2", "vla", "vla_tiles", "vla_complex")
            hdu = compressed(name)
            want = expected(name)
            @test hdu isa HDU{ZTable}
            @test sametable(hdu.data, want.data)
            @test size(hdu) == size(want)
            #  the keywords of the table that was compressed are in the header
            @test [hdu.cards["TTYPE$j"] for j in 1:hdu.cards["TFIELDS"]] == [want.cards["TTYPE$j"] for j in 1:want.cards["TFIELDS"]]
            @test hdu.cards["ZTABLE"] === true && hdu.cards["ZNAXIS2"] == size(want)[2] && hdu.cards["NAXIS2"] == cld(hdu.cards["ZNAXIS2"], hdu.cards["ZTILELEN"])
        end
        #  the tiles and the algorithms that the files say
        #  cfitsio shuffles the arrays of single-precision complex numbers, and has no ZCTYPn for a column of no elements
        @test compressed("vla_complex").cards["ZCTYP1"] == "GZIP_2" && !haskey(compressed("vla_complex").cards, "ZCTYP3")
        @test compressed("tiles").cards["ZTILELEN"] == 70 && compressed("mixed").cards["ZCTYP1"] == "RICE_1" && compressed("mixed").cards["ZCTYP2"] == "GZIP_2"
    end

    ####    The tables that are written
    path = joinpath(mktempdir(), "t.fits")
    function roundtrip(data, cards = missing; kwds...)
        hdu = HDU(ZTable, data, cards; kwds...)
        open(path, "w") do io
            write(io, HDU(Int16[], missing))
            write(io, hdu)
        end
        fits(path)[2]
    end
    n = 130
    table(n = n) = (I = Int16[mod(100i, 3000) for i in 1:n], J = Int32[1000i + 7 for i in 1:n], K = Int64[10^10 * i for i in 1:n], E = Float32[1.5i + sin(i) for i in 1:n],
        D = Float64[exp(i / 30) for i in 1:n], A = ["row$i" for i in 1:n], B = UInt8[i % 7 for i in 1:n], L = Bool[i % 3 == 0 for i in 1:n],
        C = ComplexF32[i + 1im * sin(i) for i in 1:n], M = ComplexF64[i - 1im * cos(i) for i in 1:n], R = Int32[k * i for i in 1:n, k in 1:3])
    vtable(n = n) = (V = [Int32[i * k for k in 1:(1 + i % 5)] for i in 1:n], T = [Vector{UInt8}(codeunits("text of row $i")) for i in 1:n], W = [Float64[k / i for k in 1:(i % 4)] for i in 1:n], J = Int32[7i for i in 1:n])

    @testset "tables are written without loss" begin
        for compression in (nothing, "RICE_1", "GZIP_1", "GZIP_2", "NOCOMPRESS"), tilelen in (nothing, 40, 130, 500)
            hdu = roundtrip(table(); compression, tilelen)
            @test hdu isa HDU{ZTable}
            @test sametable(hdu.data, table())
            @test size(hdu) == (70, 130)
            @test hdu.cards["ZTILELEN"] == min(something(tilelen, 130), 130)
        end
        for compression in (nothing, "RICE_1", "GZIP_1", "GZIP_2", "NOCOMPRESS"), tilelen in (nothing, 33)
            hdu = roundtrip(vtable(); compression, tilelen)
            @test sametable(hdu.data, vtable())
            @test hdu.cards["ZFORM1"] == "1PJ(5)"
        end
        #  records
        records = [(A = Int32(i), B = "r$i") for i in 1:20]
        hdu = roundtrip(records; tilelen = 8)
        @test hdu.data.A == Int32.(1:20) && hdu.data.B == ["r$i" for i in 1:20]
        #  the tiles are of up to 10 MB of rows if their number is not given, as cfitsio has them
        @test HDU(ZTable, (D = zeros(1_300_000),)).cards["ZTILELEN"] == 1_250_000
    end

   #  columns of no elements (0J), which Rice, the algorithm of 32-bit integers, has no integers of
    @testset "columns of no elements" begin
        data = (a = Int32[1, 2], b = zeros(Int32, 2, 0), c = zeros(Int16, 2, 0), d = zeros(Float32, 2, 0), e = Int32[3, 4])
        for compression in (nothing, "RICE_1", "GZIP_1", "GZIP_2", "NOCOMPRESS")
            got = roundtrip(data; compression).data
            @test all(k -> got[k] == data[k] && size(got[k]) == size(data[k]), keys(data))
        end
    end

    @testset "the algorithms of the columns" begin
        hdu = roundtrip(table())
        #  the algorithms that cfitsio chooses: RICE_1 for the 32-bit integers, GZIP_2 for the other numbers, and GZIP_1 for the others
        @test [hdu.cards["ZCTYP$j"] for j in 1:11] == ["GZIP_2", "RICE_1", "GZIP_2", "GZIP_2", "GZIP_2", "GZIP_1", "GZIP_1", "GZIP_1", "GZIP_1", "GZIP_1", "RICE_1"]
        hdu = roundtrip(table(); compression = "RICE_1")
        @test [hdu.cards["ZCTYP$j"] for j in 1:11] == ["RICE_1", "RICE_1", "GZIP_2", "GZIP_2", "GZIP_2", "GZIP_1", "RICE_1", "GZIP_1", "GZIP_1", "GZIP_1", "RICE_1"]
        hdu = roundtrip(table(); compression = "GZIP_2")
        @test [hdu.cards["ZCTYP$j"] for j in 1:11] == ["GZIP_2", "GZIP_2", "GZIP_2", "GZIP_2", "GZIP_2", "GZIP_1", "GZIP_1", "GZIP_1", "GZIP_1", "GZIP_1", "GZIP_2"]
        #  the columns that a keyword names, by name or number, and the others have that of the header (FZALGOR, FZALGn, and FZTILELN of Sect. 10.3.3)
        hdu = roundtrip(table(); compression = (; J = "GZIP_1", D = "GZIP_1"))
        @test hdu.cards["ZCTYP2"] == "GZIP_1" && hdu.cards["ZCTYP5"] == "GZIP_1" && hdu.cards["ZCTYP4"] == "GZIP_2"
        hdu = roundtrip(table(); compression = Dict(1 => "GZIP_1"))
        @test hdu.cards["ZCTYP1"] == "GZIP_1" && hdu.cards["ZCTYP2"] == "RICE_1"
        directives = Card{<:Any}[Card("FZALGOR", "GZIP_1"), Card("FZALG2", "RICE_1"), Card("FZTILELN", 50)]
        hdu = roundtrip(table(), directives)
        @test hdu.cards["ZTILELEN"] == 50 && hdu.cards["ZCTYP1"] == "GZIP_1" && hdu.cards["ZCTYP2"] == "RICE_1" && hdu.cards["ZCTYP3"] == "GZIP_1"
        @test sametable(hdu.data, table())
        #  the algorithms of a compressed table that is the cards of another are kept
        again = HDU(ZTable, table(); compression = "GZIP_1")
        again = roundtrip(table(), again.cards)
        @test all(again.cards["ZCTYP$j"] == "GZIP_1" for j in 1:11) && again.cards["ZTILELEN"] == 130
    end

    @testset "the header of the compressed table" begin
        hdu = roundtrip(vtable(), Card{<:Any}[Card("OBJECT", "demo"), Card("TUNIT4", "m")]; tilelen = 50)
        #  the keywords of the table are those of the table that was compressed, and the structure is that of the compressed table
        @test hdu.cards["OBJECT"] == "demo" && hdu.cards["TUNIT4"] == "m"
        @test hdu.cards["NAXIS1"] == 64 && hdu.cards["NAXIS2"] == 3 && hdu.cards["TFORM1"] isa String && startswith(hdu.cards["TFORM1"], "1QB(")
        @test hdu.cards["ZNAXIS1"] == 28
        @test hdu.cards["ZNAXIS2"] == 130 && hdu.cards["ZPCOUNT"] > 0 && hdu.cards["PCOUNT"] > 0
        @test all(startswith(hdu.cards["ZFORM$j"], f) for (j, f) in enumerate(("1P", "1P", "1P", "1J")))
        #  the structure of the HDU that is made, which the tiles give when it is written
        made = HDU(ZTable, vtable(); tilelen = 50)
        @test made.cards["NAXIS2"] == 3 && made.cards["TFORM1"] == "1QB(0)" && made.cards["ZTILELEN"] == 50
        @test sametable(made.data, vtable())
    end

@testset "variable-length arrays of bits" begin
    #  the bytes of an array of bits are one for each eight bits, so an array that is not smaller compressed is kept as it is, and a long one of like bits is compressed
    bits = [BitVector(isodd(i ÷ 3) for i in 1:n) for n in (0, 1, 7, 8, 9, 17, 64, 1000, 3, 20000)]
    data = (b = bits, n = Int32.(1:10))
    for compression in (nothing, "GZIP_1", "GZIP_2"), tilelen in (nothing, 3)
        again = roundtrip(data; compression, tilelen, variable = (; b = 'P'))
        @test again.data.b == bits && again.data.n == data.n
    end
end

@testset "the heap of the table that was compressed" begin
        #  a gap that THEAP leaves before the heap is in ZPCOUNT and ZTHEAP, and the table that is restored is the original
        arrays = [Int16.(1:mod1(i, 5)) for i in 1:60]
        original = HDU(Bintable, (id = collect(1:60), v = arrays), Card{<:Any}[Card("THEAP", 16 * 60 + 100)]; variable = (; v = 'P'))
        @test original.cards["PCOUNT"] == 100 + sum(sizeof, arrays)
        for compression in ("GZIP_1", "GZIP_2")
            gap = roundtrip(original.data, original.cards; compression, tilelen = 20)
            @test sametable(gap.data, original.data) && gap.cards["ZTHEAP"] == 16 * 60 + 100 && gap.cards["ZPCOUNT"] == original.cards["PCOUNT"]
            restored = HDU(Bintable, gap)
            @test restored.cards["THEAP"] == original.cards["THEAP"] && restored.cards["PCOUNT"] == original.cards["PCOUNT"] && sametable(restored.data, original.data)
        end
        #  the keyword heapoffset gives the gap to the data of a table that has no cards: it is ZTHEAP of the compressed table
        for compression in ("GZIP_1", "GZIP_2")
            keyed = roundtrip(original.data; compression, tilelen = 20, variable = (; v = 'P'), heapoffset = 16 * 60 + 100)
            @test sametable(keyed.data, original.data) && keyed.cards["ZTHEAP"] == 16 * 60 + 100 && keyed.cards["ZPCOUNT"] == original.cards["PCOUNT"]
            @test HDU(Bintable, keyed).cards["THEAP"] == 16 * 60 + 100
        end
        #  THEAP of the table that was compressed is ZTHEAP of the compressed table, and the cards of a compressed table that has it give it to the table that is compressed again
        hdu = compressed("vla_tiles")
        cards = Card{<:Any}[hdu.cards; Card("ZTHEAP", hdu.cards["ZNAXIS1"] * hdu.cards["ZNAXIS2"])]
        again = roundtrip(hdu.data, cards)
        @test sametable(again.data, hdu.data)
        @test again.cards["ZTHEAP"] == hdu.cards["ZNAXIS1"] * hdu.cards["ZNAXIS2"] && !haskey(again.cards, "THEAP")
    end

    @testset "the table that was compressed is restored (Sect. 10.3.1 and 10.3.4)" begin
        written(hdu) = [(card.key, card.value, card.comment) for card in hdu.cards]
        cards = Card{<:Any}[Card("EXTNAME", "TAB", "the name"), Card("OBSERVER", "me", "who"), Card("CHECKSUM", "AAAAAAAAAAAAAAAA", "the checksum"), Card("DATASUM", "12345", "the datasum")]
        for data in (table(), vtable())
            original = HDU(FITSFiles.Bintable, data, cards)
            hdu = roundtrip(data, cards; tilelen = 50, compression = "GZIP_2")
            #  the checksums are kept as ZHECKSUM and ZDATASUM, with their comments, and the table that is compressed does not have them
            @test hdu.cards["ZHECKSUM"] == "AAAAAAAAAAAAAAAA" && hdu.cards["ZDATASUM"] == "12345"
            @test !haskey(hdu.cards, "CHECKSUM") && !haskey(hdu.cards, "DATASUM")
            back = HDU(hdu)
            @test back isa HDU{FITSFiles.Bintable}
            @test written(back) == written(original)
            @test sametable(back.data, data)
            @test HDU(FITSFiles.Bintable, hdu).cards == back.cards
            #  and it is written, read, and compressed again with the same keywords
            again = roundtrip(back.data, back.cards; tilelen = 50, compression = "GZIP_2")
            @test again.cards["ZHECKSUM"] == "AAAAAAAAAAAAAAAA" && again.cards["ZDATASUM"] == "12345"
            @test written(HDU(again)) == written(original)
            @test written(HDU(roundtrip(HDU(again).data, hdu.cards; tilelen = 50, compression = "GZIP_2"))) == written(original)
            write(path, back)
            @test written(fits(path)[1]) == written(original) && sametable(fits(path)[1].data, data)
        end
        #  the tables of cfitsio are the tables that were compressed: their keywords, values, and comments in their order, and the bytes of their data (the keywords of cfitsio that steer the compression,
        #  FZTILELN, FZALGOR, and FZALGn, are keywords of the header that was compressed, as every keyword is)
        second(bytes) = bytes[first(findfirst(Vector{UInt8}("XTENSION"), bytes)):end]
        databytes(bytes) = (hdu = second(bytes); hdu[2880 * cld(last(findfirst(Vector{UInt8}("END" * " "^77), hdu)), 2880) + 1:end])
        for name in ("default", "tiles", "rice", "gzip1", "gzip2", "mixed", "wide", "wide_gzip2", "vla", "vla_tiles", "vla_complex")
            want = expected(name)
            back = @test_logs HDU(compressed(name))
            @test back isa HDU{FITSFiles.Bintable}
            @test written(back) == written(want)
            @test sametable(back.data, want.data)
            open(io -> write(io, [HDU(Int16[], missing), back]), path, "w")
            @test databytes(read(path)) == databytes(read(joinpath(dir, name * ".expected.fits")))
        end
        #  THEAP, which is ZTHEAP of the compressed table
        hdu = compressed("vla_tiles")
        heap = hdu.cards["ZNAXIS1"] * hdu.cards["ZNAXIS2"]
        back = HDU(roundtrip(hdu.data, Card{<:Any}[hdu.cards; Card("ZTHEAP", heap)]))
        @test back.cards["THEAP"] == heap && !haskey(back.cards, "ZTHEAP")
        #  a table of no rows
        back = HDU(roundtrip((A = Int32[], B = Float64[])))
        @test back isa HDU{FITSFiles.Bintable} && back.cards["NAXIS2"] == 0 && back.cards["NAXIS1"] == 12
    end

    @testset "checksums" begin
        hdu = HDU(ZTable, table(); tilelen = 50)
        io = IOBuffer()
        write(io, HDU(Int16[], missing)); write(io, hdu; checksum = true)
        write(path, take!(io))
        read = fits(path; checksum = true)[2]
        @test sametable(read.data, table())
        @test haskey(read.cards, "CHECKSUM") && haskey(read.cards, "DATASUM")
    end

    @testset "an HDU that is read is written as it is read" begin
        for name in ("default", "wide", "vla_tiles")
            original = read(joinpath(dir, name * ".fits"))
            io = IOBuffer()
            for hdu in fits(joinpath(dir, name * ".fits")) write(io, hdu) end
            @test take!(io) == original
            #  and the table that is read is compressed again, with the widths of its strings, which are read without their fill
            hdu = compressed(name)
            data = hdu.data
            copy = @test_logs roundtrip(data, hdu.cards)
            @test sametable(copy.data, data) && copy.cards["ZNAXIS1"] == hdu.cards["ZNAXIS1"]
        end
    end

    @testset "tables of no rows, and of cards" begin
        #  a table of no rows has no tiles and no data blocks, and its data are the empty columns of its fields, or the empty vector of records
        empty = (J = Int32[], S = String[], V = Vector{Int32}[], M = zeros(Float32, 0, 3, 2), X = BitVector[], L = Bool[], U = UInt16[])
        cards = Card[Card("TFORM2", "8A"), Card("TFORM3", "1PJ(5)"), Card("TFORM4", "6E"), Card("TDIM4", "(3,2)"), Card("TFORM5", "12X")]
        hdu = roundtrip(empty, cards)
        written = read(path)
        @test size(hdu) == (49, 0) && hdu.cards["NAXIS2"] == 0 && hdu.cards["PCOUNT"] == 0
        for access in (:memory, :lazy, :mapped), record in (false, true)
            file = fits(path; access, record)
            data = file[2].data
            if record
                @test isempty(data) && fieldnames(eltype(data)) == keys(empty)
                @test fieldtypes(eltype(data)) == (Int32, String, Vector{Int32}, Matrix{Float32}, BitVector, Bool, UInt16)
            else
                @test sametable(data, empty) && map(typeof, data) == map(typeof, empty) && size(data.M) == (0, 3, 2)
            end
            #  it is written as it was read, and so is the table that is made of its data and its cards
            io = IOBuffer()
            for h in file write(io, h) end
            @test take!(io) == written
            write(io, HDU(Int16[], missing)); write(io, HDU(ZTable, data, file[2].cards))
            @test take!(io) == written
            back = HDU(file[2])
            @test back isa HDU{FITSFiles.Bintable} && size(back) == (49, 0)
            @test [back.cards["TFORM$j"] for j in 1:7] == ["1J", "8A", "1PJ(5)", "6E", "12X", "1L", "1I"]
        end
        #  the heap that ZPCOUNT says is not read, since a table of no rows has no arrays in it; a table that has rows and no tiles has no data
        function changed(key, value)
            kards = Card{<:Any}[card for card in hdu.cards]
            kards[key] = value
            open(path, "w") do io
                write(io, HDU(Int16[], missing)); write(io, kards)
            end
            fits(path)[2]
        end
        @test sametable(changed("ZPCOUNT", 100).data, empty)
        @test ismissing(changed("ZNAXIS2", 5).data)
        #  an HDU that is made from the cards alone has no data, as a binary table of no rows has, and writes the same header
        bare = HDU(hdu.cards)
        io = IOBuffer()
        write(io, HDU(Int16[], missing)); write(io, bare)
        @test ismissing(bare.data) && take!(io) == written
        made = HDU(compressed("tiles").cards)
        @test made isa HDU{ZTable}
        @test all(==(0), made.data.I16) && length(made.data.I16) == 200
    end

    @testset "the keywords of the columns are those of the table that was compressed (Sect. 10.3.1)" begin
        #  TNULLn, TSCALn, TZEROn, and TDISPn apply to the values of the table that was compressed, so they are checked against the type of ZFORMn, not against the bytes of the tiles, TFORMn
        data = (I = Union{Missing, Int16}[1, missing, -98, 4], J = Union{Missing, Int32}[missing, 69_999, 3, -5], K = Union{Missing, Int64}[-2^40 + 1, 2, missing, 9],
            B = Union{Missing, UInt8}[0, missing, 254, 3], E = Float32[1.5, NaN, 3, 4])
        cards = Card[Card("TNULL1", -99), Card("TNULL2", 70_000), Card("TNULL3", -2^40), Card("TNULL4", 255), Card("TDISP5", "F8.2")]
        hdu = roundtrip(data, cards)
        @test sametable(hdu.data, data) && [hdu.cards["TNULL$j"] for j in 1:4] == [-99, 70_000, -2^40, 255] && hdu.cards["TDISP5"] == "F8.2"
        #  the table is written as it is read, with the keywords of its columns
        again = joinpath(dirname(path), "again.fits")
        write(again, fits(path))
        @test read(again) == read(path)
        #  the values that cannot be undefined are the values that the type of the column cannot have, and the keywords that the type of the column does not use, which ZFORMn says
        for (data, cards, message) in (((I = Int16[1, 2],), Card[Card("TNULL1", 40_000)], r"TNULL1, 40000, is not a value of the Int16 of its field"),
                ((E = Float32[1, 2],), Card[Card("TNULL1", 1)], r"TNULL1 must not be used for a field of type E"),
                ((L = [true, false],), Card[Card("TZERO1", 1.0)], r"TSCAL1 and TZERO1 must not be used for a field of type L"),
                ((I = Int16[1, 2],), Card[Card("TDISP1", "A8")], r"TDISP1, \"A8\", is not a display format for a field of type I"))
            hdu = HDU(ZTable, data, cards)
            @test_throws message write(IOBuffer(), [HDU(Primary), hdu])
            @test_logs (:warn, message) match_mode = :any write(IOBuffer(), [HDU(Primary), hdu]; strict = false)
        end
    end

    @testset "what is not written, and not read" begin
        @test_throws ArgumentError HDU(ZTable, table(); compression = "LZ4")
        @test_throws ArgumentError HDU(ZTable, table(); compression = (; X = "GZIP_1"))
        @test_throws ArgumentError HDU(ZTable, table(); compression = Dict(99 => "GZIP_1"))
        @test_throws ArgumentError HDU(ZTable, table(); tilelen = 0)
        cards = compressed("default").cards
        broken(key, value) = Card{<:Any}[card.key == key ? Card(key, value) : card for card in cards]
        missingkey(key) = Card{<:Any}[card for card in cards if card.key != key]
        for key in ("ZNAXIS1", "ZNAXIS2", "ZTILELEN", "ZFORM1")
            @test_throws ArgumentError HDU(missingkey(key))
        end
        @test_throws ArgumentError HDU(broken("ZTILELEN", 0))
        @test_throws ArgumentError HDU(broken("ZNAXIS1", -1))
        @test_throws ArgumentError HDU(broken("ZNAXIS1", 10))
        #  (an algorithm that is not known is a warning, as when a file is read)
        @test_logs (:warn, r"ZCTYP1 is \"LZ4\"") match_mode = :any HDU(broken("ZCTYP1", "LZ4"))
        #  the names are character strings, ZFORMn is a form of TFORMn, and the table has a number of bytes that can be read
        @test_throws ArgumentError HDU(broken("ZCTYP1", 65536))
        @test_throws ArgumentError HDU(broken("ZFORM1", "SMOOTH"))
        @test_throws ArgumentError HDU(broken("ZNAXIS1", typemax(Int)))
        @test_throws ArgumentError HDU(broken("ZPCOUNT", -1))
    end

    @testset "the widths of the columns of strings are kept (Sect. 10.3.1)" begin
        #  an edit of a column of a table that is read leaves the widths of the others
        hdu = compressed("default")
        hdu.data.I16[1] += 1
        @test_logs write(path, [HDU(Primary), hdu])
        again = fits(path)[2]
        @test again.cards["ZFORM5"] == "8A" && again.cards["ZNAXIS1"] == 36 && sametable(again.data, hdu.data)
        records = fits(joinpath(dir, "default.fits"); record = true)[2]
        records.data[1] = merge(records.data[1], (I16 = Int16(5),))
        @test_logs write(path, [HDU(Primary), records])
        @test fits(path)[2].cards["ZFORM5"] == "8A"
        #  an HDU that is made of a table with cards that give the widths, of strings and of arrays of strings, with a heap after a gap
        cards = Card{<:Any}[Card("TFORM1", "8A", "name"), Card("TFORM2", "20A"), Card("TDIM2", "(10,2)"), Card("THEAP", 200)]
        data = (s = ["ab", "c"], m = ["a" "bb"; "ccc" "d"], v = [Int32[1], Int32[2, 3]])
        hdu = @test_logs roundtrip(data, cards; variable = (; v = 'P'))
        @test hdu.cards["ZFORM1"] == "8A" && hdu.cards["ZFORM2"] == "20A" && hdu.cards["TDIM2"] == "(10,2)" && hdu.cards["ZNAXIS1"] == 36
        @test hdu.cards["ZTHEAP"] == 200 && hdu.cards["ZPCOUNT"] == 200 - 2 * 36 + 12 && sametable(hdu.data, data)
        back = @test_logs HDU(hdu)
        @test back.cards["NAXIS1"] == 36 && back.cards["PCOUNT"] == hdu.cards["ZPCOUNT"] && back.cards["TDIM2"] == "(10,2)"
        @test_logs write(path, back)
        @test sametable(fits(path)[1].data, data)
        #  strings that are longer than the width that the cards give widen it, with a warning
        hdu = @test_logs (:warn, r"TFORM1") match_mode = :any roundtrip((s = ["abcd", "c"],), Card[Card("TFORM1", "2A")])
        @test hdu.cards["ZFORM1"] == "4A" && hdu.data.s == ["abcd", "c"]
    end

    @testset "the comments and the order of the keywords are kept (Sects. 10.3.1 and 10.3.4)" begin
        cards = Card{<:Any}[Card("NAXIS1", 12, "width of a row"), Card("NAXIS2", 3, "rows"), Card("PCOUNT", 10, "heap bytes"), Card("TFORM1", "1J", "counts"),
            Card("CHECKSUM", "AAAAAAAAAAAAAAAA", "the checksum"), Card("DATASUM", "12345", "the datasum"), Card("THEAP", 40, "the heap"), Card("EXTNAME", "TAB")]
        #  (the constructor of a binary table warns that it sets the NAXISn that are given)
        hdu = Base.CoreLogging.with_logger(() -> roundtrip((a = Int32[1, 2, 3], v = [Int16[1], Int16[2, 3], Int16[]]), cards; variable = (; v = 'P')), Base.CoreLogging.NullLogger())
        for key in ("NAXIS1", "NAXIS2", "PCOUNT", "TFORM1")
            comment(k) = only(card.comment for card in hdu.cards if card.key == k)
            original = only(card.comment for card in cards if card.key == key)
            @test comment(key) == original && comment(replace(key, "TFORM" => "ZFORM", r"^(NAXIS|PCOUNT)" => s"Z\1")) == original
        end
        names = [card.key for card in hdu.cards]
        @test filter(in(("ZHECKSUM", "ZDATASUM", "ZTHEAP", "EXTNAME")), names) == ["ZHECKSUM", "ZDATASUM", "ZTHEAP", "EXTNAME"]
        back = HDU(hdu)
        @test [card.key for card in back.cards][end - 3:end] == ["CHECKSUM", "DATASUM", "THEAP", "EXTNAME"]
        @test all(only(c.comment for c in back.cards if c.key == card.key) == card.comment for card in cards)
    end

    @testset "a tile has no more rows than the table (Sect. 10.3.1)" begin
        for hdu in (roundtrip(table(); tilelen = 500), roundtrip(table(), Card[Card("FZTILELN", 500)]), roundtrip(table(), Card[Card("ZTILELEN", 500)]))
            @test hdu.cards["ZTILELEN"] == hdu.cards["ZNAXIS2"] == 130
        end
        #  nor when the columns of a table that is read are made shorter
        hdu = roundtrip((a = Int32.(1:10),); tilelen = 8)
        resize!(hdu.data.a, 3)
        write(path, [HDU(Primary), hdu])
        @test fits(path)[2].cards["ZTILELEN"] == 3 && fits(path)[2].data.a == 1:3
    end

    @testset "ZPCOUNT is mandatory (Sect. 10.3.1)" begin
        without(name) = Card{<:Any}[card for card in compressed(name).cards if card.key != "ZPCOUNT"]
        #  the heap of a table that has arrays cannot be read without its size
        @test_throws "ZPCOUNT is missing" HDU(without("vla"))
        #  a table that has none is read, with a warning, and written with it
        bytes = read(joinpath(dir, "default.fits"))
        k = first(findfirst(Vector{UInt8}("ZPCOUNT ="), bytes))
        bytes[k:k + 6] = Vector{UInt8}("HIDDEN ")
        write(path, bytes)
        @test_throws "does not have ZPCOUNT" fits(path)
        hdu = @test_logs (:warn, r"ZPCOUNT is missing") match_mode = :any fits(path; standard = :fitsv4)[2]
        @test sametable(hdu.data, expected("default").data)
        hdu.data.I16[1] += 1
        @test_throws "ZPCOUNT is missing" write(IOBuffer(), [HDU(Primary), hdu])
        @test_logs (:warn, r"ZPCOUNT is missing") match_mode = :any write(path, [HDU(Primary), hdu]; strict = false)
        @test fits(path)[2].cards["ZPCOUNT"] == 0
    end

    ####    The standard that is followed where cfitsio differs from the text

    #  the values of the columns that the standards write differently
    both = (c = ComplexF32[1 + 2im, 3 + 4im, 5 + 6im, 7 + 8im], m = ComplexF64[1 + 2im, 3 + 4im, 5 + 6im, 7 + 8im], k = Int64[typemin(Int64), -1, 0, typemax(Int64)],
        s = ["a", "bb", "ccc", "dddd"], v = [Int32[1], Int32[], Int32[1, 2, 3], collect(Int32, 1:100)], w = [ComplexF32[k + k * im for k in 1:n] for n in (1, 0, 3, 40)])
    function compressto(data; kwds...)
        open(io -> write(io, [HDU(Int16[], missing), HDU(ZTable, data; kwds...)]), path, "w")
        read(path)
    end

    @testset "standard = $standard" for standard in (:cfitsio, :fitsv4)
        for compression in (nothing, "RICE_1", "GZIP_1", "GZIP_2", "NOCOMPRESS"), tilelen in (nothing, 1, 3)
            compressto(both; compression, tilelen, standard)
            @test sametable(fits(path; standard)[2].data, both)
            compressto(vtable(); compression, tilelen, standard)
            @test sametable(fits(path; standard, access = :memory)[2].data, vtable())
        end
        #  the HDU keeps its standard, so an edit is written with it
        compressto(both; standard)
        edited = joinpath(dirname(path), "edited.fits")
        hdu = fits(path; standard)[2]
        hdu.data.k[2] = 7
        write(edited, [HDU(Primary), hdu])
        @test sametable(fits(edited; standard)[2].data, merge(both, (k = Int64[typemin(Int64), 7, 0, typemax(Int64)],)))
        #  and an HDU that is not read is copied
        io = IOBuffer()
        for h in fits(path; standard) write(io, h) end
        @test take!(io) == read(path)
    end

    @testset "what the standards write (Sects. 10.3.6, 10.4.1, and 10.4.2)" begin
        #  the algorithms: the text shuffles the bytes of complex numbers, and compresses 64-bit integers by Rice
        algorithms(hdu) = [hdu.cards["ZCTYP$j"] for j in 1:6]
        compressto(both)
        @test algorithms(fits(path)[2]) == ["GZIP_1", "GZIP_1", "GZIP_2", "GZIP_1", "RICE_1", "GZIP_1"]
        compressto(both; compression = "RICE_1")
        @test algorithms(fits(path)[2]) == ["GZIP_1", "GZIP_1", "GZIP_2", "GZIP_1", "RICE_1", "GZIP_1"]
        compressto(both; standard = :fitsv4)
        @test algorithms(fits(path; standard = :fitsv4)[2]) == ["GZIP_2", "GZIP_2", "GZIP_2", "GZIP_1", "RICE_1", "GZIP_2"]
        compressto(both; compression = "RICE_1", standard = :fitsv4)
        @test algorithms(fits(path; standard = :fitsv4)[2]) == ["GZIP_2", "GZIP_2", "RICE_1", "GZIP_1", "RICE_1", "GZIP_2"]
        #  Rice of 64-bit integers is read with either standard, and is not written for cfitsio, which does not read it, so a table that is written again for it has another algorithm
        large = (k = both.k,)
        compressto(large; compression = "RICE_1", standard = :fitsv4)
        hdu = fits(path)[2]
        @test hdu.cards["ZCTYP1"] == "RICE_1" && hdu.data.k == large.k
        hdu.data.k[2] = 7
        edited = joinpath(dirname(path), "rice.fits")
        write(edited, [HDU(Primary), hdu]; standard = :cfitsio)
        @test fits(edited)[2].cards["ZCTYP1"] == "GZIP_2" && fits(edited)[2].data.k[2] == 7

        #  the bytes of the cells of the first tile of the columns, which are decompressed by gzip, as the text describes them, not by the reader of the package
        function cell(standard, j; kwds...)
            compressto(both; standard, kwds...)
            hdu = fits(path; standard)[2]
            bytes = read(path)[end - (2880 * cld(16 * 6 + hdu.cards["PCOUNT"], 2880)) + 1:end]
            count, offset = (ntoh(only(reinterpret(Int64, bytes[16 * (j - 1) + i:16 * (j - 1) + i + 7]))) for i in (1, 9))
            heap = bytes[16 * 6 + 1:end]
            (FITSFiles.decode(FITSFiles.Gzip{UInt8}(), heap[offset + 1:offset + count]), heap)
        end
        bigendian(values) = collect(reinterpret(UInt8, hton.(values)))
        shuffled(bytes, size) = vec(permutedims(reshape(bytes, size, :)))
        floats = bigendian(collect(reinterpret(Float32, both.c)))
        @test first(cell(:fitsv4, 1)) == shuffled(floats, 4)
        @test first(cell(:fitsv4, 2)) == shuffled(bigendian(collect(reinterpret(Float64, both.m))), 8)
        @test first(cell(:cfitsio, 1; compression = "GZIP_1")) == floats
        #  the descriptors of the arrays of the column v: the compressed ones (Q) and then the original ones (P) for the text, and the other way for cfitsio
        int(bytes, T, at) = ntoh(only(reinterpret(T, bytes[at + 1:at + sizeof(T)])))
        for (standard, compressed, original) in ((:fitsv4, 0, 16 * 4), (:cfitsio, 8 * 4, 0))
            descriptors, heap = cell(standard, 5; compression = "GZIP_1")
            @test [int(descriptors, Int32, original + 8 * (i - 1)) for i in 1:4] == [1, 0, 3, 100]
            for (i, array) in enumerate(both.v)
                count, offset = int(descriptors, Int64, compressed + 16 * (i - 1)), int(descriptors, Int64, compressed + 16 * (i - 1) + 8)
                packed = heap[offset + 1:offset + count]
                if isempty(array)
                    @test count == 0
                elseif standard == :fitsv4
                    #  every array is compressed, though the gzip stream of a few bytes is longer than they are
                    @test FITSFiles.decode(FITSFiles.Gzip{UInt8}(), packed) == bigendian(array)
                    @test i > 1 || length(packed) > sizeof(array)
                else
                    @test i > 1 || packed == bigendian(array)
                end
            end
        end
    end

    @testset "the header records the standard (the keyword STANDARD)" begin
        @test_throws "standard is :cfitsio or :fitsv4" fits(joinpath(dir, "default.fits"); standard = :fits)
        @test_throws "standard is :cfitsio or :fitsv4" HDU(ZTable, table(); standard = :fits)
        @test_throws "standard is :cfitsio or :fitsv4" write(IOBuffer(), HDU(ZTable, table()); standard = :fits)
        for standard in (:cfitsio, :fitsv4)
            #  an HDU that is made has the keyword, and a file that has it is read with it
            @test HDU(ZTable, table(); standard).cards["STANDARD"] == String(standard)
            compressto(both; standard)
            hdu = fits(path)[2]
            @test hdu.cards["STANDARD"] == String(standard) && sametable(hdu.data, both) && sametable(fits(path; access = :memory)[2].data, both)
            #  and the table that is restored has not
            @test !haskey(HDU(hdu).cards, "STANDARD")
            #  and the cards of a compressed table give it to the table that is compressed with them
            @test HDU(ZTable, hdu.data, hdu.cards).cards["STANDARD"] == String(standard)
        end
        #  the keyword of the file is not followed if the keyword `standard` says otherwise
        compressto(vtable(); standard = :fitsv4)
        @test_throws inloop fits(path; standard = :cfitsio)[2].data
        #  the files of others, which have no STANDARD, are read as cfitsio writes them
        @test !haskey(compressed("vla").cards, "STANDARD")
        @test_throws inloop fits(joinpath(dir, "vla.fits"); standard = :fitsv4)[2].data
        data = (c = ComplexF32[1 + 2im, 3 + 4im],)
        compressto(data; standard = :fitsv4)
        bytes = read(path)
        k = first(findfirst(Vector{UInt8}("STANDARD="), bytes))
        bytes[k:k + 7] = Vector{UInt8}("HIDDEN  ")
        write(path, bytes)
        @test fits(path)[2].data.c != data.c && fits(path; standard = :fitsv4)[2].data.c == data.c
        #  a keyword STANDARD of another meaning is kept, and a table of :fitsv4 cannot be recorded in it
        cards = Card{<:Any}[Card("STANDARD", "Landolt", "the standard star")]
        hdu = HDU(ZTable, table(), cards)
        @test hdu.cards["STANDARD"] == "Landolt"
        write(path, [HDU(Primary), hdu])
        @test fits(path)[2].cards["STANDARD"] == "Landolt" && HDU(fits(path)[2]).cards["STANDARD"] == "Landolt" && sametable(fits(path)[2].data, table())
        hdu = @test_logs (:warn, r"STANDARD is \"Landolt\"") match_mode = :any HDU(ZTable, table(), cards; standard = :fitsv4)
        @test_throws "does not record" write(IOBuffer(), [HDU(Primary), hdu])
        @test_logs (:warn, r"does not record") match_mode = :any write(path, [HDU(Primary), hdu]; strict = false)
        @test sametable(fits(path; standard = :fitsv4)[2].data, table())
    end

    @testset "a column that the standard that is followed has not as it is" begin
        #  RICE_1 of 64-bit integers, which cfitsio does not have
        compressto((k = Int64[typemin(Int64), 7, typemax(Int64)],); compression = "RICE_1", standard = :fitsv4)
        @test_logs fits(path; standard = :fitsv4)
        @test_logs (:warn, r"ZCTYP1 is 'RICE_1', but the column 1 has the type Int64") match_mode = :any fits(path; standard = :cfitsio)
        #  RICE_1 of floating-point numbers, which neither has
        compressto((x = Float32[1, 2, 3],); compression = "GZIP_2")
        bytes = read(path)
        k = findfirst(Vector{UInt8}("'GZIP_2'  "), bytes)
        bytes[k] = Vector{UInt8}("'RICE_1'  ")
        for standard in (:cfitsio, :fitsv4)
            @test_logs (:warn, r"ZCTYP1 is 'RICE_1'") match_mode = :any fits(IOBuffer(bytes); standard)
        end
        @test_logs fits(IOBuffer(bytes); standard = :lenient)
        #  the columns of the integers of Rice have no warning, whatever their TZEROn
        data = (a = Int8[1, -2, 3], b = UInt16[1, 2, 60000], c = UInt32[1, 2, 3], v = [Int32[1, 2], Int32[], Int32[3]])
        for standard in (:cfitsio, :fitsv4)
            compressto(data; compression = "RICE_1", standard)
            @test_logs fits(path)
        end
        #  cfitsio writes no ZCTYPn for a column of no bytes, which is mandatory (Sect. 10.3.1)
        compressto((a = Int32[1, 2, 3], z = zeros(Int32, 3, 0)))
        bytes = read(path)
        k = findfirst(Vector{UInt8}("ZCTYP2  ="), bytes)
        bytes[first(k):first(k) + 79] = Vector{UInt8}(rpad("COMMENT", 80))
        @test_logs fits(IOBuffer(bytes); standard = :cfitsio)
        @test_logs (:warn, r"ZCTYP2 is missing") match_mode = :any fits(IOBuffer(bytes); standard = :fitsv4)
    end

    @testset "the keyword standard is that of the compressed HDUs only" begin
        plain = [HDU(Int16[1 2; 3 4]), HDU(FITSFiles.Bintable, (a = Int32[1, 2], v = [Int32[1], Int32[2, 3]]); variable = (; v = 'P'))]
        write(path, plain; standard = :fitsv4)
        for access in (:memory, :lazy)
            hdus = fits(path; standard = :fitsv4, access)
            @test hdus[1].data == plain[1].data && hdus[2].data.v == plain[2].data.v && !any(h -> haskey(h.cards, "STANDARD"), hdus)
        end
    end

    @testset "a table is written with another standard by the keyword of write" begin
        compressto(both; standard = :fitsv4, compression = "RICE_1")
        source = joinpath(dirname(path), "source.fits")
        cp(path, source; force = true)
        #  the data are read with the standard of the HDU, and compressed again, with the algorithms that the standard writes
        for data in (fits(source; standard = :fitsv4), fits(source; standard = :fitsv4, access = :memory))
            write(path, data; standard = :cfitsio)
            hdu = fits(path)[2]
            #  (cfitsio reads neither GZIP_2 of the complex numbers of a column of a fixed size nor RICE_1 of 64-bit integers)
            @test sametable(hdu.data, both) && [hdu.cards["ZCTYP$j"] for j in 1:3] == ["GZIP_1", "GZIP_1", "GZIP_2"]
        end
        made = HDU(ZTable, both)
        write(path, [HDU(Primary), made]; standard = :fitsv4)
        @test sametable(fits(path; standard = :fitsv4)[2].data, both)
        #  a table of cfitsio, whose complex arrays are shuffled, is written as cfitsio has them after an edit
        hdu = compressed("vla_complex")
        hdu.data.M[1][1] += 1
        write(path, [HDU(Primary), hdu])
        again = fits(path)[2]
        @test again.cards["ZCTYP1"] == "GZIP_2" && sametable(again.data, hdu.data)
        #  but not of a column of a fixed size, which cfitsio writes and does not read
        hdu = compressed("wide_gzip2")
        hdu.data.C[1] += 1
        write(path, [HDU(Primary), hdu])
        again = fits(path)[2]
        @test hdu.cards["ZCTYP2"] == "GZIP_2" && again.cards["ZCTYP2"] == "GZIP_1" && sametable(again.data, hdu.data)
    end

    @testset "a file of a table of an algorithm that is not known is read (Sect. 10.3.5)" begin
        silently(f) = Base.CoreLogging.with_logger(f, Base.CoreLogging.NullLogger())
        serialized(hdus; kwds...) = (io = IOBuffer(); write(io, hdus; kwds...); take!(io))
        readers(bytes) = (() -> fits(path), () -> fits(path; access = :memory), () -> fits(path; access = :mapped), () -> fits(IOBuffer(bytes)))
        #  the file of a table of `n` rows whose second column says that its algorithm is `name`, followed by an image
        function relabelled(name, n = 100)
            data = (a = Int32.(1:n), b = Float64.(1:n))
            write(path, [HDU(Primary), HDU(ZTable, data; compression = "GZIP_1"), HDU(FITSFiles.Image, Int16[1, 2, 3])])
            bytes = read(path)
            k = findfirst(Vector{UInt8}("ZCTYP2  = 'GZIP_1'  "), bytes)
            bytes[k] = Vector{UInt8}(rpad("ZCTYP2  = '$name'", length(k)))
            write(path, bytes)
            bytes
        end
        bytes = relabelled("FOO")
        @test_logs (:warn, r"ZCTYP2 is \"FOO\"") match_mode = :any fits(path)
        for source in readers(bytes)
            hdus = silently(source)
            @test length(hdus) == 3 && size(hdus[2]) == (12, 100) && hdus[3].data == [1, 2, 3]
            @testthrows ArgumentError "cannot be decompressed: ZCTYP2 is \"FOO\"" hdus[2].data
            @testthrows ArgumentError "cannot be decompressed" HDU(hdus[2])
            #  the table is shown without its rows, which are not read
            shown = sprint(show, MIME"text/plain"(), hdus[2])
            @test occursin("ZTable", shown) && !occursin('\n', strip(split(shown, "ZTable")[2]))
            @testthrows ArgumentError "Use strict = false" serialized(hdus)
            @test silently(() -> serialized(hdus; strict = false)) == bytes
            @testthrows ArgumentError "cannot be decompressed" silently(() -> serialized(hdus; strict = false, standard = :fitsv4))
        end
        #  an HDU that is made from the cards has a table of zeros, which is not compressed, and is not written as if it were NOCOMPRESS
        cards = silently(() -> fits(path))[2].cards
        made = silently(() -> HDU(ZTable, missing, cards))
        @testthrows ArgumentError "cannot be decompressed" silently(() -> serialized([HDU(Primary), made]; strict = false))
        #  a table of no rows has nothing to decompress
        bytes = relabelled("FOO", 0)
        for source in readers(bytes)
            hdus = silently(source)
            @test isempty(hdus[2].data.a) && isempty(hdus[2].data.b) && hdus[3].data == [1, 2, 3]
        end
    end

    @testset "data that are not those of the header" begin
        bytes = read(joinpath(dir, "vla.fits"))
        #  the table of the second HDU begins after its header
        start = 2880
        while true
            block = bytes[start + 1:start + 2880]
            start += 2880
            any(k -> String(block[(k - 1) * 80 + 1:k * 80]) == "END" * " "^77, 1:36) && break
        end
        function corrupt(f)
            data = copy(bytes)
            f(data)
            write(path, data)
            fits(path)[2]
        end
        #  the compressed array of a row that is not in the heap, and a descriptor that is not in the table
        hdu = corrupt(d -> d[start + 8 + 1:start + 8 + 8] .= 0x7f)
        @test_throws inloop hdu.data
        hdu = corrupt(d -> d[start + 1:start + 8] .= 0x7f)
        @test_throws inloop hdu.data
        #  the bytes of the array are not those of a compressed array
        hdu = corrupt(d -> d[start + 8 + 1:start + 8 + 8] = collect(reinterpret(UInt8, [hton(Int64(0))])))
        @test_throws inloop hdu.data
    end

    @testset "a table that is read into memory is written as it was read, unless its data are changed" begin
        serialized(hdus; kwds...) = (io = IOBuffer(); write(io, hdus; kwds...); take!(io))
        path = joinpath(mktempdir(), "a.fits")
        #  the bytes of the file of another program, whose header has no STANDARD: its card is taken away, and a blank card follows END
        function bare(bytes)
            isat(k, text) = view(bytes, k:k + length(text) - 1) == codeunits(text)
            k = first(k for k in 1:80:length(bytes) if isat(k, "STANDARD"))
            e = first(e for e in k:80:length(bytes) if isat(e, "END "))
            vcat(bytes[1:k - 1], bytes[k + 80:e + 79], fill(0x20, 80), bytes[e + 80:end])
        end
        columns = (A = collect(Int32, 1:200), B = Float64[i / 7 for i in 1:200])
        write(path, [HDU(Int16[], missing), HDU(ZTable, columns)])
        bytes = bare(read(path))
        write(path, bytes)
        for source in (() -> fits(path; access = :memory), () -> fits(IOBuffer(bytes)))
            hdus = source()
            @test serialized(hdus) == bytes
            data = hdus[2].data
            @test serialized(hdus) == bytes && sametable(data, columns)
            data.A[1] = 50
            changed = fits(IOBuffer(serialized(hdus)))[2]
            @test changed.cards["STANDARD"] == "cfitsio" && changed.data.A[1] == 50
        end
    end

    ####    The bytes of HDUs, and those of the second HDU of a file, whose first has one block
    tobytes(hdus; kwds...) = (io = IOBuffer(); write(io, hdus; kwds...); take!(io))
    extension(hdu; kwds...) = tobytes([HDU(Int16[], missing), hdu]; kwds...)[2881:end]
    function tofile(name, bytes)
        file = joinpath(mktempdir(), name)
        write(file, bytes)
        file
    end
    resaved(hdus; kwds...) = tofile("s.fits", tobytes(hdus; kwds...))

    @testset "the WCS of the columns of the table that was compressed (Sect. 10.3.1)" begin
        cards = Card{<:Any}[Card("TCTYP1", "RA---TAN"), Card("TCTYP2", "DEC--TAN"), Card("TCRVL1", 10.0), Card("TCRVL2", 20.0), Card("TCDLT1", -0.001), Card("TCDLT2", 0.001),
            Card("TCRPX1", 1.0), Card("TCRPX2", 1.0), Card("1CTYP3", "FREQ"), Card("1CRVL3", 1.0e9), Card("1CDLT3", 1.0e6), Card("1CRPX3", 1.0)]
        data = (x = Float32[1, 2, 3], y = Float32[1, 2, 3], flux = Float32[1 2; 3 4; 5 6])
        plain = HDU(Bintable, data, cards)
        made = HDU(ZTable, data, cards)
        got = fits(resaved([HDU(Int16[], missing), made]))[2]
        for hdu in (made, got, HDU(Bintable, got))
            @test keys(hdu.wcs) == keys(plain.wcs)
            @test hdu.wcs.default.ctype == plain.wcs.default.ctype
            @test WCS(hdu, :flux, 1)([2.0]) == WCS(plain, :flux, 1)([2.0])
        end
        #  a WCS that is given is written with the keywords of the columns
        given = WCS(; ctype = ["RA---TAN", "DEC--TAN"], columns = [1, 2], crval = [10.0, 20.0], cdelt = [-0.001, 0.001])
        hdu = HDU(ZTable, data; wcs = given)
        got = fits(resaved([HDU(Int16[], missing), hdu]))[2]
        for h in (got, HDU(Bintable, hdu))
            @test h.cards["TCTYP1"] == "RA---TAN" && h.cards["TCTYP2"] == "DEC--TAN" && !haskey(h.cards, "CTYPE1")
            @test h.wcs.default.ctype == ["RA---TAN", "DEC--TAN"]
        end
        #  the coordinate array of a -TAB WCS may be in a table that is compressed
        table_ = HDU(Bintable, (coords = reshape(Float64[10, 20, 40], 1, 1, 3),), Card{<:Any}[Card("EXTNAME", "TAB"), Card("TDIM1", "(1,3)")])
        image = HDU(Float32[1, 2, 3], Card{<:Any}[Card("CTYPE1", "FREQ-TAB"), Card("PS1_0", "TAB"), Card("PS1_1", "coords"), Card("CRVAL1", 1.0), Card("CRPIX1", 1.0), Card("CDELT1", 1.0)])
        hdus = fits(resaved([image, HDU(ZTable, table_)]))
        @test hdus[1].wcs.default([3.0]) == [40.0]
    end

    @testset "scaled integer columns that have undefined values" begin
        cards = Card{<:Any}[Card("TFORM1", "1I"), Card("TSCAL1", 0.5), Card("TZERO1", 10.0), Card("TNULL1", -99), Card("TFORM2", "1PI"), Card("TSCAL2", 0.5)]
        data = (c = Union{Missing, Float32}[10.5, missing, 11.5], v = [Float32[0.5], Float32[1.0, 1.5], Float32[]])
        plain = fits(resaved([HDU(Int16[], missing), HDU(Bintable, data, cards)]))[2]
        @test plain.cards["TFORM1"] == "1I" && startswith(plain.cards["TFORM2"], "1PI")
        @test isequal(plain.data.c, data.c) && plain.data.v == data.v
        for hdu in (HDU(ZTable, data, cards), HDU(ZTable, plain))
            got = fits(resaved([HDU(Int16[], missing), hdu]))[2]
            @test got.cards["ZFORM1"] == "1I" && startswith(got.cards["ZFORM2"], "1PI")
            @test isequal(got.data.c, data.c) && got.data.v == data.v
            @test HDU(Bintable, got).cards["TFORM1"] == "1I" && isequal(HDU(Bintable, got).data.c, data.c)
            got.data.c[1] = 20
            changed = fits(resaved([HDU(Int16[], missing), got]))[2]
            @test changed.cards["ZFORM1"] == "1I" && isequal(changed.data.c, Union{Missing, Float32}[20, missing, 11.5])
        end
    end

    @testset "a table that is compressed and restored is the same, byte for byte (Sects. 10.3.4 and 10.3.6)" begin
        #  the second row of `v` has the array of the first, and the bytes of its own, which no row uses then, are zeros, since a compressed table does not have them
        bytes = extension(HDU(Bintable, (v = [Int16[1, 2, 3], Int16[4, 5, 6]], j = Int32[1, 2]), Card{<:Any}[Card("EXTNAME", "SHARED", "the name")]; variable = (; v = 'P')))
        #  (the descriptors of a row are two 32-bit integers, and the rows are 12 bytes)
        bytes[2880 .+ (17:20)] .= 0x00
        bytes[2880 .+ (31:36)] .= 0x00
        shared = vcat(tobytes([HDU(Int16[], missing)]), bytes)
        gapped = tobytes([HDU(Int16[], missing), HDU(Bintable, (v = [Int16.(1:mod1(i, 5)) for i in 1:60], j = Int32.(1:60)); variable = (; v = 'P'), heapoffset = 12 * 60 + 100)])
        #  (a table that is not compressed and is read into memory keeps its values, not its bytes, so it is compressed from them, which copies a shared array)
        for (original, access) in ((shared, :lazy), (gapped, :lazy), (gapped, :memory))
            table_ = fits(tofile("p.fits", original); access)[2]
            for compression in (nothing, "GZIP_2"), tilelen in (nothing, 1)
                compressed_ = fits(resaved([HDU(Int16[], missing), HDU(ZTable, table_; compression, tilelen)]); access)[2]
                @test compressed_ isa HDU{ZTable}
                @test tobytes([HDU(Int16[], missing), HDU(Bintable, compressed_)]) == original
            end
        end
        #  the keywords that are not of the compression are those of HDU(ZTable, data, cards), and a table that was changed is compressed from its values
        table_ = fits(tofile("p.fits", shared); access = :memory)[2]
        table_.data.j[1] = 9
        changed = fits(resaved([HDU(Int16[], missing), HDU(ZTable, table_)]))[2]
        @test changed.data.j == Int32[9, 2] && changed.data.v == [Int16[1, 2, 3], Int16[1, 2, 3]]
        #  and a table that was made, not read, has no bytes to compress
        made = HDU(Bintable, (a = Int32.(1:10),))
        @test fits(resaved([HDU(Int16[], missing), HDU(ZTable, made; tilelen = 4)]))[2].data.a == 1:10
    end

    @testset "the table of cfitsio whose THEAP leaves a gap before its heap" begin
        file = joinpath(dir, "heapgap.fits")
        original = read(joinpath(dir, "heapgap.expected.fits"))
        want = expected("heapgap")
        #  cfitsio writes the THEAP of the table that it compressed in the header, and the heap there, but PCOUNT does not count the gap, so another HDU follows the data that are in the file
        longer = vcat(read(file), extension(HDU(Image, Int16[1, 2])))
        for access in (:lazy, :memory, :mapped)
            hdus = @test_logs (:warn, r"does not count the \d+ bytes of the gap") match_mode = :any fits(tofile("g.fits", longer); access)
            @test length(hdus) == 3 && hdus[3].data == Int16[1, 2]
            @test tobytes(hdus) == longer
            @test sametable(hdus[2].data, want.data)
            @test tobytes(hdus) == longer
        end
        hdu = @test_logs (:warn, r"gap") match_mode = :any fits(file)[2]
        @test tobytes([HDU(Int16[], missing), HDU(Bintable, hdu)]) == original
        #  the table that is compressed again has the THEAP as ZTHEAP, and its own heap follows its rows
        hdu.data.I[1] = 100
        again = @test_logs min_level = FITSFiles.Logging.Warn fits(resaved([HDU(Int16[], missing), hdu]))[2]
        @test again.cards["ZTHEAP"] == 3400 && !haskey(again.cards, "THEAP") && again.data.I[1:2] == [100, 14] && again.data.V == want.data.V
        @test HDU(Bintable, again).cards["THEAP"] == 3400
        #  the standard does not have such a file, whose arrays are not all in the data that the header says
        strict = fits(file; standard = :fitsv4)[2]
        @test_throws inloop strict.data
    end

    @testset "ZHECKSUM and ZDATASUM of data that are compressed again (Sect. 10.3.4)" begin
        #  the sums of each HDU of the file are those that its header says
        verified(hdus) = @test_logs min_level = FITSFiles.Logging.Warn fits(resaved(hdus); checksum = true)
        original = fits(resaved([HDU(Int16[], missing), HDU(Bintable, (a = Int32.(1:100),))]; checksum = true))[2]
        hdu = fits(resaved([HDU(Int16[], missing), HDU(ZTable, original)]))[2]
        @test hdu.cards["ZDATASUM"] == original.cards["DATASUM"] && hdu.cards["ZHECKSUM"] == original.cards["CHECKSUM"]
        verified([HDU(Int16[], missing), HDU(Bintable, hdu)])
        hdu.data.a[1] = 1000
        for checksum in (false, true)
            changed = fits(resaved([HDU(Int16[], missing), hdu]; checksum))[2]
            @test changed.cards["ZDATASUM"] != original.cards["DATASUM"]
            verified([HDU(Int16[], missing), HDU(Bintable, changed)])
        end
        #  and those of a table that was made are the sums of the table that is restored if they are asked for
        made = HDU(ZTable, (a = Int32.(1:100),), Card{<:Any}[Card("CHECKSUM", "x"), Card("DATASUM", "1")])
        got = fits(resaved([HDU(Int16[], missing), made]; checksum = true))[2]
        verified([HDU(Int16[], missing), HDU(Bintable, got)])
        #  (the sums are checked: a byte of the data that is changed is found)
        bytes = tobytes([HDU(Int16[], missing), HDU(Bintable, got)])
        bytes[2 * 2880 + 1] ⊻= 0x01
        @test_logs (:warn, r"(?i)sum") match_mode = :any fits(tofile("c.fits", bytes); checksum = true)
    end

    @testset "directives of the compression that cannot be obeyed are disregarded (Sect. 10.3.3)" begin
        data = (a = Int32.(1:40),)
        made(key, value; kwds...) = HDU(ZTable, data, Card{<:Any}[Card(key, value)]; kwds...)
        for (key, value) in (("FZALGOR", "NONE"), ("FZALG1", "PLIO_1"), ("FZALGOR", 3), ("FZTILELN", 0), ("FZTILELN", true), ("FZTILELN", "many"))
            #  (a value of the wrong type is warned about as the value of its keyword too)
            hdu = @test_logs (:warn, r"disregarded") match_mode = :any made(key, value)
            @test hdu.cards["ZCTYP1"] == "RICE_1" && hdu.cards["ZTILELEN"] == 40
        end
        #  cfitsio has GZIP for GZIP_1, and reads a number that is a string
        @test (@test_logs min_level = FITSFiles.Logging.Warn made("FZALGOR", "GZIP")).cards["ZCTYP1"] == "GZIP_1"
        @test (@test_logs (:warn, r"FZTILELN must be an integer") made("FZTILELN", "10")).cards["ZTILELEN"] == 10
        @test (@test_logs (:warn, r"disregarded") made("FZALGOR", "GZIP"; standard = :fitsv4)).cards["ZCTYP1"] == "RICE_1"
        @test (@test_logs (:warn, r"FZTILELN must be an integer") (:warn, r"disregarded") made("FZTILELN", "10"; standard = :fitsv4)).cards["ZTILELEN"] == 40
    end

    @testset "rows of a compressed table that are after its tiles (Sect. 10.3.1)" begin
        bytes = tobytes([HDU(Int16[], missing), HDU(ZTable, (a = Int32.(1:40),); tilelen = 20)])
        at = first(findfirst(codeunits("NAXIS2  ="), bytes[2881:end])) + 2880
        bytes[at:at + 79] = codeunits(rpad("NAXIS2  = " * lpad(3, 20), 80))
        #  a row of zeros after the two rows of the tiles, and before the heap, which follows the rows
        rows = 2 * 2880 + 32
        bytes = vcat(bytes[1:rows], zeros(UInt8, 16), bytes[rows + 1:end - 16])
        file = tofile("r.fits", bytes)
        hdus = @test_logs (:warn, r"NAXIS2 of the compressed table is 3") match_mode = :any fits(file)
        @test hdus[2].data.a == 1:40
        @test_throws ArgumentError tobytes(hdus)
        @test tobytes(hdus; strict = false) == bytes
    end
end
