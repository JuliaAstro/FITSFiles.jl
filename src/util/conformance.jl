####    What only the text of the standard says, which `standard = :fitsv4` checks a header for

#  A violation of a "shall" or a "must" is a problem, which is an error of a write, and one of a "should" is a warning

#  The extension names that are registered (Appendix F)
const REGISTEREDNAMES = ("IMAGE", "TABLE", "BINTABLE", "IUEIMAGE", "A3DTABLE", "FOREIGN", "DUMP")
#  The keywords of commentary, which have no value
const UNVALUEDKEYS = ("", COMMENT, HISTORY)
const VALUEPREFIX = "= "

#  The roots of the keywords of the fields of a table, besides TFORMn and TBCOLn, and those of them that are the limits of the values
const LIMITROOTS = ("TDMIN", "TDMAX", "TLMIN", "TLMAX")
const FIELDROOTS = ("TTYPE", "TUNIT", "TDISP", "TSCAL", "TZERO", "TNULL", "TDIM", LIMITROOTS...)
const INDEXDIGITS = "([1-9][0-9]*)"
#  The roots of the keywords of a compressed table that have the number of a field (Sect. 10.3.1)
const COMPRESSEDROOTS = ("ZFORM", "ZCTYP")
const FIELDKEY = Regex("^(" * join((FIELDROOTS..., COMPRESSEDROOTS...), "|") * ")" * INDEXDIGITS * "\$")
#  The keywords of the sizes of the data of an extension, those of a table, and those of random groups
const EXTENSIONSIZES = ("PCOUNT", "GCOUNT")
const TABLEKEYWORDS = ("TFIELDS", "TFORMn", "TBCOLn", "THEAP", (FIELDROOTS .* "n")...)
const GROUPKEYWORDS = ("GROUPS", "PTYPEn", "PSCALn", "PZEROn")
#  The directives of the algorithms of the compression of a table (Sect. 10.3.3)
const ALGORITHMKEY = Regex("^FZALG(OR|" * INDEXDIGITS * ")\$")
#  The formats of the fields whose values are not ordered numbers
const UNORDEREDFORMS = ("A", "L", "X")
const VARIABLEFORM = r"^ *[0-9]*[PQ]"
#  The formats of the columns of a compressed image (Sect. 10.1.3): the repeat count of one value, and that of an array, which is a descriptor or more than one
const ONCE = "^1?"
const ARRAY = "^([01]?[PQ]|[2-9]|[1-9][0-9]+)"
const BYTELETTERS = "[BIJ]"
const INTEGERLETTERS = "[BIJK]"
const FLOATLETTERS = "[ED]"
const BYTEARRAYS = Regex("^[0-9]*[PQ]?" * BYTELETTERS)
const ONEFLOAT = Regex(ONCE * FLOATLETTERS)
const ONEINTEGER = Regex(ONCE * INTEGERLETTERS)
const INTEGERARRAYS = Regex(ARRAY * INTEGERLETTERS)
const FLOATCOLUMN = (ONEFLOAT, "its values are floating-point numbers, of the type E or D, one for a tile")
const COLUMNFORMS = Dict{String, Tuple{Regex, String}}(
	"COMPRESSED_DATA" => (BYTEARRAYS, "its arrays are of the type B, I, or J"),
	"ZSCALE" => FLOATCOLUMN,
	"ZZERO" => FLOATCOLUMN,
	"ZBLANK" => (ONEINTEGER, "its values are integers, of the type B, I, J, or K, one for a tile"),
	"NULL_PIXEL_MASK" => (INTEGERARRAYS, "its arrays are of the type B, I, J, or K"))
#  The characters that the names of the fields should be made of (Sects. 7.2.2 and 7.3.2)
const NAMECHARACTERS = "A-Za-z0-9_"
const NAMEFORM = Regex("^[" * NAMECHARACTERS * "]+\$")
#  The keywords of the scale and the zero, which are not recommended for floating-point data (Sect. 5.3)
const SCALINGKEYS = ("BSCALE", "BZERO")

#  The algorithm that shuffles the bytes of the values, and the extension names of the images that are compressed (Appendix F)
const SHUFFLEDALGORITHM = "GZIP_2"
const IMAGENAMES = ("IMAGE", "IUEIMAGE")

