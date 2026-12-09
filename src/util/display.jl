####    The display formats of the fields of tables, TDISPn (Sects. 7.2.2 and 7.3.4 of the standard)

#  The display formats of Table 20, which include those of Table 16: Aw, Lw, Iw.m, Bw.m, Ow.m, Zw.m, Fw.d, Ew.dEe, ENw.d, ESw.d, Gw.dEe,
#  and Dw.dEe, in upper case
const TDISPFORM = r"^(A\d+|L\d+|[IBOZ]\d+(\.\d+)?|F\d+\.\d+|(E|EN|ES|G|D)\d+\.\d+(E\d+)?)$"

"""
    DisplayFormat(text)

The display format of a field of a table, the value of its `TDISPn` keyword: `Aw` for characters, `Lw` for logical values, `Iw.m`, `Bw.m`,
`Ow.m`, and `Zw.m` for integers, `Fw.d`, `Ew.dEe`, `Dw.dEe`, `ENw.d`, and `ESw.d` for real values, and `Gw.dEe` for any value (Sect. 7.3.4 of
the standard). `encode(format, value)` is the text of a value, and `encode.(format, values)` that of each value of a column or an array.
It is an `ArgumentError` if `text` is not a display format.
"""
struct DisplayFormat
    code::String
    width::Int
    #  The number of digits after the point (d), or the least number of digits of an integer (m)
    digits::Union{Int, Nothing}
    #  The number of digits of the exponent (e)
    exponent::Union{Int, Nothing}
end

function DisplayFormat(text::AbstractString)
    form = strip(text)
    occursin(TDISPFORM, form) || throw(ArgumentError("$(repr(text)) is not a display format of Table 20 (Sect. 7.3.4)."))
    parts = match(r"^([A-Z]+)(\d+)(?:\.(\d+))?(?:E(\d+))?$", form)
    number(part) = isnothing(part) ? nothing : parse(Int, part)
    DisplayFormat(parts[1], number(parts[2]), number(parts[3]), number(parts[4]))
end

Base.broadcastable(format::DisplayFormat) = Ref(format)

"""
    encode(format::DisplayFormat, value)

The text of a value of a field of a table in the display format `format` (Sect. 7.3.4 of the standard). The value is the physical value, which
is that of the data of the HDU. The text has the width of the format, and is asterisks if the value does not fit in it. An undefined value,
`missing`, is spaces, and a complex number is its parts in parentheses, each in the format. It is an `ArgumentError` if the format is not one
for the type of the value.
"""
encode(format::DisplayFormat, ::Missing) = " "^format.width

function encode(format::DisplayFormat, value::AbstractString)
    format.code in ("A", "G") || throw(wrongformat(format, value))
    lpad(first(value, format.width), format.width)
end

encode(format::DisplayFormat, value::AbstractChar) = encode(format, string(value))

#  A logical value, or a bit of a field of type X, which is also an integer
encode(format::DisplayFormat, value::Bool) =
    format.code in ("L", "G") ? fitwidth(value ? "T" : "F", format.width) : encode(format, UInt8(value))

encode(format::DisplayFormat, value::Complex) = "(" * encode(format, real(value)) * "," * encode(format, imag(value)) * ")"

function encode(format::DisplayFormat, value::Real)
    code = format.code
    code in ("A", "L") && throw(wrongformat(format, value))
    if code in ("I", "B", "O", "Z") || (code == "G" && value isa Integer)
        isinteger(value) || throw(wrongformat(format, value))
        return encodeinteger(format, value isa Integer ? value : Int64(value))
    end
    isfinite(value) || return fitwidth(string(Float64(value)), format.width)
    #  Integers that are shown as real values keep all of their digits
    number = value isa Integer ? BigFloat(value) : value
    code == "F" && return fitwidth(fixedtext(number, format.digits), format.width)
    code == "G" && return encodegeneral(format, number)
    encodeexponential(format, number)
end

