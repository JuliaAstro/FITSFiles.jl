#  The compiled printf formats, which are cached by the format string. The lock makes the cache
#  safe when cards are formatted by several threads.
const PRINTF_FORMATS = Dict{String, Printf.Format}()
const PRINTF_LOCK = ReentrantLock()

#  A minimal exponent is written from that of a printf format, without a plus sign and leading zeros
const EXPONENTMARK = "([" * EXPONENT * FLOATEXPONENT * "])"
const PLUSSIGN = "\\+?"
const MINUSSIGN = "(-?)"
const LEADZEROS = "0*"
const POWER = "(\\d+)"
const EXPONENTTEXT = Regex(EXPONENTMARK * PLUSSIGN * MINUSSIGN * LEADZEROS * POWER)
const SHORTEXPONENT = s"\1\2\3"
#  The tag of a format
const TAGTEXT = Regex("\\" * TAGMARK * ".*\$")
#  What makes the text of a number that of a float
const FLOATMARK = Regex("[" * POINT * EXPONENT * "]")
#  The text of a real number: its sign, the digits before and after the point, and the letter, sign, and digits of its exponent
const SIGNGROUP = "(?<sign>[+-]?)"
const WHOLEGROUP = "(?<whole>\\d*)"
const POINTGROUP = "(?<point>\\.?)"
const FRACTIONGROUP = "(?<fraction>\\d*)"
const POWERGROUP = "(?:(?<letter>[DEde])(?<esign>[+-]?)(?<power>\\d+))?"
const REALTEXT = Regex("^" * SIGNGROUP * WHOLEGROUP * POINTGROUP * FRACTIONGROUP * POWERGROUP * "\$")

"""
	printfmt(vfmt, value)

Return the text of a number with the printf format `vfmt`. The conversion `e` is for a number
with a D exponent, which is written as a D. The format may end with `|-`, which writes the
exponent with a sign only if it is negative and without leading zeros, e.g., `E6`. It may also
end with `=` and the text of the number that was read (see `exactfmt`), which is the text of
that number.
"""
function printfmt(vfmt::AbstractString, value::Number)
	if occursin(EQUALS, vfmt)
		vfmt, read = split(vfmt, EQUALS; limit = PARTS)
		sametext(read, value) && return String(read)
	end
	spec, tag = occursin(TAGMARK, vfmt) ? split(vfmt, TAGMARK; limit = PARTS) : (vfmt, "")
	format = @lock PRINTF_LOCK get!(() -> Printf.Format(spec), PRINTF_FORMATS, String(spec))
	text = value isa Complex ? Printf.format(format, real(value), imag(value)) :
		Printf.format(format, value)
	tag == MINIMAL && (text = replace(text, EXPONENTTEXT => SHORTEXPONENT))
	occursin(FLOATEXPONENT, text) ? replace(text, FLOATEXPONENT => DEXPONENT) : text
end

#  Whether the text of a number that was read is the text of the value, where -0.0 is not 0.0
sametext(text::AbstractString, value::Real) = isequal(parsenumber(text), value)

function sametext(text::AbstractString, value::Complex)
	m = match(COMPLEX_TEXT, text)
	isequal(parsecomplex(m[:real], m[:imag]), value)
end

#  The format of a number that was read, which has the text of the number if its printf format writes another, e.g., .5, which `%.1f` writes as 0.5,
#  56.53E+13, or more digits than the value has. The exponent letter is upper case.
function exactfmt(vfmt::AbstractString, text::AbstractString, value::Number)
	text = uppercase(text)
	!isempty(vfmt) && printfmt(vfmt, value) == text ? String(vfmt) : vfmt * EQUALS * text
end

#  The printf format of the text of a real number.
function realfmt(text::AbstractString)
	m = match(REALTEXT, text)
	isnothing(m) && return ""
	flags = (startswith(m[:sign], PLUS) ? PLUS : "") * (!isempty(m[:point]) && isempty(m[:fraction]) ? KEEPPOINT : "")
	#  Zeros before the number are in the width.
	width = length(m[:whole]) > 1 && startswith(m[:whole], ZERO) ? ZERO * string(length(text)) : ""
	conv = !isnothing(m[:letter]) ? (uppercase(only(m[:letter])) == DEXPONENT ? DCONVERSION : ECONVERSION) :
		isempty(m[:point]) ? INTCONVERSION : FLOATCONVERSION
	#  The precision is the digits after the decimal point, and in an exponent form the significant
	#  digits less the one digit before the point, since a mantissa such as 56.53 is written as 5.653.
	sig = length(lstrip(m[:whole] * m[:fraction], ZERO))
	prec = conv == INTCONVERSION ? "" : POINT * string(isnothing(m[:letter]) ? length(m[:fraction]) : max(length(m[:fraction]), sig - 1))
	#  An exponent that has neither a plus sign nor leading zeros is the minimal exponent.
	minimal = !isnothing(m[:letter]) && !startswith(m[:esign], PLUS) && !(length(m[:power]) > 1 && startswith(m[:power], ZERO))
	PERCENT * flags * width * prec * conv * (minimal ? MINIMALTAG : "")
