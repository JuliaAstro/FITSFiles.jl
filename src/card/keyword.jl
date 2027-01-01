####    The syntaxes of a card    ####

#  The standards of the syntaxes, by the names that the keyword `standard` and the field `standard` of a card have. A card has that of the
#  strictest syntax that reads it, or is :invalid
const SYNTAXES = (fitsv4 = FITSv4(), cfitsio = CFITSio(), lenient = Lenient())

#  The standard of the syntax of a card, or nothing if no standard reads it
getstandard(card::Card) = get(SYNTAXES, card.standard, nothing)

#  Whether a card of a syntax is one that a standard reads
adheres(::FITSv4, ::Standard) = true
adheres(::CFITSio, ::Union{CFITSio, Lenient}) = true
adheres(::Lenient, ::Lenient) = true
adheres(::Union{Standard, Nothing}, ::Standard) = false

#  The image with a character for each byte, so that the index of a character is its column
bytewise(image::AbstractString) = isascii(image) ? image : String(map(Char, codeunits(image)))
#  The name that the bytes of a name of such an image are
keyname(name::AbstractString) = isascii(name) ? String(name) : spelled(UInt8.(collect(name)))

#  The characters of a header (Sect. 3.2)
legal(c::AbstractChar) = c in PRINTABLE
#  Whether the keyword field has another byte, e.g., a tab, a control character, or a byte that is not ASCII, and whether it has a tab
tabbed(text::AbstractString) = occursin(TAB, text) && occursin(TAB, match(KEYWORD_FIELD, text).match)
illegal(text::AbstractString) = !all(legal, text) && !all(legal, match(KEYWORD_FIELD, text).match)
#  Whether CFITSIO does not read the card of such a text: it ends a card at a NUL, and refuses a header with a name that has a byte that is not
#  printable ASCII after its eighth (its function `fftrec`)
refused(text::AbstractString) = !all(legal, text) && (NUL in match(KEYWORD_FIELD, text).match ||
	!all(legal, Iterators.drop(strip(==(SPACE), match(CFITSIO_NAME, text)[1]), KEYLENGTH)))
#  The name in upper case, but for the letters that are not ASCII, which CFITSIO does not change
capitals(name::AbstractString) = isascii(name) ? uppercase(name) : map(c -> isascii(c) ? uppercase(c) : c, name)
#  A tab in the keyword field is read as a space
function detab(text::AbstractString)
	field = match(KEYWORD_FIELD, text).match
	occursin(TAB, field) ? replace(field, TAB => SPACE) * SubString(text, ncodeunits(field) + 1) : text
end

padded(field::AbstractString, width::Integer) = field * SPACE^max(0, width - ncodeunits(field))

#  What a standard reads as spaces in a value field
blanked(::CFITSio) = TAB
blanked(::Lenient) = CONTROL_CHARS

#  The value field of a card, in the form that the standard has: a tab is a space, and a string without a closing
#  quote ends at the end of the card, which `closed` records. The source has its bytes, and the field has a ? for each that is not ASCII
function valuefield(rest::AbstractString, width::Integer; standard::Standard)
	field = replace(rest, blanked(standard) => SPACE)
	closed = !occursin(OPEN_STRING_RE, field) || occursin(CLOSED_STRING_RE, field)
	closed || (field = rstrip(field) * QUOTE)
	field = rstrip(field)
	field *= SPACE^max(0, width - length(field))
	(String(map(c -> isascii(c) ? c : MASK, field)), UInt8[c for c in field], closed)
end

