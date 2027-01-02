####    Bintable HDU functions

"""
	Bintable header-data unit (HDU)

A Bintable HDU consists of a vector of cards and optionally a 2-dimensional
array of binary data structured as a vector of records.

A field of single precision (`E` or `C`) that has a TZEROn that is not 0 is read as `Float64` (or `ComplexF64`), since the sum of a large
TZEROn and a small stored value is not a `Float32`. The column is a `FITSFiles.ScaledArray` that keeps the type of the stored values, so an HDU
that is made from it has the format of the field.
"""
struct Bintable <: AbstractHDU end
layout(::Type{Bintable}) = :bintable

#  The data of a Bintable HDU are tuples, or named tuples, of the fields
fromdata(::Type{Bintable}, data) = data isa Union{Tuple, NamedTuple} || isrecords(data)
frommandatory(::Type{Bintable}, mankeys) = isequal(xtensionvalue(mankeys), "BINTABLE")
registerhdu!(Bintable)
columnar(::Type{Bintable}) = Bintable

#  The maximum number of fields of the table (Sect. 7.3.1)
const MAXBINTABLEFIELDS = 999

#  The mandatory and reserved keywords of the HDU (see `getreservedkeys`)
union!(MANDATORYKEYS, ["XTENSION", "PCOUNT", "GCOUNT", "THEAP", "TFIELDS", "TFORM"])
union!(RESERVEDKEYS, ["INHERIT", "TFIELDS", "TFORM", "TSCAL", "TZERO", "TNULL", "TTYPE", "TUNIT", "TDISP", "TDIM",
    "TDMAX", "TDMIN", "TLMAX", "TLMIN"])

#  A table that is written from memory may have other bytes than those that it was read from, e.g., of a logical that is not T, F, or 0
buffered(::Type{Bintable}) = true
places(::Type{Bintable}) = TABLEPLACES
tabless(::Type{Bintable}) = TABLETABS
capitalized(::Type{Bintable}) = ("TFORM",)
crashing(::Type{Bintable}) = CRASHTABS
untabbed(::Type{Bintable}) = ("TFORMn",)
arrayed(::Type{Bintable}) = false

#  The fill after the data (see `verifyfill`)
fillrule(::Type{Bintable}) = (0x00, "zeros", "Sect. 7.3.3")

const BINARYFMT = Regex(
    "(?<r>\\d*)(?<p>[PQ]?)(?<t>[LXBIJKAEDCM])\\(?(?<a>\\w*)\\)?")

const BINARYTYPE = Dict(
    #  character to type
    "L" => Bool, "X" => BitVector, "B" => UInt8, "I" => Int16, "J" => Int32,
    "K" => Int64, "A" => String, "E" => Float32, "D" => Float64,
    "C" => ComplexF32, "M" => ComplexF64,
    #  type to character
    Bool => "L", BitVector => "X", UInt8 => "B", Int16 => "I", Int32 => "J",
    Int64 => "K", String => "A", Float32 => "E", Float64 => "D",
    ComplexF32 => "C", ComplexF64 => "M")

const POINTERTYPE = Dict("P" => Int32, "Q" => Int64, Int32 => "P", Int64 => "Q")

"""
    BinaryField(name, pntr, type, slice, leng, supp, unit, disp, dims,
        zero, scale, null, dmin, dmax, lmin, lmax)

Binary array element descriptor
"""
struct BinaryField <: AbstractField
    "The name of the field"
    name::String
    "The type of variable array pointer "
    pntr::Union{Type, Nothing}
    "The tye of the field"
    type::Type
    "The slice of the field from start of record"
    slice::UnitRange{Int}
    "The number of elements in the field"
    leng::Int
    "The supplmental information of the field"
    supp::String
    #  optional fields
    "The unit of the field"
    unit::String
    "The display format of the field"
    disp::String
    "The dimension of the field"
    dims::Union{Tuple{Vararg{Int}}, Nothing}
    "The offset of the field"
    zero::Union{AbstractFloat, Nothing}
    "The scale of the field"
    scale::Union{AbstractFloat, Nothing}
    "The missing value of the field"
    null::Union{Int, Nothing}
    "The minimum raw value of the field"
    dmin::Union{AbstractFloat, Nothing}
    "The maximum raw value of the field"
    dmax::Union{AbstractFloat, Nothing}
    "The minimum physical value of the field"
    lmin::Union{AbstractFloat, Nothing}
    "The maximum physical value of the field"
    lmax::Union{AbstractFloat, Nothing}
end

"""
    parsedims(value, j)

Return the dimensions of the TDIM`j` keyword as a tuple of integers, or `nothing` if there is no
keyword. The value is a character string of the form `(l,m,n...)` (Sect. 7.3.2 of the standard), where
`l`, `m`, `n`, ... are the dimensions, and a single dimension, `(l)`, is the tuple `(l,)`. A value that is
not of this form is not read: it gives a warning and `nothing`, and the keyword stays in the header
unchanged.
"""
function parsedims(value::Union{AbstractString, Nothing}, j::Integer)
    isnothing(value) && return nothing
    dims = tdimshape(value)
    isnothing(dims) && @problem "TDIM$j is not of the form (l,m,n...), so it is ignored: $(repr(value))"
    dims
end

#  The dimensions of a value of the form `(l,m,n...)`, or nothing if it is not of this form (see `parsedims`)
function tdimshape(value::AbstractString)
    m = match(r"^\s*\(\s*(\d+(?:\s*,\s*\d+)*)\s*\)\s*$", value)
    isnothing(m) ? nothing : Tuple(parse.(Int, split(m[1], ",")))
end
parsedims(value, j::Integer) = (@problem "TDIM$j is not a string, so it is ignored: $(repr(value))"; nothing)

function Base.read(io::IO, ::Type{Bintable}, format::DataFormat,
    fields::Vector{BinaryField}; record::Bool = false, kwds...)

    begpos = position(io)
    M, N, P = format.shape[1], format.shape[2], format.param
    #  The table and the heap have the bytes that the header says, which are checked before the data are allocated
    nbytes = M*N + P
    nbytes > unreadbytes(io) && throw(ArgumentError("The data of the HDU is $nbytes bytes, as its header says, but the file has " *
        "only $(unreadbytes(io)) of them."))
    #  Read data array
    if record
        #  The records are the cells of the columns
        columns = readcolumns(io, format, fields, begpos; kwds...)
        get(kwds, :scale, true) && foreach((field, column) -> verifylimits(field, column, "Sect. 7.3.2"), fields, columns)
        data = makerecords(Tuple(Symbol(field.name) for field in fields), map(cellsof, columns), N)
        #  The records that have fields of scaled floating-point values are written as the stored values
        scales = Dict{Symbol, Tuple{Any, Any}}(Symbol(field.name) => (field.scale, field.zero)
            for field in fields if get(kwds, :scale, true) && physicalfloat(field) && isnothing(field.pntr))
        stored = Dict{Symbol, Type}(Symbol(field.name) => field.type for field in fields if haskey(scales, Symbol(field.name)))
        isempty(scales) || (data = ScaledTable(data, scales, stored))
    else
        columns = readcolumns(io, format, fields, begpos; kwds...)
        get(kwds, :scale, true) && foreach((field, column) -> verifylimits(field, column, "Sect. 7.3.2"), fields, columns)
        data = (; [Symbol(field.name) => column for (field, column) in zip(fields, columns)]...)
    end
    #  The heap is not read, since the arrays of the fields are read from it, so the stream is at the end of the table and the heap, which
    #  have the bytes that the header says (Sect. 7.3.5)
    seek(io, begpos + M*N + P)

    ####    Get WCS keywords
    data
end

#  The cells of the rows of the column of a field, which has the values of a row in its second and later dimensions if it has two or more.
#  The cells of a field that has no elements are empty, e.g., an empty string or array, which have its type
cellsof(column::AbstractVector) = column
cellsof(column::AbstractArray{T, M}) where {T, M} = Array{T, M-1}[cellof(column, j) for j in axes(column, 1)]

#  The cell in row `j` of a column, which is an element of a vector, or the array of the other dimensions of an array
cellof(column::AbstractArray, j::Integer) = ndims(column) >= 2 ? copy(selectdim(column, 1, j)) : column[j]

#  The value of a field in row `j` of the data, which is a vector of records or a named tuple of columns,
#  where a column of two or more dimensions has the values of a row in its second and later dimensions.
getcell(::Type{Bintable}, data::AbstractArray, field, j::Integer) = data[j][Symbol(field.name)]
function getcell(::Type{Bintable}, data::NamedTuple, field, j::Integer)
    cellof(data[Symbol(field.name)], j)
end

#  An array is written as a vector, and any other value as it is.
flatten(value) = value isa AbstractArray ? reshape(value, :) : value

function Base.write(io::IO, ::Type{Bintable}, data::Union{AbstractArray, NamedTuple},
    format::DataFormat, fields::Vector{BinaryField}; kwds...)

    #  Write data array, whose variable-length arrays are written to the heap, which follows the gap that THEAP leaves, and the
    #  descriptors of the arrays, which are the number of elements and the offset in the heap, to the table (Sect. 7.3.5)
    M, N = format.shape[1], format.shape[2]
    if N > 0
        heap = IOBuffer()
        check = get(kwds, :check, true)
        #  The columns of numbers of the type of their field, which are the stored values, are written as they are, a column at a time (see `fastcolumn`),
        #  and the other fields a cell at a time. The rows are made in blocks of a few megabytes, and the bytes of a row that no field has are zeros.
        fast = [fastcolumn(data, field, N) for field in fields]
        foreach((field, column) -> isnothing(column) && checkcolumn(data, field, N; check), fields, fast)
        cell = IOBuffer()
        #  (rows of no bytes, whose fields have no elements, are all made at once)
        rows = M == 0 ? N : max(1, ROWBLOCKBYTES ÷ M)
        for top in 1:rows:N
            bottom = min(top + rows - 1, N)
            table = zeros(UInt8, M, bottom - top + 1)
            for (field, column) in zip(fields, fast)
                if !isnothing(column)
                    isnothing(field.pntr) ? storecolumn!(table, field, column, top:bottom) :
                        storecolumn!(table, heap, field.pntr, first(field.slice), column, top:bottom)
                    continue
                end
                for j = top:bottom
                    value = getcell(Bintable, data, field, j)
                    if isnothing(field.pntr)
                        #  The scale and the zero are those of the column, or of the array of the cell
                        physical = value isa ScaledArray ? (value.scale, value.zero) : physicalscale(data, field)
                        write(cell, field, flatten(value); physical, kwds...)
                    elseif field.leng > 0
                        writearray(cell, heap, field, value; check)
                    end
                    bytes = take!(cell)
                    length(bytes) == length(field.slice) || throw(ArgumentError("Field $(field.name) has $(length(bytes)) bytes in row $j, but " *
                        "its TFORMn has $(length(field.slice)) (Sect. 7.3.1)."))
                    copyto!(table, (j - top) * M + first(field.slice), bytes, 1, length(bytes))
                end
            end
            write(io, table)
        end
        bytes = take!(heap)
        gap = max(format.heap - M*N, 0)
        write(io, zeros(UInt8, gap), bytes, zeros(UInt8, format.param - gap - length(bytes)))
        #  Pad last block with zeros
        padblock(io, format)
    elseif format.param > 0
        #  A table that has no rows has no arrays, so its heap, and the gap before it, are zeros
        write(io, zeros(UInt8, format.param))
        padblock(io, format)
    end
end

#  The number of bytes of the rows that are made at a time when the table is written
const ROWBLOCKBYTES = 2^22

#  The column of the data of a field whose values are written as they are, which are numbers of the type of the field, with no undefined values, and
#  the scale of 1 and the zero of 0, so that they are the stored values, in an array of the rows of the data, or of the variable-length arrays of the rows,
#  which are vectors of the type of the field, or nothing if the cells of the field are written one by one. The elements of a row of an array are the
#  values of the other dimensions of the column, and are all the elements of the field.
function fastcolumn(data, field::BinaryField, N::Integer)
    data isa NamedTuple && field.type <: Union{UInt8, Int16, Int32, Int64, Float32, Float64} && field.leng > 0 &&
        field.scale == 1 && field.zero == 0 || return nothing
    column = get(data, Symbol(field.name), nothing)
    #  (a descriptor is two integers of the type of the pointer)
    isnothing(field.pntr) || return column isa AbstractVector{Vector{field.type}} && length(column) == N &&
        length(field.slice) == 2 * sizeof(field.pntr) ? column : nothing
    column isa AbstractArray && !(column isa ScaledArray) && eltype(column) === field.type && ndims(column) >= 1 && size(column, 1) == N &&
        length(column) == N * field.leng ? column : nothing
end

#  Put the big-endian bytes of the values of the rows `rows` of the column in the bytes of the field in the rows of the table, which has a column of bytes
#  for each row
function storecolumn!(table::Matrix{UInt8}, field::BinaryField, column::AbstractArray, rows::UnitRange{<:Integer})
    width = sizeof(field.type)
    #  (the elements of a column that is a vector are a view that is reshaped, since reshaping the vector itself would share its data on Julia 1.10, which
    #  would stop it being resized)
    cells = ndims(column) == 1 ? reshape(view(column, rows), :, 1) : view(reshape(column, size(column, 1), :), rows, :)
    values = hton.(cells)
    bytes = width == 1 ? reshape(values, 1, size(values)...) : reinterpret(reshape, UInt8, values)
    offset = first(field.slice) - 1
    for k in axes(values, 2), j in axes(values, 1), b = 1:width
        table[offset + (k - 1) * width + b, j] = bytes[b, j, k]
    end
end

#  Put the variable-length arrays of the rows `rows` of the column in the heap, and their descriptors, which are two integers of the type `P`, in the bytes of
#  the field, which begin at `start`, in the rows of the table. An array of no elements has no storage, and its offset is 0 (Sect. 7.3.5).
function storecolumn!(table::Matrix{UInt8}, heap::IOBuffer, ::Type{P}, start::Integer, column::AbstractVector{Vector{T}}, rows::UnitRange{<:Integer}) where {P <: Integer, T}
    #  (the elements of more than a byte are swapped in one array for all the rows)
    swapped = T[]
    for (j, row) in enumerate(rows)
        values = column[row]
        n = length(values)
        storebytes!(table, start, j, P(n))
        storebytes!(table, start + sizeof(P), j, P(n == 0 ? 0 : position(heap)))
        n == 0 && continue
        write(heap, sizeof(T) == 1 ? values : (resize!(swapped, n) .= hton.(values)))
    end
end

#  Put the big-endian bytes of an integer in the row `j` of the table from the byte `start`
function storebytes!(table::Matrix{UInt8}, start::Integer, j::Integer, value::Integer)
    for b in 1:sizeof(value)
        table[start + b - 1, j] = (value >> (8 * (sizeof(value) - b))) % UInt8
    end
end

#  A table that has no data has no data blocks
Base.write(io::IO, ::Type{Bintable}, data::Missing, format::DataFormat, fields::Vector{BinaryField}; kwds...) = nothing

#  Write the descriptor of the variable-length array `cell` to the table `io`, and its elements to the heap `heap`. An array of no
#  elements has no storage, and its offset is 0 (Sect. 7.3.5).
function writearray(io::IO, heap::IOBuffer, field::BinaryField, cell; check::Bool = true)
    type = field.type
    #  An array that is missing has no elements, since the standard has no undefined array, and is read as an array of no elements
    ismissing(cell) && (cell = emptyarray(type))
    #  The characters of a string are the bytes of the array, and the bits of a bit array are the bits of its bytes, whose number is the
    #  length of the array, and the bits after the end of the array are zeros
    if type <: Union{AbstractString, BitVector}
        n = type <: AbstractString ? ncodeunits(cell) : length(cell)
        write(io, hton(field.pntr(n)), hton(field.pntr(n == 0 ? 0 : position(heap))))
        n == 0 && return
        type <: AbstractString ? write(heap, codeunits(checkascii(cell; check))) : write(heap, encode(BitVector, cell))
        return
    end
    values = cell isa AbstractArray ? reshape(cell, :) : [cell]
    values = storedcell(field, values; check, physical = cell isa ScaledArray ? (cell.scale, cell.zero) : nothing)
    hasmissing(values) && checknull(field)
    n = length(values)
    write(io, hton(field.pntr(n)), hton(field.pntr(n == 0 ? 0 : position(heap))))
    n == 0 && return
    if type <: Bool
        write(heap, encode.(Bool, values))
    else
        write(heap, hton.(unsetmissing(values, field.null, type)))
    end
