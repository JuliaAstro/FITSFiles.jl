####    The types of the values of the mandatory and reserved keywords

#  The table of a type of HDU (see `keywords`) has the types of the values of its keywords, and what is done with a value that is not of a type. An
#  indexed keyword is listed with n for its index, e.g., NAXISn. The types of HDU define their tables in their files

#  What is done with a value that is not of the type of its keyword
abstract type Rule end
#  The HDU cannot be read without the value, so it is an error
struct Required <: Rule end
#  A problem, and the value is read as it is
struct Used <: Rule end
#  A problem, and the value is not used
struct Ignored <: Rule end
#  A problem, and the value is read as the integer that it is, or is not used
struct AsInteger <: Rule end
#  A problem if the value is a whole floating-point number, which is read as it is, and otherwise a value that is not used
struct IsInteger <: Rule end
#  The offset of the heap, which is needed unless PCOUNT is 0, when there is no heap
struct AsHeap <: Rule end
#  An error for cfitsio, and for the others a problem, and a value that they cannot read as an integer is not used
struct Refused <: Rule end

#  Whether what cfitsio does not open a file with is an error
refusing(::CFITSio) = !silenced()
refusing(::Standard) = false

#  The types of values that are not Julia types: a date, a units string, and the value of an undefined pixel, which may be any number until it is used
struct Datetime end
struct Units end
struct Sentinel end

conforms(::Type{T}, value) where T = value isa T
conforms(::Type{<:Number}, ::Bool) = false
conforms(::Type{Bool}, ::Bool) = true
conforms(::Type{Sentinel}, value) = conforms(Real, value)
conforms(::Type{Datetime}, value) = false
conforms(::Type{Datetime}, value::AbstractString) = isdatestring(strip(value))
#  (a value that is not a string is not checked, since the type of the keyword says that it is a string)
conforms(::Type{Units}, value) = true
conforms(::Type{Units}, value::AbstractString) = isunits(strip(value))

#  Whether the text is a units string (Sect. 4.3), or empty, or a unit as AIPS writes it, which `standard = :cfitsio` takes (see `AIPSUNITS`)
function isunits(text::AbstractString)
	(isempty(text) || haskey(aipsunits(governing()), text)) && return true
	#  exp(x) is a units string (Table 6), although it has no unit
	argument = match(r"^exp *\((.*)\)$", text)
	!isnothing(standardunit(Val(:Unitful), isnothing(argument) ? text : argument[1]))
end

describe(::Type{Integer}) = "an integer"
describe(::Type{Int}) = "an integer of at most 64 bits"
describe(::Type{Real}) = "a number"
describe(::Type{AbstractString}) = "a character string"
describe(::Type{Bool}) = "a logical, T or F"
describe(::Type{Sentinel}) = "an integer"
describe(::Type{Datetime}) = "a date of the form YYYY-MM-DD[Thh:mm:ss[.sss]] (Sect. 4.4.2.1)"
describe(::Type{Units}) = "a units string (Sect. 4.3)"

complaint(key::AbstractString, type::Type, value) = "$key must be $(describe(type)), but its value is $(repr(value))"

#  A keyword that sizes the data, or says what they are, which cannot be left out if its value is blank
const SIZINGKEYS = ("SIMPLE", "XTENSION", "BITPIX", "NAXIS", "NAXISn", "GCOUNT", "GROUPS", "TFIELDS", "TFORMn", "TBCOLn", "ZIMAGE",
	"ZTABLE", "ZBITPIX", "ZNAXIS", "ZNAXISn", "ZCMPTYPE", "ZFORMn", "ZCTYPn")

mismatch!(::Required, header::AbstractDict, key, type) = lacking!(header[key], header, key, type)
#  A whole number in a float or a string is read as the integer, except by cfitsio, which does not open such a file
mismatch!(::Required, header::AbstractDict, key, type::Type{<:Integer}) =
	accept!(governing(), bounded(header[key]), header, key, type)

