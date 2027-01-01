####    Conforming HDU functions

struct Conform <: AbstractHDU end

#  A Conform HDU is the type of the data and the header that no other type is, so it is the last to be tried. Its header begins with
#  SIMPLE = F, or has an XTENSION that no other type has.
detectpriority(::Type{Conform}) = -1
fromdata(::Type{Conform}, data) = true
frommandatory(::Type{Conform}, mankeys) = haskey(mankeys, "XTENSION") || get(mankeys, "SIMPLE", nothing) === false
registerhdu!(Conform)

#  The mandatory and reserved keywords of the HDU (see `getreservedkeys`)
union!(MANDATORYKEYS, ["SIMPLE", "XTENSION", "PCOUNT", "GCOUNT"])
#  The bytes of the data of an extension of an unknown type are kept, since their fill need not be the zeros that are written
buffered(::Type{Conform}) = true

union!(RESERVEDKEYS, ["INHERIT", "EXTEND", "BLOCKED", "BSCALE", "BZERO", "BUNIT", "BLANK", "DATAMAX", "DATAMIN"])

"""
    ConformField()

Conforming array element descriptor
"""
struct ConformField <: AbstractField
end

#  The data of a Conform HDU are the values of BITPIX, which are not scaled, since the standard does not
#  describe their use. The data are an array of the shape of the NAXISn keywords, or a vector if the HDU has a
#  heap or groups (PCOUNT and GCOUNT), so that the number of values is not the product of the NAXISn, or has no
#  axes (NAXIS = 0), so that PCOUNT counts the values, e.g., the bytes of the file of a FOREIGN extension.
datashape(format::DataFormat) = !isempty(format.shape) && format.leng == prod(format.shape) ? format.shape : (format.leng,)

Base.read(io::IO, ::Type{Conform}, format::DataFormat, fields::ConformField; kwds...) =
    reshape(readarray(io, format.type, (format.leng,)), datashape(format))

verifydata(::Type{Conform}, data::Union{Missing, AbstractArray}, format::DataFormat, fields) = verifylength(data, format)

function Base.write(io::IO, ::Type{Conform}, data::Missing, format::DataFormat,
    fields::ConformField; kwds...)
end

function Base.write(io::IO, ::Type{Conform}, data::AbstractArray, format::DataFormat,
    fields::ConformField; kwds...)

    if format.leng > 0
        Base.write(io, hton.(reshape(data, :)))
        padblock(io, format)
    end
end

function verify!(standard::Standard, ::Type{Conform}, cards::Cards, mankeys::AbstractDict, reskeys::AbstractDict)
    #  An IMAGE extension with another PCOUNT or GCOUNT is read as a Conform HDU (see `imagecounts`)
    isequal(xtensionvalue(mankeys), "IMAGE") && !imagecounts(mankeys) && @problem "XTENSION is IMAGE, but PCOUNT is " *
        "$(repr(get(mankeys, "PCOUNT", 0))) and GCOUNT is $(repr(get(mankeys, "GCOUNT", 1))), and an IMAGE extension has PCOUNT 0 and " *
        "GCOUNT 1 (Sect. 7.1.1). It is read as a Conform HDU, and its data are not scaled."
    #  A Conform HDU with SIMPLE is the primary HDU of a file that does not conform to the Standard
    get(mankeys, "SIMPLE", true) === false && @problem "SIMPLE is F, so the file does not conform to the " *
        "Standard (Sect. 4.4.1.1). The primary HDU is read as a Conform HDU, and its data are not scaled."
    cards = invoke(verify!, Tuple{Standard, Type{<:AbstractHDU}, Cards, AbstractDict, AbstractDict}, standard, Conform, cards,
        mankeys, reskeys)
    verifyarray(Conform, mankeys, reskeys)
    haskey(mankeys, "XTENSION") && verifyextension(cards)
    cards
end

function verify!(::Type{Conform}, cards::Cards, format::DataFormat,
    mankeys::AbstractDict)

    verifyshape!(cards, mankeys, format)
    verifycounts!(cards, mankeys, format)
end

FieldFormat(::Type{Conform}, format::DataFormat, reskeys::AbstractDict, data::Union{Missing, AbstractArray}) =
    ConformField()