end

#  The text of a complex number, and the groups of its spaces and of its parts
const LEADGROUP = "(?<lead>\\s*)"
const REALGROUP = "(?<real>\\S+?)"
const COMMAGROUP = "(?<comma>\\s*,\\s*)"
const IMAGGROUP = "(?<imag>\\S+?)"
const TRAILGROUP = "(?<trail>\\s*)"
const COMPLEX_TEXT = Regex("^\\(" * LEADGROUP * REALGROUP * COMMAGROUP * IMAGGROUP * TRAILGROUP * "\\)\$")

#  The printf format of the text of a complex number.
function complexfmt(text::AbstractString)
	m = match(COMPLEX_TEXT, text)
	isnothing(m) && return ""
	re, im = realfmt(m[:real]), realfmt(m[:imag])
	#  The tag of the format is for both numbers.
	tag = occursin(TAGMARK, re) || occursin(TAGMARK, im) ? MINIMALTAG : ""
	OPENPAREN * m[:lead] * replace(re, TAGTEXT => "") * m[:comma] * replace(im, TAGTEXT => "") * m[:trail] * CLOSEPAREN * tag
end

#  The printf format is kept for a new value of the same kind, i.e., an integer for an integer
#  format and a float for a float format, and only if the text of the value is read as the value,
#  so that the digits of the value are not lost.
function keepfmt(vfmt::AbstractString, value)
	isempty(vfmt) && return ""
	spec = first(split(vfmt, (TAGMARK, EQUALS)))
	if last(spec) == CLOSEPAREN
		value isa Complex && (occursin(INTCONVERSION, spec) ? real(value) isa Integer && imag(value) isa Integer :
			real(value) isa AbstractFloat && imag(value) isa AbstractFloat) || return ""
	else
		value isa Real && !(value isa Bool) &&
			(last(spec) == INTCONVERSION ? value isa Integer : value isa AbstractFloat) || return ""
	end
	readsas(vfmt, value) ? vfmt : ""
end

#  Test that the text of the value with the format is read as the value.
function readsas(vfmt::AbstractString, value)
	text = try printfmt(vfmt, value) catch; return false end
	number(text, x::Integer) = parse(BigInt, text) == x
	number(text, x::Float32) = Float32(parse(Float64, uppercase(replace(text, DEXPONENT => EXPONENT)))) == x
	number(text, x::AbstractFloat) = parse(Float64, uppercase(replace(text, DEXPONENT => EXPONENT))) == x
	try
		if value isa Complex
			m = match(COMPLEX_TEXT, text)
			!isnothing(m) && number(m[:real], real(value)) && number(m[:imag], imag(value))
		else
			number(text, value)
		end
	catch
		false
	end
end

#  The text of a number, which is aligned by the positions of the format. A number in fixed-format
#  ends at the index 30, and otherwise begins at the beginning index.
alignnumber(text::AbstractString, format::CardFormat) =
	format.fixd ? lpad(text, FIXEDINDEX) : SPACE^(format.vbeg-1) * text

"""
	parsenumber(real::AbstractString)

Determine the type of a number as a Float32, Float64, Int64, Int128, or BigInt. A floating-point
number is a Float32 only if the Float32 is exactly the Float64 of its text, so that no precision
is lost, e.g., 0.5 is a Float32, but 0.1 and 266.4 are a Float64. A number with a D exponent is a
Float64.
"""
function parsenumber(real::AbstractString)
	real = uppercase(real)
	if occursin(DEXPONENT, real)
		value = parse(Float64, replace(real, DEXPONENT => FLOATEXPONENT))
	elseif occursin(FLOATMARK, real)
		value = parse(Float64, replace(real, EXPONENT => FLOATEXPONENT))
		value = Float64(Float32(value)) == value ? Float32(value) : value
	else
		value = try
			parse(Int64, real)
		catch _
			try
				parse(Int128, real)
			catch _
				parse(BigInt, real)
			end
		end
	end
	value
end

"""
	parsecomplex(real::AbstractString, imag::AbstractString)

Determine the type of a complex number as the smallest type that holds both parts. The parts are
integers if both are integers, and otherwise floats, where an integer is a float of a type that
holds the integer exactly, i.e., a Float32, a Float64, or a BigFloat.
"""
function parsecomplex(real::AbstractString, imag::AbstractString)
	re, im = parsenumber(real), parsenumber(imag)
	re isa Integer && im isa Integer && return complex(re, im)
	T = promote_type(re isa AbstractFloat ? typeof(re) : Float32, im isa AbstractFloat ? typeof(im) : Float32)
	for part in (re, im)
		part isa Integer || continue
		T(part) == part && continue
		T = Float64(part) == part ? Float64 : BigFloat
	end
	complex(T(re), T(im))
end
