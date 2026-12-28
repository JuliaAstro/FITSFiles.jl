####  Format Card Image  ####

function Base.show(io::IO, cards::Vector{<:Card{<:Any}})
	print(io, join(Tuple(repr(card) for card in cards), "\n"))
end

function Base.show(io::IO, card::Card)
	print(io, card_image(card))
end

#  The image of a card. The writers of the values are found by the type of the card, and not by
#  the type of the card as an argument, which is slower for the types that have a parameter.
#  A card that was read in a form that the standard does not have is the image that it was read from.
card_image(card::Card) = isempty(card.format.image) ? formattedimage(card) : card.format.image

formattedimage(card::Card{Value{T}}) where T = formatvalue(card.key, card.value, card.units,
	card.comment, card.format)
formattedimage(card::Card{Hierarch{T}}) where T = formathierarch(card.key, card.value, card.units,
	card.comment, card.format)
formattedimage(card::Card{T}) where T = formatcard(T, card.key, card.value, card.units,
	card.comment, card.format)

#  The format of a card whose value or keyword is changed, which is not written as the image that it was read from
function reformat(format::CardFormat)
	isempty(format.image) && return format
	copied = copy(format)
	copied.image = ""
	copied
end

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

	rpadimage(rpadkey(key) * (ismissing(value) ? "" : value))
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
		text = " "^(format.vbeg-format.ampr-1) * "'" *
			rpad(replace(value, "'" => "''"), format.vend-format.vbeg-1) * "'"
	elseif format.vbeg > format.ampr && !ismissing(value)
		#  The value begins at the index of the image.
		text = " "^(format.vbeg-format.ampr-1) *
			(isempty(format.vfmt) ? valueimage(value, format.expn) : printfmt(format.vfmt, value))
	else
		text = lpad(isempty(format.vfmt) ? valueimage(value, format.expn) : printfmt(format.vfmt, value),
			format.vend-format.ampr)
	end
	valu = " "^format.hpad * rpad(key, format.ampr-1-format.hpad) * "=" * text
	padl = repeat(" ", gaplength(format.slsh, format.vend, format.ampr + length(text)))
	slash = format.slsh > 0 ? "/" : " "
	if format.ubeg > 0
		padr = repeat(" ", max(0, format.ubeg-1 - format.slsh))
		unts = "[$(unitimage(units, format))]"
		padu = repeat(" ", max(0, format.cbeg-1 - format.uend))
	else
		padr = repeat(" ", max(0, (format.cbeg-1) - format.slsh))
		unts, padu = "", ""
	end
	rpadimage("HIERARCH " * valu * padl * slash * padr * unts * padu * comment)
end

#  Format History card using only keyword and value.
function formatcard(::Type{History}, key::K, value::V, units, comment::C,
	format::F) where {K <: AbstractString, V <: Union{AbstractString, Missing},
	C <: AbstractString, F <: CardFormat}

	rpadimage(rpadkey(key) * (ismissing(value) ? "" : value))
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

	rpadkey(key)*value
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
	value = repeat(" ", padlen) * (value == true ? "T" : "F")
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
	strval = (format.fixd ? repeat(" ", padlen) : "") * string(value)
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
	value = replace(string(value), "f" => "E", "e" => "E")
	padlen = max(0, FIXEDINDEX - length(value))
	#  If fixed format, pad value string.
	value = (format.fixd ? repeat(" ", padlen) : "") * value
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
	value = replace(string(value), "e" => string(format.expn))
	#  Truncate mantissa, so value contains 20 characters.
	if format.fixd && length(value) > FIXEDINDEX
		n = something(findfirst(format.expn, value), length(value)+1)
		value = value[1:(n-1-length(value)+FIXEDINDEX)] * value[n:end]
	end
	padlen = max(0, FIXEDINDEX - length(value))
	#  If fixed format, pad value string.
	value = (format.fixd ? repeat(" ", padlen) : "") * value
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
	value = "($(string(real(value))), $(string(imag(value))))"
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
	real_ = replace(string(real(value)), "f" => "E", "e" => "E")
	imag_ = replace(string(imag(value)), "f" => "E", "e" => "E")
	#  Add parentheses.
	value = "($real_, $imag_)"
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
	real_ = replace(string(real(value)), "e" => string(format.expn))
	imag_ = replace(string(imag(value)), "e" => string(format.expn))
	#  Add parentheses.
	value = "($real_, $imag_)"
	rpadimage(key, value, units, comment, format)
end

#  The number of spaces between the value and the comment separator. A value that is longer than the
#  value of the image, e.g., a changed value, takes the spaces of the gap, and not the comment, but a gap of
#  one space or more is never less than one space, and a gap of no spaces is kept.
function gaplength(slash::Integer, vend::Integer, extent::Integer)
	gap = max(0, (slash-1) - vend)
	max(min(1, gap), gap - max(0, extent - vend))
end

#  Format card for key, value, and comment arguments
function rpadimage(key::K, value::V, units::U, comment::C, format::F) where
{K <: AbstractString, V <: AbstractString, U <: AbstractString,
	C <: AbstractString, F <: CardFormat}

	#  Ensure value and comment are properly padded.
	equal = key == "CONTINUE" ? "  " : EQUAL_TOKEN
	valu = rpad(value, max(0, (format.vend > CARDLENGTH ? CARDLENGTH : format.vend)))
	padl = repeat(" ", gaplength(format.slsh, format.vend, length(value)))
	slash = format.slsh > 0 ? "/" : " "
	if format.ubeg > 0
		padr = repeat(" ", max(0, format.ubeg-1 - format.slsh))
		unts = "[$units]"
		padu = repeat(" ", max(0, format.cbeg-1 - format.uend))
	else
		padr = repeat(" ", max(0, format.cbeg-1 - format.slsh))
		unts, padu = "", ""
	end
	rpadimage(rpadkey(key) * equal * valu * padl * slash * padr *
			   unts * padu * comment)
end

#  Format card to 80 characters by either padding or truncating length.
function rpadimage(card::AbstractString)
	length(card) < CARDLENGTH ? card * " "^(CARDLENGTH - length(card)) : first(card, CARDLENGTH)
end
