####  Format Card Image  ####

function Base.show(io::IO, cards::Vector{<:Card{<:Any}})
	print(io, join(Tuple(repr(card) for card in cards), "\n"))
end

function Base.show(io::IO, card::Card)
	print(io, card_image(card))
end

#  The image of a card. The writers of the values are found by the type of the card, and not by
#  the type of the card as an argument, which is slower for the types that have a parameter.
card_image(card::Card) = restored(formattedimage(card), card.key, card.format)

formattedimage(card::Card{Value{T}}) where T = formatvalue(card.key, card.value, card.units,
	card.comment, unfixed(card.format))
formattedimage(card::Card{Hierarch{T}}) where T = formathierarch(card.key, card.value, card.units,
	card.comment, card.format)
formattedimage(card::Card{T}) where T = formatcard(T, card.key, card.value, card.units,
	card.comment, card.format)

#  A value whose equals sign is not that of the standard is placed by its indexes, whether or not it is in fixed format
function unfixed(format::CardFormat)
	format.equl == STANDARDEQUALS && return format
	copied = copy(format)
	copied.fixd = false
	copied
end

#  The column before the value field, which a long keyword moves
valuebase(key::AbstractString, format::CardFormat) =
	format.equl == STANDARDEQUALS ? max(KEYLENGTH, ncodeunits(key)) + ncodeunits(EQUAL_TOKEN) : Int(format.equl)

#  The image with the closing quote, the lower case letters, and the bytes that the writers of the values do not give
function restored(image::AbstractString, key::AbstractString, format::CardFormat)
	format.lower == NOLETTERS && isempty(format.blanks) && format.closed && return image
	bytes = Vector{UInt8}(String(image))
	#  the column of the closing quote
	quoted = valuebase(key, format) + format.vend
	!format.closed && quoted <= length(bytes) && bytes[quoted] == QUOTEBYTE && (bytes[quoted] = SPACEBYTE)
	for j in eachindex(bytes)
		isodd(format.lower >> (j - 1)) && bytes[j] in UPPERBYTES && (bytes[j] += CASEGAP)
	end
	for (j, byte) in format.blanks
		j <= length(bytes) && bytes[j] in FILLERS && (bytes[j] = byte)
	end
	String(bytes)
end

#  Whether the format has only what the standard form has. (Commentary whose text does not begin at column 9 has its column in `cbeg`)
standardform(format::CardFormat) = format.kbeg == FIRSTCOLUMN && format.equl == STANDARDEQUALS && format.lower == NOLETTERS && isempty(format.blanks) &&
	format.closed && !(format.cbeg > 0 && format.slsh == 0)

#  The format of a card whose value or keyword is changed, which is written in the standard form
function reformat(format::CardFormat)
	standardform(format) && return format
	copied = copy(format)
	if copied.equl != STANDARDEQUALS
		#  the indexes are from column 11 again
		for name in INDEXFIELDS
			index = getfield(copied, name)
			index > 0 && setfield!(copied, name, max(Int8(1), index - Int8(1)))
		end
	end
	copied.slsh == 0 && (copied.cbeg = 0)
	copied.kbeg, copied.equl, copied.lower, copied.blanks, copied.closed = FIRSTCOLUMN, STANDARDEQUALS, NOLETTERS, NOBLANKS, true
	copied
end

#  The beginning of commentary, which is its keyword padded to the column of its text
commenthead(key::AbstractString, format::CardFormat) = format.cbeg == 0 ? rpadkey(key) : padded(key, format.cbeg - 1)

#  Format End card using only keyword.
function formatcard(::Type{End}, key::K, value::V, units, comment::C,
	format::F) where {K <: AbstractString, V <: ValueType, C <: AbstractString,
	F <: CardFormat}

	rpadimage(key)
end

#  Format Comment card using only keyword and value.
function formatcard(::Type{Comment}, key::K, value::V, units, comment::C,
	format::F) where {K <: AbstractString, V <: Union{Missing, AbstractString},
	C <: AbstractString, F <: CardFormat}

	rpadimage(commenthead(key, format) * (ismissing(value) ? "" : value))
