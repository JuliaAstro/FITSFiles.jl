#  The type of the value of a card, where the units of a quantity are not part of the value, so
#  a quantity is not a value type. The input of a value is a value or a quantity.
#  The standards that are followed: cfitsio, the text of the FITS Standard 4.0, and, of a card only, what can be interpreted (see util/standard.jl)
abstract type Standard end
struct CFITSio <: Standard end
struct FITSv4 <: Standard end
struct Lenient <: Standard end

const ValueType = Union{AbstractString, Missing, Real, Complex}
#  A value that is input is a value type or a quantity of any backend, where the quantities are split
#  into a number and units, so a type that is not supported is an ArgumentError.
const ValueInput = Any

abstract type AbstractCardType end
abstract type CommentCardType <: AbstractCardType end

struct Continue <: AbstractCardType end
struct End <: AbstractCardType end
struct Invalid <: AbstractCardType end
struct Value{T <: ValueType} <: AbstractCardType end

struct Comment <: CommentCardType end
struct Hierarch{T <: ValueType} <: CommentCardType end
struct History <: CommentCardType end

const COMMENTKEY = Dict(""=>Comment, COMMENT=>Comment, HIERARCH=>Comment, HISTORY=>History)

#  The blanks of a card that has none
const NOBLANKS = Tuple{Int8, UInt8}[]

"""
	CardFormat(fixd, vbeg, vend, ampr, slsh, ubeg, uend, cbeg, cend)

Create a card format descriptor.
"""
mutable struct CardFormat
	#  The CardFormat descriptor provides a compact method to format a card by
	#  storing the begin and end index of the value, separator, units, and
	#  comment as an 8-bit integer, and the formats of the value and the units. The units string is
	#  kept, since a unit has other strings, e.g., `a` and `yr` (see `unitimage`).
	fixd::Bool
	vbeg::Int8
	vend::Int8
	ampr::Int8
	slsh::Int8
	ubeg::Int8
	uend::Int8
	cbeg::Int8
	cend::Int8
	vfmt::String   # printf format of the number
	ufmt::String   # style of the units string
	expn::Char     # exponent letter of a float that is not 32-bit, 'D' or 'E'
	hpad::Int8     # spaces between `HIERARCH ` and the key of a HIERARCH card that is read
	utext::String  # units string that the card is read or made with
	unit::Any      # units of that string
	#  What a card that is read has and the standard form does not
	kbeg::Int8     # column where the keyword of a value begins
	equl::Int8     # column of the equals sign of a value, or 0 if it is that of the standard. If it is not, the indexes are from the next column
	lower::UInt128 # a bit for each column whose letter is in lower case
	blanks::Vector{Tuple{Int8, UInt8}}  # column and byte of each tab, control character, or byte of no character, that is not of the fields
	closed::Bool   # whether a string has its closing quote
	function CardFormat(fixed::Bool = true, vbeg::I = 0, vend::I = 0,
		amper::I = 0, slash::I = 0, ubeg::I = 0, uend::I = 0, cbeg::I = 0,
		cend::I = 0) where I<:Integer

		new(Bool(fixed), Int8(vbeg), Int8(vend), Int8(amper), Int8(slash),
			Int8(ubeg), Int8(uend), Int8(cbeg), Int8(cend), "", "", DEXPONENT, Int8(0), "", nothing,
			FIRSTCOLUMN, STANDARDEQUALS, NOLETTERS, NOBLANKS, true)
	end
end

