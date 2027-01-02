####    ZTable HDU functions (Sect. 10.3 of the standard)

#  A compressed table is a binary table whose rows are the tiles of rows of another table (ZTABLE = T). Each of its columns has the bytes of a column of the rows of a tile compressed by the
#  algorithm of ZCTYPn, as a variable-length array of bytes (TFORMn = '1QB'). The header of the table that was compressed is the header of the compressed table, except for the keywords of its
#  structure (NAXIS1, NAXIS2, PCOUNT, THEAP, and TFORMn), which are ZNAXIS1, ZNAXIS2, ZPCOUNT, ZTHEAP, and ZFORMn. The data of the HDU are the data of the table that was compressed.
struct ZTable <: AbstractHDU end
layout(::Type{ZTable}) = :bintable
restored(::Type{ZTable}, cards::Cards) = cards

#  A compressed table is a binary table, so it is tried before the Bintable HDU
detectpriority(::Type{ZTable}) = 1
recorded(::Type{ZTable}, cards::Cards) = named(get(cards, STANDARDKEY, nothing))
options(::Type{ZTable}, standard::Standard, kwds) = (; kwds..., standard = Symbol(standard))
frommandatory(::Type{ZTable}, mankeys) = isequal(xtensionvalue(mankeys), "BINTABLE") && get(mankeys, "ZTABLE", false) === true
registerhdu!(ZTable)
#  The keywords of the WCSs are those of the columns of the table that was compressed (Sect. 10.3.1)
columnar(::Type{ZTable}) = Bintable
original(::Type{ZTable}, cards::Cards) = originalcards(cards)

#  The mandatory and reserved keywords of the HDU (see `getreservedkeys`): the keywords of the table that was compressed are reserved too, since the fields of the HDU have them
union!(MANDATORYKEYS, ["ZTABLE", "ZNAXIS", "ZPCOUNT", "ZFORM", "ZCTYP", "ZTILELEN"])
union!(RESERVEDKEYS, ["ZTABLE", "ZNAXIS", "ZPCOUNT", "ZFORM", "ZCTYP", "ZTILELEN", "FZTILELN", "FZALGOR", "FZALG", "ZTHEAP", "ZHECKSUM", "ZDATASUM"])

#  The fill after the data is zeros, as for a binary table (see `verifyfill`)
fillrule(::Type{ZTable}) = (0x00, "zeros", "Sect. 7.3.3")

#  The values of ZCTYPn (Sect. 10.3.5 and Table 36 of the standard)
const ZTABLEALGORITHMS = ["RICE_1", "GZIP_1", "GZIP_2", "NOCOMPRESS"]
#  The names of the algorithms in the directives that cfitsio has besides them
const ZTABLEALIASES = Dict("GZIP" => "GZIP_1")
#  The most bytes of the rows of a tile if the number of its rows is not given, which is that of cfitsio
const ZTABLETILEBYTES = 10_000_000

"""
    ZTableField(table, fields, format, tilelen, algorithms)

The descriptor of a compressed table: the fields of the table of tiles that is in the file (`table`), the fields (`fields`) and the format (`format`) of the table that was compressed, the number of
rows of each tile (`tilelen`, ZTILELEN), and the algorithm of each column (`algorithms`, ZCTYPn).
"""
struct ZTableField <: AbstractField
    table::Vector{BinaryField}
    fields::Vector{BinaryField}
    format::DataFormat
    tilelen::Int
    algorithms::Vector{String}
end

"""
	Base.size(hdu::HDU{ZTable})

The dimensions of the table that a ZTABLE extension holds, which are its width in bytes and its number of rows, ZNAXIS1 and ZNAXIS2, not the NAXISn of the table of the compressed tiles that is in
the file.
"""
Base.size(hdu::HDU{ZTable}) = (wholenumber(getfield(hdu, :cards), "ZNAXIS1", 0), wholenumber(getfield(hdu, :cards), "ZNAXIS2", 0))

#  Whether the header has the THEAP of the table that was compressed, which is past the data that PCOUNT counts (see `measure`)
keptheap(mankeys::AbstractDict, reskeys::AbstractDict) = !haskey(reskeys, "ZTHEAP") && pastdata((get(mankeys, key, 0) for key in ("THEAP", "NAXIS1", "NAXIS2", "PCOUNT"))...)
pastdata(heap::Integer, width::Integer, rows::Integer, param::Integer) = heap > width * rows + param
pastdata(heap, width, rows, param) = false

#  The keywords of a compressed table, besides those of the binary table that holds it (Sect. 10.3.1)
const ZTABLETYPES = Dict{String, Tuple}("ZNAXIS" => SIZE, "ZNAXISn" => SIZE, "ZPCOUNT" => SIZE, "ZTILELEN" => SIZE, "ZTHEAP" => SIZE, "ZHECKSUM" => TEXT, "ZDATASUM" => TEXT)
keywords(::Type{ZTable}) = ZTABLETYPES

#  The keywords that describe the compressed table are integers (Sect. 10.3.1), and the header is that of a binary table
function verify!(standard::Standard, ::Type{ZTable}, cards::Cards, mankeys::AbstractDict, reskeys::AbstractDict)
    cards = verify!(standard, Bintable, cards, keptheap(mankeys, reskeys) ? filter(pair -> pair.first != "THEAP", mankeys) : mankeys, reskeys)
    #  (a table has two axes, which a compressed table does not have a keyword for)
    axes_ = Dict{AbstractString, ValueType}("ZNAXIS" => 2)
    verifytypes!(keywords(ZTable), axes_, mankeys, reskeys)
    verifymandatory(ZTable, cards, mankeys, reskeys)
    verifyextent(axes_, mankeys, reskeys)
    verifycompressed(cards, mankeys, reskeys)
    cards
end

#  The keywords of a compressed table that are mandatory besides those of its binary table (Sect. 10.3.1), which are anywhere in the header
mandatory(::Type{ZTable}, mankeys::AbstractDict) = (header = "a compressed table", section = "Sect. 10.3.1",
    ordered = (), others = ("ZTABLE", "ZNAXIS1", "ZNAXIS2", "ZTILELEN", "ZFORMn"), sequence = (), fixed = ("ZPCOUNT", "ZCTYPn"))

#  ZPCOUNT, the size of the heap of the table, which a table that has columns of arrays cannot be read without, is mandatory too (Sect. 10.3.1)
function verifycompressed(cards::Cards, mankeys::AbstractDict, reskeys::AbstractDict)
    haskey(mankeys, "XTENSION") || return nothing
    has(key) = haskey(mankeys, key) || haskey(reskeys, key)
    valueof(key) = get(() -> get(reskeys, key, nothing), mankeys, key)
    ncols = get(mankeys, "TFIELDS", 0)
    has("ZPCOUNT") && return nothing
    message = "ZPCOUNT is missing, but it is a mandatory keyword of a compressed table (Sect. 10.3.1)."
    any(j -> isvariable(valueof("ZFORM$j")), 1:ncols) && throw(ArgumentError("$message The arrays of the table are in the heap, whose size it is."))
    @problem "$message It is read as 0."
end

#  The keywords that describe arrays are not used for a table, compressed or not
verifyunused(::Type{ZTable}, cards::Cards) = verifyunused(Bintable, cards)

#  The format of the data on the disk is that of a binary table
DataFormat(::Type{ZTable}, data::Union{Missing, AbstractArray, NamedTuple, Tuple}, mankeys::Dict{S, V}) where {S <: AbstractString, V <: ValueType} = DataFormat(Bintable, missing, mankeys)
verify!(::Type{ZTable}, cards::Cards, format::DataFormat, mankeys::AbstractDict) = verify!(Bintable, cards, format, mankeys)

