####    Scaling and the undefined values of the arrays of the HDUs

#  These functions are of the values of an array, and not of an HDU: each type of HDU that has an array of numbers, i.e., the primary
#  HDU, the IMAGE extension, and random groups, has its own field type and its own functions of the scale of the array, which
#  use them

#  The types of the values of the arrays of the HDUs, which BITPIX gives (Table 8 of the standard)
const BITS2TYPE = Dict(8 => UInt8, 16 => Int16, 32 => Int32, 64 => Int64,
	-32 => Float32, -64 => Float64)
const TYPE2BITS = Dict(UInt8 => 8, Int16 => 16, Int32 => 32, Int64 => 64,
	Float32 => -32, Float64 => -64)

#  The valid values of BITPIX
const BITPIXVALUES = (8, 16, 32, 64, -32, -64)

const MISSTYPE = (UInt8, Int16, Int32, Int64)
#  The unsigned integers and the signed bytes are stored as the integers of the same size with an offset in
#  BZERO (Table 11 of the standard): the type of the array => the type of the physical values and BZERO.
const OFFSETTYPE = Dict(Int16 => (UInt16, 2^15), Int32 => (UInt32, 2^31), Int64 => (UInt64, UInt64(2)^63),
	UInt8 => (Int8, -2^7))
#  The type of the array of the physical type, which is the key of OFFSETTYPE
const RAWTYPE = Dict(physical => raw for (raw, (physical, _)) in OFFSETTYPE)

"""
    scaled(data, scale, zero)

Return `zero + scale*data`. The type of the result is the promotion of the types of `data`,
`scale` and `zero` (a Float32 for 32-bit integer data and a Float32 `scale`, say), but the
operands are converted to at least a Float64 before the multiplication and the addition, which
`muladd` fuses into a single rounding where the hardware allows it. A Float32 product would
otherwise round the stored integers to 24 bits (e.g., a `UInt32` stored as `Int32` with `TZERO`
2147483648 and a Float32 `TSCAL` of 1).
"""
function scaled(data, scale, zero)
	T = promote_type(typeof(scale), typeof(zero), nonmissingtype(eltype(data)))
	W = promote_type(T, Float64)
	#  An undefined value stays undefined
	f(x) = ismissing(x) ? missing : T(muladd(W(scale), W(x), W(zero)))
	convertvalues(f, data, T)
end

#  The values `f.(data)`, which have the type `T`. The element type of the values of data that may be undefined is `Union{Missing, T}`, even if
#  all of the values are undefined, whose broadcast would have the type Missing, which does not say the type of the data, so that they could
#  not be set, or written again
convertvalues(f, data, ::Type) = f.(data)
function convertvalues(f, data::AbstractArray{>:Missing}, ::Type{T}) where T
	values = similar(data, Union{Missing, T})
	values .= f.(data)
end

"""
    setmissing(data, miss)

Return `data` with `missing` in place of the raw values equal to `miss`, the value of the BLANK or
TNULLn keyword (Sects. 4.4.2.5 and 7.3.2 of the standard). The comparison is made before any scaling.
The result has the element type `Union{T, Missing}`, whether or not a value is equal to `miss`, and
`data` itself is returned when `miss` is `nothing`.
"""
setmissing(data, ::Nothing) = data
setmissing(value::Real, miss::Integer) = value == miss ? missing : value
function setmissing(data::AbstractArray{T}, miss::Integer) where T
	#  One pass, which does not make a mask of the values that are equal to `miss`
	out = Array{Union{T, Missing}}(undef, size(data))
	for (i, x) in enumerate(data)
		@inbounds out[i] = x == miss ? missing : x
	end
	out
end