#  A card of a keyword whose value field follows the match of the keyword and the equals sign, or nothing if it has no value
function valuecard(text::AbstractString, keyword::RegexMatch; units, standard::Standard)
	key = capitals(keyname(keyword[:key]))
	#  (END has no value)
	key == END && return nothing
	rest = SubString(text, ncodeunits(keyword.match) + 1)
	#  the columns of the keyword and of the equals sign, which are kept if they are not those of the standard
	begins = length(SubString(keyword.match, 1, prevind(keyword.match, keyword.offsets[1]))) + 1
	equals = length(keyword.match)
	spaced = startswith(rest, SPACE)
	inplace = begins == 1 && spaced && equals == max(KEYLENGTH, ncodeunits(key)) + 1
	field, source, closed = valuefield(SubString(rest, 1 + spaced), inplace ? CARDLENGTH - TOKENLEN : CARDLENGTH - equals - spaced; standard)
	parsed = parsevaluecomment(Value, field; standard, units = isfixedkey(key) ? false : units, source)
	isnothing(parsed) && return nothing
	format = parsed[end]
	format.closed = closed
	if !inplace
		format.kbeg, format.equl = begins, equals
		#  the indexes are from the column after the equals sign
		spaced && shift!(format)
	end
	Card(Value{typeof(parsed[1])}, key, parsed...)
end

function shift!(format::CardFormat)
	for name in INDEXFIELDS
		index = getfield(format, name)
		index > 0 && setfield!(format, name, index + Int8(1))
	end
	format
end

function hierarchcard(text::AbstractString; units, standard::Standard)
	rest = replace(SubString(text, TOKENLEN), blanked(standard) => SPACE)
	mark = something(findfirst(EQUALS, rest), ncodeunits(rest) + 1)
	name = SubString(rest, 1, prevind(rest, mark))
	#  (the name keeps its bytes, and a byte that the value pattern does not take is a ? for it)
	field = all(legal, name) ? rest : map(c -> legal(c) ? c : MASK, name) * SubString(rest, mark)
	trimmed = rstrip(rest)
	source = UInt8[c for c in trimmed]
	field = String(rstrip(map(c -> isascii(c) ? c : MASK, field)))
	parsed = parsevaluecomment(Hierarch, padded(field, CARDLENGTH - TOKENLEN + 1); standard, units, source)
	isnothing(parsed) && return nothing
	key = all(legal, name) ? parsed[1] : keyname(strip(==(SPACE), name))
	Card(Hierarch{typeof(parsed[2])}, key, Base.tail(parsed)...)
end

#  A commentary card, whose keyword is its name, and whose text follows the name, or byte 8 if only spaces are before it. It is nothing if it
#  has bytes that are not ASCII
function commentcard(image::AbstractString, text::AbstractString)
	isascii(image) || return nothing
	name = match(COMMENTARY_NAME, text).match
	width = ncodeunits(name)
	column = width < KEYLENGTH && all(==(SPACE), SubString(padded(String(text), KEYLENGTH), width + 1, KEYLENGTH)) ? KEYLENGTH : width
	body = SubString(image, min(column, ncodeunits(image)) + 1)
	key = uppercase(name)
	format = CardFormat(FIXED, TEXTSTART, length(body))
	column == KEYLENGTH || (format.cbeg = min(column, ncodeunits(image)) + 1)
	Card(key == HISTORY ? History : Comment, key, rstrip(==(SPACE), body), "", format)
end

function continuecard(image::AbstractString, text::AbstractString; standard::Standard)
	field, source, closed = valuefield(SubString(text, TOKENLEN + 1), CARDLENGTH - TOKENLEN; standard)
	parsed = parsevaluecomment(Value, field; standard, units = false, source)
	continuation(parsed, closed, image, text)
end

#  The CONTINUE card of what is parsed, which is commentary if it is not a string
function continuation(parsed::Tuple{AbstractString, Vararg}, closed::Bool, image::AbstractString, text::AbstractString)
	parsed[end].closed = closed
	Card(Continue, CONTINUE, parsed...)
end
continuation(parsed, closed::Bool, image::AbstractString, text::AbstractString) = commentcard(image, text)

