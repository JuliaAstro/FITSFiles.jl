function Card(key::K = "", value::V = missing, comment::C = ""; fixed::B = true,
	append::B = false, slash::I = SEPARATOR, lpad::I = PADDING, rpad::I = PADDING, upad::I = PADDING,
	truncate::B = true, warn::B = true, splitat::Union{Char, Nothing} = SPACE,
	exponent::Char = DEXPONENT, standard::Symbol = STANDARD) where
	{B <: Bool, I <: Integer, K <: AbstractString, V <: ValueInput, C <: AbstractString}

	checkexponent(exponent)
	syntax = Standard(standard; lenient = true)

	#  Convert key to uppercase and remove trailing spaces. The spaces at the ends of a comment are
	#  not significant, since they are not read.
	upkey = uppercase(strip(key))
	comment = strip(comment)
	#  Mandatory keywords are always in fixed format.
	fixed = fixed || isfixedkey(upkey)

	#  A keyword that is longer than 8 characters is the tokens of a HIERARCH keyword.
	if length(upkey) > KEYLENGTH
		tokens = replace(String(strip(key)), HIERARCH_PREFIX_RE => "")
		warn && @warn "Keyword is longer than $KEYLENGTH characters, so a HIERARCH card is created." key=upkey
		return Card(HIERARCH, tokens, value, comment; fixed, slash, lpad, rpad, upad, exponent, standard)
	end

	#  The units of a quantity are not part of the value.
	value, units = splitunits(value)
	issupported(value) || throw(ArgumentError("Value type $(typeof(value)) is not supported."))
	#  The units of a number are the units at the beginning of the comment, as they are for an image.
	#  The card is made by a function of the units, so a number without units is made by a method that
	#  knows that there are no units, and the units of a comment are another method.
	if startswith(comment, UNITOPEN)
		cunits, ccomment, cpad, ctext = commentunits(upkey, value, units, comment, upad)
		isnothing(units) && !isnothing(cunits) &&
			return conform(makecard(upkey, value, cunits, ccomment, ctext; fixed, append, slash, lpad, rpad,
				upad = cpad, truncate, splitat, exponent), key, syntax)
	end
	conform(makecard(upkey, value, units, comment, ""; fixed, append, slash, lpad, rpad, upad, truncate, splitat,
		exponent), key, syntax)
end

#  The warnings of a card that is made: its keyword has a tab, or it does not have the syntax of the standard
conform(card::Card, key::AbstractString, ::Lenient) = card
function conform(card::Card, key::AbstractString, standard::Standard)
	occursin(TAB, key) && @warn "The keyword $(repr(String(key))) has a tab, which is read as a space (Sect. 3.2)."
	adheres(getstandard(card), standard) ||
		@warn "The card of the keyword $(repr(card.key)) does not have the syntax of standard = :$(Symbol(standard)): it has that of :$(card.standard)."
	card
end
function conform(cards::AbstractVector{<:Card}, key::AbstractString, standard::Standard)
	foreach(card -> conform(card, key, standard), cards)
	cards
end

#  The exponent letter of a float is a D or an E, which the standard both allows.
checkexponent(exponent::Char) = exponent in (DEXPONENT, EXPONENT) ||
	throw(ArgumentError("The exponent letter is 'D' or 'E', not '$exponent'."))

#  The style and the string of the units of a card that is made, where `utext` is the units string of the comment, which is
#  kept, or is empty for the units of a quantity, which are named.
unitlayout(units, utext::AbstractString) = isempty(utext) ? ("", unitstring(units, "")) : (unitstyle(utext), String(utext))

