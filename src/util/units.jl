#  ASCII names of the units that are not ASCII or are named differently in the FITS standard
#  (Tables 3 and 4), and of the prefixes, that are the keys of the Unitful abbreviations.
const FITS_UNIT_NAMES = Dict(
	"Å" => "Angstrom", "°" => "deg", "Ω" => "Ohm", "″" => "arcsec", "′" => "arcmin",
	"M⊙" => "solMass", "L⊙" => "solLum", "R⊙" => "solRad", "ly" => "lyr", "hr" => "h",
	"minute" => "min", "Gauss" => "G", "μ" => "u", "µ" => "u")

"""
	formunit(unit[, ufmt])

Return the ASCII string of a unit in the FITS standard (Sect. 4.3). The style of the string is
`ufmt`, which has three characters: the separator of the units, a space, `.`, or `*`; `/` if
a unit with a negative power follows a slash, or `-` if it has the negative power; and the style
of a power, `d` for digits following the unit, `^`, or `*` for `**`. The default is ` -d`.
"""
formunit(unit::Unitful.Units, ufmt::AbstractString = "") =
	joinunits([(fitsname(f), Rational(f.power)) for f in typeof(unit).parameters[1]], ufmt)

#  Whether two units are the same unit, and not only equal, so that the units string of the one is that of the other. The
#  extension of a backend adds the methods for its units.
sameunit(a, b) = a === b

#  The units string of a card, which is the string that it is read or made with while its units are those of the string, so that
#  e.g. `a` is not written as `yr`, and otherwise the name of the units in the style of the card.
unitimage(units, format) = sameunit(units, format.unit) ? format.utext : formunit(units, format.ufmt)

#  Join the names and the powers of units in the style of the units.
function joinunits(factors::AbstractVector, ufmt::AbstractString = "")
	sep, div, pow = isempty(ufmt) ? (' ', '-', 'd') : (ufmt[1], ufmt[2], ufmt[3])
	numer = filter(f -> f[2] > 0, factors)
	denom = filter(f -> f[2] < 0, factors)
	if div == '/' && !isempty(numer) && !isempty(denom)
		#  The units with negative powers follow a slash.
		join(formfactor.(numer, pow), sep) * join(["/" * formfactor((name, -power), pow)
			for (name, power) in denom])
	else
		join(formfactor.(factors, pow), sep)
	end
end

#  The style of a unit string, which is the format that is used to write the string again.
function unitstyle(text::AbstractString)
	stars = replace(text, "**" => "")
	(occursin('.', text) ? '.' : occursin('*', stars) ? '*' : ' ') * (occursin('/', text) ? '/' : '-') *
		(occursin("**", text) ? '*' : occursin('^', text) ? '^' : 'd')
end

#  The standard has no affine units, e.g., degrees Celsius.
formunit(unit::Unitful.AffineUnits, ufmt::AbstractString = "") =
	throw(ArgumentError("The affine unit $unit has no FITS name."))

formunit(::Nothing, ufmt::AbstractString = "") = ""

#  The common and natural logarithms of a unit, log(x) and ln(x) of Table 6, are levels of Unitful whose reference is x, e.g., 2.5 [log(Hz)] is
#  2.5 dex relative to 1 Hz, i.e., 10^2.5 Hz. The reference is declared a ratio of powers, so that Unitful applies no factor of a quantity that
#  is the root of a power, and takes any dimension. exp(x) has no unit: it is not a level.
const LOGSCALES = (log = Unitful.LogInfo{:Dex, 10, 1}, ln = Unitful.LogInfo{:Lne, ℯ, 1})
const LogScales = Union{Unitful.LogInfo{:Dex, 10, 1}, Unitful.LogInfo{:Lne, ℯ, 1}}

#  The unit of the logarithm of the scale `scale` of the unit `argument`, or nothing for a backend that has none
levelunit(::Val, scale, argument) = nothing
function levelunit(::Val{:Unitful}, scale, argument::Union{Unitful.Units, Unitful.Quantity})
	reference = Unitful.IsRootPowerRatio{false}(argument isa Unitful.Units ? 1 * argument : argument)
	Unitful.MixedUnits{Unitful.Level{scale, reference}}()
