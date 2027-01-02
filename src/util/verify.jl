####    Verify functions that are common to the HDUs

#  The verify functions of one type of HDU are in the file of that type of HDU in src/hdu


####    The verification of an HDU, which every read, write, and creation calls

#  What a header is verified for, which says the checks that are run: a header that is read, or written, or whose compressed table is written, or that an
#  HDU is made with
abstract type Path end
struct Reading <: Path end
struct Writing <: Path end
struct Compressing <: Path end
struct Making <: Path end

"""
    verify!(fieldsof, type, cards, mankeys, reskeys; standard, path, source = missing)

Verify the header of an HDU of the type `type`, which is read, written, or made, as `path` says, where `source` is the stream that it is read from, or
its data. `fieldsof(format)` creates the fields of the data format. Return the cards, the format, the fields, and whether mandatory keywords were
inferred from the stream.
"""
function verify!(fieldsof::Function, type::Type{<:AbstractHDU}, cards::Cards, mankeys::AbstractDict, reskeys::AbstractDict;
	standard::Standard, path::Path, source = missing)
	inferred = repair!(standard, path, type, cards, mankeys, reskeys, source)
	cards, format = examine!(standard, path, type, cards, mankeys, reskeys, source)
	cards = verify!(type, cards, format, mankeys)
	fields = fieldsof(format)
	conclude!(standard, path, type, cards, mankeys, reskeys)
	(cards, format, fields, inferred)
end

#  The keywords that are read before the type of HDU is known, which they say
function verify!(cards::Cards, mankeys::AbstractDict, reskeys::AbstractDict; standard::Standard)
	disclaim!(mankeys, cards)
	tolerate!(mankeys, reskeys, standard)
end

#  The cards that an HDU of the type is made with without data
verify!(type::Type{<:AbstractHDU}, cards::Cards; standard::Standard) = verifylayout(type, cards, standard)

#  The records of cards that are made to be written
function verify!(cards::Cards; standard::Standard)
	verifyhierarch(cards, standard)
	verifyrecords(cards, standard)
end

#  What is changed, or found, before the values are verified. Return whether mandatory keywords were inferred from the stream
function repair!(standard::Standard, ::Reading, type::Type, cards::Cards, mankeys::AbstractDict, reskeys::AbstractDict, io::IO)
	disuse!(mankeys, reskeys, cards, standard)
	decided = decide!(type, cards, mankeys, reskeys, io)
	inferred = infer!(type, mankeys, reskeys, io) | decided
	verifyparamcount(type, io, mankeys)
	inferred
end

function repair!(standard::Standard, ::Writing, type::Type, cards::Cards, mankeys::AbstractDict, reskeys::AbstractDict, data)
	verifyhierarch(cards, standard)
	verify!(cards, mankeys, reskeys; standard)
	disuse!(mankeys, reskeys, cards, standard)
	recount!(type, cards, mankeys, reskeys, data)
	false
end

function repair!(standard::Standard, ::Compressing, type::Type, cards::Cards, mankeys::AbstractDict, reskeys::AbstractDict, ::Missing)
	tolerate!(mankeys, reskeys, standard)
	disuse!(mankeys, reskeys, cards, standard)
	false
end

function repair!(standard::Standard, ::Making, type::Type, cards::Cards, mankeys::AbstractDict, reskeys::AbstractDict, ::Missing)
	verifyhierarch(cards, standard)
	tolerate!(mankeys, reskeys, standard)
	false
end

function repair!(standard::Standard, ::Making, type::Type, cards::Cards, mankeys::AbstractDict, reskeys::AbstractDict, data)
	verifymade(type, cards, standard)
	false
end

#  The verify! of the type of HDU, and the data format of the keywords, or of the data that an HDU is made of. Return the cards and the format
function examine!(standard::Standard, ::Path, type::Type, cards::Cards, mankeys::AbstractDict, reskeys::AbstractDict, source)
	cards = follow(verify!, standard, standard, type, cards, mankeys, reskeys)
	(cards, DataFormat(type, missing, mankeys))
end

#  (a header of a file can have the parameters and groups of cfitsio, see `regroup!`)
function examine!(standard::Standard, ::Union{Reading, Writing}, type::Type, cards::Cards, mankeys::AbstractDict, reskeys::AbstractDict, source)
	groups = regroup!(standard, type, mankeys)
	cards = follow(verify!, standard, standard, type, cards, mankeys, reskeys)
	restore!(mankeys, groups)
	(cards, DataFormat(type, missing, mankeys))
end

function examine!(standard::Standard, ::Making, type::Type, cards::Cards, mankeys::AbstractDict, reskeys::AbstractDict, data::Union{AbstractArray, Tuple, NamedTuple})
	format = DataFormat(type, data, mankeys, reskeys)
	follow(verifycards!, standard, type, cards, mankeys, reskeys, format)
	(cards, format)
end

#  The checks of the records and of the whole header, after those of the values
conclude!(::Standard, ::Path, type::Type, cards::Cards, mankeys::AbstractDict, reskeys::AbstractDict) = nothing

function conclude!(standard::Standard, ::Writing, type::Type, cards::Cards, mankeys::AbstractDict, reskeys::AbstractDict)
	verifyrecords(cards, standard)
	verifyunused(type, cards)
	conform(standard, type, cards, mankeys)
end

function conclude!(standard::Standard, ::Reading, type::Type, cards::Cards, mankeys::AbstractDict, reskeys::AbstractDict)
	verifyrecord(type, cards, standard)
	verifyhierarch(cards, standard)
	verifyrecords(cards, standard)
	verifyunused(type, cards)
	verifyconventions(cards, standard)
	conform(standard, type, cards, mankeys)
	reject(standard, type, cards, mankeys, reskeys)
end


####    The verify! of the values of the keywords

"""
    verify!(standard, type, cards, mankeys, reskeys)

Verify the values of the mandatory and reserved keywords of a header, `mankeys` and `reskeys`, before
the data format is created from them. Return the cards. A verify! method of an HDU type corrects the cards and the
mandatory keywords, `mankeys`, when it is possible, and otherwise raises an error that names
the keyword and its value. The generic method raises an error if the value of a keyword that
does not have the type that `keywords(type)` lists for it, or warns, warns about the time keywords (Sect. 9), and warns if
the XTENSION value is not padded.

The verify! methods that also have a data format argument are for the HDU types that create
the format from data and then correct the header to match the data.
"""
function verify!(standard::Standard, type::Type{<:AbstractHDU}, cards::Cards, mankeys::AbstractDict, reskeys::AbstractDict)
	verifytypes!(keywords(type), mankeys, reskeys)
	verifymandatory(type, cards, mankeys, reskeys)
	verifyrange(cards)
	verifyscales(reskeys)
	#  The level of an extension is 1 for the highest level, and the levels of the extensions below it have higher values
	#  (Sect. 4.4.2.6)
	level = get(reskeys, "EXTLEVEL", 1)
	level isa Integer && level < 1 && @problem "EXTLEVEL must be 1 or more, with 1 the highest level (Sect. 4.4.2.6), " *
		"but its value is $level. It is read as it is."
	verifytime(type, cards)
	verifyindexes(cards)
	verifyxtension!(cards)
end

#  The integer of a value that is one, or a whole floating-point number, or a string of either, or nothing
wholenumber(value::Bool) = nothing
wholenumber(value::Integer) = value
wholenumber(value::Real) = isinteger(value) && typemin(Int) <= value <= typemax(Int) ? Int(value) : nothing
function wholenumber(value::AbstractString)
	number = quotednumber(value)
	isnothing(number) ? nothing : wholenumber(number)
end
wholenumber(value) = nothing
#  Whether a value is an integer that an Int holds, as the sizes, the offsets, and the undefined values of the data are
isint(value) = false
isint(value::Integer) = typemin(Int) <= value <= typemax(Int)
isint(::Bool) = false
#  That of the keyword of a header that is read, or the default
wholenumber(cards::Cards, key::AbstractString, default::Integer) = something(wholenumber(get(cards, key, default)), default)

#  The integers of a header are those of an Int64, a limit that the standard allows (Sect. 4.2.3), except for the offsets, which are 2^63 for the
#  unsigned 64-bit integers (Tables 11 and 19)
const OFFSETKEYS = r"^(BZERO|[TP]ZERO[1-9]\d{0,2})$"

oversized(value) = false
oversized(value::Integer) = !(typemin(Int64) <= value <= typemax(Int64))
oversized(value::Complex{<:Integer}) = oversized(real(value)) || oversized(imag(value))

function verifyrange(cards::Cards)
	large = unique(card.key for card in cards if oversized(card.value) && !occursin(OFFSETKEYS, card.key))
	isempty(large) || @problem "The integer value$(length(large) == 1 ? "" : "s") of $(listed(large)) $(length(large) == 1 ? "is" : "are") beyond " *
		"those of an Int64, which the integers of a header are limited to (Sect. 4.2.3). It is read as it is."
	nothing
end