end

#  Ensure Comment card value is only a string.
function formatcard(::Type{Comment}, key::K, value::N, units, comment::C,
	format::F) where {K <: AbstractString, N <: Number, C <: AbstractString,
	F <: CardFormat}

	throw(ArgumentError("Value is not a string."))
end

#  Format Continue card value by adding ampersand to end of string.
function formatcard(::Type{Continue}, key::K, value::V, units, comment::C,
	format::F) where {K <: AbstractString, V <: AbstractString, C <: AbstractString,
	F <: CardFormat}

	rpadimage(key, stringvalue(value, format), "", comment, format)
end

function formatcard(::Type{Continue}, key::K, value::V, units, comment::C,
	format::F) where {K <: AbstractString, V <: Union{Missing, Number},
	C <: AbstractString, F <: CardFormat}

	throw(ArgumentError("Continue contains non-string value."))
end

#  Add HIERARCH key, then format value and comment fields
function formathierarch(key::K, value::V, units, comment::C,
	format::F) where {K <: AbstractString, V <: ValueType, C <: AbstractString,
	F <: CardFormat}

	if value isa AbstractString && format.vbeg > format.ampr
		#  The string is padded to the end of the value field, which restores the spaces that
		#  are not part of the string.
		text = SPACE^(format.vbeg-format.ampr-1) * QUOTE *
			padded(replace(value, QUOTE => QUOTES), format.vend-format.vbeg-1) * QUOTE
	elseif format.vbeg > format.ampr && !ismissing(value)
		#  The value begins at the index of the image.
		text = SPACE^(format.vbeg-format.ampr-1) * asstring(value, format)
	else
		text = lpad(asstring(value, format), format.vend-format.ampr)
	end
	valu = SPACE^format.hpad * padded(key, format.ampr-1-format.hpad) * EQUALS * text
	between = separation(format, format.ampr + ncodeunits(text), comment)
	if format.ubeg > 0
		unts = string(UNITOPEN, unitimage(units, format), UNITCLOSE)
		padu = SPACE^max(0, format.cbeg-1 - format.uend)
	else
		unts, padu = "", ""
	end
	rpadimage(HIERARCH_START * valu * between * unts * padu * comment)
end

#  Format History card using only keyword and value.
function formatcard(::Type{History}, key::K, value::V, units, comment::C,
	format::F) where {K <: AbstractString, V <: Union{AbstractString, Missing},
	C <: AbstractString, F <: CardFormat}

	rpadimage(commenthead(key, format) * (ismissing(value) ? "" : value))
end

#  Ensure History card value is only a string.
function formatcard(::Type{History}, key::K, value::N, units, comment::C,
	format::F) where {K <: AbstractString, N <: Number, C <: AbstractString,
	F <: CardFormat}

	throw(ArgumentError("Value is not a string."))
end

#  Format Invalid card
function formatcard(::Type{Invalid}, key::K, value::V, units, comment::C,
	format::F) where {K <: AbstractString, V <: AbstractString, C <: AbstractString,
	F <: CardFormat}

	rpadkey(key) * value
end

#  Format Value card for missing value.
function formatvalue(key::K, value::M, units, comment::C,
	format::F) where {K <: AbstractString, M <: Missing, C <: AbstractString,
	F <: CardFormat}

	rpadimage(key, "", "", comment, format)
end

#  Format Value card for string value.
function formatvalue(key::K, value::V, units, comment::C,
	format::F) where {K <: AbstractString, V <: AbstractString, C <: AbstractString,
	F <: CardFormat}

	#  Fixed format strings begin at index 11
	rpadimage(key, stringvalue(value, format), "", comment, format)
end

#  Format Value card for boolean value.
function formatvalue(key::K, value::V, units, comment::C,
	format::F) where {K <: AbstractString, V <: Bool, C <: AbstractString,
	F <: CardFormat}

	#  Fixed format boolean value is at index 30, and a free format value is at the beginning index.
	padlen = format.fixd ? FIXEDINDEX - 1 : max(0, format.vbeg - 1)
	value = SPACE^padlen * asstring(value, format)
	rpadimage(key, value, "", comment, format)