function FieldFormat(::Type{ZTable}, format::DataFormat, reskeys::Dict{S, V}, data::Union{Missing, AbstractArray, NamedTuple, Tuple}; kwds...) where {S <: AbstractString, V <: ValueType}
    table = FieldFormat(Bintable, format, reskeys, missing; kwds...)
    for key in ("ZNAXIS1", "ZNAXIS2", "ZTILELEN")
        haskey(reskeys, key) || throw(ArgumentError("$key is missing, but it is a mandatory keyword of a compressed table (Sect. 10.3.1)."))
    end
    width, nrows, tilelen = reskeys["ZNAXIS1"], reskeys["ZNAXIS2"], reskeys["ZTILELEN"]
    (width >= 0 && nrows >= 0) || throw(ArgumentError("ZNAXIS1 and ZNAXIS2 are the width in bytes and the number of rows of the table, which are not negative, but they are $width and $nrows (Sect. 10.3.1)."))
    tilelen >= 1 || throw(ArgumentError("ZTILELEN is the number of rows of a tile, which is 1 or more, but it is $tilelen (Sect. 10.3.1)."))
    original = Dict{AbstractString, ValueType}(reskeys)
    algorithms = String[]
    for j in 1:length(table)
        missed(key) = throw(ArgumentError("$key is missing, but TFIELDS is $(length(table)) (Sect. 10.3.1)."))
        haskey(reskeys, "ZFORM$j") || missed("ZFORM$j")
        original["TFORM$j"] = reskeys["ZFORM$j"]
        #  cfitsio writes no ZCTYPn for a field of no bytes, which has nothing to compress
        algorithm = haskey(reskeys, "ZCTYP$j") ? word(reskeys, "ZCTYP$j") : tformbytes("ZFORM$j", reskeys["ZFORM$j"]) == 0 ? "GZIP_1" : UNSAID
        #  (the header of a table with a column whose algorithm is not known is read, and its bytes are copied, but it cannot be decompressed)
        algorithm == UNSAID && @problem "ZCTYP$j is missing, but it is a mandatory keyword of a compressed table (Sect. 10.3.1). It is read as " *
            "it is, but its table cannot be decompressed."
        algorithm in ZTABLEALGORITHMS || algorithm == UNSAID ||
            @problem "ZCTYP$j is $(repr(algorithm)), but it is one of $(join(ZTABLEALGORITHMS, ", ", " or ")) (Sect. 10.3.5). It is read as it is, but its table cannot be decompressed."
        push!(algorithms, algorithm)
    end
    param = Int(get(reskeys, "ZPCOUNT", 0))
    param >= 0 || throw(ArgumentError("ZPCOUNT is the number of bytes of the heap of the table, which is not negative, but it is $param (Sect. 10.3.1)."))
    nrows == 0 || width <= (typemax(Int) - param) ÷ nrows || throw(ArgumentError("The table of ZNAXIS2 = $nrows rows of ZNAXIS1 = $width bytes has more bytes than can be read (Sect. 10.3.1)."))
    ntiles = cld(nrows, tilelen)
    format.shape[2] > ntiles && @problem "NAXIS2 of the compressed table is $(format.shape[2]), but the table has $ntiles tiles of $tilelen rows, which are its rows (Sect. 10.3.1). The rows after them are not read."
    shape = (Int(width), Int(nrows))
    original_format = DataFormat(UInt8, prod(shape) + param, shape, param, 1, something(wholenumber(get(reskeys, "ZTHEAP", prod(shape))), prod(shape)))
    fields = FieldFormat(Bintable, original_format, original, missing; kwds...)
    nbytes = sum(length(field.slice) for field in fields; init = 0)
    nbytes <= width || throw(ArgumentError("ZNAXIS1 is $width, but the fields ZFORMn of the table have more bytes (Sect. 10.3.1)."))
    nbytes == width || @problem "ZNAXIS1 is $width, but the fields ZFORMn of the table have $nbytes bytes in a row, which is the value that ZNAXIS1 must have (Eq. 8, Sect. 10.3.1). It is read as it is."
    ZTableField(table, fields, original_format, Int(tilelen), algorithms)
end

#  cfitsio keeps the THEAP of the table that it compresses in the header of the compressed table, and writes the heap there, but does not count the gap that this leaves before the heap in PCOUNT, so
#  the data that are in the file have the bytes of the gap more than the header says. It is known by the compressed arrays, which end after the bytes that the header says
function measure(::Type{ZTable}, io::IO, cards::Cards, format::DataFormat, fields::ZTableField, ::CFITSio)
    gap = format.heap - prod(format.shape)
    (gap > 0 && !haskey(cards, "ZTHEAP")) || return (format, fields)
    last = heapend(io, format, fields)
    (!isnothing(last) && last <= format.param < gap + last) || return (format, fields)
    @warn "THEAP is $(format.heap), where the heap of the compressed table is, but PCOUNT, $(format.param), does not count the $gap bytes of the gap before it (Sect. 7.3.5), as cfitsio writes a table " *
        "whose THEAP it keeps. The data are read with the gap."
    measured = DataFormat(format.type, format.leng + gap, format.shape, format.param + gap, format.group, format.heap)
    table = fields.format
    #  (the THEAP is that of the table that was compressed)
    table = DataFormat(table.type, table.leng, table.shape, table.param, table.group, format.heap)
    (measured, ZTableField(fields.table, fields.fields, table, fields.tilelen, fields.algorithms))
end

#  The byte of the heap that is after the last of the compressed arrays of the columns, which the descriptors of the compressed table at the position of `io` say, or nothing if the data end before
#  the descriptors
function heapend(io::IO, format::DataFormat, fields::ZTableField)
    rowbytes, nrows = format.shape
    start = position(io)
    bytes = read(io, rowbytes * nrows)
    seek(io, start)
    length(bytes) == rowbytes * nrows || return nothing
    last = 0
    for field in fields.table, tile in 1:nrows
        isnothing(field.pntr) && continue
        at = (tile - 1) * rowbytes + first(field.slice) - 1
        last = max(last, integerat(bytes, field.pntr, at) + integerat(bytes, field.pntr, at + sizeof(field.pntr)))
    end
    last
end

#  The data that were measured (see `measure`) have the gap, which the header does not count
function agrees(::Type{ZTable}, format::DataFormat, read::DataFormat)
    gap = read.heap - prod(read.shape)
    format == read || format == DataFormat(read.type, read.leng - gap, read.shape, read.param - gap, read.group, read.heap)
end

#  The THEAP that cfitsio keeps (see `measure`) is the ZTHEAP of the table that was compressed, which the header does not have
function restate(hdu::HDU{ZTable})
    cards = getfield(hdu, :cards)
    source = lazysource(getfield(hdu, :data))
    (isnothing(source) || haskey(cards, "ZTHEAP") || source.fields.format.heap == prod(source.fields.format.shape)) && return cards
    Card{<:Any}[card.key == "THEAP" ? rename(card, "ZTHEAP") : card for card in cards]
end

#  A table that has a column of an algorithm that is not known cannot be decompressed (see `decodable`), but one of no rows has nothing to decompress
unknown(fields::ZTableField) = fields.format.shape[2] == 0 ? nothing : findfirst(!in(ZTABLEALGORITHMS), fields.algorithms)
decodable(::Type{ZTable}, fields::ZTableField, standard::Standard) = isnothing(unknown(fields))
function check(fields::ZTableField)
    j = unknown(fields)
    isnothing(j) || throw(ArgumentError("The table cannot be decompressed: ZCTYP$j $(said(fields.algorithms[j])), but it is one of $(join(ZTABLEALGORITHMS, ", ", " or ")) (Sect. 10.3.5)."))
end
#  The algorithm of a column that has no ZCTYPn, which cannot be known: the bytes of GZIP_1 and of GZIP_2 are alike
const UNSAID = ""
said(algorithm::AbstractString) = algorithm == UNSAID ? "is missing" : "is $(repr(algorithm))"

isvariable(form) = form isa AbstractString && occursin(r"^\s*\d*[PQ]", form)

#  RICE_1 is for the integers that the standard that is followed compresses by it (see `isrice`), whose bytes are read all the same
function verify!(standard::Standard, ::Type{ZTable}, cards::Cards, fields::ZTableField)
    for (j, (field, algorithm)) in enumerate(zip(fields.fields, fields.algorithms))
        algorithm == "RICE_1" && !(isnothing(field.pntr) && isempty(field.slice)) && !isrice(field.type, standard) &&
            @warn "ZCTYP$j is 'RICE_1', but the column $j has the type $(field.type), and $(ricetypes(standard)). It is read as it is."
    end
    verifyalgorithms(standard, fields.algorithms)
    unnamed(standard, cards, fields)
end

#  A column that is not compressed, which the standard has (Sect. 10.3.5), is not read by cfitsio
verifyalgorithms(::Standard, algorithms) = nothing
function verifyalgorithms(::CFITSio, algorithms)
    j = findfirst(==("NOCOMPRESS"), algorithms)
    isnothing(j) || @warn "ZCTYP$j is 'NOCOMPRESS', but cfitsio has no columns that are not compressed, so it cannot read this table. Use standard = :fitsv4 for no warning."
end
ricetypes(::CFITSio) = "cfitsio compresses by RICE_1 the integers of 1, 2, and 4 bytes"
ricetypes(::FITSv4) = "RICE_1 is for integers (Sect. 10.4.1)"