#  A scale of 0 makes every physical value the zero, so the stored values cannot be written from them
function verifyscales(reskeys::AbstractDict)
	haskey(task_local_storage(), STRICTWRITE) && return nothing
	for key in sort!(collect(keys(reskeys)))
		value = reskeys[key]
		occursin(r"^(BSCALE|TSCAL\d+)$", key) && value isa Real && iszero(value) || continue
		zero_ = replace(key, "SCALE" => "ZERO", "SCAL" => "ZERO")
		@warn "$key is 0, so every physical value is its $zero_, and the stored values cannot be written from them. It is read as it is."
	end
	nothing
end

#  BLANK is for integer data, and is a value of the integers of BITPIX (Sect. 4.4.2.5)
function verifyblank(mankeys::AbstractDict, reskeys::AbstractDict)
	#  (a header that is being made has no BITPIX yet)
	bitpix = get(mankeys, "BITPIX", nothing)
	verifysentinel(reskeys, bitpix)
end

#  BLANK is the stored value of the undefined pixels, so it is a value of the integers of BITPIX
function verifysentinel(reskeys::AbstractDict, bitpix)
	haskey(reskeys, "BLANK") && bitpix isa Integer && bitpix < 0 && @problem "BLANK is for integer data (a positive BITPIX) only (Sect. 4.4.2.5), so it is not used."
	blank = get(reskeys, "BLANK", nothing)
	blank isa Integer && bitpix isa Integer && bitpix in (8, 16, 32, 64) || return nothing
	type = BITS2TYPE[bitpix]
	typemin(type) <= blank <= typemax(type) || @problem "BLANK, $blank, is not a value of the $type of the array, from $(typemin(type)) to " *
		"$(typemax(type)) (Sect. 4.4.2.5), so no value is undefined. It is read as it is."
	nothing
end

#  HIERARCH keywords that have other characters than those of a keyword are read and made, as other readers accept them, but do not follow the ESO convention, which is
#  a warning when a header is read or an HDU is made, and an error when it is written, unless `check` is false (see `problem`)
verifyhierarch(cards::Cards, ::CFITSio) = nothing
function verifyhierarch(cards::Cards, ::FITSv4)
	keys = [card.key for card in cards if typename(card) <: Hierarch && !occursin(HIERARCH_TOKENS, card.key)]
	if !isempty(keys)
		named = join(repr.(first(keys, 3)), ", ") * (length(keys) > 3 ? ", and $(length(keys) - 3) more" : "")
		problem("The HIERARCH keyword$(length(keys) == 1 ? " $named has" : "s $named have") other characters than A-Z, 0-9, - and _, which the convention does not " *
			"allow with standard = :fitsv4.")
	end
	nothing
end

#  The verification of the cards of an HDU that is made. An HDU that is made for a write (the table that a `ZTable` compresses) is not verified, since the write
#  verifies the cards that it writes
verifymade(::Type, cards::Cards, standard::Standard) = haskey(task_local_storage(), STRICTWRITE) ? nothing : verifyhierarch(cards, standard)

"""
	verifyindexes(cards)

Warn about a card whose keyword is the root of a mandatory or reserved keyword and an index that has leading zeros, e.g., NAXIS01 or TFORM001. The index of an indexed keyword
is a positive integer without leading zeros (Sect. 4.1.2.1), so the keyword is not that of the standard, and the card is read as an ordinary card. It is an error when it is written, unless the
check is turned off (see `problem`).
"""
function verifyindexes(cards::Cards)
	for card in cards
		key = card.key
		if occursin(r"^(PC|CD|PV|PS)\d+_\d+[A-Z]?$", key) && !occursin(WCSMATRIXPATTERN, key) && !occursin(WCSPARAMETERPATTERN, key)
			@problem "$key is not a keyword of a WCS, whose axes are from 1 to 99 and parameters from 0 to 99, without leading zeros (Sect. 8.2). It is read as " *
				"an ordinary keyword."
			continue
		end
		#  (the keywords of a WCS may have a version letter after the index)
		m = match(r"^(.*?)(0[0-9]+)([A-Z]?)$", key)
		isnothing(m) && continue
		m[1] in WCSROOTS || isempty(m[3]) && (m[1] in MANDATORYKEYS || m[1] in RESERVEDKEYS) || continue
		key in MANDATORYKEYS || key in RESERVEDKEYS || @problem "$key is the keyword $(m[1]) with the index $(m[2]), but the index of a keyword is a positive integer without " *
			"leading zeros (Sect. 4.1.2.1). It is read as an ordinary keyword."
	end
	nothing
end

####    What cfitsio does not open a file with, which is an error when a header is read with standard = :cfitsio

#  The keywords that cfitsio reads by their place in the header: the first is one of FIRSTKEYS, those of an array follow it, and those of a table follow them
const FIRSTKEYS = ("SIMPLE", "XTENSION")
const TABLEPLACES = ("PCOUNT", "GCOUNT", "TFIELDS")
#  The keywords whose numbers cfitsio does not read before a tab
const ARRAYTABS = ("BITPIX", "NAXIS", "NAXISn", "PCOUNT", "GCOUNT")
const TABLETABS = ("BITPIX", "NAXIS", "PCOUNT", "GCOUNT", "TFIELDS")
#  The keywords of a table whose numbers before a tab cfitsio runs out of memory on, so the header is read, with a warning
const CRASHTABS = ("NAXISn",)
#  The keywords that cfitsio takes by their place though they have no value, and those of an ASCII table
const BLANKPLACES = ("PCOUNT",)
const ASCIIPLACES = (BLANKPLACES..., "TFIELDS")

#  Those of a type of HDU, which the files of the types that differ define
places(::Type{<:AbstractHDU}) = ()
tabless(::Type{<:AbstractHDU}) = ARRAYTABS
#  The roots of the indexed keywords of the fields that cfitsio reads in upper case only
capitalized(::Type{<:AbstractHDU}) = ()
crashing(::Type{<:AbstractHDU}) = ()
#  The keywords before whose values cfitsio does not read a tab, though it reads a number that the tabs reach
untabbed(::Type{<:AbstractHDU}) = ("SIMPLE",)
#  The keywords that cfitsio reads as if they were others, or not there, if they are in lower case, if a tab is before or after their values, or
#  only if it is before them
lowered(::Type{<:AbstractHDU}) = ()
misled(::Type{<:AbstractHDU}) = ()
deceived(::Type{<:AbstractHDU}) = ()
#  The keywords that cfitsio does not read unless their values are integers
integral(::Type{<:AbstractHDU}) = ()
#  Whether cfitsio reads the header as that of an array, whose names of more than 8 characters are of printable ASCII characters
arrayed(::Type{<:AbstractHDU}) = true

reject(::Standard, ::Type, cards::Cards, mankeys::AbstractDict, reskeys::AbstractDict) = nothing
function reject(::CFITSio, type::Type, cards::Cards, mankeys::AbstractDict, reskeys::AbstractDict)
	silenced() && return nothing
	verifylong(type, cards)
	verifyplaces(type, cards, mankeys)
	verifytabs(type, cards)
	verifyintegers(type, cards)
	verifycase(type, cards, mankeys)
	verifynames(type, cards)
	verifyneeded(type, mankeys, reskeys)
	verifywidth(type, mankeys, reskeys)
	verifyranges(type, mankeys, reskeys)
	verifydisplay(type, mankeys, reskeys)
end

refuse(what::AbstractString) = throw(ArgumentError("CFITSIO does not open a file with a header $what. Read it with standard = :lenient or :fitsv4."))

#  Whether the card has the keyword, in upper case
inplace(card::Card, key::AbstractString) = card.key == key && card.format.lower & KEYCOLUMNS == NOLETTERS

#  Whether the card has a value that cfitsio takes by the place of its keyword
unvalued(::Type{<:AbstractHDU}) = BLANKPLACES
placed(type::Type, card::Card, key::AbstractString) =
    key in unvalued(type) || !commentary(card) && !ismissing(card.value) && sound(card, key)
sound(card::Card, key::AbstractString) = true
sound(card::Card{Invalid}, key::AbstractString) = recordname(card) == codeunits(key)

#  The name that cfitsio takes from a record: that of a HIERARCH record ends at its value indicator, and any other at the first space, equals sign, or NUL
const NAMEENDS = map(UInt8, (' ', '=', '\0'))
const LONGPREFIX = codeunits(HIERARCH * " ")
function recordname(card::Card)
	record = codeunits(card_image(card))
	long = length(record) > length(LONGPREFIX) && view(record, eachindex(LONGPREFIX)) == LONGPREFIX
	equals = long ? findfirst(==(UInt8('=')), record) : nothing
	if isnothing(equals)
		stop = findfirst(in(NAMEENDS), record)
		return view(record, 1:(isnothing(stop) ? length(record) : stop - 1))
	end
	start = findnext(!=(UInt8(' ')), record, length(LONGPREFIX) + 1)
	view(record, start:something(findprev(!=(UInt8(' ')), record, equals - 1), 0))
end

function verifylong(type::Type, cards::Cards)
	arrayed(type) || return nothing
	for card in cards
		#  (a record whose name has such a character is a comment, is invalid, or has the character among those of its blanks)
		card isa Union{Card{Comment}, Card{Invalid}} || !isempty(card.format.blanks) || continue
		name = recordname(card)
		all(in(PRINTABLEBYTES), view(name, KEYLENGTH+1:length(name))) ||
			refuse("with a name of more than $KEYLENGTH characters that has a character that is not printable ASCII")
	end
