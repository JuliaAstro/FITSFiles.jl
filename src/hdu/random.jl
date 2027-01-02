####    Random HDU functions

"""
	Random header-data unit (HDU)

A Random HDU consists of a vector of cards and optionally a vector of records
containing a list of parameters followed by a multidimensional array. The
Random HDU is the first HDU in a vector of HDUs.

The data are a named tuple of arrays, or, with `record = true`, a vector of named tuples, one for each group. The
parameters are named by their PTYPEn keywords (or `param1`, `param2`, ... if there are none) and the array of a group is
named `data`, so a parameter whose PTYPEn is `data` is named `param<n>` (see the warning). The groups are along the first
axis of the array. Parameters that have the same name are the columns of one array, whose sum along its columns is the
value of the parameter (Sect. 6.1.2 of the standard), so that the parameters are written as they were read, and
`sum(data.DATE; dims = 2)` (`sum(record.DATE)` in a record) is the value of the parameter `DATE`. The data
are written by position, so the names of the data do not have to be the names of the header.

In the file, the parameters and the array have the same type, which is the type of BITPIX (Sect. 6.3). The data are read with
PSCALn and PZEROn applied to the parameters and BSCALE and BZERO to the array, unless `scale = false` is given, and the
values that are not of the type of BITPIX are written as the stored values (see [`Base.write(io::IO, hdu::HDU)`](@ref)).
A parameter with the PSCALn of 1 and the PZEROn of the offsets of Table 11 (Sect. 5.2.5, which Sect. 6.3 gives to
the parameters), and the array with the BSCALE of 1 and the BZERO of the offsets, are the unsigned integers or the signed
bytes: `UInt16`, `UInt32`, `UInt64`, or `Int8`, for the values of 16-, 32-, or 64-bit integers, or bytes. Data of those
types have the PZEROn and BZERO keywords of the offsets when the HDU is made.

A sum of `Float32` values, or of a `Float32` and a large PZEROn, loses precision, e.g., the time of day of a date. So the values of a
parameter of `Float32` groups (`BITPIX = -32`) are `Float64` if its PZEROn is not 0, or if it has the name of another parameter, whether the
date is split into a PZEROn and the stored value, or into two parameters (Sect. 6.1.2). A parameter of integer groups that has the name of
another, one of which has floating-point physical values, is a `Float64` too. The array is not widened. `HDU(Random, data)` takes such
`Float64` parameters beside a `Float32` array.

A header with an NAXIS of 1 has no axes in the array of a group, and so one value in each group (Eq. 6 of the standard), which is
a vector of the groups in the data, and a number in a record. Data of a vector are a table by default, so make them with `HDU(Random, data)`.

The elements of the array of integers that are the stored value of BLANK are `missing` (Sect. 4.4.2.5), with and without
`scale = false`, and are written as BLANK. The parameters do not have undefined values.
"""
struct Random <: AbstractHDU end
layout(::Type{Random}) = :random

#  The scale and the zero of the `j`th column of the array, which are those of the array if they are numbers
scaleof(array::ScaledArray, j::Integer = 1) = array.scale isa AbstractVector ? array.scale[j] : array.scale
zeroof(array::ScaledArray, j::Integer = 1) = array.zero isa AbstractVector ? array.zero[j] : array.zero

"""
	ScaledRecords(records, scales, zeros)

The records of random groups (`record = true`) whose values are the physical values of floating-point stored values (see
[`ScaledArray`](@ref)): the parameters and the array of each record, which have the type of the stored values, and are written as the
stored values. The vectors `scales` and `zeros` have the PSCALn and PZEROn of the parameters, and the BSCALE and BZERO of the array,
in order. The records are the values of `parent`.
"""
struct ScaledRecords{R, V<:AbstractVector{R}, S<:AbstractVector, Z<:AbstractVector} <: AbstractVector{R}
	parent::V
	scales::S
	zeros::Z
end

Base.parent(records::ScaledRecords) = records.parent
Base.size(records::ScaledRecords) = size(records.parent)
Base.IndexStyle(::Type{<:ScaledRecords}) = IndexLinear()
Base.getindex(records::ScaledRecords, i::Int) = records.parent[i]
Base.setindex!(records::ScaledRecords, value, i::Int) = (records.parent[i] = value; records)
Base.copy(records::ScaledRecords) = ScaledRecords(copy(records.parent), records.scales, records.zeros)

#  Random groups are tried before the Primary HDU and the Bintable HDU, whose data and header they also fit. The data are records
#  whose last element, the data of a group, is an array of 2 or more dimensions, and the header has GROUPS = T and NAXIS1 = 0.
detectpriority(::Type{Random}) = 1
function fromdata(::Type{Random}, data)
    isrecords(data) && isempty(data) && return isgrouptype(eltype(data))
    record = firstrecord(data)
    record !== nothing && !isempty(record) && record[end] isa AbstractArray && ndims(record[end]) >= 2
end
#  Is the type R, of records of which there are none, that of groups, whose last value is an array of 2 or more dimensions?
function isgrouptype(R::Type)
    R isa DataType && R <: Union{Tuple, NamedTuple} && !(R <: Tuple && Base.isvatuple(R)) && fieldcount(R) > 0 || return false
    array = fieldtype(R, fieldcount(R))
    array isa DataType && array <: AbstractArray && ndims(array) >= 2
end
function frommandatory(::Type{Random}, mankeys)
    !haskey(mankeys, "XTENSION") && get(mankeys, "SIMPLE", nothing) === true &&
        get(mankeys, "GROUPS", false) === true && isequal(get(mankeys, "NAXIS1", nothing), 0)
end
registerhdu!(Random)

#  The mandatory and reserved keywords of the HDU (see `getreservedkeys`)
union!(MANDATORYKEYS, ["SIMPLE", "GROUPS", "PCOUNT", "GCOUNT"])
union!(RESERVEDKEYS, ["PTYPE", "PSCAL", "PZERO", "EXTEND", "BLOCKED", "BSCALE", "BZERO", "BUNIT", "BLANK", "DATAMAX",
    "DATAMIN"])

"""
    RandomField(name, index, type, slice, leng, shape, zero, scale, miss, wide)

Random array element descriptor. `miss` is the value of BLANK, the stored value of an undefined element, for the array
of a group (Sect. 4.4.2.5), and is nothing for a parameter and for an array without a BLANK. `wide` is true for a parameter
whose values are `Float64` because it shares its name with another (see `widenshared!`).
"""
struct RandomField <: AbstractField
    "The name of the field"
    name::String
    "The index of the field for common name fields"
    index::Int
    "The type of the field"
    type::Type
    "The slice of the field bytes from start of record"
    slice::UnitRange{Int}
    "The number of elements in the field"
    leng::Int
    "The dimensions of the field"
    shape::Tuple{Vararg{Int}}
    "The offset value of the field"
    zero::Union{AbstractFloat, Missing}
    "The scale factor of the field"
    scale::Union{AbstractFloat, Missing}
    "The value representing a missing value of the field"
    miss::Union{Integer, Nothing}
    "Are the values of the field Float64, whatever its scale and zero are"
    wide::Bool
end

RandomField(name, index, type, slice, leng, shape, zero, scale, miss = nothing) =
    RandomField(name, index, type, slice, leng, shape, zero, scale, miss, false)

#  The keywords of the cards that are given with the data of an HDU that is made are verified (see `verifycardkeys`)
#  The number of parameters of random groups is that of the data, and the keywords of the parameters are verified with it
verifycards!(::Type{Random}, cards::Cards, mankeys::AbstractDict, reskeys::AbstractDict, format::DataFormat) =
    verifycardkeys(Random, cards, merge(mankeys, Dict("PCOUNT" => format.param)), reskeys, format)

#  The fill after the data (see `verifyfill`)
fillrule(::Type{Random}) = (0x00, "zeros", "Sect. 6.2")

#  A PTYPEn names at most 999 parameters (Sect. 4.1.2.1)
const MAXPTYPES = 999

#  The counts of the parameters and of the groups. A header that does not have one of them is read with that which the data unit of the file fits:
#  each group has PCOUNT parameters and the elements of the array, of the type of BITPIX (Sect. 6.1.1), so the number of blocks of the data unit
#  bounds the count, and is that of one count if a group, or a parameter of the groups, is a block or more
const GROUPCOUNTS = ("PCOUNT", "GCOUNT")
const PTYPENUMBER = Regex("^PTYPE" * raw"(\d+)$")
const EXTENSIONSTART = codeunits("XTENSION=")
const SIZEFITS = "the number that the size of the data fits"
const LASTNAMED = "the number of the last PTYPEn"
const UNNAMED = "since there are no PTYPEn"
const LASTFILLED = "the number of the groups up to the last byte of the data that is not zero"
const ASCFITSIO = "as cfitsio reads it when it is missing"

#  The bytes of an element, and the elements of the array of a group, or nothing if BITPIX or the NAXISn do not say them
function groupshape(mankeys::AbstractDict)
    bits, N = wholenumber(get(mankeys, "BITPIX", nothing)), wholenumber(get(mankeys, "NAXIS", nothing))
    (isnothing(bits) || isnothing(N) || !(1 <= N <= MAXAXES)) && return nothing
    axes_ = [wholenumber(get(mankeys, "NAXIS$j", nothing)) for j = 2:N]
    all(n -> !isnothing(n) && n >= 0, axes_) || return nothing
    (abs(bits) ÷ 8, prod(Int128, axes_; init = Int128(1)))
end

#  The number of blocks of the data that begin at the position of `io`, which end at the end of the file, or before the next extension, or nothing if
#  the length of the file is not known
function datablocks(io::IO)
    nbytes = unreadbytes(io)
    nbytes == typemax(Int) && return nothing
    start, blocks = position(io), cld(nbytes, BLOCKLEN)
    found = findfirst(block -> (seek(io, start + BLOCKLEN*block); read(io, length(EXTENSIONSTART)) == EXTENSIONSTART), 0:blocks-1)
    seek(io, start)
    isnothing(found) ? blocks : found - 1
end

#  The number of the bytes of the data unit up to the last that is not zero
function filledbytes(io::IO, blocks::Integer)
    start = position(io)
    for block = blocks-1:-1:0
        seek(io, start + BLOCKLEN*block)
        j = findlast(!iszero, read(io, BLOCKLEN))
        isnothing(j) || (seek(io, start); return BLOCKLEN*block + j)
    end
    seek(io, start)
    0
end

#  The counts for which `base + size*count` bytes end in the last of the blocks, or nothing if the blocks are not known, or the count does not change
#  the number of bytes
fitting(base, size, ::Nothing) = nothing
function fitting(base, size, blocks::Integer)
    size > 0 || return nothing
    max(fld(Int128(BLOCKLEN)*(blocks - 1) - base, size) + 1, 0):fld(Int128(BLOCKLEN)*blocks - base, size)
end
onlycount(counts) = isnothing(counts) || length(counts) != 1 ? nothing : first(counts)
admitted(counts, n) = isnothing(counts) || n in counts ? n : nothing