#  cfitsio writes no ZCTYPn for a field of no bytes, but the keyword is mandatory (Sect. 10.3.1)
unnamed(::CFITSio, cards::Cards, fields::ZTableField) = nothing
function unnamed(::FITSv4, cards::Cards, fields::ZTableField)
    for j in 1:length(fields.fields)
        haskey(cards, "ZCTYP$j") || fields.algorithms[j] == UNSAID || @warn "ZCTYP$j is missing, but it is a mandatory keyword of a compressed table (Sect. 10.3.1), which cfitsio does not write for a column of no bytes."
    end
end

#  The bytes of an element of the field of an algorithm, which is the size of the bytes that are shuffled by GZIP_2, and of the integers of RICE_1
shufflesize(field::BinaryField, standard::Standard) = field.type <: Union{Bool, AbstractString, BitVector} ? 1 : numbersize(field.type, standard)
#  The bytes of a number. A complex number is two floating-point numbers, which are shuffled each (Sect. 10.4.2), but cfitsio does not shuffle it
numbersize(::Type{T}, ::Standard) where T = sizeof(T)
numbersize(::Type{<:Complex}, ::CFITSio) = 1
numbersize(::Type{Complex{T}}, ::FITSv4) where T = sizeof(T)

#  The same for the arrays of a variable-length column, whose single-precision complex numbers cfitsio shuffles as numbers of 8 bytes, though it does not shuffle those of a column of a fixed
#  size, nor the double-precision ones
arraysize(field::BinaryField, standard::CFITSio) = field.type <: ComplexF32 ? sizeof(field.type) : shufflesize(field, standard)
arraysize(field::BinaryField, standard::FITSv4) = shufflesize(field, standard)

#  The bytes of an element of the field, which are those of a number, a character, a logical, or a byte of the bits
elementbytes(field::BinaryField) = field.type <: Union{Bool, AbstractString, BitVector} ? 1 : sizeof(field.type)

#  The bits of an element of the field, and the bytes of an array of `count` elements of `bits` bits, whose last byte is filled with zeros
elementbits(field::BinaryField) = field.type <: BitVector ? 1 : 8 * elementbytes(field)
arraybytes(bits::Integer, count::Integer) = cld(count * bits, 8)

#  The big-endian integer of the bytes of a vector at the offset `offset` (the bytes before it are `offset`)
function integerat(bytes::AbstractVector{UInt8}, ::Type{T}, offset::Integer) where T <: Integer
    0 <= offset && offset + sizeof(T) <= length(bytes) || throw(ArgumentError("The data of the compressed table end before the descriptor of an array at byte $(offset + 1)."))
    rawelement(T, bytes, offset + 1, 1)
end

#  The bytes that a compressed array has, which are `count` bytes of the heap at the offset `offset` after the table
function heapbytes(bytes::AbstractVector{UInt8}, heap::Integer, offset::Integer, count::Integer)
    first = heap + offset
    first >= 0 && count >= 0 && first + count <= length(bytes) || throw(ArgumentError("An array of the heap of the compressed table is $count bytes at the offset $offset, which are not in the data."))
    view(bytes, first + 1:first + count)
end

#  The types of the integers that Rice compresses, of 1, 2, 4, and 8 bytes
const RICETYPES = (Int8, Int16, Int32, Int64)

#  The arrays that the columns of the tiles of one task are decompressed with, which are reused: the bytes of a column of a tile, the shuffled bytes of GZIP_2, the descriptors of the arrays of a
#  column, and the workspaces of gzip and of Rice, which has one for each size of integer
struct ColumnSpace{W <: Workspace, R <: Tuple}
    raw::Vector{UInt8}
    shuffled::Vector{UInt8}
    descriptors::Vector{UInt8}
    gzip::W
    rice::R
end
ColumnSpace() = ColumnSpace(UInt8[], UInt8[], UInt8[], Workspace(Gzip{UInt8}()), map(T -> Workspace(RiceSpace(UInt8[], unsignedtype(T)[])), RICETYPES))
Base.close(space::ColumnSpace) = close(space.gzip)

#  The number of bytes that the `compressed` bytes of `count` elements of `size` bytes decompress to: a gzip stream says its own
decompressedsize(algorithm::AbstractString, compressed::Contiguous{UInt8}, size::Integer, count::Integer) =
    algorithm == "RICE_1" ? size * count : algorithm in ("GZIP_1", "GZIP_2") ? gzipsize(compressed, UInt8) : length(compressed)

#  The integers of the type `T` that the Rice bytes are of, as the big-endian bytes of `out`
function ricebytes!(out::AbstractVector{UInt8}, ::Type{T}, compressed::Contiguous{UInt8}) where T
    #  (a column of no elements has no integers, of which Rice has at least one)
    isempty(out) && return out
    values = reinterpret(T, out)
    decode!(values, Rice{T}(; npix = length(values)), compressed)
    values .= hton.(values)
    out
end

#  The bytes of the elements of `size` bytes of a column that were compressed by the algorithm, which `compressed` has, in `out`
function decompressbytes!(out::Contiguous{UInt8}, algorithm::AbstractString, compressed::Contiguous{UInt8}, size::Integer, space::ColumnSpace)
    if algorithm == "RICE_1"
        #  (cfitsio does not write RICE_1 of 64-bit integers, which the standard allows: they are read with either standard, and `verify` says so for cfitsio)
        size in (1, 2, 4, 8) || throw(ArgumentError("RICE_1 compresses the 1, 2, 4, or 8-byte integers (Sect. 10.4.1), but the elements of the column have $size bytes."))
        ricebytes!(out, integertype(size), compressed)
    elseif algorithm == "GZIP_1" || algorithm == "GZIP_2" && size == 1
        decode!(out, Gzip{UInt8}(), compressed; space = space.gzip)
    elseif algorithm == "GZIP_2"
        shuffled = resize!(space.shuffled, length(out))
        decode!(shuffled, Gzip{UInt8}(), compressed; space = space.gzip)
        unshufflebytes!(out, shuffled, size)
    else
        length(compressed) == length(out) || throw(ArgumentError("An array of the compressed table that is not compressed has $(length(compressed)) bytes, not $(length(out))."))
        copyto!(out, compressed)
    end
    out
end

#  Put the bytes of a field of the rows `rows`, `span` bytes for each, which are one after the other in `raw`, in their places in the rows of `width` bytes of the table, from the byte `start` of a row
function scatterrows!(table::Vector{UInt8}, raw::Vector{UInt8}, rows::UnitRange{Int}, width::Int, start::Int, span::Int)
    for (i, row) in enumerate(rows)
        copyto!(table, (row - 1) * width + start, raw, (i - 1) * span + 1, span)
    end
    table
end

#  The bytes of the column `j` of the tile `tile`, which are decompressed and put in the places of the rows of the table that was compressed, in the `buffer` of its rows and its heap
function decompresscolumn!(buffer::Vector{UInt8}, fields::ZTableField, bytes::Vector{UInt8}, format::DataFormat, tile::Integer, j::Integer, standard::Standard, space::ColumnSpace)
    width, nrows = fields.format.shape
    tilelen = fields.tilelen
    rowbytes, heap = format.shape[1], format.heap
    rows = (tile - 1) * tilelen + 1:min(tile * tilelen, nrows)
    field = fields.fields[j]
    #  (a field of no bytes has no values, and its tiles no bytes)
    isnothing(field.pntr) && isempty(field.slice) && return nothing
    #  the descriptor of the compressed array of the column in the row of the tile
    pntr = fields.table[j].pntr
    isnothing(pntr) && throw(ArgumentError("The column $j of the compressed table is not a variable-length array (TFORM$j), but each of its rows is the compressed bytes of a tile (Sect. 10.3.2)."))
    at = (tile - 1) * rowbytes + first(fields.table[j].slice) - 1
    count, offset = integerat(bytes, pntr, at), integerat(bytes, pntr, at + sizeof(pntr))
    cell = heapbytes(bytes, heap, offset, count)
    algorithm = fields.algorithms[j]
    size = shufflesize(field, standard)
    if isnothing(field.pntr)
        span = length(field.slice)
        nbytes = span * length(rows)
        n = decompressedsize(algorithm, cell, size, nbytes ÷ size)
        n == nbytes || throw(ArgumentError("The column $j of the tile $tile has $n bytes, but its $(length(rows)) rows have $nbytes."))
        raw = resize!(space.raw, nbytes)
        decompressbytes!(raw, algorithm, cell, size, space)
        scatterrows!(buffer, raw, rows, width, first(field.slice), span)
    else
        #  the arrays of the rows are compressed each, and their descriptors, and those of the table that was compressed, are compressed by GZIP_1 (Sect. 10.3.6): the descriptors of the table
        #  that was compressed are the number of elements and the offset of the array in its heap, and those of the compressed arrays are the bytes and the offset in the heap of the compressed
        #  table (their order is that of the standard: see `descriptorstarts`)
        descriptors = resize!(space.descriptors, gzipsize(cell, UInt8))
        decode!(descriptors, Gzip{UInt8}(), cell; space = space.gzip)
        n, pair = length(rows), 2 * sizeof(field.pntr)
        length(descriptors) == n * (16 + pair) || throw(ArgumentError("The descriptors of the column $j of the tile $tile are $(length(descriptors)) bytes, but its $n rows have $(n * (16 + pair))."))
        restorearrays!(buffer, field.pntr, descriptors, bytes, rows, width, first(field.slice), heap, fields.format.heap, algorithm, arraysize(field, standard), elementbits(field), standard, space, tile, j)
    end
    nothing