end

formunit(::Unitful.MixedUnits{Unitful.Level{L, S}, typeof(Unitful.NoUnits)}, ufmt::AbstractString = "") where {L <: LogScales, S} =
	(L === LOGSCALES.log ? "log(" : "ln(") * formunit(Unitful.unit(Unitful.unwrap(S)), ufmt) * ")"

#  A level of the logarithm of a unit is its logarithm, with the unit log(x) or ln(x)
splitunits(value::Unitful.Level{L, S}) where {L <: LogScales, S} = (Unitful.ustrip(value), Unitful.MixedUnits{Unitful.Level{L, S}}())

#  A parsed unit is a unit of a backend. The extension of a backend adds the methods for its units.
isunit(::Any) = false
isunit(::Unitful.Units) = true
#  A logarithm of a unit that has a scale factor is not a unit of a card, as the unit itself is not
isunit(::Unitful.MixedUnits{Unitful.Level{L, S}}) where {L <: LogScales, S} = isone(Unitful.ustrip(Unitful.unwrap(S)))

#  The backend of the `units` keyword of the parsers, which is `true` for Unitful, `false` for no units,
#  or the module of a backend.
unitsbackend(units::Bool) = units ? Unitful : nothing
unitsbackend(units::Module) = units

#  The units of the writers of a card format, where no units are missing.
unitstring(::Nothing, ufmt::AbstractString = "") = missing
unitstring(unit, ufmt::AbstractString = "") = formunit(unit, ufmt)

#  The FITS name of a Unitful unit, which has a prefix and an abbreviation.
function fitsname(unit::Unitful.Unit)
	name = get(FITS_UNIT_NAMES, Unitful.abbr(unit), Unitful.abbr(unit))
	prefix = get(FITS_UNIT_NAMES, Unitful.prefix(unit), Unitful.prefix(unit))
	isascii(prefix * name) || throw(ArgumentError("The unit $(Unitful.abbr(unit)) has no FITS name."))
	prefix * name
end

#  The name of a unit and its power in the style of a power: digits, ^, or ** (`pow`).
function formfactor((name, power)::Tuple{<:AbstractString, Rational}, pow::Char = 'd')
	name * (power.den == 1 ? (power.num == 1 ? "" :
		(pow == '^' ? "^" : pow == '*' ? "**" : "") * string(power.num)) :
		"**($(power.num)/$(power.den))")
end

####  Parse FITS units  ####

#  Units of the FITS standard that are not in Unitful, namely units of counting, the magnitude,
#  and the solar unit, which each have their own dimension, so the units cannot be combined with
#  each other, and the rayleigh and the debye, which are derived units.
module FITSUnits
using Unitful

@dimension DimPixel   "Pixel"   PixelDimension
@dimension DimCount   "Count"   CountDimension
@dimension DimPhoton  "Photon"  PhotonDimension
@dimension DimADU     "ADU"     ADUDimension
@dimension DimBeam    "Beam"    BeamDimension
@dimension DimChannel "Channel" ChannelDimension
@dimension DimBin     "Bin"     BinDimension
@dimension DimVoxel   "Voxel"   VoxelDimension
@dimension DimBit     "Bit"     BitDimension
@dimension DimMag     "Magnitude" MagnitudeDimension
@dimension DimSun     "Sun"     SunDimension

@refunit pix   "pix"   Pixel   DimPixel   false
@refunit ct    "ct"    Count   DimCount   false
@refunit ph    "ph"    Photon  DimPhoton  false
@refunit adu   "adu"   ADU     DimADU     false
@refunit beam  "beam"  Beam    DimBeam    false
@refunit chan  "chan"  Channel DimChannel false
@refunit bin   "bin"   Bin     DimBin     false
@refunit voxel "voxel" Voxel   DimVoxel   false
@refunit bit   "bit"   Bit     DimBit     true
@unit    byte  "byte"  Byte    8bit       true
@refunit mag   "mag"   Magnitude DimMag   true
@refunit Sun   "Sun"   Sun     DimSun     false