"""
    unsetmissing(data, miss, type)

Return `data` with `miss` in place of `missing`, as raw values of `type`: the inverse of
[`setmissing`](@ref). Data of a floating-point `type` has no BLANK or TNULLn keyword, and the undefined
value is `NaN` (Sect. 4.4.2.5). It is an `ArgumentError` if `data` has a `missing` value but no `miss`
is given for an integer `type`.
"""
unsetmissing(data, miss, type::Type) = data
function unsetmissing(data::AbstractArray{>:Missing}, miss, type::Type)
	any(ismissing, data) || return type.(data)
	type.(coalesce.(data, undefinedvalue(type, miss)))
end
function unsetmissing(value::Missing, miss, type::Type)
	undefinedvalue(type, miss)
end

function undefinedvalue(type::Type{<:AbstractFloat}, miss)
	type(NaN)
end
#  A complex value is undefined if either of its parts is a NaN (Sect. 7.3.3.1)
undefinedvalue(type::Type{<:Complex}, miss) = type(NaN, NaN)
function undefinedvalue(type::Type, miss)
	isnothing(miss) && throw(ArgumentError(
		"missing values cannot be written without a BLANK or TNULLn keyword"))
	typemin(type) <= miss <= typemax(type) || throw(ArgumentError("missing values cannot be written, since the BLANK or " *
		"TNULLn, $miss, is not a value of the $type data, from $(typemin(type)) to $(typemax(type))"))
	type(miss)
end

#  The type of the physical values of an array of the stored type `type` that has the offset BZERO of Table 11 of
#  the standard and the default BSCALE, i.e., a UInt16 for an Int16 and a BZERO of 32768, or nothing.
function offsettype(type::Type, scale::Real, zero::Real)
    haskey(OFFSETTYPE, type) && scale == 1 && zero == OFFSETTYPE[type][2] ? OFFSETTYPE[type][1] : nothing
end

#  The value of the other type of the offset convention: the stored value for the physical value, and the physical
#  value for the stored value. The offset is a flip of the most significant bit.
offsetvalue(::Missing, ::Type) = missing
function offsetvalue(x::Integer, ::Type{T}) where T<:Integer
    U = unsigned(typeof(x))
    reinterpret(T, reinterpret(U, x) ⊻ (one(U) << (8sizeof(U) - 1)))
end

#  The type of the stored values of data of the element type `type`, which is a type of BITPIX (Table 8 of the standard), or a physical
#  type of the offsets of Table 11, e.g., an Int16 for a UInt16. Another type cannot be stored in an array of an HDU.
function storedtype(type::Type)
    stored = get(RAWTYPE, type, type)
    haskey(TYPE2BITS, stored) || throw(ArgumentError("The data have the element type $type, but the data of an array of an HDU " *
        "have one of the types of BITPIX (Table 8): $(join(sort!(string.(collect(keys(TYPE2BITS)))), ", ")), or the " *
        "physical types of Table 11: $(join(sort!(string.(collect(keys(RAWTYPE)))), ", "))."))
    stored
end

#  The type of the stored values of the array `data` that is made with cards of a BITPIX of integers, `bitpix`, that a BSCALE and a BZERO scale: floating-point data
#  are the physical values, which are stored in those integers (Eq. 3 of the standard), as the data that are read from such an array are. A `ScaledArray` is of
#  floating-point stored values
function storedtype(data::AbstractArray, bitpix, scale, zero)
    type = storedtype(nonmissingtype(eltype(data)))
    type <: AbstractFloat && get(BITS2TYPE, bitpix, type) <: Integer && scaling(scale, zero) ? BITS2TYPE[bitpix] : type
end

#  An array of an HDU has from 1 to 999 axes (Sects. 3.3.2 and 4.4.1.1): an array that has no axes, e.g., `fill(3)`, has a value, but an HDU whose NAXIS
#  is 0 has no data, so its value would be lost, and the data of an HDU that has none are `missing`.
function checkaxes(data::AbstractArray)
    ndims(data) == 0 && throw(ArgumentError("The data are an array that has no axes, which has a value, but the data of an HDU that has no axes " *
        "(NAXIS 0) are missing (Sect. 4.4.1.1). Use an array that has an axis, e.g., `[value]`, or `missing`."))
    ndims(data) <= MAXAXES || throw(ArgumentError("The data have $(ndims(data)) axes, but an array of an HDU has " *
        "from 0 to $MAXAXES axes (Sects. 3.3.2 and 4.4.1.1)."))
    nothing