end

#  The arrays of the rows of a tile of a variable-length column, which are decompressed to their places in the heap of the table that was compressed, whose offset is `start`, and their descriptors,
#  of the type `P`, in the rows
function restorearrays!(buffer::Vector{UInt8}, ::Type{P}, descriptors::Vector{UInt8}, bytes::Vector{UInt8}, rows::UnitRange{Int}, width::Int, place::Int, heap::Int, start::Int,
    algorithm::String, size::Int, bits::Int, standard::Standard, space::ColumnSpace, tile::Integer, j::Integer) where P <: Integer

    n, pair = length(rows), 2 * sizeof(P)
    originals, compressed = descriptorstarts(standard, n, pair)
    absent = 0
    for (i, row) in enumerate(rows)
        at = originals + pair * (i - 1)
        ocount, ooffset = integerat(descriptors, P, at), integerat(descriptors, P, at + sizeof(P))
        ccount, coffset = integerat(descriptors, Int64, compressed + 16 * (i - 1)), integerat(descriptors, Int64, compressed + 16 * (i - 1) + 8)
        #  (the compressed array of every row is in the heap, which the descriptors of the other standard are not)
        packed = heapbytes(bytes, heap, coffset, ccount)
        lost = ocount != 0 && isempty(packed)
        absent += lost
        if ocount != 0 && !lost
            original = arraybytes(bits, ocount)
            asis = isasis(standard, length(packed), original)
            nbytes = asis ? original : decompressedsize(algorithm, packed, size, original ÷ size)
            first = start + ooffset
            nbytes == 0 || first >= 0 && first + nbytes <= length(buffer) || throw(ArgumentError("An array of the column $j of the tile $tile is $nbytes bytes at the offset $ooffset of the heap, which are not in the table."))
            if nbytes > 0
                array = view(buffer, first + 1:first + nbytes)
                asis ? copyto!(array, packed) : decompressbytes!(array, algorithm, packed, size, space)
            end
        end
        copyto!(buffer, (row - 1) * width + place, descriptors, at + 1, pair)
        lost && fill!(view(buffer, (row - 1) * width + place .+ (0:sizeof(P) - 1)), 0x00)
    end
    absent == 0 || @warn "Arrays of the column $j of the tile $tile have elements, but no compressed bytes (Sect. 10.3.6), so they are not in the file. They are read as empty arrays ($absent of $n)."
    buffer
end

#  The bytes of the descriptors of the arrays of the `n` rows of a tile before those of the table that was compressed, of `pair` bytes each, and before those of the compressed arrays, of 16:
#  the standard appends the original ones to the compressed ones (Sect. 10.3.6), and cfitsio the compressed ones to the original ones
descriptorstarts(::CFITSio, n::Integer, pair::Integer) = (0, pair * n)
descriptorstarts(::FITSv4, n::Integer, pair::Integer) = (16 * n, 0)
joindescriptors(::CFITSio, original::AbstractVector{UInt8}, compressed::AbstractVector{UInt8}) = vcat(original, compressed)
joindescriptors(::FITSv4, original::AbstractVector{UInt8}, compressed::AbstractVector{UInt8}) = vcat(compressed, original)

#  An array that is not smaller compressed is not compressed by cfitsio, so it has as many bytes as the elements of the array. The standard compresses every array
isasis(::CFITSio, nbytes::Integer, original::Integer) = nbytes == original
isasis(::FITSv4, nbytes::Integer, original::Integer) = false

#  The bytes of the table that was compressed (its rows and its heap), from the bytes of the compressed table, which are the table of the tiles and its heap
function decompress(fields::ZTableField, bytes::Vector{UInt8}, format::DataFormat, standard::Standard)
    check(fields)
    width, nrows = fields.format.shape
    tilelen = fields.tilelen
    ntiles = cld(nrows, tilelen)
    rowbytes = format.shape[1]
    length(bytes) >= rowbytes * format.shape[2] || throw(ArgumentError("The data of the compressed table have $(length(bytes)) bytes, but its table is $(rowbytes * format.shape[2])."))
    format.shape[2] >= ntiles || throw(ArgumentError("The compressed table has $(format.shape[2]) rows, but the table has $ntiles tiles of $tilelen rows (Sect. 10.3.1)."))
    verifymemory(big(width) * nrows + fields.format.param)
    buffer = zeros(UInt8, width * nrows + fields.format.param)
    #  the columns of the tiles are decompressed on the threads, and each puts its bytes in the places of its rows (the arrays of a column are in the places of the heap that the descriptors say)
    ncols = length(fields.fields)
    Threads.@threads for range in taskranges(ntiles * ncols)
        space = ColumnSpace()
        try
            for k in range
                tile, j = divrem(k - 1, ncols) .+ 1
                decompresscolumn!(buffer, fields, bytes, format, tile, j, standard, space)
            end
        finally
            close(space)
        end
    end
    buffer
end


function Base.read(io::IO, ::Type{ZTable}, format::DataFormat, fields::ZTableField; standard::Symbol = STANDARD, kwds...)
    nbytes = format.shape[1] * format.shape[2] + format.param
    nbytes > unreadbytes(io) && throw(ArgumentError("The data of the HDU is $nbytes bytes, as its header says, but the file has only $(unreadbytes(io)) of them."))
    bytes = read(io, nbytes)
    read(IOBuffer(decompress(fields, bytes, format, Standard(standard))), Bintable, fields.format, fields.fields; kwds...)
end

#  A compressed table of no rows has no tiles and no data blocks, and its data are those of a table of no rows: the empty columns of the fields, or the
#  empty vector of records. No cell is in a heap, so the heap that ZPCOUNT says is not read. A table that has rows and no data blocks has no data.
function emptydata(::Type{ZTable}, format::DataFormat, fields::ZTableField; standard::Symbol = STANDARD, kwds...)
    shape = fields.format.shape
    shape[2] == 0 ? emptydata(Bintable, DataFormat(UInt8, 0, shape, 0, 1, 0), fields.fields; kwds...) : missing
end

####    The HDU that is made from a table, and its write

#  The data of an HDU that is made from its cards are the table of zeros that the cards say
createdata(::Type{ZTable}, format::DataFormat, fields::ZTableField; kwds...) = fields.format.leng > 0 ? createdata(Bintable, fields.format, fields.fields; kwds...) : missing
Base.write(io::IO, ::Type{ZTable}, data::Missing, format::DataFormat, fields::ZTableField; kwds...) = nothing
namedata(::Type{ZTable}, data, fields::ZTableField, format::DataFormat) = namedata(Bintable, data, fields.fields, fields.format)
createcards!(::Type{ZTable}, format::DataFormat, fields::ZTableField, cards::Cards; kwds...) = cards

#  The keywords that keep those of the table that was compressed, which are in their places (Sect. 10.3.4)
const TABLERESTORED = Dict("ZTHEAP" => "THEAP", "ZHECKSUM" => "CHECKSUM", "ZDATASUM" => "DATASUM")
const TABLEKEPT = Dict(value => key for (key, value) in TABLERESTORED)