#  A keyword that begins with DATE, and a value that has a date in it (Sect. 4.4.2.2)
const DATEPREFIX = "DATE"
#  The keywords of the time, besides TIMESYS and the dates, whose values have a form or are of a list (Sect. 9)
const TIMEFORMKEYS = ("TREFPOS", "TREFDIR", "TIMEUNIT")
const DATENUMBER = "[0-9]+"
const DATEMARK = "[-/]"
const DATELIKE = Regex(join((DATENUMBER, DATENUMBER, DATENUMBER), DATEMARK))

#  The parameters of the algorithms that should be in the header (Tables 37 and 39)
const RECORDEDPARAMETERS = Dict("RICE_1" => ("BLOCKSIZE", "BYTEPIX"), "HCOMPRESS_1" => ("SCALE",))
const PARAMETERKEY = r"^Z(NAME|VAL)[1-9][0-9]*$"

#  The reference position of the observatory, and that of the barycenter with the time scales that it is used with (Sects. 9.2.1 and 9.2.3)
const OBSERVATORY = "TOP"
const BARYCENTRE = "BAR"
const BARYCENTRESCALES = ("TDB", "TCB")
const DIRECTIONKEY = r"^(TREFDIR|TRDIR[1-9][0-9]*)$"

conform(::Standard, type::Type, cards::Cards, mankeys::AbstractDict) = nothing
function conform(::FITSv4, type::Type, cards::Cards, mankeys::AbstractDict)
	verifynaming(cards)
	verifycommentary(cards)
	verifyindicated(cards, mankeys)
	verifyslashes(cards)
	verifyblocked(cards, mankeys)
	verifynaming(cards)
	verifyscale(cards)
	verifyreference(cards)
	verifyindexed(cards, mankeys)
	verifydates(cards)
	verifyspaces(cards)
	verifyexcluded(type, cards, mankeys)
	verifyfields(type, cards, mankeys)
end

#  The keywords that a type of HDU does not have, and must not, since the keywords that the Standard defines are used only as it does (Sects. 4.4.1 and 4.4.2)
excluded(::Type) = ()
excluded(::Type{Primary}) = (EXTENSIONSIZES..., TABLEKEYWORDS..., GROUPKEYWORDS...)
excluded(::Type{Image}) = (TABLEKEYWORDS..., GROUPKEYWORDS...)
excluded(::Type{Random}) = TABLEKEYWORDS
excluded(::Type{Table}) = ("THEAP", "TDIMn", GROUPKEYWORDS...)
excluded(::Type{Bintable}) = ("TBCOLn", GROUPKEYWORDS...)
excluded(type::Type, cards::Cards) = excluded(type)
#  (a primary array whose GROUPS is T is warned about as that, and its counts with it, see `verifygroups`)
excluded(::Type{Primary}, cards::Cards) = get(cards, "GROUPS", false) === true ? () : excluded(Primary)

function verifyexcluded(type::Type, cards::Cards, mankeys::AbstractDict)
	names = excluded(type, cards)
	keys = unique(card.key for card in cards if indexed(card.key) in names)
	isempty(keys) || @problem "$(listed(keys)) $(length(keys) == 1 ? "is a keyword" : "are keywords") that $(mandatory(type, mankeys).header) does not have " *
		"(Sects. 4.4.1 and 4.4.2). $(length(keys) == 1 ? "It is read as it is" : "They are read as they are")."
	nothing
end

#  A leading space is significant (Sect. 4.2.1), so a date, or a value of the time, that begins with one does not have the form of its keyword
function verifyspaces(cards::Cards)
	for card in cards
		value = card.value
		value isa AbstractString && startswith(value, ' ') &&
			(card.key in TIMEFORMKEYS || startswith(card.key, DATEPREFIX) && occursin(DATELIKE, value)) || continue
		@problem "$(card.key) is $(repr(value)), which begins with a space, and leading spaces are significant (Sect. 4.2.1). It is read as it is."
	end
end

#  The dates of the keywords that the table of types does not have (see `COMMONTYPES`) have the forms of DATE-OBS too
function verifydates(cards::Cards)
	for card in cards
		startswith(card.key, DATEPREFIX) && !haskey(COMMONTYPES, card.key) || continue
		value = card.value
		value isa AbstractString && occursin(DATELIKE, value) && !conforms(Datetime, value) &&
			@problem "$(complaint(card.key, Datetime, value)). It is read as it is."
	end
end

#  The text of the card of a keyword, or nothing if the header does not have it with a string
function stringcard(cards::Cards, key::AbstractString)
	value = get(cards, key, nothing)
	value isa AbstractString ? String(strip(value)) : nothing
end