end

#  Format Value card for integer value.
function formatvalue(key::K, value::I, units, comment::C,
	format::F) where {K <: AbstractString,
	I <: Integer,
	C <: AbstractString, F <: CardFormat}

	units = unitimage(units, format)
	isempty(format.vfmt) || return rpadimage(key, alignnumber(printfmt(format.vfmt, value), format),
		units, comment, format)
	#  Fixed format integer value ends at index 30
	padlen = max(0, FIXEDINDEX - (format.vend-format.vbeg+1))
	#  If fixed format, pad value string.
	strval = (format.fixd ? SPACE^padlen : "") * string(value)
	rpadimage(key, strval, units, comment, format)
end

#  Format Value card for 32-bit float value.
function formatvalue(key::K, value::V, units, comment::C,
	format::F) where {K <: AbstractString,
	V <: Float32,
	C <: AbstractString, F <: CardFormat}

	#  Fixed format float value ends at index 30
	#  Replace (lowercase) 'e' and 'f' with (uppercase) 'E'
	units = unitimage(units, format)
	isempty(format.vfmt) || return rpadimage(key, alignnumber(printfmt(format.vfmt, value), format),
		units, comment, format)
	value = replace(string(value), UPPEREXPONENT...)
	padlen = max(0, FIXEDINDEX - length(value))
	#  If fixed format, pad value string.
	value = (format.fixd ? SPACE^padlen : "") * value
	rpadimage(key, value, units, comment, format)
end

#  Format Value card for non-32-bit float values.
function formatvalue(key::K, value::V, units, comment::C,
	format::F) where {K <: AbstractString,
	V <: AbstractFloat,
	C <: AbstractString, F <: CardFormat}

	#  Fixed format float value ends at index 30
	#  Replace (lowercase) 'e' with the exponent letter of the format.
	units = unitimage(units, format)
	isempty(format.vfmt) || return rpadimage(key, alignnumber(printfmt(format.vfmt, value), format),
		units, comment, format)
	value = replace(string(value), FLOATEXPONENT => format.expn)
	#  Truncate mantissa, so value contains 20 characters.
	if format.fixd && length(value) > FIXEDINDEX
		n = something(findfirst(format.expn, value), length(value)+1)
		value = value[1:(n-1-length(value)+FIXEDINDEX)] * value[n:end]
	end
	padlen = max(0, FIXEDINDEX - length(value))
	#  If fixed format, pad value string.
	value = (format.fixd ? SPACE^padlen : "") * value
	rpadimage(key, value, units, comment, format)
end

#  Format Value card for complex integer value.
function formatvalue(key::K, value::V, units, comment::C,
	format::F) where {K <: AbstractString,
	V <: Complex{<:Integer},
	C <: AbstractString, F <: CardFormat}

	#  Fixed format complex values do not exist.
	units = unitimage(units, format)
	isempty(format.vfmt) || return rpadimage(key, alignnumber(printfmt(format.vfmt, value), format),
		units, comment, format)
	value = string(OPENPAREN, string(real(value)), COMMASPACE, string(imag(value)), CLOSEPAREN)
	rpadimage(key, value, units, comment, format)
end

#  Format Value card for complex 32-bit float value.
function formatvalue(key::K, value::V, units, comment::C,
	format::F) where {K <: AbstractString,
	V <: Complex{Float32},
	C <: AbstractString, F <: CardFormat}

	#  Fixed format complex values do not exist.
	#  Replace (lowercase) 'e' and 'f' with (uppercase) 'E'.
	units = unitimage(units, format)
	isempty(format.vfmt) || return rpadimage(key, alignnumber(printfmt(format.vfmt, value), format),
		units, comment, format)
	real_ = replace(string(real(value)), UPPEREXPONENT...)
	imag_ = replace(string(imag(value)), UPPEREXPONENT...)
	#  Add parentheses.
	value = string(OPENPAREN, real_, COMMASPACE, imag_, CLOSEPAREN)
	rpadimage(key, value, units, comment, format)