#  The greatest n of the PTYPEn, or 0 if there are none
lastnamed(reskeys::AbstractDict) = min(maximum((something(tryparse(Int, m[1]), 0) for m in (match(PTYPENUMBER, key) for key in keys(reskeys))
    if !isnothing(m)); init = 0), MAXPTYPES)

function supply!(mankeys::AbstractDict, key::AbstractString, count::Integer, reason::AbstractString)
    @problem "$key is missing or has no value, but it is a mandatory keyword of random groups (Sect. 6.1.1, Table 12). It is read as $count, $reason."
    mankeys[key] = Int(count)
    true
end

#  A count that has no value is as if it were not there, though cfitsio reads it as 0, with which the groups cannot be read
uncounted(mankeys::AbstractDict, key) = ismissing(get(mankeys, key, missing))

#  The count of a header: nothing if the header does not give it, and missing if it is not a whole number
headercount(mankeys::AbstractDict, key) = uncounted(mankeys, key) ? nothing : something(wholenumber(mankeys[key]), missing)

#  (a count that is not supplied is reported as missing by the verification of the mandatory keywords)
function infer!(::Type{Random}, mankeys::AbstractDict, reskeys::AbstractDict, io::IO)
    shape = groupshape(mankeys)
    isnothing(shape) && return false
    infer!(mankeys, headercount.(Ref(mankeys), GROUPCOUNTS)..., reskeys, shape, io)
end
infer!(mankeys::AbstractDict, params, groups, reskeys, shape, io::IO) = false

#  The parameters are those of the size of the data, or else those that are named, or else none
function infer!(mankeys::AbstractDict, ::Nothing, groups::Integer, reskeys, (bytes, elements), io::IO)
    counts = fitting(Int128(bytes)*groups*elements, Int128(bytes)*groups, datablocks(io))
    named = lastnamed(reskeys)
    choices = ((onlycount(counts), SIZEFITS), (named > 0 ? admitted(counts, named) : nothing, LASTNAMED), (admitted(counts, 0), UNNAMED))
    j = findfirst(choice -> !isnothing(first(choice)), choices)
    !isnothing(j) && supply!(mankeys, "PCOUNT", choices[j]...)
end

#  The groups are those of the size of the data, or else those up to the last byte that is not zero, which the fill after them is
function infer!(mankeys::AbstractDict, params::Integer, ::Nothing, reskeys, (bytes, elements), io::IO)
    size = Int128(bytes)*(params + elements)
    blocks = datablocks(io)
    supply!(mankeys, "GCOUNT", groupsof(fitting(0, size, blocks), size, blocks, io)...)
end
groupsof(::Nothing, size, blocks, io::IO) = (1, ASCFITSIO)
function groupsof(counts::AbstractUnitRange, size, blocks, io::IO)
    isempty(counts) && return (1, ASCFITSIO)
    length(counts) == 1 && return (first(counts), SIZEFITS)
    (clamp(cld(filledbytes(io, blocks), size), first(counts), last(counts)), LASTFILLED)
end

#  Neither count is there, so the parameters are those that are named, and the groups are found as they are with that number of parameters. With no
#  parameters that are named, there is one group
function infer!(mankeys::AbstractDict, ::Nothing, ::Nothing, reskeys, shape, io::IO)
    named = lastnamed(reskeys)
    supply!(mankeys, "PCOUNT", named, named > 0 ? LASTNAMED : UNNAMED)
    named > 0 ? infer!(mankeys, named, nothing, reskeys, shape, io) : supply!(mankeys, "GCOUNT", 1, ASCFITSIO)
end

#  The counts of the data that are written, which are those of the bytes that were read, or of the values in memory
countformat(::Nothing, data, mankeys, reskeys) = DataFormat(Random, data, mankeys, reskeys)
countformat(::Nothing, data::Missing, mankeys, reskeys) = DataFormat(Random, data, mankeys)
countformat(source::LazyArray, data, mankeys, reskeys) = source.format
#  The distinct counts of the copies of a count
countcopies(cards::Cards, key::AbstractString) = unique(Int[n for n in (wholenumber(card.value) for card in cards
    if card.key == key && !commentary(card)) if isint(n) && n >= 0])

#  Of a PCOUNT and a GCOUNT that are given twice, with other values, those that the size of the data fits are read, or else those of the PCOUNT of the last
#  PTYPEn, and otherwise the first
function decide!(::Type{Random}, cards::Cards, mankeys::AbstractDict, reskeys::AbstractDict, io::IO)
    params, groups = countcopies.(Ref(cards), GROUPCOUNTS)
    shape = groupshape(mankeys)
    (length(params) > 1 || length(groups) > 1) && 0 < length(params)*length(groups) <= MAXCHOICES && !isnothing(shape) || return false
    bytes, elements = shape
    choices = vec([(p, g) for p in params, g in groups])
    blocks = datablocks(io)
    fitted = isnothing(blocks) ? choices : filter(((p, g),) -> cld(Int128(bytes)*g*(p + elements), BLOCKLEN) == blocks, choices)
    named = filter(choice -> first(choice) == lastnamed(reskeys), isempty(fitted) ? choices : fitted)
    chosen, reason = length(fitted) == 1 ? (only(fitted), SIZEFITS) : length(named) == 1 ? (only(named), LASTNAMED) : (first(choices), "")
    chosen == first(choices) && return false
    for (key, count, first_) in zip(GROUPCOUNTS, chosen, first(choices))
        count == first_ && continue
        @problem "$key is given more than once. It is read as $count, $reason, and not as the first, $first_."
        mankeys[key] = count
    end
    true
end

#  A count that is given twice is that of the data that were read
function recall!(cards::Cards, mankeys::AbstractDict, format::DataFormat)
    for (key, count) in zip(GROUPCOUNTS, (format.param, format.group))
        count in countcopies(cards, key) && (mankeys[key] = count)
    end
    mankeys
end
recall!(cards::Cards, mankeys::AbstractDict, source::LazyArray) = recall!(cards, mankeys, source.format)
recall!(cards::Cards, mankeys::AbstractDict, ::Nothing) = mankeys

#  The card of a count that has no value, which is given that of the data when they are written
supply(card::Card, counts::AbstractDict) = countless(card) ? Card(card.key, counts[card.key], card.comment) : card

#  The copy of a count that the data were not read with is left out
function recounted(::Type{Random}, cards::Cards, format::DataFormat)
    counts = Dict(zip(GROUPCOUNTS, (format.param, format.group)))
    copied = filter(((key, count),) -> count in countcopies(cards, key), counts)
    Card{<:Any}[supply(card, counts) for card in cards
        if !haskey(copied, card.key) || commentary(card) || isequal(wholenumber(card.value), copied[card.key])]
end

function recount!(::Type{Random}, cards::Cards, mankeys::AbstractDict, reskeys::AbstractDict, data)
    recall!(cards, mankeys, lazysource(data))
    any(key -> uncounted(mankeys, key), GROUPCOUNTS) || return nothing
    format = countformat(lazysource(data), data, mankeys, reskeys)
    for (key, count) in zip(GROUPCOUNTS, (format.param, format.group))
        uncounted(mankeys, key) || continue
        @problem "$key is missing or has no value, but it is a mandatory keyword of random groups (Sect. 6.1.1, Table 12)."
        mankeys[key] = count
    end
end
function complete!(::Type{Random}, cards::Cards, mankeys::AbstractDict, format::DataFormat)
    recall!(cards, mankeys, format)
    get!(mankeys, "PCOUNT", format.param)
    get!(mankeys, "GCOUNT", format.group)
    mankeys
end

#  The number of groups of the data of a header that has no GCOUNT
tally(data) = tally(lazysource(data), data)
tally(source::LazyArray, data) = source.format.group
tally(::Nothing, ::Missing) = 0
tally(::Nothing, data::AbstractArray) = length(data)
tally(::Nothing, data::Union{Tuple, NamedTuple}) = size(last(data), 1)

#  The parameters are verified, and their fields are made, one for each of PCOUNT, so more parameters than can be named are read only if the
#  file has the bytes of a group of them
function verifyparamcount(::Type{Random}, io::IO, mankeys::AbstractDict)
    params = something(wholenumber(get(mankeys, "PCOUNT", 0)), 0)
    bytes = max(abs(something(wholenumber(get(mankeys, "BITPIX", 8)), 8)) ÷ 8, 1)
    params > MAXPTYPES && params > unreadbytes(io) ÷ bytes && throw(ArgumentError("PCOUNT is $params, but the " *
        "$(unreadbytes(io)) bytes after the header do not hold a group of that many parameters (Sect. 6.1)."))
    nothing
end

#  The names of the parameters, which are the PTYPEn keywords, or param1, param2, ... for those that are absent. The
#  array of a group is named data, so a parameter whose name is data is named param<n>, where n is the number of the first
#  such parameter, or param_<n>, param__<n>, ... if that is the name of another parameter. The header is not changed.
ptypenames(reskeys::AbstractDict, P::Integer) = [rstrip(get(reskeys, "PTYPE$j", "param$j")) for j = 1:P]
function paramnames(reskeys::AbstractDict, P::Integer)
    names = ptypenames(reskeys, P)
    n = findfirst(==("data"), names)
    isnothing(n) && return names
    k = 0
    while "param" * "_"^k * string(n) in names
        k += 1
    end
    replace(names, "data" => "param" * "_"^k * string(n))
end

#  The header of random groups is a primary header, and the keywords of its parameters (Sect. 6.1.2)
keywords(::Type{Random}) = PRIMARYTYPES
const PARAMETERTYPES = Dict{String, Tuple}("PTYPEn" => (AbstractString => Refused(),), "PSCALn" => (Real => Refused(),),
	"PZEROn" => (Real => Refused(),))

#  The keywords of the parameters, PTYPEn, PSCALn, and PZEROn (Sect. 6.1.2): the name of a parameter is a character string, and
#  its scale and zero are numbers, since the parameters cannot be read otherwise, so it is an error if they are not. A keyword
#  of a number n that is not of a parameter, which is from 1 to PCOUNT, is not used, so it is a warning, and so is a
#  PSCALn of 0, which makes every physical value of the parameter its PZEROn.
function verifyparamkeys(reskeys::AbstractDict, P::Integer)
    for key in sort!(collect(keys(reskeys)))
        m = match(r"^(PTYPE|PSCAL|PZERO)(\d+)$", key)
        isnothing(m) && continue
        n = Base.parse(Int, m[2])
        if n > P
            @problem "$key is beyond PCOUNT $P, and is not used."
            continue
        elseif n < 1
            @problem "$key is not the keyword of a parameter, which is numbered from 1, and is not used."
            continue
        end
        verifytype!(PARAMETERTYPES, reskeys, key)
        m[1] == "PSCAL" && get(reskeys, key, nothing) == 0 && @warn "$key is 0, so every physical value of the parameter is its " *
            "PZERO$n, and its stored values cannot be written from them. It is read as it is."
    end
end

