###  Parse functions

"""
    Base.parse(::Type{Card}, image::AbstractString; strict = true, units = true, lenient = false)

Parse 80 character card image from string buffer. A card in a form that the standard does not
have is an invalid card, or commentary text, unless `strict` is false, when what CFITSIO reads is
read: a lower case keyword, a number with a lower case exponent letter (d or e), a tab, a string
without a closing quote, and a value indicator without a space, e.g., `X       =1`. With
`lenient`, what else can be understood is read too: a lower case logical (t or f) and other control
characters. With `keep`, as the cards of a header are read, such a card is written as the image
that it was read from, unless it is changed, and otherwise in the form of the standard.
The units of a number, i.e., a unit string in square brackets at the beginning of the comment,
are the units of the value, unless `units` is false or the keyword is mandatory.

The key of a HIERARCH card is any printable ASCII characters but the equals sign, e.g., `key.subkey` or `eso det gain`, and is kept as it is read, with its case, whatever
`strict` is, although the convention has only the characters of a keyword, so the HDU that has such a card is not written unless `strict = false` is given to `write`.

A card that is not changed is written as it is read, including the form of its numbers, e.g., `.5`
or `56.53E+13`.
"""
function Base.parse(::Type{Card}, image::AbstractString; strict::Bool = true,
	units::Union{Bool, Module} = true, lenient::Bool = false, keep::Bool = false)

	card = parsecard(image; strict = true, units)
	strict && !lenient && return card
	tolerable(card, image) || return parsecard(image; strict = false, units)
	tolerate(card, image; units, lenient, keep)
end

#  Whether the card that was parsed from the image as the standard says may be a card that other readers read: an invalid card, a CONTINUE card without a string, or a
#  record that is commentary text although it has an equals sign after its keyword
function tolerable(card::Card, image::AbstractString)
	ncodeunits(image) == CARDLENGTH || return false
	#  cfitsio reads bytes that are not ASCII in the value and the comment of a keyword, but not in the keyword
	isascii(image) || return all(<(0x80), view(codeunits(image), 1:KEYLENGTH)) && !(uppercase(card.key) in COMMENTARY)
	type = typename(card)
	type == Invalid && return true
	type == Comment || return false
	card.key == CONTINUE_KEY || image[KEYLENGTH+1] == '=' && !(uppercase(card.key) in COMMENTARY)
end

#  The card of the image that is repaired to the form of the standard, which keeps the image, or `card`, if it cannot be read either
function tolerate(card::Card, image::AbstractString; units, lenient::Bool, keep::Bool)
	other = parsecard(repair(image; lenient); strict = false, units)
	type = typename(other)
	type == Invalid && return card
	#  A CONTINUE card without a string, and a record with an equals sign that has no value, are commentary text as before
	type == Comment && typename(card) != Invalid && return card
	type == End && return card
	keep && (other.format.image = String(image))
	other
end

#  The image in the form that the standard has of a card that other readers read: a tab is a space, the keyword is in upper case, a space follows the equals sign,
#  and a string without a closing quote ends at the end of the card. With `lenient`, other control characters are spaces, and a logical may be in lower case
function repair(image::AbstractString; lenient::Bool = false)
	text = replace(isascii(image) ? image : String(map(b -> b < 0x80 ? b : UInt8('?'), codeunits(image))), (lenient ? CONTROL_CHARS : '\t') => ' ')
	#  (the card that is repaired has the length of a card, whose trailing spaces are not text)
	fitted(text) = rpad(rstrip(text), CARDLENGTH)
	key, rest = text[1:KEYLENGTH], text[(KEYLENGTH+1):end]
	key = uppercase(key)
	rstrip(key) in COMMENTARY && return key * rest
	startswith(rest, "=") && !startswith(rest, EQUAL_TOKEN) && (rest = EQUAL_TOKEN * rest[2:end])
	(startswith(rest, EQUAL_TOKEN) || key == CONTINUE_KEY) || return fitted(key * rest)
	indicator, field = rest[1:2], rest[3:end]
	occursin(OPEN_STRING_RE, field) && !occursin(CLOSED_STRING_RE, field) && (field = rstrip(field) * "'")
	lenient && (field = replace(field, LOWER_LOGICAL_RE => uppercase))
	fitted(key * indicator * field)
