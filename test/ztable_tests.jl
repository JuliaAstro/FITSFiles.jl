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
            @test hdu.cards["ZTILELEN"] == something(tilelen, 130)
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
        #  the tables of cfitsio are the tables that were compressed (but for the keywords of cfitsio that steer the compression, FZTILELN, FZALGOR, and FZALGn, which are copied from the header as every keyword is,
        #  and for the width NAXIS1 of the table that was compressed if it has strings, which are read without their fill)
        kept(hdu) = [(card.key, card.value) for card in hdu.cards if card.key ∉ ("CHECKSUM", "DATASUM", "NAXIS1") && !startswith(card.key, "FZ") && !(startswith(card.key, "TFORM") && endswith(card.value, "A"))]
        for name in ("default", "tiles", "gzip2", "mixed", "vla", "vla_tiles")
            want = expected(name)
            #  (the strings that are read have not their fill, so the table that is made warns of the TFORMn and NAXIS1 that it sets, and the TFORMn of the strings are not compared)
            back = Base.CoreLogging.with_logger(() -> HDU(compressed(name)), Base.CoreLogging.NullLogger())
            @test back isa HDU{FITSFiles.Bintable}
            #  (cfitsio has TTYPEn before TFORMn, and the header of a table that is made has them the other way)
            @test Dict(kept(back)) == Dict(kept(want))
            @test sametable(back.data, want.data)
            @test !any(card -> startswith(card.key, "Z"), back.cards)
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
            #  and the table that is read is compressed again (the strings that are read have not their fill, so the width of the field of the data is less than the width that the header says)
            hdu = compressed(name)
            data = hdu.data
            copy = name == "default" ? @test_logs((:warn, r"TFORM5"), (:warn, r"NAXIS1"), roundtrip(data, hdu.cards)) : roundtrip(data, hdu.cards)
            @test sametable(copy.data, data)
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
            @test_logs (:warn, message) match_mode = :any write(IOBuffer(), [HDU(Primary), hdu]; check = false)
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
        for key in ("ZNAXIS1", "ZNAXIS2", "ZTILELEN", "ZFORM1", "ZCTYP2")
            @test_throws ArgumentError HDU(missingkey(key))
        end
        @test_throws ArgumentError HDU(broken("ZTILELEN", 0))
        @test_throws ArgumentError HDU(broken("ZNAXIS1", -1))
        @test_throws ArgumentError HDU(broken("ZNAXIS1", 10))
        @test_throws ArgumentError HDU(broken("ZCTYP1", "LZ4"))
        #  the names are character strings, ZFORMn is a form of TFORMn, and the table has a number of bytes that can be read
        @test_throws ArgumentError HDU(broken("ZCTYP1", 65536))
        @test_throws ArgumentError HDU(broken("ZFORM1", "SMOOTH"))
        @test_throws ArgumentError HDU(broken("ZNAXIS1", typemax(Int)))
        @test_throws ArgumentError HDU(broken("ZPCOUNT", -1))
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
end