end

#  The data have the rows of the header, and the bytes of the variable-length arrays of the rows of the data fit in the heap of the header, whose PCOUNT bytes follow the table
#  and the gap that THEAP leaves, so the header that is written before the data is right
function verifydata(::Type{Bintable}, data::Union{NamedTuple, AbstractVector{<:NamedTuple}}, format::DataFormat,
    fields::Vector{BinaryField})

    M, N = format.shape[1], format.shape[2]
    #  The data have the NAXIS2 rows of the header, so that no row of a column that is resized is left out
    rows = data isa NamedTuple ? [size(column, 1) for column in data if column isa AbstractArray] : [length(data)]
    all(==(N), rows) || throw(ArgumentError("The data have $(join(unique(rows), " and ")) rows, but the table has NAXIS2 = $N " *
        "(Sect. 7.3.1). Make an HDU of the data to change the number of rows."))
    for (k, field) in enumerate(fields)
        (isnothing(field.dmin) && isnothing(field.dmax)) || verifylimits(field, physicalcolumn(data, field, k), "Sect. 7.3.2")
    end
    variable = [field for field in fields if !isnothing(field.pntr)]
    isempty(variable) && return
    #  The largest number of elements of the arrays of a field is at most the emax of its TFORMn, which is guaranteed to be the
    #  largest (Sect. 7.3.5)
    for field in variable
        #  The repeat count 0 is an empty field of zero bytes, which has no descriptor and no array (Sect. 7.3.3.1)
        field.leng == 0 && any(>(0), arraycounts(field, data, N)) && throw(ArgumentError(
            "Field $(field.name) has the repeat count 0 in its TFORMn, which is an empty field of zero bytes, but its data have " *
            "elements (Sect. 7.3.3.1)."))
    end
    #  A 32-bit descriptor (P) has the number of elements and the offset of an array in the heap that are 32-bit integers, which the arrays are written in
    #  the order of the rows and then the fields, so their offsets are the bytes before them (Sect. 7.3.5)
    offset = 0
    counts, bits = [arraycounts(field, data, N) for field in variable], map(elementbits, variable)
    for j = 1:N, (i, field) in enumerate(variable)
        n = counts[i][j]
        field.pntr == Int32 && (offset > typemax(Int32) || n > typemax(Int32)) && throw(ArgumentError("The array of row $j of field " *
            "$(field.name) is at the offset $offset in the heap and has $n elements, which a 32-bit array descriptor (P) cannot address " *
            "(Sect. 7.3.5). Use the 64-bit descriptor, Q, with the keyword variable or in TFORM$(findfirst(==(field), fields))."))
        offset += arraybytes(bits[i], n)
    end
    needed = offset
    available = format.param - max(format.heap - M*N, 0)
    needed > available && throw(ArgumentError("The variable-length arrays of the data have $needed bytes, but PCOUNT " *
        "$(format.param) and THEAP $(format.heap) leave $available bytes for the heap (Sect. 7.3.5)."))
end

#  The numbers of elements of the arrays of a variable-length field in the rows of the data, which are the characters of a string. An array that is
#  missing is an array of no elements (Sect. 7.3.5). Those of data that are columns are counted a column at a time.
arraycounts(field::BinaryField, data, N::Integer) = arraycounts(elementcount(field), (getcell(Bintable, data, field, j) for j = 1:N))
arraycounts(field::BinaryField, data::NamedTuple, N::Integer) = arraycounts(elementcount(field), data[Symbol(field.name)], N)
arraycounts(count::F, column, N::Integer) where F = arraycounts(count, (cellof(column, j) for j = 1:N))
arraycounts(count::F, cells) where F = Int[ismissing(cell) ? 0 : count(cell) for cell in cells]
elementcount(field::BinaryField) = field.type <: AbstractString ? ncodeunits : length

#  The largest number of elements of the arrays of a variable-length field in the rows of the data
longestarray(field::BinaryField, data, N::Integer) = maximum(arraycounts(field, data, N); init = 0)

#  The largest number of elements of an array of a variable-length field that its TFORMn says (emax) is at least that of the arrays (Sect. 7.3.5), so the
#  header that is written has the TFORMn of the arrays that are written, whose emax is the largest of them if the one of the header is less, with a warning,
#  as the header is made from the data when it is made (see `keywordcards!`)
function correctcards!(::Type{Bintable}, cards::Cards, data, format::DataFormat, fields::Vector{BinaryField})
    copied = false
    for (j, field) in enumerate(fields)
        isnothing(field.pntr) && continue
        emax = tryparse(Int, field.supp)
        isnothing(emax) && continue
        longest = longestarray(field, data, format.shape[2])
        longest > emax || continue
        copied || (cards = copy(cards); copied = true)
        form = replace(cards["TFORM$j"], r"\(.*?\)" => "($longest)")
        @warn "TFORM$j set to $(repr(form)), since the longest array of field $(field.name) has $longest elements, more than the largest number " *
            "of elements, $emax, that its TFORM says (Sect. 7.3.5)."
        cards["TFORM$j"] = form
    end
    cards
end

#  The keywords of a binary table (Sect. 7.3)
const BINTABLETYPES = merge(COMMONTYPES, FIELDTYPES, Dict{String, Tuple}("THEAP" => (Integer => AsHeap(),), "TNULLn" => INTEGER, "INHERIT" => LOGICAL,
    "ZIMAGE" => LOGICAL, "ZTABLE" => LOGICAL,
    #  the directives of the compression of the table (Sect. 10.3.3)
    "FZTILELN" => (Integer => Used(),), "FZALGOR" => TEXT, "FZALGn" => TEXT))
keywords(::Type{Bintable}) = BINTABLETYPES

verifytime(::Type{Bintable}, cards) = verifytime(cards; table = true)

function verify!(standard::Standard, ::Type{Bintable}, cards::Cards, mankeys::AbstractDict, reskeys::AbstractDict)
    #  A header that is being created does not have the keywords yet, and is arranged when it is created.
    created = !haskey(mankeys, "XTENSION")
    cards = invoke(verify!, Tuple{Standard, Type{<:AbstractHDU}, Cards, AbstractDict, AbstractDict}, standard, Bintable, cards,
        mankeys, reskeys)
    verifyrows(Bintable, mankeys)
    verifysize(Bintable, mankeys)
    #  PCOUNT is the number of bytes of the heap and the gap, and there is a single table (Sect. 7.3.1)
    verifyvalue(mankeys, "PCOUNT", 0:typemax(Int), "non-negative")
    settle!(mankeys, "GCOUNT", 1, "the integer 1")
    verifyfields!(Bintable, cards, mankeys)
    verifyheap!(cards, mankeys)
    created && return cards
    verifykeys(Bintable, cards, mankeys, reskeys)
end

#  (the header of a compressed image has the keywords of the image)
verifyunused(::Type{Bintable}, cards::Cards) = get(cards, "ZIMAGE", false) === true ? nothing : verifyarraykeys(cards, "BINTABLE")

verifycards!(::Type{Bintable}, cards::Cards, mankeys::AbstractDict, reskeys::AbstractDict, format::DataFormat) =
    verifycommon(Bintable, cards, mankeys, reskeys)

mandatory(::Type{Bintable}, mankeys::AbstractDict) = (header = "a BINTABLE extension", section = "Sect. 7.3.1", order = "Sects. 4.4.1.2 and 7.3.1",
    ordered = ("XTENSION", "BITPIX", "NAXIS", "NAXIS1", "NAXIS2", "PCOUNT" => 0, "GCOUNT" => 1, "TFIELDS" => (0 => "the table has no fields")), others = ("TFORMn",), sequence = ())

#  The keywords that are not in a BINTABLE extension, and the keywords of the fields (Sects. 7.3.1 and 7.3.2)
function verifykeys(::Type{Bintable}, cards::Cards, mankeys::AbstractDict, reskeys::AbstractDict)
    #  The keywords of the primary header, and of the physical blocks, are not in an extension (Sects. 4.4.1.1, 4.4.2.1, and 7.3.2)
    haskey(mankeys, "SIMPLE") && @problem "SIMPLE must not appear in an extension header (Sect. 4.4.1.1). It is read as it is."
    for key in ("EXTEND", "BLOCKED")
        haskey(reskeys, key) && @problem "$key must not appear in a BINTABLE extension header (Sects. 4.4.2.1 and 7.3.2). " *
            "It is read as it is."
    end
    verifyfieldkeys(Bintable, mankeys, reskeys)
    cards
end

function verify!(::Type{Bintable}, cards::Cards, format::DataFormat,
    mankeys::AbstractDict)

    verifyshape!(cards, mankeys, format)
    #  A NAXIS2 that the cards give without NAXIS and NAXIS1, by which `verifyshape!` goes, is the number of rows of the data too
    if !haskey(mankeys, "NAXIS") && !haskey(mankeys, "NAXIS1") && haskey(cards, "NAXIS2") && cards["NAXIS2"] != format.shape[2]
        @warn "NAXIS2 set to $(format.shape[2])"
        cards["NAXIS2"] = format.shape[2]
    end
    verifycounts!(cards, mankeys, format)
end

"""
	Base.size(hdu::HDU{Bintable})

The size of the two-dimensional byte array of the main table of a binary table extension, which is the number of bytes in a row and the number
of rows, the NAXIS1 and the NAXIS2 of its header (Sect. 7.3.3 of the standard), so that the size of an HDU whose data are not read yet (see
[`fits`](@ref)) is known without reading them. The number of rows is also the number of values of each column of the data, and TFIELDS is the
number of columns. A header that does not have them has none, `(0, 0)`.
"""
Base.size(hdu::HDU{Bintable}) = (keyvalue(getfield(hdu, :cards), "NAXIS1", 0), keyvalue(getfield(hdu, :cards), "NAXIS2", 0))

function DataFormat(::Type{Bintable}, data::Missing, mankeys::Dict{S, V}) where
    {S <: AbstractString, V <: ValueType}

    #  Mandatory keys determines HDU type.
    type  = BITS2TYPE[get(mankeys, "BITPIX", 8)]
    shape = datasize(mankeys, 1)
    param = get(mankeys, "PCOUNT", 0)
    group = get(mankeys, "GCOUNT", 1)
    leng  = get(mankeys, "NAXIS", 0) > 0 ? group * (param + prod(shape)) : 0
    #  (a THEAP that is not an integer is not used if there is no heap, and is an error if there is)
    heap  = get(mankeys, "THEAP", nothing)
    heap isa Integer && !isint(heap) && param > 0 && throw(ArgumentError("THEAP, $heap, is past the data."))
    DataFormat(type, leng, shape, param, group, isint(heap) ? heap : sizeof(type)*prod(shape))
end

function FieldFormat(::Type{Bintable}, mankeys::DataFormat, reskeys::Dict{S, V},
    data::Missing; record::Bool = false, kwds...) where
    {S <: AbstractString, V <: ValueType}

    #   Add support TTYPEn and TUNITn in data arrays
    N = get(reskeys, "TFIELDS", 0)
    k, fields, names = 0, Vector{BinaryField}(undef, N), Set{String}()
    for j = 1:N
        name  = uniquename(stringkey(reskeys, "TTYPE$j", record ? "field$j" : "column$j"), record ? "field$j" : "column$j", names)
        form  = match(BINARYFMT, reskeys["TFORM$j"])
        pntr  = !isempty(form[:p]) ? POINTERTYPE[form[:p]] : nothing
        type  = BINARYTYPE[form[:t]]
        leng  = !isempty(form[:r]) ? Base.parse(Int64, form[:r]) : 1
        if !isnothing(pntr)
            if !(leng in [0, 1])
                @problem "TFORM$j has the repeat count $leng, but the only permitted repeat counts of an array descriptor are 0 and 1 " *
                    "(Sect. 7.3.3.1). It is read as 1."
                leng = 1
            end
            byts = leng*2*sizeof(pntr)
        elseif type <: BitVector
            byts = sizeofbitvector(leng)
        elseif type <: AbstractString
            byts = leng
        else
            byts = leng*sizeof(type)
        end
        supp  = form[:a]
        unit_ = stringkey(reskeys, "TUNIT$j", "")
        disp  = stringkey(reskeys, "TDISP$j", "")
        dims  = parsedims(get(reskeys, "TDIM$j", nothing), j)
        #  (without TDIMn, cfitsio takes rAw for strings of w characters)
        isnothing(dims) && isnothing(pntr) && type <: AbstractString && accepting(governing()) && (dims = substrings(supp, leng))
        zero_ = offsetzero(type, scalekey(reskeys, "TZERO$j", type, 0.0f0))
        scale = scalekey(reskeys, "TSCAL$j", type, 1.0f0)
        null  = nullkey(reskeys, "TNULL$j", type)
        dmin  = limitkey(reskeys, "TDMIN$j")
        dmax  = limitkey(reskeys, "TDMAX$j")
        lmin  = limitkey(reskeys, "TLMIN$j")
        lmax  = limitkey(reskeys, "TLMAX$j")

        fields[j] = BinaryField(name, pntr, type, k+1:k+byts, leng, supp,
            unit_, disp, dims, zero_, scale, null, dmin, dmax, lmin, lmax)
        k += byts
    end
    fields
end

#  The dimensions of the strings of a field whose TFORMn is rAw, which are r÷w strings of w characters, or nothing
function substrings(supp::AbstractString, leng::Integer)
    width = tryparse(Int, supp)
    isnothing(width) || !(0 < width < leng) ? nothing : (width, div(leng, width))
end

#  The name of a field, which is the default if the name is empty, and which no other field has, since the columns of the data are named by
#  the fields, and the columns of two fields that have the same name would be one. The position of the field follows the name of the
#  field that is a repeat of another.
function uniquename(name::AbstractString, default::AbstractString, names::Set{String})
    name = isempty(name) ? default : String(name)
    unique = name
    while unique in names
        unique = unique == name ? "$(name)_$(length(names) + 1)" : unique * "_"
    end
    push!(names, unique)
    unique
end

#  The string of a keyword of a field without the spaces at its end, or the default if the header does not have it or it is not a string
stringkey(reskeys::AbstractDict, key::AbstractString, default::AbstractString) =
    get(reskeys, key, default) isa AbstractString ? rstrip(get(reskeys, key, default)) : default

#  The scale or the zero of a field, which the header has or the default is, and nothing for the fields of type A, L, and X, which do not have
#  them (Sect. 7.3.2)
scalekey(reskeys::AbstractDict, key::AbstractString, type::Type, default) =
    type <: Union{Bool, BitVector, AbstractString} ? nothing : leastfloat(get(reskeys, key, default))

#  A limit of the values of a field, or nothing if the header has none, or one that is not a number, which is not used
limitkey(reskeys::AbstractDict, key::AbstractString) = limit(get(reskeys, key, nothing))
limit(value::Real) = value
limit(value::AbstractString) = quotednumber(value)
limit(value) = nothing

#  The integer of a field that stands for an undefined value, which only the fields of type B, I, J, and K have (Sect. 7.3.2)
function nullkey(reskeys::AbstractDict, key::AbstractString, type::Type)
    null = get(reskeys, key, nothing)
    type <: Union{UInt8, Int16, Int32, Int64} && isint(null) ? null : nothing
end

function DataFormat(::Type{Bintable}, data::AbstractArray,
    mankeys::Dict{S, V}) where {S <: AbstractString, V <: ValueType}

    heapformat(data, length(data), mankeys)
end

#  The keywords of the fields that scale their values (TSCALn and TZEROn) are reserved keywords, which say the types of the stored values of data that are made into a table
DataFormat(::Type{Bintable}, data, mankeys::AbstractDict, reskeys::AbstractDict) = DataFormat(Bintable, data, merge(Dict{String, ValueType}(reskeys), mankeys))