end

#  The card of an image as the standard says it is, but, with `strict = false`, numbers may have a lower case exponent letter
function parsecard(image::AbstractString; strict::Bool, units::Union{Bool, Module} = true)
	#  Parse Card image for keys, values, and comments. Construct Card.
	#
	#  Card is a parametric type containing Comment, Continue, End, Hierarch, History, and
	#  Value types. The Hierarch and Value types are parametric types of Missing, Number, and
	#  String types.
	#
	#  An image that is not ASCII is invalid, since the indexes of the image are the indexes of
	#  the characters of the card.
	if length(image) == CARDLENGTH && isascii(image)
		key = rstrip(image[1:KEYLENGTH])
		if image == END_IMAGE
			card = Card(End, "END", missing, "", CardFormat())
		elseif key != "END" && (m = match(VALUE_CARD_RE, image[1:TOKENLEN])) !== nothing
			#  The mandatory keywords have no units.
			parsed = parsevaluecomment(Value, image[(TOKENLEN+1):end]; strict,
				units = isfixedkey(key) ? false : units)
			card = isnothing(parsed) ?
				Card(Invalid, key, image[(KEYLENGTH+1):end], "", CardFormat()) :
				Card(Value{typeof(parsed[1])}, m[:key], parsed...)
		elseif (m = match(COMMENT_CARD_RE, image[1:TOKENLEN])) !== nothing
			comment = image[(KEYLENGTH+1):end]
			#  A HIERARCH card without a value is commentary text.
			hier = m[:key] == "HIERARCH" && image[KEYLENGTH+1] == ' ' ?
				parsevaluecomment(Hierarch, image[TOKENLEN:end]; strict, units) : nothing
			if !isnothing(hier)
				card = Card(Hierarch{typeof(hier[2])}, hier...)
			elseif m[:key] == "HIERARCH" && occursin(HIERARCH_ASSIGN_RE, image)
				#  A HIERARCH record that assigns a value, which is malformed, is not commentary text.
				card = Card(Invalid, key, comment, "", CardFormat())
			else
				card = Card(m[:key] == "HISTORY " ? History : Comment, rstrip(m[:key]),
					rstrip(==(' '), comment), "", CardFormat(true, 1, length(comment)))
			end
		elseif (m = match(CONTINUE_CARD_RE, image[1:TOKENLEN])) !== nothing
			parsed = parsevaluecomment(Value, image[(TOKENLEN+1):end]; strict, units = false)
			if !isnothing(parsed) && parsed[1] isa AbstractString
				card = Card(Continue, m[:key], parsed...)
			else
				#  A CONTINUE card without a string is commentary text.
				card = Card(Comment, "CONTINUE", rstrip(==(' '), image[(KEYLENGTH+1):end]), "",
					CardFormat(true, 1, CARDLENGTH - KEYLENGTH))
			end
		elseif image[(KEYLENGTH+1):TOKENLEN] != EQUAL_TOKEN && key != "END" &&
			!isempty(key) && !occursin(NON_KEY_TEXT, key)
			#  A record without a value indicator is commentary text (Sect. 4.1.2.3).
			comment = image[(KEYLENGTH+1):end]
			card = Card(Comment, key, rstrip(==(' '), comment), "", CardFormat(true, 1, length(comment)))
		else
			card = Card(Invalid, rstrip(image[1:8]), image[(KEYLENGTH+1):end],
				"", CardFormat())
		end
	else
		#  Bytes that are not of a character cannot be compared or changed in case, so the card has a ? for them, and is written as its image
		text = isvalid(image) ? image : map(c -> isvalid(c) ? c : '?', image)
		card = Card(Invalid, rstrip(first(text, KEYLENGTH)),
			chop(text; head = min(length(text), KEYLENGTH), tail = 0), "", CardFormat())
		isvalid(image) || ncodeunits(image) != CARDLENGTH || (card.format.image = String(image))
	end
	card
end

#  A CONTINUE card continues a string only if the preceding card ends with an ampersand.
continued(card::Card) = basetype(typename(card)) in (Value, Continue) && card.format.ampr > 0