function createcards!(::Type{Conform}, format::DataFormat,
    fields::ConformField, cards::Cards; kwds...)

    #  A conforming extension, whose cards have its XTENSION, begins with XTENSION, BITPIX, NAXIS, the NAXISn, PCOUNT, and GCOUNT
    #  (Sect. 4.4.1.2), and has no SIMPLE
    #  A header of a Conform HDU has SIMPLE = F or an XTENSION, which is how it is told from the other types when it is read, so a header with
    #  neither is a header of a Primary HDU (SIMPLE = T) that reads back as one
    haskey(cards, "XTENSION") || get(cards, "SIMPLE", true) === false || throw(ArgumentError("The cards of a Conform HDU have SIMPLE = F, or an " *
        "XTENSION that is not one of the Standard, since a header with neither is read as another type of HDU."))
    haskey(cards, "XTENSION") || return arrangecards!(cards, ["SIMPLE" => cards["SIMPLE"]; shapekeys(Conform, format)])
    arrangecards!(cards, ["XTENSION" => cards["XTENSION"]; shapekeys(Conform, format); "PCOUNT" => format.param; "GCOUNT" => format.group])
end

function createdata(::Type{Conform}, format::DataFormat, fields::ConformField;
    kwds...)
    #  The values that the header counts are written, so they include those of a heap, of groups, and of PCOUNT when there are no axes
    format.leng > 0 ? zeros(format.type, datashape(format)) : emptydata(Conform, format, fields; kwds...)
end

#  The data of an array that has an axis of length 0, which has no data blocks, are an empty array of the axes, and the data of an
#  array that has no axes, or has no groups (GCOUNT of 0), are missing
emptydata(::Type{Conform}, format::DataFormat, fields::ConformField; kwds...) =
    length(format.shape) > 0 && prod(format.shape) == 0 ? read(IOBuffer(UInt8[]), Conform, format, fields; kwds...) : missing

#  A conforming extension, and the primary HDU of a file that does not conform to the Standard (SIMPLE = F)
mandatory(::Type{Conform}, mankeys::AbstractDict) = haskey(mankeys, "XTENSION") ?
    (header = "an extension", section = "Sect. 4.4.1.2", ordered = ("XTENSION", "BITPIX", "NAXIS", "NAXISn", "PCOUNT" => 0, "GCOUNT" => 1),
        others = (), sequence = ()) :
    (header = "the primary header", section = "Sect. 4.4.1.1", ordered = ("SIMPLE", "BITPIX", "NAXIS", "NAXISn"), others = (), sequence = ())

#  A conforming HDU that is made of cards without them has no axes
assumed(::Type{Conform}) = ("BITPIX" => 32, "NAXIS" => 0)

#  EXTEND and BLOCKED are keywords of the primary header only (Sects. 4.4.2.1 and 7.1.2)
function verifyextension(cards::Cards)
	for key in ("EXTEND", "BLOCKED")
		haskey(cards, key) && @problem "$key must not appear in an extension header (Sect. 4.4.2.1). It is read as it is."
	end
end

#  The keywords of an array, which the HDU verifies: BITPIX is one of the values of Table 8, NAXIS is from 0 to 999 and each
#  NAXISn is a non-negative integer (Sects. 4.4.1.1), and the keywords that describe the array (Sect. 4.4.2.5): BLANK is an
#  integer and only for integer data, BSCALE and BZERO are numbers, DATAMIN and DATAMAX are floating-point numbers, and BUNIT is a
#  units string.
function verifyarray(::Type{Conform}, mankeys::AbstractDict, reskeys::AbstractDict)
    verifybitpix(mankeys)
    verifyvalue(mankeys, "NAXIS", 0:MAXAXES, "an integer from 0 to $MAXAXES")
    verifyaxes(mankeys)
    #  The size of the data of an extension cannot be determined from a negative PCOUNT or GCOUNT (Eq. 2)
    verifyvalue(mankeys, "PCOUNT", 0:typemax(Int), "non-negative")
    verifyvalue(mankeys, "GCOUNT", 0:typemax(Int), "non-negative")
    verifysize(Conform, mankeys)
    verifyblank(mankeys, reskeys)
end

verifycards!(::Type{Conform}, cards::Cards, mankeys::AbstractDict, reskeys::AbstractDict, format::DataFormat) =
    verifycardkeys(Conform, cards, mankeys, reskeys, format)