#  Warn of the names of the parameters that are not what the header says: a PTYPEn of data, which is renamed, and an
#  absent PTYPEn whose default name param<n> is the name of another parameter, so the parameters are one parameter
#  that is the sum of them (Sect. 6.1.2 of the standard).
function verifyparams(reskeys::AbstractDict, P::Integer)
    names = ptypenames(reskeys, P)
    data = findall(==("data"), names)
    if !isempty(data)
        keys = join(["PTYPE$j" for j in data], ", ", " and ")
        @warn "$keys of the random groups $(length(data) > 1 ? "are" : "is") 'data', which is the name of the array of " *
            "a group, so the parameter is named $(paramnames(reskeys, P)[first(data)]). The header is not changed."
    end
    for j = 1:P
        haskey(reskeys, "PTYPE$j") && continue
        k = findfirst(i -> i != j && names[i] == names[j], 1:P)
        isnothing(k) || @warn "PTYPE$j is absent, so the parameter is named $(names[j]), which is also the name of " *
            "PTYPE$k. The parameters of the same name are one parameter, which is the sum of them (Sect. 6.1.2)."
    end
end

function Base.read(io::IO, ::Type{Random}, format::DataFormat,
    fields::Vector{RandomField}; record::Bool = false, scale::Bool = true, kwds...)

    P, G, shape = format.param, format.group, format.shape
    #  The physical values of a field are the values of the offset convention of Table 11 of the standard (Sect. 5.2.5, which
    #  Sect. 6.3 gives to the parameters and the array) or are scaled (Eqs. 3 and 5)
    #  The undefined elements of the array are missing, with and without the scale
    decoders = [fielddecoder(field, scale) for field in fields]
    names = [field.name for field in fields]
    ndxs = [name => findall(x -> x == name, names) for name in unique(names)]
    if record
        #  Return data as a vector of records, which are made from the groups of a block, a block at a time
        #  Concatenate (horizontally) fields having the same name.
        data = readrecords(io, format.type, P, shape, G, decoders, Val(Tuple(Symbol(name) for (name, ndx) in ndxs)),
            Tuple(Tuple(Val(k) for k in ndx) for (name, ndx) in ndxs))
        #  The physical values of floating-point stored values have the type of the stored values, so the records say that they are,
        #  and have the PSCALn and PZEROn of the parameters, and the BSCALE and BZERO of the array
        physicalfloat(fields) && scale && (data = ScaledRecords(data, [field.scale for field in fields],
            [field.zero for field in fields]))
    else
        #  Return data as NamedTuple of arrays
        #  Concatenate (horizontally) columns having the same name.
        params, array = readgroups(io, format.type, P, shape, G, decoders)
        cols = Any[params..., array]
        columns = [length(ndx) > 1 ? hcat(cols[ndx]...) : cols[ndx...] for (name, ndx) in ndxs]
        #  The physical values of floating-point stored values have the type of the stored values, so the columns say that they are,
        #  and have the PSCALn and PZEROn, or the BSCALE and BZERO, of the parameters of the name, or the array
        if physicalfloat(fields) && scale
            columns = [ScaledArray(column, length(ndx) > 1 ? [fields[i].scale for i in ndx] : fields[first(ndx)].scale,
                length(ndx) > 1 ? [fields[i].zero for i in ndx] : fields[first(ndx)].zero, format.type)
                for (column, (name, ndx)) in zip(columns, ndxs)]
        end
        data = (; [Symbol(name) => column for ((name, ndx), column) in zip(ndxs, columns)]...)
    end
    data
end

#  The values of a field as the data have them: the function `value` of a stored value, which is the physical value of the offset convention of Table 11 or
#  of the scale and the zero (Eqs. 3 and 5), or the stored value if `scale` is false, and is `missing` if the stored value is the BLANK of the field; `decode`
#  of the stored values, which is the same for an array of them, and `probe`, whose stored values have the type of the values that are decoded
function fielddecoder(field, scale::Bool)
    #  A parameter that is wide is a Float64, even if it has no scale, whose values are otherwise the stored values
    towide = scale && field.wide ? widenvalues : identity
    decode(raw) = (v = setmissing(raw, field.miss); towide(scale ? physical(v, field.type, field.scale, field.zero) : v))
    physical1 = scale ? physicalfunction(field.type, field.scale, field.zero) : identity
    value = undefinedfunction(physical1, field.type, field.miss)
    scale && field.wide && (value = widen64 ∘ value)
    probe = field.miss isa Integer && typemin(field.type) <= field.miss <= typemax(field.type) ? field.type[0, field.miss] : zeros(field.type, 1)
    (; value, decode, probe, type = eltype(decode(probe)))
end

widenvalues(values) = widen64.(values)

#  The bytes of the groups that are read at a time, the parameters of each and then the array
const GROUPBLOCKBYTES = 1 << 20

#  The number of the elements of the array of a group that are filled together, so that the writes are not far from one another (tiles of 8 to 64 are alike)
const TILE = 32

#  The parameters of the groups, a vector of the groups for each one, and the array of the groups, whose first dimension is the groups and the others
#  are `shape`, which are read from the file `block` bytes at a time, since the groups are in the file one after another, and each has the
#  parameters and then the array (Sect. 6.2). The values of a block are put in their places of the arrays, a tile of the elements of the array at a
#  time so that the groups, which are next to one another in the arrays, and the elements, which are in the file, are both near in the memory
function readgroups(io::IO, ::Type{T}, P::Integer, shape::Tuple{Vararg{Integer}}, G::Integer; block::Integer = GROUPBLOCKBYTES) where T
	decoder = (; value = identity, type = T)
	readgroups(io, T, P, shape, G, fill(decoder, P + 1); block)
end

#  The values are decoded as they are put in the arrays: the parameter `k` has the values `decoders[k].value(x)` of the stored values `x`, which are of the type
#  `decoders[k].type`, and so does the array, which is the last (see `fielddecoder`), so that the stored values are not made again as the physical values
function readgroups(io::IO, ::Type{T}, P::Integer, shape::Tuple{Vararg{Integer}}, G::Integer, decoders::AbstractVector; block::Integer = GROUPBLOCKBYTES) where T
	E = prod(shape)
	L = P + E
	n = sizeof(T)*L*G
	n > unreadbytes(io) && throw(shortdata(n, unreadbytes(io)))
	params = AbstractVector[Vector{decoders[k].type}(undef, G) for k in 1:P]
	array = Array{decoders[end].type}(undef, G, shape...)
	out = reshape(array, G, E)
	chunk = clamp(block ÷ (sizeof(T)*L), 1, max(G, 1))
	buffer = Matrix{T}(undef, L, min(chunk, G))
	try
		for first = 1:chunk:G
			m = min(chunk, G - first + 1)
			values = m == size(buffer, 2) ? buffer : Matrix{T}(undef, L, m)
			read!(io, values)
			putarray!(out, values, P, first, decoders[end].value)
			for k = 1:P
				putparam!(params[k], values, k, first, decoders[k].value)
			end
		end
	catch e
		e isa EOFError ? throw(shortdata(n, nothing)) : rethrow()
	end
	params, array
end

#  The values of the array of the groups of a block, which are the values of `values` after the parameters, are put in `out`, a tile of the elements at a time
#  so that the groups, which are next to one another in `out`, and the elements, which are in the file, are both near in the memory. The functions are a
#  function barrier, which makes the types of the values and of the decoder known
function putarray!(out::AbstractMatrix, values::AbstractMatrix, P::Integer, first::Integer, value)
	E, m = size(out, 2), size(values, 2)
	@inbounds for e0 = 1:TILE:E, i = 1:m, e = e0:min(e0 + TILE - 1, E)
		out[first + i - 1, e] = value(ntoh(values[P + e, i]))
	end
end

function putparam!(param::AbstractVector, values::AbstractMatrix, k::Integer, first::Integer, value)
	@inbounds for i = 1:size(values, 2)
		param[first + i - 1] = value(ntoh(values[k, i]))
	end
end

#  The groups are records, a NamedTuple of the values of a group of each name, which are made from the groups of a block, a block at a time
function readrecords(io::IO, ::Type{T}, P::Integer, shape::Tuple{Vararg{Integer}}, G::Integer, decoders::AbstractVector, names::Val, ndxs::Tuple;
	block::Integer = GROUPBLOCKBYTES) where T
	G == 0 && return []
	E = prod(shape)
	L = P + E
	n = sizeof(T)*L*G
	n > unreadbytes(io) && throw(shortdata(n, unreadbytes(io)))
	chunk = clamp(block ÷ (sizeof(T)*L), 1, G)
	buffer = Matrix{T}(undef, L, min(chunk, G))
	#  The values of the groups are made by the function of the decoder of each, which is a function of one type, so that the records have one type
	#  (`Union{T, Missing}` if a value may be undefined) which the functions give
	params = RecordValues(Tuple(decoder.value for decoder in decoders[1:P]), Tuple(Val(decoder.type) for decoder in decoders[1:P]))
	array = RecordValues(decoders[end].value, Val(decoders[end].type))
	R = Base.promote_op(makerecord, typeof(buffer), Int, typeof(params), typeof(array), typeof(shape), typeof(names), typeof(ndxs))
	records = Vector{R}(undef, G)
	try
		read!(io, buffer)
		fillrecords!(records, io, buffer, chunk, params, array, shape, names, ndxs)
	catch e
		e isa EOFError ? throw(shortdata(n, nothing)) : rethrow()
	end
end

#  The function of a value of the groups, or those of a tuple of them, and its type
struct RecordValues{F, T}
	value::F
	type::T
end

function fillrecords!(records::AbstractVector, io::IO, buffer::Matrix, chunk::Integer, params::RecordValues, array::RecordValues, shape, names::Val, ndxs::Tuple)
	G = length(records)
	for first = 1:chunk:G
		m = min(chunk, G - first + 1)
		values = m == size(buffer, 2) ? buffer : Matrix{eltype(buffer)}(undef, size(buffer, 1), m)
		first > 1 && read!(io, values)
		@inbounds for i = 1:m
			records[first + i - 1] = makerecord(values, i, params, array, shape, names, ndxs)
		end
	end
	records
end

#  The record of the group `i` of `values`, whose values are the parameters and then the array. `ndxs` are the places in the values of the values of each name,
#  as `Val`s, so that the record is made with its types known: a name that is of more than one value has them as a row (`hcat`), as the parameters of the
#  same name are
function makerecord(values::AbstractMatrix, i::Integer, params::RecordValues{<:Tuple}, array::RecordValues, shape, ::Val{names}, ndxs::Tuple) where names
	P = length(params.value)
	vals = (recordparams(values, i, 1, params.value, params.type)..., recordarray(values, i, P, array.value, array.type, shape))
	NamedTuple{names}(map(ndx -> joinvalues(vals, ndx), ndxs))
end

#  A value is of the type of the decoder, so that the records have one type, whether or not the value is undefined (`missing`)
typed(::Val{T}, x) where T = convert(T, x)