#  The cards of the table that was compressed from those of the compressed table: the keywords of its structure, which the compressed table has as ZNAXIS1, ZNAXIS2, ZPCOUNT, ZTHEAP, and ZFORMn, are in
#  the place of the keywords of the structure of the compressed table, and the keywords of the compression are removed. The cards of a table that has not been compressed are as they are.
function originalcards(cards::Cards)
    any(card -> card.key == "ZTABLE", cards) || return Card{<:Any}[card for card in cards]
    zcards = Dict{String, Card}(card.key => card for card in cards)
    #  (the copy of a repeated ZFORMn is that which is read)
    for (key, j) in chosencopies(cards) zcards[key] = cards[j] end
    kards = Card{<:Any}[]
    for card in cards
        key = card.key
        if isstandard(card)
        elseif key in ("NAXIS1", "NAXIS2", "PCOUNT")
            haskey(zcards, "Z" * key) && push!(kards, integral(rename(zcards["Z" * key], key)))
        elseif (m = match(r"^TFORM(\d+)$", key); !isnothing(m))
            push!(kards, rename(get(zcards, "ZFORM" * m[1], card), key))
        elseif haskey(TABLERESTORED, key)
            push!(kards, rename(card, TABLERESTORED[key]))
        elseif key in ("THEAP", "ZTABLE", "ZTILELEN", "ZNAXIS1", "ZNAXIS2", "ZPCOUNT", "CHECKSUM", "DATASUM") || occursin(r"^(ZFORM|ZCTYP)\d+$", key)
        else
            push!(kards, card)
        end
    end
    kards
end

#  The sizes of a table are integers, which those of a compressed table may be written otherwise
function integral(card::Card)
    number = wholenumber(card.value)
    isnothing(number) || number === card.value ? card : Card(card.key, number, card.comment)
end

#  The keywords of the cards of a header as they are read from a file, with `standard = :lenient` if `lenient` is true. What they have was warned
#  of when the header was read
function readkeys(cards::Cards, standard::Standard, lenient::Bool = false)
    mankeys, reskeys = getreservedkeys(cards)
    quietly(f) = lenient ? silence(f) : Logging.with_logger(f, Logging.NullLogger())
    quietly() do
        tolerate!(mankeys, reskeys, standard)
        disuse!(mankeys, reskeys, cards, standard)
    end
    mankeys, reskeys
end

#  The algorithm of a column of a field from the algorithm that is requested for the table (Sect. 10.3.3 and 10.3.5): the lossless algorithm that is requested, or the algorithm that cfitsio
#  chooses, which is RICE_1 for the 32-bit integers, GZIP_2 for the other numbers, and GZIP_1 for the others. RICE_1 is for the integers of 1, 2, or 4 bytes, and GZIP_2 shuffles the bytes of the numbers
#  of more than one byte, so the other columns, and the complex numbers for cfitsio, which does not shuffle them and cannot read them as shuffled, are GZIP_1 instead
function columnalgorithm(field::BinaryField, requested::Union{AbstractString, Nothing}, standard::Standard)
    integer = isrice(field.type, standard)
    numeric = isshuffled(field.type, standard)
    if requested == "RICE_1"
        integer ? "RICE_1" : numeric ? "GZIP_2" : "GZIP_1"
    elseif requested == "GZIP_2" || isnothing(requested) && !(field.type == Int32)
        numeric ? "GZIP_2" : "GZIP_1"
    elseif !isnothing(requested)
        requested
    else
        "RICE_1"
    end
end

#  The types of the integers that RICE_1 compresses, which are of 1, 2, 4, or 8 bytes (Table 37), though cfitsio does not compress those of 8
isrice(::Type{T}, ::CFITSio) where T = T <: Union{UInt8, Int16, Int32}
isrice(::Type{T}, ::FITSv4) where T = T <: Union{UInt8, Int16, Int32, Int64}
#  The types of the numbers of more than one byte that GZIP_2 shuffles, which are the integers and the floating-point numbers, among which cfitsio does not have the complex numbers
isshuffled(::Type{T}, ::CFITSio) where T = T <: Union{Int16, Int32, Int64, AbstractFloat}
isshuffled(::Type{T}, ::FITSv4) where T = T <: Union{Int16, Int32, Int64, AbstractFloat, Complex}

#  A column that was read with an algorithm that is not written for the standard has another: cfitsio does not read RICE_1 of 64-bit integers, nor GZIP_2 of the complex numbers of a column of a
#  fixed size, though it writes it
function writtenalgorithm(field::BinaryField, algorithm::String, standard::Standard)
    rice = algorithm == "RICE_1" && !isrice(field.type, standard)
    shuffled = algorithm == "GZIP_2" && isnothing(field.pntr) && field.type <: Complex && !isshuffled(field.type, standard)
    rice || shuffled ? columnalgorithm(field, algorithm, standard) : algorithm
end

#  The algorithm of each column that is requested by the keyword `compression`: a string for all of them, or the algorithms of the columns that a named tuple, a dictionary, or a vector of pairs gives by the
#  names or the numbers of the columns, or nothing for the algorithm of the table
function requestedalgorithms(compression, names::AbstractVector{<:AbstractString}, default::Union{AbstractString, Nothing})
    requested = Union{String, Nothing}[isnothing(default) ? nothing : String(default) for _ in names]
    compression isa AbstractString && return fill(uppercase(String(compression)), length(names))
    isnothing(compression) && return requested
    for (key, algorithm) in pairs(compression)
        j = key isa Integer ? Int(key) : findfirst(==(String(key)), names)
        (isnothing(j) || !(1 <= j <= length(names))) && throw(ArgumentError("The keyword compression names the column $(repr(key)), but the table has the columns $(join(repr.(names), ", "))."))
        requested[j] = uppercase(String(algorithm))
    end
    requested
end

#  The keywords of a table that is made into an HDU (see `HDU`): the cards of the table that is compressed, the structure of the compressed table that the tiles give when it is written, and
#  the keywords of the compression. `compression` is the algorithm of the columns, `"RICE_1"`, `"GZIP_1"`, `"GZIP_2"`, or `"NOCOMPRESS"`, of all of them, or of the columns that it names (a named tuple of the
#  names of the columns and the algorithms), and the others are those of the keywords FZALGOR and FZALGn of the header if it has them, or those that cfitsio chooses; `tilelen` is the number of rows
#  of a tile, which is FZTILELN of the header, or all of the rows (up to 10 MB), and no more than the rows.
function keywordcards!(::Type{ZTable}, cards::Cards, data::Union{AbstractArray, NamedTuple, Tuple}; compression = nothing, tilelen::Union{Integer, Nothing} = nothing,
    standard::Union{Symbol, Nothing} = nothing, kwds...)

    table = originaltable(data, originalcards(cards); kwds...)
    pack(getfield(table, :cards), cards, Standard(ZTable, cards, standard); compression, tilelen)
end

