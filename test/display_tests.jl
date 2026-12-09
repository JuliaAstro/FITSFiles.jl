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