"""
	Card(type, key, value, [units,] comment, format)
	Card([key, [value, [comment]]]; <keywords>)
	Card("HIERARCH", tokens, value, comment; <keywords>)

Create a card type, where type is Comment, Continue, End, Hierarch, History, Invalid, or
Value{T}.

# Arguments

- `key::AbstractString=""`: keyword string
- `value::U=missing`: keyword value, where U is Missing, Bool, Integer, AbstractFloat, a Complex
  number of integers or floats, or AbstractString, which is the type `T` of the card `Value{T}`.
  Another type of value is an `ArgumentError`. A Quantity of a number may be given in place of
  the number, but a Quantity is not a type of value: the value of the card is the number, and
  the units of the Quantity are the units of the card. The units of a number without a Quantity
  are the unit string in square brackets at the beginning of the comment, e.g., `[km/s] velocity`,
  as they are for an image, and the unit string is removed from the comment. The comment of a string,
  a logical, a mandatory keyword, text that is not a unit string, or a scale factor, is not units.
- `tokens::AbstractString`: the tokens of a HIERARCH keyword, which are separated by spaces. Tokens of
  the characters of a keyword (`A-Z`, `0-9`, `-`, `_`), in either case, are made upper case. Tokens may have other printable ASCII characters but the equals sign, e.g.,
  `key.subkey`, and keep their case, but `standard = :fitsv4` then does not write the HDU (see [`Base.write(io::IO, hdu::HDU)`](@ref))
- `comment::AbstractString=""`: comment string

# Keywords

- `append::Bool=false`: append an ampersand to the string value, which marks that the string is
  continued by a CONTINUE card. A string that is longer than the card (>68 characters) is
  always split into a card and CONTINUE cards, which are returned as a vector.
- `fixed::Bool=true`: use fixed format. A fixed-format number ends at byte 30, so a `Float64`
  that has more than 20 characters is written with fewer digits of the mantissa, which are
  truncated, e.g., `1.2345678901234567e-100` is written as `1.2345678901234D-100`. Use
  `fixed=false` to keep all of the digits.
- `slash::Integer=32`: index of the comment separator (/). A value that passes the separator moves
  the separator to the right. A number in fixed format ends at the index 30, so the separator is at
  the index 32 or later. A comment, and the units, must end at or before the end of the card. If
  there is no space for the comment after the separator, the comment is dropped, or is continued at
  the index 32 on the CONTINUE cards of a string if `truncate` is false.
- `lpad::Integer=1`: number of spaces before comment separator
- `rpad::Integer=1`: number of spaces after comment separator
- `upad::Integer=1`: number of spaces after the units string
- `truncate::Bool=true`: truncate a comment that is longer than the space at the end of the card,
  and the comment of the card is the truncated comment. If `false`, the comment of a string is
  continued on CONTINUE cards of the string, and a comment of another value that does not fit, and
  units that do not fit, are an `ArgumentError`. A comment is dropped if the comment separator is at
  the end of the card.
- `warn::Bool=true`: warn when a keyword longer than 8 characters creates a HIERARCH card
- `standard::Symbol=:cfitsio`: the syntax that the card is to have, `:fitsv4`, `:cfitsio`, or `:lenient`, with a warning if it does not have it. The field
  `standard` of a card is the strictest of these that reads it, or `:invalid`
- `splitat::Union{Char, Nothing}=' '`: split a long string and its comment into the cards after
  the last character that fits, instead of splitting at any character if `nothing`
- `exponent::Char='D'`: the exponent letter of a float that is not 32-bit, `'D'` or `'E'`, which the
  FITS standard both allow, e.g., `2.2710000001E11` for `exponent='E'`. A `Float32` is always written
  with an `E`. A number that is written with an `E` is read as a `Float32` if that gives its value,
  and as a `Float64` if it does not, so a `Float64` that a `Float32` holds, e.g., `0.5`, is read as a
  `Float32`. The letter is kept by the card when it is copied or written, and the letter of a card that
  is parsed is that of its image.
"""
struct Card{T <: AbstractCardType}
	key::String
	value::ValueType
	units::Any
	comment::String
	format::CardFormat
	standard::Symbol   # the strictest syntax that reads the card, :fitsv4, :cfitsio, or :lenient, or :invalid
	function Card(T, key, value, units, comment, format, standard::Symbol = madesyntax(T, key))
		new{T}(String(key), value, units, String(comment), format, standard)
	end
end

#  The units of a quantity are not part of the value of a card.
Card(T, key, value, comment::AbstractString, format::CardFormat) =
	Card(T, key, splitunits(value)..., comment, format)

#  The syntax of a card that is made and not read, by its type and keyword
madesyntax(::Type, key) = FITSV4
madesyntax(::Type{Invalid}, key) = UNREAD
madesyntax(::Type{<:Value}, key) = occursin(KEY_FSC, key) ? FITSV4 : CFITSIO
madesyntax(::Type{<:Hierarch}, key) = occursin(HIERARCH_TOKENS, key) ? FITSV4 : CFITSIO

typename(::Card{T}) where T = T

#  Two cards are equal if they are the same card image, i.e., a card is equal to the card that is
#  parsed from its image. A card is a scalar in a broadcast.
Base.:(==)(a::Card, b::Card) = repr(a) == repr(b)
Base.isequal(a::Card, b::Card) = a == b
Base.hash(card::Card, h::UInt) = hash(repr(card), hash(:Card, h))
Base.broadcastable(card::Card) = Ref(card)

function Base.copy(format::CardFormat)
	copied = CardFormat(format.fixd)
	copied.vbeg, copied.vend, copied.ampr, copied.slsh = format.vbeg, format.vend, format.ampr,
		format.slsh
	copied.ubeg, copied.uend, copied.cbeg, copied.cend = format.ubeg, format.uend, format.cbeg,
		format.cend
	copied.vfmt, copied.ufmt, copied.expn, copied.hpad = format.vfmt, format.ufmt, format.expn, format.hpad
	copied.utext, copied.unit = format.utext, format.unit
	copied.kbeg, copied.equl, copied.lower, copied.blanks, copied.closed = format.kbeg, format.equl, format.lower,
		format.blanks, format.closed
	copied
end

#  The copy has its own format, since the format of a card is mutable.
Base.copy(card::Card) = Card(typename(card), card.key, card.value, card.units, card.comment,
	copy(card.format), card.standard)