end

function verifyplaces(type::Type, cards::Cards, mankeys::AbstractDict)
	axes = ["NAXIS$j" for j = 1:get(mankeys, "NAXIS", 0)]
	expected = [FIRSTKEYS, tuple.(["BITPIX"; "NAXIS"; axes; places(type)...])...]
	for (j, keys) in enumerate(expected)
		j <= length(cards) && any(key -> inplace(cards[j], key) && placed(type, cards[j], key), keys) ||
			refuse("whose keyword $j is not $(join(keys, " or ")), in upper case and with a value")
	end
end

#  Whether a tab follows the value of the card
trailed(card::Card) = card.format.vend > 0 && any(==((valuebase(card.key, card.format) + card.format.vend + 1, UInt8(TAB))), card.format.blanks)

#  The column of the value of the card, and those of the tabs before it
valuecolumn(card::Card) = valuebase(card.key, card.format) + card.format.vbeg
leading(card::Card) = (Int(column) for (column, byte) in card.format.blanks if byte == UInt8(TAB) && column < valuecolumn(card))
led(card::Card) = !isempty(leading(card))
#  cfitsio skips the spaces before a value and takes a tab for its first character, so a number after it is read only if the tabs reach it
separated(card::Card) = led(card) && count(_ -> true, leading(card)) < valuecolumn(card) - minimum(leading(card))

function verifytabs(type::Type, cards::Cards)
	for card in cards
		isempty(card.format.blanks) && continue
		key = indexed(card.key)
		(key in untabbed(type) && led(card) || (key in tabless(type) || key in crashing(type)) && separated(card)) &&
			refuse("whose value of $(card.key) follows a tab")
		key in misled(type) && (led(card) || trailed(card)) && @warn "The value of $(card.key) has a tab before or after it, so CFITSIO " *
			"reads other values. It is read as it is."
		key in deceived(type) && led(card) && @warn "The value of $(card.key) follows a tab, so CFITSIO reads other values. It is read as it is."
		trailed(card) || continue
		key in tabless(type) && refuse("whose number of $(card.key) is followed by a tab")
		key in crashing(type) && @warn "The number of $(card.key) is followed by a tab, which CFITSIO runs out of memory on. It is read as it is."
	end
end

function verifyintegers(type::Type, cards::Cards)
	for key in integral(type)
		get(cards, key, 0) isa Integer || refuse("whose $key is not an integer")
	end
end

function verifycase(type::Type, cards::Cards, mankeys::AbstractDict)
	fields = 1:get(mankeys, "TFIELDS", 0)
	keys = Set(root * string(j) for root in capitalized(type) for j in fields)
	for card in cards
		inplace(card, card.key) && continue
		card.key in keys && refuse("whose keyword $(card.key) is in lower case")
		card.key in lowered(type) && @warn "The keyword $(card.key) is in lower case, so CFITSIO reads other values. It is read as it is."
	end
end

#  The names of the columns of a compressed image, which a type that has them verifies
verifynames(::Type, cards::Cards) = nothing

#  The keywords that cfitsio requires a value of, besides the mandatory ones that it places, which a type that has them lists
needed(::Type, mankeys::AbstractDict, reskeys::AbstractDict) = ()
function verifyneeded(type::Type, mankeys::AbstractDict, reskeys::AbstractDict)
	for key in needed(type, mankeys, reskeys)
		ismissing(get(() -> get(reskeys, key, missing), mankeys, key)) && refuse("that does not have $key with a value")
	end
end

#  The bytes of a row beyond the fields, which cfitsio does not take in a binary table
verifywidth(::Type, mankeys::AbstractDict, reskeys::AbstractDict) = nothing

#  The values with which cfitsio does not open a type of HDU, which the files of the types that have them define
verifyranges(::Type, mankeys::AbstractDict, reskeys::AbstractDict) = nothing

#  cfitsio cuts a string to the width of its TDISPn, so a narrower one is a warning, and the strings are read whole. The width is that of the first
#  digits of a format of one of its codes
const CUTCODES = "[AIOZFEDG]"
const CUTDISPLAY = Regex("^ *" * CUTCODES * "[^0-9]*" * "([0-9]+)", "i")

#  The keyword of the forms of the fields, and the number of characters of the strings of a field of a form, or nothing if it has none
formroot(::Type) = "TFORM"
stringwidth(::Type, form::AbstractString) = nothing

function verifydisplay(type::Type, mankeys::AbstractDict, reskeys::AbstractDict)
	for j in 1:get(mankeys, "TFIELDS", 0)
		display, form = get(reskeys, "TDISP$j", nothing), get(mankeys, formroot(type) * string(j), nothing)
		display isa AbstractString && form isa AbstractString || continue
		shown, width = match(CUTDISPLAY, display), stringwidth(type, rstrip(form))
		(isnothing(shown) || isnothing(width)) && continue
		cut = something(tryparse(Int, shown[1]), 0)
		0 < cut < width && @warn "TDISP$j, $(strip(display)), is narrower than the strings of field $j, which CFITSIO cuts to " *
			"$cut characters. They are read whole."
	end
end

####    What other readers take, and what of the records the standard does not allow

#  Whether the standard that is followed has the card as it is: not an invalid card, nor one that is read in a form that other readers take (see `repair`) and
#  that it does not take
readable(card::Card, standard::Standard) = valued(card, standard) && !nonascii(card) && !controlled(card) && textual(card, standard)
#  Whether a text, value, or card has a byte that is not ASCII
nonascii(text::AbstractString) = !isascii(text)
nonascii(value) = false
nonascii(card::Card) = any(nonascii, (card.key, card.value, card.comment, card.format.utext)) || any(>=(HIGHBYTE) ∘ last, card.format.blanks)
#  Whether the keyword field has a control character other than a tab, which is read as a space
controlled(card::Card) = !(all(legal, card.key) && isempty(card.format.blanks)) && !all(c -> c == TAB || legal(c), keywordfield(card))
keywordfield(card::Card) = match(KEYWORD_FIELD, bytewise(card_image(card))).match
#  Whether the standard takes the value of the card. (The text of commentary is checked by `textual`, and a HIERARCH
#  keyword by `verifyhierarch`, if the record is one that the reader of the standard reads as that card)
valued(card::Card, standard::Standard) = typename(card) != Invalid && (adheres(getstandard(card), standard) || strictly(card))
strictly(card::Card) = typename(card) <: CommentCardType &&
	basetype(typename(parsecard(card_image(card)))) == basetype(typename(card))
#  Commentary text is printable ASCII (Sect. 4.1.2.3), in which cfitsio takes tabs too
textual(card::Card, standard::Standard) = !(typename(card) <: Union{Comment, History}) || printable(standard, card.value)
printable(::CFITSio, text) = all(c -> ' ' <= c <= '~' || c == '\t', text)
printable(::FITSv4, text) = all(c -> ' ' <= c <= '~', text)

#  What of the records of a header the standard that is followed does not have (Sects. 4.1 and 4.2): records that it does not read, mandatory keywords
#  that are repeated, and, for the text of the standard, long strings of its keywords
function verifyrecords(cards::Cards, standard::Standard)
	invalid = unique(card.key for card in cards if !readable(card, standard))
	isempty(invalid) || problem("The record$(length(invalid) == 1 ? " of the keyword" : "s of the keywords") $(listed(invalid)) " *
		"$(length(invalid) == 1 ? "is" : "are") not of the form of a keyword record (Sects. 4.1 and 4.2). It is read as it is.")
	verifyremarks(cards, standard)
	verifyrepeats(cards)
	verifyconflicts(cards, standard)
	verifylongstrings(cards, standard)
end

#  Cards that the standard reads, but that other readers may read otherwise: those with a tab in the keyword field, and, with cfitsio, commentary
#  that it reads a value from. They are written as they were read, so they are warnings only when a header is read
function verifyremarks(cards::Cards, standard::Standard)
	haskey(task_local_storage(), STRICTWRITE) && return nothing
	keys = unique(card.key for card in cards if readable(card, standard) && !isempty(card.format.blanks) && TAB in keywordfield(card))
	isempty(keys) || @warn "The keyword field$(length(keys) == 1 ? " of" : "s of") $(listed(keys)) $(length(keys) == 1 ? "has" : "have") a tab, " *
		"which is read as a space (Sect. 3.2)."
	verifyvalueless(cards, standard)
end

#  Whether a value is a text that has an equals sign
equated(text::AbstractString) = occursin(EQUALS, text)
equated(value) = false

verifyvalueless(cards::Cards, ::Standard) = nothing
function verifyvalueless(cards::Cards, ::CFITSio)
	keys = unique(card.key for card in cards if typename(card) == Comment && equated(card.value) &&
		valueless(card, card_image(card)))
	isempty(keys) || @warn "CFITSIO reads a value from the commentary of $(listed(keys)), whose equals sign does not follow the keyword. " *
		"It is read as commentary."
	nothing
end

listed(keys) = join(repr.(first(keys, 3)), ", ") * (length(keys) > 3 ? ", and $(length(keys) - 3) more" : "")