#  Make a card, or the cards of a long string, from the keyword, the value, the units, and the comment.
function makecard(upkey::AbstractString, value, units, comment::AbstractString, utext::AbstractString;
	fixed::Bool, append::Bool, slash::Integer, lpad::Integer, rpad::Integer, upad::Integer,
	truncate::Bool, splitat::Union{Char, Nothing}, exponent::Char = DEXPONENT)

	#  Check for invalid characters in key, value string, and comment.
	if !ishierarch(upkey) && occursin(NON_KEY_TEXT, upkey)
		throw(ArgumentError("Keyword contains invalid characters."))
	elseif !ismissing(value) && typeof(value) <: AbstractString && occursin(NON_ASCII_TEXT, value)
		throw(ArgumentError("Value string contains invalid characters."))
	elseif !ismissing(comment) && occursin(NON_ASCII_TEXT, comment)
		throw(ArgumentError("Comment contains invalid characters."))
	elseif value isa Number && !isfinite(value)
		throw(DomainError(value, "Value is not finite."))
	end
	#  Format card image from key, value, and comment arguments and construct Card.
	#  Card is a parametric type containing Comment, Continue, End, Hierarch, History,
	#  and Value types. Card images can be in fixed- or free-formats.
	#
	#  The Value type is parametric type of Missing, Number, and String types.
	#
	cards  = nothing
	format = CardFormat(fixed, 0, 0)
	ufmt, ustring = unitlayout(units, utext)
	if isendkey(upkey)
		#  Verify END card
		type = End
		if !ismissing(value) || !isempty(comment)
			throw(ArgumentError("END keyword has no value or comment."))
		end
	elseif iscontinuekey(upkey)
		#  Create CONTINUE card, whose value is a string
		value isa AbstractString || throw(ArgumentError("Value is not a string."))
		type = Continue
		format = layoutcard(type, value, comment; append, fixed,
			slash, lpad, rpad, upad)
	elseif iscommentkey(upkey)
		#  Create COMMENT card
		if typeof(value) <: Union{AbstractString, Missing}
			type = COMMENTKEY[upkey]
			format = CardFormat(fixed, (!ismissing(value) ?
										(1, length(value)) : (0, 0))...)
		else
			throw(ArgumentError("value is not a string."))
		end
	elseif isvalidkey(upkey) && !(typeof(value) <: AbstractString)
		#  Create Value card
		type = Value{typeof(value)}
		format = layoutcard(type, value, comment; fixed, append,
			slash, lpad, rpad, upad, truncate, units = ustring, unit = units, ufmt)
	elseif isvalidkey(upkey) &&
		(splitslash = longstringslash(String(value), comment, slash, lpad, rpad, truncate)) !== nothing
		#  Create a list of cards from from a long string.
		type = Value{typeof(value)}
		cards = splitcard(upkey, value, comment,
			(; fixed, slash = splitslash[1], slash2 = splitslash[2], lpad, rpad, upad, append, splitat))
		cards = [Card(t, k, v, c, f) for (t, k, v, c, f) in cards]
		#  A string that is not split is a card, and not a list of one card.
		length(cards) == 1 && return cards[1]
	else
		#  Create Value card that is not a long string. The key is valid, because the
		#  characters of the key are checked above and a long key is a HIERARCH key.
		type = Value{typeof(value)}
		value = formatxtensionvalue(upkey, value)
		format = layoutcard(type, value, comment; fixed, append,
			slash, lpad, rpad, upad, truncate, units = ustring, unit = units, ufmt)
	end

	typeof(cards) <: AbstractArray && return cards
	format.expn = exponent
	#  The comment of a commentary card is not on the card.
	type <: Union{Comment, History} || (comment = fitcomment(comment, format))
	Card(type, upkey, value, units, comment, format)
end

function Card(key::K, tokens::T, value::V, comment::C;
	fixed::B = true, slash::I = SEPARATOR, lpad::I = PADDING, rpad::I = PADDING, upad::I = PADDING, exponent::Char = DEXPONENT,
	standard::Symbol = STANDARD) where
{B <: Bool, I <: Integer, K <: AbstractString, T <: AbstractString, V <: ValueInput,
	C <: AbstractString}

	checkexponent(exponent)
	syntax = Standard(standard; lenient = true)
	#  Convert key to uppercase and remove trailing SPECIAL_KEYS
	upkey, uptoken = uppercase(strip(key)), String(strip(tokens))
	#  Tokens that differ from those of a keyword only in their case are made upper case, and others, which are not written strictly (see `verifyhierarch`), are kept
	occursin(HIERARCH_TOKENS, uppercase(uptoken)) && (uptoken = uppercase(uptoken))
	comment = strip(comment)
	#  The units of a quantity are not part of the value.
	value, units = splitunits(value)
	issupported(value) || throw(ArgumentError("Value type $(typeof(value)) is not supported."))
	#  The units of a number are the units at the beginning of the comment, as they are for an image.
	if startswith(comment, UNITOPEN)
		cunits, ccomment, cpad, ctext = commentunits(upkey, value, units, comment, upad)
		isnothing(units) && !isnothing(cunits) &&
			return conform(makehierarch(upkey, uptoken, value, cunits, ccomment, ctext; fixed, slash, lpad, rpad, upad = cpad, exponent),
				tokens, syntax)
	end
	conform(makehierarch(upkey, uptoken, value, units, comment, ""; fixed, slash, lpad, rpad, upad, exponent), tokens, syntax)
end