unusable(header::AbstractDict, key, type) = throw(ArgumentError(complaint(key, type, header[key]) * "."))

#  A keyword whose value is blank is as if it were not there, as cfitsio takes it, unless it sizes the data
lacking!(value, header::AbstractDict, key, type) = unusable(header, key, type)
lacking!(value::Missing, header::AbstractDict, key, type) =
	sizing(key, header) ? unusable(header, key, type) : mismatch!(Ignored(), header, key, type)

#  (the heap of a table with arrays of variable length, those of the forms P and Q, is of PCOUNT bytes, so it is not left out then)
const HEAPFORM = r"^ *[0-9]*[PQpq]"
sizing(key::AbstractString, header::AbstractDict) = indexed(key) in SIZINGKEYS || key == "PCOUNT" && any(heaped, pairs(header))
heaped((key, value)::Pair) = indexed(key) == "TFORMn" && value isa AbstractString && occursin(HEAPFORM, value)

#  The integer that an Int holds of a value, or nothing
function bounded(value)
	number = wholenumber(value)
	isint(number) ? Int(number) : nothing
end

#  Whether a header with such a value is read: not by cfitsio, but it is written if the check is turned off
converting(::Standard) = true
converting(::CFITSio) = silenced() || haskey(task_local_storage(), STRICTWRITE)

accept!(standard::Standard, ::Nothing, header::AbstractDict, key, type) = lacking!(header[key], header, key, type)
function accept!(standard::Standard, number::Int, header::AbstractDict, key, type)
	converting(standard) || unusable(header, key, type)
	@problem complaint(key, type, header[key]) * ". It is read as $number."
	header[key] = number
end
mismatch!(::Used, header::AbstractDict, key, type) = @problem complaint(key, type, header[key]) * ". It is read as it is."
function mismatch!(::Ignored, header::AbstractDict, key, type)
	@problem complaint(key, type, header[key]) * ", so it is not used."
	delete!(header, key)
end
function mismatch!(::AsInteger, header::AbstractDict, key, type)
	number = wholenumber(header[key])
	@problem complaint(key, type, header[key]) * (isnothing(number) ? ", so it is not used." : ". It is read as $number.")
	isnothing(number) ? delete!(header, key) : (header[key] = number)
end
mismatch!(::IsInteger, header::AbstractDict, key, type) = mismatch!(integerrule(header[key]), header, key, type)
mismatch!(::AsHeap, header::AbstractDict, key, type) = mismatch!(heaprule(get(header, "PCOUNT", nothing)), header, key, type)

integerrule(value) = Ignored()
integerrule(value::AbstractFloat) = isinteger(value) ? Used() : Ignored()
mismatch!(::Refused, header::AbstractDict, key, type) = mismatch!(substitute(governing(), type, header[key]), header, key, type)
substitute(standard::Standard, type::Type, value) = refusing(standard) || type <: Integer && !isnothing(bounded(value)) ? Required() : Ignored()
heaprule(pcount) = isequal(pcount, 0) ? AsInteger() : Required()

#  The entry of a keyword in a table, which is that of the keyword, or of its root with the index n, or none
specified(types::AbstractDict, key::AbstractString) = get(types, key) do
	get(types, indexed(key), ())
end

#  Verify the type of the value of the keyword `key` of a header, `header`, against the table `types`. The rules of a keyword are applied in
#  order, until one does not use the value
function verifytype!(types::AbstractDict, header::AbstractDict, key::AbstractString)
	for (type, rule) in specified(types, key)
		haskey(header, key) && !conforms(type, header[key]) && mismatch!(rule, header, key, type)
	end
	nothing
end

#  The counts of the indexed keywords that have one
const COUNTKEYS = Dict("NAXIS" => "NAXIS", "TBCOL" => "TFIELDS", "ZCTYP" => "TFIELDS", "ZNAXIS" => "ZNAXIS", "ZTILE" => "ZNAXIS")
const INDEXEDKEY = r"^([A-Z]+?)([0-9]+)$"
#  The keyword with n for its index, e.g., NAXISn
indexed(key::AbstractString) = replace(key, INDEXEDKEY => s"\1n")