#  An extension name that is not registered is not to be used (Appendix F and Sect. 3.4.1.1)
function verifynaming(cards::Cards)
	name = stringcard(cards, "XTENSION")
	isnothing(name) || isempty(name) || uppercase(name) in REGISTEREDNAMES || haskey(XTENSIONALIASES, uppercase(name)) && name != uppercase(name) ||
		@problem "XTENSION is $(repr(name)), which is not a registered extension name (Sect. 3.4.1.1). It is read as it is."
	nothing
end

#  Commentary has no value, so it should not have the value indicator (Sect. 4.4.2.4)
function verifycommentary(cards::Cards)
	keys = unique(card.key for card in cards if card.key in UNVALUEDKEYS && card.value isa AbstractString && startswith(card.value, VALUEPREFIX))
	isempty(keys) || @warn "The commentary of $(listed(keys)) begins with a value indicator, which it should not have (Sect. 4.4.2.4). " *
		"It is read as commentary."
	nothing
end

#  A keyword that has a value has a value indicator (Sect. 4.1.2.3), so a record that has none and is read for its value is a violation
function verifyindicated(cards::Cards, mankeys::AbstractDict)
	#  (the keywords that are read from records are those that no card gives a value)
	valued = Set(card.key for card in cards if !commentary(card))
	reskeys = follow(getreservedkeys, FITSv4(), cards)[2]
	keys = unique(card.key for card in cards if commentary(card) && !(card.key in valued) && (haskey(mankeys, card.key) || haskey(reskeys, card.key)))
	isempty(keys) || @problem "A keyword that has a value has a value indicator, but the record$(length(keys) == 1 ? "" : "s") of $(listed(keys)) " *
		"$(length(keys) == 1 ? "has" : "have") none (Sect. 4.1.2.3). The value is read from it."
	nothing
end

#  A space between a value and the slash of its comment is strongly recommended (Sect. 4.1.2.3)
crowded(card::Card) = typename(card) <: Union{Value, Hierarch} && card.format.vend > 0 && card.format.slsh == card.format.vend + 1
function verifyslashes(cards::Cards)
	keys = unique(card.key for card in cards if crowded(card))
	isempty(keys) || @warn "No space is before the slash of the comment of $(listed(keys)), but one should be (Sect. 4.1.2.3). It is read as it is."
	nothing
end

#  (BLOCKED in an extension header is a problem of the extension)
function verifyblocked(cards::Cards, mankeys::AbstractDict)
	haskey(mankeys, "XTENSION") || !haskey(cards, "BLOCKED") ||
		@warn "BLOCKED is deprecated, and should not be used (Sect. 4.4.2.1). It is read as it is."
	nothing
end

#  The time scale is one of Table 30, and the barycenter is used with TDB or TCB (Sects. 9.2.1 and 9.2.3)
function verifyscale(cards::Cards)
	given = stringcard(cards, "TIMESYS")
	isnothing(given) || !isnothing(timescale(given)) && !startswith(cards["TIMESYS"], ' ') ||
		@warn "TIMESYS is $(repr(cards["TIMESYS"])), which is not a time scale of Table 30, as that of a header should be (Sect. 9.2.1). It is read as it is."
	position = stringcard(cards, "TREFPOS")
	scale = something(timescale(something(given, "UTC")), "UTC")
	!isnothing(position) && startswith(position, BARYCENTRE) && !(scale in BARYCENTRESCALES) &&
		@warn "TREFPOS is $(repr(position)), which should only be used with TIMESYS of $(join(BARYCENTRESCALES, " or ")) (Sect. 9.2.3), " *
			"but it is $scale. It is read as it is."
	nothing
end

#  The times of another position than the observatory have the direction and the ephemeris of the path length that was corrected (Sects. 9.2.4 and 9.2.5)
function verifyreference(cards::Cards)
	position = stringcard(cards, "TREFPOS")
	(isnothing(position) || startswith(position, OBSERVATORY)) && return nothing
	any(card -> occursin(DIRECTIONKEY, card.key), cards) ||
		@warn "TREFPOS is $(repr(position)), so the header should have the reference direction, TREFDIR (Sect. 9.2.4). It is read as it is."
	haskey(cards, "PLEPHEM") ||
		@warn "TREFPOS is $(repr(position)), so the header should have the ephemeris, PLEPHEM (Sect. 9.2.5). It is read as DE405."
	nothing
end