#  The card that CFITSIO reads of an image, whose keyword field has no tabs, or nothing if it reads none, or reads a wrong value
function interpret(::CFITSio, image::AbstractString, text::AbstractString; units)
	plain = replace(text, TAB => SPACE)
	refused(text) && return nothing
	startswith(plain, CONTINUE_START) && return continuecard(image, plain; standard = CFITSio())
	match(COMMENTARY_NAME, text).match == END && return nothing
	(occursin(COMMENTARY_WORD, text) || occursin(CFITSIO_COMMENTARY, text)) && return commentcard(image, text)
	keyword = match(CFITSIO_KEYWORD, text)
	isnothing(keyword) || return valuecard(text, keyword; units, standard = CFITSio())
	startswith(text, HIERARCH_START) && occursin(HIERARCH_ASSIGN_RE, map(c -> legal(c) ? c : MASK, plain)) &&
		return hierarchcard(plain; units, standard = CFITSio())
	#  an equals sign that does not follow the keyword is not that of its value
	occursin(CFITSIO_INDICATOR, text) ? nothing : commentcard(image, text)
end

#  The card of what can be interpreted
function interpret(::Lenient, image::AbstractString, text::AbstractString; units)
	plain = replace(text, CONTROL_CHARS => SPACE)
	startswith(plain, CONTINUE_START) && return continuecard(image, plain; standard = Lenient())
	match(COMMENTARY_NAME, text).match == END && return nothing
	occursin(LENIENT_HIERARCH, plain) && return hierarchcard(plain; units, standard = Lenient())
	keyword = match(LENIENT_KEYWORD, plain)
	isnothing(keyword) ? commentcard(image, plain) : valuecard(plain, keyword; units, standard = Lenient())
end

commented(card::Card) = typename(card) <: Union{Comment, History}

#  Whether the card that the FITS Standard reads of an image may be another card to the other syntaxes: one with a byte that is not printable ASCII
#  in its keyword field, or
#  commentary with an equals sign after a keyword that is not that of commentary, or a CONTINUE card without a string
ambiguous(card::Card, image::AbstractString) = illegal(bytewise(image))
ambiguous(card::Card{Comment}, image::AbstractString) = illegal(bytewise(image)) || card.key == CONTINUE ||
	#  (a name that only begins with HIERARCH, e.g., HIERARCHD, is a keyword to others)
	(!(uppercase(card.key) in COMMENTARY) || card.key == HIERARCH && !startswith(image, HIERARCH_START)) && occursin(EQUALS, image)

#  Whether the card that was read from an image as the FITS Standard says is one that it has
isfitsv4(card::Card, image::AbstractString) = typename(card) != Invalid && all(legal, image) && tokened(card)
tokened(card::Card) = true
tokened(card::Card{<:Hierarch}) = occursin(HIERARCH_TOKENS, card.key)

leveled(card::Card, syntax::Symbol) = card.standard === syntax ? card :
	Card(typename(card), card.key, card.value, card.units, card.comment, card.format, syntax)

#  Whether the card that the FITS Standard reads of an image is that of a standard. (A mandatory keyword has a value, so commentary of its name may be a
#  record of it that has no value indicator)
settled(::FITSv4, card::Card, image::AbstractString) = true
settled(::FITSv4, card::Card{Comment}, image::AbstractString) = !(isrootkey(MANDATORYKEYS, card.key) && occursin(EQUALS, image))
settled(::Standard, card::Card, image::AbstractString) = !ambiguous(card, image)

#  The card that a standard reads of an image otherwise than the FITS Standard, or nothing if it reads none, and the name of the syntax of the image.
#  (The syntax is that which CFITSIO or a lenient read finds)
function getreading(::CFITSio, image::AbstractString, text::AbstractString; units)
	card = interpret(CFITSio(), image, text; units)
	isnothing(card) || return (card, CFITSIO)
	(nothing, isnothing(interpret(Lenient(), image, text; units)) ? UNREAD : LENIENT)
end
function getreading(::Lenient, image::AbstractString, text::AbstractString; units)
	cfitsio = interpret(CFITSio(), image, text; units)
	lenient = interpret(Lenient(), image, text; units)
	isnothing(lenient) && return (cfitsio, isnothing(cfitsio) ? UNREAD : CFITSIO)
	(lenient, !isnothing(cfitsio) && typename(cfitsio) == typename(lenient) ? CFITSIO : LENIENT)