#  The cards of the compressed table of a table whose header has the cards `header`, with the keywords of the compression that the arguments and the cards `cards` give
function pack(header::Cards, cards::Cards, followed::Standard; compression = nothing, tilelen::Union{Integer, Nothing} = nothing)
    mankeys, reskeys = readkeys(header, followed)
    format = DataFormat(Bintable, missing, mankeys)
    fields = FieldFormat(Bintable, format, reskeys, missing)
    #  the algorithms of the columns, by the keyword, the keywords ZCTYPn of the cards, and the keywords FZALGn and FZALGOR of the cards
    given = Dict{String, Any}(card.key => card.value for card in cards)
    names = [field.name for field in fields]
    requested = requestedalgorithms(compression, names, directive(given, "FZALGOR", followed))
    algorithms = String[]
    for (j, field) in enumerate(fields)
        algorithm = if !isnothing(compression) && (compression isa AbstractString || any(key -> key isa Integer ? key == j : String(key) == field.name, keys(compression)))
            requested[j]
        elseif haskey(given, "ZCTYP$j")
            uppercase(strip(String(given["ZCTYP$j"])))
        else
            something(directive(given, "FZALG$j", followed), Some(requested[j]))
        end
        algorithm = columnalgorithm(field, algorithm, followed)
        algorithm in ZTABLEALGORITHMS || throw(ArgumentError("The algorithm of the column $j is $(repr(algorithm)), but it is one of $(join(ZTABLEALGORITHMS, ", ", " or ")) (Sect. 10.3.5)."))
        push!(algorithms, algorithm)
    end
    verifyalgorithms(followed, algorithms)
    nrows, width = format.shape[2], format.shape[1]
    len = !isnothing(tilelen) ? tilelen : haskey(given, "ZTILELEN") ? given["ZTILELEN"] : something(tiledirective(given, followed), max(1, min(nrows, ZTABLETILEBYTES ÷ max(width, 1))))
    len isa Integer && len >= 1 || throw(ArgumentError("The number of rows of a tile is 1 or more, but it is $len."))
    #  (a table of one tile has its number of rows in ZTILELEN and ZNAXIS2, Sect. 10.3.1)
    len = tilerows(len, nrows)
    #  the comments of the keywords of the structure of the table, which the Z keywords keep too (Sect. 10.3.1)
    index = Dict{String, Card}(card.key => card for card in header)
    #  the card of the keyword `zkey` that keeps the keyword `key` of the table, which has the value
    keep(key, zkey, value) = haskey(index, key) && index[key].value == value ? rename(index[key], zkey) : Card(zkey, value, haskey(index, key) ? index[key].comment : "")
    #  (the keywords of the compression that are given are those that are made below, so that each is written once)
    note(key) = haskey(index, key) ? index[key].comment : ""
    kards = Card{<:Any}[]
    for card in header
        key = card.key
        if key in ("ZTABLE", "ZTILELEN", "ZNAXIS1", "ZNAXIS2", "ZPCOUNT") || occursin(r"^(ZFORM|ZCTYP)\d+$", key)
            continue
        elseif key == "NAXIS1"
            push!(kards, Card(key, 16 * length(fields), card.comment))
        elseif key == "NAXIS2"
            push!(kards, Card(key, cld(nrows, len), card.comment))
        elseif key == "PCOUNT"
            push!(kards, Card(key, 0, card.comment))
        elseif occursin(r"^TFORM\d+$", key)
            push!(kards, Card(key, "1QB(0)", card.comment))
        elseif haskey(TABLEKEPT, key)
            #  THEAP, CHECKSUM, and DATASUM are in their places, with their values and comments (Sect. 10.3.4)
            push!(kards, rename(card, TABLEKEPT[key]))
        else
            push!(kards, card)
        end
    end
    push!(kards, Card("ZTABLE", true, note("ZTABLE")), Card("ZTILELEN", Int(len), note("ZTILELEN")), keep("NAXIS1", "ZNAXIS1", width), keep("NAXIS2", "ZNAXIS2", nrows), keep("PCOUNT", "ZPCOUNT", format.param))
    for j in 1:length(fields) push!(kards, keep("TFORM$j", "ZFORM$j", reskeys["TFORM$j"])) end
    for j in 1:length(fields) push!(kards, Card("ZCTYP$j", algorithms[j], note("ZCTYP$j"))) end
    record!(kards, followed)
end

#  The directives of the compression (Sect. 10.3.3), which may be disregarded if they cannot be obeyed: one whose value is not permitted is, with a warning. cfitsio also has names of the
#  algorithms that the standard does not (`aliased`), and reads a number that is a string
function directive(given::AbstractDict, key::AbstractString, standard::Standard)
    haskey(given, key) || return nothing
    name = aliased(standard, algorithmname(given[key]))
    any(isequal(name), ZTABLEALGORITHMS) && return name
    @warn "$key is $(repr(given[key])), but it is one of $(join(ZTABLEALGORITHMS, ", ", " or ")) (Sect. 10.3.3). It is disregarded."
    nothing
end
algorithmname(value::AbstractString) = uppercase(strip(value))
algorithmname(value) = value
aliased(::CFITSio, name) = get(ZTABLEALIASES, name, name)
aliased(::FITSv4, name) = name

#  The number of rows of a tile of the directive FZTILELN, if it has one that can be obeyed
function tiledirective(given::AbstractDict, standard::Standard)
    haskey(given, "FZTILELN") || return nothing
    rows = tilecount(standard, given["FZTILELN"])
    isnothing(rows) && @warn "FZTILELN is $(repr(given["FZTILELN"])), but it is a number of rows of 1 or more (Sect. 10.3.3). It is disregarded."
    rows
end
tilecount(::Standard, value) = nothing
tilecount(::Standard, value::Integer) = value >= 1 ? Int(value) : nothing
tilecount(::Standard, value::Bool) = nothing
tilecount(standard::CFITSio, value::AbstractString) = tilecount(standard, something(tryparse(Int, strip(value)), 0))

#  The number of rows of a tile of a table of `nrows` rows, which is no more than them, and 1 if there are none
tilerows(len::Integer, nrows::Integer) = min(Int(len), max(nrows, 1))

#  The number of the keywords of the header of a binary table that are in a fixed order, XTENSION to TFIELDS (Sect. 7.3.1)
const TABLEORDERED = 8

#  The cards of the table that is made (`made`) in the order of the cards that are given, if they are the same cards, which are copied in order (Sect. 10.3.1): an HDU that is made of data has
#  TFORMn before the other keywords of the fields
function givenorder(made::Cards, given::Cards)
    image(card) = string((card.key, card.value, card.comment))
    front(cards) = [card.key for card in first(cards, TABLEORDERED)]
    front(made) == front(given) && sort!(map(image, made)) == sort!(map(image, given)) ? given : made
end

#  The Bintable HDU of the data and the cards of the table that is compressed, whose columns of strings have the widths that the cards give if they are wider than the strings, so that a table
#  is compressed and restored with its widths. The HDU is made with the widths of the strings, which it would set with a warning, and its cards are then given their widths, and their order
function originaltable(data, cards::Cards; wcs = nothing, kwds...)
    narrowed = Card{<:Any}[card for card in cards]
    wider = Tuple{Int, Int, Card, Union{Card, Nothing}}[]
    for (j, column) in enumerate(columnsof(data))
        k = Base.findfirst("TFORM$j", cards)
        ismissing(k) && continue
        form = formcode(cards[k].value)
        (isnothing(form) || form[2] != "" || form[3] != "A") && continue
        type, leng, _, _, _, _, shape = columndescriptor(column, nothing, cards[k].value)
        type <: AbstractString && form[1] > leng || continue
        narrowed["TFORM$j"] = "$(leng)A"
        #  (the strings of an array have the number of characters of TDIMn, which is that of the strings too)
        d = Base.findfirst("TDIM$j", cards)
        dims = ismissing(d) || isnothing(shape) ? nothing : cards[d]
        isnothing(dims) || (narrowed["TDIM$j"] = "(" * join(shape, ",") * ")")
        push!(wider, (j, form[1] - leng, cards[k], dims))
    end
    extra = sum(w[2] for w in wider; init = 0)
    if extra > 0 && haskey(narrowed, "NAXIS1")
        narrowed["NAXIS1"] = narrowed["NAXIS1"] - extra
        #  (the gap that THEAP leaves before the heap is more by the bytes that the rows have less)
        haskey(narrowed, "THEAP") && haskey(narrowed, "PCOUNT") && (narrowed["PCOUNT"] = narrowed["PCOUNT"] + extra * size(first(columnsof(data)), 1))
    end
    table = HDU(Bintable, data, narrowed; wcs, kwds...)
    kards = Card{<:Any}[card for card in getfield(table, :cards)]
    for (j, _, form, dims) in wider
        kards[Base.findfirst("TFORM$j", kards)] = form
        isnothing(dims) || (kards[Base.findfirst("TDIM$j", kards)] = dims)
    end
    if extra > 0
        kards["NAXIS1"] = kards["NAXIS1"] + extra
        #  (the gap that THEAP leaves before the heap is less by the bytes that the rows have more)
        haskey(kards, "THEAP") && (kards["PCOUNT"] = max(kards["PCOUNT"] - extra * kards["NAXIS2"], 0))
    end
    HDU{Bintable}(Card{<:Any}[card for card in givenorder(kards, cards)], getfield(table, :data), wcs, nothing, getfield(table, :standard))
end

#  The bytes of the integers of the type `T`, whose big-endian bytes are `bytes`, compressed by Rice with the arrays of `space`. The integers are put in
#  an array and swapped there
function ricebytes(::Type{T}, bytes::AbstractVector{UInt8}, space::ColumnSpace) where T
    isempty(bytes) && return UInt8[]
    values = reinterpret(T, copyto!(resize!(space.shuffled, length(bytes)), bytes))
    values .= ntoh.(values)
    encode!(UInt8[], Rice{T}(; npix = length(values)), values; space = space.rice[trailing_zeros(sizeof(T)) + 1])
end

#  The bytes of the elements of `size` bytes of a column compressed by the algorithm, with the arrays of `space`
function compressbytes(algorithm::AbstractString, bytes::AbstractVector{UInt8}, size::Integer, space::ColumnSpace)
    if algorithm == "RICE_1"
        ricebytes(integertype(size), bytes, space)
    elseif algorithm == "GZIP_1"
        encode!(UInt8[], Gzip{UInt8}(), bytes; space = space.gzip)
    elseif algorithm == "GZIP_2"
        shuffled = shufflebytes!(resize!(space.shuffled, length(bytes)), bytes, size)
        encode!(UInt8[], Gzip{UInt8}(), shuffled; space = space.gzip)
    else
        Vector{UInt8}(bytes)
    end