#  A mandatory keyword appears once (Sect. 4.1.2.3)
function verifyrepeats(cards::Cards)
	seen, repeated = Set{String}(), String[]
	for card in cards
		typename(card) <: Value && isrootkey(MANDATORYKEYS, card.key) || continue
		card.key in seen ? push!(repeated, card.key) : push!(seen, card.key)
	end
	isempty(repeated) && return nothing
	later = sort!([key for (key, j) in chosencopies(cards) if j != findfirst(card -> card.key == key, cards)])
	problem("The mandatory keyword$(length(repeated) == 1 ? "" : "s") $(listed(unique(repeated))) " *
		"appear$(length(repeated) == 1 ? "s" : "") more than once (Sect. 4.1.2.3). The cards are read as they are." * copynote(later))
end

#  Another keyword with a value should not be repeated, and its value is indeterminate where the copies differ (Sect. 4.1.2.3)
verifyconflicts(cards::Cards, ::Standard) = nothing
function verifyconflicts(cards::Cards, ::FITSv4)
	values, repeated, differing = Dict{String, Any}(), String[], String[]
	for card in cards
		typename(card) <: Union{Value, Hierarch} && !isrootkey(MANDATORYKEYS, card.key) || continue
		haskey(values, card.key) ? push!(isequal(values[card.key], card.value) ? repeated : differing, card.key) : (values[card.key] = card.value)
	end
	unique!(differing)
	isempty(differing) || problem("The keyword$(length(differing) == 1 ? "" : "s") $(listed(differing)) $(length(differing) == 1 ? "appears" : "appear") " *
		"more than once with different values, so the value is indeterminate (Sect. 4.1.2.3). The cards are read as they are.")
	same = setdiff(repeated, differing)
	isempty(same) || @warn "The keyword$(length(same) == 1 ? "" : "s") $(listed(same)) $(length(same) == 1 ? "appears" : "appear") more than once, " *
		"but should not (Sect. 4.1.2.3). The cards are read as they are."
	nothing
end

#  Which of the copies of a keyword is read, if it is not the first
copynote(keys) = isempty(keys) ? "" : " Of $(listed(keys)), a later copy is used, since only it fits the rows of the table."

#  CONTINUE is not used with the keywords that the standard defines, none of which is declared to be a long string (Sect. 4.2.1.2), but cfitsio continues any string
verifylongstrings(cards::Cards, ::CFITSio) = nothing
function verifylongstrings(cards::Cards, ::FITSv4)
	long = String[cards[j].key for j in 1:length(cards)-1 if typename(cards[j]) <: Value && continued(cards[j]) &&
		typename(cards[j+1]) == Continue && isstandardkey(cards[j].key)]
	isempty(long) || problem("The string$(length(long) == 1 ? "" : "s") of $(listed(long)) $(length(long) == 1 ? "is" : "are") continued with CONTINUE, which is not " *
		"used with the keywords that the Standard defines (Sect. 4.2.1.2). It is read as it is.")
	nothing
end
isstandardkey(key::AbstractString) = isrootkey(MANDATORYKEYS, key) || isrootkey(RESERVEDKEYS, key) || isrootkey(WCSROOTS, key)

#  The conventions that are not part of the FITS Standard 4.0, which the text of the standard reads with a warning. HIERARCH is taken to be part of it
verifyconventions(cards::Cards, ::CFITSio) = nothing
function verifyconventions(cards::Cards, ::FITSv4)
	ctypes = String[card.value for card in cards if occursin(CTYPEKEY, card.key) && card.value isa AbstractString]
	found = String[]
	any(hassip, ctypes) && push!(found, "the SIP distortion")
	for code in ("TPV", "TNX", "ZPX")
		any(ctype -> endswith(rstrip(ctype), "-" * code), ctypes) && push!(found, "the $code projection")
	end
	isempty(ctypes) && !isnothing(dssvalues(cards)) && push!(found, "the plate solution of the DSS")
	isempty(found) || @warn "The header uses $(join(found, ", ", ", and ")), which the FITS Standard 4.0 does not define. The header is read as the convention says."
	nothing
end

#  The names of XTENSION that cfitsio takes for those of the standard, which are those of older images and binary tables
const XTENSIONALIASES = Dict("IUEIMAGE" => "IMAGE", "A3DTABLE" => "BINTABLE", "3DTABLE" => "BINTABLE")
#  The names of the extensions of the standard (Sect. 7)
const XTENSIONNAMES = ("IMAGE", "TABLE", "BINTABLE")
aliased(name::AbstractString) = get(XTENSIONALIASES, name, String(name))

#  The name of an extension as the standard that is followed takes it. cfitsio skips the blanks before a name, and reads a name that it does not know as an
#  image, so IMAGE may be in any case, and `standard = :lenient` takes every name in any case
function extensionname(standard::Standard, value::AbstractString)
	name = String(rstrip(value))
	accepting(standard) || return name
	form = aliased(strip(value))
	form in XTENSIONNAMES && return form
	form = aliased(uppercase(strip(value)))
	form in XTENSIONNAMES && (silenced() || form == "IMAGE") ? form : name
end

#  GROUPS is T (Sect. 6.1.1). An integer that is not 0, and the string T, are read as T, so that the groups are not lost when the file is written
grouped(value::Bool) = value
grouped(value::Integer) = value != 0
grouped(value::AbstractString) = strip(value) == "T"
grouped(value) = false

function verifygrouped!(mankeys::AbstractDict)
	value = get(mankeys, "GROUPS", false)
	(value isa Bool || !grouped(value) || !isequal(get(mankeys, "NAXIS1", nothing), 0)) && return nothing
	mankeys["GROUPS"] = true
	@problem "GROUPS must be a logical, T or F, but its value is $(repr(value)). It is read as T."
end

#  A name of an extension that is blank, or that is that of the standard in another case or after blanks, and that is not taken as it
function verifyspelling!(mankeys::AbstractDict, standard::Standard)
	value = get(mankeys, "XTENSION", nothing)
	value isa AbstractString || return nothing
	name, form = extensionname(standard, value), uppercase(strip(value))
	name == rstrip(value) || (mankeys["XTENSION"] = name)
	if isempty(form)
		@problem "XTENSION is blank, which names no extension (Sect. 4.4.1.2). It is read as a Conform HDU, and its data are not scaled."
	elseif form != rstrip(value) && !(name in XTENSIONNAMES) && aliased(form) in XTENSIONNAMES
		@problem "XTENSION is $(repr(value)), but the names of the extensions are upper case, with no blanks before them (Sect. 4.4.1.2). " *
			"It is read as a Conform HDU, and its data are not scaled."
	end
	nothing
end

#  The TFORMn of a binary table that cfitsio takes, which may be in lower case and have spaces before it
const BINARYVARIANT = r"^\s*(\d*)\s*([PQpq]?)([LXBIJKAEDCMlxbijkaedcm])(.*)$"
#  The integers of the structure of compressed data, which cfitsio takes from whole floating-point numbers
const ZINTEGERKEYS = r"^(ZBITPIX|ZNAXIS\d*|ZTILE\d+|ZTILELEN|ZDITHER0)$"
#  The keywords of numbers that the data are read with, which cfitsio takes from a string
const NUMERICKEYS = r"^(BSCALE|BZERO|BLANK|DATAMIN|DATAMAX|PSCAL\d+|PZERO\d+|TSCAL\d+|TZERO\d+|TNULL\d+|THEAP|ZTHEAP|ZBITPIX|ZNAXIS\d*|ZTILE\d+|ZTILELEN|ZDITHER0)$"

####    The cards of the scales, the zeros, and the undefined values

#  The keywords of the scales, the zeros, and the undefined values, which the data of arrays and of columns are read with, and those of them that cfitsio reads the
#  data with, which are not the PSCALn and PZEROn of random groups
const DATAKEYS = r"^(BSCALE|BZERO|BLANK|PSCAL\d+|PZERO\d+|TSCAL\d+|TZERO\d+|TNULL\d+)$"
const CFITSIOKEYS = r"^(BSCALE|BZERO|BLANK|TSCAL\d+|TZERO\d+|TNULL\d+)$"
const UNDEFINEDKEYS = r"^(BLANK|TNULL\d+)$"
#  The image of a card whose number has a lower case exponent letter d, e.g., 2.0d0
const LOWERD = r"^.{8}=[ \t]*[+-]?[0-9]*\.?[0-9]*d *[+-]?[0-9]"

#  The image of a card whose number is followed by a tab
const TABBED = r"^.{8}=[^/]*[0-9.] *\t"
#  The keywords of the scale and the zero of an array
const SCALEKEYS = r"^(BSCALE|BZERO)$"

#  A record that has no value indicator after a keyword, which is commentary text, and has no value (Sect. 4.1.2.3)
commentary(card) = typename(card) == Comment && !haskey(COMMENTKEY, card.key)

#  The XTENSION of a header, or of the HDU that is made of a type, whose cards may not have it
extensionof(mankeys::AbstractDict) = rstrip(string(get(mankeys, "XTENSION", "")))
extensionof(::Type, cards::Cards) = rstrip(string(get(cards, "XTENSION", "")))

#  The TNULLn of an ASCII table is a string, and not a number
textkey(key::AbstractString, extension::AbstractString) = extension == "TABLE" && startswith(key, "TNULL")