function FieldFormat(::Type{Bintable}, mankey::DataFormat, reskeys::Dict{S, V},
    data::AbstractArray; kwds...) where {S <: AbstractString, V <: ValueType}

    #   Add support TTYPEn and TUNITn in data arrays
    recordnames = datanames(data)
    named = isempty(data) ? eltype(data) <: NamedTuple : first(data) isa NamedTuple
    N = length(recordnames)
    k, fields, names = 0, Vector{BinaryField}(undef, N), Set{String}()
    columns = columnsof(data)
    for j = 1:N
        name = named ? rstrip(String(recordnames[j])) : uniquename(stringkey(reskeys, "TTYPE$j", "column$j"), "column$j", names)
        type, leng, byts, pntr, supp, _, shape = columndescriptor(columns[j], reskeys, j)
        type, offset = rawtype(type), offsetof(type)
        # unit_ = unit(data[1][j]) != NoUnits ? unit(data[1][j]) :
        #     get(reskeys, "TUNIT$j", "")
        unit_ = stringkey(reskeys, "TUNIT$j", "")
        disp  = stringkey(reskeys, "TDISP$j", "")
        dims  = parsedims(get(reskeys, "TDIM$j", nothing), j)
        dims  = isnothing(dims) ? shape : dims
        zero_ = offsetzero(type, scalekey(reskeys, "TZERO$j", type, offset))
        scale = scalekey(reskeys, "TSCAL$j", type, 1.0f0)
        null  = nullkey(reskeys, "TNULL$j", type)
        dmin  = limitkey(reskeys, "TDMIN$j")
        dmax  = limitkey(reskeys, "TDMAX$j")
        lmin  = limitkey(reskeys, "TLMIN$j")
        lmax  = limitkey(reskeys, "TLMAX$j")

        fields[j] = BinaryField(name, pntr, type, k+1:k+byts, leng, supp,
            unit_, disp, dims, zero_, scale, null, dmin, dmax, lmin, lmax)
        k += byts
    end
    fields
end

function DataFormat(::Type{Bintable}, data::U, mankeys::Dict{S, V}) where
    {U <: Union{Tuple, NamedTuple}, S <: AbstractString, V <: ValueType}

    #  Data that have no fields have no rows, as a table that has no fields has no data (Sect. 7.3.1)
    isempty(data) && return DataFormat(Bintable, missing, mankeys)
    checkrows(data)
    heapformat(data, size(data[1], 1), mankeys)
end

#  The columns of data have the same number of rows, which is NAXIS2, since every field has an entry in every row (Sects. 7.3.1 and 7.3.3.1)
function checkrows(data::Union{Tuple, NamedTuple})
    rows = [size(column, 1) for column in columnsof(data)]
    all(==(first(rows)), rows) || throw(ArgumentError("The columns of the data have different numbers of rows, but every field of a binary " *
        "table has an entry in each of the NAXIS2 rows (Sects. 7.3.1 and 7.3.3.1): " *
        join(["$name has $n" for (name, n) in zip(datanames(data), rows)], ", ") * "."))
end

function FieldFormat(::Type{Bintable}, mankey::DataFormat, reskeys::Dict{S, V},
    data::U; kwds...) where {U <: Union{Tuple, NamedTuple},
    S <: AbstractString, V <: ValueType}

    #   Add support TTYPEn and TUNITn in data arrays
    N = length(data)
    k, fields, names = 0, Vector{BinaryField}(undef, N), Set{String}()
    for j = 1:N
        name  = typeof(data) <: NamedTuple ? rstrip(String(keys(data)[j])) :
            uniquename(stringkey(reskeys, "TTYPE$j", "column$j"), "column$j", names)
        type, leng, byts, pntr, supp, _, shape = columndescriptor(data[j], reskeys, j)
        type, offset = rawtype(type), offsetof(type)
        # unit_ = unit(data[j]) != NoUnits ? unit(data[j]) :
        #     get(reskeys, "TUNIT$j", "")
        unit_ = stringkey(reskeys, "TUNIT$j", "")
        disp  = stringkey(reskeys, "TDISP$j", "")
        dims  = parsedims(get(reskeys, "TDIM$j", nothing), j)
        dims  = isnothing(dims) ? shape : dims
        zero_ = offsetzero(type, scalekey(reskeys, "TZERO$j", type, offset))
        scale = scalekey(reskeys, "TSCAL$j", type, 1.0f0)
        null  = nullkey(reskeys, "TNULL$j", type)
        dmin  = limitkey(reskeys, "TDMIN$j")
        dmax  = limitkey(reskeys, "TDMAX$j")
        lmin  = limitkey(reskeys, "TLMIN$j")
        lmax  = limitkey(reskeys, "TLMAX$j")

        fields[j] = BinaryField(name, pntr, type, k+1:k+byts, leng, supp,
            unit_, disp, dims, zero_, scale, null, dmin, dmax, lmin, lmax)
        k += byts
    end
    fields
end

#  The type of the stored values of the physical type of a field, which is the type of Table 19 with a TZERO (e.g., an Int16 for a
#  UInt16), and the TZERO of the physical type, which is 0 for the others
rawtype(type::Type) = get(RAWTYPE, type, type)
offsetof(type::Type) = haskey(RAWTYPE, type) ? OFFSETTYPE[RAWTYPE[type]][2] : 0.0f0

#  The cells of each field of data that are a vector of records, or a tuple or a named tuple of columns
columnsof(data::AbstractArray) = [recordcolumn(data, j) for j = 1:length(datanames(data))]
columnsof(data::Union{Tuple, NamedTuple}) = [data[j] for j = 1:length(data)]

#  The number of bytes of a value of an array in the heap, which is a byte for a character
heapelementsize(type::Type) = type <: Union{Bool, AbstractString} ? 1 : sizeof(type)

#  The type, the number of elements, the bytes in a row, the type of the array descriptor, the largest number of elements of a
#  variable-length array, and the bytes of the heap of a field from the cells `values` of its column. The cells that are arrays of
#  different lengths are a variable-length array, whose descriptor is two 32-bit integers (P) or two 64-bit integers (Q) if the heap
#  is too large for them (Sect. 7.3.5), and the other cells are an array, a string, or a number, of the size of the first value that
#  is not missing. A column that has no defined value may have the type and the sizes of the TFORMn `form` (see `undefineddescriptor`).
function columndescriptor(values, pntr::Union{Type, Nothing} = nothing, form = nothing, stored = storedcolumntype(values))
    #  A field that is variable-length, whose descriptor `pntr` is a 32-bit (P) or 64-bit (Q) integer, whatever the lengths of its arrays are
    isnothing(pntr) || return variabledescriptor(values, pntr, form, stored)
    if values isa AbstractArray && (size(values, 1) == 0 || !isempty(values) && all(ismissing, values))
        descriptor = undefineddescriptor(values, form)
        isnothing(descriptor) || return descriptor
    end
    #  A column of two or more dimensions has the values of a row in its second and later dimensions, which are the dimensions TDIMn
    #  of an array of the field that has more than one (Sect. 7.3.2)
    if values isa AbstractArray && ndims(values) >= 2
        #  Values of the type Missing say no type, with or without rows (`Union{}` is a subtype of every type, so it is tested first)
        nonmissingtype(eltype(values)) === Union{} && undeterminedtype()
        #  The strings of an array of strings have the number of bytes of the longest as their first dimension (Sect. 7.3.2)
        if nonmissingtype(eltype(values)) <: AbstractString
            any(ismissing, values) && throw(ArgumentError(missingstring("The array of strings has")))
            #  The strings of an array of strings have a character at least, whose number is the first dimension of TDIMn (Sect. 7.3.2)
            width = max(maximum(ncodeunits, values; init = 0), 1)
            shape = size(values)[2:end]
            return (String, width*prod(shape), width*prod(shape), nothing, "", 0, (width, shape...))
        end
        type = checkfieldtype(something(stored, nonmissingtype(eltype(values))))
        shape = size(values)[2:end]
        leng = prod(shape)
        return (type, leng, leng*heapelementsize(type), nothing, "", 0, length(shape) > 1 ? shape : nothing)
    end
    value = fieldvalue(values)
    if value isa AbstractArray && nonmissingtype(eltype(value)) <: AbstractString
        cells = [cell for cell in values if !ismissing(cell)]
        all(cell -> size(cell) == size(value), cells) || throw(ArgumentError("The arrays of strings of a field have " *
            "different sizes, but the arrays of strings of a binary table have the same size (Sect. 7.3.2)."))
        width = max(maximum(ncodeunits(string) for cell in cells for string in cell; init = 0), 1)
        return (String, width*length(value), width*length(value), nothing, "", 0, (width, size(value)...))
    end
    if value isa AbstractArray && !(value isa BitVector)
        lengths = [length(cell) for cell in values if !ismissing(cell)]
        if !isempty(lengths) && !all(==(first(lengths)), lengths)
            type = checkfieldtype(something(stored, nonmissingtype(eltype(value))))
            heap = sum(lengths) * heapelementsize(type)
            pntr = heap > typemax(Int32) ? Int64 : Int32
            return (type, 1, 2sizeof(pntr), pntr, string(maximum(lengths)), heap, nothing)
        end
    end
    type, leng, byts = fielddescriptor(value)
    isnothing(stored) || ((type, byts) = (stored, leng*sizeof(stored)))
    (type, leng, byts, nothing, "", 0, value isa AbstractArray && ndims(value) > 1 ? size(value) : nothing)
end

#  The type of the stored values of a column whose values, or the arrays of whose cells, are the physical values of floating-point stored values,
#  which may be of more precision than they are (see `offsetzero`), or nothing if the values do not say it
storedcolumntype(values::ScaledArray) = values.stored
function storedcolumntype(values::AbstractVector)
    typeintersect(eltype(values), ScaledArray) === Union{} && return nothing
    k = findfirst(cell -> cell isa ScaledArray, values)
    isnothing(k) ? nothing : values[k].stored
end
storedcolumntype(values) = nothing

#  The descriptor of the field `j` from the cells `values` of its column, and the keywords `keys`, whose TFORMn gives the type of the array
#  descriptor of a variable-length field, and the type and the sizes of a field of a column that has no defined value
columndescriptor(values, keys::AbstractDict, j::Integer) = columndescriptor(values, forcedpointer(keys, j), get(keys, "TFORM$j", nothing), storedtype(values, keys, j))

#  The type of the stored values of the field `j` of a column, if the values or the keywords say it, or nothing
storedtype(values, keys, j::Integer) = something(scaledinteger(values, keys, j), Some(storedcolumntype(values)))

#  A field whose TFORMn is of integers that TSCALn and TZEROn scale has floating-point values, the physical values, which are stored by the scale in integers, and not as they are (Sect. 7.3.2)
function scaledinteger(values, keys, j::Integer)
    code = formcode(get(keys, "TFORM$j", nothing))
    (isnothing(code) || !haskey(NULLTYPES, code[3])) && return nothing
    coalesce(get(keys, "TSCAL$j", 1) == 1, false) && coalesce(get(keys, "TZERO$j", 0) == 0, false) && return nothing
    numbertype(nonmissingtype(eltype(values))) <: AbstractFloat ? BINARYTYPE[code[3]] : nothing
end
#  The type of the numbers of the values of a column, or of the arrays of its cells
numbertype(::Type{T}) where T = T
numbertype(::Type{T}) where T <: AbstractArray = nonmissingtype(eltype(T))
#  (values that are all missing have no type)
numbertype(::Type{Union{}}) = Union{}

#  The descriptor (see `columndescriptor`) of a column that has no defined value, because it has no rows or its values are missing, and whose element
#  type does not say the type or the sizes of its field, or nothing if it says them or the TFORMn `form` does not. Values of the type Missing say no
#  type. The values say the number of characters of strings, of bits of bit arrays, and of elements of arrays, which a column of no defined value does
#  not, unless it has two or more dimensions. The type and the sizes are those of the TFORMn `form`, if it is of the data type of the data, or if the
#  data have no type, but the data of two or more dimensions that have no type say the number of elements of a row, unless they are strings. The
#  arrays of no rows that have no such TFORMn have no elements, and those of rows whose values are all missing are an error, since the data do not
#  say their size.
function undefineddescriptor(values, form)
    element, shape = nonmissingtype(eltype(values)), size(values)[2:end]
    untyped = element in (Union{}, Any)
    arrays = !untyped && isempty(shape) && element <: AbstractArray && !(element <: BitVector)
    #  The data type of the field that the data say. A number is one element, and the dimensions of an array of numbers are its elements
    kind = untyped ? nothing : element <: AbstractString ? String : arrays ? nonmissingtype(eltype(element)) :
        isempty(shape) && element <: BitVector ? BitVector : nothing
    untyped || !isnothing(kind) || return nothing
    m = form isa AbstractString ? match(r"^\s*(\d*)([LXBIJKAEDCM])", form) : nothing
    if !isnothing(m) && (untyped || rawtype(kind) == BINARYTYPE[m[2]])
        type = untyped ? BINARYTYPE[m[2]] : kind
        said = untyped && !isempty(shape) && type !== String
        leng = said ? prod(shape) : isempty(m[1]) ? 1 : Base.parse(Int, m[1])
        byts = type <: BitVector ? sizeofbitvector(leng) : type <: AbstractString ? leng : leng*sizeof(type)
        #  The strings of an array of strings, whose dimensions the data have, have the characters that the field has for each
        dims = said ? (length(shape) > 1 ? shape : nothing) :
            !isempty(shape) && prod(shape) > 0 && leng % prod(shape) == 0 ? (leng ÷ prod(shape), shape...) : nothing
        (type, leng, byts, nothing, "", 0, dims)
    elseif arrays
        kind === String || checkfieldtype(kind)
        size(values, 1) == 0 || undeterminedsize(kind)
        (kind, 0, 0, nothing, "", 0, nothing)
    end
end

#  The data type of the TFORMn `form` of a field, which is that of a variable-length field whose data have no type
function formtype(form)
    m = form isa AbstractString ? match(r"^\s*\d*[PQ]?([LXBIJKAEDCM])", form) : nothing
    isnothing(m) ? undeterminedtype() : BINARYTYPE[m[1]]
end

#  Neither the data nor the header say the size of the arrays, of the type `type`, of a field whose values are all missing
function undeterminedsize(type::Type)
    letter = BINARYTYPE[rawtype(type)]
    throw(ArgumentError("the size of the arrays of a field whose values are all missing cannot be determined: give the number of elements in " *
        "its TFORMn, of the data type $letter of the data, e.g., 3$letter, or 1P$letter for variable-length arrays"))
end

#  Neither the data nor the header say the type of a field whose values are all missing
undeterminedtype() = throw(ArgumentError("the type of a field of missing values cannot be determined: give the values an element type, " *
    "e.g., Union{Missing, Float32}, or the type of the field in its TFORMn"))

#  The type of the array descriptor of a field, which is a P (32-bit) or Q (64-bit) in its TFORMn, or nothing if it is not variable-length. The
#  keyword `variable` and the cards give it, which the data would not (see `columndescriptor`), since the arrays of the rows can have the same length
#  (Sect. 7.3.5).
function forcedpointer(keys::AbstractDict, j::Integer)
    form = get(keys, "TFORM$j", nothing)
    form isa AbstractString || return nothing
    m = match(r"^\s*\d*([PQ])", form)
    isnothing(m) ? nothing : POINTERTYPE[m[1]]
end

#  The type, the number of elements, the bytes in a row, the type of the array descriptor, the largest number of elements of an array, and
#  the bytes of the heap of a field from the cells `values` of its column, which is variable-length whatever the lengths of its arrays are: the
#  cells are arrays, strings, or bit arrays, a number is an array of one element, and the rows of a column of two or more dimensions are the
#  cells. The descriptor `pntr` is 32-bit or 64-bit, and the bytes of the heap must be a value of its type (Sect. 7.3.5). The type of cells that have
#  none is that of the TFORMn `form`.
function variabledescriptor(values, pntr::Type, form = nothing, stored = storedcolumntype(values))
    if values isa AbstractArray && ndims(values) >= 2
        element = nonmissingtype(eltype(values))
        element !== Union{} && element <: AbstractString && throw(ArgumentError("An array of strings cannot be a variable-length " *
            "field, whose arrays are the elements of one type (Sect. 7.3.5)."))
        cells = [selectdim(values, 1, j) for j = 1:size(values, 1)]
    else
        cells = collect(values)
    end
    defined = [cell for cell in cells if !ismissing(cell)]
    #  The type is that of the first array, or of the column if there are none
    first_ = isempty(defined) ? nothing : first(defined)
    type = if first_ isa AbstractString
        String
    elseif first_ isa BitVector
        BitVector
    elseif first_ isa AbstractArray
        nonmissingtype(eltype(first_))
    elseif isnothing(first_)
        element = nonmissingtype(eltype(cells))
        element <: AbstractArray && !(element <: BitVector) ? nonmissingtype(eltype(element)) : element
    else
        typeof(first_)
    end
    (type === Union{} || type === Any && isempty(defined)) && (type = formtype(form))
    isnothing(stored) || (type = stored)
    type <: Union{AbstractString, BitVector} || checkfieldtype(type)
    sizes = [cell isa AbstractString ? ncodeunits(cell) : cell isa AbstractArray ? length(cell) : 1 for cell in defined]
    bytes = type <: BitVector ? sum(sizeofbitvector, sizes; init = 0) : sum(sizes; init = 0) * heapelementsize(type)
    code = POINTERTYPE[pntr]
    bytes > typemax(pntr) && throw(ArgumentError("The variable-length arrays of the field have $bytes bytes, which a $(sizeof(pntr)*8)-bit " *
        "array descriptor ($code) cannot address (Sect. 7.3.5). Use the 64-bit descriptor, Q."))
    (type, 1, 2sizeof(pntr), pntr, string(maximum(sizes; init = 0)), bytes, nothing)