end

#  The bytes of the header and the trailer of a gzip stream and of its data of no bytes, so the stream of an array of this many bytes or fewer is not smaller than the array
const GZIPLEAST = 20

#  The bytes of an array of a variable-length column: cfitsio does not compress an array that is not smaller compressed, and gzip does not try one that it cannot make smaller, but the
#  standard compresses every array (Sect. 10.3.6)
function packarray(::CFITSio, algorithm::AbstractString, array::AbstractVector{UInt8}, size::Integer, space::ColumnSpace)
    compressed = length(array) <= GZIPLEAST && startswith(algorithm, "GZIP") ? nothing : compressbytes(algorithm, array, size, space)
    !isnothing(compressed) && length(compressed) < length(array) ? compressed : Vector{UInt8}(array)
end
packarray(::FITSv4, algorithm::AbstractString, array::AbstractVector{UInt8}, size::Integer, space::ColumnSpace) = compressbytes(algorithm, array, size, space)

#  The arrays of the rows `rows` of a variable-length column, each compressed by the algorithm (see `packarray`), and the bytes of their
#  descriptors, which are two integers of the type `P` from the byte `start` of the rows of `width` bytes of the table. The elements have `bits` bits, and
#  those that are shuffled have `size` bytes. `heap` is the byte of the table where the heap begins, and `j` the number of the column
function compressarrays(::Type{P}, table::AbstractVector{UInt8}, rows::UnitRange{<:Integer}, width::Integer, start::Integer, heap::Integer,
    algorithm::AbstractString, bits::Integer, size::Integer, j::Integer, standard::Standard, space::ColumnSpace) where P <: Integer

    original = sizehint!(UInt8[], 2 * sizeof(P) * length(rows))
    packed = Vector{Vector{UInt8}}(undef, length(rows))
    for (i, row) in enumerate(rows)
        at = (row - 1) * width + start - 1
        count, offset = integerat(table, P, at), integerat(table, P, at + sizeof(P))
        nbytes = arraybytes(bits, count)
        place = heap + offset
        count == 0 || place >= 0 && place + nbytes <= length(table) || throw(ArgumentError("An array of the column $j of the row $row is $nbytes bytes at the offset $offset of the heap, which are not in the table."))
        append!(original, view(table, at + 1:at + 2 * sizeof(P)))
        if count == 0
            packed[i] = UInt8[]
        else
            array = view(table, place + 1:place + nbytes)
            packed[i] = packarray(standard, algorithm, array, size, space)
        end
    end
    packed, original
end

#  The data of the compressed table from the bytes of the table to compress (its rows and its heap) and the descriptor of the compressed table: the header cards (with the structure of the table of tiles) and
#  its bytes, which are the descriptors of the table and its heap
function compresstable(fields::ZTableField, cards::Cards, table::AbstractVector{UInt8}, standard::Standard)
    check(fields)
    width, nrows = fields.format.shape
    ncols, tilelen = length(fields.fields), fields.tilelen
    ntiles = cld(nrows, tilelen)
    #  the column of a tile is the compressed bytes of its rows, or the arrays of its rows that are compressed each and their descriptors, which are compressed too
    cells = Vector{Vector{UInt8}}(undef, ntiles * ncols)
    arrays = Vector{Vector{Vector{UInt8}}}(undef, ntiles * ncols)
    originals = Vector{Vector{UInt8}}(undef, ntiles * ncols)
    #  the columns of the tiles are compressed on the threads, each task with its own arrays
    Threads.@threads for columns in taskranges(ntiles * ncols)
        space = ColumnSpace()
        try
            for k in columns
                tile, j = divrem(k - 1, ncols) .+ 1
                range = (tile - 1) * tilelen + 1:min(tile * tilelen, nrows)
                field = fields.fields[j]
                algorithm = fields.algorithms[j]
                if isnothing(field.pntr)
                    #  (the bytes of the column of the rows, which are made once)
                    span = length(field.slice)
                    raw = resize!(space.raw, span * length(range))
                    for (i, row) in enumerate(range)
                        copyto!(raw, (i - 1) * span + 1, table, (row - 1) * width + first(field.slice), span)
                    end
                    cells[k] = compressbytes(algorithm, raw, shufflesize(field, standard), space)
                    arrays[k], originals[k] = Vector{UInt8}[], UInt8[]
                else
                    arrays[k], originals[k] = compressarrays(field.pntr, table, range, width, first(field.slice), fields.format.heap,
                        algorithm, elementbits(field), arraysize(field, standard), j, standard, space)
                end
            end
        finally
            close(space)
        end
    end
    #  the heap has the compressed arrays of all the tiles, and then the cells of the columns, since the descriptors of the arrays, which are in the cells, say where they are
    heap = IOBuffer()
    for k in 1:ntiles * ncols
        isempty(originals[k]) && continue
        #  (the descriptors of the compressed arrays are two 64-bit integers, as those of Q)
        descriptors = Matrix{UInt8}(undef, 16, length(arrays[k]))
        for (i, array) in enumerate(arrays[k])
            storebytes!(descriptors, 1, i, Int64(length(array)))
            storebytes!(descriptors, 9, i, Int64(position(heap)))
            write(heap, array)
        end
        originals[k] = joindescriptors(standard, originals[k], vec(descriptors))
    end
    Threads.@threads for k in 1:ntiles * ncols
        isempty(originals[k]) || (cells[k] = encode(Gzip{UInt8}(), originals[k]))
    end
    rows = zeros(UInt8, 16, ncols * ntiles)
    longest = zeros(Int, ncols)
    for k in 1:ntiles * ncols
        j = (k - 1) % ncols + 1
        storebytes!(rows, 1, k, Int64(length(cells[k])))
        storebytes!(rows, 9, k, Int64(position(heap)))
        write(heap, cells[k])
        longest[j] = max(longest[j], length(cells[k]))
    end
    heapbytes = take!(heap)
    kards = Card{<:Any}[card for card in cards]
    kards["NAXIS1"] = 16 * ncols
    kards["NAXIS2"] = ntiles
    kards["PCOUNT"] = length(heapbytes)
    #  (the heap follows the rows, so the compressed table has no THEAP of its own; that of the table is ZTHEAP)
    popat!(kards, "THEAP")
    for j in 1:ncols kards["TFORM$j"] = "1QB($(longest[j]))" end
    kards, vcat(vec(rows), heapbytes)
end

buffered(::Type{ZTable}) = true
places(::Type{ZTable}) = TABLEPLACES
tabless(::Type{ZTable}) = (TABLETABS..., "ZNAXISn", "ZPCOUNT", "ZTILELEN")
crashing(::Type{ZTable}) = CRASHTABS
#  (TDISPn is that of the field of the table that was compressed, whose form is ZFORMn)
formroot(::Type{ZTable}) = "ZFORM"
stringwidth(::Type{ZTable}, form::AbstractString) = stringwidth(Bintable, form)
capitalized(::Type{ZTable}) = ("TFORM",)
untabbed(::Type{ZTable}) = ("TFORMn", "ZCTYPn", "ZFORMn")
deceived(::Type{ZTable}) = ("ZTABLE",)
integral(::Type{ZTable}) = ("ZNAXIS1", "ZNAXIS2")
arrayed(::Type{ZTable}) = false
needed(::Type{ZTable}, mankeys::AbstractDict, reskeys::AbstractDict) = ("ZPCOUNT",)
verifywidth(::Type{ZTable}, mankeys::AbstractDict, reskeys::AbstractDict) = verifywidth(Bintable, mankeys, reskeys)
#  Its PCOUNT is that of a binary table
infer!(::Type{ZTable}, mankeys::AbstractDict, reskeys::AbstractDict, io::IO) = infer!(Bintable, mankeys, reskeys, io)
recount!(::Type{ZTable}, cards::Cards, mankeys::AbstractDict, reskeys::AbstractDict, data) = recount!(Bintable, cards, mankeys, reskeys, data)
complete!(::Type{ZTable}, cards::Cards, mankeys::AbstractDict, format::DataFormat) = complete!(Bintable, cards, mankeys, format)
recounted(::Type{ZTable}, cards::Cards, format::DataFormat) = recounted(Bintable, cards, format)
#  (the sums of the table that was read are not those of the data that were changed)
outdate(::Type{ZTable}, cards::Cards) = unsum(cards)