#  The number of the value of one of those keywords, which may be in a string, and which is an integer for an undefined value, or nothing
function datanumber(key::AbstractString, value)
	number = value isa AbstractString ? quotednumber(value) : value
	number isa Real && !(number isa Bool) || return nothing
	occursin(UNDEFINEDKEYS, key) || return number
	number isa Integer ? number : wholenumber(number)
end

#  What a card of those keywords has that not every standard reads it with, or nothing
function oddity(card, extension::AbstractString)
	key = card.key
	occursin(DATAKEYS, key) || return nothing
	commentary(card) && return :commentary
	text = textkey(key, extension)
	#  (a PSCALn or PZEROn that is not a number is an error, since the parameters cannot be read without it)
	text || !isnothing(datanumber(key, card.value)) || return occursin(CFITSIOKEYS, key) ? :value : nothing
	card.format.lower & KEYCOLUMNS == NOLETTERS || return :keyword
	image = card.format.lower == NOLETTERS && isempty(card.format.blanks) ? "" : card_image(card)
	occursin(LOWERD, image) && return :exponent
	occursin(TABBED, image) && return :tab
	text && return nothing
	card.value isa AbstractString && return :string
	occursin(UNDEFINEDKEYS, key) && !(card.value isa Integer) && return :float
	nothing
end

#  Whether the data are read without the value of a card that has the oddity `what`. cfitsio reads the keywords of an array and of a column only as the
#  standard has them, but finds those of a compressed image in either case, and reads their numbers from strings
disused(::FITSv4, card, what::Symbol, compressed::Bool) = what in (:commentary, :value)
disused(::CFITSio, card, what::Symbol, compressed::Bool) =
	what in (:commentary, :value) || occursin(CFITSIOKEYS, card.key) && (what in (:exponent, :tab) || !compressed)

#  Whether the value of a card is that of the standard by its syntax. The text of the standard takes it whatever its syntax, which is warned of (see
#  `verifyrecords`)
taken(card::Card, standard::Standard) = valued(card, standard)
taken(card::Card, ::FITSv4) = typename(card) != Invalid

#  With `standard = :lenient`, every number that can be understood is used
function disused(card, standard::Standard, extension::AbstractString, compressed::Bool)
	occursin(DATAKEYS, card.key) || return false
	silenced() && return occursin(CFITSIOKEYS, card.key) && !textkey(card.key, extension) && isnothing(datanumber(card.key, card.value))
	!taken(card, standard) || disused(standard, card, oddity(card, extension), compressed)
end

#  cfitsio reads a quantized floating-point image by the ZSCALE and ZZERO of its tiles, without its BSCALE and BZERO
unscaled(::Standard, mankeys::AbstractDict, reskeys::AbstractDict) = false
function unscaled(::CFITSio, mankeys::AbstractDict, reskeys::AbstractDict)
	!silenced() && compressedimage(mankeys, reskeys) || return false
	bitpix = wholenumber(get(mankeys, "ZBITPIX", get(reskeys, "ZBITPIX", nothing)))
	!isnothing(bitpix) && bitpix < 0 &&
		any(((key, value),) -> startswith(key, "TTYPE") && value isa AbstractString && uppercase(strip(value)) == "ZSCALE", reskeys)
end
function unscaled(standard::Standard, cards::Cards)
	mankeys, reskeys = getreservedkeys(cards)
	unscaled(standard, mankeys, reskeys)
end
scaling(scale, zero) = scale isa Real && zero isa Real && !(scale == 1 && zero == 0)

#  Leave out of the keywords of a header the scales, the zeros, and the undefined values that the data are not read with, and make integers of the undefined
#  values that are used and are not. It is a warning of a header that is read or an HDU that is made, but what cfitsio does not use is written as it is
function disuse!(mankeys::AbstractDict, reskeys::AbstractDict, cards::Cards, standard::Standard)
	extension = extensionof(mankeys)
	compressed = compressedimage(mankeys, reskeys)
	writing = haskey(task_local_storage(), STRICTWRITE)
	#  (a record that has no value indicator is passed over if a card gives its keyword a value)
	valued_ = Set(card.key for card in cards if !commentary(card))
	last_ = Dict(card.key => card for card in cards if occursin(DATAKEYS, card.key) && !(commentary(card) && card.key in valued_))
	for card in cards
		key = card.key
		occursin(DATAKEYS, key) && isrootkey(RESERVEDKEYS, key) || continue
		if commentary(card)
			unmarked(standard) || writing || @warn "$key has no value indicator, so its record is commentary text (Sect. 4.1.2.3), and is not used."
			#  (the value of a record is among the keywords only if it was read, and is used if it is a number)
			get(last_, key, nothing) === card && haskey(reskeys, key) && !textkey(key, extension) || continue
			number = datanumber(key, reskeys[key])
			if !isnothing(number)
				reskeys[key] = number
			elseif occursin(CFITSIOKEYS, key)
				delete!(reskeys, key)
				!unmarked(standard) || silenced() || report(Val(:value), card, writing)
			end
			continue
		end
		get(last_, key, nothing) === card && haskey(reskeys, key) || continue
		what = oddity(card, extension)
		isnothing(what) && continue
		#  (cfitsio does not use a scale or a zero that is a string, whatever it is, so it is written as it is)
		what == :value && accepting(standard) && card.value isa AbstractString && !occursin(UNDEFINEDKEYS, key) && (what = :string)
		if disused(card, standard, extension, compressed)
			delete!(reskeys, key)
			#  (a record that the standard does not have is named by `verifyrecords`)
			silenced() || !readable(card, standard) || report(Val(what), card, writing)
		elseif !textkey(key, extension)
			number = datanumber(key, card.value)
			what == :float && !accepting(standard) && @problem "$key must be an integer, but its value is $(repr(card.value)). It is read as $number."
			reskeys[key] = number
		end
	end
	if unscaled(standard, mankeys, reskeys) && scaling(get(reskeys, "BSCALE", 1), get(reskeys, "BZERO", 0))
		delete!(reskeys, "BSCALE")
		delete!(reskeys, "BZERO")
		writing || @warn "cfitsio does not use the BSCALE and BZERO of a quantized floating-point image, so they are not used. Use standard = :fitsv4 to apply them."
	end
	nothing
end

#  The message of a card that is not used: a value that is not a number is a problem of a write, and the others are what cfitsio does not use
function report(::Val{:value}, card, writing::Bool)
	what = occursin(UNDEFINEDKEYS, card.key) ? "an integer" : "a number"
	@problem "$(card.key) must be $what, but its value is $(repr(card.value)), so it is not used."
end
report(::Val{:string}, card, writing::Bool) = writing ||
	@warn "$(card.key) is the string $(repr(card.value)), but its value is a number (Sect. 4.2). As cfitsio does, it is not used."
report(::Val{:keyword}, card, writing::Bool) = writing || @warn "The keyword of $(card.key) is in lower case. As cfitsio does, it is not used."
report(::Val{:exponent}, card, writing::Bool) = writing || @warn "The exponent letter of $(card.key) is a lower case d. As cfitsio does, it is not used."
report(::Val{:tab}, card, writing::Bool) = writing || @warn "The number of $(card.key) is followed by a tab. As cfitsio does, it is not used."
report(::Val{:float}, card, writing::Bool) = writing || @warn "$(card.key) is $(repr(card.value)), which is not written as an integer. As cfitsio does, it is not used."

compressedimage(mankeys::AbstractDict, reskeys::AbstractDict) = get(mankeys, "ZIMAGE", get(reskeys, "ZIMAGE", false)) === true

#  Whether the data were read with `standard = :lenient`, which reads them with every number that can be understood (see `remembered`)
lenientread(source::LazyArray) = haskey(source.keywds, :quiet)
lenientread(::Nothing) = false
#  Whether the data were read with the text of the standard, whose header is read as that of a lenient read
checkedread(source::LazyArray) = haskey(source.keywds, :checked)
checkedread(::Nothing) = false

#  A card as every standard reads it, i.e., with the keyword in upper case and a number that is not in a string
function numbered(card::Card, extension::AbstractString)
	isnothing(oddity(card, extension)) && return card
	textkey(card.key, extension) && return Card(card.key, card.value, card.comment)
	number = datanumber(card.key, card.value)
	isnothing(number) ? card : Card(card.key, number, card.comment)
end
#  (a scale, a zero, or an undefined value that is not a number is not read, so it is left out)
numbered(cards::Cards, extension::AbstractString) = Card{<:Any}[numbered(card, extension) for card in cards if !unnumbered(card, extension)]
unnumbered(card::Card, extension::AbstractString) = occursin(CFITSIOKEYS, card.key) && !commentary(card) && !textkey(card.key, extension) &&
	isnothing(datanumber(card.key, card.value))

#  A card of those keywords that is repeated after it, so the data are not read with it
function superseded(cards::Cards)
	used = Dict(card.key => card for card in cards if occursin(DATAKEYS, card.key) && !commentary(card))
	card -> haskey(used, card.key) && !commentary(card) && used[card.key] !== card
end