wrongformat(format::DisplayFormat, value) = ArgumentError("The display format $(format.code)$(format.width) is not for the value " *
    "$(repr(value)) (Sect. 7.3.4).")

#  The text right-justified in the width, without the zero before the point if there is no room for it, or asterisks if it does not fit
function fitwidth(text::AbstractString, width::Integer)
    length(text) > width && (text = replace(text, r"^(-?)0\.(?=\d)" => s"\1."))
    length(text) > width ? "*"^width : lpad(text, width)
end

#  Iw.m, Bw.m, Ow.m, and Zw.m: at least m digits. Only the decimal format has a minus sign; the others show the bits of a negative value.
function encodeinteger(format::DisplayFormat, value::Integer)
    base = format.code == "B" ? 2 : format.code == "O" ? 8 : format.code == "Z" ? 16 : 10
    text = uppercase(string(base != 10 && value < 0 ? unsigned(value) : value; base))
    sign = startswith(text, '-') ? "-" : ""
    least = format.code == "G" ? 1 : something(format.digits, 1)
    digits = least == 0 && iszero(value) ? "" : lpad(chopprefix(text, "-"), least, '0')
    length(sign * digits) > format.width ? "*"^format.width : lpad(sign * digits, format.width)
end

fixedtext(value, digits::Integer) = Printf.format(Printf.Format("%#.$(digits)f"), value)

#  The first n significant digits of a number, which is rounded, and the power of 10 of the first of them
function leadingdigits(value, n::Integer)
    mantissa, power = split(Printf.format(Printf.Format("%.$(n - 1)e"), abs(value)), 'e')
    replace(mantissa, "." => ""), parse(Int, power)
end

#  Ew.dEe and Dw.dEe have a mantissa from 0.1 to 1, ESw.d from 1 to 10, and ENw.d from 1 to 1000 with an exponent that is a multiple of 3
function encodeexponential(format::DisplayFormat, value::Real)
    code, d = format.code, format.digits
    if code == "ES"
        digits, power = leadingdigits(value, d + 1)
        mantissa = digits[1:1] * "." * digits[2:end]
    elseif code == "EN"
        first_ = leadingdigits(value, 17)[2]
        power = first_ - mod(first_, 3)
        digits, rounded = leadingdigits(value, d + mod(first_, 3) + 1)
        before = iszero(value) ? 1 : rounded - power + 1
        before > 3 && ((power, before) = (power + 3, 1))
        digits = rpad(digits, before + d, '0')[1:before + d]
        mantissa = digits[1:before] * "." * digits[before + 1:end]
    else
        d == 0 && return "*"^format.width
        digits, power = leadingdigits(value, d)
        power = iszero(value) ? 0 : power + 1
        mantissa = "0." * digits
    end

    #  The exponent has e digits, or e + 1 digits without the letter
    e = something(format.exponent, 2)
    magnitude, sign = string(abs(power)), power < 0 ? "-" : "+"
    length(magnitude) > e + 1 && return "*"^format.width
    exponent = length(magnitude) > e ? sign * lpad(magnitude, e + 1, '0') :
        (code == "D" ? "D" : "E") * sign * lpad(magnitude, e, '0')
    fitwidth((signbit(value) ? "-" : "") * mantissa * exponent, format.width)
end

#  Gw.dEe of a real value is an F format with d significant digits, followed by e + 2 spaces, if the value is in its range, and Ew.dEe if not
function encodegeneral(format::DisplayFormat, value::Real)
    d, e = format.digits, something(format.exponent, 2)
    magnitude, half = abs(value), 1 - 0.5 * 10.0^-d
    (magnitude < 0.1 - 0.5 * 10.0^(-d - 1) || magnitude >= 10.0^d - 0.5) && return encodeexponential(format, value)
    k = something(findfirst(k -> magnitude < 10.0^k * half, 0:d), d + 1) - 1
    width = format.width - e - 2
    text = width < 1 ? "*" : fitwidth(fixedtext(value, d - k), width)
    startswith(text, '*') ? "*"^format.width : text * " "^(e + 2)
end