end

#  Format Value card for all other complex float values.
function formatvalue(key::K, value::V, units, comment::C,
	format::F) where {K <: AbstractString,
	V <: Complex{<:AbstractFloat},
	C <: AbstractString, F <: CardFormat}

	#  Fixed format complex values do not exist.
	#  Replace (lowercase) 'e' with the exponent letter of the format.
	units = unitimage(units, format)
	isempty(format.vfmt) || return rpadimage(key, alignnumber(printfmt(format.vfmt, value), format),
		units, comment, format)
	real_ = replace(string(real(value)), FLOATEXPONENT => format.expn)
	imag_ = replace(string(imag(value)), FLOATEXPONENT => format.expn)
	#  Add parentheses.
	value = string(OPENPAREN, real_, COMMASPACE, imag_, CLOSEPAREN)
	rpadimage(key, value, units, comment, format)
end

#  The number of spaces between the value and the comment separator. A value that is longer than the
#  value of the image, e.g., a changed value, takes the spaces of the gap, and not the comment, but a gap of
#  one space or more is never less than one space, and a gap of no spaces is kept.
function gaplength(slash::Integer, vend::Integer, extent::Integer)
	gap = max(0, (slash-1) - vend)
	max(min(1, gap), gap - max(0, extent - vend))
end

#  The text of a value in the form of a format. A logical that was read as a word, e.g., TRUE, is written as it
asstring(value::ValueType, format::CardFormat) = isempty(format.vfmt) ? asstring(value, format.expn) : printfmt(format.vfmt, value)
function asstring(value::Bool, format::CardFormat)
	word = value ? TRUEWORD : FALSEWORD
	format.vbeg > 0 && format.vend - format.vbeg + 1 == ncodeunits(word) ? word : asstring(value, format.expn)
end

#  What is between a value, which ends at the index `extent`, and its units or comment: the comment separator and its spaces, or, as some cards that are
#  read have it, only spaces. A comment that has no place in the format follows a separator
function separation(format::CardFormat, extent::Integer, comment::AbstractString)
	start = format.ubeg > 0 ? Int(format.ubeg) : Int(format.cbeg)
	format.slsh > 0 &&
		return SPACE^gaplength(format.slsh, format.vend, extent) * SLASH * SPACE^max(0, start - 1 - format.slsh)
	start > 0 && return SPACE^max(1, start - 1 - max(Int(format.vend), extent))
	isempty(comment) ? "" : SPACE * SLASH * SPACE
end

#  Format card for key, value, and comment arguments
function rpadimage(key::K, value::V, units::U, comment::C, format::F) where
{K <: AbstractString, V <: AbstractString, U <: AbstractString,
	C <: AbstractString, F <: CardFormat}

	#  Ensure value and comment are properly padded.
	equal = key == CONTINUE ? SPACE^ncodeunits(EQUAL_TOKEN) : EQUAL_TOKEN
	valu = padded(value, max(0, (format.vend > CARDLENGTH ? CARDLENGTH : format.vend)))
	between = separation(format, ncodeunits(value), comment)
	if format.ubeg > 0
		unts = string(UNITOPEN, units, UNITCLOSE)
		padu = SPACE^max(0, format.cbeg-1 - format.uend)
	else
		unts, padu = "", ""
	end
	head = format.equl == STANDARDEQUALS ? rpadkey(key) * equal : padded(SPACE^(format.kbeg - 1) * key, format.equl - 1) * EQUALS
	rpadimage(head * valu * between * unts * padu * comment)
end

#  Format card to 80 bytes by either padding or truncating length, without dividing a character.
function rpadimage(card::AbstractString)
	while ncodeunits(card) > CARDLENGTH
		card = chop(card)
	end
	card * SPACE^(CARDLENGTH - ncodeunits(card))
end
