#  The compiled printf formats, which are cached by the format string. The lock makes the cache
#  safe when cards are formatted by several threads.
const PRINTF_FORMATS = Dict{String, Printf.Format}()
const PRINTF_LOCK = ReentrantLock()

"""
	printfmt(vfmt, value)

Return the text of a number with the printf format `vfmt`. The conversion `e` is for a number
with a D exponent, which is written as a D. The format may end with `|-`, which writes the
exponent with a sign only if it is negative and without leading zeros, e.g., `E6`. It may also
end with `=` and the text of the number that was read (see `exactfmt`), which is the text of
that number.
"""
function printfmt(vfmt::AbstractString, value::Number)
	if occursin('=', vfmt)
		vfmt, read = split(vfmt, '='; limit = 2)
		sametext(read, value) && return String(read)
	end
	spec, tag = occursin('|', vfmt) ? split(vfmt, '|'; limit = 2) : (vfmt, "")
	format = @lock PRINTF_LOCK get!(() -> Printf.Format(spec), PRINTF_FORMATS, String(spec))
	text = value isa Complex ? Printf.format(format, real(value), imag(value)) :
		Printf.format(format, value)
	tag == "-" && (text = replace(text, r"([Ee])\+?(-?)0*(\d+)" => s"\1\2\3"))
	occursin('e', text) ? replace(text, 'e' => 'D') : text
end

#  Whether the text of a number that was read is the text of the value, where -0.0 is not 0.0
sametext(text::AbstractString, value::Real) = isequal(parsenumber(text), value)

function sametext(text::AbstractString, value::Complex)
	m = match(COMPLEX_TEXT, text)
	isequal(parsecomplex(m[2], m[4]), value)
end

#  The format of a number that was read, which has the text of the number if its printf format writes another, e.g., .5, which `%.1f` writes as 0.5,
#  56.53E+13, or more digits than the value has. The exponent letter is upper case.
function exactfmt(vfmt::AbstractString, text::AbstractString, value::Number)
	text = uppercase(text)
	!isempty(vfmt) && printfmt(vfmt, value) == text ? String(vfmt) : vfmt * "=" * text
end

#  The printf format of the text of a real number.
function realfmt(text::AbstractString)
	m = match(r"^([+-]?)(\d*)(\.?)(\d*)(?:([DEde])([+-]?)(\d+))?$", text)
	isnothing(m) && return ""
	flags = (m[1] == "+" ? "+" : "") * (m[3] == "." && isempty(m[4]) ? "#" : "")
	#  Zeros before the number are in the width.
	width = length(m[2]) > 1 && m[2][1] == '0' ? "0" * string(length(text)) : ""
	conv = !isnothing(m[5]) ? (uppercase(m[5]) == "D" ? "e" : "E") :
		isempty(m[3]) ? "d" : "f"
	#  The precision is the digits after the decimal point, and in an exponent form the significant
	#  digits less the one digit before the point, since a mantissa such as 56.53 is written as 5.653.
	sig = length(lstrip(m[2] * m[4], '0'))
	prec = conv == "d" ? "" : "." * string(isnothing(m[5]) ? length(m[4]) : max(length(m[4]), sig - 1))
	#  An exponent that has neither a plus sign nor leading zeros is the minimal exponent.
	minimal = !isnothing(m[5]) && m[6] != "+" && !(length(m[7]) > 1 && m[7][1] == '0')
	"%" * flags * width * prec * conv * (minimal ? "|-" : "")
end

#  The text of a complex number, and the groups of its spaces and of its parts
const COMPLEX_TEXT = r"^\((\s*)(\S+?)(\s*,\s*)(\S+?)(\s*)\)$"

#  The printf format of the text of a complex number.
function complexfmt(text::AbstractString)
	m = match(COMPLEX_TEXT, text)
	isnothing(m) && return ""
	re, im = realfmt(m[2]), realfmt(m[4])
	#  The tag of the format is for both numbers.
	tag = occursin('|', re) || occursin('|', im) ? "|-" : ""
	"(" * m[1] * replace(re, r"\|.*$" => "") * m[3] * replace(im, r"\|.*$" => "") * m[5] * ")" * tag
end

#  The printf format is kept for a new value of the same kind, i.e., an integer for an integer
#  format and a float for a float format, and only if the text of the value is read as the value,
#  so that the digits of the value are not lost.
function keepfmt(vfmt::AbstractString, value)
	isempty(vfmt) && return ""
	spec = first(split(vfmt, ('|', '=')))
	if last(spec) == ')'
		value isa Complex && (occursin('d', spec) ? real(value) isa Integer && imag(value) isa Integer :
			real(value) isa AbstractFloat && imag(value) isa AbstractFloat) || return ""
	else
		value isa Real && !(value isa Bool) &&
			(last(spec) == 'd' ? value isa Integer : value isa AbstractFloat) || return ""
	end
	readsas(vfmt, value) ? vfmt : ""
end

#  Test that the text of the value with the format is read as the value.
function readsas(vfmt::AbstractString, value)
	text = try printfmt(vfmt, value) catch; return false end
	number(text, x::Integer) = parse(BigInt, text) == x
	number(text, x::Float32) = Float32(parse(Float64, uppercase(replace(text, 'D' => 'E')))) == x
	number(text, x::AbstractFloat) = parse(Float64, uppercase(replace(text, 'D' => 'E'))) == x
	try
		if value isa Complex
			m = match(r"^\(\s*(\S+?)\s*,\s*(\S+?)\s*\)$", text)
			!isnothing(m) && number(m[1], real(value)) && number(m[2], imag(value))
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
	format.fixd ? lpad(text, FIXEDINDEX) : " "^(format.vbeg-1) * text

"""
	parsenumber(real::AbstractString)

Determine the type of a number as a Float32, Float64, Int64, Int128, or BigInt. A floating-point
number is a Float32 only if the Float32 is exactly the Float64 of its text, so that no precision
is lost, e.g., 0.5 is a Float32, but 0.1 and 266.4 are a Float64. A number with a D exponent is a
Float64.
"""
function parsenumber(real::AbstractString)
	real = uppercase(real)
	if occursin('D', real)
		value = parse(Float64, replace(real, "D" => "e"))
	elseif occursin(r"[.E]", real)
		value = parse(Float64, replace(real, "E" => "e"))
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
