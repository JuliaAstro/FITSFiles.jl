using Logging: with_logger, NullLogger

@testset "Random HDU" begin

    #  test Random (specific HDU) type
    hdu = HDU(Random)

    @test isequal(showfields.(hdu.cards),
                  [("SIMPLE", true, "",
                    "SIMPLE  =                    T                                                  "),
                   ("BITPIX", 32, "",
                    "BITPIX  =                   32                                                  "),
                   ("NAXIS", 1, "",
                    "NAXIS   =                    1                                                  "),
                   ("NAXIS1", 0, "",
                    "NAXIS1  =                    0                                                  "),
                   ("GROUPS", true, "",
                    "GROUPS  =                    T                                                  "),
                   ("PCOUNT", 0, "",
                    "PCOUNT  =                    0                                                  "),
                   ("GCOUNT", 0, "",
                    "GCOUNT  =                    0                                                  ")])

    @test ismissing(hdu.data)

    #  test Random type with data being an array of tuples
    data = [
       (par1=1.0f0, par2=1.0f0, par3=1.0f0,
        data=Float32[1 1 1; 2 2 2;;; 3 3 3; 4 4 4;;; 5 5 5; 6 6 6;;; 7 7 7; 8 8 8]),
       (par1=2.0f0, par2=2.0f0, par3=2.0f0,
        data=Float32[2 2 2; 3 3 3;;; 4 4 4; 5 5 5;;; 6 6 6; 7 7 7;;; 8 8 8; 9 9 9]),
       (par1=3.0f0, par2=3.0f0, par3=3.0f0,
        data=Float32[3 3 3; 4 4 4;;; 5 5 5; 6 6 6;;; 7 7 7; 8 8 8;;; 9 9 9; 10 10 10])]
    hdu = HDU(Random, data)

    @test isequal(showfields.(hdu.cards),
                  [("SIMPLE", true, "",
                    "SIMPLE  =                    T                                                  "),
                   ("BITPIX", -32, "",
                    "BITPIX  =                  -32                                                  "),
                   ("NAXIS", 4, "",
                    "NAXIS   =                    4                                                  "),
                   ("NAXIS1", 0, "",
                    "NAXIS1  =                    0                                                  "),
                   ("NAXIS2", 2, "",
                    "NAXIS2  =                    2                                                  "),
                   ("NAXIS3", 3, "",
                    "NAXIS3  =                    3                                                  "),
                   ("NAXIS4", 4, "",
                    "NAXIS4  =                    4                                                  "),
                   ("GROUPS", true, "",
                    "GROUPS  =                    T                                                  "),
                   ("PCOUNT", 3, "",
                    "PCOUNT  =                    3                                                  "),
                   ("GCOUNT", 3, "",
                    "GCOUNT  =                    3                                                  "),
                   ("PTYPE1", "par1", "",
                    "PTYPE1  = 'par1'                                                                "),
                   ("PTYPE2", "par2", "",
                    "PTYPE2  = 'par2'                                                                "),
                   ("PTYPE3", "par3", "",
                    "PTYPE3  = 'par3'                                                                ")])

    @test ((length(data[1])-1) == 3 && ndims(hdu.data[1][:data]) == 3 &&
           size(hdu.data[1][:data]) == (2, 3, 4) && eltype(hdu.data[1][:data]) == Float32)

    #  test Random type with data being a tuple of arrays
    data = (; par1=Float32[1, 2, 3, 4, 5], par2=Float32[1, 2, 3, 4, 5], par3=Float32[1, 2, 3, 4, 5],
              data=Float32[
              1 1; 2 2; 3 3; 4 4; 5 5;;; 1 1; 2 2; 3 3; 4 4; 5 5;;; 1 1; 2 2; 3 3; 4 4; 5 5;;;;
              1 1; 2 2; 3 3; 4 4; 5 5;;; 1 1; 2 2; 3 3; 4 4; 5 5;;; 1 1; 2 2; 3 3; 4 4; 5 5;;;;
              1 1; 2 2; 3 3; 4 4; 5 5;;; 1 1; 2 2; 3 3; 4 4; 5 5;;; 1 1; 2 2; 3 3; 4 4; 5 5;;;;
              1 1; 2 2; 3 3; 4 4; 5 5;;; 1 1; 2 2; 3 3; 4 4; 5 5;;; 1 1; 2 2; 3 3; 4 4; 5 5])

    hdu = HDU(Random, data)

    @test isequal(showfields.(hdu.cards),
                  [("SIMPLE", true, "",
                    "SIMPLE  =                    T                                                  "),
                   ("BITPIX", -32, "",
                    "BITPIX  =                  -32                                                  "),
                   ("NAXIS", 4, "",
                    "NAXIS   =                    4                                                  "),
                   ("NAXIS1", 0, "",
                    "NAXIS1  =                    0                                                  "),
                   ("NAXIS2", 2, "",
                    "NAXIS2  =                    2                                                  "),
                   ("NAXIS3", 3, "",
                    "NAXIS3  =                    3                                                  "),
                   ("NAXIS4", 4, "",
                    "NAXIS4  =                    4                                                  "),
                   ("GROUPS", true, "",
                    "GROUPS  =                    T                                                  "),
                   ("PCOUNT", 3, "",
                    "PCOUNT  =                    3                                                  "),
                   ("GCOUNT", 5, "",
                    "GCOUNT  =                    5                                                  "),
                   ("PTYPE1", "par1", "",
                    "PTYPE1  = 'par1'                                                                "),
                   ("PTYPE2", "par2", "",
                    "PTYPE2  = 'par2'                                                                "),
                   ("PTYPE3", "par3", "",
                    "PTYPE3  = 'par3'                                                                ")])

    @test (length(data) == 4 && ndims(hdu.data[:data]) == 4 &&
           size(hdu.data[:data]) == (5, 2, 3, 4) && eltype(hdu.data[:data]) == Float32)

    #  test Random type with cards
    cards = [Card("SIMPLE", true),
             Card("BITPIX", -32),
             Card("NAXIS", 4),
             Card("NAXIS1", 0),
             Card("NAXIS2", 2),
             Card("NAXIS3", 3),
             Card("NAXIS4", 4),
             Card("GROUPS", true),
             Card("PCOUNT", 3),
             Card("GCOUNT", 3)]
    hdu = HDU(cards)

    @test isequal(showfields.(hdu.cards),
                  [("SIMPLE", true, "",
                    "SIMPLE  =                    T                                                  "),
                   ("BITPIX", -32, "",
                    "BITPIX  =                  -32                                                  "),
                   ("NAXIS", 4, "",
                    "NAXIS   =                    4                                                  "),
                   ("NAXIS1", 0, "",
                    "NAXIS1  =                    0                                                  "),
                   ("NAXIS2", 2, "",
                    "NAXIS2  =                    2                                                  "),
                    ("NAXIS3", 3, "",
                    "NAXIS3  =                    3                                                  "),
                   ("NAXIS4", 4, "",
                    "NAXIS4  =                    4                                                  "),
                   ("GROUPS", true, "",
                    "GROUPS  =                    T                                                  "),
                    ("PCOUNT", 3, "",
                    "PCOUNT  =                    3                                                  "),
                   ("GCOUNT", 3, "",
                    "GCOUNT  =                    3                                                  "),
                   ("PTYPE1", "param1", "",
                    "PTYPE1  = 'param1'                                                              "),
                   ("PTYPE2", "param2", "",
                    "PTYPE2  = 'param2'                                                              "),
                   ("PTYPE3", "param3", "",
                    "PTYPE3  = 'param3'                                                              ")])

    @test (ndims(hdu.data[:data]) == 4 && size(hdu.data[:data]) == (3, 2, 3, 4) &&
        eltype(hdu.data[:data]) == Float32)

    #  test Random type with data being a tuple of arrays and cards
    data = (Float32[1, 2, 3, 4, 5], Float32[1, 2, 3, 4, 5], Float32[1, 2, 3, 4, 5],
              Float32[
              1 1; 2 2; 3 3; 4 4; 5 5;;; 1 1; 2 2; 3 3; 4 4; 5 5;;; 1 1; 2 2; 3 3; 4 4; 5 5;;;;
              1 1; 2 2; 3 3; 4 4; 5 5;;; 1 1; 2 2; 3 3; 4 4; 5 5;;; 1 1; 2 2; 3 3; 4 4; 5 5;;;;
              1 1; 2 2; 3 3; 4 4; 5 5;;; 1 1; 2 2; 3 3; 4 4; 5 5;;; 1 1; 2 2; 3 3; 4 4; 5 5;;;;
              1 1; 2 2; 3 3; 4 4; 5 5;;; 1 1; 2 2; 3 3; 4 4; 5 5;;; 1 1; 2 2; 3 3; 4 4; 5 5])
    cards = [Card("SIMPLE", true),
        Card("BITPIX", -32),
        Card("NAXIS", 4),
        Card("NAXIS1", 0),
        Card("NAXIS2", 2),
        Card("NAXIS3", 3),
        Card("NAXIS4", 4),
        Card("GROUPS", true),
        Card("PCOUNT", 3),
        Card("GCOUNT", 5),
        Card("PTYPE1", "PARAM1"),
        Card("PTYPE2", "PARAM2"),
        Card("PTYPE3", "PARAM3")]
    hdu = HDU(Random, data, cards)

    @test isequal(showfields.(hdu.cards),
                  [("SIMPLE", true, "",
                    "SIMPLE  =                    T                                                  "),
                   ("BITPIX", -32, "",
                    "BITPIX  =                  -32                                                  "),
                   ("NAXIS", 4, "",
                    "NAXIS   =                    4                                                  "),
                   ("NAXIS1", 0, "",
                    "NAXIS1  =                    0                                                  "),
                   ("NAXIS2", 2, "",
                    "NAXIS2  =                    2                                                  "),
                   ("NAXIS3", 3, "",
                    "NAXIS3  =                    3                                                  "),
                   ("NAXIS4", 4, "",
                    "NAXIS4  =                    4                                                  "),
                   ("GROUPS", true, "",
                    "GROUPS  =                    T                                                  "),
                   ("PCOUNT", 3, "",
                    "PCOUNT  =                    3                                                  "),
                   ("GCOUNT", 5, "",
                    "GCOUNT  =                    5                                                  "),
                   ("PTYPE1", "PARAM1", "",
                    "PTYPE1  = 'PARAM1'                                                              "),
                   ("PTYPE2", "PARAM2", "",
                    "PTYPE2  = 'PARAM2'                                                              "),
                   ("PTYPE3", "PARAM3", "",
                    "PTYPE3  = 'PARAM3'                                                              ")])

    @test (length(data) == 4 && ndims(hdu.data[:data]) == 4 &&
           size(hdu.data[:data]) == (5, 2, 3, 4) && eltype(hdu.data[:data]) == Float32)

    #  test Random type with data being a tuple of arrays and inconsistent cards

    data = (Float32[1, 2, 3, 4, 5], Float32[1, 2, 3, 4, 5], Float32[1, 2, 3, 4, 5],
              Float32[
              1 1; 2 2; 3 3; 4 4; 5 5;;; 1 1; 2 2; 3 3; 4 4; 5 5;;; 1 1; 2 2; 3 3; 4 4; 5 5;;;;
              1 1; 2 2; 3 3; 4 4; 5 5;;; 1 1; 2 2; 3 3; 4 4; 5 5;;; 1 1; 2 2; 3 3; 4 4; 5 5;;;;
              1 1; 2 2; 3 3; 4 4; 5 5;;; 1 1; 2 2; 3 3; 4 4; 5 5;;; 1 1; 2 2; 3 3; 4 4; 5 5;;;;
              1 1; 2 2; 3 3; 4 4; 5 5;;; 1 1; 2 2; 3 3; 4 4; 5 5;;; 1 1; 2 2; 3 3; 4 4; 5 5])
    cards = [Card("SIMPLE", true),
        Card("BITPIX", 32),
        Card("NAXIS", 3),
        Card("NAXIS1", 0),
        Card("NAXIS2", 2),
        Card("NAXIS3", 3),
        Card("NAXIS4", 4),
        Card("GROUPS", false),
        Card("PCOUNT", 5),
        Card("GCOUNT", 3),
        Card("PTYPE1", "PARAM1"),
        Card("PTYPE2", "PARAM2"),
        Card("PTYPE3", "PARAM3")]
    hdu = HDU(Random, data, cards)

    @test isequal(showfields.(hdu.cards),
                  [("SIMPLE", true, "",
                    "SIMPLE  =                    T                                                  "),
                   ("BITPIX", -32, "",
                    "BITPIX  =                  -32                                                  "),
                   ("NAXIS", 4, "",
                    "NAXIS   =                    4                                                  "),
                   ("NAXIS1", 0, "",
                    "NAXIS1  =                    0                                                  "),
                   ("NAXIS2", 2, "",
                    "NAXIS2  =                    2                                                  "),
                   ("NAXIS3", 3, "",
                    "NAXIS3  =                    3                                                  "),
                   ("NAXIS4", 4, "",
                    "NAXIS4  =                    4                                                  "),
                   ("GROUPS", true, "",
                    "GROUPS  =                    T                                                  "),
                   ("PCOUNT", 3, "",
                    "PCOUNT  =                    3                                                  "),
                   ("GCOUNT", 5, "",
                    "GCOUNT  =                    5                                                  "),
                   ("PTYPE1", "PARAM1", "",
                    "PTYPE1  = 'PARAM1'                                                              "),
                   ("PTYPE2", "PARAM2", "",
                    "PTYPE2  = 'PARAM2'                                                              "),
                   ("PTYPE3", "PARAM3", "",
                    "PTYPE3  = 'PARAM3'                                                              ")])

    @test (length(data) == 4 && ndims(hdu.data[:data]) == 4 &&
           size(hdu.data[:data]) == (5, 2, 3, 4) && eltype(hdu.data[:data]) == Float32)

    #  test Random type with data being an array of records and cards
    data = [
       (1.0f0, 1.0f0, 1.0f0,
        Float32[1 1 1; 2 2 2;;; 3 3 3; 4 4 4;;; 5 5 5; 6 6 6;;; 7 7 7; 8 8 8]),
       (2.0f0, 2.0f0, 2.0f0,
        Float32[2 2 2; 3 3 3;;; 4 4 4; 5 5 5;;; 6 6 6; 7 7 7;;; 8 8 8; 9 9 9]),
       (3.0f0, 3.0f0, 3.0f0,
        Float32[3 3 3; 4 4 4;;; 5 5 5; 6 6 6;;; 7 7 7; 8 8 8;;; 9 9 9; 10 10 10])]
    cards = [Card("SIMPLE", true),
        Card("BITPIX", -32),
        Card("NAXIS", 4),
        Card("NAXIS1", 0),
        Card("NAXIS2", 2),
        Card("NAXIS3", 3),
        Card("NAXIS4", 4),
        Card("GROUPS", true),
        Card("PCOUNT", 3),
        Card("GCOUNT", 3),
        Card("PTYPE1", "PARAM1"),
        Card("PTYPE2", "PARAM2"),
        Card("PTYPE3", "PARAM3")]
    hdu = HDU(Random, data, cards)

    @test isequal(showfields.(hdu.cards),
                  [("SIMPLE", true, "",
                    "SIMPLE  =                    T                                                  "),
                   ("BITPIX", -32, "",
                    "BITPIX  =                  -32                                                  "),
                   ("NAXIS", 4, "",
                    "NAXIS   =                    4                                                  "),
                   ("NAXIS1", 0, "",
                    "NAXIS1  =                    0                                                  "),
                   ("NAXIS2", 2, "",
                    "NAXIS2  =                    2                                                  "),
                   ("NAXIS3", 3, "",
                    "NAXIS3  =                    3                                                  "),
                   ("NAXIS4", 4, "",
                    "NAXIS4  =                    4                                                  "),
                   ("GROUPS", true, "",
                    "GROUPS  =                    T                                                  "),
                   ("PCOUNT", 3, "",
                    "PCOUNT  =                    3                                                  "),
                   ("GCOUNT", 3, "",
                    "GCOUNT  =                    3                                                  "),
                   ("PTYPE1", "PARAM1", "",
                    "PTYPE1  = 'PARAM1'                                                              "),
                   ("PTYPE2", "PARAM2", "",
                    "PTYPE2  = 'PARAM2'                                                              "),
                   ("PTYPE3", "PARAM3", "",
                    "PTYPE3  = 'PARAM3'                                                              ")])

    @test ((length(data[1])-1) == 3 && ndims(hdu.data[1][:data]) == 3 &&
           size(hdu.data[1][:data]) == (2, 3, 4) && eltype(hdu.data[1][:data]) == Float32)

    #  test Random type with data being an array of records and inconsistent cards
    data = [
       (1.0f0, 1.0f0, 1.0f0,
        Float32[1 1 1; 2 2 2;;; 3 3 3; 4 4 4;;; 5 5 5; 6 6 6;;; 7 7 7; 8 8 8]),
       (2.0f0, 2.0f0, 2.0f0,
        Float32[2 2 2; 3 3 3;;; 4 4 4; 5 5 5;;; 6 6 6; 7 7 7;;; 8 8 8; 9 9 9]),
       (3.0f0, 3.0f0, 3.0f0,
        Float32[3 3 3; 4 4 4;;; 5 5 5; 6 6 6;;; 7 7 7; 8 8 8;;; 9 9 9; 10 10 10])]
    cards = [Card("SIMPLE", true),
        Card("BITPIX", 32),
        Card("NAXIS", 3),
        Card("NAXIS1", 0),
        Card("NAXIS2", 2),
        Card("NAXIS3", 3),
        Card("NAXIS4", 4),
        Card("GROUPS", false),
        Card("PCOUNT", 5),
        Card("GCOUNT", 3),
        Card("PTYPE1", "PARAM1"),
        Card("PTYPE2", "PARAM2"),
        Card("PTYPE3", "PARAM3")]
    hdu = HDU(Random, data, cards)

    @test isequal(showfields.(hdu.cards),
                  [("SIMPLE", true, "",
                    "SIMPLE  =                    T                                                  "),
                   ("BITPIX", -32, "",
                    "BITPIX  =                  -32                                                  "),
                   ("NAXIS", 4, "",
                    "NAXIS   =                    4                                                  "),
                   ("NAXIS1", 0, "",
                    "NAXIS1  =                    0                                                  "),
                   ("NAXIS2", 2, "",
                    "NAXIS2  =                    2                                                  "),
                   ("NAXIS3", 3, "",
                    "NAXIS3  =                    3                                                  "),
                   ("NAXIS4", 4, "",
                    "NAXIS4  =                    4                                                  "),
                   ("GROUPS", true, "",
                    "GROUPS  =                    T                                                  "),
                   ("PCOUNT", 3, "",
                    "PCOUNT  =                    3                                                  "),
                   ("GCOUNT", 3, "",
                    "GCOUNT  =                    3                                                  "),
                   ("PTYPE1", "PARAM1", "",
                    "PTYPE1  = 'PARAM1'                                                              "),
                   ("PTYPE2", "PARAM2", "",
                    "PTYPE2  = 'PARAM2'                                                              "),
                   ("PTYPE3", "PARAM3", "",
                    "PTYPE3  = 'PARAM3'                                                              ")])

    @test ((length(data[1])-1) == 3 && ndims(hdu.data[1][:data]) == 3 &&
           size(hdu.data[1][:data]) == (2, 3, 4) && eltype(hdu.data[1][:data]) == Float32)

    #  test Random type with data being array of records and record == false
    data = [
       (par1=1.0f0, par2=1.0f0, par3=1.0f0,
        data=Float32[1 1 1; 2 2 2;;; 3 3 3; 4 4 4;;; 5 5 5; 6 6 6;;; 7 7 7; 8 8 8]),
       (par1=2.0f0, par2=2.0f0, par3=2.0f0,
        data=Float32[2 2 2; 3 3 3;;; 4 4 4; 5 5 5;;; 6 6 6; 7 7 7;;; 8 8 8; 9 9 9]),
       (par1=3.0f0, par2=3.0f0, par3=3.0f0,
        data=Float32[3 3 3; 4 4 4;;; 5 5 5; 6 6 6;;; 7 7 7; 8 8 8;;; 9 9 9; 10 10 10])]
    seek(io, 0)
    write(io, HDU(Random, data))
    seek(io, 0)
    hdu = read(io, HDU; record=false)

    @test isequal(showfields.(hdu.cards),
                  [("SIMPLE", true, "",
                    "SIMPLE  =                    T                                                  "),
                   ("BITPIX", -32, "",
                    "BITPIX  =                  -32                                                  "),
                   ("NAXIS", 4, "",
                    "NAXIS   =                    4                                                  "),
                   ("NAXIS1", 0, "",
                    "NAXIS1  =                    0                                                  "),
                   ("NAXIS2", 2, "",
                    "NAXIS2  =                    2                                                  "),
                   ("NAXIS3", 3, "",
                    "NAXIS3  =                    3                                                  "),
                   ("NAXIS4", 4, "",
                    "NAXIS4  =                    4                                                  "),
                   ("GROUPS", true, "",
                    "GROUPS  =                    T                                                  "),
                   ("PCOUNT", 3, "",
                    "PCOUNT  =                    3                                                  "),
                   ("GCOUNT", 3, "",
                    "GCOUNT  =                    3                                                  "),
                   ("PTYPE1", "par1", "",
                    "PTYPE1  = 'par1'                                                                "),
                   ("PTYPE2", "par2", "",
                    "PTYPE2  = 'par2'                                                                "),
                   ("PTYPE3", "par3", "",
                    "PTYPE3  = 'par3'                                                                ")])

    @test (length(hdu.data) == 4 && ndims(hdu.data[:data]) == 4 &&
           size(hdu.data[:data]) == (3, 2, 3, 4) && eltype(hdu.data[:data]) == Float32)

    #  test Random type with data being array of records and record = true
    data = [
       (par1=1.0f0, par2=1.0f0, par3=1.0f0,
        data=Float32[1 1 1; 2 2 2;;; 3 3 3; 4 4 4;;; 5 5 5; 6 6 6;;; 7 7 7; 8 8 8]),
       (par1=2.0f0, par2=2.0f0, par3=2.0f0,
        data=Float32[2 2 2; 3 3 3;;; 4 4 4; 5 5 5;;; 6 6 6; 7 7 7;;; 8 8 8; 9 9 9]),
       (par1=3.0f0, par2=3.0f0, par3=3.0f0,
        data=Float32[3 3 3; 4 4 4;;; 5 5 5; 6 6 6;;; 7 7 7; 8 8 8;;; 9 9 9; 10 10 10])]
    seek(io, 0)
    write(io, HDU(Random, data))
    seek(io, 0)
    hdu = read(io, HDU; record=true)

    @test isequal(showfields.(hdu.cards),
                  [("SIMPLE", true, "",
                    "SIMPLE  =                    T                                                  "),
                   ("BITPIX", -32, "",
                    "BITPIX  =                  -32                                                  "),
                   ("NAXIS", 4, "",
                    "NAXIS   =                    4                                                  "),
                   ("NAXIS1", 0, "",
                    "NAXIS1  =                    0                                                  "),
                   ("NAXIS2", 2, "",
                    "NAXIS2  =                    2                                                  "),
                   ("NAXIS3", 3, "",
                    "NAXIS3  =                    3                                                  "),
                   ("NAXIS4", 4, "",
                    "NAXIS4  =                    4                                                  "),
                   ("GROUPS", true, "",
                    "GROUPS  =                    T                                                  "),
                   ("PCOUNT", 3, "",
                    "PCOUNT  =                    3                                                  "),
                   ("GCOUNT", 3, "",
                    "GCOUNT  =                    3                                                  "),
                   ("PTYPE1", "par1", "",
                    "PTYPE1  = 'par1'                                                                "),
                   ("PTYPE2", "par2", "",
                    "PTYPE2  = 'par2'                                                                "),
                   ("PTYPE3", "par3", "",
                    "PTYPE3  = 'par3'                                                                ")])

    @test ((length(data[1])-1) == 3 && ndims(hdu.data[1][:data]) == 3 &&
           size(hdu.data[1][:data]) == (2, 3, 4) && eltype(hdu.data[1][:data]) == Float32)

    #  test Random type with data being array of records and scale == true
    data = [
       (1.0f0, 1.0f0, 1.0f0,
        Float32[1 1 1; 2 2 2;;; 3 3 3; 4 4 4;;; 5 5 5; 6 6 6;;; 7 7 7; 8 8 8]),
       (2.0f0, 2.0f0, 2.0f0,
        Float32[2 2 2; 3 3 3;;; 4 4 4; 5 5 5;;; 6 6 6; 7 7 7;;; 8 8 8; 9 9 9]),
       (3.0f0, 3.0f0, 3.0f0,
        Float32[3 3 3; 4 4 4;;; 5 5 5; 6 6 6;;; 7 7 7; 8 8 8;;; 9 9 9; 10 10 10])]
    cards = [Card("SIMPLE", true),
        Card("BITPIX", -32),
        Card("NAXIS", 4),
        Card("NAXIS1", 0),
        Card("NAXIS2", 2),
        Card("NAXIS3", 3),
        Card("NAXIS4", 4),
        Card("GROUPS", true),
        Card("PCOUNT", 3),
        Card("GCOUNT", 3),
        Card("PTYPE1", "PARAM1"),
        Card("PZERO1", 1.0),
        Card("PSCAL1", 0.1),
        Card("PTYPE2", "PARAM2"),
        Card("PZERO2", 1.0),
        Card("PSCAL2", 0.1),
        Card("PTYPE3", "PARAM3"),
        Card("PZERO3", 1.0),
        Card("PSCAL3", 0.1)]
    seek(io, 0)
    write(io, HDU(Random, data, cards))
    seek(io, 0)
    hdu = read(io, HDU; scale=true)

    @test isequal(showfields.(hdu.cards),
                  [("SIMPLE", true, "",
                    "SIMPLE  =                    T                                                  "),
                   ("BITPIX", -32, "",
                    "BITPIX  =                  -32                                                  "),
                   ("NAXIS", 4, "",
                    "NAXIS   =                    4                                                  "),
                   ("NAXIS1", 0, "",
                    "NAXIS1  =                    0                                                  "),
                   ("NAXIS2", 2, "",
                    "NAXIS2  =                    2                                                  "),
                   ("NAXIS3", 3, "",
                    "NAXIS3  =                    3                                                  "),
                   ("NAXIS4", 4, "",
                    "NAXIS4  =                    4                                                  "),
                   ("GROUPS", true, "",
                    "GROUPS  =                    T                                                  "),
                   ("PCOUNT", 3, "",
                    "PCOUNT  =                    3                                                  "),
                   ("GCOUNT", 3, "",
                    "GCOUNT  =                    3                                                  "),
                   ("PTYPE1", "PARAM1", "",
                    "PTYPE1  = 'PARAM1'                                                              "),
                   ("PTYPE2", "PARAM2", "",
                    "PTYPE2  = 'PARAM2'                                                              "),
                   ("PTYPE3", "PARAM3", "",
                    "PTYPE3  = 'PARAM3'                                                              "),
                   ("PZERO1", 1.0f0, "",
                    "PZERO1  =                  1.0                                                  "),
                   ("PSCAL1",  0.1, "",
                    "PSCAL1  =                  0.1                                                  "),
                   ("PZERO2", 1.0f0, "",
                    "PZERO2  =                  1.0                                                  "),
                   ("PSCAL2",  0.1, "",
                    "PSCAL2  =                  0.1                                                  "),
                   ("PZERO3", 1.0f0, "",
                    "PZERO3  =                  1.0                                                  "),
                   ("PSCAL3",  0.1, "",
                    "PSCAL3  =                  0.1                                                  ")])

    @test (length(data[1]) == 4 && ndims(hdu.data[:data]) == 4 &&
           size(hdu.data[:data]) == (3, 2, 3, 4) && eltype(hdu.data[:data]) == Float32 &&
           all(hdu.data[:PARAM1] .== [1.1, 1.2, 1.3]))

    #  test Random type with data being array of records and scale == false
    data = [
       (1.0f0, 1.0f0, 1.0f0,
        Float32[1 1 1; 2 2 2;;; 3 3 3; 4 4 4;;; 5 5 5; 6 6 6;;; 7 7 7; 8 8 8]),
       (2.0f0, 2.0f0, 2.0f0,
        Float32[2 2 2; 3 3 3;;; 4 4 4; 5 5 5;;; 6 6 6; 7 7 7;;; 8 8 8; 9 9 9]),
       (3.0f0, 3.0f0, 3.0f0,
        Float32[3 3 3; 4 4 4;;; 5 5 5; 6 6 6;;; 7 7 7; 8 8 8;;; 9 9 9; 10 10 10])]
    cards = [Card("SIMPLE", true),
        Card("BITPIX", -32),
        Card("NAXIS", 4),
        Card("NAXIS1", 0),
        Card("NAXIS2", 2),
        Card("NAXIS3", 3),
        Card("NAXIS4", 4),
        Card("GROUPS", true),
        Card("PCOUNT", 3),
        Card("GCOUNT", 3),
        Card("PTYPE1", "PARAM1"),
        Card("PZERO1", 1.0),
        Card("PSCAL1", 0.1),
        Card("PTYPE2", "PARAM2"),
        Card("PZERO2", 1.0),
        Card("PSCAL2", 0.1),
        Card("PTYPE3", "PARAM3"),
        Card("PZERO3", 1.0),
        Card("PSCAL3", 0.1)]
    seek(io, 0)
    write(io, HDU(Random, data, cards))
    seek(io, 0)
    hdu = read(io, HDU; scale=false)

    @test isequal(showfields.(hdu.cards),
                  [("SIMPLE", true, "",
                    "SIMPLE  =                    T                                                  "),
                   ("BITPIX", -32, "",
                    "BITPIX  =                  -32                                                  "),
                   ("NAXIS", 4, "",
                    "NAXIS   =                    4                                                  "),
                   ("NAXIS1", 0, "",
                    "NAXIS1  =                    0                                                  "),
                   ("NAXIS2", 2, "",
                    "NAXIS2  =                    2                                                  "),
                   ("NAXIS3", 3, "",
                    "NAXIS3  =                    3                                                  "),
                   ("NAXIS4", 4, "",
                    "NAXIS4  =                    4                                                  "),
                   ("GROUPS", true, "",
                    "GROUPS  =                    T                                                  "),
                   ("PCOUNT", 3, "",
                    "PCOUNT  =                    3                                                  "),
                   ("GCOUNT", 3, "",
                    "GCOUNT  =                    3                                                  "),
                   ("PTYPE1", "PARAM1", "",
                    "PTYPE1  = 'PARAM1'                                                              "),
                   ("PTYPE2", "PARAM2", "",
                    "PTYPE2  = 'PARAM2'                                                              "),
                   ("PTYPE3", "PARAM3", "",
                    "PTYPE3  = 'PARAM3'                                                              "),
                   ("PZERO1", 1.0f0, "",
                    "PZERO1  =                  1.0                                                  "),
                   ("PSCAL1",  0.1, "",
                    "PSCAL1  =                  0.1                                                  "),
                   ("PZERO2", 1.0f0, "",
                    "PZERO2  =                  1.0                                                  "),
                   ("PSCAL2",  0.1, "",
                    "PSCAL2  =                  0.1                                                  "),
                   ("PZERO3", 1.0f0, "",
                    "PZERO3  =                  1.0                                                  "),
                   ("PSCAL3",  0.1, "",
                    "PSCAL3  =                  0.1                                                  ")])

    @test (length(data[1]) == 4 && ndims(hdu.data[:data]) == 4 &&
           size(hdu.data[:data]) == (3, 2, 3, 4) && eltype(hdu.data[:data]) == Float32 &&
           all(hdu.data[:PARAM1] .== [1f0, 2f0, 3f0]))

    #  test Random type with data being array of records, record == false, and lazy array
    data = [
       (par1=1.0f0, par2=1.0f0, par3=1.0f0,
        data=Float32[1 1 1; 2 2 2;;; 3 3 3; 4 4 4;;; 5 5 5; 6 6 6;;; 7 7 7; 8 8 8]),
       (par1=2.0f0, par2=2.0f0, par3=2.0f0,
        data=Float32[2 2 2; 3 3 3;;; 4 4 4; 5 5 5;;; 6 6 6; 7 7 7;;; 8 8 8; 9 9 9]),
       (par1=3.0f0, par2=3.0f0, par3=3.0f0,
        data=Float32[3 3 3; 4 4 4;;; 5 5 5; 6 6 6;;; 7 7 7; 8 8 8;;; 9 9 9; 10 10 10])]
    temppath = joinpath(tempdir(), "random_hdu.fits")
    fileio = open(temppath, "w+")
    write(fileio, HDU(Random, data))
    close(fileio)
    fileio = open(temppath)
    hdu = read(fileio, HDU; type=Random, record=false)
    close(fileio)

    @test isequal(showfields.(hdu.cards),
                  [("SIMPLE", true, "",
                    "SIMPLE  =                    T                                                  "),
                   ("BITPIX", -32, "",
                    "BITPIX  =                  -32                                                  "),
                   ("NAXIS", 4, "",
                    "NAXIS   =                    4                                                  "),
                   ("NAXIS1", 0, "",
                    "NAXIS1  =                    0                                                  "),
                   ("NAXIS2", 2, "",
                    "NAXIS2  =                    2                                                  "),
                   ("NAXIS3", 3, "",
                    "NAXIS3  =                    3                                                  "),
                   ("NAXIS4", 4, "",
                    "NAXIS4  =                    4                                                  "),
                   ("GROUPS", true, "",
                    "GROUPS  =                    T                                                  "),
                   ("PCOUNT", 3, "",
                    "PCOUNT  =                    3                                                  "),
                   ("GCOUNT", 3, "",
                    "GCOUNT  =                    3                                                  "),
                   ("PTYPE1", "par1", "",
                    "PTYPE1  = 'par1'                                                                "),
                   ("PTYPE2", "par2", "",
                    "PTYPE2  = 'par2'                                                                "),
                   ("PTYPE3", "par3", "",
                    "PTYPE3  = 'par3'                                                                ")])

    @test (length(hdu.data) == 4 && ndims(hdu.data[:data]) == 4 &&
           size(hdu.data[:data]) == (3, 2, 3, 4) && eltype(hdu.data[:data]) == Float32)

    rm(temppath)

    #  test Random type with data being array of records, record = true, and lazy array
    data = [
       (par1=1.0f0, par2=1.0f0, par3=1.0f0,
        data=Float32[1 1 1; 2 2 2;;; 3 3 3; 4 4 4;;; 5 5 5; 6 6 6;;; 7 7 7; 8 8 8]),
       (par1=2.0f0, par2=2.0f0, par3=2.0f0,
        data=Float32[2 2 2; 3 3 3;;; 4 4 4; 5 5 5;;; 6 6 6; 7 7 7;;; 8 8 8; 9 9 9]),
       (par1=3.0f0, par2=3.0f0, par3=3.0f0,
        data=Float32[3 3 3; 4 4 4;;; 5 5 5; 6 6 6;;; 7 7 7; 8 8 8;;; 9 9 9; 10 10 10])]

    temppath = joinpath(tempdir(), "random_hdu.fits")
    fileio = open(temppath, "w+")
    write(fileio, HDU(Random, data))
    close(fileio)
    fileio = open(temppath)
    hdu = read(fileio, HDU; type=Random, record=true)
    close(fileio)

    @test isequal(showfields.(hdu.cards),
                  [("SIMPLE", true, "",
                    "SIMPLE  =                    T                                                  "),
                   ("BITPIX", -32, "",
                    "BITPIX  =                  -32                                                  "),
                   ("NAXIS", 4, "",
                    "NAXIS   =                    4                                                  "),
                   ("NAXIS1", 0, "",
                    "NAXIS1  =                    0                                                  "),
                   ("NAXIS2", 2, "",
                    "NAXIS2  =                    2                                                  "),
                   ("NAXIS3", 3, "",
                    "NAXIS3  =                    3                                                  "),
                   ("NAXIS4", 4, "",
                    "NAXIS4  =                    4                                                  "),
                   ("GROUPS", true, "",
                    "GROUPS  =                    T                                                  "),
                   ("PCOUNT", 3, "",
                    "PCOUNT  =                    3                                                  "),
                   ("GCOUNT", 3, "",
                    "GCOUNT  =                    3                                                  "),
                   ("PTYPE1", "par1", "",
                    "PTYPE1  = 'par1'                                                                "),
                   ("PTYPE2", "par2", "",
                    "PTYPE2  = 'par2'                                                                "),
                   ("PTYPE3", "par3", "",
                    "PTYPE3  = 'par3'                                                                ")])

    @test ((length(data[1])-1) == 3 && ndims(hdu.data[1][:data]) == 3 &&
           size(hdu.data[1][:data]) == (2, 3, 4) && eltype(hdu.data[1][:data]) == Float32)

    rm(temppath)

    @testset "Random groups" begin

        ####    The files of random groups (Sect. 6)

        kw(key, value) = rpad(key, 8) * "= " * lpad(value, 20)
        #  The bytes of a header, which has the cards and END, and of the data, which have the fill of the last block
        function filebytes(cards, data = UInt8[]; pad = true)
            header = rpad(join(rpad.([cards; "END"], 80)), 2880 * cld(80 * (length(cards) + 1), 2880))
            fill = pad && !isempty(data) ? zeros(UInt8, cld(length(data), 2880) * 2880 - length(data)) : UInt8[]
            [collect(codeunits(header)); data; fill]
        end
        bytesof(values) = collect(reinterpret(UInt8, hton.(values)))
        #  The header of random groups of NAXIS1 = 0, the axes `axes`, `pcount` parameters, and `gcount` groups
        function grouphdr(; bitpix = 16, axes = [3], pcount = 2, gcount = 2, extra = String[], drop = String[])
            cards = vcat([kw("SIMPLE", "T"), kw("BITPIX", bitpix), kw("NAXIS", length(axes) + 1), kw("NAXIS1", 0)],
                [kw("NAXIS$(j+1)", n) for (j, n) in enumerate(axes)],
                [kw("GROUPS", "T"), kw("PCOUNT", pcount), kw("GCOUNT", gcount)], extra)
            filter(c -> !(strip(c[1:8]) in drop), cards)
        end
        reading(bytes; kwds...) = read(IOBuffer(bytes), HDU; kwds...)
        #  the files that are read are not all standard, so the HDUs are written with strict = false, as they are read (see `problem`)
        written(hdu; strict = false, kwds...) = (io = IOBuffer(); write(io, hdu; strict, kwds...); take!(io))
        #  two groups of two parameters and an array of three values: (1, 2, 10, 11, 12) and (3, 4, 20, 21, 22)
        stored = Int16[1, 2, 10, 11, 12, 3, 4, 20, 21, 22]
        groups = filebytes(grouphdr(), bytesof(stored))

        ####    The values are the physical values, and are written as the stored values (Eqs. 3 and 5)

        hdu = reading(groups)
        @test hdu isa HDU{Random}
        @test hdu.data == (param1 = Float32[1, 3], param2 = Float32[2, 4], data = Float32[10 11 12; 20 21 22])
        @test reading(groups; scale = false).data ==
            (param1 = Int16[1, 3], param2 = Int16[2, 4], data = Int16[10 11 12; 20 21 22])
        #  a file that is read is written with the same bytes, with and without the scale, and as records
        for kwds in ((;), (; scale = false), (; record = true), (; record = true, scale = false))
            @test written(reading(groups; kwds...)) == groups
        end

        scales = [kw("PSCAL1", "2.0"), kw("PZERO1", "100.0"), kw("PSCAL2", "0.5"), kw("BSCALE", "0.5"), kw("BZERO", "1.0")]
        scaledbytes = filebytes(grouphdr(extra = scales), bytesof(stored))
        scaledhdu = reading(scaledbytes)
        @test scaledhdu.data == (param1 = Float32[102, 106], param2 = Float32[1, 2],
            data = Float32[6 6.5 7; 11 11.5 12])
        for kwds in ((;), (; scale = false), (; record = true), (; record = true, scale = false))
            @test written(reading(scaledbytes; kwds...)) == scaledbytes
        end
        #  the header is as it was read
        @test getfield(scaledhdu, :cards) == getfield(reading(scaledbytes; scale = false), :cards)

        #  a value that is changed is written as its stored value
        scaledhdu.data.data[2, 3] = 7
        scaledhdu.data.param1[1] = 104
        changed = reading(written(scaledhdu); scale = false).data
        @test changed.data == Int16[10 11 12; 20 21 12] && changed.param1 == Int16[2, 3]
        #  a value that is not a stored value is an error, which names the parameter or the array and the group
        scaledhdu.data.param2[2] = 1.3
        @test_throws ArgumentError("The parameter param2 of group 2: The value 1.3 cannot be stored as Int16 data with " *
            "PSCAL2 0.5 and PZERO2 0.0: the nearest stored value, 3, is the value 1.5. Use strict = false to write the " *
            "stored value.") written(scaledhdu; strict = true)
        @test reading(written(scaledhdu; strict = false); scale = false).data.param2 == Int16[2, 3]
        scaledhdu.data.param2[2] = 2
        scaledhdu.data.data[1, 1] = 5.3
        @test_throws ArgumentError written(scaledhdu; strict = true)
        @test occursin("array data of group 1", sprint(showerror, try written(scaledhdu; strict = true) catch e e end))
        #  a value that is not in the range of the type, and NaN, which has no BLANK in random groups, are errors
        scaledhdu.data.data[1, 1] = 6
        scaledhdu.data.param1[2] = 1e9
        @test_throws ArgumentError written(scaledhdu)
        scaledhdu.data.param1[2] = NaN
        @test_throws ArgumentError written(scaledhdu)
        @test_throws ArgumentError written(scaledhdu; strict = false)
        #  a PSCALn of 0 cannot be inverted
        zero_ = reading(filebytes(grouphdr(extra = [kw("PSCAL2", "0.0")]), bytesof(stored)))
        @test written(zero_) == filebytes(grouphdr(extra = [kw("PSCAL2", "0.0")]), bytesof(stored))
        zero_.data.param1[1] += 1
        @test_throws ArgumentError("The parameter param2 of group 1 cannot be written as a stored value, since its " *
            "PSCAL2 is 0.") written(zero_)
        @test written(reading(filebytes(grouphdr(extra = [kw("PSCAL2", "0.0")]), bytesof(stored)); scale = false)) ==
            filebytes(grouphdr(extra = [kw("PSCAL2", "0.0")]), bytesof(stored))

        #  the stored values of the other types: bytes, and 32- and 64-bit integers, and floating-point values
        for (bitpix, type) in ((8, UInt8), (16, Int16), (32, Int32), (64, Int64), (-32, Float32), (-64, Float64))
            values = type.([1, 2, 10, 11, 12, 3, 4, 20, 21, 22])
            bytes = filebytes(grouphdr(; bitpix), bytesof(values))
            for kwds in ((;), (; scale = false), (; record = true))
                @test written(reading(bytes; kwds...)) == bytes
            end
            @test eltype(reading(bytes; scale = false).data.data) == type
        end
        #  the floating-point values are written as they are, with NaN, whose stored value is NaN
        floats = filebytes(grouphdr(bitpix = -32), bytesof(Float32[1, NaN, 10, 11, 12, 3, 4, 20, Inf, 22]))
        @test written(reading(floats)) == floats

        ####    The array has the last name, and the names of the parameters are the keys of the data

        #  a parameter that is named data does not hide the array, and is named param<n>, with a warning that explains it
        dataname = filebytes(grouphdr(extra = [kw("PTYPE1", "'data'")]), bytesof(stored))
        renamed = r"PTYPE1 of the random groups is 'data', which is the name of the array of a group, so the parameter " *
            r"is named param1. The header is not changed."
        named = @test_logs (:warn, renamed) reading(dataname)
        @test keys(named.data) == (:param1, :param2, :data) && named.data.param1 == Float32[1, 3]
        @test named.data.data == Float32[10 11 12; 20 21 22]
        @test_logs (:warn, renamed) @test written(named) == dataname
        @test keys((@test_logs (:warn, renamed) reading(dataname; record = true)).data[1]) == (:param1, :param2, :data)
        @test_logs (:warn, renamed) (:warn, renamed) @test written(reading(dataname; record = true)) == dataname
        #  the header keeps the name, and the rename is a name for the parameter
        @test getfield(named, :cards)["PTYPE1"] == "data"
        #  the number of the parameter is the number in the name, and a name that is taken is made unique
        third = filebytes(grouphdr(pcount = 3, extra = [kw("PTYPE3", "'data'")]), bytesof(Int16[1:3; 10:12; 4:6; 20:22]))
        @test keys((@test_logs (:warn, r"is named param3") reading(third)).data) == (:param1, :param2, :param3, :data)
        taken = filebytes(grouphdr(extra = [kw("PTYPE1", "'data'"), kw("PTYPE2", "'param1'")]), bytesof(stored))
        @test keys((@test_logs (:warn, r"is named param_1") reading(taken)).data) == (:param_1, :param1, :data)
        taken = filebytes(grouphdr(extra = [kw("PTYPE1", "'data'"), kw("PTYPE2", "'param_1'")]), bytesof(stored))
        @test keys((@test_logs (:warn, r"is named param1\.") reading(taken)).data) == (:param1, :param_1, :data)
        taken = filebytes(grouphdr(pcount = 3, extra = [kw("PTYPE1", "'data'"), kw("PTYPE2", "'param1'"),
            kw("PTYPE3", "'param_1'")]), bytesof(Int16[1:3; 10:12; 4:6; 20:22]))
        @test keys((@test_logs (:warn, r"is named param__1") reading(taken)).data) == (:param__1, :param1, :param_1, :data)
        @test_logs (:warn, r"param__1") (:warn, r"param__1") @test written(reading(taken)) == taken
        #  parameters that are named data are one parameter of the first number, which is the sum of them
        twice = filebytes(grouphdr(extra = [kw("PTYPE1", "'data'"), kw("PTYPE2", "'data'")]), bytesof(stored))
        twicehdu = @test_logs (:warn, r"PTYPE1 and PTYPE2 of the random groups are 'data'.*is named param1") reading(twice)
        @test keys(twicehdu.data) == (:param1, :data) && twicehdu.data.param1 == Float32[1 2; 3 4]
        @test_logs (:warn, r"param1") @test written(twicehdu) == twice
        #  a name that is not data does not warn, and the case of the name is its own
        @test_logs reading(filebytes(grouphdr(extra = [kw("PTYPE1", "'DATA'")]), bytesof(stored)))
        @test keys(reading(filebytes(grouphdr(extra = [kw("PTYPE1", "'DATA'")]), bytesof(stored))).data) ==
            (:DATA, :param2, :data)
        #  an absent PTYPEn has the name param<n>, which is a warning if it is the name of another parameter
        clash = filebytes(grouphdr(extra = [kw("PTYPE1", "'param2'")]), bytesof(stored))
        clashed = @test_logs (:warn, r"PTYPE2 is absent, so the parameter is named param2, which is also the name of " *
            r"PTYPE1\. The parameters of the same name are one parameter, which is the sum of them \(Sect. 6.1.2\)") reading(clash)
        @test keys(clashed.data) == (:param2, :data) && clashed.data.param2 == Float32[1 2; 3 4]
        @test_logs (:warn, r"PTYPE2 is absent") @test written(clashed) == clash
        @test_logs reading(filebytes(grouphdr(extra = [kw("PTYPE1", "'param1'")]), bytesof(stored)))
        @test_logs (:warn, r"PTYPE1 is absent, so the parameter is named param1, which is also the name of PTYPE2") reading(
            filebytes(grouphdr(extra = [kw("PTYPE2", "'param1'")]), bytesof(stored)))
        #  the data that are created have the names of the data, whatever the name of the array is
        for array in (:data, :b, :values)
            columns = NamedTuple{(:a, :c, array)}((Int16[1, 3], Int16[2, 4], Int16[10 11 12; 20 21 22]))
            created = HDU(Random, columns)
            #  the data are the data of the file, and the header has the PTYPEn keywords
            @test written(created)[2881:end] == groups[2881:end]
            again = reading(written(created); scale = false)
            @test again.data == (a = Int16[1, 3], c = Int16[2, 4], data = Int16[10 11 12; 20 21 22])
            @test written(again) == written(created)
            records = [NamedTuple{(:a, :c, array)}((Int16(1), Int16(2), Int16[10, 11, 12])),
                NamedTuple{(:a, :c, array)}((Int16(3), Int16(4), Int16[20, 21, 22]))]
            @test written(HDU(Random, records)) == written(created)
        end
        #  a parameter named data, and an array with another name, which is written by position
        created = HDU(Random, (data = Int16[1, 3], b = Int16[10 11 12; 20 21 22]))
        createdbytes = @test_logs (:warn, r"PTYPE1 of the random groups is 'data'") written(created)
        @test createdbytes[2881:end] == filebytes(grouphdr(pcount = 1), bytesof(Int16[1, 10, 11, 12, 3, 20, 21, 22]))[2881:end]
        again = @test_logs (:warn, r"is named param1") reading(createdbytes; scale = false)
        @test again.data == (param1 = Int16[1, 3], data = Int16[10 11 12; 20 21 22])
        @test_logs (:warn, r"is named param1") @test written(again) == createdbytes
        #  the data are written by position, so the names of the data need not be the names of the header
        mismatched = HDU(Random, (x = Int16[1, 3], y = Int16[2, 4], z = Int16[10 11 12; 20 21 22]),
            Card{<:Any}[Card("PTYPE1", "A"), Card("PTYPE2", "B")])
        @test written(mismatched)[2881:end] == groups[2881:end]
        @test keys(reading(written(mismatched)).data) == (:A, :B, :data)
        @test written(HDU(Random, [(x = Int16(1), y = Int16(2), z = Int16[10, 11, 12]),
            (x = Int16(3), y = Int16(4), z = Int16[20, 21, 22])], Card{<:Any}[Card("PTYPE1", "A"), Card("PTYPE2", "B")]))[
            2881:end] == groups[2881:end]
        #  data of a tuple are named param1, param2, ... and data
        @test reading(written(HDU(Random, (Int16[1, 3], Int16[10 11 12; 20 21 22]))); scale = false).data ==
            (param1 = Int16[1, 3], data = Int16[10 11 12; 20 21 22])
        #  data without parameters have the groups of the first axis, and not the length of the array
        noparam = HDU(Random, (b = Int16[10 11 12; 20 21 22],))
        @test noparam.cards["PCOUNT"] == 0 && noparam.cards["GCOUNT"] == 2 && noparam.cards["NAXIS2"] == 3
        @test reading(written(noparam); scale = false).data == (data = Int16[10 11 12; 20 21 22],)
        @test reading(written(HDU(Random, [(b = Int16[10 11 12],), (b = Int16[20 21 22],)])); scale = false).data.data ==
            reshape(Int16[10 11 12; 20 21 22], (2, 1, 3))
        #  the data that are created from the header have the shape of the groups, whatever the number of axes is
        for axes in ([3], [3, 2], [1], Int[])
            hdr = reading(filebytes(grouphdr(; axes, extra = String[]), bytesof(zeros(Int16, 2 * (2 + prod(axes))))))
            created = HDU(Random, missing, getfield(hdr, :cards))
            @test size(created.data.data) == (2, axes...) && size(created.data.param1) == (2,)
            @test size(HDU(Random, missing, getfield(hdr, :cards); record = true).data[1].data) == (axes...,)
        end

        ####    Parameters that have the same name are summed (Sect. 6.1.2)

        dates = [kw("PTYPE1", "'DATE'"), kw("PTYPE2", "'DATE'"), kw("PSCAL2", "0.5")]
        datebytes = filebytes(grouphdr(extra = dates), bytesof(stored))
        dated = reading(datebytes)
        @test keys(dated.data) == (:DATE, :data) && dated.data.DATE == Float32[1 1; 3 2]
        @test vec(sum(dated.data.DATE; dims = 2)) == Float32[2, 5]
        @test written(dated) == datebytes && written(reading(datebytes; record = true)) == datebytes
        @test reading(datebytes; record = true).data[2].DATE == Float32[3 2]
        @test reading(datebytes; scale = false).data.DATE == Int16[1 2; 3 4]

        ####    Float32 parameters that have a PZEROn, or share their name, are Float64, so that a date keeps its time of day

        frac = Float32[0.123456, 0.987654]
        dayfrac = 2460000.5 .+ Float64.(frac)
        float32hdr(pcount, extra) = grouphdr(; bitpix = -32, pcount, extra)
        names2 = [kw("PTYPE1", "'DATE'"), kw("PTYPE2", "'DATE'")]
        values32(params) = bytesof(Float32[params[1]..., 1, 2, 3, params[2]..., 4, 5, 6])
        datesum(data) = data.DATE isa AbstractMatrix ? vec(sum(data.DATE; dims = 2)) : data.DATE
        layouts = [
            #  the Julian day is the PZEROn, of which the value is a Float32 or is not
            (float32hdr(1, [kw("PTYPE1", "'DATE'"), kw("PZERO1", "2460000.5")]), [[frac[1]], [frac[2]]], dayfrac),
            (float32hdr(1, [kw("PTYPE1", "'DATE'"), kw("PZERO1", "2460000.6")]), [[frac[1]], [frac[2]]], 2460000.6 .+ Float64.(frac)),
            #  or the PZEROn of the first of two parameters of the name, of which the second is the fraction of the day
            (float32hdr(2, [names2; kw("PZERO1", "2460000.5")]), [[0f0, frac[1]], [0f0, frac[2]]], dayfrac),
            #  or the first of two parameters, which have no scale and zero
            (float32hdr(2, names2), [[2460000.5f0, frac[1]], [2460000.5f0, frac[2]]], dayfrac),
        ]
        for (header, params, dates) in layouts
            bytes = filebytes(header, values32(params))
            read_ = reading(bytes)
            @test eltype(read_.data.DATE) == Float64 && datesum(read_.data) == dates
            @test eltype(read_.data.data) == Float32
            records = reading(bytes; record = true)
            @test [sum(record.DATE) for record in records.data] == dates && records.data[1].DATE[1] isa Float64
            @test written(read_; strict = true) == bytes && written(records; strict = true) == bytes
            #  the data are the same when they are made into an HDU, with and without the cards
            for source in (read_, records)
                @test written(HDU(Random, source.data, source.cards))[2881:end] == bytes[2881:end]
                again = reading(written(HDU(Random, source.data)))
                @test datesum(again.data) == dates && eltype(again.data.data) == Float32
            end
            #  the data that are mapped are the same
            path = joinpath(mktempdir(), "dates.fits")
            write(path, bytes)
            mapped = mapdata(fits(path)[1])
            @test eltype(mapped.DATE) == Float64 && datesum(mapped) == dates
            @test mapped.DATE[2:2, ntuple(_ -> :, ndims(mapped.DATE) - 1)...] == read_.data.DATE[2:2, ntuple(_ -> :, ndims(mapped.DATE) - 1)...]
            #  the stored values are Float32
            @test eltype(reading(bytes; scale = false).data.DATE) == Float32
        end
        #  a parameter that has no PZEROn, or one of 0, and a name of its own, is as it is stored
        single = reading(filebytes(float32hdr(1, [kw("PSCAL1", "0.5"), kw("PZERO1", "0.0")]), values32([[2f0], [4f0]])))
        @test eltype(single.data.param1) == Float32 && single.data.param1 == Float32[1, 2]
        #  the parameters of a name of integer groups are Float64 if one of them has floating-point values, and are exact integers if not
        pair(scales) = filebytes(grouphdr(extra = [names2; kw.(["PSCAL1", "PSCAL2"], scales)]),
            bytesof(Int16[30000, 12345, 1, 2, 3, 30000, 12345, 4, 5, 6]))
        for (scales, total, type) in ((["65536.0", "1.0"], 65536.0 * 30000 + 12345, Float64),
                                      (["1.0", "0.000030517578125"], 30000 + 12345 / 32768, Float64), (["1", "1"], 42345, Int16))
            summed = reading(pair(scales))
            @test eltype(summed.data.DATE) == type && sum(summed.data.DATE[1, :]) == total
            @test written(summed; strict = true) == pair(scales)
        end
        #  plain Float64 values are those of a parameter that is read as Float64: it has a PZEROn, or shares its name
        array = Float32[1 2 3; 4 5 6]
        offset = Card{<:Any}[Card("PTYPE1", "DATE"), Card("PZERO1", 2460000.5)]
        made = reading(written(HDU(Random, (DATE = [2460000.75, 2460001.0], data = array), offset); strict = true))
        @test made.data.DATE == [2460000.75, 2460001.0]
        shared = reading(written(HDU(Random, (DATE = [2460000.5 0.25; 2460001.5 0.5], data = array)); strict = true))
        @test datesum(shared.data) == [2460000.75, 2460002.0]
        #  and another would lose precision, so it is an error
        @test_throws ArgumentError HDU(Random, (DATE = [2460000.75, 2460001.0], data = array))
        @test_throws ArgumentError HDU(Random, (DATE = [1.0, 2.0], data = array), Card{<:Any}[Card("PTYPE1", "DATE"), Card("PSCAL1", 2.0f0)])

        ####    The parameters and the array have one type (Sect. 6.3)

        mixed = r"the parameters and the array of random groups have the same type, which is BITPIX \(Sect. 6.3\)"
        @test_throws mixed HDU(Random, (a = Float64[1, 2], data = Float32[1 2 3; 4 5 6]))
        @test_throws mixed HDU(Random, (a = Int32[1, 2], data = Int16[1 2 3; 4 5 6]))
        @test_throws mixed HDU(Random, [(a = 1.0, b = Float32[1 2 3]), (a = 2.0, b = Float32[4 5 6])])
        @test_throws mixed HDU(Random, [(a = Int16(1), b = Int16[1 2 3]), (a = 2.0, b = Int16[4 5 6])])
        @test_throws ArgumentError("The parameter a has the type Float64, but the array data has the type Float32: " *
            "the parameters and the array of random groups have the same type, which is BITPIX (Sect. 6.3). " *
            "Convert them to one type.") HDU(Random, (a = Float64[1, 2], data = Float32[1 2 3; 4 5 6]))
        #  a type that BITPIX does not have is an error
        @test_throws ArgumentError HDU(Random, (a = Float16[1, 2], data = Float16[1 2 3; 4 5 6]))
        #  the parameters have a value for each group, and the groups of records have the same size
        @test_throws ArgumentError("The parameter a must have a value for each of the 2 groups of the array data.") HDU(
            Random, (a = Int16[1, 2, 3], data = Int16[1 2 3; 4 5 6]))
        @test_throws ArgumentError HDU(Random, (a = Int16(1), data = Int16[1 2 3; 4 5 6]))
        @test_throws ArgumentError HDU(Random, (a = Int16[1, 2], data = Int16(5)))
        @test_throws ArgumentError("The array of group 2 has the size (2,), but that of group 1 has the size (3,).") HDU(
            Random, [(a = Int16(1), b = Int16[1, 2, 3]), (a = Int16(2), b = Int16[4, 5])])
        @test_throws ArgumentError("Group 2 has 3 values, but group 1 has 2: the parameters and the array of each " *
            "group are the same.") HDU(Random, [(a = Int16(1), b = Int16[1, 2, 3]),
            (a = Int16(2), c = Int16(3), b = Int16[4, 5, 6])])
        #  missing values are not of another type
        @test HDU(Random, (a = Union{Int16, Missing}[1, 2], data = Int16[1 2 3; 4 5 6])) isa HDU{Random}

        ####    The size of the data (Eq. 4)

        #  a file that has fewer bytes than the header says is an error, and an unpadded last block is not
        short = filebytes(grouphdr(), bytesof(stored)[1:14])
        @test_throws ArgumentError("The data of the HDU is 20 bytes, as its header says, but the file has only 14 of " *
            "them.") reading(short[1:2880+14])
        @test reading(filebytes(grouphdr(), bytesof(stored); pad = false)).data.data == Float32[10 11 12; 20 21 22]
        mktemp() do path, io
            write(io, groups[1:2880+14]); close(io)
            #  the data of a file are read when they are used
            @test_throws ArgumentError("The data of the HDU is 20 bytes, as its header says, but the file has only 14 " *
                "of them.") fits(path)[1].data
        end
        #  a size that is more than the largest integer is an error, and the data are not read
        toolarge = r"The random groups are too large: 2 bytes × 2 groups × \(2 parameters \+ 1099511627776 × " *
            r"1099511627776 values\) is more than 9223372036854775807 bytes."
        @test_throws toolarge reading(filebytes(grouphdr(axes = [2^40, 2^40])))
        @test_throws ArgumentError reading(filebytes(grouphdr(gcount = 2^62)))
        @test_throws ArgumentError reading(filebytes(grouphdr(pcount = 2^62, gcount = 2^62)))
        @test_throws ArgumentError reading(filebytes(grouphdr(bitpix = -64, gcount = 2^61, axes = [4])))
        #  the size that is allowed is read
        @test reading(filebytes(grouphdr(gcount = 0))).data === missing
        #  an array without elements has the parameters of the groups
        empty = reading(filebytes(grouphdr(axes = [0], gcount = 3), bytesof(Int16[1, 2, 3, 4, 5, 6]))).data
        @test size(empty.data) == (3, 0) && empty.param1 == Float32[1, 3, 5] && empty.param2 == Float32[2, 4, 6]

        ####    The mandatory keywords that give the size of the data (Sect. 6.1.1 and Table 12)

        for key in ("BITPIX", "NAXIS")
            @test_throws ArgumentError("$key is missing, but it is a mandatory keyword of random groups (Sect. 6.1.1, " *
                "Table 12).") reading(filebytes(grouphdr(drop = [key]), bytesof(stored)))
        end
        #  the header of an HDU that is created has the keywords
        @test HDU(Random, missing, Card{<:Any}[Card("GROUPS", true)]).cards["GCOUNT"] == 0
        #  random groups without a group are a header
        @test length(written(HDU(Random))) == 2880 && length(written(HDU(Random); checksum = true)) == 2880

        ####    A PCOUNT or GCOUNT that has no value is found as a missing one is, though cfitsio reads it as 0

        named = [rpad("PTYPE1", 8) * "= 'U'", rpad("PTYPE2", 8) * "= 'V'"]
        blank(key) = [startswith(c, key) ? rpad(key, 8) * "= " : c for c in grouphdr(extra = named)]
        whole = reading(filebytes(grouphdr(extra = named), bytesof(stored))).data
        #  with neither count, the parameters are those of the PTYPEn, and the groups those of the size of the data, or else one group
        several = Int16[i for i in 1:3000]
        for drop in (["PCOUNT", "GCOUNT"], String[]), standard in (:cfitsio, :fitsv4, :lenient)
            cards = grouphdr(extra = named, gcount = 600, drop = drop)
            isempty(drop) && (cards = [startswith(c, r"[PG]COUNT") ? c[1:8] * "= " : c for c in cards])
            found = with_logger(() -> fits(IOBuffer(filebytes(cards, bytesof(several))); standard)[1].data, NullLogger())
            @test length(found.U) == 600 && found.U[end] == 2996 && found.V[end] == 2997
        end
        unnamed = @test_logs (:warn, r"PCOUNT is missing") (:warn, r"GCOUNT is missing or has no value.*It is read as 1,") match_mode = :any reading(
            filebytes(grouphdr(drop = ["PCOUNT", "GCOUNT"]), bytesof(stored)))
        @test size(unnamed.data.data, 1) == 1

        for key in ("PCOUNT", "GCOUNT"), standard in (:cfitsio, :fitsv4, :lenient)
            bytes = filebytes(blank(key), bytesof(stored))
            opened() = fits(IOBuffer(copy(bytes)); standard)[1]
            hdu = standard == :lenient ? (@test_logs opened()) :
                @test_logs (:warn, Regex("$key (is missing or )?has no value")) match_mode = :any opened()
            @test hdu.data == whole && size(hdu) == (2, 3)
            @test written(hdu) == bytes && written(opened()) == bytes
            @test_throws "$key is missing or has no value" written(opened(); strict = true)
            #  the count of data that are changed, or of an HDU that is made with the cards, is that of the data
            changed = opened()
            changed.data.U[1] = 7
            for again in (reading(written(changed)), reading(written(HDU(Random, changed.data, changed.cards))))
                @test again.data.U == [7, 3] && again.data.data == whole.data && again.cards[key] == 2
            end
            @test ismissing(changed.cards[key])
        end

        ####    The unsigned integers and the signed bytes of Table 11 (Sects. 5.2.5 and 6.3)

        #  the array has the offset BZERO, and each parameter has the offset PZEROn, so the physical values are the
        #  unsigned integers
        offsets = [kw("PZERO1", "32768"), kw("PZERO2", "32768"), kw("BZERO", "32768")]
        unsigned = Int16[-32768, 0, 10, 11, 12, 32767, 5, 20, 21, 22]
        offsetbytes = filebytes(grouphdr(extra = offsets), bytesof(unsigned))
        offsetdata = reading(offsetbytes).data
        @test offsetdata == (param1 = UInt16[0, 65535], param2 = UInt16[32768, 32773],
            data = UInt16[32778 32779 32780; 32788 32789 32790])
        @test eltype(offsetdata.param1) == UInt16 && eltype(offsetdata.param2) == UInt16 && eltype(offsetdata.data) == UInt16
        @test reading(offsetbytes; scale = false).data ==
            (param1 = Int16[-32768, 32767], param2 = Int16[0, 5], data = Int16[10 11 12; 20 21 22])
        records = reading(offsetbytes; record = true).data
        @test records[2] == (param1 = 0xffff, param2 = 0x8005, data = UInt16[32788, 32789, 32790])
        @test typeof(records[1].param1) == UInt16
        #  a file is written with the same bytes, with and without the scale, and as records
        for kwds in ((;), (; scale = false), (; record = true))
            @test written(reading(offsetbytes; kwds...)) == offsetbytes
        end
        #  a value that is changed is written as its stored value
        changed = reading(offsetbytes)
        changed.data.param1[1] = 100
        changed.data.data[2, 3] = 0
        @test reading(written(changed); scale = false).data ==
            (param1 = Int16[-32668, 32767], param2 = Int16[0, 5], data = Int16[10 11 12; 20 21 -32768])
        #  every type of Table 11 has its offset, and the parameters and the array are of the type of the offset
        for (bitpix, raw, physical_, offset) in ((8, UInt8, Int8, -128), (16, Int16, UInt16, 2^15),
            (32, Int32, UInt32, 2^31), (64, Int64, UInt64, UInt128(2)^63))
            values = raw.([1, 2, 10, 11, 12, 3, 4, 20, 21, 22])
            values[1] = typemin(raw)
            values[6] = typemax(raw)
            extras = [kw("PZERO1", offset), kw("PZERO2", offset), kw("BZERO", offset)]
            bytes = filebytes(grouphdr(; bitpix, extra = extras), bytesof(values))
            expected = [physical_(Int128(value) + offset) for value in values]
            offset32 = reading(bytes).data
            @test offset32 == (param1 = expected[[1, 6]], param2 = expected[[2, 7]],
                data = permutedims(reshape(expected[[3, 4, 5, 8, 9, 10]], (3, 2))))
            @test eltype(offset32.param1) == physical_ && eltype(offset32.data) == physical_
            for kwds in ((;), (; scale = false), (; record = true))
                @test written(reading(bytes; kwds...)) == bytes
            end
        end
        #  the parameters and the array have their own offsets: the other values are scaled
        arrayonly = filebytes(grouphdr(extra = [kw("BZERO", "32768")]), bytesof(unsigned))
        arraydata = reading(arrayonly).data
        @test eltype(arraydata.param1) == Int16 && eltype(arraydata.data) == UInt16
        @test arraydata.param1 == Float32[-32768, 32767] && written(reading(arrayonly)) == arrayonly
        paramonly = filebytes(grouphdr(extra = [kw("PZERO2", "32768")]), bytesof(unsigned))
        @test eltype(reading(paramonly).data.param1) == Int16 && eltype(reading(paramonly).data.param2) == UInt16
        @test eltype(reading(paramonly).data.data) == Int16 && written(reading(paramonly)) == paramonly
        #  an offset of another type, or a scale that is not 1, is a scaled value
        other = filebytes(grouphdr(bitpix = 32, extra = [kw("PZERO1", "32768"), kw("BZERO", "32768")]),
            bytesof(Int32.(unsigned)))
        @test eltype(reading(other).data.param1) == Float64 && eltype(reading(other).data.data) == Float64
        scaledoffset = filebytes(grouphdr(extra = [kw("PSCAL1", "2.0"), kw("PZERO1", "32768")]), bytesof(unsigned))
        @test reading(scaledoffset).data.param1 == Float32[-32768, 32767] .* 2 .+ 32768
        @test written(reading(scaledoffset)) == scaledoffset

        #  data of unsigned integers have the offsets in the header, which is a header that was made
        unsignedhdu = HDU(Random, (a = UInt16[0, 65535], c = UInt16[1, 2], data = UInt16[1 2 3; 4 5 6]))
        cards = getfield(unsignedhdu, :cards)
        @test cards["BITPIX"] == 16 && cards["BZERO"] == 32768 && cards["PZERO1"] == 32768 && cards["PZERO2"] == 32768
        @test count(c -> c.key in ("BZERO", "PZERO1", "PZERO2"), cards) == 3
        unsignedbytes = written(unsignedhdu)
        @test reading(unsignedbytes; scale = false).data ==
            (a = Int16[-32768, 32767], c = Int16[-32767, -32766], data = Int16[-32767 -32766 -32765; -32764 -32763 -32762])
        @test reading(unsignedbytes).data == (a = UInt16[0, 65535], c = UInt16[1, 2], data = UInt16[1 2 3; 4 5 6])
        @test written(reading(unsignedbytes)) == unsignedbytes
        #  the same data as records, and as a tuple
        @test written(HDU(Random, [(a = UInt16(0), c = UInt16(1), data = UInt16[1, 2, 3]),
            (a = UInt16(65535), c = UInt16(2), data = UInt16[4, 5, 6])])) == unsignedbytes
        @test written(HDU(Random, (UInt16[0, 65535], UInt16[1 2 3; 4 5 6])))[2881:end] ==
            written(HDU(Random, (a = UInt16[0, 65535], data = UInt16[1 2 3; 4 5 6])))[2881:end]
        #  the cards that the header has are not added again
        withcards = HDU(Random, (a = UInt16[0, 65535], data = UInt16[1 2 3; 4 5 6]),
            Card{<:Any}[Card("BZERO", 32768), Card("PZERO1", 32768)])
        @test count(c -> c.key in ("BZERO", "PZERO1"), getfield(withcards, :cards)) == 2
        #  the parameters and the array are of one type, which may be unsigned
        @test_throws mixed HDU(Random, (a = Int16[0, 1], data = UInt16[1 2 3; 4 5 6]))
        @test_throws mixed HDU(Random, (a = UInt16[0, 1], data = Int16[1 2 3; 4 5 6]))
        @test_throws ArgumentError HDU(Random, (a = UInt16[0, 1], data = Int32[1 2 3; 4 5 6]))
        #  the unsigned data of a file are read lazily
        mktemp() do path, io
            write(io, [unsignedhdu]); close(io)
            @test fits(path)[1].data == (a = UInt16[0, 65535], c = UInt16[1, 2], data = UInt16[1 2 3; 4 5 6])
            @test eltype(fits(path; scale = false)[1].data.a) == Int16
        end

        ####    The undefined values of the array (Sect. 4.4.2.5)

        #  the elements of the array that are the stored value of BLANK are missing, and the parameters are not
        blankvalues = Int16[1, 2, 10, -32768, 12, -32768, 4, 20, 21, 22]
        blankbytes = filebytes(grouphdr(extra = [kw("BLANK", "-32768")]), bytesof(blankvalues))
        blanked = reading(blankbytes).data
        @test isequal(blanked.data, Union{Float32, Missing}[10 missing 12; 20 21 22])
        @test blanked.param1 == Int16[1, -32768] && eltype(blanked.param1) == Int16
        @test isequal(reading(blankbytes; scale = false).data.data, Union{Int16, Missing}[10 missing 12; 20 21 22])
        @test reading(blankbytes; scale = false).data.param1 == Int16[1, -32768]
        blankrecords = reading(blankbytes; record = true).data
        @test isequal(blankrecords[1].data, Union{Float32, Missing}[10, missing, 12]) && blankrecords[1].param1 == 1
        @test isequal(blankrecords[2].data, Float32[20, 21, 22]) && blankrecords[2].param1 == -32768
        #  a file with undefined values is written with the same bytes
        for kwds in ((;), (; scale = false), (; record = true))
            @test written(reading(blankbytes; kwds...)) == blankbytes
        end
        #  BLANK is a stored value, so it is the value before BZERO and BSCALE are applied
        scaledblank = filebytes(grouphdr(extra = [kw("BLANK", "-32768"), kw("BSCALE", "2.0"), kw("BZERO", "1.0")]),
            bytesof(blankvalues))
        @test isequal(reading(scaledblank).data.data, Union{Float32, Missing}[21 missing 25; 41 43 45])
        @test written(reading(scaledblank)) == scaledblank
        offsetblank = filebytes(grouphdr(extra = [kw("BLANK", "-32768"), kw("PZERO1", "32768"), kw("BZERO", "32768")]),
            bytesof(blankvalues))
        offsetblanked = reading(offsetblank).data
        @test isequal(offsetblanked.data, Union{UInt16, Missing}[32778 missing 32780; 32788 32789 32790])
        @test offsetblanked.param1 == UInt16[1 + 32768, 0] && eltype(offsetblanked.param1) == UInt16
        @test written(reading(offsetblank)) == offsetblank
        #  without BLANK the values are values
        @test reading(filebytes(grouphdr(), bytesof(blankvalues))).data.data == Float32[10 -32768 12; 20 21 22]
        #  the types of the integers that have a BLANK: bytes, and 16-, 32-, and 64-bit integers
        for (bitpix, type) in ((8, UInt8), (16, Int16), (32, Int32), (64, Int64))
            values = type.([1, 2, 10, 11, 12, 3, 4, 20, 21, 22])
            values[4] = typemin(type)
            bytes = filebytes(grouphdr(; bitpix, extra = [kw("BLANK", typemin(type))]), bytesof(values))
            @test isequal(reading(bytes; scale = false).data.data, Union{type, Missing}[10 missing 12; 20 21 22])
            @test written(reading(bytes)) == bytes
        end
        #  a value that is changed to missing is written as BLANK (NaN is not an integer, so the integers cannot be NaN)
        undefined = reading(blankbytes)
        undefined.data.data[1, 1] = missing
        undefined.data.data[2, 3] = missing
        @test isequal(reading(written(undefined); scale = false).data.data,
            Union{Int16, Missing}[missing missing 12; 20 21 missing])
        @test reading(written(undefined); scale = false).data.param1 == Int16[1, -32768]
        #  missing or NaN is an error if there is no BLANK, which is the value that stands for it
        #  (the array is floating-point if it is scaled, since integers are not NaN)
        noblank = reading(filebytes(grouphdr(extra = [kw("BSCALE", "2.0")]), bytesof(blankvalues)))
        noblank.data.data[1, 1] = NaN
        @test_throws ArgumentError written(noblank)
        @test_throws ArgumentError("The array data of group 1: NaN cannot be written as integer data that does not " *
            "have a BLANK keyword.") written(noblank)
        @test_throws ArgumentError written(HDU(Random, (a = Int16[1, 2], data = Union{Int16, Missing}[1 missing 3; 4 5 6])))
        #  a value of the array that is not undefined is not the stored value of BLANK, which is read as missing, so the value would be lost
        collision = HDU(Random, (a = Int16[1, 2], data = Union{Int16, Missing}[1 missing 3; 4 5 -32768]), Card{<:Any}[Card("BLANK", -32768)])
        @test_throws r"The value -32768 is the undefined value \(BLANK -32768\), so it would be read as missing" written(collision; strict = true)
        @test isequal(reading(written(collision)).data.data, Union{Int16, Missing}[1 missing 3; 4 5 missing])
        #  data that are created have BLANK if the header has it, and then the undefined values are BLANK
        madeblank = HDU(Random, (a = Int16[1, 2], data = Union{Int16, Missing}[1 missing 3; 4 5 6]),
            Card{<:Any}[Card("BLANK", -32768)])
        madeagain = reading(written(madeblank); scale = false)
        @test isequal(madeagain.data.data, Union{Int16, Missing}[1 missing 3; 4 5 6]) && madeagain.data.a == Int16[1, 2]
        @test written(madeagain) == written(madeblank)
        #  the undefined values of floating-point data are NaN, and BLANK is not used
        floatdata = HDU(Random, (a = Float32[1, 2], data = Union{Float32, Missing}[1 missing 3; 4 5 6]))
        floatagain = reading(written(floatdata)).data
        @test isnan(floatagain.data[1, 2]) && floatagain.data[2, 3] == 6 && eltype(floatagain.data) == Float32
        @test_logs (:warn, r"BLANK is for integer data \(a positive BITPIX\) only \(Sect. 4.4.2.5\), so it is not used") reading(
            filebytes(grouphdr(bitpix = -32, extra = [kw("BLANK", "5")]), bytesof(Float32.(1:10))))
        #  BLANK is an integer
        @test_logs (:warn, "BLANK must be an integer, but its value is 2.5f0, so it is not used.") reading(
            filebytes(grouphdr(extra = [kw("BLANK", "2.5")]), bytesof(blankvalues)))
        #  the undefined values of a file are read lazily
        mktemp() do path, io
            write(io, blankbytes); close(io)
            @test isequal(fits(path)[1].data.data, Union{Float32, Missing}[10 missing 12; 20 21 22])
            @test isequal(fits(path; scale = false)[1].data.data, Union{Int16, Missing}[10 missing 12; 20 21 22])
        end

        ####    The keywords of the array (Sect. 4.4.2.5) and of the primary header (Sects. 4.4.2.1 and 4.4.2.6)

        withkeys(extra...) = filebytes(grouphdr(extra = collect(extra)), bytesof(stored))
        #  the scale, zero, and limits of the array are numbers. The array is read without a scale or zero that is not, and not without a limit
        for key in ("BSCALE", "BZERO", "DATAMIN", "DATAMAX"), value in ("'two'", "T")
            #  (cfitsio does not use a BSCALE or BZERO that is a string)
            standard = key in ("BSCALE", "BZERO") && value != "T" ? :fitsv4 : :cfitsio
            @test_logs (:warn, Regex("$key must be a number, but its value is .*, so it is not used")) reading(
                withkeys(kw(key, value)); standard)
        end
        @test_logs (:warn, "BSCALE must be a number, but its value is \"two\", so it is not used.") reading(
            withkeys(kw("BSCALE", "'two'")); standard = :fitsv4)
        @test_logs (:warn, "DATAMAX must be a number, but its value is true, so it is not used.") reading(withkeys(kw("DATAMAX", "T")))
        #  and an integer is a floating-point number without its decimal point (Sect. 4.2.4)
        for key in ("DATAMIN", "DATAMAX")
            @test_logs reading(withkeys(kw(key, "3")))
        end
        #  the units of the array are a units string
        @test_logs (:warn, "BUNIT must be a character string, but its value is 3. It is read as it is.") reading(
            withkeys(kw("BUNIT", "3")))
        @test_logs (:warn, "BUNIT must be a units string (Sect. 4.3), but its value is \"furlongs/fortnight^x\". It is " *
            "read as it is.") reading(withkeys(kw("BUNIT", "'furlongs/fortnight^x'")))
        @test_logs reading(withkeys(kw("DATAMIN", "0.5"), kw("DATAMAX", "1.5E2"), kw("BSCALE", "2.0"), kw("BZERO", "1"),
            kw("BUNIT", "'m/s'")))
        #  the values of the array keywords are read as they were
        keyed = reading(withkeys(kw("BSCALE", "2.0"), kw("BZERO", "1"), kw("DATAMIN", "3"))).data.data
        @test keyed == Float32[21 23 25; 41 43 45]
        #  EXTEND and BLOCKED are logicals, and INHERIT is not in a primary header
        for key in ("EXTEND", "BLOCKED")
            @test_logs (:warn, "$key must be a logical, T or F, but its value is 3. It is read as it is.") reading(
                withkeys(kw(key, "3")))
            @test_logs reading(withkeys(kw(key, "T")))
        end
        @test_logs (:warn, "INHERIT must not appear in the primary header (Appendix K). It is read as it is.") reading(
            withkeys(kw("INHERIT", "T")))
        #  the keywords that the HDUs have in common are verified, as they are for the other HDUs
        @test_logs (:warn, "ORIGIN must be a character string, but its value is 3. It is read as it is.") reading(
            withkeys(kw("ORIGIN", "3")))
        @test_logs (:warn, r"DATE must be a date of the form YYYY-MM-DD") reading(withkeys(kw("DATE", "'yesterday'")))
        @test_logs reading(withkeys(kw("DATE", "'2026-11-26'"), kw("OBJECT", "'NGC 1275'")))

        ####    The keywords of the parameters (Sect. 6.1.2)

        #  the name of a parameter is a character string, and the scale and zero are numbers, since the parameters cannot
        #  be read otherwise
        @test_throws ArgumentError("PTYPE1 must be a character string, but its value is 3.") reading(
            withkeys(kw("PTYPE1", "3")))
        @test_throws ArgumentError("PTYPE2 must be a character string, but its value is true.") reading(
            withkeys(kw("PTYPE2", "T")))
        for key in ("PSCAL1", "PZERO1", "PSCAL2", "PZERO2")
            @test_throws ArgumentError("$key must be a number, but its value is \"x\".") reading(withkeys(kw(key, "'x'")))
            @test_throws ArgumentError("$key must be a number, but its value is true.") reading(withkeys(kw(key, "T")))
        end
        #  and the values are read as they were: an integer is a number
        parameters = reading(withkeys(kw("PTYPE1", "'UU'"), kw("PSCAL1", "2.0"), kw("PZERO1", "100"), kw("PSCAL2", "3")))
        @test parameters.data == (UU = Float32[102, 106], param2 = Float32[6, 12], data = Float32[10 11 12; 20 21 22])
        @test_logs reading(withkeys(kw("PTYPE1", "'UU'"), kw("PSCAL1", "2.0"), kw("PZERO1", "100"), kw("PSCAL2", "3")))
        #  a keyword of a parameter that is not one, which is from 1 to PCOUNT, is not used, whatever its value is
        @test_logs (:warn, "PSCAL9 is beyond PCOUNT 2, and is not used.") (:warn, "PTYPE3 is beyond PCOUNT 2, and is " *
            "not used.") reading(withkeys(kw("PTYPE3", "'X'"), kw("PSCAL9", "2.0")))
        @test_logs (:warn, "PZERO4 is beyond PCOUNT 2, and is not used.") reading(withkeys(kw("PZERO4", "'x'")))
        @test_logs (:warn, "PTYPE0 is not the keyword of a parameter, which is numbered from 1, and is not used.") reading(
            withkeys(kw("PTYPE0", "'X'")))
        #  a PSCALn of 0 makes every physical value of the parameter its PZEROn, and the file is read as it is
        zeroscale = withkeys(kw("PSCAL2", "0.0"), kw("PZERO2", "5.0"))
        zerohdu = @test_logs (:warn, "PSCAL2 is 0, so every physical value of the parameter is its PZERO2, and its stored " *
            "values cannot be written from them. It is read as it is.") reading(zeroscale)
        @test zerohdu.data.param2 == Float32[5, 5]
        @test_logs (:warn, r"PSCAL2 is 0") (:warn, r"PSCAL2 is 0") @test written(reading(zeroscale; scale = false)) == zeroscale
        @test_logs reading(withkeys(kw("PSCAL2", "0.5"), kw("PZERO2", "0.0")))

        ####    The header of random groups: the order and the fixed format (Sects. 4.4.1 and 6.1.1, Table 12)

        firstcards = [kw("SIMPLE", "T"), kw("BITPIX", 16), kw("NAXIS", 2), kw("NAXIS1", 0), kw("NAXIS2", 3)]
        groupcards = [kw("GROUPS", "T"), kw("PCOUNT", 2), kw("GCOUNT", 2)]
        asfile(cards) = filebytes(cards, bytesof(stored))
        orderwarning(n, found, required) = "Keyword $n of the header is $found, but the Standard requires $required " *
            "(Sects. 4.4.1.1 and 6.1.1): SIMPLE, BITPIX, NAXIS, NAXIS1 of 0, and the NAXISn come first, in order, with no " *
            "other keyword between them. The cards are not reordered."
        #  the keywords of random groups are anywhere after the mandatory keywords, and so are the other keywords
        @test_logs reading(asfile([firstcards; groupcards]))
        @test_logs reading(asfile([firstcards; kw("OBJECT", "'x'"); groupcards[[3, 1, 2]]]))
        @test_logs reading(asfile([firstcards; groupcards[[2, 3]]; kw("OBJECT", "'x'"); groupcards[1]]))
        #  nothing is between them, and they are in order
        @test_logs (:warn, orderwarning(5, "GROUPS", "NAXIS2")) reading(
            asfile([firstcards[1:4]; groupcards[1]; firstcards[5]; groupcards[2:3]]); standard = :fitsv4)
        @test_logs (:warn, orderwarning(3, "OBJECT", "NAXIS")) reading(
            asfile([firstcards[1:2]; kw("OBJECT", "'x'"); firstcards[3:5]; groupcards]); standard = :fitsv4)
        @test_logs (:warn, orderwarning(2, "NAXIS", "BITPIX")) reading(asfile([firstcards[[1, 3, 2]]; firstcards[4:5]; groupcards]); standard = :fitsv4)
        @test_logs (:warn, orderwarning(1, "OBJECT", "SIMPLE")) reading(asfile([kw("OBJECT", "'x'"); firstcards; groupcards]); standard = :fitsv4)
        @test_logs (:warn, orderwarning(4, "NAXIS2", "NAXIS1")) reading(
            asfile([firstcards[1:3]; firstcards[5]; firstcards[4]; groupcards]); standard = :fitsv4)
        #  the cards are not reordered, so the file is written as it was read
        misordered = asfile([firstcards[1:4]; groupcards[1]; firstcards[5]; groupcards[2:3]])
        @test_throws ArgumentError reading(misordered)
        @test_logs (:warn, orderwarning(5, "GROUPS", "NAXIS2")) (:warn, orderwarning(5, "GROUPS", "NAXIS2")) @test written(
            reading(misordered; standard = :fitsv4)) == misordered
        #  the values of the mandatory keywords are in fixed format, and so are the keywords of random groups
        free = asfile([firstcards[1]; "BITPIX  = 16"; firstcards[3:5]; groupcards[1]; "PCOUNT  = 2"; groupcards[3]])
        freewarning = "The value of BITPIX, PCOUNT is not in fixed format (Sect. 4.4.1): a fixed-format value is " *
            "right-justified in bytes 11 to 30, and a string begins in byte 11. The cards are not changed."
        @test_logs (:warn, freewarning) reading(free)
        @test_logs (:warn, freewarning) (:warn, freewarning) @test written(reading(free)) == free
        @test_logs (:warn, r"The value of GROUPS is not in fixed format") reading(
            asfile([firstcards; "GROUPS  = T"; groupcards[2:3]]))
        #  a header that is being created is not verified, and is arranged when it is created
        @test_logs HDU(Random, missing, Card{<:Any}[Card("OBJECT", "x"), Card("GROUPS", true)])

        ####    SIMPLE of F is not random groups, and nor is GROUPS that is not T, unless the type is given (Sect. 6.1.1)

        simplef = asfile([kw("SIMPLE", "F"); firstcards[2:5]; groupcards])
        @test (@test_logs match_mode = :any (:warn, r"SIMPLE is F") reading(simplef)) isa HDU{Conform}
        typed = @test_logs (:warn, "Random HDU is nonconformant, since SIMPLE is F.") reading(simplef; type = Random)
        @test typed isa HDU{Random} && typed.data.data == Float32[10 11 12; 20 21 22]
        groupsf = asfile([firstcards; kw("GROUPS", "F"); groupcards[2:3]])
        @test (@test_logs match_mode = :any (:warn, r"read as a primary array") reading(groupsf)) isa HDU{Primary}
        typed = @test_logs (:warn, "GROUPS set to true") reading(groupsf; type = Random)
        @test typed isa HDU{Random} && getfield(typed, :cards)["GROUPS"] == true
        @test typed.data.data == Float32[10 11 12; 20 21 22]
        #  GROUPS of an integer that is not 0, or of the string T, is read as T, so that the groups are kept, and the card is left as it is
        for groups in ("1", "'T'")
            value = groups == "1" ? 1 : "T"
            notlogical = asfile([firstcards; groups == "1" ? kw("GROUPS", groups) : "GROUPS  = 'T'"; groupcards[2:3]])
            warning = "GROUPS must be a logical, T or F, but its value is $(repr(value)). It is read as T."
            typed = @test_logs (:warn, warning) match_mode = :any reading(notlogical)
            @test typed isa HDU{Random} && typed.data.data == Float32[10 11 12; 20 21 22]
            @test getfield(typed, :cards)["GROUPS"] == value
        end
        #  the header of data that are made from cards that have GROUPS of F has GROUPS of T
        madef = @test_logs (:warn, "GROUPS set to true") HDU(Random, (a = Int16[1, 3], b = Int16[2, 4],
            data = Int16[10 11 12; 20 21 22]), Card{<:Any}[Card("GROUPS", false)])
        @test getfield(madef, :cards)["GROUPS"] == true
        @test reading(written(madef); scale = false).data == (a = Int16[1, 3], b = Int16[2, 4], data = Int16[10 11 12; 20 21 22])

        ####    An array without axes, NAXIS of 1, has one value in each group (Sect. 6.2, Eq. 6)

        #  the product of no axes is 1, so a group has its parameters and one value, as cfitsio reads it
        oneaxis = [kw("SIMPLE", "T"), kw("BITPIX", 16), kw("NAXIS", 1), kw("NAXIS1", 0), kw("GROUPS", "T"), kw("PCOUNT", 2),
            kw("GCOUNT", 2)]
        onevalues = Int16[1, 2, 10, 3, 4, 20]
        onebytes = filebytes(oneaxis, bytesof(onevalues))
        @test reading(onebytes).data == (param1 = Float32[1, 3], param2 = Float32[2, 4], data = Float32[10, 20])
        @test reading(onebytes; scale = false).data == (param1 = Int16[1, 3], param2 = Int16[2, 4], data = Int16[10, 20])
        @test reading(onebytes; record = true).data[2] == (param1 = 3.0f0, param2 = 4.0f0, data = 20.0f0)
        for kwds in ((;), (; scale = false), (; record = true))
            @test written(reading(onebytes; kwds...)) == onebytes
        end
        #  and the size is of the parameters and the value of each group, and a file that is shorter is an error
        @test_throws ArgumentError("The data of the HDU is 12 bytes, as its header says, but the file has only 8 of them.") reading(
            filebytes(oneaxis, bytesof(onevalues))[1:2880+8])
        #  data that are made with the type of the HDU, since the data of vectors are a table by default, have the keywords
        onegroups = HDU(Random, (a = Int16[1, 3], b = Int16[2, 4], data = Int16[10, 20]))
        @test onegroups isa HDU{Random} && HDU((a = Int16[1, 3], data = Int16[10, 20])) isa HDU{Bintable}
        @test [getfield(onegroups, :cards)[key] for key in ("NAXIS", "NAXIS1", "PCOUNT", "GCOUNT")] == [1, 0, 2, 2]
        @test written(onegroups)[2881:end] == onebytes[2881:end]
        @test reading(written(onegroups); scale = false).data == (a = Int16[1, 3], b = Int16[2, 4], data = Int16[10, 20])
        #  and so do the records of values, a tuple of vectors, and data without parameters
        @test written(HDU(Random, [(a = Int16(1), b = Int16(2), data = Int16(10)), (a = Int16(3), b = Int16(4),
            data = Int16(20))])) == written(onegroups)
        @test written(HDU(Random, (Int16[1, 3], Int16[2, 4], Int16[10, 20])))[2881:end] == onebytes[2881:end]
        noparams = HDU(Random, (data = Int16[10, 20],))
        @test [getfield(noparams, :cards)[key] for key in ("NAXIS", "PCOUNT", "GCOUNT")] == [1, 0, 2]
        @test reading(written(noparams); scale = false).data == (data = Int16[10, 20],)
        #  the data that are created from the header have a value for each group
        fromcards = HDU(Random, missing, getfield(reading(onebytes), :cards))
        @test fromcards.data == (param1 = Int16[0, 0], param2 = Int16[0, 0], data = Int16[0, 0])
        @test HDU(Random, missing, getfield(reading(onebytes), :cards); record = true).data[1] ==
            (param1 = Int16(0), param2 = Int16(0), data = Int16(0))

        ####    The parameters of one name, which are summed (Sect. 6.1.2)

        #  data that have a matrix for the parameters of a name have the parameters in the header, and write them all
        dateparams = [kw("PTYPE1", "'DATE'"), kw("PTYPE2", "'DATE'")]
        dated = reading(filebytes(grouphdr(extra = dateparams), bytesof(stored)); scale = false)
        @test dated.data.DATE == Int16[1 2; 3 4]
        redated = HDU(Random, dated.data)
        @test [getfield(redated, :cards)[key] for key in ("PCOUNT", "GCOUNT", "PTYPE1", "PTYPE2")] == [2, 2, "DATE", "DATE"]
        @test written(redated)[2881:end] == filebytes(grouphdr(extra = dateparams), bytesof(stored))[2881:end]
        @test reading(written(redated); scale = false).data == dated.data
        recorded = reading(filebytes(grouphdr(extra = dateparams), bytesof(stored)); scale = false, record = true).data
        @test recorded[1].DATE == Int16[1 2] && written(HDU(Random, recorded))[2881:end] ==
            filebytes(grouphdr(extra = dateparams), bytesof(stored))[2881:end]
        #  a matrix of the parameters that has more than two dimensions is not parameters
        @test_throws ArgumentError HDU(Random, (DATE = zeros(Int16, 2, 2, 2), data = Int16[1 2 3; 4 5 6]))
        @test_throws ArgumentError("The parameter DATE of group 2 must be a number, or a matrix of one row for the " *
            "parameters of its name, but it has the size (2,).") HDU(Random, [(DATE = Int16[1 2], data = Int16[1, 2, 3]),
            (DATE = Int16[1, 2], data = Int16[4, 5, 6])])
        #  the records have the type of their values
        @test eltype(recorded) <: NamedTuple && eltype(reading(groups; record = true).data) <: NamedTuple
        #  the sum of the physical values of the parameters of a name is the value of the parameter, which is the sum of
        #  the columns of the matrix, and of the row of a record
        scaleddates = reading(filebytes(grouphdr(extra = [dateparams; kw("PSCAL2", "0.5")]), bytesof(stored))).data
        @test vec(sum(scaleddates.DATE; dims = 2)) == Float32[2, 5]
        @test vec(sum(reading(filebytes(grouphdr(extra = dateparams), bytesof(stored))).data.DATE; dims = 2)) ==
            Float32[3, 7]
        sums = [sum(record.DATE) for record in reading(filebytes(grouphdr(extra = dateparams), bytesof(stored));
            record = true).data]
        @test sums == Float32[3, 7]
        @test dated.data.DATE == Int16[1 2; 3 4]

        ####    The floating-point data with a scale are the physical values, which are a ScaledArray or ScaledRecords

        for (bitpix, T) in ((-32, Float32), (-64, Float64))
            numbers = T[1, 2, 10, 11, 12, 3, 4, 20, 21, 22]
            scalekeys = [kw("PSCAL1", "2.0"), kw("PZERO1", "100.0"), kw("BSCALE", "0.5"), kw("BZERO", "1.0")]
            floats = filebytes(grouphdr(; bitpix, extra = scalekeys), bytesof(numbers))
            hdu = reading(floats)
            @test hdu.data == (param1 = T[102, 106], param2 = T[2, 4], data = T[6 6.5 7; 11 11.5 12])
            @test all(column -> column isa FITSFiles.ScaledArray, values(hdu.data)) && eltype(hdu.data.data) == T
            @test (hdu.data.param1.scale, hdu.data.param1.zero) == (2, 100) && (hdu.data.param2.scale, hdu.data.param2.zero) == (1, 0)
            @test (hdu.data.data.scale, hdu.data.data.zero) == (0.5, 1)
            @test written(hdu) == floats
            #  the records, which have the scale and the zero of each parameter, and the array, in order
            records = reading(floats; record = true)
            @test records.data isa FITSFiles.ScaledRecords && records.data.scales == T[2, 1, 0.5] && records.data.zeros == T[100, 0, 1]
            @test records.data[2] == (param1 = T(106), param2 = T(4), data = T[11, 11.5, 12])
            @test written(records) == floats
            #  the values that are changed are inverted
            hdu.data.param1[2] = 110
            hdu.data.data[1, 3] = 7.5
            changed = reading(written(hdu); scale = false).data
            @test changed.param1 == T[1, 5] && changed.data[1, 3] == 13 && changed.param2 == T[2, 4]
            raw = reading(floats; scale = false)
            @test raw.data.param1 isa Vector{T} && raw.data.param1 == T[1, 3] && written(raw) == floats
            #  the data tell it, so the data are the physical values in another HDU, with or without the cards
            fresh = reading(floats)
            @test written(HDU(Random, fresh.data, getfield(fresh, :cards)))[2881:end] == floats[2881:end]
            fromdata = HDU(Random, fresh.data)
            @test [fromdata.cards[key] for key in ("PSCAL1", "PZERO1", "BSCALE", "BZERO")] == [2, 100, 0.5, 1]
            @test !haskey(fromdata.cards, "PSCAL2") && !haskey(fromdata.cards, "PZERO2")
            @test written(fromdata)[2881:end] == floats[2881:end]
            fromrecords = HDU(Random, reading(floats; record = true).data)
            @test [fromrecords.cards[key] for key in ("PSCAL1", "PZERO1", "BSCALE", "BZERO")] == [2, 100, 0.5, 1]
            @test written(fromrecords)[2881:end] == floats[2881:end]
            #  data that are made from the scale and the zero have the header of them
            made = HDU(Random, (a = FITSFiles.ScaledArray(T[102, 106], T(2), T(100)), data = FITSFiles.ScaledArray(
                T[6 6.5 7; 11 11.5 12], T(0.5), T(1))))
            @test [made.cards[key] for key in ("PSCAL1", "PZERO1", "BSCALE", "BZERO")] == [2, 100, 0.5, 1]
            @test reading(written(made); scale = false).data == (a = T[1, 3], data = T[10 11 12; 20 21 22])
            #  a scale that is not the scale of the header is an error
            mismatched = reading(floats)
            getfield(mismatched, :cards)["PSCAL1"] = 3.0
            @test_throws ArgumentError("The scale and the zero of the parameter param1, 2.0 and 100.0, are not the PSCAL1 and the " *
                "PZERO1 of the header, 3.0 and 100.0.") written(mismatched)
            #  an array that is made from the values is plain, and is the stored values
            @test !(fresh.data.param1 .+ 0 isa FITSFiles.ScaledArray) && copy(fresh.data.param1) isa FITSFiles.ScaledArray
            #  without a scale the values are the stored values, and so are the data that are made
            plain = filebytes(grouphdr(; bitpix), bytesof(numbers))
            @test !any(column -> column isa FITSFiles.ScaledArray, values(reading(plain).data)) && written(reading(plain)) == plain
            @test !any(column -> column isa FITSFiles.ScaledArray, values(HDU(Random, (a = T[1, 3], data = T[10 11 12; 20 21 22]),
                Card{<:Any}[Card("PSCAL1", 2.0)]).data))
        end
        #  the parameters of one name have a scale and a zero for each column
        dateparams = [kw("PTYPE1", "'D'"), kw("PTYPE2", "'D'"), kw("PSCAL1", "2.0"), kw("PSCAL2", "4.0"), kw("PZERO2", "1.0")]
        datefloats = filebytes(grouphdr(bitpix = -32, extra = dateparams), bytesof(Float32[1, 2, 10, 11, 12, 3, 4, 20, 21, 22]))
        dated = reading(datefloats)
        @test dated.data.D == Float32[2 9; 6 17] && dated.data.D.scale == Float32[2, 4] && dated.data.D.zero == Float32[0, 1]
        @test written(dated) == datefloats
        @test written(HDU(Random, dated.data))[2881:end] == datefloats[2881:end]
        redated = HDU(Random, dated.data)
        @test [redated.cards[key] for key in ("PSCAL1", "PSCAL2", "PZERO2")] == [2, 4, 1] && !haskey(redated.cards, "PZERO1")

        ####    The lazy file of random groups reads the same

        mktemp() do path, io
            write(io, [HDU(Random, (a = Int16[1, 3], c = Int16[2, 4], data = Int16[10 11 12; 20 21 22]),
                Card{<:Any}[Card("PSCAL1", 2.0), Card("BZERO", 1.0)])]; strict = false)
            close(io)
            file = fits(path)
            @test file[1].data == (a = Float32[2, 6], c = Float32[2, 4], data = Float32[11 12 13; 21 22 23])
            @test fits(path; scale = false)[1].data ==
                (a = Int16[1, 3], c = Int16[2, 4], data = Int16[10 11 12; 20 21 22])
            @test fits(path; record = true)[1].data[2] == (a = 6.0f0, c = 4.0f0, data = Float32[21, 22, 23])
        end
    end

    ####    Test the data whose groups are not those of the header    ####

    @testset "groups of another size than the header" begin
        #  the groups follow one another in the file (Sect. 6.2), so the data that are changed after the HDU is made, whose groups do not have the
        #  parameters and the array of the header (Sect. 6.1.1), are not written, and nothing is
        group(p, q, data) = (p = p, q = q, data = data)
        #  records that have a parameter, two parameters of one name, and an array
        records() = HDU(Random, NamedTuple{(:p, :q, :data)}[group(1.0f0, Float32[2 3], Float32[1 2; 3 4]),
            group(4.0f0, Float32[5 6], Float32[5 6; 7 8])])
        function refused(hdu, change, message)
            change(hdu.data)
            io = IOBuffer()
            @test_throws message write(io, hdu)
            @test position(io) == 0
        end
        for array in (5.0f0, missing, Float32[5, 6], Float32[1 2 3; 4 5 6], Float32[1 2 3 4])
            refused(records(), data -> data[2] = merge(data[2], (; data = array)), "The array of group 2")
        end
        for p in (Float32[1, 2], missing, "a")
            refused(records(), data -> data[2] = merge(data[2], (; p)), "The parameter p of group 2 must be a number")
        end
        for q in (9.0f0, Float32[9 9 9], reshape(Float32[9], 1, 1), Float32[9, 9])
            refused(records(), data -> data[2] = merge(data[2], (; q)), "The parameter q of group 2 must be a matrix of 1 row and 2 columns")
        end
        for change in (data -> push!(data, data[1]), pop!, empty!)
            refused(records(), change, "GCOUNT = 2")
        end
        longer = FITSFiles.HDU{Random}(getfield(records(), :cards), [(1.0f0, Float32[2 3], 2.0f0, Float32[1 2; 3 4])])
        @test_throws "The data have 1 groups" write(IOBuffer(), longer)
        longer = FITSFiles.HDU{Random}(getfield(records(), :cards), fill((1.0f0, Float32[2 3], 2.0f0, Float32[1 2; 3 4]), 2))
        @test_throws "Group 1 of the data has 4 values" write(IOBuffer(), longer)
        #  the columns, which have a row for each group
        columns() = HDU(Random, (p = Float32[1, 2], data = Float32[1, 2]))
        for rows in (data -> append!(data.data, Float32[3, 4]), data -> pop!(data.data))
            refused(columns(), rows, "The column of the arrays")
        end
        for rows in (data -> push!(data.p, 3.0f0), data -> pop!(data.p))
            refused(columns(), rows, "The column of the parameter p")
        end
        fewer = FITSFiles.HDU{Random}(getfield(columns(), :cards), (data = Float32[1, 2],))
        @test_throws "The data have 1 columns" write(IOBuffer(), fewer)

        #  records of no groups do not say the size of their arrays
        @test_throws "The data have no groups" HDU(@NamedTuple{p::Float32, data::Matrix{Float32}}[])

        #  the data that have the size of the header are written, with the values that are set, and so is an undefined value of an array that
        #  has no axes
        hdu = records()
        hdu.data[2] = group(7.0f0, Float32[8 9], zeros(Float32, 2, 2))
        io = IOBuffer()
        write(io, hdu)
        @test read(seekstart(io), HDU; record = true).data[2] == hdu.data[2]
        original = IOBuffer()
        write(original, HDU(Random, [(a = Int16(1), data = Int16(5)), (a = Int16(2), data = Int16(6))], Card[Card("BLANK", 5)]); strict = false)
        scalar = read(seekstart(original), HDU; record = true)
        @test ismissing(scalar.data[1].data)
        again = IOBuffer()
        write(again, scalar)
        @test take!(again) == take!(original)
    end

    ####    Test the size of the HDU, which is the groups and the NAXISn of the header    ####

    @testset "size" begin
        #  the size is the number of groups and the axes of the array of a group, which is the size of the array of the data
        data = (a = Int16[1, 3], data = Int16[10 11 12; 20 21 22])
        @test size(HDU(Random, data)) == (2, 3) && size(HDU(Random, data)) == size(HDU(Random, data).data.data)
        data = (p = Float32[1, 2, 3, 4], data = reshape(Float32[1:96;], 4, 3, 2, 4))
        @test size(HDU(Random, data)) == (4, 3, 2, 4) && size(HDU(Random, data)) == size(HDU(Random, data).data.data)
        #  a group that has no axes has one value, and the size is the number of groups
        @test size(HDU(Random, (a = Int16[1, 3, 5], b = Int16[2, 4, 6]))) == (3,)
        #  the records have the same size
        records = [(a = Int16(1), data = Int16[10, 11, 12]), (a = Int16(3), data = Int16[20, 21, 22])]
        @test size(HDU(Random, records)) == (2, 3)
        #  the size of an HDU whose data are not read, which a file has, is known without reading them
        path = joinpath(mktempdir(), "size.fits")
        write(path, [HDU(Random, (a = Int16[1, 3], data = Int16[10 11 12; 20 21 22]))])
        lazy = fits(path)[1]
        @test getfield(lazy, :data) isa FITSFiles.LazyArray
        @test size(lazy) == (2, 3) && getfield(lazy, :data) isa FITSFiles.LazyArray
    end


    @testset "Blocks and slices of the groups" begin
        dir = mktempdir()
        newfile(name, hdus) = (path = joinpath(dir, name); write(path, hdus); path)
        G, shape = 37, (3, 5)
        data = reshape(Float32[1:G*prod(shape);], G, shape...)
        params = (UU = Float32[1:G;] .+ 1000, DATE = Float32[1:G;] .+ [2000 3000])
        path = newfile("groups.fits", [HDU(Random, (; params..., data))])
        #  the groups are read a block at a time, and the blocks that do not end where the groups do, one group and more than the groups give the
        #  values that were written, and the groups of one block, whose bytes are one of the sizes, are the same
        lazy = getfield(fits(path)[1], :data)
        L = 3 + prod(shape)
        for block in (1, 4L, 4L + 3, 4L * 6, 13L * 4, 36L * 4, 37L * 4, 1 << 20)
            io = open(path)
            seek(io, lazy.begpos)
            groups = FITSFiles.readgroups(io, Float32, 3, shape, G; block)
            close(io)
            @test groups[1] == [params.UU, params.DATE[:, 1], params.DATE[:, 2]] && groups[2] == data
            @test groups[2] isa Array{Float32, 3} && all(p -> p isa Vector{Float32}, groups[1])
        end
        #  and the file that has fewer bytes than the groups is an error
        short = IOBuffer(read(path)[1:lazy.begpos + 4 * L * G - 8])
        seek(short, lazy.begpos)
        @testthrows ArgumentError r"The data of the HDU is \d+ bytes, as its header says, but the file has only" FITSFiles.readgroups(short, Float32, 3, shape, G)
        #  and so is a stream whose size is not known, which ends before the groups do
        seek(short, lazy.begpos)
        @testthrows ArgumentError r"but the file has only fewer of them" FITSFiles.readgroups(IOContext(short), Float32, 3, shape, G)
        #  the groups that have no axes of the array, and the array of one element
        for (shape, array) in (((), Int16[1:G;]), ((1,), reshape(Int16[1:G;], G, 1)))
            io = IOBuffer()
            write(io, hton.(Int16[hcat(Int16[101:100+G;], Int16[1:G;])';]))
            seekstart(io)
            groups = FITSFiles.readgroups(io, Int16, 1, shape, G; block = 10)
            @test groups[1] == [Int16[101:100+G;]] && groups[2] == array && size(groups[2]) == (G, shape...)
        end
        #  the slices of a field that is mapped are the slices of the array that was written, with ranges, steps, reversed ranges and integers
        mapped = fits(path; access = :mapped)[1].data
        @test mapped.data isa FITSFiles.MappedField && mapped.data == data
        for I in ((:, :, :), (2:30, 2, :), (5, :, :), (:, 1, 4), (3, 2, 5), (37:-3:2, 1:2:3, 5:-2:1), (1:0, :, :), (:, 2:1, 1), (4:4, 3:3, 5:5),
            (:, 3, 1:5), (1:2:37, :, 2:3))
            @test mapped.data[I...] == data[I...] && typeof(mapped.data[I...]) == typeof(data[I...]) && size(mapped.data[I...]) == size(data[I...])
        end
        for I in ((:,), (5,), (3:2:35,), (37:-1:1,), (1:0,))
            @test mapped.UU[I...] == params.UU[I...] && typeof(mapped.UU[I...]) == typeof(params.UU[I...])
        end
        @test mapped.DATE isa FITSFiles.MappedColumns && mapped.DATE[:, 2] == params.DATE[:, 2] && mapped.DATE[7, 1] == params.DATE[7, 1]
        @test mapped.DATE == params.DATE && collect(mapped.DATE[2:5, :]) == params.DATE[2:5, :]
        #  the slices that have the offsets and the scales and the undefined values are those that the values have, one at a time
        cards = Card{<:Any}[Card("BLANK", -1), Card("BSCALE", 0.5), Card("BZERO", 3.0), Card("PSCAL1", 0.25), Card("PZERO1", 2.0)]
        ints = reshape(Int16[1:G*prod(shape);], G, shape...)
        ints[[2, 20, 37], 2, 3] .= -1
        ints[7, :, :] .= -1
        for (type, cards) in ((Int16, cards), (UInt16, Card{<:Any}[Card("PZERO1", 32768), Card("BZERO", 32768)]), (Int16, Card{<:Any}[]))
            values = type.(ints .+ (type == UInt16 ? 40000 : 0))
            path = newfile("scaled.fits", [HDU(Random, (UU = type.(1:G), data = values), cards)])
            for scale in (true, false)
                mapped = fits(path; access = :mapped, scale)[1].data
                eager = fits(path; scale)[1].data
                @test isequal(mapped.data, eager.data) && eltype(mapped.data) == eltype(eager.data) && isequal(mapped.UU, eager.UU)
                @test all(I -> isequal(mapped.data[I...], eager.data[I...]), ((2:30, 2, :), (5, :, :), (37:-3:2, 1:2:3, 5:-2:1), (:, 2, 3), (7, 1, 1)))
                @test isequal(mapped.data[:, 2, 3], [mapped.data[g, 2, 3] for g = 1:G])
                @test isequal(mapped.data[3:2:19, :, 1:2], [mapped.data[g, j, k] for g = 3:2:19, j = 1:3, k = 1:2])
            end
        end
        #  the parameters of the same name are the columns of a matrix, whose slices are those of the matrix that was written, of the type that it has
        for (type, cards) in ((Float32, Card{<:Any}[]), (Int16, Card{<:Any}[Card("PSCAL1", 0.5), Card("PZERO2", 7.0)]), (UInt16, Card{<:Any}[Card("PZERO1", 32768), Card("PZERO2", 32768), Card("PZERO3", 32768)]))
            values = type == UInt16 ? UInt16.(40000 .+ (1:G) .+ [0 1 2]) : type.((1:G) .+ [0 1 2])
            path = newfile("columns.fits", [HDU(Random, (UU = type.(1:G), DATE = values, data = type.(reshape(1:G*prod(shape), G, shape...))), cards)])
            mapped = fits(path; access = :mapped)[1].data
            eager = fits(path)[1].data
            @test mapped.DATE isa FITSFiles.MappedColumns && size(mapped.DATE) == (G, 3)
            for I in ((:, :), (:, 2), (7, :), (3, 2), (2:30, 2:3), (37:-3:2, 3:-2:1), (1:0, :), (:, 2:1), (5:5, 1:1), (:, 1:2), (4, 2:3), (1:2:G, 3))
                x, y = mapped.DATE[I...], eager.DATE[I...]
                @test x == y && typeof(x) == typeof(y) && size(x) == size(y)
            end
            @test collect(mapped.DATE) == eager.DATE && collect(mapped.DATE) isa Matrix{eltype(eager.DATE)} && copy(mapped.DATE) == eager.DATE
            @test Array(mapped.DATE) == eager.DATE
            @test_throws BoundsError mapped.DATE[1, 4]
            @test_throws BoundsError mapped.DATE[G + 1, 1]
            @test_throws BoundsError mapped.DATE[0:3, 1]
            @test_throws BoundsError mapped.DATE[:, 0:1]
        end
        #  and what is read is written as the file is
        path = newfile("groups.fits", [HDU(Random, (; params..., data))])
        @test read(newfile("again.fits", fits(path))) == read(path)
        @test read(newfile("mappedagain.fits", fits(path; access = :mapped))) == read(path)
    end

    @testset "Write the groups in blocks" begin
        dir = mktempdir()
        bytesof(hdus) = (io = IOBuffer(); write(io, hdus); take!(io))
        G, shape = 37, (3, 5)
        for T in (Float32, Float64, Int16, Int32, UInt8)
            data = reshape(T.(mod.(1:G*prod(shape), 100)), G, shape...)
            params = (UU = T.(1:G), DATE = T.(mod.((1:G) .+ [10 20], 100)))
            named = (; params..., data)
            path = joinpath(dir, "groups.fits")
            write(path, [HDU(Random, named)])
            #  the groups of every block size are the bytes of the groups, the parameters and then the array of each, which are in the file in order
            lazy = getfield(fits(path)[1], :data)
            expected = hton.(vcat(permutedims(hcat(params.UU, params.DATE)), permutedims(reshape(data, G, :))))
            L = 3 + prod(shape)
            for block in (1, sizeof(T) * L, sizeof(T) * L * 5 + 3, sizeof(T) * L * 36, sizeof(T) * L * 37, 1 << 20)
                io = IOBuffer()
                stores = FITSFiles.groupstores(named, lazy.fields, [1, 2, 2], fill(false, 4), lazy.format, true)
                FITSFiles.writegroups(io, named, lazy.fields, [1, 2, 2], lazy.format, stores, fill(false, 4), true; block)
                @test reinterpret(T, take!(io)) == vec(expected)
            end
            @test fits(path)[1].data.data == data && fits(path)[1].data.DATE == params.DATE && fits(path)[1].data.UU == params.UU
            #  and a file of the groups that are written a group at a time, which the records are, is the same file
            records = [(UU = params.UU[j], DATE = params.DATE[j:j, :], data = data[j, :, :]) for j = 1:G]
            @test bytesof([HDU(Random, records)]) == read(path)
            #  the records of every block size are written as the columns are
            io = IOBuffer()
            stores = FITSFiles.groupstores(records, lazy.fields, [1, 2, 2], fill(false, 4), lazy.format, true)
            FITSFiles.writegroups(io, records, lazy.fields, [1, 2, 2], lazy.format, stores, fill(false, 4), true; block = sizeof(T) * L * 5 + 3)
            @test reinterpret(T, take!(io)) == vec(expected)
        end
        #  and the records that are tuples are read as the values that they have
        tuples = [(Float32(j), Float32(2j), Float32[j, 1, 2]) for j = 1:5]
        path = joinpath(dir, "tuples.fits")
        write(path, [HDU(Random, tuples)])
        @test values(fits(path)[1].data) == (Float32[1:5;], Float32[2:2:10;], hcat(Float32[1:5;], ones(Float32, 5), fill(2f0, 5)))
        singles = [(a = Int16(j), b = Int16(2j), data = Int16(3j)) for j = 1:5]
        @test bytesof([HDU(Random, singles)]) == bytesof([HDU(Random, (a = Int16[1:5;], b = Int16[2:2:10;], data = Int16[3:3:15;]))])
        withmissing = [(p = Float32(j), data = Union{Missing, Float32}[j missing; 3 4]) for j = 1:5]
        @test bytesof([HDU(Random, withmissing)]) == bytesof([HDU(Random, [(p = Float32(j), data = Float32[j NaN; 3 4]) for j = 1:5])])
        #  and the records of the physical values of the offset convention are written as the stored values, and are read as they were
        offsets = [(p = UInt16(32768 + j), data = UInt16[32768 + j, 40000]) for j = 1:5]
        path = joinpath(dir, "offsets.fits")
        write(path, [HDU(Random, offsets, Card{<:Any}[Card("PZERO1", 32768), Card("BZERO", 32768)])])
        @test fits(path)[1].data.p == [record.p for record in offsets] && fits(path)[1].data.data == reduce(vcat, [record.data' for record in offsets])
        #  and the records of an array that does not say that they are records are written a group at a time, which is the same file
        typed = [(p = Float32(j), data = Float32[j, 2j]) for j = 1:5]
        @test bytesof([HDU(Random, Any[typed...])]) == bytesof([HDU(Random, typed)])
        #  a group whose array has other values than the others is an error, as it is for the records that are not written from the columns
        @testthrows ArgumentError r"The array of group 2 has the size \(2,\), but that of group 1 has" bytesof([HDU(Random,
            [(p = 1f0, data = Float32[1, 2, 3]), (p = 2f0, data = Float32[1, 2])])])
        #  the groups that need a conversion are not written from the columns, and are the same file as those that do not: the missing values of an array,
        #  and an array without axes
        data = Float32[1 2; 3 4]
        plain = bytesof([HDU(Random, (p = Float32[1, 2], data))])
        @testthrows ArgumentError r"The parameter p has the type Float64" bytesof([HDU(Random, (p = [1.0, 2.0], data))])
        @test bytesof([HDU(Random, (p = Float32[1, 2], data = Union{Missing, Float32}[1 2; 3 4]))]) == plain
        withnan = bytesof([HDU(Random, (p = Float32[1, 2], data = Union{Missing, Float32}[1 missing; 3 4]))])
        @test withnan == bytesof([HDU(Random, (p = Float32[1, 2], data = Float32[1 NaN; 3 4]))])
        single = bytesof([HDU(Random, (a = Int16[1, 3, 5], b = Int16[2, 4, 6]))])
        @test bytesof([HDU(Random, [(a = Int16(1), b = Int16(2)), (a = Int16(3), b = Int16(4)), (a = Int16(5), b = Int16(6))])]) == single
        #  a group that cannot be written is an error, as it is for the groups that are not written from the columns
        @testthrows ArgumentError r"missing values cannot be written without a BLANK or TNULLn keyword" bytesof([HDU(Random, (p = Int16[1, 2], data = Union{Missing, Int16}[1 2; 3 missing]))])
    end

    @testset "Read the scaled groups in blocks" begin
        dir = mktempdir()
        G = 41
        cards(pairs...) = Card{<:Any}[Card(key, value) for (key, value) in pairs]
        f32 = (UU = Float32[1:G;], DATE = Float32[1:G;] .+ 0.5f0, data = reshape(Float32[1:G*12;] ./ 7, G, 3, 4))
        i16 = (UU = Int16[1:G;], DATE = Int16[G:-1:1;], data = reshape(Int16[mod.(1:G*12, 500);] .- Int16(250), G, 3, 4))
        blanked = (; i16.UU, i16.DATE, data = replace(i16.data, 7 => Int16(-1)))
        u16 = (UU = UInt16[1:G;] .+ UInt16(40000), DATE = UInt16[G:-1:1;] .+ UInt16(40000), data = reshape(UInt16[mod.(1:G*12, 500);] .+ UInt16(40000), G, 3, 4))
        same = (UU = [Int16[1:G;] Int16[G:-1:1;]], data = reshape(Int16[mod.(1:G*6, 50);], G, 2, 3))
        scalar = (UU = Int16[1:G;], data = Int16[mod.(1:G, 9);])
        scenarios = [
            f32 => cards("PSCAL1" => 2.0, "PZERO1" => 1.0, "PSCAL2" => 0.5, "PZERO2" => 2450000.0),
            f32 => cards("BSCALE" => 2.0, "BZERO" => 3.0),
            i16 => cards("BSCALE" => 0.5, "BZERO" => 3.0),
            blanked => cards("BLANK" => -1),
            blanked => cards("BLANK" => -1, "BSCALE" => 0.5, "BZERO" => 3.0, "PSCAL1" => 0.25, "PZERO1" => 2.0),
            u16 => cards("PZERO1" => 32768, "PZERO2" => 32768, "BZERO" => 32768),
            same => cards("PSCAL2" => 0.5, "BLANK" => 3),
            scalar => cards("BLANK" => 3, "BSCALE" => 2.0, "PSCAL1" => 0.5),
            scalar => cards("BLANK" => 30)]
        for (j, (data, cs)) in enumerate(scenarios), scale in (true, false)
            path = joinpath(dir, "scenario$j.fits")
            write(path, [HDU(Random, data, cs)])
            lazy = getfield(fits(path)[1], :data)
            format, fields = lazy.format, lazy.fields
            P, shape, T = format.param, format.shape, format.type
            L = P + prod(shape)
            #  the values of each field are those that its stored values give, which are the numbers of the file, with its BLANK and its scale
            stored = reshape(ntoh.(reinterpret(T, read(path)[lazy.begpos + 1:lazy.begpos + sizeof(T) * L * G])), L, G)
            #  (the parameters of a name that are wide are Float64)
            decode(k, x) = (x = isnothing(fields[k].miss) ? x : FITSFiles.setmissing(x, fields[k].miss);
                scale ? (v = FITSFiles.physical(x, T, fields[k].scale, fields[k].zero); fields[k].wide ? Float64.(v) : v) : x)
            values = [decode(k, k <= P ? stored[k, :] : reshape(permutedims(stored[P + 1:end, :]), G, shape...)) for k in 1:P+1]
            names = unique(field.name for field in fields)
            ndxs = [findall(field -> field.name == name, fields) for name in names]
            columns = fits(path; scale)[1].data
            records = fits(path; scale, record = true)[1].data
            plain(x) = x isa FITSFiles.ScaledArray || x isa FITSFiles.ScaledRecords ? Base.parent(x) : x
            @test length(records) == G && keys(columns) == Tuple(Symbol.(names))
            for (name, ndx) in zip(names, ndxs)
                expected = length(ndx) > 1 ? reduce(hcat, values[ndx]) : only(values[ndx])
                column = plain(columns[Symbol(name)])
                @test isequal(column, expected) && typeof(column) == typeof(expected)
                for g in (1, 2, G ÷ 2, G)
                    one = length(ndx) > 1 ? reduce(hcat, [ndims(v) == 1 ? v[g] : copy(selectdim(v, 1, g)) for v in values[ndx]]) :
                        ndims(only(values[ndx])) == 1 ? only(values[ndx])[g] : copy(selectdim(only(values[ndx]), 1, g))
                    @test isequal(plain(records)[g][Symbol(name)], one) && typeof(plain(records)[g][Symbol(name)]) == typeof(one)
                end
            end
            #  and the groups are the same with the blocks that cut them
            decoders = [FITSFiles.fielddecoder(field, scale) for field in fields]
            for block in (1, 4L + 3, 2L * 5, 1 << 20)
                io = open(path); seek(io, lazy.begpos)
                groups = FITSFiles.readgroups(io, T, P, shape, G, decoders; block)
                close(io)
                @test all(isequal(groups[1][k], values[k]) && typeof(groups[1][k]) == typeof(values[k]) for k in 1:P)
                @test isequal(groups[2], values[end]) && typeof(groups[2]) == typeof(values[end])
                io = open(path); seek(io, lazy.begpos)
                blocked = FITSFiles.readrecords(io, T, P, shape, G, decoders, Val(Tuple(Symbol.(names))), Tuple(Tuple(Val(k) for k in ndx) for ndx in ndxs); block)
                close(io)
                @test isequal(blocked, plain(records)) && typeof(blocked) == typeof(plain(records))
            end
        end
        #  a file that has fewer bytes than the groups is an error for the records too, and records of no groups are none
        path = joinpath(dir, "scenario1.fits")
        lazy = getfield(fits(path)[1], :data)
        L = 2 + 12
        decoders = [FITSFiles.fielddecoder(field, true) for field in lazy.fields]
        ndxs = ((Val(1),), (Val(2),), (Val(3),))
        short = IOBuffer(read(path)[1:lazy.begpos + 4 * L * G - 8])
        seek(short, lazy.begpos)
        @testthrows ArgumentError r"The data of the HDU is \d+ bytes, as its header says, but the file has only" FITSFiles.readrecords(short, Float32, 2, (3, 4), G, decoders, Val((:UU, :DATE, :data)), ndxs)
        seek(short, lazy.begpos)
        @testthrows ArgumentError r"but the file has only fewer of them" FITSFiles.readrecords(IOContext(short), Float32, 2, (3, 4), G, decoders, Val((:UU, :DATE, :data)), ndxs)
        @test isempty(FITSFiles.readrecords(IOBuffer(), Float32, 2, (3, 4), 0, decoders, Val((:UU, :DATE, :data)), ndxs))
    end

    @testset "Write the scaled groups in blocks" begin
        dir = mktempdir()
        bytesof(hdus; kwds...) = (io = IOBuffer(); write(io, hdus; kwds...); take!(io))
        cards(pairs...) = Card{<:Any}[Card(key, value) for (key, value) in pairs]
        G = 41
        f32 = (UU = Float32[1:G;], DATE = Float32[1:G;] .+ 0.5f0, data = reshape(Float32[1:G*12;] ./ 7, G, 3, 4))
        i16 = (UU = Int16[1:G;], DATE = Int16[G:-1:1;], data = reshape(Int16[mod.(1:G*12, 500);] .- Int16(250), G, 3, 4))
        blanked = (; i16.UU, i16.DATE, data = replace(i16.data, 7 => Int16(-1)))
        u16 = (UU = UInt16[1:G;] .+ UInt16(40000), DATE = UInt16[G:-1:1;] .+ UInt16(40000), data = reshape(UInt16[mod.(1:G*12, 500);] .+ UInt16(40000), G, 3, 4))
        i32 = (UU = Int32[1:G;], DATE = Int32[G:-1:1;], data = reshape(Int32[mod.(1:G*12, 500);] .- Int32(250), G, 3, 4))
        matrix = (UU = Float32[1:G;], DATE = Float32[1:G;] .+ [0.25f0 0.5f0], data = reshape(Float32[1:G*6;] ./ 3, G, 6))
        scenarios = [
            f32 => cards("PSCAL1" => 2.0, "PZERO1" => 1.0, "PSCAL2" => 0.5, "PZERO2" => 2450000.0),
            f32 => cards("PSCAL1" => 2.0, "PZERO1" => 1.0, "BSCALE" => 2.0, "BZERO" => 3.0),
            f32 => cards("BSCALE" => 2.0, "BZERO" => 3.0),
            i16 => cards("BSCALE" => 0.5, "BZERO" => 3.0),
            blanked => cards("BLANK" => -1),
            blanked => cards("BLANK" => -1, "BSCALE" => 0.5, "BZERO" => 3.0, "PSCAL1" => 0.25, "PZERO1" => 2.0),
            u16 => cards("PZERO1" => 32768, "PZERO2" => 32768, "BZERO" => 32768),
            u16 => cards("PZERO1" => 32768, "PZERO2" => 32768, "BZERO" => 32768, "BLANK" => 32767),
            i32 => cards("BSCALE" => 0.5, "BZERO" => 3.0, "PSCAL1" => 2.0),
            matrix => cards("PSCAL2" => 2.0, "PZERO2" => 1.0, "PSCAL3" => 0.5, "BSCALE" => 3.0)]
        for (j, (data, cs)) in enumerate(scenarios)
            path = joinpath(dir, "scenario$j.fits")
            write(path, [HDU(Random, data, cs)])
            for scale in (true, false), record in (false, true)
                #  the groups that are read, and are written again, are the file that they are written a group at a time
                read1 = fits(path; scale, record)[1]
                hdu = HDU{Random}(getfield(read1, :cards), read1.data)
                @test bytesof([hdu]) == bytesof([hdu]; blocks = false)
            end
            #  and with blocks that cut the groups
            lazy = getfield(fits(path)[1], :data)
            hdu = fits(path)[1]
            fields, format = lazy.fields, lazy.format
            names = unique(field.name for field in fields[1:format.param])
            positions = [findfirst(==(field.name), names) for field in fields[1:format.param]]
            scaled = [FITSFiles.scaledfields(hdu.data, fields, positions)[k] !== nothing for k = 1:length(fields)]
            stores = FITSFiles.groupstores(hdu.data, fields, positions, scaled, format, true)
            @test stores !== nothing
            slow = IOBuffer()
            FITSFiles.writegroups!(slow, hdu.data, fields, positions, format, scaled, true, 1:format.group)
            L = format.param + prod(format.shape)
            for block in (1, sizeof(format.type) * L * 5 + 3, sizeof(format.type) * L * 40)
                fast = IOBuffer()
                FITSFiles.writegroups(fast, hdu.data, fields, positions, format, stores, scaled, true; block)
                @test take!(fast) == copy(slow.data[1:slow.size])
            end
        end
        #  a value that cannot be stored is the error of its group, and the groups before it are written, as they are for the groups that are written a group at a time
        write(joinpath(dir, "blanked.fits"), [HDU(Random, blanked, cards("BLANK" => -1, "BSCALE" => 0.5, "BZERO" => 3.0, "PSCAL1" => 0.25, "PZERO1" => 2.0))])
        function modified(change)
            read1 = fits(joinpath(dir, "blanked.fits"))[1]
            data = map(copy, read1.data)
            change(data)
            HDU{Random}(getfield(read1, :cards), data)
        end
        for (change, message) in ((d -> d.data[5, 2, 1] = 1f9, r"The array data of group 5: The value 1.0e9 is not in the range of the Int16 data"),
            (d -> d.data[9, 1, 1] = 0.123f0, r"The array data of group 9: The value 0.123 cannot be stored as Int16 data"),
            (d -> d.data[11, 1, 2] = 2.5f0, r"The array data of group 11: The value 2.5 is stored as -1, which is the undefined value"),
            (d -> d.UU[17] = 1f9, r"The parameter UU of group 17: The value 1.0e9 is not in the range"),
            (d -> d.UU[19] = 0.1f0, r"The parameter UU of group 19: The value 0.1 cannot be stored"),
            (d -> d.UU[21] = NaN32, r"The parameter UU of group 21: NaN cannot be written as integer data"),
            (d -> (d.UU[30] = 1f9; d.data[2, 1, 1] = 1f9), r"The array data of group 2: The value 1.0e9"))
            hdu = modified(change)
            @testthrows ArgumentError message bytesof([hdu])
            @testthrows ArgumentError message bytesof([hdu]; blocks = false)
        end
        #  and with strict = false the value is stored, as it is for the groups that are written a group at a time
        hdu = modified(d -> d.data[9, 1, 1] = 0.123f0)
        @test bytesof([hdu]; strict = false) == bytesof([hdu]; strict = false, blocks = false)
        #  the undefined values of the array are written as BLANK, or NaN, whatever the way they are written
        hdu = modified(d -> d.data[15, 1, 1] = missing)
        @test bytesof([hdu]) == bytesof([hdu]; blocks = false)
        #  an undefined value, `missing`, with no BLANK is an error, as it is for the groups that are written a group at a time
        plain = HDU(Random, (p = Int16[1, 2], data = Union{Missing, Int16}[1 2; 3 missing]))
        @testthrows ArgumentError r"missing values cannot be written without a BLANK or TNULLn keyword" bytesof([plain])
        @testthrows ArgumentError r"missing values cannot be written without a BLANK or TNULLn keyword" bytesof([plain]; blocks = false)
    end

end
