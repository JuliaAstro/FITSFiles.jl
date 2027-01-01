###  Parse functions

"""
    Base.parse(::Type{Card}, image::AbstractString; standard = :cfitsio, units = true)

Parse 80 character card image from string buffer. The card is read by the first of the syntaxes of the FITS Standard 4.0 (`:fitsv4`), of CFITSIO
(`:cfitsio`), and of what can be interpreted (`:lenient`) that reads it, which the field `standard` of the card records, or `:invalid`. A card that
does not have the syntax of the keyword `standard` is a warning, except with `standard = :lenient`, and where the syntaxes give a card different
meanings, the keyword decides, e.g., `X       =1` is commentary with `:fitsv4` and a value with the others.

- `:cfitsio` reads what CFITSIO reads, e.g., a lower case keyword or exponent letter, a tab, a string without a closing quote, or a keyword
  with other characters, e.g., `KE.Y`, or longer than 8 characters, but not a value that CFITSIO reads wrongly, e.g., `KE Y    = 1`.
- `:lenient` reads what else can be understood, e.g., a lower case logical (t or f) and other control characters.

A tab in the keyword field is read as a space. With `standard = :fitsv4`, a card that is not of that syntax is read as `:lenient` reads it,
with a warning, but one that is commentary text to the FITS Standard, e.g., `KEY     =1`, stays so, unless its keyword is mandatory. The units of a number, i.e., a unit string in square brackets at the beginning of the comment, are the units of the value, unless
`units` is false or the keyword is mandatory.

The key of a HIERARCH card is any printable ASCII characters but the equals sign, e.g., `key.subkey` or `eso det gain`, and is kept as it is read, with its case, whatever
`standard` is, although the convention has only the characters of a keyword, so, with `:fitsv4`, the HDU that has such a card is not written unless `check = false` is given to `write`.

A card that is not changed is written as it is read, including the form of its numbers, e.g., `.5`
or `56.53E+13`, the case of its keyword, and its tabs. A changed card is written in the standard form.
"""
function Base.parse(::Type{Card}, image::AbstractString; standard::Symbol = STANDARD,
	units::Union{Bool, Module} = true)

	syntax = Standard(standard; lenient = true)
	card = readcard(image; standard = syntax, units)
	remark(card, image, syntax)
	card
end

#  The card of an image as the FITS Standard says it is
function parsecard(image::AbstractString; units::Union{Bool, Module} = true)
	#  Parse Card image for keys, values, and comments. Construct Card.
	#
	#  Card is a parametric type containing Comment, Continue, End, Hierarch, History, and
	#  Value types. The Hierarch and Value types are parametric types of Missing, Number, and
	#  String types.
	#
	#  An image that is not ASCII is invalid to the FITS Standard. The indexes of a card are those of its bytes.
	if length(image) == CARDLENGTH && isascii(image)
		#  (a tab is not the space that pads a keyword)
		key = rstrip(==(SPACE), image[1:KEYLENGTH])
		if image == END_IMAGE
			card = Card(End, END, missing, "", CardFormat())
		elseif key != END && (m = match(VALUE_CARD_RE, image[1:TOKENLEN])) !== nothing
			#  The mandatory keywords have no units.
			parsed = parsevaluecomment(Value, image[(TOKENLEN+1):end];
				units = isfixedkey(key) ? false : units)
			card = isnothing(parsed) ?
				Card(Invalid, key, image[(KEYLENGTH+1):end], "", CardFormat()) :
				Card(Value{typeof(parsed[1])}, m[:key], parsed...)
		elseif (m = match(COMMENT_CARD_RE, image[1:TOKENLEN])) !== nothing
			comment = image[(KEYLENGTH+1):end]
			#  A HIERARCH card without a value is commentary text.
			hier = m[:key] == HIERARCH && image[KEYLENGTH+1] == SPACE ?
				parsevaluecomment(Hierarch, image[TOKENLEN:end]; units) : nothing
			if !isnothing(hier)
				card = Card(Hierarch{typeof(hier[2])}, hier...)
			elseif m[:key] == HIERARCH && occursin(HIERARCH_ASSIGN_RE, image)
				#  A HIERARCH record that assigns a value, which is malformed, is not commentary text.
				card = Card(Invalid, key, comment, "", CardFormat())
			else
				card = Card(m[:key] == HISTORYFIELD ? History : Comment, rstrip(m[:key]),
					rstrip(==(SPACE), comment), "", CardFormat(FIXED, TEXTSTART, length(comment)))
			end
		elseif (m = match(CONTINUE_CARD_RE, image[1:TOKENLEN])) !== nothing
			parsed = parsevaluecomment(Value, image[(TOKENLEN+1):end]; units = false)
			if !isnothing(parsed) && parsed[1] isa AbstractString
				card = Card(Continue, m[:key], parsed...)
			else
				#  A CONTINUE card without a string is commentary text.
				card = Card(Comment, CONTINUE, rstrip(==(SPACE), image[(KEYLENGTH+1):end]), "",
					CardFormat(FIXED, TEXTSTART, CARDLENGTH - KEYLENGTH))
			end
		elseif image[(KEYLENGTH+1):TOKENLEN] != EQUAL_TOKEN && key != END &&
			!isempty(key) && !occursin(NON_KEY_TEXT, key)
			#  A record without a value indicator is commentary text (Sect. 4.1.2.3).
			comment = image[(KEYLENGTH+1):end]
			card = Card(Comment, key, rstrip(==(SPACE), comment), "", CardFormat(FIXED, TEXTSTART, length(comment)))
		else
			card = Card(Invalid, key, image[(KEYLENGTH+1):end],
				"", CardFormat())
		end
	else
		if ncodeunits(image) == CARDLENGTH
			bytes = codeunits(image)
			key, text = spelled(bytes[1:KEYLENGTH]), spelled(bytes[(KEYLENGTH+1):end])
		else
			chars = isvalid(image) ? image : map(c -> isvalid(c) ? c : MASK, image)
			key, text = first(chars, KEYLENGTH), chop(chars; head = min(length(chars), KEYLENGTH), tail = 0)
		end
		card = Card(Invalid, rstrip(==(SPACE), key), text, "", CardFormat())
	end
	card