const CONFORMTYPES = merge(COMMONTYPES, ARRAYTYPES, Dict{String, Tuple}("INHERIT" => LOGICAL))
keywords(::Type{Conform}) = CONFORMTYPES

#  The size of the data array, |BITPIX|/8 × NAXIS1 × ... × NAXISm bytes, is at most the largest integer, so
#  that the array can be read and indexed (Eq. 1 of the standard).
function verifysize(::Type{Conform}, mankeys::AbstractDict)
    N, bits = get(mankeys, "NAXIS", 0), get(mankeys, "BITPIX", 0)
    N < 1 && return
    sizes = [BigInt(mankeys["NAXIS$j"]) for j = 1:N]
    nbytes = abs(bits) ÷ 8 * prod(sizes)
    nbytes > typemax(Int) && throw(ArgumentError("The data array is too large: " *
        "$(abs(bits) ÷ 8) bytes × $(join(sizes, " × ")) values is more than $(typemax(Int)) bytes."))
end

"""
	Base.size(hdu::HDU{Conform})

The dimensions of the data array of a conforming HDU, which are the NAXISn of its header, so that the size of an HDU whose data are
not read yet (see [`fits`](@ref)) is known without reading them. An HDU that has no axes has no dimensions, `()`. The data of an HDU that
has a heap or groups (PCOUNT and GCOUNT), or has no axes and a PCOUNT, are a vector, which does not have the size of the NAXISn.
"""
Base.size(hdu::HDU{Conform}) = datasize(getfield(hdu, :cards))

#  The data array of a conforming HDU that is read from a file, memory-mapped (see `mapdata`), whose values are the values of the file, which are
#  not scaled, as the array that is read is, and has the same shape (see `datashape`).
mappable(::Type{Conform}) = true
function mapdata(::Type{Conform}, data::LazyArray)
	MappedArray(mappedvalues(data), datashape(data.format), identity; value = identity, source = data)
end

#  The data format of the array from the mandatory keywords
function DataFormat(::Type{Conform}, data::Missing, mankeys::Dict{S, V}) where
    {S<:AbstractString, V<:ValueType}

    type  = BITS2TYPE[get(mankeys, "BITPIX", 32)]
    shape = datasize(mankeys, 1)
    param = get(mankeys, "PCOUNT", 0)
    group = get(mankeys, "GCOUNT", 1)
    #  The values are GCOUNT × (PCOUNT + NAXIS1 × ... × NAXISm) (Eq. 2 of the standard), where an HDU with no axes has no array, so
    #  that its values are those that PCOUNT counts, e.g., of a FOREIGN extension
    leng  = group * (param + (get(mankeys, "NAXIS", 0) > 0 ? prod(shape) : 0))
    #  (THEAP is a keyword of a binary table, so one that is not an integer is not used)
    theap = get(mankeys, "THEAP", 0)
    heap  = param > 0 && isint(theap) ? theap : 0
    DataFormat(type, leng, shape, param, group, heap)
end

#  The data format of an array, which keeps the shape, PCOUNT, and GCOUNT of the header if the array has the shape of its data, e.g., the vector of
#  a heap, and otherwise is that of the array
function DataFormat(::Type{Conform}, data::AbstractArray, mankeys::Dict{S, V}) where
    {S<:AbstractString, V<:ValueType}

    type = eltype(data)
    haskey(TYPE2BITS, type) || throw(ArgumentError("The data of a Conform HDU are of a type of BITPIX (Table 8), but they are of the type $type."))
    if haskey(mankeys, "NAXIS")
        format = DataFormat(Conform, missing, mankeys)
        size(data) == datashape(format) && return DataFormat(type, format.leng, format.shape, format.param, format.group, format.heap)
    end
    DataFormat(type, length(data), size(data), 0, 1, 0)
end

#  The keywords BITPIX and NAXIS, and NAXISn of the shape of the data of a Conform HDU
function shapekeys(::Type{Conform}, format::DataFormat)
    required = Pair{String, Any}["BITPIX" => TYPE2BITS[format.type], "NAXIS" => length(format.shape)]
    for (j, n) in enumerate(format.shape) push!(required, "NAXIS$j" => n) end
    required
end