"""
    Base.parse(::Type{Card}, image::AbstractString, previous; strict = true, units = true, lenient = false, keep = false)

Parse 80 character card image that follows the card `previous`, or `nothing`. A CONTINUE
card that does not continue a string is commentary text.
"""
function Base.parse(::Type{Card}, image::AbstractString, previous; strict::Bool = true,
	units::Union{Bool, Module} = true, lenient::Bool = false, keep::Bool = false)
	card = parse(Card, image; strict, units, lenient, keep)
	if typename(card) == Continue && !(!isnothing(previous) && continued(previous))
		card = Card(Comment, "CONTINUE", rstrip(==(' '), image[(KEYLENGTH+1):end]), "",
			CardFormat(true, 1, length(image) - KEYLENGTH))
	end
	card
end

#  The indexes of the named groups of a regex, which are found once and not for each match.
function groupindexes(regex::Regex)
	Base.compile(regex)
	(; (Symbol(name) => index for (index, name) in sort!(collect(Base.PCRE.capture_names(regex.regex))))...)
end

const VALUE_GROUPS = groupindexes(VALUE_FSC_2)
const HIERARCH_GROUPS = groupindexes(HIERARCH_FSC)

#  The offsets of the named groups of a match, where the groups are the indexes of the regex.
namedoffsets(match::RegexMatch, groups::NamedTuple) = map(index -> match.offsets[index], groups)

#  The type of the value is the type of the first group that matches.
function valuetype(valus::RegexMatch)
	!isnothing(valus[:strg]) ? String : !isnothing(valus[:bool]) ? Bool :
	!isnothing(valus[:numr]) ? Real : !isnothing(valus[:cplx]) ? Complex : Missing
end

#  A value field is malformed if it does not match, or if text follows the value without a
#  comment separator.
ismalformed(valus::Union{RegexMatch, Nothing}) =
	isnothing(valus) || (!isnothing(valus[:comment]) && isnothing(valus[:slash]))

function parsevaluecomment(::Type{Value}, image::AbstractString; strict::Bool = true,
	units::Union{Bool, Module} = true)
	valus = match(strict ? VALUE_FSC_2 : VALUE_LOWER, image)
	ismalformed(valus) && return nothing
	offsets = namedoffsets(valus, VALUE_GROUPS)
	value, format = parsevalue(valuetype(valus), valus, offsets)
	unit, comment, format = parsecomment!(format, valus, offsets; units)
	(value, unit, String(comment), format)
end

function parsevalue(::Type{String}, valus::RegexMatch,
	offsets::NamedTuple)::Tuple{String, CardFormat}

	format = CardFormat()
	value = string(valus[:strg])
	#  vbeg and vend include the the single quotes.
	vbeg, vend, ampr = offsets[:strg], offsets[:strg]+length(value)-1, offsets[:ampr]
	format.fixd = vbeg == 1 ? true : false
	format.vbeg, format.vend, format.ampr = Int8(vbeg), Int8(vend), Int8(ampr)
	value = replace(value[2:((ampr>0 ? ampr : vend)-vbeg)], "''" => "'")
	#  Trailing spaces are not significant, except in a string that continues. The spaces are
	#  restored by the value field when the card is written.
	(ampr == 0 ? trimvalue(value) : value, format)
end

function parsevalue(::Type{Bool}, valus::RegexMatch,
	offsets::NamedTuple)::Tuple{Bool, CardFormat}

	format = CardFormat()
	value = valus[:bool] == "T" ? true : false
	format.fixd = offsets[:bool] == FIXEDINDEX ? true : false
	format.vbeg, format.vend = Int8(offsets[:bool]), Int8(offsets[:bool])
	(value, format)
end

function parsevalue(::Type{Real}, valus::RegexMatch,
	offsets::NamedTuple)::Tuple{Real, CardFormat}

	format = CardFormat()
	value = parsenumber(valus[:numr])
	numr, nlen = offsets[:numr], length(valus[:numr])
	format.fixd = (numr+nlen-1) == FIXEDINDEX ? true : false
	format.vbeg, format.vend = Int8(numr), Int8(numr+nlen-1)
	format.vfmt = exactfmt(realfmt(valus[:numr]), valus[:numr], value)
	(value, format)
end