#  The keywords of the fields are those of the fields that there are
function verifyindexed(cards::Cards, mankeys::AbstractDict)
	N = get(mankeys, "TFIELDS", nothing)
	N isa Integer || return nothing
	keys = String[]
	for card in cards
		m = match(FIELDKEY, card.key)
		isnothing(m) || Base.parse(BigInt, m[2]) <= N || push!(keys, card.key)
	end
	isempty(keys) || @problem "$(listed(unique(keys))) $(length(unique(keys)) == 1 ? "is" : "are") beyond TFIELDS $N, and $(length(unique(keys)) == 1 ? "is" : "are") not used."
	nothing
end

#  The verification of the keywords of the fields of a type of HDU that has them
verifyfields(::Type, cards::Cards, mankeys::AbstractDict) = nothing

#  The letter of the data type of a form, or nothing
fieldletter(::Type{Table}, form::AbstractString) = string(first(lstrip(form) * " "))
function fieldletter(::Type, form::AbstractString)
	m = match(TFORMFORM, strip(form))
	isnothing(m) ? nothing : m[3]
end

#  The limits of the values are numbers of the type of the field (Sects. 7.2.2 and 7.3.2), so a field whose values are not numbers has none
function verifylimits(type::Type, cards::Cards, mankeys::AbstractDict)
	N = get(mankeys, "TFIELDS", 0)
	for j in 1:N
		form = stringcard(cards, formroot(type) * string(j))
		!isnothing(form) && fieldletter(type, form) in UNORDEREDFORMS || continue
		keys = [root * string(j) for root in LIMITROOTS if haskey(cards, root * string(j))]
		isempty(keys) || @problem "$(listed(keys)) must not be used for field $j, whose values, of the format $(repr(form)), are not numbers " *
			"(Sect. 7.3.2). It is read as it is."
	end
end

#  Every field is strongly recommended to have a name, of letters, digits, and underscores
function verifynamed(type::Type, cards::Cards, mankeys::AbstractDict)
	keys = ["TTYPE$j" for j in 1:get(mankeys, "TFIELDS", 0)]
	unnamed = filter(key -> !haskey(cards, key) || stringcard(cards, key) == "", keys)
	isempty(unnamed) || @warn "$(listed(unnamed)) $(length(unnamed) == 1 ? "is" : "are") missing or blank, but every field should have a name " *
		"(Sects. 7.2.2 and 7.3.2). It is read as it is."
	verifyletters(type, cards, setdiff(keys, unnamed))
end

#  (the names of an ASCII table that have other characters are warned about when it is read)
verifyletters(::Type{Table}, cards::Cards, keys::AbstractVector) = nothing
function verifyletters(::Type, cards::Cards, keys::AbstractVector)
	odd = filter(key -> !occursin(NAMEFORM, something(stringcard(cards, key), "_")), keys)
	isempty(odd) || @warn "The name$(length(odd) == 1 ? "" : "s") of $(listed(odd)) should be of letters, digits, and underscores only " *
		"(Sect. 7.3.2). It is read as it is."
	nothing
end

#  The data are floating-point if the BITPIX of the keyword is negative
function verifyfloating(cards::Cards, key::AbstractString)
	bitpix = get(cards, key, 0)
	keys = filter(name -> haskey(cards, name), collect(SCALINGKEYS))
	bitpix isa Integer && bitpix < 0 && !isempty(keys) &&
		@warn "$(listed(keys)) should not be used with floating-point data, whose $key is $bitpix (Sect. 5.3). It is read as it is."
	nothing
end

verifyfields(::Type{<:Union{Primary, Image, Random}}, cards::Cards, mankeys::AbstractDict) = verifyfloating(cards, "BITPIX")

function verifyfields(type::Type{<:Union{Table, Bintable}}, cards::Cards, mankeys::AbstractDict)
	verifylimits(type, cards, mankeys)
	verifynamed(type, cards, mankeys)
	verifydirectives(type, cards)
end

#  A directive of the compression names an algorithm of a table, and a number of rows (a value of another type is warned about with the types)
verifydirectives(::Type, cards::Cards) = nothing
function verifydirectives(::Type{Bintable}, cards::Cards)
	for card in cards
		value = card.value
		occursin(ALGORITHMKEY, card.key) && value isa AbstractString && !(uppercase(strip(value)) in ZTABLEALGORITHMS) &&
			@problem "$(card.key) is $(repr(value)), but the algorithms of a compressed table are $(listed(ZTABLEALGORITHMS)) (Sects. 10.3.3 and 10.3.5). It is read as it is."
	end
	rows = get(cards, "FZTILELN", 1)
	rows isa Integer && !(rows isa Bool) && rows < 1 &&
		@problem "FZTILELN is $rows, but it is a number of rows of a tile, which is 1 or more (Sect. 10.3.3). It is read as it is."
	nothing