end
#  (the text of the standard reads no other card, so it takes that of a lenient read, whose syntax is warned of)
getreading(::FITSv4, image::AbstractString, text::AbstractString; units) = getreading(Lenient(), image, text; units)

#  The card of an image: that of the FITS Standard, unless the image may be another card to the standard
function readcard(image::AbstractString; standard::Standard, units::Union{Bool, Module} = true)
	card = parsecard(image; units)
	ncodeunits(image) == CARDLENGTH || return card
	valid = typename(card) != Invalid
	plain = isfitsv4(card, image) ? FITSV4 : refused(detab(bytewise(image))) ? LENIENT : CFITSIO
	valid && settled(standard, card, image) && return capture!(leveled(card, plain), image)

	other, syntax = getreading(standard, image, detab(bytewise(image)); units)
	#  A record that the FITS Standard reads, which is commentary to the others too, is its card
	valid && (isnothing(other) || commented(other)) && return capture!(leveled(card, plain), image)
	capture!(leveled(isnothing(other) ? card : other, syntax), image)
end

#  Record the letters in lower case, and the tabs, control characters, and bytes of no character, that the writers of the values do not give.
#  A card of the FITS Standard has none that they do not.
function capture!(card::Card, image::AbstractString)
	(card.standard === FITSV4 || all(b -> b in PRINTABLEBYTES && !(b in LOWERBYTES), codeunits(image))) && return card
	lower, blanks = NOLETTERS, Tuple{Int8, UInt8}[]
	#  (the type of the card is not known here, so the type of its image is said, or the loop would allocate)
	for (j, (byte, written)) in enumerate(zip(codeunits(image), codeunits(card_image(card)::String)))
		byte == written && continue
		if byte in LOWERBYTES && written == byte - CASEGAP
			lower |= ONECOLUMN << (j - 1)
		elseif !(byte in PRINTABLEBYTES) && written in FILLERS
			push!(blanks, (Int8(j), byte))
		end
	end
	card.format.lower = lower
	isempty(blanks) || (card.format.blanks = blanks)
	card
end

#  The warnings of a card that is parsed: it does not have the syntax of the standard, or is not read as other readers read it
remark(card::Card, image::AbstractString, ::Lenient) = nothing
function remark(card::Card, image::AbstractString, standard::Standard)
	if !adheres(getstandard(card), standard)
		syntax = card.standard === UNREAD ? "no standard reads it" : "it has the syntax of :$(card.standard)"
		@warn "The record $(repr(String(rstrip(image)))) does not have the syntax of standard = :$(Symbol(standard)) (Sects. 4.1 and 4.2): $syntax."
		return nothing
	end
	remarkfield(image)
	remarkvalue(card, image, standard)
end

function remarkfield(image::AbstractString)
	field = match(KEYWORD_FIELD, bytewise(image)).match
	TAB in field &&
		@warn "The record $(repr(String(rstrip(image)))) has a tab in the keyword field, which is read as a space (Sect. 3.2)."
	all(c -> c == TAB || legal(c), field) ||
		@warn "The record $(repr(String(rstrip(image)))) has a byte that is not printable ASCII in the keyword field, which is part of the name (Sect. 3.2)."
	nothing
end

#  Commentary that CFITSIO reads a value from, whose equals sign does not follow its keyword
function valueless(card::Card, image::AbstractString)
	typename(card) == Comment && !(uppercase(card.key) in COMMENTARY) || return false
	text = detab(bytewise(image))
	occursin(CFITSIO_INDICATOR, text) && !occursin(CFITSIO_KEYWORD, text) && !occursin(CFITSIO_COMMENTARY, text) &&
		!occursin(COMMENTARY_WORD, text)
end

remarkvalue(card::Card, image::AbstractString, ::Standard) = nothing
function remarkvalue(card::Card, image::AbstractString, ::CFITSio)
	valueless(card, image) && @warn "CFITSIO reads a value from the record $(repr(String(rstrip(image)))), whose equals sign does not " *
		"follow its keyword. It is read as commentary."
	nothing
end
