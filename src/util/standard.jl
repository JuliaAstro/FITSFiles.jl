####    The standard that a compressed HDU follows (the keyword `standard`)

#  Where the files of cfitsio differ from the text of the FITS Standard 4.0, the keyword `standard` says which of them is followed: cfitsio (`:cfitsio`), or the text (`:fitsv4`). The header of a
#  compressed HDU that is written records it in the keyword STANDARD, which the files of others do not have. A type of HDU that differs defines its methods for the types of `Standard`.
abstract type Standard end
struct Cfitsio <: Standard end
struct FITSv4 <: Standard end

#  The standards, and that of an HDU if none is given and none is recorded
const STANDARDS = (:cfitsio, :fitsv4)
const STANDARD = :cfitsio
#  The keyword of the header that records the standard, and its comment
const STANDARDKEY = "STANDARD"
const STANDARDCOMMENT = "standard that the compression follows"

Standard(name::Symbol) = Standard(Val(name))
Standard(::Val{:cfitsio}) = Cfitsio()
Standard(::Val{:fitsv4}) = FITSv4()
Standard(::Val{name}) where name = throw(ArgumentError("The keyword standard is :cfitsio or :fitsv4, but it is $(repr(name))."))

Base.Symbol(::Cfitsio) = :cfitsio
Base.Symbol(::FITSv4) = :fitsv4

#  The standard that a value of the keyword STANDARD names, or nothing if it is not one of them, as a keyword of another meaning is not
function named(value::AbstractString)
    name = Symbol(lowercase(strip(value)))
    name in STANDARDS ? name : nothing
end
named(value) = nothing

#  Whether the card records the standard
isstandard(card) = card.key == STANDARDKEY && !isnothing(named(card.value))