end

#  An N-dimensional array of zeros of the type of BITPIX, or missing if the data has no axes.
zerosarray(format::DataFormat) = length(format.shape) > 0 ? zeros(format.type, format.shape) : missing

#  The physical values of the stored values `data` of the type `type`, which are the values of the offset convention of Table 11 of the
#  standard, or the stored values if the scale is 1 and the zero is 0 (Eq. 3 of the standard), so the integers are exact, or the scaled
#  values. The scaled values of integers of 4 or more bytes, and of integers that have a large zero, have at least the precision of a Float64
#  (see `iswide`), since a Float32 holds the integers exactly up to 2^24 only.
function physical(data, type::Type, scale::Real, zero::Real)
    T = offsettype(type, scale, zero)
    isnothing(T) || return convertvalues(offsetfunction(T), data, T)
    scale == 1 && zero == 0 && return data
    iswide(type, zero) && ((scale, zero) = widen64.((scale, zero)))
    scaled(data, scale, zero)
end

#  Do the physical values of integers of the type `type` that have the zero `zero` need the precision of a Float64? Those of 4 or more bytes do, and so
#  do those whose zero is so large that a Float32 does not hold the sum with a 16-bit integer exactly. `widen64` is the value in at least that precision
iswide(type::Type, zero::Real) = type <: Integer && (sizeof(type) >= 4 || abs(zero) > 2^23)
widen64(value::Real) = convert(promote_type(typeof(value), Float64), value)

#  The zero of a column of a binary table, or of a parameter of random groups, whose stored values are of the type `type`. A Float32 (or ComplexF32)
#  that has a zero that is not 0 is scaled as a Float64, since a large zero and a small stored value do not have a sum that is a Float32, e.g., a
#  date whose Julian day is the TZEROn or PZEROn. An image and the array of random groups are not widened.
offsetzero(type::Type, zero) = type <: Union{Float32, ComplexF32} && zero isa Real && zero != 0 ? widen64(zero) : zero

#  The function of one stored value of the type `type` to its physical value, which is the value that `physical` gives for each value of an array of the
#  type, with the same type: the value of the offset convention of Table 11, the stored value if the scale is 1 and the zero is 0, or the scaled
#  value (Eq. 3), which is the value that `scaled` gives. A mapped array reads the values that it is indexed by.
function physicalfunction(::Type{T}, scale::Real, zero::Real) where T
    O = offsettype(T, scale, zero)
    isnothing(O) || return offsetfunction(O)
    scale == 1 && zero == 0 && return identity
    iswide(T, zero) && ((scale, zero) = widen64.((scale, zero)))
    S = promote_type(typeof(scale), typeof(zero), T)
    scalefunction(S, promote_type(S, Float64), scale, zero)
end

#  The functions of the values of a mapped array are made with the types as type parameters, so that the types are known when a value is read: a closure
#  that captures a type, which is a value of the function that makes it, calls the type by dispatch at run time for each value, which takes 400 times as long
offsetfunction(::Type{O}) where O = x -> offsetvalue(x, O)
scalefunction(::Type{S}, ::Type{W}, scale, zero) where {S, W} = x -> S(muladd(W(scale), W(x), W(zero)))

#  The function of a stored value of the type `type` to the value of the array, which is `value`, the physical value of the stored value, or `missing` if the
#  stored value is the integer `miss` of BLANK or TNULLn, which is a value of the type (Sects. 4.4.2.5 and 7.3.2)
function undefinedfunction(value, type::Type, miss)
    miss isa Integer && typemin(type) <= miss <= typemax(type) ? blankfunction(value, type(miss)) : value
end
blankfunction(value, blank) = x -> x == blank ? missing : value(x)