#  The cards for an HDU of the values that were read from an array with these cards, or from a compressed image: the cards that the values were read without are
#  left out, and those that they were read with are written as every standard reads them. Commentary text is kept
function adapted(cards::Cards, standard::Standard, extension::AbstractString, compressed::Bool)
	kards = Card{<:Any}[]
	repeated = superseded(cards)
	for card in cards
		repeated(card) && continue
		if commentary(card) || isnothing(oddity(card, extension))
			push!(kards, card)
		elseif !disused(card, standard, extension, compressed)
			push!(kards, numbered(card, extension))
		end
	end
	kards
end

#  Whether the data have undefined values, those of the BLANK of an array, or of the TNULLn of the column n
undefinedin(data, key::AbstractString) = holds(T -> Missing <: T, data, key)
#  Whether the data of the keyword are floating-point values, which those of an integer are if they were scaled
floatingin(data, key::AbstractString) = holds(T -> nonmissingtype(T) <: AbstractFloat, data, key)

#  Whether the type of the elements of the data of the keyword, those of the array or of the column n, is one that is tested for
holds(test, data, key::AbstractString) = false
holds(test, ::Missing, key::AbstractString) = true
holds(test, data::AbstractArray, key::AbstractString) = test(eltype(data))
holds(test, data::AbstractArray{<:NamedTuple}, key::AbstractString) = any(record -> holds(test, record, key), data)
function holds(test, data::Union{Tuple, NamedTuple}, key::AbstractString)
	m = match(r"\d+$", key)
	#  (the array of random groups is the last of its values)
	n = isnothing(m) ? length(data) : Base.parse(Int, m.match)
	1 <= n <= length(data) && holds(test, data[n], key)
end

#  Whether the data have values that are those of the data only with the keyword: undefined values, or scaled ones
needs(data, key::AbstractString) = occursin(UNDEFINEDKEYS, key) ? undefinedin(data, key) : floatingin(data, key)

#  The cards of a copy, whose records of scales, zeros, and undefined values that have no value indicator, which `standard = :lenient` applies to the data,
#  are written with one if the data need them, and are otherwise left out, since they would be applied to data that do not
function applied(cards::Cards, data)
	kards = Card{<:Any}[]
	for card in cards
		parsed = commentary(card) && occursin(DATAKEYS, card.key) ? parsevaluecomment(Value, unblanked(card.value); standard = Lenient(), units = false) : nothing
		number = isnothing(parsed) ? nothing : datanumber(card.key, first(parsed))
		if isnothing(number)
			push!(kards, card)
		elseif needs(data, card.key)
			@warn "The record of $(card.key) is not of the form of a keyword record (Sects. 4.1 and 4.2), so it is written in that form."
			push!(kards, Card(card.key, number, parsed[3]))
		else
			@warn "The record of $(card.key) is not of the form of a keyword record (Sects. 4.1 and 4.2), so it is left out."
		end
	end
	kards
end

#  Whether the card of a copy is kept as it is, because its value is not used. The text of the standard uses the value of every record that is read, so
#  the others are written in its form
verbatim(card::Card, standard::Standard) = !readable(card, standard)
verbatim(card::Card, ::FITSv4) = typename(card) == Invalid

#  The cards of an HDU that is made from data, which may be the cards of an HDU that the data were read from: those that the standard does not read the data with
#  are left out, since another standard, or a compressed image, would apply them to the data, and those that it does are written as every standard reads them. The
#  undefined values of the data keep their keyword. A card of a value that is not a number is kept, and is the error of the HDU that is made
function madecards(given::Cards, standard::Standard, extension::AbstractString, data)
	cards = applied(given, data)
	mankeys, reskeys = getreservedkeys(cards)
	compressed = compressedimage(mankeys, reskeys)
	ignored = unscaled(standard, mankeys, reskeys) && scaling(get(reskeys, "BSCALE", 1), get(reskeys, "BZERO", 0))
	ignored && @warn "cfitsio does not use the BSCALE and BZERO of a quantized floating-point image, so they are left out."
	kards = Card{<:Any}[]
	repeated = superseded(cards)
	for card in cards
		what = commentary(card) ? nothing : oddity(card, extension)
		if repeated(card) || ignored && occursin(SCALEKEYS, card.key)
			continue
		elseif what == :value && !readable(card, standard)
			@warn "The record of $(card.key) is not of the form of a keyword record (Sects. 4.1 and 4.2), so it is left out."
		elseif isnothing(what) || what == :value || verbatim(card, standard)
			push!(kards, card)
		elseif !disused(card, standard, extension, compressed) ||
			occursin(UNDEFINEDKEYS, card.key) && !isnothing(datanumber(card.key, card.value)) && undefinedin(data, card.key)
			what in (:string, :float) && !accepting(standard) && @warn "$(card.key) is $(repr(card.value)), which is written as a number."
			readable(card, standard) ||
				@warn "The record of $(card.key) is not of the form of a keyword record (Sects. 4.1 and 4.2), so it is written in that form."
			push!(kards, numbered(card, extension))
		else
			report(Val(what), card, false)
		end
	end
	kards
end

#  The cards of the HDU of an array, without those that its data were not read with
function usedcards(hdu::HDU)
	cards, standard = getfield(hdu, :cards), getfield(hdu, :standard)
	lenientread(lazysource(getfield(hdu, :data))) ? numbered(cards, "") : adapted(cards, standard, "", false)
end

#  A format of real numbers of an ASCII table without its decimals, e.g., F8, which cfitsio reads as F8.0
const WHOLEREAL = r"^([FED][0-9]+) *$"

#  Change the values of the mandatory and reserved keywords that can be understood to those of the standard: numbers in strings, and the formats of real numbers
#  of an ASCII table without decimals, which are a problem if the standard that is followed does not take them as cfitsio does, and the older names of XTENSION and
#  the TFORMn of a table, which are changed only if it does. With `standard = :lenient`, the ZFORMn and ZCTYPn of a compressed table may be in lower case, which
#  cfitsio does not read, and a BLANK, DATAMIN, or DATAMAX that is not a number that can be used is left out. The scales, the zeros, and the undefined values that the data
#  are not read with are left out by `disuse!`. The cards are not changed, so they are written as they are
function tolerate!(mankeys::AbstractDict, reskeys::AbstractDict, standard::Standard)
	verifyspelling!(mankeys, standard)
	verifygrouped!(mankeys)
	zipped = any(key -> get(mankeys, key, get(reskeys, key, false)) === true, ("ZIMAGE", "ZTABLE"))
	extension = rstrip(string(get(mankeys, "XTENSION", "")))
	for keys in (mankeys, reskeys), (key, value) in collect(keys)
		#  a keyword of both is a problem once
		once = keys === reskeys || !haskey(reskeys, key)
		if value isa AbstractFloat && zipped && occursin(ZINTEGERKEYS, key) && !isnothing(wholenumber(value))
			keys[key] = wholenumber(value)
			accepting(standard) || !once || @problem "$key is $value, but its value is an integer (Sect. 4.2). It is read as $(keys[key])."
		end
		value isa AbstractString || continue
		if occursin(r"^TFORM\d+$", key)
			keys[key] = plainform(Val(Symbol(extension)), value)
			accepting(standard) || !once || rstrip(keys[key]) == rstrip(value) || @problem "$key is $(repr(value)), but the format codes are upper case, " *
				"with no spaces before them (Sects. 7.2.1 and 7.3.1). It is read as $(repr(String(rstrip(keys[key]))))."
			extension == "TABLE" && decimals!(keys, key, standard; report = once)
		#  (a header that is read in lower case is written too, where it is a problem)
		elseif occursin(r"^ZFORM\d+$", key) && (silenced() || haskey(task_local_storage(), STRICTWRITE))
			form = plainform(Val(:BINTABLE), value)
			form == value && continue
			keys[key] = form
			silenced() || !once || @problem "$key is $(repr(value)), but the format codes are upper case (Sect. 7.3.1). It is read in upper case."
		#  the algorithms of a compressed table too, which are read in upper case only with `standard = :lenient`
		elseif occursin(r"^ZCTYP\d+$", key) && value != uppercase(value) && !silenced() && !surplus(key, mankeys, reskeys) &&
			get(mankeys, "ZTABLE", get(reskeys, "ZTABLE", false)) === true
			message = "$key is $(repr(value)), but the names of the algorithms are upper case (Sect. 10.3.5)."
			haskey(task_local_storage(), STRICTWRITE) || throw(ArgumentError(message))
			once && @problem message
		#  the TNULLn of an ASCII table is a string
		elseif occursin(NUMERICKEYS, key) && !(extension == "TABLE" && startswith(key, "TNULL"))
			number = quotednumber(value)
			isnothing(number) && continue
			keys[key] = number
			accepting(standard) || !once || @problem "$key is the string $(repr(value)), but its value is a number (Sect. 4.2). It is read as the number."
		end
	end
	silenced() || return nothing
	haskey(reskeys, "BLANK") && isnothing(datanumber("BLANK", reskeys["BLANK"])) && delete!(reskeys, "BLANK")
	for key in ("DATAMIN", "DATAMAX")
		haskey(reskeys, key) && !(reskeys[key] isa Real) && delete!(reskeys, key)
	end
	nothing
end

function decimals!(keys::AbstractDict, key::AbstractString, standard::Standard; report::Bool = true)
	m = match(WHOLEREAL, keys[key])
	isnothing(m) && return nothing
	form, keys[key] = keys[key], m[1] * ".0"
	accepting(standard) || !report || @problem "$key is $(repr(form)), but a format of real numbers is Fw.d, Ew.d, or Dw.d (Table 15). It is read as $(keys[key])."
	nothing