#  The rayleigh is 10^10/(4π) photons m^-2 s^-1 sr^-1 and the debye is 10^-29/3 C m (Table 4).
@unit    R     "R"     Rayleigh (1e10/(4π))*ph/(Unitful.m^2*Unitful.s*Unitful.sr) true
@unit    D     "D"     Debye   (1e-29/3)*Unitful.C*Unitful.m false

#  The scales of the common and natural logarithms, log(x) and ln(x) of Table 6, which are the exponents of 10 and of e (not decibels or
#  nepers, which have other factors)
@logscale dex "dex" Dex 10 1 false
@logscale lne "lne" Lne ℯ 1 false

function __init__()
	Unitful.register(FITSUnits)
end
end

#  Names of the FITS units (Tables 3 and 4) that are different in Unitful.
const UNITFUL_UNIT_NAMES = Dict(
	"Ohm" => "Ω", "deg" => "°", "arcmin" => "arcminute", "arcsec" => "arcsecond",
	"min" => "minute", "h" => "hr", "solMass" => "Msun", "solLum" => "Lsun",
	"solRad" => "Rsun", "Angstrom" => "Å", "lyr" => "ly", "G" => "Gauss", "a" => "yr",
	"barn" => "b", "count" => "ct", "photon" => "ph", "pixel" => "pix")

const UNITFUL_MODULES = [Unitful, UnitfulAstro, UnitfulAngles, UnitfulAtomic, FITSUnits]

#  Base units (Tables 3 and 4) and prefixes (Table 5) of the FITS standard.
const FITS_UNIT_BASES = Set(split("m g s rad sr K A mol cd Hz J W V N Pa C Ohm S F Wb T H lm lx " *
	"deg arcmin arcsec mas min h d a yr eV erg Ry solMass u solLum Angstrom solRad AU lyr pc " *
	"count ct photon ph Jy mag R G barn D Sun bit byte adu beam pixel pix chan bin voxel"))
const FITS_PREFIXES = ("da", "Y", "Z", "E", "P", "T", "G", "M", "k", "h", "d", "c", "m", "u",
	"n", "p", "f", "a", "z", "y")

#  The units of the names that are looked up, which are cached by the name. The lock makes the cache
#  safe when cards are parsed by several threads, and is not held while a unit is looked up.
const UNIT_CACHE = Dict{Any, Any}()
const UNIT_LOCK = ReentrantLock()

#  Return the Unitful unit of a FITS unit name, which is a base unit with an optional prefix,
#  or nothing. A base unit has priority over a prefix, e.g., min is minutes and not milli-in.
unitname(name::AbstractString) = unitname(Val(:Unitful), name)

#  The cache keys of the Unitful units are the names, and those of other backends have the backend.
cachekey(::Val{:Unitful}, name::AbstractString) = String(name)
cachekey(backend::Val, name::AbstractString) = (backend, String(name))

#  The unit of a backend is looked up by the method `lookupunit(backend, name)` of the backend.
function unitname(backend::Val, name::AbstractString)
	key = cachekey(backend, name)
	cached = @lock UNIT_LOCK get(UNIT_CACHE, key, missing)
	ismissing(cached) || return cached
	unit = lookupunit(backend, String(name))
	@lock UNIT_LOCK UNIT_CACHE[key] = unit
	unit
end

lookupunit(::Val{:Unitful}, name::AbstractString) = lookupunit(name)