#  Make a HIERARCH card from the keyword, the tokens, the value, the units, and the comment.
function makehierarch(upkey::AbstractString, uptoken::AbstractString, value, units, comment::AbstractString,
	utext::AbstractString; fixed::Bool, slash::Integer, lpad::Integer, rpad::Integer, upad::Integer,
	exponent::Char = DEXPONENT)

	#  Check for invalid characters in key, value string, and comment.
	if !ishierarch(upkey) && occursin(NON_KEY_TEXT, upkey)
		throw(ArgumentError("Keyword contains invalid characters."))
	elseif !ismissing(value) && typeof(value) <: AbstractString && occursin(NON_ASCII_TEXT, value)
		throw(ArgumentError("Value string contains invalid characters."))
	elseif !ismissing(comment) && occursin(NON_ASCII_TEXT, comment)
		throw(ArgumentError("Comment contains invalid characters."))
	elseif value isa Number && !isfinite(value)
		throw(DomainError(value, "Value is not finite."))
	end

	#  Format card image from key, value, and comment arguments and construct Card.
	#  The Hierarch type is parametric type of Missing, Number, and String types.
	#
	format = CardFormat(fixed, 0, 0)
	ufmt, ustring = unitlayout(units, utext)

	if ishierarch(upkey) && isvalidkey(upkey)
		if !occursin(HIERARCH_LENIENT_TOKENS, uptoken)
			throw(ArgumentError("HIERARCH keyword contains invalid characters."))
		end
		type = Hierarch{typeof(value)}
		format = layoutcard(type, uptoken, value, comment; fixed, slash, lpad, rpad, upad,
			units = ustring, unit = units, ufmt)
	else
		throw(ArgumentError("Invalid card"))
	end
	format.expn = exponent
	Card(type, uptoken, value, units, fitcomment(comment, format), format)
end

#  check key type
isendkey(key::AbstractString)      = key == END
iscontinuekey(key::AbstractString) = key == CONTINUE
iscommentkey(key::AbstractString)  = haskey(COMMENTKEY, key)
isvalidkey(key::AbstractString) = length(key) <= KEYLENGTH && occursin(KEY_FSC, key)

#  The types of a value that are written as a FITS value: a string, a logical, an integer, a real
#  float, or a complex number of integers or floats.
issupported(value::Missing) = true
issupported(value::Union{AbstractString, Bool, Integer, AbstractFloat}) = true
issupported(value::Complex{T}) where T = T !== Bool && (T <: Integer || T <: AbstractFloat)
issupported(value) = false

function isfixedkey(key::AbstractString)
	key in (SIMPLE, XTENSION, BITPIX, NAXIS, PCOUNT, GCOUNT, END) ||
		occursin(NAXISN_RE, key)
end

#  The indexes of the comment separators of the first card and of the CONTINUE cards of a long
#  string, or nothing if the string and the comment are on one card. A string that fits on a card is
#  not split, and moves the comment to the right, if the string passes the comment separator. The
#  comment is truncated, if it does not fit on the card and `truncate` is true, and otherwise is
#  continued on the CONTINUE cards of the string, where the comment begins at the comment separator.
#  A string that does not fit on a card is split at the comment separator, or at the end of the
#  card if there is no comment.
function longstringslash(value::AbstractString, comment::AbstractString,
	slash::I, lpad::I, rpad::I, truncate::Bool) where I <: Integer

	vlen = length(replace(value, QUOTE => QUOTES))
	#  The comment separator of the CONTINUE cards is the separator of the card, unless there is no space
	#  for the comment after it, where it is the default separator, if the comment is continued.
	slash2 = slash
	if !truncate && !isempty(comment) && commentlength(slash, rpad) <= 0
		slash2 = SEPARATOR
		commentlength(slash2, rpad) <= 0 && throw(ArgumentError("Comment does not fit on the card."))
	end
	if vlen <= valuelength(slash, lpad)
		(truncate || length(comment) <= commentlength(slash, rpad)) ? nothing : (slash, slash2)
	elseif vlen <= CARDLENGTH - TOKENLEN - 2
		#  The comment separator follows the string, and the continued string has an ampersand.
		next = vlen + lpad + TOKENLEN + 3
		(truncate || length(comment) <= commentlength(next, rpad)) ? nothing : (next + 1, slash2)
	else
		isempty(comment) ? (CARDLENGTH + 2, CARDLENGTH + 2) : (slash, slash2)
	end
end

function ishierarch(key::AbstractString)
	key[1:min(length(key), KEYLENGTH)] == HIERARCH ||
		(length(key) > KEYLENGTH && occursin(ASCII_TEXT, key))
end