end

plainform(::Val, form::AbstractString) = form
function plainform(::Val{:BINTABLE}, form::AbstractString)
	m = match(BINARYVARIANT, form)
	isnothing(m) ? form : m[1] * uppercase(m[2]) * uppercase(m[3]) * m[4]
end
plainform(::Val{:TABLE}, form::AbstractString) = uppercase(strip(form))

#  The number of a string that is a number, or nothing
function quotednumber(text::AbstractString)
	text = strip(text)
	occursin(NUMBERTEXT, text) ? parsenumber(text) : nothing
end
const NUMBERTEXT = Regex("^" * NUMBER_ANYCASE * "\$")

#  Is `text` a date of the form YYYY-MM-DD, YYYY-MM-DDThh:mm:ss[.sss...], or, before 2000, DD/MM/YY (Sect. 4.4.2.1)?
function isdatestring(text::AbstractString)
	m = match(r"^(\d{4}|[+-]\d{5})-(\d{2})-(\d{2})(?:T(\d{2}):(\d{2}):(\d{2})(?:\.\d+)?)?$", text)
	if !isnothing(m)
		year, month, day = parse.(Int, m.captures[1:3])
		time = isnothing(m[4]) ? (0, 0, 0) : parse.(Int, m.captures[4:6])
		return isdate(year, month, day) && time[1] < 24 && time[2] < 60 && time[3] < 61
	end
	m = match(r"^(\d{2})/(\d{2})/(\d{2})$", text)
	isnothing(m) ? false : isdate(1900 + parse(Int, m[3]), parse(Int, m[2]), parse(Int, m[1]))
end

function isdate(year::Integer, month::Integer, day::Integer)
	leap = year % 4 == 0 && (year % 100 != 0 || year % 400 == 0)
	ndays = (31, leap ? 29 : 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31)
	1 <= month <= 12 && 1 <= day <= ndays[month]
end

"""
	verifyvalue(keys, key, allowed, requirement)

Raise an `ArgumentError` that names the keyword and its value if the keyword `key` is in the dictionary
`keys`, of the mandatory keywords, and its value is not in `allowed`, e.g., a range or a tuple of values.
`requirement` describes the allowed values for the message, e.g., "the integer 0". A keyword that is not in
`keys` is not verified, since the header of an HDU that is created without cards has no keywords. The
value is an integer, which `verifytypes!` verifies first.
"""
function verifyvalue(keys::AbstractDict, key::AbstractString, allowed, requirement::AbstractString)
	haskey(keys, key) && !(keys[key] in allowed) &&
		throw(ArgumentError("$key must be $requirement, but its value is $(repr(keys[key]))."))
	nothing
end

#  A mandatory keyword of a table that has one value, without which cfitsio does not open the file, is read as that value by the other standards
function settle!(mankeys::AbstractDict, key::AbstractString, value::Integer, requirement::AbstractString)
	refusing(governing()) && return verifyvalue(mankeys, key, value:value, requirement)
	haskey(mankeys, key) && mankeys[key] != value || return nothing
	@problem "$key must be $requirement, but its value is $(repr(mankeys[key])). It is read as $value."
	mankeys[key] = value
	nothing
end

#  The requirement of the value of BITPIX of the data types of an array (Table 8)
verifybitpix(mankeys::AbstractDict) = verifyvalue(mankeys, "BITPIX", BITPIXVALUES,
	"one of $(join(BITPIXVALUES[1:end-1], ", ")), or $(BITPIXVALUES[end])")

"""
	verifyaxes(mankeys)

Verify the NAXISn keywords of an HDU, from NAXIS1 to NAXIS, in the dictionary `mankeys` of the
mandatory keywords. It is an error, since the size of the data cannot be determined, if NAXISn is missing for
an n from 1 to NAXIS, or if it is negative. It is a warning, since the extra keywords are not used, if
NAXISn is present for an n greater than NAXIS. A header with no NAXIS is not verified. Random groups, whose
NAXIS1 is 0, have their own method (Sects. 4.4.1.1, 7.1.1, 7.2.1, and 7.3.1).
"""
function verifyaxes(mankeys::AbstractDict)
	N = get(mankeys, "NAXIS", nothing)
	isnothing(N) && return nothing
	for j = 1:N
		haskey(mankeys, "NAXIS$j") || throw(ArgumentError("NAXIS$j is missing, but NAXIS is $N."))
		verifyvalue(mankeys, "NAXIS$j", 0:typemax(Int), "non-negative")
	end
	for key in sort!(collect(keys(mankeys)))
		m = match(r"^NAXIS(\d+)$", key)
		!isnothing(m) && Base.parse(Int, m[1]) > max(N, 0) && @problem "$key is beyond NAXIS $N, and is not used."
	end
	nothing
end



"""
	verifyxtension!(cards)

Warn if the value of the XTENSION card is not padded to 8 characters, as the standard requires,
and return the cards unchanged. A file may have the value written without the padding, e.g.,
`'TABLE'`, which is read without error, since the trailing spaces of a string are not significant,
and the file is written as it was read, so the card is not changed. The width of the value is the
width of the string on the card, and not the value.
"""
function verifyxtension!(cards::Cards)
	j = Base.findfirst("XTENSION", cards)
	ismissing(j) && return cards
	card = cards[j]
	value, format = card.value, card.format
	if value isa AbstractString && rstrip(uppercase(value)) in XTENSION_VALUES && format.vbeg > 0 &&
		format.vend - format.vbeg - 1 < XTENSIONLENGTH
		@problem "The XTENSION value '$value' is not padded to $XTENSIONLENGTH characters."
	end
	cards
end

#  The mandatory keywords of a type of HDU (see `verifymandatory`): those that are first in the header, in order, and those that are anywhere
#  after them. An entry that is a pair has the value that a missing keyword is read with, or a pair of it and the reason for it, and a keyword
#  without one cannot be missing
function mandatory end

const MAXAXES = 999

#  The keyword whose value is the greatest index of an indexed keyword, and the greatest value that it can have. A header with a greater number of
#  axes has no indexed keywords to look for, and the value is reported by the HDU. A count of fields has no limit here, since the first keyword
#  that is missing is an error
const INDEXCOUNTS = Dict("NAXISn" => ("NAXIS", MAXAXES), "ZNAXISn" => ("ZNAXIS", MAXAXES), "TFORMn" => ("TFIELDS", Inf),
	"TBCOLn" => ("TFIELDS", Inf), "ZFORMn" => ("TFIELDS", Inf))

#  The values of the mandatory keywords that the cards which an HDU is made of may leave out, whose keywords are made when it is created
assumed(::Type{<:AbstractHDU}) = ()

entryname(entry::AbstractString) = entry
entryname(entry::Pair) = first(entry)

missingkeyword(key::AbstractString, list) = throw(ArgumentError("$key is missing, but it is a mandatory keyword of $(list.header) ($(list.section))."))
missingkeyword((key, value)::Pair, list) = missingkeyword(key => (value => "has the value $value"), list)
missingkeyword((key, (value, reason))::Pair{String, <:Pair}, list) = @problem "$key is missing, but it is a mandatory keyword of " *
	"$(list.header) ($(list.section)), and $reason. It is read as $value."

#  The keywords of the entries that the header has, with a warning or an error for those that it does not have
function presentkeywords(entries, list, mankeys::AbstractDict, reskeys::AbstractDict, cards::Cards = Card{<:Any}[])
	found = String[]
	has(key) = haskey(mankeys, key) || haskey(reskeys, key)
	for entry in entries
		index = get(INDEXCOUNTS, entryname(entry), nothing)
		if isnothing(index)
			has(entryname(entry)) || missingkeyword(entry, list)
			#  (a keyword that has no value is in its place, although it is missing)
			(has(entryname(entry)) || haskey(cards, entryname(entry))) && push!(found, entryname(entry))
		else
			count, greatest = index
			n = get(() -> get(reskeys, count, 0), mankeys, count)
			for j = 1:(n > greatest ? 0 : n)
				key = chop(entryname(entry)) * string(j)
				has(key) || throw(ArgumentError("$key is missing, but $count is $n."))
				push!(found, key)
			end
		end
	end
	found
end