#  Whether the index of a keyword is beyond its count, so that the keyword is not used
function surplus(key::AbstractString, headers::AbstractDict...)
	m = match(INDEXEDKEY, key)
	(isnothing(m) || !haskey(COUNTKEYS, m[1])) && return false
	for header in headers
		N = get(header, COUNTKEYS[m[1]], nothing)
		N isa Integer && return Base.parse(Int, m[2]) > N
	end
	false
end

#  A keyword beyond its count is not used, so neither is a value that is not of its type, whatever its rule
function verifysurplus!(types::AbstractDict, header::AbstractDict, key::AbstractString, headers)
	for (type, _) in specified(types, key)
		haskey(header, key) && !conforms(type, header[key]) && mismatch!(Ignored(), header, key, type)
	end
	#  (a keyword that is not used is left out of every header, so it is named once)
	haskey(header, key) || foreach(other -> delete!(other, key), headers)
end

#  Verify the types of the values of the keywords of the dictionaries of a header
function verifytypes!(types::AbstractDict, headers::AbstractDict...)
	for header in headers, key in collect(keys(header))
		surplus(key, headers...) ? verifysurplus!(types, header, key, headers) : verifytype!(types, header, key)
	end
	nothing
end

const INTEGER = (Integer => Required(),)
#  A size or an offset of the data, which an Int holds
const SIZE = (Integer => Required(), Int => Required())
const COUNT = (Integer => AsInteger(),)
const TEXT = (AbstractString => Used(),)
const LOGICAL = (Bool => Used(),)
const DATE = (Datetime => Used(),)
const SCALING = (Real => Required(),)
const LIMIT = (Real => Ignored(),)
const UNITSTRING = (AbstractString => Used(), Units => Used())

#  The keywords that are common to the HDUs (Sects. 4.4, 8.2, and 9.2.2)
const COMMONTYPES = Dict{String, Tuple}(
	"BITPIX" => INTEGER, "NAXIS" => INTEGER, "NAXISn" => INTEGER, "PCOUNT" => INTEGER, "GCOUNT" => INTEGER,
	"EXTNAME" => TEXT, "EXTVER" => COUNT, "EXTLEVEL" => COUNT,
	"ORIGIN" => TEXT, "TELESCOP" => TEXT, "INSTRUME" => TEXT, "OBSERVER" => TEXT, "OBJECT" => TEXT, "AUTHOR" => TEXT, "REFERENC" => TEXT,
	"CHECKSUM" => TEXT, "DATASUM" => TEXT, "XTENSION" => TEXT,
	"DATE" => DATE, "DATE-OBS" => DATE, "DATE-BEG" => DATE, "DATE-AVG" => DATE, "DATE-END" => DATE, "DATEREF" => DATE,
	"MJDREFI" => (Integer => IsInteger(),), "JDREFI" => (Integer => IsInteger(),),
	(("WCSAXES" .* ["", string.('A':'Z')...]) .=> Ref(COUNT))...)

#  The keywords that describe an array (Sect. 4.4.2.5)
const ARRAYTYPES = Dict{String, Tuple}("BLANK" => (Sentinel => Ignored(), Integer => Required()), "BSCALE" => SCALING, "BZERO" => SCALING,
	"BUNIT" => UNITSTRING, "DATAMIN" => LIMIT, "DATAMAX" => LIMIT)

#  The keywords of the fields that both types of table have (Sects. 7.2 and 7.3)
const FIELDTYPES = Dict{String, Tuple}("TFIELDS" => INTEGER, "TTYPEn" => TEXT, "TUNITn" => UNITSTRING, "TDISPn" => TEXT,
	"TSCALn" => SCALING, "TZEROn" => SCALING, "TDMINn" => LIMIT, "TDMAXn" => LIMIT, "TLMINn" => LIMIT, "TLMAXn" => LIMIT)