end

#  The names of the fields of data that are a named tuple, or the default names of the fields of data that are a tuple, in records or columns
datanames(data::NamedTuple) = collect(keys(data))
datanames(data::Tuple) = [Symbol("column$j") for j = 1:length(data)]
datanames(data::AbstractArray{R}) where R = isempty(data) ? typenames(R) : datanames(first(data))

#  The names of the fields of records of the type R, which says them if there are no records
function typenames(R::Type)
    R <: NamedTuple && R !== NamedTuple && return collect(fieldnames(R))
    R isa DataType && R <: Tuple && !Base.isvatuple(R) && return [Symbol("column$j") for j = 1:fieldcount(R)]
    throw(ArgumentError("The data have no records, and their type, $R, does not say their fields. Use a vector of a type of named tuples " *
        "or tuples, or a named tuple of columns."))
end

#  The repeat count, the type of the descriptor, and the data type of the value of a TFORMn, which say whether two TFORMn are the format of the same
#  field, whatever follows the data type: the largest number of elements of an array, which is not more than the arrays have, or the characters
#  of the legacy form rAw (Sect. 7.3.2)
function formcode(form)
    m = form isa AbstractString ? match(r"^\s*(\d*)\s*([PQpq]?)([A-Za-z])", form) : nothing
    isnothing(m) ? nothing : (isempty(m[1]) ? 1 : Base.parse(Int, m[1]), uppercase(m[2]), uppercase(m[3]))
end

#  The cards of the fields of an HDU that is made from data: the data are the fields, so a TFORMn or a TFIELDS that the cards give that is not the
#  format or the number of the fields of the data is set to it, with a warning (as it is for a table, see `correctfieldcards!`), but a P or a Q that
#  the card gives is the type of the array descriptor of the field, whose arrays may have the same length. The keyword `variable` gives the type of the
#  array descriptor, `'P'` (32-bit) or `'Q'` (64-bit), of the fields that it names, which are the names of the data, or their numbers, in a named tuple
#  or a dictionary, and has priority over the TFORMn card, which has priority over the lengths of the arrays (Sect. 7.3.5). The keyword `heapoffset` is the offset of the heap, THEAP, which
#  leaves a gap of zeros after the table if it is more than the bytes of the table.
function keywordcards!(::Type{Bintable}, cards::Cards, data; variable = nothing, heapoffset = nothing, kwds...)
    columns = columnsof(data)
    names = datanames(data)
    #  The type of the array descriptor of each field that the keyword names
    descriptors = Dict{Int, Type}()
    requested = isnothing(variable) ? Pair{Any, Any}[] : collect(pairs(variable))
    for (key, code) in requested
        j = key isa Integer ? Int(key) : findfirst(==(Symbol(key)), names)
        (isnothing(j) || !(1 <= j <= length(columns))) && throw(ArgumentError("The keyword variable names the field $(repr(key)), " *
            "but the data have the fields $(join(repr.(names), ", "))."))
        letter = string(code)
        letter in ("P", "Q") || throw(ArgumentError("The descriptor of a variable-length field is 'P' or 'Q', but the keyword variable " *
            "has $(repr(code)) for the field $(repr(key))."))
        descriptors[j] = POINTERTYPE[letter]
    end
    if haskey(cards, "TFIELDS") && cards["TFIELDS"] != length(columns)
        @warn "TFIELDS set to $(length(columns)), the number of fields of the data."
        cards["TFIELDS"] = length(columns)
    end
    for j = 1:length(columns)
        key = "TFORM$j"
        given = haskey(cards, key)
        (given || haskey(descriptors, j)) || continue
        form = given ? cards[key] : nothing
        pntr = get(descriptors, j, nothing)
        isnothing(pntr) && form isa AbstractString && (m = match(r"^\s*\d*([PQ])", form); isnothing(m) || (pntr = POINTERTYPE[m[1]]))
        type, leng, _, pntr, supp = columndescriptor(columns[j], pntr, form, storedtype(columns[j], cards, j))
        new = isnothing(pntr) ? "$leng$(BINARYTYPE[rawtype(type)])" : "$leng$(POINTERTYPE[pntr])$(BINARYTYPE[rawtype(type)])($supp)"
        #  The card of the field is kept, with the largest number of elements that it gives, if it is the format of the field
        formcode(form) == formcode(new) && !haskey(descriptors, j) && continue
        given && !haskey(descriptors, j) && @warn "$key set to $(repr(new)), the format of field $j of the data, and not " *
            "$(repr(form isa AbstractString ? rstrip(form) : form))."
        popat!(cards, key)
        push!(cards, Card(key, new))
    end
    #  The keyword `heapoffset` is the offset of the heap from the start of the table, which is THEAP and has priority over the card (Sect. 7.3.5)
    if !isnothing(heapoffset)
        heapoffset isa Integer && heapoffset >= 0 || throw(ArgumentError("The keyword heapoffset is the offset of the heap in bytes, which is an integer of 0 or more, but it is $(repr(heapoffset))."))
        putcard!(cards, "THEAP", Int(heapoffset))
    end
    cards
end

#  The data format of data of `nrows` rows: the bytes of a row and the rows, which are followed by the heap of the variable-length
#  arrays, whose bytes are PCOUNT, so that the heap begins after the table, or after the gap that the keyword THEAP leaves
function heapformat(data, nrows::Integer, keys::AbstractDict = Dict{String, Any}())
    cells = columnsof(data)
    length(cells) > MAXBINTABLEFIELDS && throw(ArgumentError("The data have $(length(cells)) fields, but a binary table has at most " *
        "$MAXBINTABLEFIELDS (Sect. 7.3.1)."))
    columns = [columndescriptor(values, keys, j) for (j, values) in enumerate(cells)]
    shape = (sum(column[3] for column in columns; init = 0), nrows)
    param = sum(column[6] for column in columns; init = 0)
    #  A THEAP that is past the table leaves a gap before the heap, whose bytes are in PCOUNT too (Sect. 7.3.5), if there is a heap
    gap = param > 0 ? max(get(keys, "THEAP", 0) - prod(shape), 0) : 0
    DataFormat(BITS2TYPE[8], prod(shape) + gap + param, shape, gap + param, 1, prod(shape) + gap)
end

sizeofbitvector(v::BitVector)::Integer = sizeofbitvector(length(v))

#  The first value that is not missing, which gives the type of a field whose first values may be
#  undefined; a column with no defined value has the zero of its element type.
function definedvalue(values)
	for value in values
		ismissing(value) || return value
	end
	type = nonmissingtype(eltype(values))
	#  The type of a column that has no type but Missing, which every type contains, says nothing
	type === Union{} && undeterminedtype()
	type <: Number && return zero(type)
	#  A column of no values has the size of an empty string, or of an empty array
	type <: AbstractString && return ""
	type <: AbstractArray && return type()
	undeterminedtype()
end

#  The value that gives the type and the size of a field from the values of its column: the first value that is not missing, and the
#  longest string of a column of strings, whose width is the number of bytes of the longest (Sect. 7.3.3.1), or the longest bit array
function fieldvalue(values)
    value = definedvalue(values)
    value isa Union{AbstractString, BitVector} || return value
    size(x) = x isa AbstractString ? ncodeunits(x) : length(x)
    for other in values
        ismissing(other) && continue
        size(other) > size(value) && (value = other)
    end
    value
end

sizeofbitvector(len::Integer)::Integer = len <= 0 ? 0 : (len-1)÷8 + 1

function fielddescriptor(field)
    if typeof(field) <: AbstractString
        type, leng = String, ncodeunits(field)
        byts = leng
    elseif typeof(field) <: BitVector
        type, leng = BitVector, length(field)
        byts = sizeofbitvector(leng)
    elseif typeof(field) <: AbstractArray
        type, leng = nonmissingtype(eltype(field)), length(field)
        checkfieldtype(type)
        byts = leng*sizeof(type)
    else
        type, leng = typeof(field), 1
        checkfieldtype(type)
        byts = leng*sizeof(type)
    end
    (type, leng, byts)
end

#  The element types of a field are the types of Table 18 of the data types, and the physical types of Table 19 (Sect. 7.3.3)
function checkfieldtype(type::Type)
    haskey(BINARYTYPE, rawtype(type)) && return type
    throw(ArgumentError("The data have the element type $type, but the data of a field of a binary table have one of the types " *
        "of Table 18: Bool (L), BitVector (X), UInt8 (B), Int16 (I), Int32 (J), Int64 (K), String (A), Float32 (E), Float64 (D), " *
        "ComplexF32 (C), or ComplexF64 (M), or the physical types of Table 19: Int8, UInt16, UInt32, or UInt64 (Sect. 7.3.3)."))
end

function createcards!(::Type{Bintable}, format::DataFormat,
    fields::Vector{BinaryField}, cards::Cards; kwds...)

    required = tablekeys(Bintable, format, length(fields))
    #  Include TTYPE cards if any name is not an empty string
    named = any(!isempty(field.name) for field in fields)
    for (j, field) in enumerate(fields)
        push!(required, "TFORM$j" => isnothing(field.pntr) ? "$(field.leng)$(BINARYTYPE[field.type])" :
            "$(field.leng)$(POINTERTYPE[field.pntr])$(BINARYTYPE[field.type])($(field.supp))")
        named && push!(required, "TTYPE$j" => field.name)
    end
    #  The name of a field is the string of its TTYPEn, which has at most 68 characters, and they are ASCII text characters (Sects. 4.2.1.1 and 7.3.2)
    for (j, field) in enumerate(fields)
        named && !isascii(field.name) && throw(ArgumentError("The name of field $j, $(repr(field.name)), has characters that are not ASCII " *
            "text characters, but the value of a TTYPEn keyword is a string of them (Sect. 4.2.1.1)."))
        named && ncodeunits(field.name) > 68 && throw(ArgumentError("The name of field $j, $(repr(first(field.name, 20)))..., has " *
            "$(ncodeunits(field.name)) characters, but the value of a TTYPEn keyword has at most 68 (Sect. 4.2.1.1)."))
    end
    #  The dimensions of an array of a field that has more than one dimension are its TDIMn (Sect. 7.3.2)
    for (j, field) in enumerate(fields)
        !isnothing(field.dims) && length(field.dims) > 1 && push!(required, "TDIM$j" => "(" * join(field.dims, ",") * ")")
    end
    #  The offset of the physical type of a field is its TZERO (Table 19)
    for (j, field) in enumerate(fields)
        !isnothing(field.scale) && !isnothing(offsettype(field.type, field.scale, field.zero)) &&
            push!(required, "TZERO$j" => OFFSETTYPE[field.type][2])
    end
    arrangecards!(cards, required)
end

function createdata(::Type{Bintable}, format::DataFormat,
    fields::Vector{BinaryField}; record::Bool = false, kwds...)
    #  Create vector of tuples.
    if format.leng > 0
        if record
            data = [(; [Symbol(f.name) => bintabzeros(f) for f in fields]...)
                    for k=1:format.shape[2]]
        else
            data = (; [Symbol(f.name) => bintabzeros(f, format.shape[2])
                    for f in fields]...)
        end
    else
        data = missing
    end
end

#  The data of a table that has no data blocks are the empty columns of the fields, or the empty vector of records, whether the table has no rows or its
#  rows have no bytes, e.g., a field of strings of no characters, which are the empty values of the rows (Sect. 7.3.1). A table that has no fields has no
#  data.
function emptydata(::Type{Bintable}, format::DataFormat, fields::Vector{BinaryField}; kwds...)
    isempty(fields) ? missing : read(IOBuffer(UInt8[]), Bintable, format, fields; kwds...)
end

#  Name the data that are given as tuples, which are the columns or the records, by the names of the fields (see `FieldFormat`), so that they are
#  matched to the fields by name as named tuples are
namedata(::Type{Bintable}, data::Tuple, fields, format::DataFormat) =
    isempty(data) ? missing : NamedTuple{Tuple(Symbol(field.name) for field in fields)}(data)
namedata(::Type{Bintable}, data::NamedTuple{()}, fields, format::DataFormat) = missing
namedata(::Type{Bintable}, data::AbstractArray{<:Tuple}, fields, format::DataFormat) =
    makerecords(Tuple(Symbol(field.name) for field in fields), columnsof(data), length(data))

function bintabzeros(f)
    if f.type <: AbstractString
        repeat(" ", f.leng)
    elseif f.type <: BitVector
        BitVector(zeros(f.leng))
    elseif f.leng == 1
        zero(f.type)
    else
        zeros(f.type, f.leng)
    end
end

function bintabzeros(f, n)
    if f.type <: AbstractString
        fill(repeat(" ", f.leng), n)
    elseif f.type <: BitVector
        fill(BitVector(zeros(f.leng)), n)
    elseif f.leng == 1
        zeros(f.type, n)
    else
        zeros(f.type, (n, f.leng))
    end
end

#  The number of bytes of the rows of a table that are read at a time, and of the blocks of rows that the numbers are taken from, which are small enough
#  that the values of a field of many elements are read quickly
const ROWCHUNKBYTES = 1 << 23
const NUMBERBLOCKBYTES = 1 << 20

#  The `w` bytes of a field, which begin after the `M` bytes of the fields before it, of each of the `N` rows of `L` bytes of the table that begins
#  at `begpos`, as a matrix of `w` rows and `N` columns, one column for each row of the table. The rows are read a chunk of about
#  `ROWCHUNKBYTES` at a time, so that a column is read with a few reads and not a seek and a read for each row, and the bytes of the table are not
#  in memory at once.
function fieldbytes(io::IO, begpos::Integer, L::Integer, M::Integer, w::Integer, N::Integer; chunk::Integer = ROWCHUNKBYTES)
    bytes = Matrix{UInt8}(undef, w, N)
    (w == 0 || N == 0) && return bytes
    nrows = max(1, chunk ÷ L)
    buffer = Vector{UInt8}(undef, min(N, nrows) * L)
    for first = 1:nrows:N
        n = min(nrows, N - first + 1)
        seek(io, begpos + L*(first - 1))
        readbytes!(io, buffer, n*L) == n*L || throw(ArgumentError("The file has fewer bytes than the header of the HDU says."))
        copyto!(bytes, CartesianIndices((1:w, first:first+n-1)), reshape(view(buffer, 1:n*L), L, n), CartesianIndices((M+1:M+w, 1:n)))
    end
    bytes
end

#  The columns of the fields of the table that begins at `begpos`. The fields of numbers are read together (see `readnumbers`), and the others one at a
#  time.
readcolumns(io::IO, format::DataFormat, fields::Vector{BinaryField}, begpos::Integer; kwds...) =
    [read(io, field, format, begpos; stored, kwds...) for (field, stored) in zip(fields, readnumbers(io, format, fields, begpos))]

#  Is a field of numbers, whose values are in the rows of the table?
isnumberfield(field::BinaryField) = isnothing(field.pntr) &&
    field.type <: Union{UInt8, Int16, Int32, Int64, Float32, Float64, ComplexF32, ComplexF64}