end

#  The heap of the table that was compressed is that of its variable-length arrays, and its offset is kept only if it has one (Sect. 10.3)
function verifyfields(type::Type{ZTable}, cards::Cards, mankeys::AbstractDict)
	verifylimits(type, cards, mankeys)
	verifynamed(type, cards, mankeys)
	verifyshuffled(cards, mankeys)
	count = get(cards, "ZPCOUNT", 0)
	count isa Integer && count != 0 || return haskey(cards, "ZTHEAP") &&
		@warn "ZTHEAP should not be in the header of a table that had no heap (Sect. 10.3.4). It is read as it is."
	any(j -> occursin(VARIABLEFORM, something(stringcard(cards, "ZFORM$j"), "")), 1:get(mankeys, "TFIELDS", 0)) ||
		@problem "ZPCOUNT is $count, but no field of the table is a variable-length array, so it had no heap (Sect. 10.3.1). It is read as it is."
end

#  The bytes of logical, bit, and character columns are not shuffled
function verifyshuffled(cards::Cards, mankeys::AbstractDict)
	for j in 1:get(mankeys, "TFIELDS", 0)
		algorithm = stringcard(cards, "ZCTYP$j")
		form = something(stringcard(cards, "ZFORM$j"), "")
		!isnothing(algorithm) && uppercase(algorithm) == SHUFFLEDALGORITHM && fieldletter(Bintable, form) in UNORDEREDFORMS &&
			@problem "ZCTYP$j is '$SHUFFLEDALGORITHM', but column $j has the format $(repr(form)), and the bytes of logical, bit, and character " *
				"columns must not be shuffled (Sect. 10.4.2). It is read as it is."
	end
end

#  The keywords of the original header are those of an image, whose SIMPLE is T (Sect. 10.1.2)
function verifyoriginal(cards::Cards)
	name = stringcard(cards, "ZTENSION")
	isnothing(name) || name in IMAGENAMES ||
		@problem "ZTENSION is $(repr(name)), but the image that was compressed was an IMAGE extension (Sect. 10.1.2). It is read as it is."
	get(cards, "ZSIMPLE", true) === false &&
		@problem "ZSIMPLE is F, but SIMPLE of a primary array is T (Sects. 4.4.1.1 and 10.1.2). It is read as it is."
	nothing
end

#  The parameters of the algorithm, and the formats of the columns of the tiles (Sects. 10.1.3 and 10.4)
function verifyfields(::Type{ZImage}, cards::Cards, mankeys::AbstractDict)
	verifyrecorded(cards)
	verifyoriginal(cards)
	verifyfloating(cards, "ZBITPIX")
	verifycolumns(cards, mankeys)
end

#  The names of the columns are read in either case
function verifycolumns(cards::Cards, mankeys::AbstractDict)
	for j in 1:get(mankeys, "TFIELDS", 0)
		name = uppercase(something(stringcard(cards, "TTYPE$j"), ""))
		haskey(COLUMNFORMS, name) || continue
		pattern, meaning = COLUMNFORMS[name]
		form = something(stringcard(cards, "TFORM$j"), "")
		occursin(pattern, form) || @problem "$name has the format $(repr(form)), but $meaning (Sect. 10.1.3). It is read as it is."
	end
end

function verifyrecorded(cards::Cards)
	algorithm = stringcard(cards, "ZCMPTYPE")
	algorithm in ZIMAGEALGORITHMS || return nothing
	recorded = get(RECORDEDPARAMETERS, algorithm, ())
	names = [uppercase(strip(card.value)) for card in cards if startswith(card.key, "ZNAME") && card.value isa AbstractString]
	#  (a parameter that has no name is that of the place of its value)
	keys = getreservedkeys(cards)[2]
	placed = [name for (k, name) in enumerate(recorded) if ismissing(get(keys, "ZNAME$k", missing)) && haskey(keys, "ZVAL$k")]
	absent = setdiff(recorded, names, placed)
	isempty(absent) || @warn "$(join(absent, " and ")) of $algorithm $(length(absent) == 1 ? "is" : "are") not in the header, but should be " *
		"(Sect. 10.4). The default is read."
	isempty(recorded) && any(card -> occursin(PARAMETERKEY, card.key), cards) &&
		@warn "$algorithm has no parameters, so the header should not have ZNAMEn and ZVALn (Sect. 10.4). They are not used."
	nothing
end