end

#  The string of bytes of a card. If they are not UTF-8, e.g., Latin-1, a byte that is not ASCII is a ?, and the card keeps it (see `capture!`)
function spelled(bytes::AbstractVector{UInt8})
	text = String(Vector{UInt8}(bytes))
	isvalid(text) ? text : String(map(b -> b < HIGHBYTE ? b : MASKBYTE, bytes))
end

#  A CONTINUE card continues a string only if the preceding card ends with an ampersand.
continued(card::Card) = basetype(typename(card)) in (Value, Continue) && card.format.ampr > 0

"""
    Base.parse(::Type{Card}, image::AbstractString, previous; standard = :cfitsio, units = true)

Parse 80 character card image that follows the card `previous`, or `nothing`. A CONTINUE
card that does not continue a string is commentary text.
"""
function Base.parse(::Type{Card}, image::AbstractString, previous; standard::Symbol = STANDARD,
	units::Union{Bool, Module} = true)

	syntax = Standard(standard; lenient = true)
	card = readcard(image, previous; standard = syntax, units)
	remark(card, image, syntax)
	card
end

#  The card of an image that follows another, without the warnings of `parse`, which `verify!` gives for a header
function readcard(image::AbstractString, previous; standard::Standard, units::Union{Bool, Module} = true)
	card = readcard(image; standard, units)
	if typename(card) == Continue && !(!isnothing(previous) && continued(previous))
		format = CardFormat(FIXED, TEXTSTART, ncodeunits(image) - KEYLENGTH)
		text = spelled(codeunits(image)[(KEYLENGTH+1):end])
		card = capture!(Card(Comment, CONTINUE, rstrip(==(SPACE), text), nothing, "", format, card.standard), image)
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

#  The patterns of the value fields of the standards
valuepattern(::FITSv4) = VALUE_FSC_2
valuepattern(::CFITSio) = VALUE_CFITSIO
valuepattern(::Lenient) = VALUE_LENIENT
hierarchpattern(::FITSv4) = HIERARCH_FSC
hierarchpattern(::CFITSio) = HIERARCH_CFITSIO
hierarchpattern(::Lenient) = HIERARCH_LENIENT

#  The match of a value field of a standard, or nothing. Only the FITS Standard needs a slash before a comment, which its pattern does not say
function getmatch(::FITSv4, pattern::Regex, image::AbstractString)
	found = match(pattern, image)
	ismalformed(found) ? nothing : found
end
getmatch(::Standard, pattern::Regex, image::AbstractString) = match(pattern, image)

#  The match is of the image, and the strings are those of the bytes of the source at the same indexes
function parsevaluecomment(::Type{Value}, image::AbstractString; standard::Standard = FITSv4(),
	units::Union{Bool, Module} = true, source::AbstractVector{UInt8} = codeunits(image))
	valus = getmatch(standard, valuepattern(standard), image)
	isnothing(valus) && return nothing
	offsets = namedoffsets(valus, VALUE_GROUPS)
	value, format = parsevalue(valuetype(valus), valus, offsets, source)
	unit, comment, format = parsecomment!(format, valus, offsets, source; units)
	(value, unit, comment, format)
end

function parsevalue(::Type{String}, valus::RegexMatch,
	offsets::NamedTuple, source::AbstractVector{UInt8})::Tuple{String, CardFormat}

	format = CardFormat()
	#  vbeg and vend include the the single quotes.
	vbeg, vend, ampr = offsets[:strg], offsets[:strg]+ncodeunits(valus[:strg])-1, offsets[:ampr]
	format.fixd = vbeg == 1 ? true : false
	format.vbeg, format.vend, format.ampr = Int8(vbeg), Int8(vend), Int8(ampr)
	value = replace(spelled(view(source, (vbeg+1):((ampr>0 ? ampr : vend)-1))), QUOTES => QUOTE)
	#  Trailing spaces are not significant, except in a string that continues. The spaces are
	#  restored by the value field when the card is written.
	(ampr == 0 ? trimvalue(value) : value, format)