#  The stored values of the fields of numbers, in the byte order of the machine, and nothing for the other fields. The values of a field are a vector of
#  the rows, or a matrix whose second dimension is the elements of a row if the field does not have one element. The rows are read a block of about
#  `NUMBERBLOCKBYTES` at a time, and the values of all of the fields are taken from the block, so that the table is read once.
function readnumbers(io::IO, format::DataFormat, fields::Vector{BinaryField}, begpos::Integer)
    L, N = format.shape[1], format.shape[2]
    columns = [isnumberfield(field) ? Array{field.type}(undef, field.leng == 1 ? (N,) : (N, field.leng)) : nothing for field in fields]
    numbers = [(field, column) for (field, column) in zip(fields, columns) if !isnothing(column) && !isempty(column)]
    isempty(numbers) && return columns
    nrows = max(1, NUMBERBLOCKBYTES ÷ L)
    buffer = Vector{UInt8}(undef, min(N, nrows) * L)
    for top in 1:nrows:N
        rows = top:min(top + nrows - 1, N)
        seek(io, begpos + L*(top - 1))
        readbytes!(io, buffer, length(rows)*L) == length(rows)*L ||
            throw(ArgumentError("The file has fewer bytes than the header of the HDU says."))
        for (field, column) in numbers
            loadcolumn!(column, buffer, L, first(field.slice) - 1, rows)
        end
    end
    columns
end

#  Put the values of the rows `rows` of a field in the column. Their bytes, which are big-endian, begin `offset` bytes into each of the rows of `L` bytes
#  that are in `bytes`.
function loadcolumn!(column::Array{T}, bytes::Vector{UInt8}, L::Integer, offset::Integer, rows::UnitRange{<:Integer}) where T
    leng = size(column, 2)
    checkbounds(bytes, (length(rows) - 1)*L + offset + leng*sizeof(T))
    @inbounds for k in 1:leng, (i, j) in enumerate(rows)
        column[j, k] = rawelement(T, bytes, (i - 1)*L + offset + (k - 1)*sizeof(T) + 1, 1)
    end
end

#  The column of the field `field`. The stored values of a field of numbers are `stored`, if they are read already.
function Base.read(io::IO, field::BinaryField, format::DataFormat,
    begpos::Integer; scale::Bool = true, stored = nothing)

    #  The physical values of the stored values are the stored values, if TSCAL is 1 and TZERO is 0, the values of the offsets of Table 19
    #  (e.g., a UInt16 for an Int16 and a TZERO of 32768), or the scaled values (Eq. 7)
    scale = scale && !isnothing(field.scale)

    type, leng = field.type, field.leng

    L, M, N = format.shape[1], first(field.slice)-1, format.shape[2]
    #  Read data array
    if !isnothing(field.pntr)
        #  The arrays of the rows may have missing values, or be scaled, so they are not all of one type. The column of no rows has the type of the arrays, which
        #  an empty one has. The physical values of a TSCAL of 1 and a TZERO of 0 are the stored values
        cells = scale && !(field.scale == 1 && field.zero == 0) ? cell -> physical(cell, type, field.scale, field.zero) : identity
        column = if N == 0
            typeof(cells(emptyarray(type)))[]
        elseif leng == 0
            #  The repeat count 0 is an empty field of zero bytes, which has no descriptor, so the arrays are empty (Sect. 7.3.3.1)
            [cells(emptyarray(type)) for _ in 1:N]
        else
            readarrays(cells, io, field, type, field.pntr, format, begpos)
        end
    elseif type <: Bool
        #  The bytes of the N rows, which are T, F, or 0 for undefined (Sect. 7.3.3.1)
        column = decode(Bool, permutedims(fieldbytes(io, begpos, L, M, length(field.slice), N)))
        column = leng == 1 ? reshape(column, :) : column
    elseif type <: BitVector
        bytes = fieldbytes(io, begpos, L, M, length(field.slice), N)
        verifybits(field, bytes, leng)
        column = BitVector[decode(BitVector, view(bytes, :, j), leng) for j = 1:N]
    elseif type <: AbstractString
        #  The strings of an array of strings, whose first dimension is the number of characters of each, are the characters of the field in
        #  order (Sect. 7.3.2)
        dims = stringdims(field)
        column = isnothing(dims) ? Array{String}(undef, N) : Array{String}(undef, (N, dims[2:end]...))
        bytes = fieldbytes(io, begpos, L, M, length(field.slice), N)
        for j = 1:N
            if isnothing(dims)
                column[j] = decode(String, view(bytes, :, j))
            else
                for k = 1:prod(dims[2:end])
                    column[j + N*(k-1)] = decode(String, bytes[dims[1]*(k-1)+1:dims[1]*k, j])
                end
            end
        end
    else
        #  The numbers of the N rows, which are the values of a row in the second dimension if there are more than one (Sect. 7.3.3)
        values = isnothing(stored) ? only(readnumbers(io, format, [field], begpos)) : stored
        column = nullcomplex(setmissing(values, field.null))
        column = scale ? physical(column, type, field.scale, field.zero) : column
    end
    type <: AbstractString && warnnonascii(field, column)
    scalefloats(applydims(column, field), field, scale)
end

#  The characters of a field of strings are the restricted set of ASCII-text characters, the bytes 32 to 126 (Sect. 7.3.3.1), so the strings that have
#  others, which are read as the bytes are, are warned of once for the field. The strings of the arrays of a variable-length field are those of its rows.
function warnnonascii(field::BinaryField, strings)
    bad = count(cell -> cell isa AbstractString && !all(c -> ' ' <= c <= '~', cell), strings)
    bad > 0 && @warn "Field $(field.name) has $bad strings with characters that are not ASCII text characters, which are the bytes 32 to 126 " *
        "(Sect. 7.3.3.1). They are read as they are."
end

#  Are the physical values of a field the same type as its stored values, which are floating-point or complex? They are if the field is
#  scaled by a TSCAL that is not 1 or a TZERO that is not 0 (Eq. 7). The values do not say that they are scaled, so they are a
#  `ScaledArray`, which has the scale and the zero, and is written as the stored values.
physicalfloat(field::BinaryField) = !isnothing(field.scale) && field.type <: Union{AbstractFloat, Complex} &&
    !(field.scale == 1 && field.zero == 0)

function scalefloats(column, field::BinaryField, scale::Bool)
    scale && physicalfloat(field) || return column
    isnothing(field.pntr) ? ScaledArray(column, field.scale, field.zero, field.type) :
        map(cell -> ScaledArray(cell, field.scale, field.zero, field.type), column)
end

####    The data of a binary table that is mapped    ####

#  The data of a binary table that is read from a file, memory-mapped (see `mapdata`): the fields of a fixed number of elements, which are the bytes of
#  the rows of the table in the file, are mapped, and the fields of variable-length arrays, which are in the heap, are read at once. The records
#  (`record = true`) are not mapped.
mappable(::Type{Bintable}) = true
mappable(::Type{Bintable}, keywds::NamedTuple) = !get(keywds, :record, false)

#  Is a field mapped? It has a fixed number of elements, which are in the row of the table, and not an array in the heap.
mappedfield(field::BinaryField) = isnothing(field.pntr)

function mapdata(::Type{Bintable}, data::LazyArray)
    get(data.keywds, :record, false) && throw(ArgumentError("The data of a binary table that are records cannot be mapped."))
    format, fields, scale = data.format, data.fields, get(data.keywds, :scale, true)
    mapped = any(mappedfield, fields)
    bytes = mapped ? (format.leng == 0 ? UInt8[] : mappedvalues(data)) : UInt8[]
    columns = Any[]
    io = openlazy(data)
    try
        for field in fields
            push!(columns, mappedfield(field) ? mappedcolumn(bytes, field, format, scale, data) :
                read(io, field, format, data.begpos; scale))
        end
    finally
        close(io)
    end
    (; [Symbol(field.name) => column for (field, column) in zip(fields, columns)]...)
end

#  The undefined value of a logical is a 0 byte, and the value of the others is whether the byte is a T (Sect. 7.3.3.1), and the value of a complex
#  number is undefined if its real or its imaginary part is a NaN. The values of an array of them are always of the type that has `missing`, since
#  the data would have to be read to know that none of them is undefined.
logicalvalue(byte::UInt8) = byte == 0x00 ? missing : byte == UInt8('T')
logicalvalues(raw::AbstractArray{UInt8}) = (out = Array{Union{Missing, Bool}}(undef, size(raw)); out .= logicalvalue.(raw); out)
undefinedcomplex(value::Complex) = isnan(real(value)) || isnan(imag(value))
function nullcomplexes(raw::AbstractArray{C}) where C<:Complex
    out = Array{Union{Missing, C}}(raw)
    out[undefinedcomplex.(raw)] .= missing
    out
end

function mappedcolumn(bytes::Vector{UInt8}, field::BinaryField, format::DataFormat, scale::Bool, source::LazyArray)
    type, leng = field.type, field.leng
    N = format.shape[2]
    scale = scale && !isnothing(field.scale)
    offset = first(field.slice) - 1
    if type <: Bool
        #  The values of a row are in the second and later dimensions if there are more than one: the dimensions TDIMn, or the elements
        dims = leng == 1 ? nothing : arraydims(field)
        shape = !isnothing(dims) ? (N, dims...) : leng == 1 ? (N,) : (N, leng)
        column = MappedColumn(bytes, format.shape[1], offset, shape, 1, 1, logicalvalues, logicalvalue, zeros(UInt8, 1), source)
    elseif type <: BitVector
        #  The bits of a row are a vector, or an array of the dimensions TDIMn if there are two or more and they have no more elements
        dims = field.dims
        n = isnothing(dims) || length(dims) < 2 ? nothing : prod(dims)
        cell(bits) = isnothing(n) || n > length(bits) ? bits : reshape(bits[1:n], dims)
        column = MappedColumn(bytes, format.shape[1], offset, (N,), leng, sizeofbitvector(leng), raw -> map(cell, raw), cell,
            [falses(leng)], source)
    elseif type <: AbstractString
        #  The strings of an array of strings have the characters of the first dimension, and are in the later dimensions (Sect. 7.3.2)
        dims = stringdims(field)
        width = isnothing(dims) ? leng : dims[1]
        shape = isnothing(dims) ? (N,) : (N, dims[2:end]...)
        column = MappedColumn(bytes, format.shape[1], offset, shape, width, width, identity, identity, [""], source)
    else
        #  The numbers are those of the file, with `missing` for the undefined values (Sect. 7.3.2), and are scaled (Eq. 7), with the complex numbers
        #  that have a NaN undefined (Sect. 7.3.3.1)
        dims = leng == 1 ? nothing : arraydims(field)
        shape = !isnothing(dims) ? (N, dims...) : leng == 1 ? (N,) : (N, leng)
        complex = type <: Complex
        scaled1 = scale ? physicalfunction(type, field.scale, field.zero) : identity
        isnull(x) = !isnothing(field.null) && x == field.null
        value = complex ? x -> undefinedcomplex(x) || isnull(x) ? missing : scaled1(x) : undefinedfunction(scaled1, type, field.null)
        function decode(raw)
            values = setmissing(raw, field.null)
            values = complex ? nullcomplexes(values) : values
            scale ? physical(values, type, field.scale, field.zero) : values
        end
        probe = complex ? [zero(type), type(NaN, NaN)] : field.null isa Integer && typemin(type) <= field.null <= typemax(type) ?
            type[0, field.null] : zeros(type, 1)
        column = MappedColumn(bytes, format.shape[1], offset, shape, 1, sizeof(type), decode, value, probe, source)
    end
    scalefloats(column, field, scale)
end

"""
    MappedColumn(bytes, rowlen, offset, size, count, stride, decode, value, probe, source)

The values of a field of a fixed number of elements of a binary table that is read in place from its file, which is memory-mapped, so that only the
values that are indexed are read from the file. The `bytes` are the bytes of the table in the file, whose rows are `rowlen` bytes, and the field begins
`offset` bytes after the beginning of a row. The first axis of the array is the rows, and the elements of a row are the later axes, which are `size`.
Each element is `stride` bytes, and has `count` characters of a string or bits of a bit array. The type of the values of the file is that of the
`probe`, which has values of the file: a number, a byte of a logical, a string, or a bit array. The function `decode` is that of an array of the values
of the file to the values of the field, and `value` is that of one value, as for a [`FITSFiles.MappedArray`](@ref), and the type of the values is
that of `decode` of the `probe`. The `source` is the lazy array of the HDU that the values are read from, which the data are copied from when the HDU
is written. The array is read-only.
"""
struct MappedColumn{T, N, R, F, G, S} <: AbstractArray{T, N}
    bytes::Vector{UInt8}
    rowlen::Int
    offset::Int
    size::NTuple{N, Int}
    count::Int
    stride::Int
    decode::F
    value::G
    source::S
end

function MappedColumn(bytes::Vector{UInt8}, rowlen::Integer, offset::Integer, size::NTuple{N, Int}, count::Integer, stride::Integer, decode, value,
    probe::AbstractVector{R}, source) where {N, R}

    T = eltype(decode(probe))
    MappedColumn{T, N, R, typeof(decode), typeof(value), typeof(source)}(bytes, rowlen, offset, size, count, stride, decode, value, source)
end

lazysource(column::MappedColumn) = column.source
Base.size(column::MappedColumn) = column.size
Base.IndexStyle(::Type{<:MappedColumn}) = IndexCartesian()

#  The unsigned integer of the size of a type, whose bytes, which are in the order of the file (big-endian), are the bytes of the value
unsignedtype(::Type{R}) where R = sizeof(R) == 1 ? UInt8 : sizeof(R) == 2 ? UInt16 : sizeof(R) == 4 ? UInt32 : UInt64

#  The value of the type `R` of the bytes that begin at the place `pos`, which are in the order of the file, so the order of the machine is not used.
#  The real and the imaginary part of a complex number are in order, and a string or a bit array has `count` characters or bits.
@inline function rawelement(::Type{R}, bytes::AbstractVector{UInt8}, pos::Integer, count::Integer) where R<:Union{Integer, AbstractFloat}
    U = unsignedtype(R)
    bits = zero(U)
    @inbounds for i = 0:sizeof(U)-1
        bits = (bits << 8) | U(bytes[pos + i])
    end
    reinterpret(R, bits)
end
@inline rawelement(::Type{Complex{F}}, bytes::Vector{UInt8}, pos::Integer, count::Integer) where F =
    Complex(rawelement(F, bytes, pos, count), rawelement(F, bytes, pos + sizeof(F), count))
@inline rawelement(::Type{String}, bytes::Vector{UInt8}, pos::Integer, count::Integer) = decode(String, view(bytes, pos:pos + count - 1))
@inline rawelement(::Type{BitVector}, bytes::Vector{UInt8}, pos::Integer, count::Integer) =
    decode(BitVector, view(bytes, pos:pos + sizeofbitvector(count) - 1), count)

#  The value of the file of the row `j` and the element `k` of the row
@inline rawvalue(column::MappedColumn{T, N, R}, j::Integer, k::Integer) where {T, N, R} =
    rawelement(R, column.bytes, column.offset + (j - 1)*column.rowlen + (k - 1)*column.stride + 1, column.count)

#  The element of a row of the indices `I` of the axes after the first
@inline elementindex(column::MappedColumn, I::Tuple{}) = 1
@inline elementindex(column::MappedColumn, I::Tuple) = LinearIndices(Base.tail(column.size))[I...]

Base.@propagate_inbounds function Base.getindex(column::MappedColumn{T, N}, I::Vararg{Int, N}) where {T, N}
    @boundscheck checkbounds(column, I...)
    column.value(rawvalue(column, I[1], elementindex(column, Base.tail(I))))
end

#  A slice, of ranges, integers, and colons, is read from the file as an array of the values that are indexed
function Base.getindex(column::MappedColumn{T, N, R}, I::Vararg{Union{Colon, Integer, AbstractRange{<:Integer}}, N}) where {T, N, R}
    checkbounds(column, I...)
    ranges = map((i, n) -> i isa Colon ? (1:n) : i isa Integer ? (i:i) : i, I, size(column))
    raw = Array{R}(undef, map(length, ranges))
    for (n, index) in enumerate(CartesianIndices(ranges))
        raw[n] = rawvalue(column, index[1], elementindex(column, Base.tail(Tuple(index))))
    end
    keep = Tuple(length(range) for (range, i) in zip(ranges, I) if !(i isa Integer))
    length(keep) == 0 ? column.value(only(raw)) : column.decode(reshape(raw, keep))
end

Base.getindex(column::MappedColumn, i::Int) = column[CartesianIndices(column)[i].I...]

