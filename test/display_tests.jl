@testset "display formats, TDISPn" begin
    shown(form, value) = FITSFiles.encode(FITSFiles.DisplayFormat(form), value)

    #  characters, logical values, and undefined values
    @test shown("A5", "abc") == "  abc" && shown("A2", "abc") == "ab" && shown("G4.1", 'x') == "   x"
    @test shown("L3", true) == "  T" && shown("G2.1", false) == " F" && shown("L3", missing) == "   "

    #  integers: the least number of digits, the sign of decimals, and the bits of negative values in other bases
    @test shown("I5", 42) == "   42" && shown("I5.3", -7) == " -007" && shown("I3.0", 0) == "   "
    @test shown("B6.4", 5) == "  0101" && shown("O4", 8) == "  10" && shown("Z6", Int16(-1)) == "  FFFF"
    @test shown("I2", 100) == "**" && shown("G5.3", -12) == "  -12" && shown("I4", 3.0) == "   3" && shown("I2", true) == " 1"
    @test shown("I20", typemin(Int64)) == "-9223372036854775808"

    #  fixed point
    @test shown("F8.3", -3.14159) == "  -3.142" && shown("F5.0", 2.0f0) == "   2." && shown("F3.2", 0.5) == ".50"
    @test shown("F4.1", 1234.0) == "****" && shown("F6.2", NaN) == "   NaN" && shown("E9.2", -Inf) == "     -Inf"
    @test shown("F22.1", typemax(Int64)) == " 9223372036854775807.0"

    #  exponents
    @test shown("E11.3", 1234.5) == "  0.123E+04" && shown("D10.3", -0.00125) == "-0.125D-02" && shown("E10.3", 0.0) == " 0.000E+00"
    @test shown("E12.3E3", 1.0e-5) == "  0.100E-004" && shown("E10.3", 1.0e120) == " 0.100+121" && shown("E9.2E1", 1.0e120) == "*********"
    @test shown("E8.0", 1.0) == "********"
    @test shown("ES10.2", 1234.5) == "  1.23E+03" && shown("ES10.2", 9.999) == "  1.00E+01" && shown("ES10.2", 0) == "  0.00E+00"
    @test shown("EN10.2", 12345.0) == " 12.34E+03" && shown("EN10.1", 9.96) == "  10.0E+00" && shown("EN10.1", 999.96) == "   1.0E+03"
    @test shown("EN12.3", -0.00012) == "-120.000E-06" && shown("EN10.2", 0.0) == "  0.00E+00"

    #  the general format is fixed point within its range, and has an exponent outside of it
    @test shown("G12.4", 3.14159) == "   3.142    " && shown("G12.4", 0.5) == "  0.5000    " && shown("G12.4", 1234.4) == "   1234.    "
    @test shown("G12.4", 12345.0) == "  0.1234E+05" && shown("G12.4", 0.01) == "  0.1000E-01"
    @test shown("G6.4", 3.14159) == "******"

    #  complex numbers, and columns
    @test shown("F5.1", 1.5 - 2.0im) == "(  1.5, -2.0)"
    @test FITSFiles.encode.(FITSFiles.DisplayFormat("F5.1"), [1.0, missing]) == ["  1.0", "     "]

    #  the format of the column of a table that is read
    hdu = HDU(Bintable, (a = [1.5f0, -2.25f0], b = ["x", "yz"]), [Card("TDISP1", "F7.2"), Card("TDISP2", "A3")])
    io = IOBuffer()
    write(io, hdu)
    read_ = read(seekstart(io), HDU)
    @test FITSFiles.encode.(FITSFiles.DisplayFormat(read_.cards["TDISP1"]), read_.data.a) == ["   1.50", "  -2.25"]
    @test FITSFiles.encode.(FITSFiles.DisplayFormat(read_.cards["TDISP2"]), read_.data.b) == ["  x", " yz"]

    #  not a display format, and a format that is not for the value
    @testthrows ArgumentError "not a display format" FITSFiles.DisplayFormat("F8")
    @testthrows ArgumentError "not a display format" FITSFiles.DisplayFormat("f8.2")
    @testthrows ArgumentError "is not for the value" shown("F8.2", "abc")
    @testthrows ArgumentError "is not for the value" shown("A8", 1.0)
    @testthrows ArgumentError "is not for the value" shown("I8", 1.5)
    @testthrows ArgumentError "is not for the value" shown("L8", 1)
end