function lookupunit(name::AbstractString)
	candidates = [("", name)]
	append!(candidates, [(p, name[(length(p)+1):end]) for p in FITS_PREFIXES if startswith(name, p)])
	for (prefix, base) in candidates
		base in FITS_UNIT_BASES || continue
		text = (prefix == "u" ? "μ" : prefix) * get(UNITFUL_UNIT_NAMES, base, base)
		unit = try
			#  A unit that is defined in FITSUnits is looked up in FITSUnits, since Unitful has other symbols
			#  with the name, e.g., the gas constant R.
			own = isdefined(FITSUnits, Symbol(text)) && Base.binding_module(FITSUnits, Symbol(text)) === FITSUnits
			uparse(text; unit_context = own ? [FITSUnits] : UNITFUL_MODULES)
		catch
			nothing
		end
		unit isa Unitful.FreeUnits && return unit
	end
	nothing
end

#  The units of the strings that are parsed, since the same strings are in many cards. The result of
#  a string that is not a unit string is nothing. The cache is emptied when it is full, since the
#  comment of a card may be any text.
const PARSEUNIT_CACHE = Dict{Any, Any}()
const PARSEUNIT_LOCK = ReentrantLock()
const PARSEUNIT_CACHE_SIZE = 1000

####  Registered names of units  ####

#  The names that are registered by `register!` and the units strings of the Standard that they are. The lock makes them safe when
#  names are registered while cards are parsed by several threads.
const UNIT_ALIASES = Dict{String, String}()
const ALIAS_LOCK = ReentrantLock()

#  The names of the functions of a units string (Table 6), which are not units
const UNIT_FUNCTIONS = ("log", "ln", "exp", "sqrt")

"""
	FITSFiles.register!(name => units, ...)
	FITSFiles.register!(dict)

Register `name` as another name of the units string `units` of the FITS Standard (Sect. 4.3), e.g., the names of another program:

```julia
FITSFiles.register!("Degrees" => "deg", "SEC" => "s", "MBAR" => "10**2 Pa")
```

A name of letters is the name of a unit anywhere in a units string, e.g., `Degrees/SEC` is then `deg/s`. A name that has other
characters, e.g., `arc seconds`, is a whole units string. Names are case-sensitive, and are those of every backend (see
[`parseunit`](@ref)), also of one that is loaded later. A package registers its names in its `__init__`.

A registered name is read by `parseunit`, in the comment of a card, which is written with the name that it was read or made
with, and in CUNITn of the world coordinates. It is not a unit of the Standard, so a BUNIT or TUNITn that has it is still a
warning when read and an error when written, unless `strict = false`. The units that AIPS writes need not be registered: they
are registered for `standard = :cfitsio`, which takes them in BUNIT and TUNITn too (see [`Base.write(io::IO, hdu::HDU)`](@ref)).
A name that is registered by `register!` comes before one of AIPS.

It is an `ArgumentError`, and none of the names is registered, if a name is a units string of the Standard or a function of one,
e.g., `S` (siemens) or `log`, if its units are not a units string of the Standard, or if it is registered as other units.
"""
function register!(aliases::Pair{<:AbstractString, <:AbstractString}...)
	@lock ALIAS_LOCK begin
		added = Dict{String, String}()
		for (alias, text) in aliases
			name, units = String(strip(alias)), String(strip(text))
			isempty(name) && throw(ArgumentError("The name of a unit cannot be empty."))
			(name in UNIT_FUNCTIONS || !isnothing(standardunit(Val(:Unitful), name))) && throw(ArgumentError(
				"$(repr(name)) cannot be registered, since it is a unit or a function of the FITS Standard (Sect. 4.3)."))
			isnothing(standardunit(Val(:Unitful), units)) && throw(ArgumentError(
				"$(repr(name)) cannot be registered as $(repr(units)), which is not a units string of the FITS Standard (Sect. 4.3)."))
			old = get(added, name, get(UNIT_ALIASES, name, units))
			old == units || throw(ArgumentError("$(repr(name)) is registered as $(repr(old)), and cannot be $(repr(units))."))
			added[name] = units
		end
		merge!(UNIT_ALIASES, added)
	end
	nothing
end

register!(aliases::AbstractDict) = register!(aliases...)