recordparams(values, i, k, ::Tuple{}, ::Tuple{}) = ()
@inline recordparams(values, i, k, functions::Tuple, types::Tuple) =
	(@inbounds typed(first(types), first(functions)(ntoh(values[k, i]))), recordparams(values, i, k + 1, Base.tail(functions), Base.tail(types))...)

function recordarray(values, i, P, value, type::Val{T}, shape) where T
	isempty(shape) && return @inbounds typed(type, value(ntoh(values[P + 1, i])))
	data = Array{T}(undef, shape)
	@inbounds for e in eachindex(data)
		data[e] = value(ntoh(values[P + e, i]))
	end
	data
end

joinvalues(vals::Tuple, ndx::Tuple{Val}) = pick(vals, ndx[1])
joinvalues(vals::Tuple, ndx::Tuple{Val, Val, Vararg{Val}}) = hcat(map(k -> pick(vals, k), ndx)...)
pick(vals::Tuple, ::Val{k}) where k = vals[k]

#  Are the physical values of the parameters and the array the same type as the stored values, which are floating-point? They are if
#  one of them is not scaled by a PSCALn or BSCALE of 1 and a PZEROn or BZERO of 0.
physicalfloat(fields::Vector{RandomField}) =
    first(fields).type <: AbstractFloat && any(field -> !(field.scale == 1 && field.zero == 0), fields)

#  Verify the data against the header before the header is written (see `verifydata`): the data have the GCOUNT groups of the header, and each group has
#  the PCOUNT parameters and an array of the size that NAXIS2 to NAXIS give (Sect. 6.1.1). The groups follow one another in the file (Sect. 6.2),
#  so a group that has other values than these would move those after it, or lose its values
function verifydata(::Type{Random}, data::AbstractArray, format::DataFormat, fields::Vector{RandomField})
    parameters, shape = paramcounts(fields), format.shape
    length(data) == format.group || throw(ArgumentError("The data have $(length(data)) groups, but the header has GCOUNT = " *
        "$(format.group) (Sect. 6.1.1)."))
    for (j, group) in enumerate(data)
        length(group) == length(parameters) + 1 || throw(ArgumentError("Group $j of the data has $(length(group)) values, but a group " *
            "has $(length(parameters) + 1): $(length(parameters)) parameters and the array (Sect. 6.1.1)."))
        for (u, (name, n)) in enumerate(parameters)
            value = group[u]
            (value isa AbstractArray ? size(value) == (1, n) : n == 1 && value isa Number) || throw(ArgumentError(
                "The parameter $name of group $j must be $(n == 1 ? "a number" : "a matrix of 1 row and $n columns"), but it " *
                "$(describevalue(value)) (Sect. 6.1.2)."))
        end
        #  The value of a group of an array that has no axes, which a NAXIS of 1 gives, is a value, or an array of one
        array = group[end]
        (array isa AbstractArray ? size(array) == shape || (isempty(shape) && length(array) == 1) : isempty(shape)) ||
            throw(ArgumentError("The array of group $j $(describevalue(array)), but the header has arrays of the size $shape " *
                "(Sect. 6.1.1)."))
    end
end

#  The columns of the data have a row for each of the GCOUNT groups, and those of the parameters of a name a column for each
function verifydata(::Type{Random}, data::Union{Tuple, NamedTuple}, format::DataFormat, fields::Vector{RandomField})
    parameters, G = paramcounts(fields), format.group
    length(data) == length(parameters) + 1 || throw(ArgumentError("The data have $(length(data)) columns, but random groups of this " *
        "header have $(length(parameters) + 1): $(length(parameters)) parameters and the array (Sect. 6.1.1)."))
    for (u, (name, n)) in enumerate(parameters)
        column = data[u]
        column isa AbstractArray && (size(column) == (G, n) || (n == 1 && size(column) == (G,))) || throw(ArgumentError(
            "The column of the parameter $name $(describevalue(column)), but the header has GCOUNT = $G groups, with $n " *
            "$(n == 1 ? "parameter" : "parameters") of the name (Sect. 6.1.1)."))
    end
    array = data[end]
    array isa AbstractArray && size(array) == (G, format.shape...) || throw(ArgumentError("The column of the arrays " *
        "$(describevalue(array)), but the header has arrays of the size $((G, format.shape...)), the GCOUNT groups first " *
        "(Sect. 6.1.1)."))
end

#  The name of each parameter of the data, and the number of the parameters of the name (Sect. 6.1.2)
function paramcounts(fields::Vector{RandomField})
    names = [field.name for field in fields[1:end-1]]
    [name => count(==(name), names) for name in unique(names)]
end

describevalue(value::AbstractArray) = "has the size $(size(value))"
describevalue(value) = "is $(repr(value))"

#  Random groups without any group have no data
function Base.write(io::IO, ::Type{Random}, data::Missing, format::DataFormat, fields::Vector{RandomField}; kwds...)
end

function Base.write(io::IO, ::Type{Random}, data::Union{AbstractArray, NamedTuple},
    format::DataFormat, fields::Vector{RandomField}; strict::Bool = true, blocks::Bool = true, kwds...)

    #  Write data array
    N = format.group
    if N > 0
        #  The stored values of the physical values (Eqs. 3 and 5), which are the values that are of the type of BITPIX
        #  The parameters of a name are one value of the data, which is found by its position, whatever its name is
        positions = positionsof(fields, format.param)
        #  The values that are the physical values of floating-point stored values are written as the stored values: the records of a
        #  ScaledRecords, and the vectors and the array of columns that are ScaledArrays
        scaled = scaledfields(data, fields, positions)
        for (k, sz) in enumerate(scaled)
            #  Their scale and zero are those of the header, whose PSCALn, PZEROn, BSCALE, and BZERO are those of the data
            isnothing(sz) || sz == (fields[k].scale, fields[k].zero) || throw(ArgumentError("The scale and the zero of the " *
                "$(k <= format.param ? "parameter $(fields[k].name)" : "array"), $(sz[1]) and $(sz[2]), are not the " *
                "$(k <= format.param ? "PSCAL$k and the PZERO$k" : "BSCALE and the BZERO") of the header, $(fields[k].scale) and " *
                "$(fields[k].zero)."))
        end
        scaled = .!isnothing.(scaled)
        #  The groups are written a block at a time if the stored values of all of the fields are known from their types (`blocks` is false to write
        #  them a group at a time, which is the same file)
        stores = blocks ? groupstores(data, fields, positions, scaled, format, strict) : nothing
        if isnothing(stores)
            writegroups!(io, data, fields, positions, format, scaled, strict, 1:N)
        else
            writegroups(io, data, fields, positions, format, stores, scaled, strict)
        end
        #  Pad last block with zeros
        padblock(io, format)
    end
end

#  The groups `groups` are written a group at a time: the stored values of each parameter, and then those of the array
function writegroups!(io::IO, data, fields, positions, format::DataFormat, scaled, strict::Bool, groups)
    for j in groups
        for (k, field) in enumerate(fields[1:format.param])
            write(io, hton(storedparam(getparam(data, field, j, positions[k]), field, k, j; strict,
                scaled = scaled[k])))
        end
        stored = storedgroup(getgroup(data, fields[end], j, format), fields[end], j; strict,
            scaled = scaled[end])
        #  The undefined values are written as BLANK, or NaN for floating-point data
        write(io, hton.(unsetmissing(stored, fields[end].miss, fields[end].type)))
    end
end

#  How the values of a field are stored, from the type of the values of the field: the kind is `:direct` if the values are the stored values, `:blank` if
#  they are, but some of them can be `missing`, `:offset` if they are the physical values of the offset convention of Table 11, and `:convert` if they are the
#  physical values of the scale and the zero (Eqs. 3 and 5). The functions are those of `storedparam` and `storedgroup`, a value at a time, and a value
#  that cannot be stored is an error, which the groups of its block, written a group at a time, give with the number of the group
struct Storing{K, T, S, Z, M}
    scale::S
    zero::Z
    miss::M
    strict::Bool
    keys::Tuple{String, String}
end
Storing{K}(::Type{T}, field::RandomField, strict::Bool, keys = ("BSCALE", "BZERO")) where {K, T} =
    Storing{K, T, typeof(field.scale), typeof(field.zero), typeof(field.miss)}(field.scale, field.zero, field.miss, strict, keys)

#  The stored value of the value of a parameter, which cannot be missing (see `storedparam`)
storeparamvalue(::Storing{:direct}, x) = x
storeparamvalue(::Storing{:offset, T}, x) where T = offsetvalue(x, T)
function storeparamvalue(store::Storing{:convert, T}, x) where T
    value = storedvalue(x, T, store.scale, store.zero, store.miss, store.strict; keys = store.keys)
    value isa Missing ? throw(ArgumentError("A parameter that is missing cannot be written.")) : value
end

#  The stored value of the value of the array of a group, and the undefined value, which is BLANK or NaN, of the values that are missing (see `storedvalues`)
storearrayvalue(::Storing{:direct}, x) = x
function storearrayvalue(store::Storing{:blank, T}, x) where T
    x isa Missing && return undefinedvalue(T, store.miss)
    store.strict && store.miss isa Integer && x == store.miss && throw(blankerror(x, x, store.miss, "BLANK"))
    x
end
function storearrayvalue(store::Storing{:offset, T}, x) where T
    value = offsetvalue(x, T)
    value isa Missing && return undefinedvalue(T, store.miss)
    store.strict && store.miss isa Integer && value isa Integer && value == store.miss && throw(blankerror(x, value, store.miss, "BLANK"))
    value
end
function storearrayvalue(store::Storing{:convert, T}, x) where T
    value = storedvalue(x, T, store.scale, store.zero, store.miss, store.strict)
    value isa Missing ? undefinedvalue(T, store.miss) : value
end

#  The stores of the parameters and the array of the groups, or nothing if the values of a field are not of the types that give them
function groupstores(data, fields, positions, scaled, format::DataFormat, strict::Bool)
    P = format.param
    types = grouptypes(data, fields, positions, format)
    isnothing(types) && return nothing
    params = Any[paramstoring(types[k], fields[k], k, scaled[k], strict) for k = 1:P]
    array = arraystoring(types[end], fields[end], scaled[end], strict)
    (any(isnothing, params) || isnothing(array)) ? nothing : (params, array)
end

#  The kind of the store of a parameter of values of the type `V`, which are those of the type of BITPIX (not scaled), or those of the offset convention, or the
#  physical values of the scale and the zero, which are not missing (see `storedparam`)
function paramstoring(::Type{V}, field::RandomField, k::Integer, scaled::Bool, strict::Bool) where V
    T = field.type
    V === T && !scaled && return Storing{:direct}(T, field, strict)
    V === offsettype(T, field.scale, field.zero) && return Storing{:offset}(T, field, strict)
    (V <: Real && field.scale != 0) ? Storing{:convert}(T, field, strict, ("PSCAL$k", "PZERO$k")) : nothing
end

