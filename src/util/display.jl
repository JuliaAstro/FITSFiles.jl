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


####    Showing a table with the display formats of its fields

#  The most rows of a table that are shown, and the most elements of an array that is the value of a cell
const SHOWROWS = 10
const SHOWELEMENTS = 4

#  The columns of the data of a table, which are named arrays, or a list of records, and the number of its rows
shownames(data::NamedTuple) = collect(Symbol, keys(data))
shownames(data::AbstractVector{<:NamedTuple}) = isempty(data) ? Symbol[] : collect(Symbol, keys(first(data)))
shownrows(data::NamedTuple) = isempty(data) ? 0 : size(first(data), 1)
shownrows(data::AbstractVector{<:NamedTuple}) = length(data)

#  The value of a cell of a row of the table, which is an array for a field of an array
function showncell(data::NamedTuple, name::Symbol, row::Integer)
    column = data[name]
    ndims(column) == 1 ? column[row] : collect(selectdim(column, 1, row))
end
showncell(data::AbstractVector{<:NamedTuple}, name::Symbol, row::Integer) = data[row][name]

#  The text of a value in a display format, if it has a format that is for the value, and as Julia shows it if not. An undefined value is `missing`, and an
#  array is its first elements in brackets.
function displaytext(format::Union{DisplayFormat, Nothing}, value)
    ismissing(value) && return "missing"
    if value isa AbstractArray
        shown = [displaytext(format, element) for element in Iterators.take(value, SHOWELEMENTS)]
        return "[" * join(shown, " ") * (length(value) > SHOWELEMENTS ? " …" : "") * "]"
    end
    if !isnothing(format)
        try
            return strip(encode(format, value))
        catch err
            err isa ArgumentError || rethrow()
        end
    end
    string(value)
end

#  The display format of the field `j` of a table, which is its TDISPn, or nothing if the field does not have one, or it is not a display format, which
#  is read with a warning
function tabledisplay(cards, j::Integer)
    text = get(cards, "TDISP$j", nothing)
    text isa AbstractString || return nothing
    try
        DisplayFormat(text)
    catch err
        err isa ArgumentError || rethrow()
        nothing
    end
end

#  The data of a table that are shown, which are the mapped data if they are not read, so that only the rows that are shown are read from the file
function showndata(hdu::HDU)
    data = getfield(hdu, :data)
    if data isa LazyArray && isnothing(data.cache[]) && mappable(typeofhdu(hdu), data.keywds)
        return mapdata(hdu)
    end
    hdu.data
end

"""
    showtable(io, hdu)

Show the first rows of the table of the header-data unit `hdu`, a Table, Bintable, or ZTable, under its summary, with the name and the unit (`TUNITn`) of each field,
and its values in its display format (`TDISPn`, Sects. 7.2.2 and 7.3.4 of the standard) if it has one, or as Julia shows them if it does not. The values of a field
of an array are its first elements in brackets, and an undefined value is `missing`. Only the first rows are read from a file whose data are not read, and the fields that do not fit in the
width of the display are left out.
"""
function showtable(io::IO, hdu::HDU)
    data = showndata(hdu)
    ismissing(data) && return
    names, N = shownames(data), shownrows(data)
    isempty(names) && return
    cards = getfield(hdu, :cards)
    rows = min(N, SHOWROWS)
    units = [string(get(cards, "TUNIT$j", "")) for j in eachindex(names)]
    columns = map(eachindex(names)) do j
        format = tabledisplay(cards, j)
        texts = [displaytext(format, showncell(data, names[j], row)) for row in 1:rows]
        header = string(names[j])
        width = maximum(length, [header, units[j], texts...])
        (header, units[j], texts, width)
    end
    #  The fields that fit in the width of the display
    indent, width, shown = 6, last(displaysize(io)), 0
    used = indent
    for column in columns
        used += column[4] + 2
        used > width && shown > 0 && break
        shown += 1
    end
    lines = [[column[1] for column in columns[1:shown]], [column[2] for column in columns[1:shown]],
        [[column[3][row] for column in columns[1:shown]] for row in 1:rows]...]
    all(isempty, units) && deleteat!(lines, 2)
    for line in lines
        print(io, "\n", " "^indent, rstrip(join([lpad(text, columns[j][4]) for (j, text) in enumerate(line)], "  ")))
    end
    N > rows && print(io, "\n", " "^indent, "… $(N - rows) more row", N - rows == 1 ? "" : "s")
    shown < length(columns) && print(io, "\n", " "^indent, "… $(length(columns) - shown) more field", length(columns) - shown == 1 ? "" : "s")
    nothing
end