end

function parsevalue(::Type{Bool}, valus::RegexMatch,
	offsets::NamedTuple, source::AbstractVector{UInt8})::Tuple{Bool, CardFormat}

	format = CardFormat()
	value = uppercase(valus[:bool]) in TRUTHS
	#  (a logical in fixed format is a letter)
	format.fixd = offsets[:bool] == FIXEDINDEX && ncodeunits(valus[:bool]) == 1
	format.vbeg, format.vend = Int8(offsets[:bool]), Int8(offsets[:bool] + ncodeunits(valus[:bool]) - 1)
	(value, format)
end

function parsevalue(::Type{Real}, valus::RegexMatch,
	offsets::NamedTuple, source::AbstractVector{UInt8})::Tuple{Real, CardFormat}

	format = CardFormat()
	value = parsenumber(valus[:numr])
	numr, nlen = offsets[:numr], length(valus[:numr])
	format.fixd = (numr+nlen-1) == FIXEDINDEX ? true : false
	format.vbeg, format.vend = Int8(numr), Int8(numr+nlen-1)
	format.vfmt = exactfmt(realfmt(valus[:numr]), valus[:numr], value)
	(value, format)
end

function parsevalue(::Type{Complex}, valus::RegexMatch,
	offsets::NamedTuple, source::AbstractVector{UInt8})::Tuple{Complex, CardFormat}

	format = CardFormat()
	value = parsecomplex(valus[:real], valus[:imag])
	cplx, clen = offsets[:cplx], length(valus[:cplx])
	format.fixd = false
	format.vbeg, format.vend = Int8(cplx), Int8(cplx+clen-1)
	format.vfmt = exactfmt(complexfmt(valus[:cplx]), valus[:cplx], value)
	(value, format)
end

function parsevalue(::Type{Missing}, valus::RegexMatch,
	offsets::NamedTuple, source::AbstractVector{UInt8})::Tuple{Missing, CardFormat}

	format = CardFormat()
	(missing, format)
end

function parsevaluecomment(::Type{Hierarch}, image::AbstractString; standard::Standard = FITSv4(),
	units::Union{Bool, Module} = true, source::AbstractVector{UInt8} = codeunits(image))
	values = getmatch(standard, hierarchpattern(standard), image)
	isnothing(values) && return nothing
	offsets = namedoffsets(values, HIERARCH_GROUPS)

	format = CardFormat(false, offsets[:key], 0, offsets[:equal])
	#  The key is kept as it is read; a lookup is without regard to case. The spaces after `HIERARCH` are kept too.
	key = String(values[:key])
	format.hpad = Int8(offsets[:key] - 1)
	if !isnothing(values[:strg])
		#  The beginning of the string is kept to restore the trailing spaces, which are not
		#  significant, when the card is written.
		vbeg, vend = offsets[:strg], offsets[:strg]+ncodeunits(values[:strg])-1
		format.vbeg, format.vend = Int8(vbeg), Int8(vend)
		value = trimvalue(replace(spelled(view(source, (vbeg+1):(vend-1))), QUOTES => QUOTE))
	elseif !isnothing(values[:bool])
		value = uppercase(values[:bool]) in TRUTHS
		format.vbeg, format.vend = Int8(offsets[:bool]), Int8(offsets[:bool] + ncodeunits(values[:bool]) - 1)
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

	unit, comment, format = parsecomment!(format, values, offsets, source; units)
	(key, value, unit, comment, format)
end

function parsecomment!(format::F, values::R, offsets::N, source::AbstractVector{UInt8};
	units::Union{Bool, Module} = true) where {F <: CardFormat, R <: RegexMatch, N <: NamedTuple}

	unit = nothing
	comment = ""
	isnothing(values[:slash]) || (format.slsh = Int8(offsets[:slash]))
	if !isnothing(values[:comment])
		masked = values[:comment]
		cbeg, clen = offsets[:comment], ncodeunits(masked)
		start = cbeg
		format.cbeg, format.cend = Int8(cbeg), Int8(cbeg+clen-1)
		#  The units of a number are in square brackets at the beginning of the comment
		#  (Sect. 4.3.2). Text that is not a unit string, or has a scale factor, is a comment.
		backend = unitsbackend(units)
		m = !isnothing(backend) && (!isnothing(values[:numr]) || !isnothing(values[:cplx])) ?
			match(COMMENTUNITS, masked) : nothing
		parsed = isnothing(m) ? nothing : parseunit(backend, m[1])
		if isunit(parsed)
			unit, start = parsed, cbeg + ncodeunits(m.match)
			format.ubeg, format.uend = Int8(cbeg), Int8(cbeg+length(m.match)-length(m[2])-1)
			format.ufmt = unitstyle(m[1])
			format.utext, format.unit = String(m[1]), parsed
			format.cbeg, format.cend = start > cbeg+clen-1 ? (Int8(0), Int8(0)) :
				(Int8(start), Int8(cbeg+clen-1))
		end
		comment = spelled(view(source, start:(cbeg+clen-1)))
	end
	(unit, comment, format)
end
