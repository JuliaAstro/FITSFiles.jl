####    The standard that is followed (the keyword `standard`)

#  Where the files of cfitsio differ from the text of the FITS Standard 4.0, the keyword `standard` says which of them is followed: cfitsio (`:cfitsio`), or the text (`:fitsv4`). The header of a
#  compressed HDU that is written records it in the keyword STANDARD, which the files of others do not have. A type of HDU that differs defines its methods for the types of `Standard`.
#  The standard says too which units are known: with cfitsio, which takes any string, those of AIPS are registered (see `AIPSUNITS`).
#  (the types are in card/types.jl, since the cards dispatch on them too)

#  The standards, and that of an HDU if none is given and none is recorded
const STANDARDS = (:cfitsio, :fitsv4)
const STANDARD = :cfitsio
#  The keyword of the header that records the standard, and its comment
const STANDARDKEY = "STANDARD"
const STANDARDCOMMENT = "standard that the compression follows"

#  The standard that a value of the keyword `standard` names. That of :lenient is only of a card: for `fits` and `read` it is no standard,
#  but a read that logs no warnings
function Standard(name::Symbol; lenient::Bool = false)
    haskey(SYNTAXES, name) || throw(ArgumentError("The keyword standard is " *
        "$(lenient ? ":fitsv4, :cfitsio, or :lenient" : ":cfitsio or :fitsv4"), but it is $(repr(name))."))
    lenient || name !== LENIENT || throw(ArgumentError("standard = :lenient is a keyword of `fits` and `read`. An HDU is made and " *
        "written with :cfitsio or :fitsv4."))
    SYNTAXES[name]
end

Base.Symbol(::CFITSio) = :cfitsio
Base.Symbol(::FITSv4) = :fitsv4
Base.Symbol(::Lenient) = :lenient

#  The standard that a value of the keyword STANDARD names, or nothing if it is not one of them, as a keyword of another meaning is not
function named(value::AbstractString)
    name = Symbol(lowercase(strip(value)))
    name in STANDARDS ? name : nothing
end
named(value) = nothing

#  Whether the card records the standard
isstandard(card) = card.key == STANDARDKEY && !isnothing(named(card.value))

#  The standard that is followed while the cards of a header are read and verified and a WCS is made, for the functions that differ with it but whose arguments do not have it,
#  e.g., `parseunit` and `isunits`, which is `STANDARD` if none is followed, as for a card that is made on its own
const FOLLOWED = :fitsfiles_standard
follow(f, standard::Standard, args...) = task_local_storage(() -> f(args...), FOLLOWED, standard)
governing() = get(task_local_storage(), FOLLOWED, Standard(STANDARD))

#  `standard = :lenient`, of `fits` and `read`, is not a standard: a file is read as it is if `standard` is not given, and no warnings are logged. The warnings that are asked for,
#  those of `checksum = true`, are logged where they would be (`heed`)
const HEEDED = :fitsfiles_heeded
silence(f) = task_local_storage(() -> Logging.with_logger(f, Logging.NullLogger()), HEEDED, Logging.current_logger())
silenced() = haskey(task_local_storage(), HEEDED)
#  Whether what cfitsio has and the standard does not is read: with :cfitsio, and, whatever the header records, with :lenient
accepting(::CFITSio) = true
accepting(::FITSv4) = silenced()
heed(f) = Logging.with_logger(f, get(Logging.current_logger, task_local_storage(), HEEDED))

#  The standard of the HDU that is made of the data of another, e.g., a restored image, which is that of the other, unless it is the default, where the cards say
inherited(::CFITSio) = nothing
inherited(::FITSv4) = :fitsv4

#  The units that AIPS writes, which are not units strings of the FITS Standard, but which its files, e.g., UVFITS (AIPS Memo 117) and FITS-IDI (the headers of
#  Appendix A of AIPS Memo 114), have in BUNIT and TUNITn. They are registered for cfitsio as whole units strings, with the units strings of the Standard that they are,
#  or nothing for those that are none, which are only taken in BUNIT and TUNITn
const AIPSUNITS = Dict{String, Union{String, Nothing}}("JY" => "Jy", "UNCALIB" => nothing, "SECONDS" => "s", "DAYS" => "d", "SEC/SEC" => "s/s",
    "HZ" => "Hz", "HZ/SEC" => "Hz/s", "DEGREES" => "deg", "DEG/DAY" => "deg/d", "M/SEC" => "m/s", "METERS" => "m", "METERS/SEC" => "m/s", "CM" => "cm",
    "ARCSEC" => "arcsec", "TURNS" => nothing, "CENTIGRADE" => nothing, "MILLIBARS" => "10**2 Pa", "Kelvin/Jy" => "K/Jy", "RAD/METER**2" => "rad/m**2")
const NOUNITS = Dict{String, Union{String, Nothing}}()

#  The units that are registered for a standard
aipsunits(::Standard) = NOUNITS
aipsunits(::CFITSio) = AIPSUNITS