#  The stored value of a physical value, which is (value - BZERO)/BSCALE (Eq. 3 of the standard), rounded to the
#  nearest integer for integer data of the type `type`. An undefined value, which is missing, or NaN for integer data that has a BLANK,
#  `miss`, is missing. The stored value is checked, if `strict` is true, by applying the scale and the zero to it, with muladd, which
#  must give the physical value again: exactly for integer data, whose stored value is rounded, and to the precision
#  of the type for floating-point data. A value that cannot be stored without a change is an error.
#  The keywords of the scale and the zero, which are named in an error, are BSCALE and BZERO unless `keys` are given.
storedvalue(::Missing, type::Type, scale::Real, zero::Real, miss, strict::Bool = true; keys = ("BSCALE", "BZERO"), blank = "BLANK") = missing
function storedvalue(x::Real, type::Type, scale::Real, zero::Real, miss, strict::Bool = true; keys = ("BSCALE", "BZERO"), blank = "BLANK")
    if isnan(x)
        type <: AbstractFloat && return type(x)
        isnothing(miss) && throw(ArgumentError(
            "NaN cannot be written as integer data that does not have a BLANK keyword."))
        return missing
    end
    scale == 0 && throw(ArgumentError(
        "The values cannot be written as stored values, since $(keys[1]) is 0."))
    W = promote_type(typeof(scale), typeof(zero), Float64)
    value = (W(x) - W(zero)) / W(scale)
    if type <: AbstractFloat
        stored = type(value)
    else
        rounded = round(value)
        typemin(type) <= rounded <= typemax(type) || throw(ArgumentError(
            "The value $x is not in the range of the $type data that $(keys[1]) $scale and $(keys[2]) " *
            "$zero describe: its stored value $rounded is not from $(typemin(type)) to $(typemax(type))."))
        stored = type(rounded)
    end
    if strict && isfinite(x)
        #  The physical value of the stored value, in the type of the value, as the data are read
        again = muladd(W(scale), W(stored), W(zero))
        again = x isa AbstractFloat ? typeof(x)(again) : again
        same = type <: AbstractFloat ? isapprox(again, x; rtol = eps(type)) : again == x
        same || throw(ArgumentError(
            "The value $x cannot be stored as $type data with $(keys[1]) $scale and $(keys[2]) $zero: " *
            "the nearest stored value, $stored, is the value $again. Use strict = false to write the stored value."))
    end
    checkblank(stored, miss, blank, x; strict)
end

#  A stored value that is the integer BLANK or TNULLn, `miss`, is the undefined value, which is read as `missing` (Sects. 4.4.2.5 and 7.3.2), so a value of
#  the data that is not missing and is stored as `miss` would be lost. `checkblank` returns the stored value, or the array of stored values, and it is an error
#  if one of them is `miss`, unless `strict` is false. `original` is the value, or the array of values, that they are stored from, and `blank` is the name of
#  the keyword, for the message.
checkblank(stored, miss, blank::AbstractString, original = stored; strict::Bool = true) = stored
function checkblank(stored::Union{Integer, Missing}, miss::Integer, blank::AbstractString, original = stored; strict::Bool = true)
    strict && !ismissing(stored) && stored == miss && throw(blankerror(original, stored, miss, blank))
    stored
end
function checkblank(stored::AbstractArray, miss::Integer, blank::AbstractString, original = stored; strict::Bool = true)
    strict || return stored
    for (x, v) in zip(original, stored)
        !ismissing(v) && v == miss && throw(blankerror(x, v, miss, blank))
    end
    stored
end

function blankerror(original, stored, miss, blank::AbstractString)
    value = isequal(original, stored) ? "The value $stored" : "The value $original is stored as $stored, which"
    ArgumentError("$value is the undefined value ($blank $miss), so it would be read as missing. Use missing for an undefined value, or " *
        "strict = false to write the value.")
end