@testset "show of a table, TDISPn" begin
    shown(hdu) = sprint(show, MIME"text/plain"(), hdu; context = :displaysize => (24, 100))
    hdu = HDU(Bintable, (time = [1.0, 2.5, 3.25], flag = [true, false, missing], v = Int16[1 2 3 4 5 6; 7 8 9 10 11 12; 13 14 15 16 17 18],
        name = ["a", "bc", "d"]), [Card("TDISP1", "F8.3"), Card("TUNIT1", "s"), Card("TDISP2", "L3"), Card("TDISP3", "I3")])
    lines = split(shown(hdu), '\n')

    #  the summary, then the names, the units, and the rows, whose values are in the display format of the field, if it has one, and whose
    #  undefined values are missing, and whose arrays are their first elements
    @test occursin("Bintable", lines[1]) && split(lines[2]) == ["time", "flag", "v", "name"] && split(lines[3]) == ["s"]
    @test split(lines[4]) == ["1.000", "T", "[1", "2", "3", "4", "…]", "a"]
    @test split(lines[5]) == ["2.500", "F", "[7", "8", "9", "10", "…]", "bc"]
    @test split(lines[6])[2] == "missing" && length(lines) == 6

    #  the units are not shown if no field has one, and a field that has no display format is shown as Julia shows it; the format is not applied
    #  to a value that it is not for, and the display format of an ASCII table is applied
    plain = HDU(Bintable, (a = [1, 2], b = [0.5, 2.25]), [Card("TDISP1", "F5.1")])
    @test split(shown(plain), '\n')[2:end] == ["        a     b", "      1.0   0.5", "      2.0  2.25"]
    @test occursin("1.0", shown(plain)) && occursin("2.25", shown(plain)) && !occursin("\n      s", shown(plain))
    #  a TDISPn that is not a display format is read with a warning, and is not applied
    bogus = Base.CoreLogging.with_logger(Base.CoreLogging.NullLogger()) do
        HDU(Bintable, (a = [1.5],), [Card("TDISP1", "bogus")])
    end
    @test split(shown(bogus), '\n')[2:end] == ["        a", "      1.5"]
    mismatch = HDU(Bintable, (name = ["abc", "d"],), [Card("TDISP1", "F8.2")])
    @test occursin("abc", shown(mismatch))
    ascii = HDU(Table, (x = [1.5, 2.5], n = [10, 20]), [Card("TDISP1", "E10.3")])
    @test occursin("0.150E+01", shown(ascii)) && occursin("0.250E+01", shown(ascii)) && occursin("20", shown(ascii))

    #  only the first rows are shown, and the fields that fit in the width
    long = HDU(Bintable, (a = collect(1:25), b = collect(1.0:25.0)))
    text = shown(long)
    @test count(==('\n'), text) == 2 + FITSFiles.SHOWROWS && occursin("… 15 more rows", text) && !occursin("\n      11 ", text)
    @test occursin("… 1 more row", shown(HDU(Bintable, (a = collect(1:FITSFiles.SHOWROWS + 1),))))
    wide = HDU(Bintable, NamedTuple{Tuple(Symbol("column$j") for j in 1:8)}(Tuple([1.0] for j in 1:8)))
    narrow = sprint(show, MIME"text/plain"(), wide; context = :displaysize => (24, 40))
    @test occursin("column1", narrow) && !occursin("column8", narrow) && occursin("more field", narrow)

    #  a compressed table is shown as the table that it is
    ztable = HDU(ZTable, (a = [1.5, 2.25], b = ["x", "yz"]), [Card("TDISP1", "F6.1")]; compression = "GZIP_1")
    @test split(shown(ztable), '\n')[2:end] == ["        a   b", "      1.5   x", "      2.2  yz"]

    #  records are shown as the columns are, a table that has no rows has its names, and an HDU that is not a table has only its summary
    records = HDU(Bintable, [(a = 1, b = "x"), (a = 2, b = "y")]; )
    @test split(shown(records), '\n')[2:end] == ["      a  b", "      1  x", "      2  y"]
    @test !occursin('\n', shown(HDU(Primary, Int16[1 2; 3 4]))) && split(shown(HDU(Bintable, (a = Int[],))), '\n')[2:end] == ["      a"]

    #  a table that is read from a file is shown by reading only the rows that are shown, whatever the access
    file = IOBuffer(); write(file, [HDU(Primary, missing), long]); path = tempname()
    write(path, take!(file))
    for access in (:lazy, :mapped, :memory)
        read_ = fits(path; access)[2]
        @test occursin("… 15 more rows", shown(read_))
        @test split(shown(read_), '\n')[3:end] == split(shown(long), '\n')[3:end]
    end
    rm(path)
end