function parsevalue(::Type{Complex}, valus::RegexMatch,
	offsets::NamedTuple)::Tuple{Complex, CardFormat}

	format = CardFormat()
	value = parsecomplex(valus[:real], valus[:imag])
	cplx, clen = offsets[:cplx], length(valus[:cplx])
	format.fixd = false
	format.vbeg, format.vend = Int8(cplx), Int8(cplx+clen-1)
	format.vfmt = exactfmt(complexfmt(valus[:cplx]), valus[:cplx], value)
	(value, format)
end

function parsevalue(::Type{Missing}, valus::RegexMatch,
	offsets::NamedTuple)::Tuple{Missing, CardFormat}

	format = CardFormat()
	(missing, format)
end

function parsevaluecomment(::Type{Hierarch}, image::AbstractString; strict::Bool = true,
	units::Union{Bool, Module} = true)
	values = match(strict ? HIERARCH_FSC : HIERARCH_LOWER, image)
	ismalformed(values) && return nothing
	offsets = namedoffsets(values, HIERARCH_GROUPS)

	format = CardFormat(false, offsets[:key], 0, offsets[:equal])
	#  The key is kept as it is read; a lookup is without regard to case. The spaces after `HIERARCH` are kept too.
	key = String(values[:key])
	format.hpad = Int8(offsets[:key] - 1)
	if !isnothing(values[:strg])
		strg = string(values[:strg])
		#  The beginning of the string is kept to restore the trailing spaces, which are not
		#  significant, when the card is written.
		format.vbeg, format.vend = Int8(offsets[:strg]), Int8(offsets[:strg]+length(strg)-1)
		value = trimvalue(replace(strg[2:(end-1)], "''" => "'"))
	elseif !isnothing(values[:bool])
		value = values[:bool] == "T" ? true : false
		format.vbeg, format.vend = Int8(offsets[:bool]), Int8(offsets[:bool])
	elseif !isnothing(values[:numr])
		value = parsenumber(values[:numr])
		format.vbeg, format.vend = Int8(offsets[:numr]), Int8(offsets[:numr]+length(values[:numr])-1)
		format.vfmt = exactfmt(realfmt(values[:numr]), values[:numr], value)
	elseif !isnothing(values[:cplx])
		value = parsecomplex(values[:real], values[:imag])
		format.vbeg, format.vend = Int8(offsets[:cplx]), Int8(offsets[:cplx]+length(values[:cplx])-1)
		format.vfmt = exactfmt(complexfmt(values[:cplx]), values[:cplx], value)
	else
		value = missing
		format.vend = Int8(offsets[:equal])
	end

	unit, comment, format = parsecomment!(format, values, offsets; units)
	(key, value, unit, comment, format)
end

function parsecomment!(format::F, values::R, offsets::N; units::Union{Bool, Module} = true) where
{F <: CardFormat, R <: RegexMatch, N <: NamedTuple}

	unit = nothing
	comment = ""
	if !isnothing(values[:slash])
		format.slsh = Int8(offsets[:slash])
		if !isnothing(values[:comment])
			comment = values[:comment]
			cbeg, clen = offsets[:comment], length(comment)
			format.cbeg, format.cend = Int8(cbeg), Int8(cbeg+clen-1)
			#  The units of a number are in square brackets at the beginning of the comment
			#  (Sect. 4.3.2). Text that is not a unit string, or has a scale factor, is a comment.
			backend = unitsbackend(units)
			m = !isnothing(backend) && (!isnothing(values[:numr]) || !isnothing(values[:cplx])) ?
				match(r"^\[([^\]]*)\]( *)", comment) : nothing
			parsed = isnothing(m) ? nothing : parseunit(backend, m[1])
			if isunit(parsed)
				unit, comment = parsed, comment[(length(m.match)+1):end]
				format.ubeg, format.uend = Int8(cbeg), Int8(cbeg+length(m.match)-length(m[2])-1)
				format.ufmt = unitstyle(m[1])
				format.utext, format.unit = String(m[1]), parsed
				format.cbeg, format.cend = isempty(comment) ? (Int8(0), Int8(0)) :
					(Int8(cbeg+length(m.match)), Int8(cbeg+clen-1))
			end
		end
	end
	(unit, comment, format)
end