#  The stored values of 64-bit data that are scaled are computed from the physical values, which are rounded to a Float64 (or are the Float64 of an Int64 that has
#  more than 53 bits), so they may differ from the stored values that were read in the last bits: the data that are read and written again are not the same
#  bytes, which a read with `scale = false` gives. A write says so once, if its values are checked (`strict`), in the task-local flag of the write.
const INEXACTWARNED = :fitsfiles_inexactwarned
function warninexact(type::Type, scale::Real, zero::Real; strict::Bool = true)
    (strict && type in (Float64, Int64, ComplexF64) && !(scale == 1 && zero == 0)) || return
    warned = get(task_local_storage(), INEXACTWARNED, nothing)
    warned isa Ref{Bool} && (warned[] ? (return) : (warned[] = true))
    @warn "The stored values of 64-bit data are computed from the physical values, (value - zero)/scale, which are rounded, so the stored values that " *
        "are written may differ from the stored values that were read in the last bits. Read the data with scale = false to write the stored values as they are."
end

#  The stored values of the data, which are the values of the type `type` of the HDU (BITPIX): the data that are the
#  physical values of the offset convention of Table 11 are the stored values with the offset, and the data of
#  another type are the physical values that are read with the scale and the zero, so they are inverted. The data of the
#  type of the HDU are the stored values, even when the scale and the zero are not 1 and 0, i.e., they were read unscaled, unless the
#  array is a `ScaledArray`, which is the physical values of floating-point stored values.
function storedvalues(data::AbstractArray, type::Type, scale::Real, zero::Real, miss; strict::Bool = true, keys = ("BSCALE", "BZERO"),
    blank::AbstractString = "BLANK")
    kind = nonmissingtype(eltype(data))
    offset = offsettype(type, scale, zero)
    if !isnothing(offset) && kind == offset
        checkblank(offsetvalue.(data, type), miss, blank, data; strict)
    elseif data isa ScaledArray
        #  The data are the physical values of the scale and the zero that they have, which are those of the header
        (data.scale, data.zero) == (scale, zero) || throw(ArgumentError("The scale and the zero of the data, " *
            "$(data.scale) and $(data.zero), are not the BSCALE and the BZERO of the header, $scale and $zero."))
        warninexact(type, scale, zero; strict)
        map(x -> storedvalue(x, type, scale, zero, miss, strict; keys, blank), data)
    elseif kind != type
        warninexact(type, scale, zero; strict)
        map(x -> storedvalue(x, type, scale, zero, miss, strict; keys, blank), data)
    else
        #  The values of the type of the HDU are the stored values, so a value that is the undefined value is a value that was meant to be one, unless the
        #  data have the undefined value, `missing`, which says that the values are not
        Missing <: eltype(data) ? checkblank(data, miss, blank; strict) : data
    end
end

#  Set the card of the key to the value of the scale or the zero of the data, which the header has, if it is not the default value
#  and the header does not have it. A value that the header has and is not the value of the data is set, with a warning.
function setscalecard!(cards::Cards, key::AbstractString, value::Number, default::Number)
    if haskey(cards, key)
        cards[key] == value || (cards[key] = value; @warn "$key set to $value, the value of the scale of the data.")
    elseif value != default
        push!(cards, Card(key, value))
    end
    cards
end

####    Utility functions
"""
	leastfloat(real::Union{Real, Nothing})

Convert an integer to a float type that holds it exactly: a Float32 or a Float64 for a 32-bit integer, a
Float64 or a BigFloat for a 64-bit integer, and otherwise a BigFloat. A Float32 holds every integer up to
2^24 only, so that a BZERO or a TZEROn of 100000001 is a Float64. A value that is not an integer is returned
as it is.
"""
function leastfloat(value::Integer)
	types = typemin(Int32) <= value <= typemax(Int32) ? (Float32, Float64) :
		typemin(Int64) <= value <= typemax(Int64) ? (Float64,) : ()
	i = findfirst(T -> T(value) == value, types)
	isnothing(i) ? BigFloat(value) : types[i](value)
end
leastfloat(value) = value