#  The mandatory keywords of a header that is read, or written, are all present, and those of Sects. 4.4 and 7 are in order and in fixed format. A header
#  that is being made does not have the first keyword of its type, SIMPLE or XTENSION, yet, and is arranged when it is created
function verifymandatory(type::Type, cards::Cards, mankeys::AbstractDict, reskeys::AbstractDict)
	list = mandatory(type, mankeys)
	haskey(mankeys, isempty(list.ordered) ? "XTENSION" : entryname(first(list.ordered))) || return nothing
	ordered = presentkeywords(list.ordered, list, mankeys, reskeys, cards)
	others = presentkeywords(list.others, list, mankeys, reskeys)
	#  (a compressed HDU has no keywords that are first, but those that it has are in fixed format too)
	isempty(list.ordered) && return verifyfixed(cards, [others; [card.key for card in cards if indexed(uppercase(card.key)) in get(list, :fixed, ())]])
	#  (a keyword that is missing is reported above, and is not in the order)
	filter!(key -> haskey(cards, key), ordered)
	names = [endswith(entryname(entry), "n") ? "the $(entryname(entry))" : entryname(entry) for entry in list.ordered]
	verifyorder(cards, ordered; section = get(list, :order, list.section), names = get(list, :names, join(names, ", ", ", and ")))
	verifyfixed(cards, [ordered; others])
	verifysequence(governing(), cards, list)
	#  INHERIT is immediately after the mandatory keywords of an extension (Sect. 4.4.2.6 and Appendix K)
	j = Base.findfirst("INHERIT", cards)
	haskey(mankeys, "XTENSION") && !ismissing(j) && j != length(ordered) + 1 && @problem "INHERIT must be the keyword immediately after " *
		"the mandatory keywords, keyword $(length(ordered) + 1) of this header (Sect. 4.4.2.6 and Appendix K), but it is keyword $j. " *
		"It is read as it is."
	nothing
end

#  The order of the keywords that are anywhere after those that are first, which only the standard requires
verifysequence(::Standard, cards::Cards, list) = nothing
function verifysequence(::FITSv4, cards::Cards, list)
	places = [j for j in (Base.findfirst(key, cards) for key in list.sequence) if !ismissing(j)]
	issorted(places) || @problem "$(join(list.sequence, ", ", ", and ")) are not in that order, which $(list.header) has them in " *
		"($(list.section)). The cards are not reordered."
	nothing
end

"""
	verifyorder(cards, required)

Warn at the first of the first cards that is not the keyword in the same place of `required`, and return the
cards unchanged. The keywords `section` and `names` are the section of the standard and
the names of the keywords that the warning gives.
"""
function verifyorder(cards::Cards, required::AbstractVector{<:AbstractString};
	section::AbstractString = "Sect. 4.4.1.1", names::AbstractString = "SIMPLE, BITPIX, NAXIS, and the NAXISn")

	for (j, key) in enumerate(required)
		found = j <= length(cards) ? uppercase(cards[j].key) : "END"
		if found != key
			found = isempty(found) ? "a blank card" : found
			@problem "Keyword $j of the header is $found, but the Standard requires $key ($section): " *
				"$names come first, in order, with no other keyword between them. The cards are not reordered."
			break
		end
	end
	cards
end

"""
	verifyfixed(cards, required)

Warn if the value of a card of the keywords `required` is not in fixed format, and return the cards unchanged.
"""
function verifyfixed(cards::Cards, required::AbstractVector{<:AbstractString})
	#  The cards that are in fixed format, which are almost all of them, are left out first, and the keywords are compared without making a string of each (see `samekey`)
	free = String[]
	for card in cards
		card.format.fixd && continue
		for key in required
			samekey(card, key) || continue
			key in free || push!(free, key)
			break
		end
	end
	isempty(free) || @problem "The value of $(join(free, ", ")) is not in fixed format (Sect. 4.4.1): " *
		"a fixed-format value is right-justified in bytes 11 to 30, and a string begins in byte 11. " *
		"The cards are not changed."
	cards
end

"""
	verifyshape!(cards, mankeys, format)

Correct BITPIX and the NAXIS keywords of `cards` to match the data format `format`, and return
the cards. The data are described by NAXIS1 and the keywords after it. A keyword that the cards do not have, e.g.,
NAXIS when they have NAXIS1, is added. Random groups, whose NAXIS1 is 0, have their own method.
"""
function verifyshape!(cards::Cards, mankeys::AbstractDict, format::DataFormat)
	if haskey(mankeys, "BITPIX") && format.type != BITS2TYPE[mankeys["BITPIX"]]
		setindex!(cards, TYPE2BITS[format.type], "BITPIX")
		@warn "BITPIX set to $(TYPE2BITS[format.type])."
	end
	N = length(format.shape)
	if (haskey(mankeys, "NAXIS") || haskey(mankeys, "NAXIS1")) && (get(mankeys, "NAXIS", nothing) != N ||
		any(j -> get(mankeys, "NAXIS$j", nothing) != format.shape[j], 1:N))

		#  (the NAXISn of the axes that the data do not have are left out)
		filter!(card -> (m = match(r"^NAXIS(\d+)$", card.key); isnothing(m) || Base.parse(Int, m[1]) <= N), cards)
		putcard!(cards, "NAXIS", N)
		for j = 1:N putcard!(cards, "NAXIS$j", format.shape[j]) end
		@warn "NAXIS$(1:N) set to $(format.shape)"
	end
	cards
end

#  Set the card of the keyword to the value, and add the card if the cards do not have the keyword
putcard!(cards::Cards, key::AbstractString, value) = haskey(cards, key) ? setindex!(cards, value, key) : push!(cards, Card(key, value))

"""
	verifycounts!(cards, mankeys, format)

Correct PCOUNT and GCOUNT of `cards` to match the data format `format`, and return the cards.
"""
function verifycounts!(cards::Cards, mankeys::AbstractDict, format::DataFormat)
	for (key, value) in (("PCOUNT", format.param), ("GCOUNT", format.group))
		if haskey(mankeys, key) && value != mankeys[key]
			setindex!(cards, value, key)
			@warn "$key set to $value"
		end
	end
	cards
end

#  Verify the keywords of the cards that are given with the data of an HDU that is made, so that a value that cannot be used is
#  the error of a read, and not a MethodError. The mandatory keywords of the first card, SIMPLE and XTENSION, are not verified,
#  since the header is arranged when it is made (see `createcards!`). Only the HDUs of an array, which verify their keywords
#  when they are read, are verified.
verifycards!(::Type, cards::Cards, mankeys::AbstractDict, reskeys::AbstractDict, format::DataFormat) = cards
#  The verification of the keywords of the cards of an HDU of the type `type` that is made, which a type that verifies them defines (see
#  the files of Primary, Image, and Random), with the keywords of the first card that are made from the data left out.
function verifycardkeys(type::Type, cards::Cards, mankeys::AbstractDict, reskeys::AbstractDict, format::DataFormat)
	keys = madekeys(mankeys)
	#  (BITPIX is that of the data, which BLANK is a value of)
	haskey(TYPE2BITS, format.type) && (keys["BITPIX"] = TYPE2BITS[format.type])
	verify!(governing(), type, cards, keys, reskeys)
	verifyunused(type, cards)
end

#  The checks of every header, without those of the structure of its type, which is made from the data
function verifycommon(type::Type, cards::Cards, mankeys::AbstractDict, reskeys::AbstractDict)
	invoke(verify!, Tuple{Standard, Type{<:AbstractHDU}, Cards, AbstractDict, AbstractDict}, governing(), type, cards, madekeys(mankeys), reskeys)
	verifyunused(type, cards)
end

madekeys(mankeys::AbstractDict) = filter(pair -> first(pair) ∉ ("SIMPLE", "XTENSION"), mankeys)

#  The keywords that describe arrays are not used for a table (Sect. 4.4.2.5)
function verifyarraykeys(cards::Cards, extension::AbstractString)
	for key in ("BSCALE", "BZERO", "BUNIT", "BLANK", "DATAMIN", "DATAMAX")
		haskey(cards, key) && @problem "$key must not be used in a $extension extension header (Sect. 4.4.2.5), since it describes " *
			"an array, and the header describes a table. It is read as it is, and is not used."
	end
end

#  The byte that fills the last data block after the data, and what it is called, and the section of the standard: zeros, except
#  for the ASCII spaces of an ASCII table
fillrule(::Type{<:AbstractHDU}) = (0x00, "zeros", "Sect. 3.3.2")

"""
	verifyfill(io, type, pos, nbytes; kept = false)

Warn if the fill of the last data block after the `nbytes` bytes of the data of an HDU of the type `type`, which begin at
the position `pos` of `io`, is not what the standard says: all bits zero, or ASCII spaces for an ASCII table (Sects. 3.3.2,
6.2, 7.2.3, and 7.3.3). The data are read as they are. The fill is `kept` if the data are not read, so that they are copied from the file with
their fill when the HDU is written (see `rawcopy`), and otherwise it is written as it should be. A last block that is not filled, which is a file
that ends before the block does, is a warning, since cfitsio cannot read its data. The position of `io` is not kept.
"""
function verifyfill(io::IO, type::Type{<:AbstractHDU}, pos::Integer, nbytes::Integer; kept::Bool = false)
	nfill = BLOCKLEN*cld(nbytes, BLOCKLEN) - nbytes
	nfill == 0 && return nothing
	byte, name, section = fillrule(type)
	seek(io, pos + nbytes)
	bytes = read(io, nfill)
	all(==(byte), bytes) || @warn "The fill of the last data block of the HDU is not all $name ($section). The data are " *
		"read as they are, and the fill is $(kept ? "written as it is." : "not kept: it is written as $name.")"
	missed = nfill - length(bytes)
	#  The last block of an HDU is BLOCKLEN bytes (Sects. 3.1 and 3.3.2), and cfitsio cannot read the data of a file that ends before it does
	missed > 0 && @warn "The file ends $missed bytes before the end of the last data block of the HDU, which is filled to " *
		"$BLOCKLEN bytes ($section). The data are read as they are, and the block is written in full."
	nothing
end
