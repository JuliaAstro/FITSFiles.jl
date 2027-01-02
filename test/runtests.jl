using FITSFiles
using FITSFiles: Primary, Conform, Random, Image, Table, Bintable, ZImage, ZTable, IUEImage, A3DTable, Foreign, Dump
using Test
using Unitful, UnitfulAngles, UnitfulAstro
using DynamicQuantities: DynamicQuantities
const DQ = DynamicQuantities

showfields(card) = (card.key, card.value, card.comment, repr(card))

io = IOBuffer()

#  The test that an expression throws an exception of a type whose message has a pattern, which is `@test_throws type pattern expression`
#  from Julia 1.13, but the tests are run from Julia 1.10
macro testthrows(type, pattern, expression)
    check = :(exception isa $(esc(type)) && occursin($(esc(pattern)), sprint(showerror, exception)))
    quote
        exception = try
            $(esc(expression))
            nothing
        catch caught
            caught
        end
        $(Expr(:macrocall, Symbol("@test"), __source__, check))
    end
end

include("card_tests.jl")
include("header_tests.jl")
include("units_tests.jl")
include("dynamicquantities_tests.jl")
include("format_tests.jl")
include("hdu_tests.jl")
include("typeofhdu_tests.jl")
include("primary_hdu_tests.jl")
include("random_hdu_tests.jl")
include("image_hdu_tests.jl")
include("table_hdu_tests.jl")
include("bintable_hdu_tests.jl")
include("display_tests.jl")
include("fits_tests.jl")
include("mapped_tests.jl")
include("wcs_tests.jl")
include("world_tests.jl")
include("checksum_tests.jl")
include("compression_tests.jl")
include("wholefile_tests.jl")
include("zimage_tests.jl")
include("ztable_tests.jl")
include("standard_tests.jl")
include("mandatory_tests.jl")
include("reject_tests.jl")
