###  Parse functions

"""
    Base.parse(::Type{Card}, image::AbstractString; strict = true, units = true)

Parse 80 character card image from string buffer. A number with a lower case exponent letter
(d or e) is not allowed by the standard, so it is an invalid card, unless `strict` is false.
The units of a number, i.e., a unit string in square brackets at the beginning of the comment,
are the units of the value, unless `units` is false or the keyword is mandatory.

The key of a HIERARCH card is any printable ASCII characters but the equals sign, e.g., `key.subkey` or `eso det gain`, and is kept as it is read, with its case, whatever
`strict` is, although the convention has only the characters of a keyword, so the HDU that has such a card is not written unless `strict = false` is given to `write`.

The card is written as it is read, with the following exceptions, where the value is not changed:
a number without an integer digit has a zero, e.g., `.5` is `0.5`; an exponent has at least two
digits and a mantissa has one integer digit, e.g., `E+007` is `E+07` and `56.53E+13` is `5.653E+14`;
the sign of an integer zero is lost; and a number that is longer than before takes the spaces before
the comment, but may move the comment, and the end of the comment of a full card is lost.
"""
function Base.parse(::Type{Card}, image::AbstractString; strict::Bool = true,
	units::Union{Bool, Module} = true)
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
					rstrip(comment), "", CardFormat(true, 1, length(comment)))
			end
		elseif (m = match(CONTINUE_CARD_RE, image[1:TOKENLEN])) !== nothing
			parsed = parsevaluecomment(Value, image[(TOKENLEN+1):end]; strict, units = false)
			if !isnothing(parsed) && parsed[1] isa AbstractString
				card = Card(Continue, m[:key], parsed...)
			else
				#  A CONTINUE card without a string is commentary text.
				card = Card(Comment, "CONTINUE", rstrip(image[(KEYLENGTH+1):end]), "",
					CardFormat(true, 1, CARDLENGTH - KEYLENGTH))
			end
		elseif image[(KEYLENGTH+1):TOKENLEN] != EQUAL_TOKEN && key != "END" &&
			!isempty(key) && !occursin(NON_KEY_TEXT, key)
			#  A record without a value indicator is commentary text (Sect. 4.1.2.3).
			comment = image[(KEYLENGTH+1):end]
			card = Card(Comment, key, rstrip(comment), "", CardFormat(true, 1, length(comment)))
		else
			card = Card(Invalid, rstrip(image[1:8]), image[(KEYLENGTH+1):end],
				"", CardFormat())
		end
	else
		card = Card(Invalid, rstrip(first(image, KEYLENGTH)),
			chop(image; head = min(length(image), KEYLENGTH), tail = 0), "", CardFormat())
	end
	card
end

#  A CONTINUE card continues a string only if the preceding card ends with an ampersand.
continued(card::Card) = basetype(typename(card)) in (Value, Continue) && card.format.ampr > 0

"""
    Base.parse(::Type{Card}, image::AbstractString, previous; strict = true, units = true)

Parse 80 character card image that follows the card `previous`, or `nothing`. A CONTINUE
card that does not continue a string is commentary text.
"""
function Base.parse(::Type{Card}, image::AbstractString, previous; strict::Bool = true,
	units::Union{Bool, Module} = true)
	card = parse(Card, image; strict, units)
	if typename(card) == Continue && !(!isnothing(previous) && continued(previous))
		card = Card(Comment, "CONTINUE", rstrip(image[(KEYLENGTH+1):end]), "",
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
	format.vfmt = realfmt(valus[:numr])
	(value, format)
end

function parsevalue(::Type{Complex}, valus::RegexMatch,
	offsets::NamedTuple)::Tuple{Complex, CardFormat}

	format = CardFormat()
	value = parsecomplex(valus[:real], valus[:imag])
	cplx, clen = offsets[:cplx], length(valus[:cplx])
	format.fixd = false
	format.vbeg, format.vend = Int8(cplx), Int8(cplx+clen-1)
	format.vfmt = complexfmt(valus[:cplx])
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
		format.vfmt = realfmt(values[:numr])
	elseif !isnothing(values[:cplx])
		value = parsecomplex(values[:real], values[:imag])
		format.vbeg, format.vend = Int8(offsets[:cplx]), Int8(offsets[:cplx]+length(values[:cplx])-1)
		format.vfmt = complexfmt(values[:cplx])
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