Base.setindex!(column::MappedColumn, value, I...) = throw(ArgumentError("A mapped field of the data of an HDU is read-only, since its values are " *
    "those of the file. Change a copy of the array, e.g., `collect(column)`."))

Base.Array(column::MappedColumn{T, N}) where {T, N} = column[ntuple(_ -> Colon(), Val(N))...]
Base.collect(column::MappedColumn) = Array(column)
Base.copy(column::MappedColumn) = Array(column)

"""
    ScaledTable(records, scales)

The records of a binary table (`record = true`) that has fields of floating-point or complex stored values that are scaled by a TSCALn and a
TZEROn. The values of those fields are the physical values (see [`ScaledArray`](@ref)), which the dictionary `scales` has the scale and the
zero of, by the name of the field, and are written as the stored values. The records are the values of `parent`.
"""
struct ScaledTable{R, V<:AbstractVector{R}} <: AbstractVector{R}
    parent::V
    scales::Dict{Symbol, Tuple{Any, Any}}
    stored::Dict{Symbol, Type}
end

Base.parent(table::ScaledTable) = table.parent
Base.size(table::ScaledTable) = size(table.parent)
Base.IndexStyle(::Type{<:ScaledTable}) = IndexLinear()
Base.getindex(table::ScaledTable, i::Int) = table.parent[i]
Base.setindex!(table::ScaledTable, value, i::Int) = (table.parent[i] = value; table)
Base.copy(table::ScaledTable) = ScaledTable(copy(table.parent), table.scales, table.stored)

ScaledTable(records::AbstractVector, scales::AbstractDict) = ScaledTable(records, scales, Dict{Symbol, Type}())

#  The columns of records that have the stored types of their scaled fields, so that the TFORMn of the fields of an HDU that is made from them are those
function columnsof(data::ScaledTable)
    map(enumerate(datanames(data))) do (j, name)
        values = recordcolumn(data, j)
        haskey(data.scales, name) || return values
        ScaledArray(values, data.scales[name]..., get(data.stored, name, nonmissingtype(eltype(values))))
    end
end

#  The scale and the zero of a field of the data, if its values are the physical values of floating-point stored values, and nothing if they are
#  the stored values
physicalscale(data::NamedTuple, field::BinaryField) = (column = data[Symbol(field.name)];
    column isa ScaledArray ? (column.scale, column.zero) : nothing)
physicalscale(data::ScaledTable, field::BinaryField) = get(data.scales, Symbol(field.name), nothing)
physicalscale(data, field::BinaryField) = nothing

#  The scale and the zero of a column whose values are the physical values of floating-point stored values: those of the column, or those of the
#  arrays of its cells, which are the arrays of a variable-length field and have one TSCALn and TZEROn, so it is an error if they differ. Nothing if
#  the values are not scaled.
columnscale(column::ScaledArray, j::Integer) = (column.scale, column.zero)
function columnscale(column::AbstractVector, j::Integer)
    scale = nothing
    typeintersect(eltype(column), ScaledArray) === Union{} && return scale
    for cell in column
        cell isa ScaledArray || continue
        isnothing(scale) && (scale = (cell.scale, cell.zero))
        scale == (cell.scale, cell.zero) || throw(ArgumentError("The arrays of field $j have the scales and the zeros $(scale[1]) and " *
            "$(scale[2]), and $(cell.scale) and $(cell.zero), but a field has one TSCAL$j and one TZERO$j."))
    end
    scale
end
columnscale(column, j::Integer) = nothing

#  The TSCALn and TZEROn cards of the fields that are the physical values of floating-point stored values, which have the scale and the zero of
#  the data, which are columns or records
function scalecards!(::Type{Bintable}, cards::Cards, data::Union{NamedTuple, Tuple, AbstractArray})
    for (j, column) in enumerate(columnsof(data))
        scale = columnscale(column, j)
        isnothing(scale) && continue
        setscalecard!(cards, "TSCAL$j", scale[1], 1)
        setscalecard!(cards, "TZERO$j", scale[2], 0)
    end
    cards
end

#  The dimensions of an array of strings, which are the dimensions TDIMn if there is more than one and they hold no more characters
#  than the field has, or nothing (Sect. 7.3.2)
function stringdims(field::BinaryField)
    dims = field.dims
    (isnothing(dims) || length(dims) < 2 || prod(dims) > field.leng || dims[1] == 0) && return nothing
    dims
end

#  The array of each row of the column has the dimensions TDIMn of the field, which are the first elements of the array of the row, so
#  that the unused elements at the end of the array are not read (Sect. 7.3.2). The dimensions are not used if they have more
#  elements than the field has, with a warning, and the elements of a row are a vector for a field of no more than one dimension.
function applydims(column, field::BinaryField)
    dims = field.dims
    (isnothing(dims) || field.type <: AbstractString) && return column
    n = prod(dims)
    if column isa AbstractVector
        #  The cells of a variable-length array, or of a bit array, are the elements of the arrays that are the rows. An array has at least the
        #  elements that the dimensions have (Sect. 7.3.2), and is not reshaped if it has fewer, which is a warning, but not for an array of no
        #  elements, which TDIMn is not applicable to.
        isnothing(field.pntr) || warnshortarrays(field, dims, count(cell -> 0 < length(cell) < n, column))
        length(dims) < 2 && return column
        return map(cell -> n <= length(cell) ? reshape(cell[1:n], dims) : cell, column)
    end
    isnothing(arraydims(field)) && return column
    reshape(column[:, 1:n], (size(column, 1), dims...))
end

#  The warning that `short` arrays of a field have fewer elements than the dimensions TDIMn, which they are not reshaped by
function warnshortarrays(field::BinaryField, dims, short::Integer)
    short > 0 && @warn "TDIM of field $(field.name), $(join(dims, " × ")), has $(prod(dims)) elements, but $short of its arrays $(short == 1 ? "has" : "have") " *
        "fewer (Sect. 7.3.2), so $(short == 1 ? "it is" : "they are") not reshaped."
end

#  The dimensions TDIMn of the array of each row of a field of numbers, if they are used: there are two or more, and they have no more elements than
#  the field has (Sect. 7.3.2), which `verifydims` checks. They are nothing if they are not used.
function arraydims(field::BinaryField)
    dims = field.dims
    (isnothing(dims) || length(dims) < 2 || prod(dims) > field.leng) && return nothing
    dims
end

#  The array of no elements of a field of the type `type`, which is the value of an array that has no storage
emptyarray(type::Type) = type <: Bool ? Bool[] : type <: AbstractString ? "" : type <: BitVector ? falses(0) : type[]

#  The cells of the rows of a variable-length field, whose descriptors are two integers of the type `P` and whose arrays are of elements of the type `T`, which
#  are changed by `cells` (e.g., to their physical values). The types are parameters, so that a row allocates only its cell. The heap is the PCOUNT bytes of
#  the table after the gap that THEAP leaves (Sect. 7.3.5), and is not read whole: each array is read from the stream into its cell.
function readarrays(cells::F, io::IO, field::BinaryField, ::Type{T}, ::Type{P}, format::DataFormat, begpos::Integer) where {F, T, P <: Integer}
    L, M, N = format.shape[1], first(field.slice) - 1, format.shape[2]
    width = length(field.slice)
    descriptors = vec(fieldbytes(io, begpos, L, M, width, N))
    heap = begpos + format.heap
    heaplen = format.param - max(format.heap - L*N, 0)
    verifylongest(field, P, descriptors, width, N)
    verifyempty(governing(), field, P, descriptors, width, N)
    #  the position of the stream, which is moved only to an array that is not right after the one before, and is not known at first
    at = Ref(-1)
    map(1:N) do j
        first = (j - 1)*width + 1
        K = Int(rawelement(P, descriptors, first, 1))
        beg = Int(rawelement(P, descriptors, first + sizeof(P), 1))
        cells(readarray(io, field, T, heap, K, beg, heaplen, at, j))
    end
end

#  Move the stream from the position `here` to `there`. A skip forward keeps what the stream has read ahead, which a seek does not
move!(io::IO, here::Integer, there::Integer) = here < 0 || there < here ? seek(io, there) : there > here ? skip(io, there - here) : io

#  The elements of the variable-length array of the descriptor (`K`, `beg`) of row `j`, which are read from the heap that begins at the position `heap` and
#  has `heaplen` bytes, and `at` is the position of the stream. The storage of an array must lie entirely in the heap, and a negative length or offset is
#  not defined (Sect. 7.3.5), so the array is read as empty, with a warning. An array of no elements has no storage.
function readarray(io::IO, field::BinaryField, ::Type{T}, heap::Integer, K::Int, beg::Int, heaplen::Integer, at::Ref{Int}, j::Integer) where T
    K == 0 && return emptyarray(T)
    nbytes = T <: BitVector ? sizeofbitvector(K) : K*heapelementsize(T)
    inheap(field, K, beg, nbytes, heaplen, j) || return emptyarray(T)
    move!(io, at[], heap + beg)
    at[] = heap + beg + nbytes
    if T <: Bool
        decode(Bool, read(io, K))
    elseif T <: AbstractString
        decode(String, read(io, K))
    elseif T <: BitVector
        bytes = read(io, nbytes)
        verifybits(field, bytes, K)
        decode(BitVector, bytes, K)
    else
        values = Vector{T}(undef, K)
        read!(io, values)
        #  The values are changed to the byte order of the machine where they are, so they are not copied
        map!(ntoh, values, values)
        nullcomplex(setmissing(values, field.null))
    end
end

#  The offset of an array of no elements should be 0 (Sect. 7.3.5)
verifyempty(::Standard, field::BinaryField, ::Type, descriptors::AbstractVector{UInt8}, width::Integer, N::Integer) = nothing
function verifyempty(::FITSv4, field::BinaryField, ::Type{P}, descriptors::AbstractVector{UInt8}, width::Integer, N::Integer) where P <: Integer
    stray(j) = iszero(rawelement(P, descriptors, (j - 1)*width + 1, 1)) && !iszero(rawelement(P, descriptors, (j - 1)*width + sizeof(P) + 1, 1))
    any(stray, 1:N) && @warn "An empty array of field $(field.name) has an offset that is not 0, which it should be (Sect. 7.3.5). It is read as empty."
    nothing
end

#  The largest number of elements of the arrays of a field is not more than the emax of its TFORMn (Sect. 7.3.5)
function verifylongest(field::BinaryField, ::Type{P}, descriptors::Vector{UInt8}, width::Integer, N::Integer) where P <: Integer
    emax = tryparse(Int, field.supp)
    isnothing(emax) && return
    longest = maximum(j -> Int(rawelement(P, descriptors, (j - 1)*width + 1, 1)), 1:N; init = 0)
    longest > emax && @warn "The longest array of field $(field.name) has $longest elements, more than the largest number of elements, $emax, " *
        "that its TFORM says (Sect. 7.3.5). The arrays are read as they are."
    nothing
end

#  The bits after the end of a bit array, to the end of its last byte, are zeros (Sect. 7.3.3.1). The bytes are those of one array, or of the arrays of
#  the rows, whose last axis is the row
function verifybits(field::BinaryField, bytes::AbstractVecOrMat{UInt8}, count::Integer)
    used, nbytes = count % 8, sizeofbitvector(count)
    (used == 0 || nbytes == 0) && return
    any(!iszero(bytes[nbytes, j] & (0xff >> used)) for j in axes(bytes, 2)) &&
        @warn "The bits after the $count bits of field $(field.name) are not all 0 (Sect. 7.3.3.1). They are not read."
    nothing
end

#  Is the array of the descriptor (`K`, `beg`) of row `j`, which has `nbytes` bytes, in the heap? A warning says that it is not (Sect. 7.3.5)
function inheap(field::BinaryField, K::Integer, beg::Integer, nbytes::Integer, heaplen::Integer, j::Integer)
    K >= 0 && beg >= 0 && beg + nbytes <= heaplen && return true
    @warn "The array descriptor ($K, $beg) of row $j of field $(field.name) is not in the heap of $heaplen bytes " *
        "(Sect. 7.3.5), so the array is read as empty."
    false
end

#  Can the arrays of a field be views of the bytes of the heap? They are arrays of numbers that are the stored values
viewable(field::BinaryField) = !isnothing(field.pntr) && field.leng > 0 && field.type <: Union{UInt8, Int16} && isnothing(field.null) &&
    isnothing(field.dims) && (isnothing(field.scale) || field.scale == 1 && field.zero == 0)

#  The arrays of the rows of a viewable field, whose descriptors and heap are each read once: the places of the arrays in the heap, which are
#  empty for an array that is not in it
function arrayranges(io::IO, field::BinaryField, format::DataFormat, begpos::Integer, ::Type{P}, heaplen::Integer) where P <: Integer
    L, M, N = format.shape[1], first(field.slice) - 1, format.shape[2]
    descriptors = vec(fieldbytes(io, begpos, L, M, length(field.slice), N))
    width = length(field.slice)
    ranges = Vector{UnitRange{Int}}(undef, N)
    size = heapelementsize(field.type)::Int
    verifyempty(governing(), field, P, descriptors, width, N)
    for j in 1:N
        K = Int(rawelement(P, descriptors, (j - 1)*width + 1, 1))
        beg = Int(rawelement(P, descriptors, (j - 1)*width + sizeof(P) + 1, 1))
        ranges[j] = K != 0 && inheap(field, K, beg, K*size, heaplen, j) ? (beg + 1:beg + K*size) : (1:0)
    end
    ranges
end

#  The arrays of the places `ranges` of the bytes of the heap: the bytes are views of the heap, and the other numbers are views of one array of all
#  of them, in the byte order of the machine
arrayviews(::Type{UInt8}, heap::Vector{UInt8}, ranges) = [view(heap, range) for range in ranges]
function arrayviews(::Type{T}, heap::Vector{UInt8}, ranges) where T
    values = Vector{T}(undef, sum(length, ranges; init = 0) ÷ sizeof(T))
    #  the places of the arrays in the values, one after the other
    ends = accumulate(+, (length(range) ÷ sizeof(T) for range in ranges); init = 0)
    for (range, stop) in zip(ranges, ends), (k, pos) in enumerate(first(range):sizeof(T):last(range))
        values[stop - length(range) ÷ sizeof(T) + k] = rawelement(T, heap, pos, 1)
    end
    [view(values, stop - length(range) ÷ sizeof(T) + 1:stop) for (range, stop) in zip(ranges, ends)]
end

#  The columns of the table of the stream, as `read` gives them, except that the arrays of the fields that `viewed` chooses, which are viewable, are
#  views of the heap, which is read once. They are the last of the columns.
function readviews(viewed, io::IO, format::DataFormat, fields::Vector{BinaryField})
    begpos = position(io)
    table = read(io, Bintable, format, filter(!viewed, fields))
    chosen = filter(viewed, fields)
    isempty(chosen) && return table
    endpos = position(io)
    heaplen = max(format.param - max(format.heap - format.shape[1]*format.shape[2], 0), 0)
    seek(io, begpos + format.heap)
    heap = read(io, heaplen)
    length(heap) == heaplen || throw(ArgumentError("The file has fewer bytes than the header of the HDU says."))
    columns = [Symbol(field.name) => arrayviews(field.type, heap, arrayranges(io, field, format, begpos, field.pntr, heaplen)) for field in chosen]
    seek(io, endpos)
    merge(table, (; columns...))
end

#  The stored values of the physical values of a cell: the values of the offsets of Table 19 have the offset, and the values that are
#  not of the type of the field are inverted from the scale and the zero (Eq. 7), as the values of an array of an image are
#  The values of the data of a field are the stored values, which are written as they are, if the field has no scale, or has the scale of 1 and the zero
#  of 0 and does not have an offset of Table 11 (Sect. 7.3.2), or has no numbers
storedasis(field::BinaryField) = isnothing(field.scale) || field.type <: Union{Bool, BitVector, AbstractString} ||
    (field.scale == 1 && field.zero == 0 && !haskey(OFFSETTYPE, field.type))

#  The values of the type of a field that is scaled are its stored values (see `storedvalues`), and those of a `ScaledTable` are physical
isstored(field::BinaryField, value) = !storedasis(field) && typeof(value) == field.type
physicalcolumn(data::ScaledTable, field::BinaryField, k::Integer) = haskey(data.scales, Symbol(field.name)) ?
    columnof(data, field, k) : asphysical(field, columnof(data, field, k))

#  The name of TNULLn, which is the undefined value, for the message of a value that is not missing and is stored as TNULLn
blankname(field::BinaryField) = "TNULL of field $(field.name)"