#  An HDU that is made from a table is written as the compressed table of the tiles of its rows, as an HDU of the data that are read from a file and are not read is written as it is
function writehdu(io::IO, hdu::HDU{ZTable}; checksum::Bool = false, standard::Union{Symbol, Nothing} = nothing, kwds...)
    data, target = written(hdu, standard)
    if isnothing(lazysource(data)) && !ismissing(data)
        cards = writewcs(ZTable, restate(hdu), getfield(hdu, :wcs))
        mankeys, reskeys = getreservedkeys(cards)
        cards, format, fields = verify!(ZTable, cards, mankeys, reskeys; standard = target, path = Compressing()) do format
            FieldFormat(ZTable, format, reskeys, data)
        end
        #  the table that is compressed is written as the table of the data, whose header says the structure of the compressed table
        buffer = IOBuffer()
        #  (the table gives only the bytes of the values, so its cards are those that the values are read with)
        write(buffer, originaltable(data, adapted(originalcards(cards), target, "BINTABLE", false)); kwds...)
        seekstart(buffer)
        ucards, umankeys, ureskeys = read(buffer, Card)
        uformat = DataFormat(Bintable, missing, umankeys)
        ufields = FieldFormat(Bintable, uformat, ureskeys, missing)
        length(ufields) == length(fields.table) || throw(ArgumentError("The table has $(length(ufields)) columns, but the header of the compressed table has $(length(fields.table))."))
        table = read(buffer, uformat.shape[1] * uformat.shape[2] + uformat.param)
        algorithms = String[writtenalgorithm(field, algorithm, target) for (field, algorithm) in zip(ufields, fields.algorithms)]
        tilelen = tilerows(fields.tilelen, uformat.shape[2])
        ufields = ZTableField(fields.table, ufields, DataFormat(UInt8, length(table), uformat.shape, uformat.param, 1, uformat.heap), tilelen, algorithms)
        #  the keywords of the table that was compressed are those that the table that was written has
        cards = Card{<:Any}[card for card in cards]
        cards["ZNAXIS1"], cards["ZNAXIS2"], cards["ZTILELEN"] = uformat.shape[1], uformat.shape[2], tilelen
        putcard!(cards, "ZPCOUNT", uformat.param)
        for j in 1:length(algorithms)
            haskey(cards, "ZCTYP$j") && (cards["ZCTYP$j"] = algorithms[j])
        end
        for j in 1:length(ufields.fields) cards["ZFORM$j"] = ureskeys["TFORM$j"] end
        haskey(umankeys, "THEAP") ? (cards["ZTHEAP"] = umankeys["THEAP"]) : haskey(cards, "ZTHEAP") && popat!(cards, "ZTHEAP")
        kards, bytes = compresstable(ufields, record!(cards, target), table, target)
        verify!(kards; standard = target)
        length(bytes) % BLOCKLEN == 0 || (bytes = vcat(bytes, zeros(UInt8, BLOCKLEN - length(bytes) % BLOCKLEN)))
        if outdated(kards, getfield(hdu, :data), checksum)
            buffer = IOBuffer()
            write(buffer, kards)
            write(buffer, bytes)
            resum!(kards, take!(buffer), target)
        end
        checksum && (kards = setchecksum!(copy(kards), bytes))
        write(io, kards)
        write(io, bytes)
        return
    end
    invoke(writehdu, Tuple{IO, HDU{<:AbstractHDU}}, io, hdu; checksum, standard, kwds...)
end

####    The HDU of the table that was compressed

"""
    HDU(hdu::HDU{ZTable}) -> HDU{Bintable}
    HDU(Bintable, hdu::HDU{ZTable})

The HDU of the table that was compressed, which has its data (the table of the compressed table, which is decompressed if it is not yet) and the cards of its header: the keywords of its structure, which the
compressed table has as `ZNAXIS1`, `ZNAXIS2`, `ZPCOUNT`, `ZTHEAP`, and `ZFORMn`, are `NAXIS1`, `NAXIS2`, `PCOUNT`, `THEAP`, and `TFORMn` again, and `ZHECKSUM` and `ZDATASUM` are `CHECKSUM` and
`DATASUM` again, with their values and comments, in their places. The columns of strings have the widths of `ZFORMn`. The keywords of the compression (`ZTABLE`, `ZTILELEN`, and `ZCTYPn`) are not there
(Sect. 10.3.1 and 10.3.4 of the standard).
"""
function HDU(::Type{Bintable}, hdu::HDU{ZTable}; kwds...)
    cards = originalcards(writewcs(ZTable, restate(hdu), getfield(hdu, :wcs)))
    source = lazysource(getfield(hdu, :data))
    #  (the bytes of a table that has not changed are restored as they are, and not from the values)
    !isnothing(source) && isempty(kwds) && haskey(cards, "PCOUNT") && changeddata(hdu) === hdu && return restore(source, cards, getfield(hdu, :standard))
    originaltable(hdu.data, cards; standard = inherited(getfield(hdu, :standard)), kwds...)
end
HDU(hdu::HDU{ZTable}; kwds...) = HDU(Bintable, hdu; kwds...)

#  The bytes of the data of a lazy array, which are read from its file or from its bytes
function databytes(source::LazyArray)
    io = openlazy(source)
    try
        read(io, sizeof(source.format.type) * source.format.leng)
    finally
        close(io)
    end
end

#  The Bintable HDU of the cards of the table that was compressed, whose data are the bytes of the table, which are decompressed from those of the compressed table
function restore(source::LazyArray, cards::Cards, standard::Standard)
    table = decompress(source.fields, databytes(source), source.format, Standard(source.keywds.standard))
    mankeys, reskeys = readkeys(cards, standard, lenientread(source))
    format = DataFormat(Bintable, missing, mankeys)
    fields = FieldFormat(Bintable, format, reskeys, missing)
    keywds = Base.structdiff(source.keywds, NamedTuple{(:standard,)})
    data = format.leng > 0 ? lazyarray(table, format, fields, keywds) : emptydata(Bintable, format, fields; keywds...)
    HDU{Bintable}(cards, data, (), nothing, standard)
end

"""
    HDU(ZTable, hdu::HDU{Bintable}; kwds...)

The compressed table of the binary table extension `hdu`, whose columns are the table and whose cards are those of its header. The keywords are those of `HDU(ZTable, data, cards; kwds...)`. The
columns of an HDU that is read from a file and is not changed are compressed from the bytes of the file, if the keywords are only those of the compression (`compression`, `tilelen`, and `standard`),
so that the table that is restored is the same, byte for byte, except for bytes of the heap that no array uses, which a compressed table does not have.
"""
function HDU(::Type{ZTable}, hdu::HDU{Bintable}; kwds...)
    data = hdu.data
    ismissing(data) && throw(ArgumentError("The HDU has no data, but a compressed table has a table."))
    cards = writewcs(Bintable, getfield(hdu, :cards), getfield(hdu, :wcs))
    source = lazysource(getfield(hdu, :data))
    kwds = (; standard = inherited(getfield(hdu, :standard)), kwds...)
    asis = !isnothing(source) && source.format.leng > 0 && all(in((:compression, :tilelen, :standard)), keys(kwds)) && changeddata(hdu) === hdu
    asis ? repack(source, cards; kwds...) : HDU(ZTable, data, cards; kwds...)
end

#  The compressed table of the bytes of the data of a binary table, whose header has the cards
function repack(source::LazyArray, cards::Cards; compression = nothing, tilelen::Union{Integer, Nothing} = nothing, standard::Union{Symbol, Nothing} = nothing)
    followed = Standard(ZTable, cards, standard)
    #  (the format and the fields of the compressed table of the cards)
    function described(kards)
        mankeys, reskeys = readkeys(kards, followed, lenientread(source))
        format = DataFormat(ZTable, missing, mankeys)
        (format, FieldFormat(ZTable, format, reskeys, missing))
    end
    kards = pack(cards, cards, followed; compression, tilelen)
    kards, bytes = compresstable(last(described(kards)), kards, databytes(source), followed)
    format, fields = described(kards)
    data = lazyarray(bytes, format, fields, options(ZTable, followed, source.keywds))
    HDU{ZTable}(kards, data, (), nothing, followed)
end

#  The first rows of the table are shown with the display formats of its fields (see `showtable`), if it can be decompressed
function showdata(io::IO, ::Type{ZTable}, hdu::HDU)
    data = getfield(hdu, :data)
    data isa LazyArray && !decodable(ZTable, data.fields, getfield(hdu, :standard)) && return
    showtable(io, hdu)
end