#  The units string with the registered names replaced by the units that they are. A name that is a whole string is replaced by its
#  units, and a name in a string by its units, which are in parentheses if they are not one name, so that they are one factor.
function expand(str::AbstractString)
	@lock ALIAS_LOCK begin
		isempty(UNIT_ALIASES) && return str
		haskey(UNIT_ALIASES, str) && return UNIT_ALIASES[str]
		replace(str, r"[A-Za-z]+(?:[+-]?\d+)?" => factor -> begin
			name, power = match(r"^([A-Za-z]+)(.*)$", factor)
			units = get(UNIT_ALIASES, name, nothing)
			isnothing(units) ? String(factor) :
				occursin(r"^[A-Za-z]+$", units) ? units * power : "($units)" * (isempty(power) ? "" : "**" * power)
		end)
	end
end

"""
	parseunit(string)

Parse a unit string of the FITS standard (Sect. 4.3) and return the unit, or `nothing` if the
string is not a valid unit string or has a unit that is not known. The names that are registered
(see [`FITSFiles.register!`](@ref)) are known too. Units are multiplied by a
space, `.`, or `*`, and divided by `/`, which may begin the string. A unit is raised to a power by
an integer following the unit, by a decimal number or a ratio in parentheses following the unit,
or by `**` or `^` followed by an integer, a decimal number, or a ratio in parentheses.
A scale factor, `10**k`, `10^k`, or `10+k`, is followed by a unit and returns a quantity.

The units that AIPS writes, e.g., `JY`, `DEGREES`, and `HZ/SEC`, are registered for `standard = :cfitsio`, the default, so a whole string that is one of them is its unit, but not while an
HDU of `standard = :fitsv4` is read or made. `MILLIBARS` is a quantity, `10**2 Pa`, and `UNCALIB`, `TURNS`, and `CENTIGRADE` are no unit of the Standard, so they are `nothing`.
"""
parseunit(str::AbstractString) = parseunit(Val(:Unitful), str)

"""
	parseunit(backend, string)

Parse the unit string with the units of the `backend`, which is the module `Unitful` or
`DynamicQuantities`, the latter when it is loaded.
"""
parseunit(backend::Module, str::AbstractString) = parseunit(Val(nameof(backend)), str)

function parseunit(backend::Val, str::AbstractString)
	unit = standardunit(backend, str)
	isnothing(unit) || return unit
	text = String(strip(str))
	#  (the names that are registered by `register!` come before those of the standard that is followed)
	expanded = expand(text)
	unit = expanded == text ? nothing : standardunit(backend, expanded)
	isnothing(unit) || return unit
	aips = get(aipsunits(governing()), text, nothing)
	isnothing(aips) ? nothing : standardunit(backend, aips)
end

#  The unit of a units string of the Standard, without the registered names, or nothing. The units of the strings are cached.
function standardunit(backend::Val, str::AbstractString)
	str = String(strip(str))
	key = cachekey(backend, str)
	cached = @lock PARSEUNIT_LOCK get(PARSEUNIT_CACHE, key, missing)
	ismissing(cached) || return cached
	#  log(x) and ln(x) are the whole of a unit string, since a logarithm is not a factor of a unit
	m = match(r"^(log|ln) *\((.*)\)$", str)
	if isnothing(m)
		unit, i = parseunits(backend, str, firstindex(str))
		unit = isnothing(unit) || i <= lastindex(str) ? nothing : unit
	else
		argument = standardunit(backend, m[2])
		unit = argument isa Union{Nothing, Unitful.MixedUnits} ? nothing : levelunit(backend, LOGSCALES[Symbol(m[1])], argument)
	end
	@lock PARSEUNIT_LOCK begin
		length(PARSEUNIT_CACHE) >= PARSEUNIT_CACHE_SIZE && empty!(PARSEUNIT_CACHE)
		PARSEUNIT_CACHE[key] = unit
	end
	unit
end