#  The values of a column of the type of the field are the stored values, which are written as they are: a value that is TNULLn, which is the undefined value,
#  is a value that was meant to be undefined unless the column has `missing`, which says that the values are not. A column that has a value that is missing, and a
#  value that is TNULLn is an error, unless `check` is false. The values of another type are stored by their scale (see `storedcell`).
function checkcolumn(data, field::BinaryField, N::Integer; check::Bool = true)
    (check && field.null isa Integer && isnothing(field.pntr) && field.leng > 0) || return
    cells = [flatten(getcell(Bintable, data, field, j)) for j = 1:N]
    kind(cell) = cell isa AbstractArray ? nonmissingtype(eltype(cell)) : nonmissingtype(typeof(cell))
    all(cell -> ismissing(cell) || kind(cell) == field.type, cells) && any(hasmissing, cells) || return
    for cell in cells checkblank(cell, field.null, blankname(field); check) end
end

function storedcell(field::BinaryField, value; check::Bool = true, physical = nothing)
    #  The values of the data that are the physical values of floating-point stored values are inverted, if the data have the scale and the
    #  zero of the header
    if !isnothing(physical) && !isnothing(field.scale)
        physical == (field.scale, field.zero) || throw(ArgumentError("The scale and the zero of the data of field $(field.name), " *
            "$(physical[1]) and $(physical[2]), are not the TSCAL and the TZERO of the header, $(field.scale) and $(field.zero)."))
        warninexact(field.type, field.scale, field.zero; check)
        return invertscale(value, field.type, field.scale, field.zero)
    end
    storedasis(field) && return value isa AbstractArray && Missing <: eltype(value) ?
        checkblank(value, field.null, blankname(field); check) : value
    stored(values) = storedvalues(values, field.type, field.scale, field.zero, field.null; check, keys = ("TSCAL", "TZERO"), blank = blankname(field))
    value isa AbstractArray ? stored(value) : only(stored([value]))
end

#  Does the value, or the array of values, have an undefined value?
hasmissing(value) = value isa Missing || (value isa AbstractArray && any(ismissing, value))

#  The integer TNULLn of a field, which stands for an undefined value, is a value of the type of the field (Sect. 7.3.2), so that the undefined
#  values can be written
function missingstring(subject::AbstractString)
    "$subject a missing string, but the strings of a binary table have no undefined value: a null string, which begins with a NUL, is " *
        "read as the empty string (Sect. 7.3.3.1). Use the empty string."
end

function checknull(field::BinaryField)
    type, null = field.type, field.null
    (isnothing(null) || (type <: Union{UInt8, Int16, Int32, Int64} && typemin(type) <= null <= typemax(type))) && return
    throw(ArgumentError("TNULL of field $(field.name), $null, is not a value of the $type of the field, from $(typemin(type)) " *
        "to $(typemax(type)) (Sect. 7.3.2), so the undefined values cannot be written."))
end

#  The stored values (value - TZERO)/TSCAL of the physical values of floating-point or complex values (Eq. 7), whose undefined values are missing
function invertscale(values, type::Type, scale::Real, zero::Real)
    scale == 0 && throw(ArgumentError("The values cannot be written as stored values, since TSCAL is 0."))
    wide(x) = x isa Complex ? ComplexF64(x) : Float64(x)
    stored(x) = ismissing(x) ? missing : type((wide(x) - wide(zero)) / wide(scale))
    values isa AbstractArray ? map(stored, values) : stored(values)
end

function Base.write(io::IO, field::BinaryField, value::U; check::Bool = true, physical = nothing, kwds...) where
    U <: Union{AbstractArray, AbstractString, BitVector, Real, Complex, Missing}

    type, leng = field.type, field.leng
    #  A bit array has no undefined value (Sect. 7.3.3.1)
    type <: BitVector && hasmissing(value) && throw(ArgumentError("Field $(field.name) has a missing bit array, but no null value is " *
        "defined for bit arrays (Sect. 7.3.3.1)."))
    #  A field that has not one element has an array in every row: a value that is not an array is an array of the value, and a missing value
    #  is the array whose elements are all undefined, since the standard has undefined elements, but no undefined array
    if leng != 1 && !(type <: AbstractString || value isa AbstractArray)
        value = ismissing(value) ? Vector{Union{Missing, type}}(missing, leng) : [value]
    end
    #  The elements of an array are written, and the elements of the field that follow them, which are the elements that TDIMn does not
    #  use, are zeros, so that the field has its bytes in every row. An array that has more elements than the field has would shift the
    #  fields after it.
    n = value isa AbstractArray ? length(value) : 1
    type <: AbstractString || n <= leng || throw(ArgumentError("The array of field $(field.name) has $n elements, " *
        "but the field has $leng (Sect. 7.3.1)."))
    #  The strings have no undefined value: a null string, whose first character is a NUL, is read as the empty string (Sect. 7.3.3.1)
    type <: AbstractString && hasmissing(value) && throw(ArgumentError(missingstring("Field $(field.name) has")))
    #  A logical value is written as T or F, and an undefined value as a 0 byte (Sect. 7.3.3.1)
    type <: Bool && return leng == 0 ? 0 : write(io, padelements(encode.(Bool, value), leng, 0x00))
    #  The stored values of the physical values, and the undefined values, which are written as TNULLn (Sect. 7.3.2), or NaN for
    #  floating-point data
    value = storedcell(field, value; check, physical)
    hasmissing(value) && checknull(field)
    value = unsetmissing(value, field.null, type)

    if type <: AbstractString && value isa AbstractArray
        #  The strings of an array of strings are the characters of the field in order, with the number of characters of the first
        #  dimension of TDIMn (Sect. 7.3.2)
        dims = stringdims(field)
        isnothing(dims) && throw(ArgumentError("The array of strings of field $(field.name) needs the dimensions of TDIM, " *
            "whose first dimension is the number of characters of a string (Sect. 7.3.2), but " *
            (isnothing(field.dims) ? "the field has none." : "$(join(field.dims, " × ")) cannot be used: it has no characters in a string, " *
            "or more than the field has, or one dimension.")))
        bytes = reduce(vcat, [encode(String, string, dims[1]; check) for string in value]; init = UInt8[])
        length(bytes) > leng && throw(ArgumentError("The strings of field $(field.name) have $(length(bytes)) bytes, but the field has $leng."))
        write(io, vcat(bytes, fill(UInt8(' '), leng - length(bytes))))
    elseif type <: AbstractString
        write(io, encode(String, value, field.leng; check))
    elseif type <: BitVector
        write(io, encode(BitVector, BitVector(padelements(value, leng, false))))
    elseif leng == 0
        0
    elseif value isa AbstractArray
        write(io, hton.(padelements(value, leng, zero(type))))
    else
        write(io, hton(value))
    end
end

#  The elements of an array and the `pad` elements that follow them up to `leng` elements
padelements(values::AbstractArray, leng::Integer, pad) = length(values) < leng ? vcat(values, fill(pad, leng - length(values))) : values
padelements(value, leng::Integer, pad) = value

#  A complex value that has a NaN as its real part or as its imaginary part is undefined, as a whole, and is missing (Sect. 7.3.3.1)
nullcomplex(values::AbstractArray{<:Complex}) = any(undefinedcomplex, values) ? nullcomplexes(values) : values
nullcomplex(values) = values

#  The string of the bytes of a field of characters, which ends at the first ASCII NULL, since the characters after it are not defined, and
#  without the spaces that fill the field (Sect. 7.3.3.1)
function decode(::Type{String}, bytes::AbstractVector{UInt8})
    nul = findfirst(==(0x00), bytes)
    String(rstrip(String(bytes[1:(isnothing(nul) ? length(bytes) : nul - 1)])))
end

#  The characters of a field are the restricted set of ASCII text characters (Sect. 7.3.3.1), which is an error when the strings are written, unless the
#  check is turned off (`check = false`), where the bytes of the string are written as they are
checkascii(value::AbstractString; check::Bool = true) = !check || isascii(value) ? value : throw(ArgumentError("The string $(repr(value)) has " *
    "characters that are not ASCII, but the characters of a field of a binary table are the ASCII text characters (Sect. 7.3.3.1). " *
    "Use check = false to write the bytes of the string."))

#  The bytes of a string in a field of `width` bytes, which are filled with spaces. A string that is longer than the field is an error,
#  since its bytes would be those of the fields after it.
function encode(::Type{String}, value::AbstractString, width::Integer; check::Bool = true)
    checkascii(value; check)
    bytes = codeunits(value)
    length(bytes) > width && throw(ArgumentError("The string $(repr(value)) has $(length(bytes)) bytes, but the field has " *
        "$width (Sect. 7.3.3.1)."))
    vcat(bytes, fill(0x20, width - length(bytes)))
end

#  The values of the bytes of a logical field, which are an ASCII T for true, an ASCII F for false, and a 0
#  byte for undefined (Sect. 7.3.3.1). Any other byte is not a logical value, and is read as false. The
#  values have no missing if none of the bytes is 0.
function decode(::Type{Bool}, bytes::AbstractArray{UInt8})
    invalid = count(b -> !(b in (UInt8('T'), UInt8('F'), 0x00)), bytes)
    invalid > 0 && @warn "$invalid bytes of a logical field are not T, F, or 0; read as false."
    #  The element type has `missing` if a value is undefined, and keeps `Bool` even if all of the values are
    any(==(0x00), bytes) ? logicalvalues(bytes) : map(==(UInt8('T')), bytes)
end

encode(::Type{Bool}, value::Bool) = value ? UInt8('T') : UInt8('F')
encode(::Type{Bool}, ::Missing) = 0x00

#  The bits of a bit array are in order from the most significant bit of the first byte to the least significant bit of the last byte,
#  and the bits after the end of the array are zeros (Sect. 7.3.3.1)
decode(::Type{BitVector}, bytes::AbstractVector{UInt8}, len::Integer) =
    BitVector([bytes[(j-1) >> 3 + 1] & (0x80 >> ((j-1) & 7)) != 0 for j = 1:len])

function encode(::Type{BitVector}, value::BitVector)
    bytes = zeros(UInt8, sizeofbitvector(value))
    for j in findall(value)
        bytes[(j-1) >> 3 + 1] |= 0x80 >> ((j-1) & 7)
    end
    bytes
end

"""
	verifyheap!(cards, mankeys)

Warn if THEAP of a binary table is outside of the range that the standard allows (Sect. 7.3.2), and
return the cards unchanged. The heap starts THEAP bytes after the start of the main data table, so THEAP
cannot be less than NAXIS1*NAXIS2 or more than that plus PCOUNT, the bytes of the gap and the heap.
"""
function verifyheap!(cards::Cards, mankeys::AbstractDict)
	haskey(mankeys, "THEAP") || return cards
	heap = mankeys["THEAP"]
	#  THEAP is not used if PCOUNT is 0, since there is no heap (Sect. 7.3.2)
	if get(mankeys, "PCOUNT", 0) == 0
		@problem "THEAP must not be used if PCOUNT is 0 (Sect. 7.3.2), since there is no heap. It is not used."
		return cards
	end
	table = get(mankeys, "NAXIS1", 0) * get(mankeys, "NAXIS2", 0)
	if heap < table
		@problem "THEAP $heap is less than NAXIS1*NAXIS2, $table, and the heap overlaps the table."
	elseif heap > table + get(mankeys, "PCOUNT", 0)
		@problem "THEAP $heap is more than NAXIS1*NAXIS2 + PCOUNT, $(table + get(mankeys, "PCOUNT", 0)), and the heap is past the data."
	end
	cards
end

#  The structure of a binary table extension, which is an array of bytes with NAXIS = 2 axes, the length of a row and the number
#  of rows (Sect. 7.3.1)
function verifyrows(::Type{Bintable}, mankeys::AbstractDict)
	settle!(mankeys, "BITPIX", 8, "the integer 8")
	verifyvalue(mankeys, "NAXIS", 2:2, "the integer 2")
	verifyaxes(mankeys)
end

#  The bytes of the table, NAXIS1 × NAXIS2, and the bytes of the heap, PCOUNT, are at most the largest integer, so that the data can be read
#  and indexed (Sect. 7.3.1)
function verifysize(::Type{Bintable}, mankeys::AbstractDict)
    nbytes = BigInt(get(mankeys, "NAXIS1", 0)) * BigInt(get(mankeys, "NAXIS2", 0)) + BigInt(get(mankeys, "PCOUNT", 0))
    nbytes > typemax(Int) && throw(ArgumentError("The table is too large: NAXIS1 × NAXIS2 + PCOUNT, " *
        "$(get(mankeys, "NAXIS1", 0)) × $(get(mankeys, "NAXIS2", 0)) + $(get(mankeys, "PCOUNT", 0)) bytes, is more than " *
        "$(typemax(Int)) bytes."))
end

"""
	verifyfields!(Bintable, cards, mankeys)

Verify the keywords that describe the fields of a binary table extension, and return the cards unchanged
(Sect. 7.3.1 of the standard). It is an error, since the fields cannot be read, if TFIELDS
is negative. It is a warning, since the extra keywords are not used, if TFIELDS is more than 999, the maximum, or if TFORMn is present
for an n greater than TFIELDS. A header with no TFIELDS is not verified, and a missing TFORMn is an error of `verifymandatory`.
"""
function verifyfields!(::Type{Bintable}, cards::Cards, mankeys::AbstractDict)
	N = get(mankeys, "TFIELDS", nothing)
	isnothing(N) && return cards
	N < 0 && throw(ArgumentError("TFIELDS must be non-negative, but its value is $N."))
	N > MAXBINTABLEFIELDS && @problem "TFIELDS $N is more than the maximum of $MAXBINTABLEFIELDS."
	for key in sort!(collect(keys(mankeys)))
		m = match(r"^TFORM(\d+)$", key)
		!isnothing(m) && Base.parse(Int, m[1]) > N &&
			@problem "$key is beyond TFIELDS $N, and is not used."
	end
	cards
end

#  The keywords of a binary table extension from XTENSION to TFIELDS, where the shape is the length of a row and the number of rows
function tablekeys(::Type{Bintable}, format::DataFormat, nfields::Integer)
	M, N = length(format.shape) == 2 ? format.shape : (0, 0)
	Pair{String, Any}["XTENSION" => "BINTABLE", "BITPIX" => 8, "NAXIS" => 2, "NAXIS1" => M,
		"NAXIS2" => N, "PCOUNT" => format.param, "GCOUNT" => 1, "TFIELDS" => nfields]
end

#  The form of the value of TFORMn: a repeat count, the data type of Table 18 in upper case, and the characters that follow, which are
#  the type of the elements and the largest number of them of a variable-length array (Sect. 7.3.1)
const TFORMFORM = r"^(\d*)([PQ]?)([LXBIJKAEDCM])(.*)$"

#  The width of the strings of a field rAw of fixed length, and the largest length of those of a variable-length field, rPA(max)
const UNITWIDTH = r"^([0-9]+)"
const LARGESTLENGTH = r"^\(([0-9]+)\)"

#  (the strings of a variable-length field without a largest length may be of any length)
function stringwidth(::Type{Bintable}, form::AbstractString)
    m = match(TFORMFORM, form)
    (isnothing(m) || m[3] != "A") && return nothing
    isempty(m[2]) || return lengthof(match(LARGESTLENGTH, m[4]), typemax(Int))
    r = isempty(m[1]) ? 1 : something(tryparse(Int, m[1]), 0)
    w = lengthof(match(UNITWIDTH, m[4]), r)
    0 < w < r ? w : r
end
lengthof(::Nothing, default::Int) = default
lengthof(m::RegexMatch, default::Int) = something(tryparse(Int, m[1]), default)

#  The bits of an element of an array of a type of Table 18
codebits(::Type{T}) where T = 8sizeof(T)
codebits(::Type{BitVector}) = 1
codebits(::Type{String}) = 8

#  The bytes of the heap up to the end of the last array that a descriptor of the rows gives, of those that end within `limit` bytes
function heapend(rows::AbstractVector{UInt8}, forms::AbstractVector, width::Integer, limit::Integer)
    stop, offset = 0, 0
    for form in forms
        m = match(TFORMFORM, rstrip(form))
        bytes = formbytes(form)
        if !isempty(m[2]) && bytes > 0
            P = POINTERTYPE[m[2]]
            for start in offset+1:width:length(rows)
                count, at = ntoh.(reinterpret(P, rows[start:start+2sizeof(P)-1]))
                last_ = Int128(at) + cld(Int128(count)*codebits(BINARYTYPE[m[3]]), 8)
                count > 0 && at >= 0 && last_ <= limit && (stop = max(stop, Int(last_)))
            end
        end
        offset += bytes
    end
    stop