#  The kind of the store of the array of values of the type `V` (see `storedvalues`)
function arraystoring(::Type{V}, field::RandomField, scaled::Bool, strict::Bool) where V
    T = field.type
    kind = nonmissingtype(V)
    kind <: Real || return nothing
    offset = offsettype(T, field.scale, field.zero)
    if !isnothing(offset) && kind == offset
        Storing{:offset}(T, field, strict)
    elseif scaled || kind != T
        Storing{:convert}(T, field, strict)
    elseif Missing <: V
        Storing{:blank}(T, field, strict)
    else
        Storing{:direct}(T, field, strict)
    end
end

#  The types of the values of the parameters and the array of the columns of a named tuple, which are those of their elements, and of the records, which are
#  those of the values of all of the records, or nothing if there are not the groups, or the array of a group has not the number of values of the array
function grouptypes(data::NamedTuple, fields, positions, format::DataFormat)
    P, G = format.param, format.group
    types = Any[]
    for k = 1:P
        column = data[positions[k]]
        column isa AbstractArray && size(column, 1) == G && (ndims(column) == 1 || ndims(column) == 2 && fields[k].index <= size(column, 2)) || return nothing
        push!(types, eltype(column))
    end
    array = data[end]
    array isa AbstractArray && length(array) == G * prod(format.shape) || return nothing
    push!(types, eltype(array))
end
function grouptypes(data::AbstractVector{<:Union{Tuple, NamedTuple}}, fields, positions, format::DataFormat)
    length(data) == format.group || return nothing
    types = Any[recordtype(data, Val(positions[k]), fields[k].index) for k = 1:format.param]
    push!(types, arraytype(data, prod(format.shape)))
    any(isnothing, types) ? nothing : types
end
grouptypes(data, fields, positions, format::DataFormat) = nothing

#  The type of the value `u` of the records, if all of them have it, which is the element type of a matrix of one row for the parameters of one name
function recordtype(records, ::Val{u}, index::Integer) where u
    V = nothing
    for record in records
        value = record[u]
        W = value isa AbstractMatrix ? (size(value, 1) == 1 && index <= size(value, 2) ? eltype(value) : nothing) : typeof(value)
        (isnothing(W) || !isnothing(V) && W !== V) && return nothing
        V = W
    end
    V
end
#  The type of the array of the records, if all of them have it, and the number of values `E`, or a value if it has one
function arraytype(records, E::Integer)
    V = nothing
    for record in records
        array = last(record)
        W = array isa AbstractArray ? (length(array) == E ? eltype(array) : nothing) : (E == 1 ? typeof(array) : nothing)
        (isnothing(W) || !isnothing(V) && W !== V) && return nothing
        V = W
    end
    V
end

#  The groups are written `block` bytes at a time: the values of the parameters and the array of each group are put in a block, in the order of the
#  file (Sect. 6.2), which is the inverse of `readgroups`. The groups of a block that has a value that cannot be stored are written a group at a time, which
#  is the error, or the file, of the groups that are not written in blocks.
function writegroups(io::IO, data, fields, positions, format::DataFormat, stores, scaled, strict::Bool; block::Integer = GROUPBLOCKBYTES)
    P, G, shape = format.param, format.group, format.shape
    T = fields[end].type
    L = P + prod(shape)
    chunk = clamp(block ÷ (sizeof(T)*L), 1, max(G, 1))
    values = Matrix{T}(undef, L, min(chunk, G))
    for first = 1:chunk:G
        m = min(chunk, G - first + 1)
        buffer = m == size(values, 2) ? values : Matrix{T}(undef, L, m)
        filled = try
            fillgroups!(buffer, data, fields, positions, format, stores, first)
            true
        catch e
            e isa Union{ArgumentError, MethodError, InexactError, OverflowError, DomainError} || rethrow()
            false
        end
        filled ? write(io, buffer) : writegroups!(io, data, fields, positions, format, scaled, strict, first:first + m - 1)
    end
end

#  The values of the groups of the block that begins at the group `first`, which are the parameters, in the rows `k`, and the array, in the rows after them
function fillgroups!(buffer::Matrix, data::NamedTuple, fields, positions, format::DataFormat, stores, first::Integer)
    P, G = format.param, format.group
    params, array = stores
    for k = 1:P
        column = data[positions[k]]
        storeparam!(buffer, k, column isa ScaledArray ? parent(column) : column, ndims(column) > 1 ? fields[k].index : 1, first, params[k])
    end
    values = data[end] isa ScaledArray ? parent(data[end]) : data[end]
    array isa Storing{:convert} && warninexact(fields[end].type, array.scale, array.zero; strict = array.strict)
    storearray!(buffer, reshape(values, G, :), P, first, array)
end
function fillgroups!(buffer::Matrix, data::AbstractVector{<:Union{Tuple, NamedTuple}}, fields, positions, format::DataFormat, stores, first::Integer)
    P = format.param
    params, array = stores
    for k = 1:P
        storeparam!(buffer, k, data, first, Val(positions[k]), fields[k].index, params[k])
    end
    array isa Storing{:convert} && warninexact(fields[end].type, array.scale, array.zero; strict = array.strict)
    for i = 1:size(buffer, 2)
        storearray!(buffer, i, last(data[first + i - 1]), P, array)
    end
end

#  The values of the groups `first` to `first + size(buffer, 2) - 1` of a parameter, which are in the row `k` of the block. They are functions of the types of
#  the columns, which the named tuple does not give, and of the position of the value of the records, which is a type, so that the type of the value is known.
function storeparam!(buffer::Matrix, k::Integer, column::AbstractArray, index::Integer, first::Integer, store)
    @inbounds for i = 1:size(buffer, 2)
        buffer[k, i] = hton(storeparamvalue(store, column[first + i - 1, index]))
    end
end
function storeparam!(buffer::Matrix, k::Integer, records::AbstractVector, first::Integer, ::Val{u}, index::Integer, store) where u
    @inbounds for i = 1:size(buffer, 2)
        value = records[first + i - 1][u]
        buffer[k, i] = hton(storeparamvalue(store, value isa AbstractMatrix ? value[index] : value))
    end
end

#  The values of the array, which are in the rows after the parameters, in tiles of the elements for the columns, and for each record, where a value is an
#  array of one value
function storearray!(buffer::Matrix, array::AbstractMatrix, P::Integer, first::Integer, store)
    E = size(array, 2)
    @inbounds for e0 = 1:TILE:E, i = 1:size(buffer, 2), e = e0:min(e0 + TILE - 1, E)
        buffer[P + e, i] = hton(storearrayvalue(store, array[first + i - 1, e]))
    end
end
function storearray!(buffer::Matrix, i::Integer, array::AbstractArray, P::Integer, store)
    @inbounds for (e, value) in enumerate(array)
        buffer[P + e, i] = hton(storearrayvalue(store, value))
    end
end
storearray!(buffer::Matrix, i::Integer, value, P::Integer, store) = @inbounds buffer[P + 1, i] = hton(storearrayvalue(store, value))

#  (see `rescaled` of hdu.jl: random groups have the scale and the zero of each parameter and of the array)
function rescaled(::Type{Random}, data, desc, cards::Cards)
    P = desc.format.param
    scaled = scaledfields(data, desc.fields, positionsof(desc.fields, P))
    plain(cards) && any(enumerate(scaled)) do (k, sz)
        keys = k <= P ? ("PSCAL$k", "PZERO$k") : ("BSCALE", "BZERO")
        !isnothing(sz) && sz != (get(cards, keys[1], 1), get(cards, keys[2], 0))
    end
end

#  The position in the data of the value of each parameter: the parameters of a name are one value
function positionsof(fields, P::Integer)
    names = unique(field.name for field in fields[1:P])
    [findfirst(==(field.name), names) for field in fields[1:P]]
end

#  The scale and the zero of the values of each parameter, and of the array, if they are the physical values of floating-point stored
#  values, which are a ScaledArray or ScaledRecords, and nothing if they are not
scaledfields(records::ScaledRecords, fields, positions) = [(records.scales[k], records.zeros[k]) for k in eachindex(fields)]
scaledfields(records::AbstractArray, fields, positions) = fill(nothing, length(fields))
function scaledfields(data::NamedTuple, fields, positions)
    values = Tuple(data)
    [[values[u] isa ScaledArray ? (scaleof(values[u], field.index), zeroof(values[u], field.index)) : nothing
        for (u, field) in zip(positions, fields[1:end-1])];
        values[end] isa ScaledArray ? (scaleof(values[end]), zeroof(values[end])) : nothing]
end

#  The error of a value that cannot be stored, with the name of the field and the group of the value
function storeerror(e::ArgumentError, field::RandomField, j::Integer)
    what = field.leng == 1 && field.name != "data" ? "parameter $(field.name)" : "array $(field.name)"
    ArgumentError("The $what of group $j: " * e.msg)
end

#  The stored value of the value of a parameter, which is the value as it is if it is of the type of BITPIX, and
#  otherwise is the value without PZEROn and PSCALn (see `storedvalue`), or the value of the offset convention.
function storedparam(value, field::RandomField, k::Integer, j::Integer; strict::Bool = true,
    scaled::Bool = false)

    typeof(value) == field.type && !scaled && return value
    #  The value of the offset convention of Table 11 is the stored value with the offset
    typeof(value) == offsettype(field.type, field.scale, field.zero) && return offsetvalue(value, field.type)
    field.scale == 0 && throw(ArgumentError(
        "The parameter $(field.name) of group $j cannot be written as a stored value, since its PSCAL$k is 0."))
    try
        storedvalue(value, field.type, field.scale, field.zero, field.miss, strict; keys = ("PSCAL$k", "PZERO$k"))
    catch e
        e isa ArgumentError ? throw(storeerror(e, field, j)) : rethrow()
    end
end

#  The stored values of the values of the array of a group (see `storedvalues`).
function storedgroup(values::AbstractArray, field::RandomField, j::Integer; strict::Bool = true,
    scaled::Bool = false)

    try
        storedvalues(scaled ? ScaledArray(values, field.scale, field.zero) : values, field.type, field.scale, field.zero,
            field.miss; strict)
    catch e
        e isa ArgumentError ? throw(storeerror(e, field, j)) : rethrow()
    end
end

#  The value of a parameter of group `j`, which is the `u`th value of the data of the group, where a value of two or
#  more dimensions has the parameters of the name at the index of the field.
function getparam(data::AbstractArray, field, j::Integer, u::Integer)
    value = data[j][u]
    ndims(value) > 1 ? value[field.index] : value
end
function getparam(data::NamedTuple, field, j::Integer, u::Integer)
    value = data[u]
    ndims(value) > 1 ? value[j, field.index] : value[j]
end

#  The values of the array of group `j`, as a vector. The array is the last of the values of a group, whatever its
#  name is, and is a value, and not an array, in a record of an array without axes (NAXIS of 1).
getgroup(data::AbstractArray, field, j::Integer, format::DataFormat) =
    data[j][end] isa AbstractArray ? reshape(data[j][end], :) : [data[j][end]]
getgroup(data::NamedTuple, field, j::Integer, format::DataFormat) =
    reshape(data[end], (format.group, :))[j, :]