#  Parse a unit string from the index `i`, and return the unit and the index after the unit.
#  Products and quotients are evaluated from the left to the right.
function parseunits(be::Val, str::AbstractString, i::Integer)
	#  A unit string may begin with a division, e.g., /m3.
	j = skipspaces(str, i)
	if j <= lastindex(str) && str[j] == '/'
		unit, i = parsefactor(be, str, skipspaces(str, j + 1))
		isnothing(unit) || (unit = inv(unit))
	else
		unit, i = parsefactor(be, str, i)
	end
	while !isnothing(unit)
		j = skipspaces(str, i)
		op = j <= lastindex(str) ? str[j] : ' '
		if op in ('*', '.', '/')
			factor, k = parsefactor(be, str, skipspaces(str, j + 1))
			isnothing(factor) && return nothing, i
			unit, i = op == '/' ? unit / factor : unit * factor, k
		elseif j > i && j <= lastindex(str) && str[j] != ')'
			factor, k = parsefactor(be, str, j)
			isnothing(factor) && return nothing, i
			unit, i = unit * factor, k
		else
			break
		end
	end
	unit, i
end

#  Parse a unit with a power, a unit string in parentheses, or a scale factor.
function parsefactor(be::Val, str::AbstractString, i::Integer)
	i = skipspaces(str, i)
	i > lastindex(str) && return nothing, i
	if str[i] == '('
		unit, j = parseunits(be, str, i + 1)
		(isnothing(unit) || skipspaces(str, j) > lastindex(str) || str[skipspaces(str, j)] != ')') && return nothing, i
		return parsepower(str, skipspaces(str, j) + 1, unit)
	elseif (m = match(r"^10(?:[+-]\d+|(?=\*\*|\^))", str[i:end])) !== nothing
		#  A scale factor is a power of ten, 10+k, 10-k, 10**k, or 10^k, followed by a unit.
		op = match(r"^(?:\*\*|\^)", str[(i+2):end])
		power, j = m.match == "10" ? parseexponent(str, i + 2 + ncodeunits(op.match)) :
			(parse(Int, m.match[3:end]) // 1, i + ncodeunits(m.match))
		isnothing(power) && return nothing, i
		unit, k = parsefactor(be, str, skipspaces(str, j))
		isnothing(unit) && return nothing, i
		return 10.0^power * unit, k
	elseif (m = match(r"^([A-Za-z]+)([+-]?\d+)?", str[i:end])) !== nothing
		name, j = m[1], i + ncodeunits(m.match)
		if name == "sqrt" && j <= lastindex(str) && str[j] == '('
			unit, k = parseunits(be, str, j + 1)
			(isnothing(unit) || k > lastindex(str) || str[k] != ')') && return nothing, i
			return unit^(1//2), k + 1
		end
		unit = unitname(be, name)
		isnothing(unit) && return nothing, i
		isnothing(m[2]) ? parsepower(str, j, unit) : (unit^parse(Int, m[2]), j)
	else
		nothing, i
	end
end

#  Parse an optional power of a unit, which follows ** or ^, or is a number in parentheses.
function parsepower(str::AbstractString, i::Integer, unit)
	m = match(r"^(?:\*\*|\^)", str[i:end])
	if isnothing(m)
		isnothing(match(r"^\([+-]?\d+(?:\.\d+)?(?:/\d+)?\)", str[i:end])) && return unit, i
		power, j = parseexponent(str, i)
		return unit^power, j
	end
	power, j = parseexponent(str, i + ncodeunits(m.match))
	isnothing(power) ? (nothing, i) : (unit^power, j)
end

#  Parse an exponent, which is an integer, a decimal number, or a ratio in parentheses.
function parseexponent(str::AbstractString, i::Integer)
	m = match(r"^(?:\(([+-]?\d+(?:\.\d+)?)(?:/(\d+))?\)|([+-]?\d+))", str[i:end])
	isnothing(m) && return nothing, i
	value = rationalize(parse(Float64, something(m[1], m[3])))
	isnothing(m[2]) || (value //= parse(Int, m[2]))
	value, i + ncodeunits(m.match)
end

#  The index of the first character that is not a space, from the index `i`.
function skipspaces(str::AbstractString, i::Integer)
	while i <= lastindex(str) && str[i] == ' '
		i = nextind(str, i)
	end
	i
end