end

#  The forms of a table that has arrays in its heap, or nothing
function heapforms(mankeys::AbstractDict, width::Integer)
    number = get(mankeys, "TFIELDS", nothing)
    number isa Integer && all(j -> haskey(mankeys, "TFORM$j"), 1:number) || return nothing
    forms = [mankeys["TFORM$j"] for j = 1:number]
    bytes = formbytes.(forms)
    #  (the widths of a repeat count that is too large may overflow)
    all(n -> !isnothing(n) && 0 <= n <= width, bytes) && sum(Int128, bytes) <= width || return nothing
    any(form -> !isempty(match(TFORMFORM, rstrip(form))[2]), forms) ? forms : nothing
end

#  A PCOUNT that a table with a heap does not have with a value is that of the gap that THEAP leaves and of the arrays that the descriptors give
#  (Sect. 7.3.5), and is such that the data have the blocks of the file
function infer!(::Type{Bintable}, mankeys::AbstractDict, reskeys::AbstractDict, io::IO)
    ismissing(get(mankeys, "PCOUNT", missing)) || return false
    width, rows = get(mankeys, "NAXIS1", nothing), get(mankeys, "NAXIS2", nothing)
    width isa Integer && rows isa Integer && width > 0 && rows >= 0 || return false
    forms = heapforms(mankeys, width)
    table = Int128(width)*rows
    !isnothing(forms) && table <= unreadbytes(io) || return false
    blocks = datablocks(io)
    available = isnothing(blocks) ? typemax(Int) - table : max(Int128(BLOCKLEN)*blocks - table, 0)
    start = position(io)
    bytes = read(io, Int(table))
    seek(io, start)
    length(bytes) == table || return false
    theap = get(mankeys, "THEAP", nothing)
    gap = theap isa Integer ? Int(clamp(theap - table, 0, available)) : 0
    count = gap + heapend(bytes, forms, width, available - gap)
    #  (the data unit may have more blocks than the arrays fill)
    if !isnothing(blocks) && cld(table + count, BLOCKLEN) < blocks
        count = Int(max(Int128(BLOCKLEN)*(blocks - 1) - table + 1, filledbytes(io, blocks) - table))
    end
    @problem "PCOUNT is missing or has no value, but it is a mandatory keyword of a BINTABLE extension (Sect. 7.3.1). It is read as " *
        "$count, the bytes of the heap that the array descriptors give."
    mankeys["PCOUNT"] = count
    true
end

#  The PCOUNT of data that are written as they were read is that with which they were read, and that of a table with no rows, which has no arrays, is 0
readcount(source::LazyArray, mankeys::AbstractDict) = source.format.param
readcount(::Nothing, mankeys::AbstractDict) = get(mankeys, "NAXIS2", nothing) == 0 ? 0 : nothing

function recount!(::Type{Bintable}, cards::Cards, mankeys::AbstractDict, reskeys::AbstractDict, data)
    ismissing(get(mankeys, "PCOUNT", missing)) || return nothing
    count = readcount(lazysource(data), mankeys)
    isnothing(count) && return nothing
    @problem "PCOUNT is missing or has no value, but it is a mandatory keyword of a BINTABLE extension (Sect. 7.3.1)."
    mankeys["PCOUNT"] = count
    nothing
end
function complete!(::Type{Bintable}, cards::Cards, mankeys::AbstractDict, format::DataFormat)
    get!(mankeys, "PCOUNT", format.param)
    mankeys
end

function recounted(::Type{Bintable}, cards::Cards, format::DataFormat)
    j = findfirst(card -> card.key == "PCOUNT", cards)
    isnothing(j) || commentary(cards[j]) || ismissing(cards[j].value) || return cards
    kards = Card{<:Any}[card for card in cards]
    count = Card("PCOUNT", format.param)
    #  (a PCOUNT that is not there follows NAXIS2 (Sect. 7.3.1))
    isnothing(j) ? insert!(kards, something(findfirst(card -> card.key == "NAXIS2", kards), length(kards)) + 1, count) : (kards[j] = count)
    kards
end

#  The most combinations of the copies of TFORMn or ZFORMn that are tried
const MAXCHOICES = 1024

#  The bytes of a field of a form, or nothing if it is not one
formbytes(value) = nothing
function formbytes(value::AbstractString)
    m = match(TFORMFORM, rstrip(value))
    isnothing(m) || isnothing(tryparse(Int, "0" * m[1])) ? nothing : tformbytes("TFORM", value)
end

#  The copies of the forms with which the fields have the bytes of a row (Eq. 8), if only one combination of them does
function fitwidths(mankeys::AbstractDict, copies::AbstractDict, root::AbstractString, rowkey::AbstractString)
    none = Pair{String, ValueType}[]
    row, number = get(mankeys, rowkey, nothing), get(mankeys, "TFIELDS", nothing)
    row isa Integer && number isa Integer || return none
    all(j -> haskey(mankeys, "$root$j"), 1:number) || return none
    keys = ["$root$j" for j = 1:number]
    varied = filter(key -> haskey(copies, key), keys)
    isempty(varied) && return none
    prod(key -> length(copies[key]), varied; init = big(1)) <= MAXCHOICES || return none
    widths = [formbytes(mankeys[key]) for key in keys if !haskey(copies, key)]
    any(isnothing, widths) && return none
    fixed = sum(widths; init = 0)
    fits(choice) = all(!isnothing, formbytes.(choice)) && fixed + sum(formbytes.(choice)) == row
    fitting_ = [choice for choice in Iterators.product((copies[key] for key in varied)...) if fits(collect(choice))]
    length(fitting_) == 1 ? Pair{String, ValueType}[key => value for (key, value) in zip(varied, only(fitting_))] : none
end
fitrows(::Val{:BINTABLE}, mankeys::AbstractDict, copies::AbstractDict) =
    [fitwidths(mankeys, copies, "TFORM", "NAXIS1"); fitwidths(mankeys, copies, "ZFORM", "ZNAXIS1")]

#  The number of bytes of a field in a row of the table from the value of its TFORMn, which must be of the form rTa
function tformbytes(key::AbstractString, value)
    value isa AbstractString || throw(ArgumentError("$key must be a character string of the form rTa, but its value is $(repr(value))."))
    m = match(TFORMFORM, rstrip(value))
    if isnothing(m)
        case = occursin(r"^\d*[PQ]?[a-z]", value) ? ", and the format codes must be upper case" : ""
        throw(ArgumentError("$key must be of the form rTa, with a data type of Table 18: L, X, B, I, J, K, A, E, D, C, M, P, or Q" *
            "$case (Sect. 7.3.1), but its value is $(repr(value))."))
    end
    r = isempty(m[1]) ? 1 : Base.parse(Int, m[1])
    isempty(m[2]) || return min(r, 1)*2*sizeof(POINTERTYPE[m[2]])
    type = BINARYTYPE[m[3]]
    type <: BitVector ? sizeofbitvector(r) : type <: AbstractString ? r : r*sizeof(type)
end

#  The number of bytes of a row is the sum of the bytes of the fields (Eq. 8 of the standard), and is the value of NAXIS1. The fields
#  do not fit in a row that has fewer bytes, so the table cannot be read. The bytes of a row that no field has are not read, and are written
#  as zeros.
function rowbytes(mankeys::AbstractDict, reskeys::AbstractDict)
    N = get(mankeys, "TFIELDS", 0)
    N isa Integer && N > 0 && all(j -> haskey(reskeys, "TFORM$j"), 1:N) || return nothing
    nbytes = sum(tformbytes("TFORM$j", reskeys["TFORM$j"]) for j = 1:N)
    (get(mankeys, "NAXIS1", nbytes), nbytes)
end

function verifywidth(::Type{Bintable}, mankeys::AbstractDict, reskeys::AbstractDict)
    widths = rowbytes(mankeys, reskeys)
    isnothing(widths) && return nothing
    row, nbytes = widths
    row > nbytes && refuse("whose NAXIS1 is $row, but whose fields have $nbytes bytes in a row")
end

function verifyrowbytes(mankeys::AbstractDict, reskeys::AbstractDict)
    widths = rowbytes(mankeys, reskeys)
    isnothing(widths) && return nothing
    row, nbytes = widths
    row < nbytes && throw(ArgumentError("NAXIS1 is $row, but the fields of TFORMn have $nbytes bytes in a row, " *
        "which is the value that NAXIS1 must have (Eq. 8, Sect. 7.3.1)."))
    row > nbytes && problem("NAXIS1 is $row, but the fields of TFORMn have $nbytes bytes in a row, which is the value that NAXIS1 " *
        "must have (Eq. 8, Sect. 7.3.1)."; consequence = "The $(row - nbytes) bytes after the fields of a row are not read, and are written as zeros.",
        lost = "the $(row - nbytes) bytes after the fields of a row, which are not read, are written as zeros")
    nothing
end

#  The keywords that describe the fields (Sect. 7.3.2): TFORMn is of the form rTa, TTYPEn and TUNITn are character strings, TUNITn is a
#  units string, the names of the fields are unique without regard to the case, TSCALn and TZEROn are numbers that are not used for
#  the fields of type A, L, or X, TNULLn is an integer that is used only for the fields of type B, I, J, or K, TDISPn is a display format
#  of Table 20, and the minimum and maximum values are numbers.
function verifyfieldkeys(::Type{Bintable}, mankeys::AbstractDict, reskeys::AbstractDict)
    N = get(mankeys, "TFIELDS", 0)
    N isa Integer || return
    verifyrowbytes(mankeys, reskeys)
    names = Dict{String, Int}()
    #  The keywords of a field describe the values of the table that was compressed, whose type is that of ZFORMn, not that of the tile column TFORMn (Sect. 10.3.1)
    formkey = get(mankeys, "ZTABLE", false) === true ? "ZFORM" : "TFORM"
    for j = 1:N
        form = get(reskeys, "$formkey$j", nothing)
        isnothing(form) && continue
        #  (a value of another form is an error, also that of ZFORMn, which the sum of the bytes of a row does not have)
        tformbytes("$formkey$j", form)
        type = match(TFORMFORM, rstrip(form))[3]
        (haskey(reskeys, "TSCAL$j") || haskey(reskeys, "TZERO$j")) && type in ("A", "L", "X") &&
            @problem "TSCAL$j and TZERO$j must not be used for a field of type $type (Sect. 7.3.2). They are not used."
        haskey(reskeys, "TNULL$j") && !(type in ("B", "I", "J", "K")) && @problem "TNULL$j must not be used for a field of type " *
            "$type (Sect. 7.3.2), which is not an integer. It is not used."
        nulltype = get(NULLTYPES, type, nothing)
        null = get(reskeys, "TNULL$j", nothing)
        !isnothing(nulltype) && null isa Integer && !(typemin(nulltype) <= null <= typemax(nulltype)) && @problem "TNULL$j, $null, " *
            "is not a value of the $nulltype of its field, from $(typemin(nulltype)) to $(typemax(nulltype)) (Sect. 7.3.2), so no " *
            "value is undefined. The undefined values cannot be written."
        verifyextremes(reskeys, j, type)
        verifydims(reskeys, j, form)
        disp = get(reskeys, "TDISP$j", nothing)
        if disp isa AbstractString && !occursin(TDISPFORM, strip(disp))
            @problem "TDISP$j must be a display format of Table 20 (Sect. 7.3.2), but its value is $(repr(disp)). It is read as it is."
        elseif disp isa AbstractString
            #  The display format is one that Sect. 7.3.4 gives for the type of the field
            code = match(r"^[A-Z]+", strip(disp)).match
            code in DISPCODES[type] || @problem "TDISP$j, $(repr(strip(disp))), is not a display format for a field of type $type " *
                "(Sect. 7.3.4), which has the formats $(join(DISPCODES[type], ", ")). It is read as it is."
        end
        name = get(reskeys, "TTYPE$j", nothing)
        if name isa AbstractString && !isempty(strip(name))
            other = get(names, lowercase(rstrip(name)), 0)
            if other > 0
                renamed = rstrip(name) == rstrip(reskeys["TTYPE$other"]) ? " The column of the data of TTYPE$j is named $(rstrip(name))_$j." : ""
                @warn "TTYPE$j and TTYPE$other have the same name, $(repr(rstrip(name))), without regard to the case, but the " *
                    "names of the fields should be unique (Sect. 7.3.2).$renamed"
            else
                names[lowercase(rstrip(name))] = j
            end
        end
    end
    nothing
end

#  The dimensions of TDIMn have no more elements than the field has, whose repeat count is that of its TFORMn (Sect. 7.3.2). An array of a
#  variable-length field has as many elements as its row says, and a field of no elements has no use of the dimensions, so they are not checked
#  here. The bits of a field of type X are elements too, and the repeat count is the number of bits. A malformed value is not checked either, since `parsedims` says that it is not read.
function verifydims(reskeys::AbstractDict, j::Integer, form::AbstractString)
    value = get(reskeys, "TDIM$j", nothing)
    value isa AbstractString || return
    dims = tdimshape(value)
    isnothing(dims) && return
    count, pointer = match(TFORMFORM, rstrip(form))
    isempty(pointer) || return
    leng = isempty(count) ? 1 : parse(Int, count)
    #  a field of no elements has no use of the dimensions either
    0 < leng < prod(dims) && @problem "TDIM$j, $(join(dims, " × ")), has $(prod(dims)) elements, more than the $leng of TFORM$j " *
        "(Sect. 7.3.2). It is read as it is, so TDIM$j is not used."
end

#  The minimum and maximum values of a column, TDMINn and TDMAXn, and the minimum and maximum valid values, TLMINn and TLMAXn, have the data
#  type of the physical values of the column, an integer or a floating-point number (Sect. 7.3.2). The physical values of a field of type B,
#  I, J, or K are integers if TSCALn is 1 and TZEROn is an integer, and those of a field of type E or D are floating-point numbers.
function verifyextremes(reskeys::AbstractDict, j::Integer, type::AbstractString)
    type in ("B", "I", "J", "K", "E", "D") || return
    scale, zero = get(reskeys, "TSCAL$j", 1), get(reskeys, "TZERO$j", 0)
    integers = type in ("B", "I", "J", "K") && scale isa Real && zero isa Real && scale == 1 && isinteger(zero)
    for key in ("TDMIN$j", "TDMAX$j", "TLMIN$j", "TLMAX$j")
        value = get(reskeys, key, nothing)
        (value isa Real && !(value isa Bool)) || continue
        if integers && !(value isa Integer)
            @problem "$key must be an integer, since the values of field $j are integers (Sect. 7.3.2), but its value is $(repr(value)). " *
                "It is read as it is."
        elseif !integers && value isa Integer
            @problem "$key must be a floating-point number, since the values of field $j are floating-point numbers (Sect. 7.3.2), " *
                "but its value is $(repr(value)). It is read as it is."
        end
    end
end

#  The codes of the display formats of Table 20 that a field of each data type of Table 18 has (Sect. 7.3.4): characters are Aw and logical
#  values are Lw; the integers, and the bits, are Iw.m, Bw.m, Ow.m, and Zw.m, or are real values, Fw.d, Ew.d, Dw.d, ENw.d, and ESw.d, as they
#  are for scaled values; the real and complex values are real values; and Gw.d is for the data of any type.
const DISPCODES = let integer = ["I", "B", "O", "Z", "F", "E", "D", "EN", "ES", "G"], real = ["F", "E", "D", "EN", "ES", "G"]
    Dict("A" => ["A", "G"], "L" => ["L", "G"], "X" => integer, "B" => integer, "I" => integer, "J" => integer, "K" => integer,
        "E" => real, "D" => real, "C" => real, "M" => real)
end

#  The types of the stored values of the fields that have an integer TNULLn, B, I, J, and K
const NULLTYPES = Dict("B" => UInt8, "I" => Int16, "J" => Int32, "K" => Int64)

#  The first rows of the table are shown with the display formats of its fields (see `showtable`)
showdata(io::IO, ::Type{Bintable}, hdu::HDU) = showtable(io, hdu)