#  The number of bytes of the random groups, |BITPIX|/8 × GCOUNT × (PCOUNT + NAXIS2 × ... × NAXISm) (Eq. 4 of the
#  standard), is at most the largest integer, so that the data can be read and indexed.
function verifygroupsize(mankeys::AbstractDict)
    N, bits = get(mankeys, "NAXIS", 0), get(mankeys, "BITPIX", 0)
    sizes = [BigInt(mankeys["NAXIS$j"]) for j = 2:N]
    nbytes = BigInt(abs(bits) ÷ 8) * get(mankeys, "GCOUNT", 0) * (get(mankeys, "PCOUNT", 0) + prod(sizes; init = big(1)))
    nbytes > typemax(Int) && throw(ArgumentError("The random groups are too large: $(abs(bits) ÷ 8) bytes × " *
        "$(get(mankeys, "GCOUNT", 0)) groups × ($(get(mankeys, "PCOUNT", 0)) parameters + $(join(sizes, " × ")) " *
        "values) is more than $(typemax(Int)) bytes."))
end

function verify!(standard::Standard, ::Type{Random}, cards::Cards, mankeys::AbstractDict, reskeys::AbstractDict)
    cards = invoke(verify!, Tuple{Standard, Type{<:AbstractHDU}, Cards, AbstractDict, AbstractDict}, standard, Random, cards,
        mankeys, reskeys)
    #  The keywords that describe the array of a group (Sect. 4.4.2.5), and the keywords of the primary header, which is the
    #  header of random groups
    verifyblank(mankeys, reskeys)
    verifyrandomkeys(reskeys)
    #  A header that is being created does not have the keywords yet, and is arranged when it is created.
    created = !haskey(mankeys, "SIMPLE")
    #  NAXIS1 is 0, and NAXIS2 to NAXIS are the axes of the array of a group. PCOUNT is the number of parameters
    #  and GCOUNT is the number of groups (Sect. 6.1.1).
    verifybitpix(mankeys)
    verifyvalue(mankeys, "NAXIS", 1:MAXAXES, "an integer from 1 to $MAXAXES")
    verifyvalue(mankeys, "NAXIS1", 0:0, "the integer 0")
    verifyaxes(Random, mankeys)
    verifyvalue(mankeys, "PCOUNT", 0:typemax(Int), "non-negative")
    verifyvalue(mankeys, "GCOUNT", 0:typemax(Int), "non-negative")
    created || verifygroupsize(mankeys)
    verifyparamkeys(reskeys, get(mankeys, "PCOUNT", 0))
    verifyparams(reskeys, get(mankeys, "PCOUNT", 0))
    verifycoordinates(standard, cards)
    cards
end

#  :fitsv4 checks the keywords of the coordinates as those of a primary array are, and the other standards only those of the time
#  (verifywcs verifies the time keywords too)
verifytime(::Type{Random}, cards) = nothing
verifycoordinates(::Standard, cards::Cards) = verifytime(cards)
verifycoordinates(::FITSv4, cards::Cards) = verifywcs(cards)

#  GROUPS, PCOUNT, and GCOUNT are anywhere after the NAXISn, in the order of Table 12
mandatory(::Type{Random}, mankeys::AbstractDict) = (header = "random groups", section = "Sect. 6.1.1, Table 12",
    order = "Sects. 4.4.1.1 and 6.1.1", names = "SIMPLE, BITPIX, NAXIS, NAXIS1 of 0, and the NAXISn",
    ordered = ("SIMPLE", "BITPIX", "NAXIS", "NAXISn"), others = ("GROUPS", "PCOUNT", "GCOUNT"))

#  Verify the NAXISn keywords of the shape of the data, which begin at NAXIS2, since NAXIS1 of random groups is 0 (Sect. 6.1.1)
function verifyaxes(::Type{Random}, mankeys::AbstractDict)
    N = get(mankeys, "NAXIS", nothing)
    isnothing(N) && return nothing
    for j = 2:N
        haskey(mankeys, "NAXIS$j") || throw(ArgumentError("NAXIS$j is missing, but NAXIS is $N."))
        verifyvalue(mankeys, "NAXIS$j", 0:typemax(Int), "non-negative")
    end
    for key in sort!(collect(keys(mankeys)))
        m = match(r"^NAXIS(\d+)$", key)
        !isnothing(m) && Base.parse(Int, m[1]) > max(N, 0) && @problem "$key is beyond NAXIS $N, and is not used."
    end
    nothing
end

#  Correct BITPIX and the NAXIS keywords to match the data format. NAXIS1 of random groups is 0, and the shape of the data begins at NAXIS2.
function verifyshape!(::Type{Random}, cards::Cards, mankeys::AbstractDict, format::DataFormat)
    if haskey(mankeys, "BITPIX") && format.type != BITS2TYPE[mankeys["BITPIX"]]
        setindex!(cards, TYPE2BITS[format.type], "BITPIX")
        @warn "BITPIX set to $(TYPE2BITS[format.type])."
    end
    if haskey(mankeys, "NAXIS1") && format.shape != datasize(cards, 2)
        N = length(format.shape) + 1
        setindex!(cards, N, "NAXIS")
        setindex!(cards, 0, "NAXIS1")
        for j = 2:N setindex!(cards, format.shape[j-1], "NAXIS$j") end
        @warn "NAXIS$(2:N) set to $(format.shape)"
    end
    cards
end

function verify!(::Type{Random}, cards::Cards, format::DataFormat,
    mankeys::AbstractDict)

    get(mankeys, "SIMPLE", true) === false && @problem "Random HDU is nonconformant, since SIMPLE is F."
    verifyshape!(Random, cards, mankeys, format)
    if get(mankeys, "GROUPS", true) !== true
        setindex!(cards, true, "GROUPS")
        @warn "GROUPS set to true"
    end
    verifycounts!(cards, mankeys, format)
end

"""
	Base.size(hdu::HDU{Random})

The dimensions of the array of the groups of an HDU of random groups, which are the GCOUNT groups of the first dimension and the NAXISn
of the array of a group (NAXIS2 to NAXIS), so that the size of an HDU whose data are not read yet (see [`fits`](@ref)) is known without reading
them. It is the size of the `data` array of the data. A group that has no axes, which a header with a NAXIS of 1 has, has one value, and the size
is the number of groups, `(GCOUNT,)`.
"""
function Base.size(hdu::HDU{Random})
    cards, groups = getfield(hdu, :cards), tally(getfield(hdu, :data))
    #  (a GCOUNT that is given twice is that of the data)
    (groups in countcopies(cards, "GCOUNT") ? groups : coalesce(keyvalue(cards, "GCOUNT", groups), groups), datasize(cards, 2)...)
end

#  The random groups that are read from a file, memory-mapped (see `mapdata`), whose data are a named tuple of the parameters and the array of a
#  group, in the order of the groups, the array that is read, as the data of a file that is read by `read` are, and the values are those that are read.
#  A field is `MappedField`, whose values are not together in the file, since the groups are, and the parameters that have the same name are the
#  columns of a matrix, `MappedColumns`.
mappable(::Type{Random}) = true
mappable(::Type{Random}, keywds::NamedTuple) = !get(keywds, :record, false)

function mapdata(::Type{Random}, data::LazyArray)
	get(data.keywds, :record, false) && throw(ArgumentError("The data of random groups that are records cannot be mapped."))
	format, fields, scale = data.format, data.fields, get(data.keywds, :scale, true)
	P, G, shape = format.param, format.group, format.shape
	L = P + prod(shape)
	#  The values of the groups, one group in each column: the parameters, and then the array
	values = reshape(mappedvalues(data), L, G)
	names = [field.name for field in fields]
	ndxs = [name => findall(x -> x == name, names) for name in unique(names)]
	#  The values of a field are those that the array that is read has: the undefined values of the array are the raw ones equal to BLANK, and the
	#  physical values have the offsets and the scales of the field
	function mappedfield(k)
		field = fields[k]
		rows = k <= P ? fill(k) : P .+ LinearIndices(shape)
		isempty(shape) && k > P && (rows = fill(L))
		(; value, decode, probe) = fielddecoder(field, scale)
		MappedField(values, rows, G, decode, value, probe, data)
	end
	columns = Any[mappedfield(k) for k = 1:P+1]
	columns = [length(ndx) > 1 ? MappedColumns(Tuple(columns[ndx])) : columns[only(ndx)] for (name, ndx) in ndxs]
	#  The physical values of floating-point stored values have the type of the stored values, so the columns say that they are
	if physicalfloat(fields) && scale
		columns = [ScaledArray(column, length(ndx) > 1 ? [fields[i].scale for i in ndx] : fields[first(ndx)].scale,
			length(ndx) > 1 ? [fields[i].zero for i in ndx] : fields[first(ndx)].zero, format.type)
			for (column, (name, ndx)) in zip(columns, ndxs)]
	end
	(; [Symbol(name) => column for ((name, ndx), column) in zip(ndxs, columns)]...)
end

#  A field of random groups that is read in place from the values of the groups, which are the columns of `values`: the value of the group `g` and
#  the place `I` of the array of the field is the value at the row `rows[I]` of the column `g`. The first dimension is the groups, and the others are
#  those of `rows`, which are the dimensions of the array of a group, or none for a parameter.
struct MappedField{T, N, R, A <: AbstractMatrix{R}, B <: AbstractArray{Int}, F, G, S} <: AbstractArray{T, N}
	values::A
	rows::B
	size::NTuple{N, Int}
	decode::F
	value::G
	source::S
end

function MappedField(values::AbstractMatrix{R}, rows::AbstractArray{Int}, groups::Integer, decode, value, probe::AbstractVector{R}, source) where R
	T = eltype(decode(probe))
	size = (Int(groups), Base.size(rows)...)
	MappedField{T, length(size), R, typeof(values), typeof(rows), typeof(decode), typeof(value), typeof(source)}(values, rows, size, decode, value, source)
end

Base.size(field::MappedField) = field.size

Base.@propagate_inbounds function Base.getindex(field::MappedField{T, N}, I::Vararg{Int, N}) where {T, N}
	@boundscheck checkbounds(field, I...)
	field.value(ntoh(field.values[field.rows[I[2:end]...], I[1]]))
end

#  A slice, of ranges, integers, and colons, is read from the file as an array of the values that are indexed: the groups are the first dimension.
#  The array is made once with the dimensions that the integers do not drop, and each value is put in its place, so that the values are not copied
#  as a block, with the byte order of the file, and in the order of the groups
function Base.getindex(field::MappedField{T, N}, I::Vararg{Union{Colon, Integer, AbstractRange{<:Integer}}, N}) where {T, N}
	ranges = map((i, n) -> i isa Colon ? (1:n) : i isa Integer ? (i:i) : i, I, field.size)
	checkbounds(field, ranges...)
	selected = field.rows[ranges[2:end]...]
	groups = ranges[1]
	dims = Tuple(length(r) for (d, r) in enumerate(ranges) if !(I[d] isa Integer))
	isempty(dims) && return field.value(ntoh(field.values[selected isa AbstractArray ? only(selected) : selected, only(groups)]))
	array = Array{T}(undef, dims)
	rows = selected isa AbstractArray ? vec(selected) : [selected]
	fillgroups!(reshape(array, length(groups), length(rows)), field.values, rows, groups, field.value)
	array
end

#  The values of the groups `groups` at the rows `selected` are put in `out`, whose rows are the groups and whose columns are the rows, in tiles
function fillgroups!(out::AbstractMatrix, values::AbstractMatrix, selected::AbstractVector{<:Integer}, groups::AbstractVector{<:Integer}, value)
	ng, ne = length(groups), length(selected)
	@inbounds for e0 = 1:TILE:ne, g0 = 1:TILE:ng
		for e = e0:min(e0 + TILE - 1, ne)
			r = selected[e]
			for i = g0:min(g0 + TILE - 1, ng)
				out[i, e] = value(ntoh(values[r, groups[i]]))
			end
		end
	end
	out
end

Base.@propagate_inbounds Base.getindex(field::MappedField{T, N}, i::Int) where {T, N} = field[Tuple(CartesianIndices(field)[i])...]
Base.setindex!(field::MappedField, value, I...) = throw(ArgumentError("A mapped field of the data of an HDU is read-only, since its values are " *
	"those of the file. Change a copy of the field, e.g., `collect(field)`."))
Base.Array(field::MappedField{T, N}) where {T, N} = field[ntuple(_ -> Colon(), Val(N))...]
Base.collect(field::MappedField) = Array(field)
Base.copy(field::MappedField) = Array(field)
lazysource(field::MappedField) = field.source

#  The parameters of random groups that have the same name, which are the columns of a matrix of the groups and the parameters, as the matrix that
#  is read is, whose type is that of the matrix of the values of the columns
struct MappedColumns{T, C <: Tuple} <: AbstractMatrix{T}
	columns::C
end

MappedColumns(columns::Tuple) = MappedColumns{promote_type(map(eltype, columns)...), typeof(columns)}(columns)

Base.size(columns::MappedColumns) = (length(first(columns.columns)), length(columns.columns))
Base.@propagate_inbounds function Base.getindex(columns::MappedColumns{T}, i::Int, j::Int) where T
	@boundscheck checkbounds(columns, i, j)
	convert(T, columns.columns[j][i])
end
#  A slice, of ranges, integers, and colons, is the slice of each of the columns that are selected, which is read from the file as that of a field is, and
#  the values have the type of the matrix. The integers drop the dimensions, as they do for an array.
function Base.getindex(columns::MappedColumns{T}, I::Vararg{Union{Colon, Integer, AbstractRange{<:Integer}}, 2}) where T
	ranges = map((i, n) -> i isa Colon ? (1:n) : i isa Integer ? (i:i) : i, I, size(columns))
	checkbounds(columns, ranges...)
	i, j = I
	rows, js = ranges
	if i isa Integer
		values = [convert(T, columns.columns[k][i]) for k in js]
		j isa Integer ? only(values) : values
	else
		array = Matrix{T}(undef, length(rows), length(js))
		for (n, k) in enumerate(js)
			field = columns.columns[k]
			fillgroups!(reshape(view(array, :, n), length(rows), 1), field.values, [field.rows[]], rows, field.value)
		end
		j isa Integer ? vec(array) : array
	end
end

Base.Array(columns::MappedColumns) = columns[:, :]
Base.collect(columns::MappedColumns) = Array(columns)
Base.copy(columns::MappedColumns) = Array(columns)
Base.setindex!(columns::MappedColumns, value, I...) = throw(ArgumentError("The mapped parameters of the data of an HDU are read-only, since " *
	"their values are those of the file. Change a copy of the matrix, e.g., `collect(matrix)`."))
lazysource(columns::MappedColumns) = lazysource(first(columns.columns))

function DataFormat(::Type{Random}, data::Missing, mankeys::Dict{S, V}) where
    {S<:AbstractString, V<:ValueType}

    #  Mandatory keys determine HDU type
    type  = BITS2TYPE[get(mankeys, "BITPIX", 32)]
    shape = datasize(mankeys, 2)
    param = get(mankeys, "PCOUNT", 0)
    group = get(mankeys, "GCOUNT", 0)
    leng  = get(mankeys, "NAXIS", 0) > 0 ? group * (param + prod(shape)) : 0
    #  (THEAP is a keyword of a binary table, so one that is not an integer is not used)
    theap = get(mankeys, "THEAP", 0)
    heap  = param > 0 && isint(theap) ? theap : 0
    DataFormat(type, leng, shape, param, group, heap)
end

#  The fields of the groups: the parameters, which have the names `names` and the keywords PSCALn and PZEROn, and the
#  array, which has the name `array` and the keywords BSCALE and BZERO. Parameters of the same name are numbered. The data of
#  the types of Table 11 (`offset`) have the offset of the type for PZEROn and BZERO if the header has none.
function randomfields(format::DataFormat, reskeys::AbstractDict, names, array::AbstractString; offset::Bool = false)
    type, P, bytes = format.type, format.param, sizeof(format.type)
    #  The zero of data of a physical type of Table 11 is the offset of the type, if the header has none
    zero_ = offset ? OFFSETTYPE[type][2] : 0.0f0
    indices = Dict{String, Int}()
    fields = Vector{RandomField}(undef, P+1)
    k = 0
    for j = 1:P
        name  = String(names[j])
        index = indices[name] = get!(indices, name, 0) + 1
        pzero = offsetzero(type, leastfloat(get(reskeys, "PZERO$j", zero_)))
        scale = leastfloat(get(reskeys, "PSCAL$j", 1.0f0))
        fields[j] = RandomField(name, index, type, k+1:k+bytes, 1, (1,), pzero, scale)
        k += bytes
    end
    leng  = prod(format.shape)
    bzero = leastfloat(get(reskeys,  "BZERO", zero_))
    scale = leastfloat(get(reskeys, "BSCALE", 1.0f0))
    #  The undefined elements of an array of integers are the elements of the value of BLANK (Sect. 4.4.2.5)
    miss  = type in MISSTYPE ? get(reskeys, "BLANK", nothing) : nothing
    fields[end] = RandomField(array, 1, type, k+1:k+leng*bytes, leng, format.shape, bzero, scale, miss)
    widenshared!(fields, indices)
end

#  The type of the physical values of the stored values of a field (see `physical`)
physicaltype(field::RandomField) = typeof(physicalfunction(field.type, field.scale, field.zero)(zero(field.type)))

#  The parameters of one name are summed, to have more precision than a parameter has (Sect. 6.1.2), which the sum of Float32 values does not, so
#  those of a name of which one has floating-point physical values are Float64. `counts` is the number of the parameters of each name. The
#  parameters that are all integers, whose sum is exact, are as they are.
function widenshared!(fields::Vector{RandomField}, counts::AbstractDict)
    any(>(1), values(counts)) || return fields
    floating = Set(fields[j].name for j = 1:length(fields)-1 if counts[fields[j].name] > 1 && physicaltype(fields[j]) <: AbstractFloat)
    for j = 1:length(fields)-1
        field = fields[j]
        field.name in floating || continue
        fields[j] = RandomField(field.name, field.index, field.type, field.slice, field.leng, field.shape, widen64(field.zero),
            widen64(field.scale), field.miss, true)
    end
    fields
end

function FieldFormat(::Type{Random}, format::DataFormat, reskeys::Dict{S, V},
    data::Missing; record::Bool = false, kwds...) where
    {S<:AbstractString, V<:ValueType}

    randomfields(format, reskeys, paramnames(reskeys, format.param), "data")
end

#  The type of the values of the groups, which is the type of the array of the groups, and is the type that BITPIX
#  gives: the parameters and the elements of the array have the same representation (Sect. 6.3 of the standard), so it is
#  an error if a parameter has another type. `values` are the parameters and the array, and `names` their names. The type
#  is the integer of the same size for an unsigned integer or a signed byte (Table 11). A parameter may be a Float64 beside
#  an array of Float32, as it is read (see `checkparamtypes`).
function randomtype(values, names)
    type = nonmissingtype(eltype(values[end]))
    haskey(TYPE2BITS, get(RAWTYPE, type, type)) || throw(ArgumentError("The array $(names[end]) has the type $type, " *
        "but random groups have the types of BITPIX (Table 8): $(join(sort!(string.(collect(keys(TYPE2BITS)))), ", "))."))
    for (j, value) in enumerate(values[1:end-1])
        other = nonmissingtype(eltype(value))
        other == type || (other === Float64 && type === Float32) || throw(mixedtypes(names[j], other, names[end], type))
    end
    #  The stored type of the unsigned integers and the signed bytes of Table 11
    get(RAWTYPE, type, type)
end

mixedtypes(name, type::Type, array, arraytype::Type) = ArgumentError("The parameter $name has the type $type, but the array " *
    "$array has the type $arraytype: the parameters and the array of random groups have the same type, which is BITPIX (Sect. 6.3). " *
    "Convert them to one type.")

#  The type of the stored values of groups that are made with cards of a BITPIX of integers that the BSCALE and BZERO, or a PSCALn and PZEROn, scale, or nothing:
#  floating-point parameters and arrays are then the physical values, which are stored in those integers (Eqs. 3 and 5), and the others are the stored values
function scaledtype(values, mankeys::AbstractDict, reskeys::AbstractDict)
    type = get(BITS2TYPE, get(mankeys, "BITPIX", nothing), Float32)
    type <: Integer || return nothing
    any(value -> value isa ScaledArray, values) && return nothing
    number = length(values) - 1
    scaled = scaling(get(reskeys, "BSCALE", 1), get(reskeys, "BZERO", 0)) ||
        any(j -> scaling(get(reskeys, "PSCAL$j", 1), get(reskeys, "PZERO$j", 0)), 1:sum(paramcount, values[1:number]; init = 0))
    types = map(value -> nonmissingtype(eltype(value)), values)
    scaled && any(T -> T <: AbstractFloat, types) && all(T -> T <: AbstractFloat || get(RAWTYPE, T, T) == type, types) ? type : nothing
end

function DataFormat(type::Type{Random}, data::Union{AbstractArray, Tuple, NamedTuple}, mankeys::AbstractDict, reskeys::AbstractDict)
    group = data isa AbstractArray ? (isempty(data) || data isa ScaledRecords ? nothing : Tuple(data[1])) : Tuple(data)
    stored = isnothing(group) ? nothing : scaledtype(collect(Any, group), mankeys, reskeys)
    isnothing(stored) && return DataFormat(type, data, mankeys)
    group_ = data isa AbstractArray ? length(data) : size(data[end], 1)
    shape = data isa AbstractArray ? size(data[1][end]) : size(data[end])[2:end]
    param = sum(paramcount, group[1:end-1]; init = 0)
    DataFormat(stored, group_*(param + prod(shape)), shape, param, group_, 0)
end

#  A parameter that is a Float64 beside an array of Float32 is one that is read as a Float64 (see `randomfields`), which has a PZEROn that is not 0, or
#  a PSCALn that is a Float64, or shares its name, or it is a ScaledArray, which has them. The values of another would lose precision without a sign of
#  it when they are written, so it is an error. `values` are the parameters of the data, or of a group.
function checkparamtypes(format::DataFormat, fields::Vector{RandomField}, values)
    format.type === Float32 || return nothing
    k = 0
    for value in values
        n = paramcount(value)
        if !(value isa ScaledArray) && nonmissingtype(eltype(value)) === Float64
            all(field -> field.wide || physicaltype(field) === Float64, view(fields, k+1:k+n)) ||
                throw(mixedtypes(fields[k+1].name, Float64, fields[end].name, format.type))
        end
        k += n
    end
end

#  The data of a type of Table 11, which are the stored values with the offset
offsetdata(array) = haskey(RAWTYPE, nonmissingtype(eltype(array)))

#  The number of parameters of a value of the data. The parameters of one name are the columns of a matrix, with a row for each
#  group or, in a record, one row (Sect. 6.1.2 of the standard), and any other value is one parameter.
paramcount(value) = value isa AbstractArray && ndims(value) > 1 ? size(value, 2) : 1

#  The names of the parameters, which are the names of the values, as many as the parameters they have
valuenames(names, values) = reduce(vcat, [fill(name, paramcount(value)) for (name, value) in zip(names, values)]; init = String[])

#  The names of the values of a group, which are the keys of a named tuple, and param1, param2, ... and data otherwise
function groupnames(group::NamedTuple)
    String.(keys(group))
end
function groupnames(group::Tuple)
    [["param$j" for j = 1:length(group)-1]; "data"]
end

function DataFormat(::Type{Random}, data::AbstractArray,
    mankeys::Dict{S, V}) where {S<:AbstractString, V<:ValueType}

    #  Determine format from data: every group has the parameters and an array of the same size and the same type
    isempty(data) && throw(ArgumentError("The data have no groups, which do not say the size of the arrays of the groups. Use a named " *
        "tuple of columns, whose array has the groups along its first axis (Sect. 6.1.1)."))
    names = groupnames(data[1])
    shape = size(data[1][end])
    for (g, group) in enumerate(data)
        length(group) == length(names) || throw(ArgumentError("Group $g has $(length(group)) values, but group 1 " *
            "has $(length(names)): the parameters and the array of each group are the same."))
        size(group[end]) == shape || throw(ArgumentError("The array of group $g has the size $(size(group[end])), " *
            "but that of group 1 has the size $shape."))
        for (j, value) in enumerate(Tuple(group)[1:end-1])
            value isa AbstractArray && !(ndims(value) == 2 && size(value, 1) == 1) && throw(ArgumentError(
                "The parameter $(names[j]) of group $g must be a number, or a matrix of one row for the parameters of its " *
                "name, but it has the size $(size(value))."))
        end
        randomtype(collect(group), names)
    end
    type  = randomtype(collect(data[1]), names)
    param = sum(paramcount, Tuple(data[1])[1:end-1]; init = 0)
    group = length(data)
    heap  = 0
    leng  = group*(param + prod(shape))
    DataFormat(type, leng, shape, param, group, heap)
end

function FieldFormat(::Type{Random}, format::DataFormat, reskeys::Dict{S, V},
    data::AbstractArray; kwds...) where {S<:AbstractString, V<:ValueType}

    #  The names of the parameters are the keys of the records, or the PTYPEn keywords
    names = data[1] isa NamedTuple ? [valuenames(groupnames(data[1])[1:end-1], Tuple(data[1])[1:end-1]); groupnames(data[1])[end]] :
        [paramnames(reskeys, format.param); "data"]
    fields = randomfields(format, reskeys, names[1:end-1], names[end]; offset = offsetdata(data[1][end]))
    #  The records of a ScaledRecords have the scales and the zeros of their parameters
    data isa ScaledRecords || foreach(group -> checkparamtypes(format, fields, Tuple(group)[1:end-1]), data)
    fields
end

function DataFormat(::Type{Random}, data::U, mankeys::Dict{S, V}) where
    {U<:Union{Tuple, NamedTuple}, S<:AbstractString, V<:ValueType}

    #  Determine format from data: the first axis of the array, and each parameter, is the groups
    names = groupnames(data)
    array = data[end]
    array isa AbstractArray && ndims(array) >= 1 || throw(ArgumentError(
        "The last value of random groups, $(names[end]), must be an array, with the groups along its first axis."))
    group = size(array, 1)
    for j = 1:length(data)-1
        data[j] isa AbstractArray && size(data[j], 1) == group || throw(ArgumentError(
            "The parameter $(names[j]) must have a value for each of the $group groups of the array $(names[end])."))
        ndims(data[j]) <= 2 || throw(ArgumentError("The parameter $(names[j]) must be a vector, or a matrix with a row " *
            "for each group, and a column for each of the parameters of its name, but it has $(ndims(data[j])) dimensions."))
    end
    type  = randomtype(collect(data), names)
    shape = size(array)[2:end]
    param = sum(paramcount, Tuple(data)[1:end-1]; init = 0)
    heap  = 0
    leng  = group*(param + prod(shape))
    DataFormat(type, leng, shape, param, group, heap)
end

function FieldFormat(::Type{Random}, format::DataFormat, reskeys::Dict{S, V},
    data::U; record::Bool = false, kwds...) where {U<:Union{Tuple, NamedTuple},
    S<:AbstractString, V<:ValueType}

    names = data isa NamedTuple ? [valuenames(groupnames(data)[1:end-1], Tuple(data)[1:end-1]); groupnames(data)[end]] :
        [paramnames(reskeys, format.param); "data"]
    fields = randomfields(format, reskeys, names[1:end-1], names[end]; offset = offsetdata(data[end]))
    checkparamtypes(format, fields, Tuple(data)[1:end-1])
    fields
end

function createcards!(::Type{Random}, format::DataFormat,
    fields::Vector{RandomField}, cards::Cards; kwds...)

    P = format.param
    #  Include PTYPE cards if any value is not an empty string
    named = any(!isempty(field.name) for field in fields[1:P])
    ptype = named ? ["PTYPE$j" => String(fields[j].name) for j = 1:P] : Pair{String, Any}[]
    offsetcards!(arrangecards!(cards, ["SIMPLE" => true; shapekeys(Random, format);
        "GROUPS" => true; "PCOUNT" => P; "GCOUNT" => format.group; ptype]), fields)
end

#  The PZEROn and BZERO cards of the offset convention of Table 11, if the header does not have them.
function offsetcards!(cards::Cards, fields::Vector{RandomField})
    for (j, field) in enumerate(fields)
        key = j < length(fields) ? "PZERO$j" : "BZERO"
        if !isnothing(offsettype(field.type, field.scale, field.zero)) && !haskey(cards, key)
            push!(cards, Card(key, OFFSETTYPE[field.type][2]))
        end
    end
    cards
end

function createdata(::Type{Random}, format::DataFormat,
    fields::Vector{RandomField}; record::Bool = false, kwds...)
    #  Create arrays of zeros of type BITPIX: a value for each parameter of a group, and the array of a group, which is
    #  the last field and has the groups along its first axis.
    if format.group > 0
        names = [Symbol(f.name) for f in fields]
        if record
            data = [(; [name => (f === fields[end] ? (isempty(f.shape) ? zero(f.type) : zeros(f.type, f.shape)) :
                zero(f.type)) for (name, f) in zip(names, fields)]...) for k=1:format.group]
        else
            data = (; [name => (f === fields[end] ? zeros(f.type, (format.group, f.shape...)) :
                zeros(f.type, format.group)) for (name, f) in zip(names, fields)]...)
        end
    else
        data = missing
    end
    data
end


#  The PSCALn, PZEROn, BSCALE, and BZERO cards of the parameters and the array that are the physical values of floating-point stored
#  values, which have the scale and the zero of the data
function scalecards!(::Type{Random}, cards::Cards, data::ScaledRecords)
    P = length(data.scales) - 1
    for k = 1:P
        setscalecard!(cards, "PSCAL$k", data.scales[k], 1)
        setscalecard!(cards, "PZERO$k", data.zeros[k], 0)
    end
    setscalecard!(cards, "BSCALE", data.scales[end], 1)
    setscalecard!(cards, "BZERO", data.zeros[end], 0)
end
function scalecards!(::Type{Random}, cards::Cards, data::NamedTuple)
    values = Tuple(data)
    k = 0
    for value in values[1:end-1]
        for j = 1:paramcount(value)
            k += 1
            value isa ScaledArray || continue
            setscalecard!(cards, "PSCAL$k", scaleof(value, j), 1)
            setscalecard!(cards, "PZERO$k", zeroof(value, j), 0)
        end
    end
    if values[end] isa ScaledArray
        setscalecard!(cards, "BSCALE", scaleof(values[end]), 1)
        setscalecard!(cards, "BZERO", zeroof(values[end]), 0)
    end
    cards
end

#  The keywords that are in the primary header only (Sects. 4.4.2.1 and 4.4.2.6, and App. K), which the header of random groups is:
#  EXTEND and BLOCKED are logicals, and INHERIT must not appear.
function verifyrandomkeys(reskeys::AbstractDict)
    haskey(reskeys, "INHERIT") && @problem "INHERIT must not appear in the primary header (Appendix K). It is read as it is."
end

#  The keywords BITPIX and NAXIS, and NAXISn of the shape of the data of random groups, whose NAXIS1 is 0, and whose axes begin at NAXIS2
function shapekeys(::Type{Random}, format::DataFormat)
    required = Pair{String, Any}["BITPIX" => TYPE2BITS[format.type], "NAXIS" => length(format.shape) + 1, "NAXIS1" => 0]
    for (j, n) in enumerate(format.shape) push!(required, "NAXIS$(j+1)" => n) end
    required
end

#  The axes of the data that are shown begin at NAXIS2, since NAXIS1 of random groups is 0
firstaxis(::Type{Random}) = 2

#  The type of random groups for the comparison of the names of the HDUs, which are not equivalent to an IMAGE extension
primarytype(::Type{Random}) = "GROUPS"

#  Name the parameters and the data of random groups that are given as a tuple, or as a vector of tuples, of the parameters followed by the data
function namedata(::Type{Random}, data::Tuple, fields, format::DataFormat)
    (; [Symbol(fields[j].name) => data[j] for j ∈ 1:format.param]..., data = data[end])
end
function namedata(::Type{Random}, data::AbstractArray{<:Tuple}, fields, format::DataFormat)
    [(; [Symbol(fields[j].name) => data[k][j] for j ∈ 1:format.param]..., data = data[k][end]) for k ∈ 1:format.group]
end

#  cfitsio takes the counts of the groups in upper case only
lowered(::Type{Random}) = ("GCOUNT", "PCOUNT")
deceived(::Type{Random}) = ("GROUPS",)
