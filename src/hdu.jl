#=   Improvements

 * tighten function argument types

 =#

####    HDU type    ####

abstract type AbstractHDU end

#  The HDU types are defined in the files of src/hdu, which are included after this file

#  A list of cards, whose element type is that of the cards that it is made from, e.g., [Card("A", 1)] is a Vector{Card{Value{Int64}}}, and not a Vector{Card}
const Cards = Vector{<:Card{<:Any}}

#  The types of the algorithms are in the files of src/compression, which are included after this file, as is the docstring of this one (compression.jl)
abstract type CompressionType end

#   HDU type
"""
	HDU{T}(cards, data)
	HDU([data, [cards]]; <keywords>)
	HDU(cards; <keywords>)
	HDU(type, missing, [cards]; <keywords>)
	HDU(type, data, [cards]; <keywords>)

Create a header-data unit described by data and cards of type AbstractHDU.

The HDU function tries to determine the HDU type based on the data and cards.
If only data is provided, then an array is interpreted as a Primary HDU and a
Tuple or NamedTuple as a Bintable. If mandatory cards are provided, then
they are used to determine the HDU type. Otherwise, the HDU type must be
specified.

HDU types are: Primary, Random, Image, Table, Bintable, and Conform. The cards of a
Conform HDU, the HDU of a header that no other type has, are given: `SIMPLE = F`, or
an `XTENSION` that is not one of the Standard, since a header with neither is read as
another type, so `HDU(Conform)` is an error.

# Arguments

- `data::U=missing`: the binary or ASCII data, where `U <: Union{AbstractArray,
   Tuple, NamedTuple, Missing}`. A field of a binary table whose values are all `missing`, and have no element type, e.g., `[missing, missing]`, has the
   type and the size of its TFORMn card (and its TDIMn and TZEROn). An integer field also needs a TNULLn, and strings and bit arrays have no undefined
   value (Sects. 7.3.2 and 7.3.3.1). Arrays that are all `missing`, e.g., `Union{Missing, Vector{Int32}}[missing, missing]`, do not say their size,
   which needs a TFORMn card of their data type, e.g., `3J`, or a variable-length field
- `cards::U=missing`: the list of cards, where `U <: Union{Card, Vector{<:Card{<:Any}}, Missing}`

# Keywords

- `standard::Symbol`: the standard that a compressed image or table follows where the files of cfitsio differ from the text of the FITS Standard 4.0: `:cfitsio` or `:fitsv4` (see
  [`Base.write(io::IO, hdu::HDU)`](@ref)). If it is not given it is that of the keyword `STANDARD` of the cards, or `:cfitsio`. The header of the compressed HDU records it in `STANDARD`. With `:cfitsio`, BUNIT and TUNITn may also be units as AIPS writes them, e.g., `JY` and `DEGREES`
- `record::Bool=false`: structure the data as a list of records
- `scale::Bool=true`: apply the scale and zero keywords to the data; floating-point data that have a scale and a zero that are not 1
  and 0 are a `FITSFiles.ScaledArray`, which has them, and is written as the stored values
- `wcs=nothing`: the world-coordinate systems that the HDU has, instead of those that its cards describe: a [`WCS`](@ref), or a `NamedTuple`, a tuple, or a vector of them, whose
  versions replace those of the cards (see `hdu.wcs`). Their cards are made when the HDU is written (see [`wcscards`](@ref)). A table is given the WCSs of its pixel list, and of the images of
  its columns under the name of the column (see [`wcscards`](@ref))
- `variable=nothing`: the fields of a binary table that are variable-length arrays, which are stored in the heap, and the type of their array
  descriptor, `'P'` (32-bit) or `'Q'` (64-bit), as a `NamedTuple` or a `Dict` of the name of the field, or its number, e.g.,
  `variable = (events = 'P', spectra = 'Q')`. The keyword has priority over the TFORMn card of the field, which has priority over the data, whose
  arrays are variable-length if their lengths differ, so that arrays of the same length are variable-length with the keyword or a TFORMn that
  has a `P` or a `Q` (Sect. 7.3.5). Bit arrays of different lengths are not: without the keyword or such a TFORMn they are a field of `X` of the
  length of the longest, with zeros after the end of each. The arrays of the field are arrays, strings, or bit arrays, a number is an array of one element, and
  the rows of a matrix are its arrays. The data are the fields of the table, so a TFORMn or a TFIELDS card that is not the format or the number of the
  fields of the data is set to it, with a warning, as it is for a table. A `THEAP` card that is past the table leaves a gap of zeros before the heap, whose bytes
  are in `PCOUNT` with those of the arrays (Sect. 7.3.5), which is set when the table is written.
- `heapoffset=nothing`: the offset of the heap of a binary table from the start of the table, in bytes (the card `THEAP`, Sect. 7.3.5), which has priority over the card.
  A `heapoffset` that is more than the bytes of the table leaves a gap of zeros before the heap, as `HDU(Bintable, data; heapoffset = 4096)` and `HDU(ZTable, data; heapoffset = 4096)`
  do (a compressed table keeps it as `ZTHEAP`).

The following keywords format the cards that are created, and are those of [`Card`](@ref), which
describes them.

- `append::Bool=false`: append an ampersand to a string that is continued by a CONTINUE card
- `fixed::Bool=true`: create fixed format cards
- `slash::Integer=32`: index of the comment separator (/)
- `lpad::Integer=1`: number of spaces before the comment separator
- `rpad::Integer=1`: number of spaces after the comment separator
- `upad::Integer=1`: number of spaces after the units
- `truncate::Bool=true`: truncate a comment that is longer than the space at the end of the card
"""
struct HDU{S <: AbstractHDU}
	"The vector of cards."
	cards::Cards
	"The data, either an AbstractArray, LazyArray, Tuple, NamedTuple, or Missing"
	data::Union{AbstractArray, LazyArray, Tuple, NamedTuple, Missing}
	"The world-coordinate systems (WCS) of the header, as a `NamedTuple` of the [`WCS`](@ref) of each version that it has, which are made when the HDU is: `default` for the primary description, and `A` to `Z` for the alternative descriptions. A table has those of the pixel list the same way, and the image in the cells of a column of a binary table as a `NamedTuple` of its versions under the name of the column, e.g., `hdu.wcs.flux.default`"
	wcs::NamedTuple
	"The compression that the HDU was made with, which has what the header does not say, e.g., the level of `Gzip`, or nothing"
	compression::Union{CompressionType, Nothing}
	"The standard that a compressed HDU follows where cfitsio differs from the text of the FITS Standard (the keyword `standard`)"
	standard::Standard
	HDU{S}(cards, data, wcs = (), compression = nothing, standard = Standard(STANDARD)) where S <: AbstractHDU = new{S}(cards, data, follow(makewcs, standard, S, cards, wcs), compression, standard)
end

const BLOCKLEN    = 2880
const INFONAMELEN = 24
const INFOVERSLEN = 3
const INFOTYPELEN = 8
const INFOCARDLEN = 6

    #  Combine XTENSION values in card.jl and hdu.jl. The trailing spaces of a value are not
    #  significant, so the keys are not padded.
#  The XTENSION value is padded to 8 characters.
const XTENSIONLENGTH = 8

#  The types of HDUs that are detected from the data or from the mandatory keywords, in the order in which they are tried. Each type
#  of HDU adds itself when it is defined (see `registerhdu!`), and says whether it is the type of some data (`fromdata`) or of some
#  mandatory keywords (`frommandatory`), so the detection does not know any type of HDU.
const HDUTYPES = Type[]

#  The priority of a type for detection, where the types of higher priority are tried first, and those of the same priority in the
#  order in which they are defined
detectpriority(::Type{<:AbstractHDU}) = 0
fromdata(::Type{<:AbstractHDU}, data) = false
frommandatory(::Type{<:AbstractHDU}, mankeys) = false

function registerhdu!(type::Type{<:AbstractHDU})
	index = findfirst(other -> detectpriority(other) < detectpriority(type), HDUTYPES)
	index === nothing ? push!(HDUTYPES, type) : insert!(HDUTYPES, index, type)
	type
end

#  The value of XTENSION without its trailing spaces, which are not significant, or missing if there is none
function xtensionvalue(mankeys)
	value = get(mankeys, "XTENSION", missing)
	value isa AbstractString ? rstrip(value) : value
end

#  Are the data a vector of records, which their type says whether or not there are any?
isrecords(data) = data isa AbstractArray && eltype(data) !== Union{} && eltype(data) <: Union{Tuple, NamedTuple}

#  The first record of data that are a tuple, a named tuple, or an array of them that has records, and nothing for other data
function firstrecord(data)
	data isa Union{Tuple, NamedTuple} && return data
	isrecords(data) && !isempty(data) ? first(data) : nothing
end

#  The `N` records of the fields `names` of a table that have the cells `cells`, a vector for each field. A field of the records has the type of its
#  cells, and not that of the value of a record, so that a field whose values are all missing keeps its type, with which its values can be set,
#  and a new HDU can be made from the records
function makerecords(names::Tuple, cells, N::Integer)
	R = NamedTuple{names, Tuple{map(eltype, cells)...}}
	R[R(Tuple(cell[j] for cell in cells)) for j = 1:N]
end

#  The values of the field `j`, which is a number or a name, of data that are a vector of records. The values that are all missing, and those of no
#  records, which do not say the type of the field, have the type of the field of the records, if the type of the records says it
function recordcolumn(data::AbstractArray{R}, j) where R
	values = [record[j] for record in data]
	(isempty(values) || eltype(values) === Missing) && R isa DataType ? convert(Array{fieldtype(R, j)}, values) : values
end

#  The roots of the keywords of the mandatory keywords and of the reserved keywords (see `getreservedkeys`), each root once. The
#  keywords that are common to the HDUs are here, and each type of HDU adds those of its own, which are in its file, when it is defined.
const MANDATORYKEYS = String["END", "BITPIX", "NAXIS"]
const RESERVEDKEYS = String["DATE", "DATE-OBS", "DATE-BEG", "DATE-AVG", "DATE-END", "DATEREF", "ORIGIN", "AUTHOR", "REFERENC", "OBJECT", "OBSERVER", "CHECKSUM", "DATASUM",
	"EXTNAME", "EXTVER", "EXTLEVEL", "EQUINOX", "EPOCH", "TELESCOP", "INSTRUME",
	#  World-coordinate and time keys that are integers
	"WCSAXES", "MJDREFI", "JDREFI"]

#  The keywords of the checksums of the data and of the HDU (Sect. 4.4.2.7)
const CHECKSUMKEYS = ("CHECKSUM", "DATASUM")

#  Check for header missing END card

#  The scale and the zero cards of data that are the physical values of floating-point stored values, which a type of HDU defines
#  (see `ScaledArray`)
scalecards!(::Type, cards::Cards, data) = cards

function HDU(data::D = missing, cards::C = missing; record::B = false,
	scale::B = true, append::B = false, fixed::B = true, slash::I = 32, lpad::I = 1,
	rpad::I = 1, upad::I = 1, truncate::B = true, variable = nothing, heapoffset = nothing, wcs = nothing, standard::Union{Symbol, Nothing} = nothing) where
	{C <: Union{Missing, Card, Cards},
	D <: Union{Missing, AbstractArray, Tuple, NamedTuple}, B <: Bool, I <: Integer}

	kwds = (;
		#  data formatting options
		record, scale, variable, heapoffset, standard,
		#  card formatting options
		append, fixed, slash, lpad, rpad, upad, truncate)

	kards = cardlist(cards)

	#  Remove END card. END card is implied. It will be appended on write.
	if !ismissing(kards)
		popat!(kards, "END")
	end

	#  Detect HDU type from either data or cards
	#  (a header that begins with SIMPLE is that of a primary HDU, whatever else it has)
	mankeys = getreservedkeys(kards)[1]
	isprimary(kards) && delete!(mankeys, "XTENSION")
	type = typeofhdu(data, mankeys)
	HDU(type, data, kards; wcs, kwds...)
end

HDU(cards::Cards; kwds...) = HDU(missing, cards; kwds...)

#  Whether the card is a PCOUNT or a GCOUNT that has no value
countless(card::Card) = card.key in EXTENSIONSIZES && !commentary(card) && ismissing(card.value)

#  A copy of the cards that are given, as a list that cards of any type can be put in, without a count that has no value, which is that of the data
cardlist(::Missing) = Card[]
cardlist(card::Card) = cardlist(Card[card])
cardlist(cards::Cards) = filter!(!countless, Vector{Card}(cards))

function HDU(type::Type, ::Missing = missing, cards::C = missing; wcs = nothing, kwds...) where
	C <: Union{Card, Vector{<:Card{<:Any}}, Missing}

	kwds  = ismissing(kwds) ? (;) : kwds
	kards = cardlist(cards)

	#  Remove END card. END card is implied. It will be appended on write.
	if !ismissing(kards)
		popat!(kards, "END")
	end

	given = Standard(type, kards, get(kwds, :standard, nothing))
	verify!(type, kards; standard = given)
	kards = recast(type, kards, given)

	#  Create dictionaries of mandatory and reserved keywords
	mankeys, reskeys = getreservedkeys(kards)
	foreach(pair -> get!(mankeys, first(pair), last(pair)), assumed(type))

	kards, format, fields = verify!(type, kards, mankeys, reskeys; standard = given, path = Making()) do format
		follow(FieldFormat, given, type, format, reskeys, missing)
	end
	kards  = inherit!(createcards!(type, format, fields, kards; kwds...))
	data   = createdata(type, format, fields; kwds...)

	HDU{type}(kards, data, wcs, retain(type; kwds...), Standard(type, kards, get(kwds, :standard, nothing)))
end


#  The cards of the keywords of an HDU that is made from data, which override the cards that are given: a type of HDU whose keywords give cards
#  defines its own (see `HDU(Table, data; columns, formats)`)
keywordcards!(::Type{<:AbstractHDU}, cards::Cards, data; kwds...) = cards

#  The standard that the header of a compressed HDU records in the keyword STANDARD, or nothing. A type of HDU that is compressed defines its own
recorded(::Type{<:AbstractHDU}, cards::Cards) = nothing

#  The keywords that the data of an HDU of the type are read with, which have the standard for the types that are compressed, which define their own
options(::Type{<:AbstractHDU}, standard::Standard, kwds) = (; kwds...)

#  Whether the data of an HDU of the type are decoded from their bytes. Those that are not, e.g., an image of an algorithm of compression that is not known, are not read with the file, so the
#  file is read, and their bytes are copied as they are when the HDU is written. Reading those that cannot be decoded is an error
decodable(::Type{<:AbstractHDU}, fields, standard::Standard) = true

#  Verify what of the header of an HDU of the type depends on the standard that is followed. A type of HDU that is compressed defines its own
verify!(::Standard, ::Type{<:AbstractHDU}, cards, fields) = nothing

#  Whether the data of an HDU of the type may not be written from memory as the bytes that they were read from, e.g., a quantized image that is compressed again, or
#  a number of an ASCII table that is written in another form. The bytes of those that are read at once are kept, and are copied if the data are not changed
buffered(::Type{<:AbstractHDU}) = false
buffered(type::Type{<:AbstractHDU}, format::DataFormat) = buffered(type)

#  The format and the fields of the data that are in the file, which a type of HDU whose files of another program have more data than their header says measures from `io`, which is at their first
#  byte and is left there, for the standard that is followed
measure(::Type{<:AbstractHDU}, io::IO, cards::Cards, format::DataFormat, fields, standard::Standard) = (format, fields)

#  The mandatory keywords that a header does not have, and whose values its data have, which a type of HDU defines: `infer!` finds them in the data
#  unit of the file, which `io` is at, and says whether it did, `recount!` in the data that are written, and `complete!` in their format
infer!(::Type{<:AbstractHDU}, mankeys::AbstractDict, reskeys::AbstractDict, io::IO) = false
#  `decide!` chooses among the copies of a keyword by the data unit, and says whether it took a later one
decide!(::Type{<:AbstractHDU}, cards::Cards, mankeys::AbstractDict, reskeys::AbstractDict, io::IO) = false
recount!(::Type{<:AbstractHDU}, cards::Cards, mankeys::AbstractDict, reskeys::AbstractDict, data) = nothing
complete!(::Type{<:AbstractHDU}, cards::Cards, mankeys::AbstractDict, format::DataFormat) = mankeys

#  Whether the file, which `io` is at the data of, can have the parameters that the header says, which only random groups have
verifyparamcount(::Type{<:AbstractHDU}, io::IO, mankeys::AbstractDict) = nothing

#  Whether the data format of a header is that of the data that were read from the file, which was measured (see `measure`)
agrees(::Type{<:AbstractHDU}, format::DataFormat, read::DataFormat) = format == read

#  The cards of an HDU whose data are made again from memory, which a type of HDU that keeps what its header does not say with the data defines
restate(hdu::HDU) = getfield(hdu, :cards)
#  The cards of an HDU whose data were changed, of a type of HDU whose header has what was said of the data that were read
outdate(::Type{<:AbstractHDU}, cards::Cards) = cards
#  The cards of data that were changed, with the counts that the data were read with, if the header does not say them
recounted(::Type{<:AbstractHDU}, cards::Cards, format::DataFormat) = cards

#  The data format of data with the keywords of their header
DataFormat(type::Type{<:AbstractHDU}, data, mankeys::AbstractDict, reskeys::AbstractDict) = DataFormat(type, data, mankeys)

#  The lazy array of the data that begin at the position of `io`: that of its file, or of a temporary file of the bytes of the data and their fill, if `io` is not a file
lazyarray(io::IOStream, format::DataFormat, fields, keywds::NamedTuple) =
	LazyArray(abspath(io.name[7:end-1]), stat(io).mtime, position(io), format, fields, keywds)
function lazyarray(io::IO, format::DataFormat, fields, keywds::NamedTuple)
	path, file = mktemp()
	try
		write(file, read(io, BLOCKLEN*cld(sizeof(format.type)*format.leng, BLOCKLEN)))
	finally
		close(file)
	end
	LazyArray(path, stat(path).mtime, 0, format, fields, keywds)
end

#  The lazy array of the data of which the bytes are in memory
lazyarray(bytes::Vector{UInt8}, format::DataFormat, fields, keywds::NamedTuple) = LazyArray(bytes, 0, 0, format, fields, keywds)

#  The standard of an HDU of the type: that of the keyword `standard` if it is given, or that which the header records (see `recorded`), or `STANDARD`
Standard(type::Type, cards::Cards, standard::Union{Symbol, Nothing}) = Standard(something(standard, recorded(type, cards), STANDARD))

#  The data of a compressed HDU that is written and the standard that it is written with, which is that of the keyword `standard` of `write`, or that of the HDU. The data that are not read are
#  copied as they are, unless they are written with another standard, where they are read, to be compressed again
function written(hdu::HDU, standard::Union{Symbol, Nothing})
	own = getfield(hdu, :standard)
	target = isnothing(standard) ? own : Standard(standard)
	data = getfield(hdu, :data)
	isnothing(lazysource(data)) || target == own || (data = hdu.data)
	(data, target)
end

#  The compression that an HDU keeps from the keywords that it is made with, which a type of HDU whose tiles are compressed defines
retain(::Type{<:AbstractHDU}; kwds...) = nothing

#  Name the data that is given as tuples. A type of HDU that has data in records of tuples defines its own
namedata(::Type{<:AbstractHDU}, data, fields, format) = data

function HDU(type::Type, data::AbstractArray, cards::C = missing; wcs = nothing, kwds...) where
	C <: Union{Card, Vector{<:Card{<:Any}}, Missing}

	kwds  = ismissing(kwds) ? (;) : kwds
	kards = cardlist(cards)

	#  Remove END card. END card is implied. It will be appended on write.
	if !ismissing(kards)
		popat!(kards, "END")
	end

	kards = recast(type, restored(type, kards), Standard(type, kards, get(kwds, :standard, nothing)))
	kards = madecards(kards, Standard(type, kards, get(kwds, :standard, nothing)), extensionof(type, kards), data)

	#  The cards of the keywords of the type of HDU, which override the cards that are given
	kards = keywordcards!(type, kards, data; kwds...)

	#  Create dictionaries of mandatory and reserved keywords
	mankeys, reskeys = getreservedkeys(kards)

	given  = Standard(type, kards, get(kwds, :standard, nothing))
	kards, format, fields = verify!(type, kards, mankeys, reskeys; standard = given, path = Making(), source = data) do format
		follow(FieldFormat, given, type, format, reskeys, data)
	end
	kards  = createcards!(type, format, fields, kards; kwds...)
	kards  = inherit!(scalecards!(type, kards, data))
	named  = namedata(type, data, fields, format)

	HDU{type}(kards, named, wcs, retain(type; kwds...), Standard(type, kards, get(kwds, :standard, nothing)))
end

function HDU(type::Type, data::U, cards::C = missing; wcs = nothing, kwds...) where
	{U <: Union{Tuple, NamedTuple},
	C <: Union{Card, Vector{<:Card{<:Any}}, Missing}}

	kwds  = ismissing(kwds) ? (;) : kwds
	kards = cardlist(cards)

	#  Remove END card. END card is implied. It will be appended on write.
	if !ismissing(kards)
		popat!(kards, "END")
	end

	kards = recast(type, restored(type, kards), Standard(type, kards, get(kwds, :standard, nothing)))
	kards = madecards(kards, Standard(type, kards, get(kwds, :standard, nothing)), extensionof(type, kards), data)

	#  The cards of the keywords of the type of HDU, which override the cards that are given
	kards = keywordcards!(type, kards, data; kwds...)

	#  Create dictionaries of mandatory and reserved keywords
	mankeys, reskeys = getreservedkeys(kards)

	given  = Standard(type, kards, get(kwds, :standard, nothing))
	kards, format, fields = verify!(type, kards, mankeys, reskeys; standard = given, path = Making(), source = data) do format
		follow(() -> FieldFormat(type, format, reskeys, data; kwds...), given)
	end
	kards  = createcards!(type, format, fields, kards; kwds...)
	kards  = inherit!(scalecards!(type, kards, data))
	named  = namedata(type, data, fields, format)

	HDU{type}(kards, named, wcs, retain(type; kwds...), Standard(type, kards, get(kwds, :standard, nothing)))
end

"""
	extname(hdu)
	extver(hdu)
	extlevel(hdu)

Return the value of the EXTNAME, EXTVER, or EXTLEVEL keyword of the header-data unit `hdu` (Sect. 4.4.2.6 of the
standard), which distinguish the extensions of a file. The name is an empty string if the keyword is absent, and the
version and the level are 1, as the standard says, if the keyword is absent. The trailing spaces of the name, which are
not significant, are removed.
"""
function extname(hdu::HDU)
	value = naming(hdu, "EXTNAME")
	isnothing(value) ? "" : rstrip(string(value))
end
extver(hdu::HDU) = something(wholenumber(naming(hdu, "EXTVER")), 1)
extlevel(hdu::HDU) = something(wholenumber(naming(hdu, "EXTLEVEL")), 1)

#  The keywords that name an HDU
const NAMEKEYS = ("EXTNAME", "EXTVER", "EXTLEVEL")

#  Whether the standard takes the name of an HDU from the card, which has no value indicator, and so keeps the bytes of the data, which say how the
#  header was read
unindicated(card::Card, standard::Standard) = unmarked(standard) && commentary(card) && card.key in NAMEKEYS

#  The value of a keyword that names an HDU, or nothing. A record that has no value indicator is commentary, which has no value, unless the header was
#  read with `standard = :lenient` or :fitsv4
function naming(hdu::HDU, key::AbstractString)
	cards = getfield(hdu, :cards)
	haskey(cards, key) || return nothing
	all(card -> card.key != key || commentary(card), cards) && any(card -> card.key == key, cards) || return cards[key]
	source = lazysource(getfield(hdu, :data))
	!isnothing(source) && recorded(source) ? interpret(cards[key]) : nothing
end

#  The first axis of the data that is shown: the NAXISn of the shape. A type of HDU that does not have the axis 1 of the data defines its own
firstaxis(::Type{<:AbstractHDU}) = 1

"""
	info(hdu::HDU)

Briefly describe the header-data unit.
"""
function info(hdu::HDU, n::Integer = 0)
	cards = getfield(hdu, :cards)
	N = datadims(cards)
	typ = rpad(typeofhdu(hdu), INFOTYPELEN)
	nam = rpad(extname(hdu), INFONAMELEN)
	ver = lpad(extver(hdu), INFOVERSLEN)
	crd = lpad(length(cards), INFOCARDLEN)
	siz = join([string(keyvalue(cards, "NAXIS$j", 0))
				for j ∈ firstaxis(typeofhdu(hdu)):N], " × ")
	eltype = lpad(datatype(cards), INFOTYPELEN)
	print(stdout, "$(n == 0 ? "   " : lpad(n, 3))   $typ  $nam  $ver  $crd  $eltype   $siz\n")
end

"""
	Base.show(io::IO, ::MIME"text/plain", hdu::HDU)

Show the type, the name, the version, the number of cards, the type of the data, and the shape of the header-data unit on a line. The HDU of a table (Table, Bintable,
and ZTable) is followed by the names, the units, and the first rows of its fields, whose values are in their display formats (`TDISPn`, see [`FITSFiles.showtable`](@ref)).
"""
function Base.show(io::IO, ::MIME"text/plain", hdu::HDU)
	cards = getfield(hdu, :cards)
	N = datadims(cards)
	typ = rpad(typeofhdu(hdu), INFOTYPELEN)
	nam = rpad(extname(hdu), INFONAMELEN)
	ver = lpad(extver(hdu), INFOVERSLEN)
	crd = lpad(length(cards), INFOCARDLEN)
	siz = join([string(keyvalue(cards, "NAXIS$j", 0))
				for j ∈ firstaxis(typeofhdu(hdu)):N], " × ")
	eltype = lpad(datatype(cards), INFOTYPELEN)
	print(io, "      $typ  $nam  $ver  $crd  $eltype   $siz")
	showdata(io, typeofhdu(hdu), hdu)
end

#  The data of an HDU that are shown after its summary, which a type of HDU whose data are a table defines (see `showtable`)
showdata(io::IO, ::Type{<:AbstractHDU}, hdu::HDU) = nothing

"""
	mapdata(hdu::HDU)

The data array of an HDU that is read from a file, memory-mapped, so that the values of the array are read from the file when they are indexed, and the
file is not read at once. It is an `AbstractArray` of the values that `hdu.data` is, of the same type and with the same scale, and has the same size, e.g., a
[`FITSFiles.ScaledArray`](@ref) of the values of floating-point stored values that have a BSCALE and a BZERO. It is for the primary HDU, the IMAGE
extension, and the conforming HDU, i.e., for the data of an array, and for random groups, whose data are a `NamedTuple` of the mapped parameters and
array (for repeated names a matrix of the parameters), which are read by the group and not by the file, and for binary tables, whose data are a
`NamedTuple` of the columns, the fields of a fixed number of elements of which are mapped (numbers, logicals, bits, characters, and complex numbers), by
the row and the element of the row, and the fields of arrays of variable length, which are in the heap, are read at once. The type of the mapped
logicals and complex numbers has `missing` (the data would have to be read to know that no value is undefined), and the bytes of a logical that
are not T, F, or 0 are read as false without a warning. It is an error
for the data of another type of HDU, and for random groups and binary tables that are records. The data of the HDUs of a file are mapped when it is read by the keyword `access = :mapped` of
[`fits`](@ref) and `read(io, HDU)`, so that `hdu.data` is the mapped array.

Slices, e.g., `array[1:100, 5, :]`, and `collect(array)` read the values at once, but each value of an array that is read by value is read with a function
call. The array reads the file as it is when it is indexed, so it is not valid if the file is truncated or changed. It is an `ArgumentError` if the file
has changed since the HDU was read, or does not have the data of the header. An HDU whose data are read, e.g., from a buffer, or is made, has its data
returned as they are, and an HDU that has no data returns `missing`.
"""
function mapdata(hdu::HDU)
	data = getfield(hdu, :data)
	data isa LazyArray{String} ? mapdata(typeofhdu(hdu), data) : hdu.data
end

mapdata(type::Type{<:AbstractHDU}, ::LazyArray) = throw(ArgumentError("The data of an HDU of the type $type are not an array, so they " *
	"cannot be mapped."))

#  The data of a type of HDU can be mapped, which the type defines (see `mapdata`), and, for the keywords that the data are read with, which a type
#  that does not map the data of some keywords, e.g., the records of random groups, defines
mappable(::Type{<:AbstractHDU}) = false
mappable(type::Type{<:AbstractHDU}, keywds::NamedTuple) = mappable(type)

#  The lazy array that the data of an HDU are read from, if they are not read: the lazy array that is the data, or that the mapped array of the
#  data is read from, or nothing
lazysource(data) = nothing
lazysource(data::LazyArray) = data
lazysource(data::MappedArray) = data.source
lazysource(data::ScaledArray) = lazysource(data.parent)
#  The lazy array that all of the arrays of named data are read from, which random groups that are mapped have, or nothing
function lazysource(data::NamedTuple)
	isempty(data) && return nothing
	source = lazysource(first(data))
	!isnothing(source) && all(value -> lazysource(value) === source, data) ? source : nothing
end

#  The lazy array that some of the data of an HDU are read from, which the file of must not be written, which is the source of the data, or of any of
#  the arrays of named data, e.g., the mapped fields of a binary table that has fields that are read at once
filesource(data) = onfile(lazysource(data))
onfile(source::Union{LazyArray{String}, Nothing}) = source
onfile(::LazyArray{Vector{UInt8}}) = nothing
function filesource(data::NamedTuple)
	for value in data
		source = lazysource(value)
		isnothing(source) || return source
	end
	nothing
end

#  The data of an HDU that are not read, read from the file. Those of an HDU that was read with `standard = :lenient` are read as quietly (see `remembered`)
function readlazy(type::Type{<:AbstractHDU}, desc::LazyArray)
	keywds = Base.structdiff(desc.keywds, NamedTuple{(:quiet, :checked)})
	haskey(desc.keywds, :quiet) && return silence(() -> readdata(type, desc, keywds))
	haskey(desc.keywds, :checked) && return follow(readdata, FITSv4(), type, desc, keywds)
	readdata(type, desc, keywds)
end

function readdata(type::Type{<:AbstractHDU}, desc::LazyArray, keywds::NamedTuple)
	io = openlazy(desc)
	try
		read(io, type, desc.format, desc.fields; keywds...)
	finally
		close(io)
	end
end

#  The keywords that the data that are not read are read with, which say whether they are read quietly, or with the checks of the text of the standard
remembered(keywds::NamedTuple, ::Standard) = silenced() ? (; keywds..., quiet = true) : keywds
remembered(keywds::NamedTuple, ::FITSv4) = silenced() ? (; keywds..., quiet = true) : (; keywds..., checked = true)

#  The text of the standard has a file of another standard verify its checksums too, if its positions can be returned to
checksummed(standard::Union{Symbol, Nothing}, io::IO) = false
checksummed(standard::Union{Symbol, Nothing}, io::Union{IOStream, IOBuffer}) = standard === :fitsv4

#  The data of an HDU that are read from a file are read when they are first accessed, and are kept, so that the array that is accessed again is the one
#  that was read, and the changes that were made to it are not lost
function Base.getproperty(hdu::HDU, name::Symbol)
	field = getfield(hdu, name)
	if name === :data && field isa LazyArray
		isnothing(field.cache[]) && (field.cache[] = readlazy(typeofhdu(hdu), field))
		field = field.cache[]
	end
	field
end

#  Whether the data are the physical values of a scale and a zero that are not those of the cards, which were changed, so that the bytes that
#  were read cannot be written (a card that not every standard reads may not be that of the data)
rescaled(::Type, data, desc, cards::Cards) = false
rescaled(::Type, data::ScaledArray, desc, cards::Cards) = plain(cards) && (data.scale, data.zero) != (get(cards, "BSCALE", 1), get(cards, "BZERO", 0))
plain(cards::Cards) = all(card -> isnothing(oddity(card, "")), cards)

"""
	changeddata(hdu::HDU)

The HDU that is written in place of `hdu`: `hdu`, if its data are not read from the file that they are in, or are read and are not changed, nor is
the data format of its header, so that they are copied from the file as they are, with the fill after them; or the HDU of the data that were read, which are
written from memory, if they were changed, e.g., `hdu.data[1] = 99`, or the header says another format of the data.
"""
function changeddata(hdu::HDU{T}) where T<:AbstractHDU
	desc = getfield(hdu, :data)
	desc isa LazyArray || return hdu
	data = desc.cache[]
	isnothing(data) && return hdu
	mankeys, _ = getreservedkeys(getfield(hdu, :cards); unchecked = recorded(desc), every = recorded(desc))
	#  (a keyword without a value is as if it were not there, as when the header is verified)
	filter!(entry -> !ismissing(last(entry)), mankeys)
	#  (the warnings of the data were given when they were first read)
	agrees(T, DataFormat(T, missing, complete!(T, getfield(hdu, :cards), mankeys, desc.format)), desc.format) && !rescaled(T, data, desc, getfield(hdu, :cards)) && isequal(data, Logging.with_logger(() -> readlazy(T, desc), Logging.NullLogger())) &&
		return hdu
	cards = recounted(T, outdate(T, restate(hdu)), desc.format)
	standard = getfield(hdu, :standard)
	#  (data that were changed and were read with `standard = :lenient` are the values of cards that the standard that they are written with may not use, so
	#  those are written as every standard reads them)
	lenientread(desc) && (cards = numbered(cards, extensionof(T, cards)))
	HDU{T}(cards, data, getfield(hdu, :wcs), getfield(hdu, :compression), standard)
end

"""
    Base.read(io::IO, ::Type{HDU}; <keywords>)

Read the next header-data unit (HDU) from `io` and return it. The data of an HDU that is read
from a file are by default a lazy array, which is read when the data are accessed (`access = :lazy`), and the data of an HDU that
is read from another stream are read at once. The fill of the last data block is zeros, or ASCII spaces for an ASCII table,
and a warning says if it is not (see [`verifyfill`](@ref)). A fill that is not that of the standard is kept, and written as it is,
only if the data are not read (`access = :lazy` or `:mapped`), or are those of a table or of a compressed image.

# Keywords

- `access::Symbol=:lazy`: how the data of an HDU that is read from a file are accessed. `:lazy` is the default: the file is scanned without reading
  the data, which are read when `hdu.data` is first accessed, as an ordinary array that can be changed, and is kept, so the changes are written (see
  [`Base.write(io::IO, hdu::HDU)`](@ref)). `:memory` reads the data at once, and keeps the bytes of a table or of a compressed image with them. `:mapped` maps
  the data of the primary HDU, an IMAGE extension, a conforming HDU, and random groups that are not records in memory (see [`mapdata`](@ref)), so that
  `hdu.data` is a read-only array (for random groups and binary tables, of arrays) that reads only the values that are indexed from the file, and the
  data of the other types of HDU are lazy. The fields of arrays of variable length of a binary table are read at once. The file must not be modified while
  its data are lazy or mapped. A stream that is not a file is read at once, and `:mapped` is an error for it.
- `type=nothing`: the HDU type, e.g., `Image`, which is otherwise determined by the mandatory
  keywords of the header
- `units::Union{Bool, Module}=true`: the units in the comment of a number are the units of the value (`true` is Unitful, or the module `DynamicQuantities` when it is loaded), unless
  false
- `record::Bool=false`: structure the data as a list of records
- `scale::Bool=true`: apply the scale and zero keywords to the data
- `standard::Symbol`: the standard that the cards and the data of a compressed image or table are read with, `:cfitsio` or `:fitsv4` (see [`Base.write(io::IO, hdu::HDU)`](@ref)), or `:lenient`, which
  reads whatever can be read, with no warnings (see [`fits`](@ref)). With `:fitsv4`, a card that is not of the syntax of the FITS Standard is read as `:lenient` reads it, with a warning. If it is not given it is
  that which the keyword `STANDARD` of the header records, or `:cfitsio`, as a file that has no `STANDARD`, e.g., one of cfitsio, is read. If it is given and is not that which `STANDARD`
  records, it is followed, with a warning, since the data can be read as other values than those that were written. With `:fitsv4`, what the FITS Standard 4.0
  does not have is a warning, e.g., a BUNIT of `JY`, which AIPS writes, or a convention such as SIP or TPV
"""
function Base.read(io::IO, ::Type{HDU}; type = nothing, standard::Union{Symbol, Nothing} = nothing,
    units::Union{Bool, Module} = true, checksum::Bool = false, access = :lazy, kwds...)::HDU
    standard === LENIENT && return silence(() -> read(io, HDU; type, units, checksum, access, kwds...))
    #  (a keyword that names no standard is an error before the file is read)
    isnothing(standard) || Standard(standard)
    access in (:memory, :lazy, :mapped) || throw(ArgumentError("The access of the data is :memory, :lazy, or :mapped, but it is $(repr(access))."))
    access == :mapped && !(io isa IOStream) && throw(ArgumentError("The data of an HDU can only be mapped from a file, and not from $(typeof(io))."))
    #  Read cards
    checksum |= checksummed(standard, io)
    firstpos = checksum ? position(io) : 0
    #  (the units that are known to the comments of the cards are those of the standard of the keyword, since that of the header is not known yet)
    cards, mankeys, reskeys = follow(Standard(something(standard, STANDARD))) do
        read(io, Card; units)
    end
    datapos = checksum ? position(io) : 0

	#  Read data
	#  (what of the keywords other readers take is read before the type of HDU is known, which it can name)
	verify!(cards, mankeys, reskeys; standard = Standard(something(standard, STANDARD)))
	type_  = type === nothing ? classify(Standard(something(standard, STANDARD)), mankeys) : type
	#  The standard is that of the keyword, or that which the header of a compressed HDU records
	followed = Standard(type_, cards, standard)
	cards, format, fields, inferred = verify!(type_, cards, mankeys, reskeys; standard = followed, path = Reading(), source = io) do format
		follow(FieldFormat, followed, type_, format, reskeys, missing)
	end
	format.leng > 0 && ((format, fields) = measure(type_, io, cards, format, fields, followed))
	verify!(followed, type_, cards, fields)
	reading = options(type_, followed, kwds)
	known = decodable(type_, fields, followed)
	if format.leng > 0 || !known
		#  The data begin at the position, and the next HDU begins after the blocks of the data
		pos = position(io)
		N = sizeof(format.type)*format.leng
		#  (the positions of the blocks of data must be integers that an Int holds)
		N <= typemax(Int) - pos - BLOCKLEN || throw(ArgumentError("The data of the HDU are $N bytes, as its header says, which is more than " *
			"a file can have."))
		if !known || io isa IOStream && access != :memory
			# create a lazy array for the HDU data field and move to next HDU, which is mapped if the data are
			data = lazyarray(io, format, fields, remembered(reading, followed))
			access == :mapped && known && mappable(type_, reading) && (data = mapdata(type_, data))
		elseif inferred || buffered(type_, format) || any(card -> !isnothing(oddity(card, "")) || rounded(format.type, card) || card.key in CHECKSUMKEYS ||
				unindicated(card, followed), cards)
			#  (the bytes are kept with the data that are read from them, to be written as they are if the data are not changed, as they are too
			#  if a card of a scale, a zero, or an undefined value is one that not every standard reads, if the stored values of the scaled
			#  data may not be computed from their values, or if a change of the data is to be seen to make their checksums again)
			data = lazyarray(read(io, BLOCKLEN*cld(N, BLOCKLEN)), format, fields, remembered(reading, followed))
			data.cache[] = readlazy(type_, data)
		else
			data = follow(() -> read(io, type_, format, fields; reading...), followed)
		end
		verifyfill(io, type_, pos, N; kept = !isnothing(lazysource(data)))
		seek(io, pos + BLOCKLEN*div(N, BLOCKLEN, RoundUp))
	else
		#  There are no data blocks, so the data are missing, or the empty array that the axes describe
		data = emptydata(type_, format, fields; reading...)
	end
	checksum && heed(() -> verifychecksum(io, cards, firstpos, datapos, position(io)))
	HDU{type_}(cards, data, (), nothing, followed)
end

#  Whether the card is a scale or a zero of data whose stored values may not be computed from their values: a scale of 0, or one that rounds the
#  floating-point or 64-bit values
function rounded(type::Type, card::Card)
	value = card.value
	value isa Number || return false
	inexact = type <: AbstractFloat || sizeof(type) == 8
	occursin(r"^(BSCALE|PSCAL\d+)$", card.key) && return iszero(value) || inexact && !isone(value)
	inexact && !iszero(value) && occursin(r"^(BZERO|PZERO\d+)$", card.key)
end

#  Verify the keywords of a header that its type of HDU does not use. A type of HDU that has such keywords defines its own
verifyunused(::Type{<:AbstractHDU}, cards::Cards) = nothing

#  Verify the data against the header before the header is written. A type of HDU whose header does not have what the data need defines its own
verifydata(::Type{<:AbstractHDU}, data, format::DataFormat, fields) = nothing

#  The data of an array have the number of values that the header counts, which an array that is resized does not, so that the header,
#  which is written before them, is right. The types of HDU whose data are an array use it in their `verifydata`.
function verifylength(data::Union{Missing, AbstractArray}, format::DataFormat)
	n = ismissing(data) ? 0 : length(data)
	n == format.leng || throw(ArgumentError("The data have $n values, but the header counts $(format.leng). Make an HDU of the " *
		"array to change its size."))
end

#  The data of an HDU that has no data blocks are missing. A type of HDU whose data are an array that can have an axis of length 0, i.e.,
#  an array of no values, defines its own
emptydata(::Type{<:AbstractHDU}, format::DataFormat, fields; kwds...) = missing

#  The data of an HDU that are not read, which are copied as they are from the file that they are read from, since the header describes them:
#  the bytes are those of the file, and so is the fill after them, whatever it is. A file that ends before the end of the fill is filled with that of
#  the type of HDU. The format of the header must be that of the data that
#  were read, so that the data have the same type and size.
function rawcopy(io::IO, ::Type{T}, data::LazyArray, format::DataFormat) where T<:AbstractHDU
	agrees(T, format, data.format) || throw(ArgumentError("The header of the HDU has a data format that is not that of the data of the file " *
		"that were not read, which are copied as they are: the header has the type $(format.type), the shape $(format.shape), the " *
		"parameters $(format.param), and the groups $(format.group), and the data have the type $(data.format.type), the shape " *
		"$(data.format.shape), the parameters $(data.format.param), and the groups $(data.format.group). Read the data (`hdu.data`) " *
		"to change them."))
	nbytes = sizeof(data.format.type)*data.format.leng
	src = openlazy(data)
	try
		nbytes > unreadbytes(src) && throw(ArgumentError("The data of the HDU are $nbytes bytes, as its header says, but the file has " *
			"only $(unreadbytes(src)) of them."))
		copybytes(io, src, nbytes)
		nfill = BLOCKLEN*cld(nbytes, BLOCKLEN) - nbytes
		nkept = min(nfill, unreadbytes(src))
		copybytes(io, src, nkept)
		write(io, fill(fillrule(T)[1], nfill - nkept))
	finally
		close(src)
	end
end

#  The data of an HDU are written by the method of its type of HDU, or are copied from the file that they are read from if they are not read
function writedata(io::IO, type::Type{<:AbstractHDU}, data, format::DataFormat, fields; kwds...)
	source = lazysource(data)
	isnothing(source) ? write(io, type, data, format, fields; kwds...) : rawcopy(io, type, source, format)
end

#  A problem of the header, or of the file, that does not satisfy the standard is a warning when it is read, so that a file is always read, and an error when
#  it is written, so that the files that are written satisfy the standard, unless the check is turned off (`check = false`), where it is a warning and the
#  HDU is written as it is. A write sets `STRICTWRITE` for the time of the write: `:eager` if the data are written from memory, `:raw` if they are copied as
#  they are from their file, and `:file` for the HDUs of a file. A problem that writes less than the header says, e.g., the bytes of a row that no field has,
#  which are zeros in the data that are written from memory, says what is lost (`lost`), unless the data are copied.
const STRICTWRITE = :fitsfiles_strictwrite
#  The cards of the primary header that the WCSs of the HDU that is written inherit (see `inheritedwcscards`)
const WCSINHERITED = :fitsfiles_wcsinherited

function problem(message::AbstractString; consequence::AbstractString = "", lost::Union{AbstractString, Nothing} = nothing)
	#  The last sentence of the message that says how the header is read ("It is read as it is.") is the consequence, which is for a file that is read: it is not
	#  for a file that is written, whose error says how the HDU is written
	sentence = match(r"^(.*?) (It is read as .*)$"s, message)
	if !isnothing(sentence)
		message = sentence[1]
		consequence = isempty(consequence) ? sentence[2] : sentence[2] * " " * consequence
	end
	mode = get(task_local_storage(), STRICTWRITE, nothing)
	if isnothing(mode)
		@warn isempty(consequence) ? message : message * " " * consequence
	else
		how = mode == :eager && !isnothing(lost) ? ", where $lost" : " as it is"
		throw(ArgumentError("$message Use check = false to write it$how."))
	end
	nothing
end

macro problem(message)
	:(problem($(esc(message))))
end

#  The keyword `standard` that is given to `read` is followed though the header records another, with a warning, since the data can then be read as other values
function verifyrecord(type::Type, cards::Cards, followed::Standard)
	name = recorded(type, cards)
	isnothing(name) || name == Symbol(followed) || @warn "STANDARD records that the HDU follows standard = :$name, but standard = :$(Symbol(followed)) is given, which is " *
		"followed, so the data can be read as other values than those that were written."
end

#  Record the standard that a compressed HDU follows in its header, unless the header has the keyword STANDARD with another meaning, which is kept
function record!(cards::Cards, standard::Standard)
	k = Base.findfirst(STANDARDKEY, cards)
	if ismissing(k)
		push!(cards, Card(STANDARDKEY, String(Symbol(standard)), STANDARDCOMMENT))
	elseif isstandard(cards[k])
		cards[k] = Card(STANDARDKEY, String(Symbol(standard)), cards[k].comment)
	else
		unrecorded(standard, cards[k].value)
	end
	cards
end
#  (a file that has none is read as cfitsio writes it)
unrecorded(::CFITSio, value) = nothing
unrecorded(::FITSv4, value) = @problem "STANDARD is $(repr(value)), so the header does not record that the HDU follows standard = :fitsv4, which is to be given when it is read."

#  The cards that are written, which a type of HDU whose header has a keyword that the data in memory make wrong corrects, with a warning (see
#  `verifydata`)
correctcards!(::Type{<:AbstractHDU}, cards::Cards, data, format::DataFormat, fields) = cards

"""
    Base.write(io::IO, hdu::HDU; <keywords>)

Write a header-data unit (HDU) to `io`: the header cards, the END card, and blank cards that pad
the header to a multiple of 2880 bytes, followed by the data.

The data of an image array that was read with the BSCALE and BZERO applied, or was changed, is written as the stored
values, which are `(value - BZERO)/BSCALE` rounded to the type of BITPIX (Eq. 3 of the standard). A value that is not in
the range of the type, or NaN when the data do not have a BLANK, is an error. Data that is of the type of BITPIX is the
stored values, and is written as it is, except a [`FITSFiles.ScaledArray`](@ref) (and `ScaledRecords` of random groups), which is the
physical values of floating-point stored values that were read with a BSCALE and a BZERO (or PSCALn and PZEROn) that are not 1 and 0,
with that scale and zero, and the stored values, `(value - BZERO)/BSCALE`, are written. The BSCALE and BZERO of the header of an HDU that
is made from such data are those of the data.

The data have the size that the header says, so it is an `ArgumentError`, whatever `check` is, to write an HDU whose array, or the columns
of whose table, were resized; make an HDU of the data to change their size. (A compressed table is compressed from its columns, with the rows that
they have.)

The data of an HDU that is read from a file are not read until they are accessed (see [`fits`](@ref)), or are mapped (`access = :mapped`),
and are written as they are, with the fill after them, by copying their bytes from the file, so a file is written as it is read,
and the data are not decoded. The header
may be changed, e.g., a card is added, but not the size and the type of the data, which is an `ArgumentError`, and the file must not have been modified
since the HDU was read, which is an `ArgumentError` too. The data that are accessed (`hdu.data`) are read once, and are kept, so a change to the
array, e.g., `hdu.data[1] = 99`, is written, as is the data of a header that says another size or type of the data, from memory; the data that are
accessed and are not changed are copied from the file as they are, as the data that are not read are. So are those of a table or of a compressed image that are
read at once, from a stream that is not a file or with `access = :memory`, whose bytes are kept in memory. A copy of the file that is read when the HDU is written
is what the changed data are compared with.

# Keywords

- `check::Bool=true`: the HDU is written strictly: a header that does not satisfy the standard, e.g., keywords that are not in order, a value that is not
  in fixed format, a value of a reserved keyword that is not of its type, a TNULLn that is not a value of its field, a NAXIS1 that is more than the bytes of
  the fields (whose bytes after them are zeros in the data that are written from memory), is an error, and so is an HDU in a vector that is not in the order of
  the standard, since a file is read leniently, with a warning, so that it is always read. If false, they
  are warnings, and the HDU is written as it is. The check also says that the stored value of each value of the data gives the value again when BSCALE and BZERO
  are applied to it, and raise an error if it does not, e.g., a value of 11.2 for integer data with a BSCALE of 2.5 and a
  BZERO of 10, whose nearest stored value is 0 and gives 10.0; if false, the nearest stored value is written. The characters of the strings
  of a binary table and the characters of an ASCII table are the ASCII text characters (Sects. 7.2.5 and 7.3.3.1), and a string that has others,
  e.g., one that was read with a warning, is an error unless `check` is false, where its bytes are written as they are. A value that is not `missing` and
  is stored as the BLANK or the TNULLn, which is read as `missing` (Sects. 4.4.2.5 and 7.3.2), is an error too, unless `check` is false, where it is written
  and is read as `missing`. The stored values of 64-bit data that are scaled (BSCALE and BZERO, TSCALn and TZEROn, or PSCALn and PZEROn) are computed from
  the physical values, which are rounded, so the HDU that is written from the data that were read may have other stored values in the last bits, and a warning says
  so, once, unless `check` is false. Read the data with `scale = false` to write the stored values as they are
- `checksum::Bool=false`: set the DATASUM and CHECKSUM keywords to the checksums of the data and of the HDU
  (Sect. 4.4.2.7 of the standard), which replace the keywords of the header, if it has them
- `standard::Symbol`: the standard that a compressed image or table is written with, which is that of the HDU (the keyword that it was made or read with) if it is not given, and which the header
  records in `STANDARD`. `:cfitsio` writes them as cfitsio does, and `:fitsv4` as the text of the FITS Standard 4.0 says, where they differ. Of an image: the integers of the undefined pixels and of
  the pixels of 0.0 of a quantized image, and the random numbers of its dither (Sects. 10.1.3 and 10.2.1), `dither = 2` of a lossless `HCompress`, `RICE_1` of 64-bit integers (Table 37), and no
  `ZQUANTIZ = 'NONE'`. Of a table: the descriptors of the variable-length arrays of a tile are the compressed ones then the original ones (Sect. 10.3.6), every array is compressed, though it is not
  smaller, `GZIP_2` shuffles the bytes of complex numbers, which are floating-point numbers (Sect. 10.4.2), and `RICE_1`, if it is asked for, compresses 64-bit integers (Sect. 10.4.1). cfitsio does
  not read what differs. An HDU whose data are not read is copied as it is, unless a `standard` other than its own is given, where its data are read and compressed again, which is lossy for a
  quantized image. Of any HDU: `:cfitsio` also takes the units that AIPS writes in BUNIT and TUNITn, e.g., `JY`, `UNCALIB`, and `DEGREES`, which UVFITS and FITS-IDI files have, and which are
  not units strings of the FITS Standard (Sect. 4.3), so `:fitsv4` does not write them. Nor does it write a HIERARCH keyword that has other characters than those of a keyword (`A-Z`,
  `0-9`, `-`, `_`), as the ESO convention says, e.g., `key.subkey` or `eso det gain`
"""
function Base.write(io::IO, hdu::HDU{<:AbstractHDU}; checksum::Bool = false, kwds...)
	#  (a keyword that names no standard is an error before anything is written)
	isnothing(get(kwds, :standard, nothing)) || Standard(kwds[:standard])
	#  (the checksums of data that were changed are made of the data that are written)
	source, hdu = hdu, changeddata(hdu)
	checksum |= hdu !== source && any(key -> haskey(getfield(source, :cards), key), CHECKSUMKEYS)
	check = get(kwds, :check, true)
	mode = check ? (isnothing(lazysource(getfield(hdu, :data))) ? :eager : :raw) : nothing
	task_local_storage(STRICTWRITE, mode) do
		#  the data that are scaled and may be inexact are warned about once (see `warninexact`)
		task_local_storage(INEXACTWARNED, Ref(false)) do
			writehdu(io, hdu; checksum, kwds...)
		end
	end
end

#  (the keyword `standard` is of the compressed HDUs, whose methods take it, and of the units of BUNIT and TUNITn)
function writehdu(io::IO, hdu::HDU{<:AbstractHDU}; checksum::Bool = false, standard::Union{Symbol, Nothing} = nothing, kwds...)

	#  The cards of the WCSs that the HDU was given, or that are not the cards of the header, are made when the HDU is written
	#  (the WCSs are compared with the cards as they were made from them, with the standard of the HDU)
	cards = follow(writewcs, getfield(hdu, :standard), typeofhdu(hdu), getfield(hdu, :cards), getfield(hdu, :wcs))
	source = lazysource(getfield(hdu, :data))
	unchecked = !get(kwds, :check, true) && recorded(source)
	mankeys, reskeys = getreservedkeys(cards; unchecked, every = unchecked && !isnothing(source))
	followed = isnothing(standard) ? getfield(hdu, :standard) : Standard(standard)
	type   = typeofhdu(hdu)
	cards, format, fields = verify!(type, cards, mankeys, reskeys; standard = followed, path = Writing(), source = getfield(hdu, :data)) do format
		follow(FieldFormat, followed, type, format, reskeys, missing)
	end
	if isnothing(lazysource(getfield(hdu, :data)))
		verifydata(type, getfield(hdu, :data), format, fields)
		cards = correctcards!(type, cards, getfield(hdu, :data), format, fields)
	end
	if checksum
		#  The sums are of the bytes of the data, and then of the header, which has the sums
		data = IOBuffer()
		writedata(data, type, getfield(hdu, :data), format, fields; kwds...)
		bytes = take!(data)
		write(io, setchecksum!(copy(cards), bytes))
		write(io, bytes)
	else
		#  Write cards
		write(io, cards)
		#  Write data
		writedata(io, type, getfield(hdu, :data), format, fields; kwds...)
	end
end

function Base.read(io::IO, ::Type{Card}; standard::Symbol = Symbol(governing()), units::Union{Bool, Module} = true)
    followed = Standard(standard; lenient = true)
    #  (a lenient read, which logs no warnings, reads what can be interpreted)
    syntax = silenced() ? Lenient() : followed
    #  Read cards
    cards = Card{<:Any}[]
    N, M = BLOCKLEN÷CARDLENGTH, CARDLENGTH

    lastblok = false
    nblocks = 0
    while !lastblok
        block = read(io, BLOCKLEN)
        nblocks += 1
        #  The last header block has the END keyword (Sect. 3.3.1), so the file ends before it if there are no more bytes
        isempty(block) && throw(ArgumentError("The header has no END keyword: the file ends after $(nblocks - 1) header " *
            "block$(nblocks == 2 ? "" : "s"), and the last header block must have it (Sect. 3.3.1)."))
        for j=1:min(N, length(block)÷M)
            image = String(block[M*(j-1)+1:M*j])
            card = readcard(image, isempty(cards) ? nothing : cards[end]; standard = syntax, units)
            #  An END keyword that is followed by text is the END of the header, as cfitsio reads it
            ending = typename(card) == End
            if ending || startswith(image, "END     ")
                ending || @warn "The END keyword has text in bytes 9 to 80, which are ASCII spaces (Sect. 4.4.1). It is not read, " *
                    "and is written as spaces."
                lastblok = true
                #  The records after END are filled with ASCII spaces (Sect. 3.3.1)
                all(==(0x20), @view block[M*j+1:end]) || @warn "The header has bytes after the END keyword that are not " *
                    "ASCII spaces (Sect. 3.3.1). They are not read, and are written as spaces."
                break
            end
            push!(cards, card)
        end
        #  A block that ends before END is the end of the file
        lastblok || length(block) < BLOCKLEN && throw(ArgumentError("The header has no END keyword: the file ends after " *
            "$(length(block)) bytes of header block $nblocks, and the last header block must have it (Sect. 3.3.1)."))
        #  A header block has 2880 bytes, so the header is cut short if the file ends in the block that has END
        length(block) < BLOCKLEN && @warn "Header block $nblocks, which has the END keyword, has only $(length(block)) of the " *
            "$BLOCKLEN bytes of a block (Sect. 3.3.1), so the file ends in the header. The header is read as it is."
    end
    #  Create dictionaries of mandatory and reserved keywords, which include the END keyword.
    mankeys, reskeys = getreservedkeys(cards)
    mankeys["END"] = missing
    (cards, mankeys, reskeys)
end

function Base.write(io::IO, cards::Cards)
    #  Write header cards. An END card of the list is not written, since END is appended and ends the header.
    kards = filter(card -> card.key != "END", cards)
    for card in kards
        Base.write(io, repr(card))
    end
    #  Append END card
    Base.write(io, repr(Card("END")))
    M, ncards = length(kards)+1, BLOCKLEN÷CARDLENGTH
    N = ncards*div(M, ncards, RoundUp)
    #  Pad header with blank cards
    for j = M+1:N
        Base.write(io, repr(Card()))
    end
end

"""
	arrangecards!(cards, required)

Return the cards with the required cards first, in the order of `required`, and the remaining
cards of `cards` after them. `required` is a list of `key => value` pairs. A required card that
is in `cards` is moved to its place, with its comment and layout, and the others are made from
the values. The END card is removed, since it is implied and is written by `write`.
"""
function arrangecards!(cards::Cards, required)
	kards = Card{<:Any}[]
	for (key, value) in required
		j = Base.findfirst(key, cards)
		#  a card of a long string moves with its CONTINUE cards
		append!(kards, ismissing(j) ? [Card(key, value)] : splice!(cards, j:lastcard(cards, j)))
	end
	popat!(cards, "END")
	append!(kards, cards)
end

#  The layout of the header of a type of HDU, whose keywords of the structure and of the data an HDU of another layout does not have, and which a type of HDU defines.
#  A Conform HDU, which has none, takes the cards as they are
layout(::Type) = nothing

#  The layout of the cards, or nothing if they have neither SIMPLE nor XTENSION, which say what they are
function layout(cards::Cards, standard::Standard)
	if haskey(cards, "XTENSION") && !isprimary(cards)
		name = extensionname(standard, string(cards["XTENSION"]))
		name == "IMAGE" && return :image
		name == "TABLE" && return :table
		name == "BINTABLE" || return :other
		haskey(cards, "ZIMAGE") ? :compressed : :bintable
	elseif haskey(cards, "SIMPLE")
		grouped(get(cards, "GROUPS", false)) && get(cards, "NAXIS1", nothing) == 0 ? :random : :image
	end
end

#  The keywords of the kind of a header and of the shape of its data, and those of the data of the layouts. The keywords of the names, the units, and the display of
#  fields are those of both kinds of table, and the others of a field are of the kind of table that they are written for
const LAYOUTKEYS = r"^(SIMPLE|XTENSION|EXTEND|BLOCKED|PCOUNT|GCOUNT|GROUPS|BITPIX|NAXIS\d*|TFIELDS|THEAP|CHECKSUM|DATASUM)$"
const IMAGEDATAKEYS = r"^(BSCALE|BZERO|BLANK|BUNIT|DATAMIN|DATAMAX)$"
const RANDOMDATAKEYS = r"^((PTYPE|PSCAL|PZERO)\d+|BSCALE|BZERO|BLANK|BUNIT|DATAMIN|DATAMAX)$"
const FIELDKEYS = r"^(TTYPE|TFORM|TBCOL|TUNIT|TSCAL|TZERO|TNULL|TDISP|TDIM|TLMIN|TLMAX|TDMIN|TDMAX)\d+$"
const FORMKEYS = r"^(TFORM|TBCOL|TSCAL|TZERO|TNULL|TDIM)\d+$"

#  Whether a keyword of cards of the layout `source` is not taken by an HDU of the layout `target`
function foreign(key::AbstractString, source::Symbol, target::Symbol)
	occursin(LAYOUTKEYS, key) && return true
	source == :image && return occursin(IMAGEDATAKEYS, key)
	source == :random && return occursin(RANDOMDATAKEYS, key)
	source in (:table, :bintable) && return occursin(target in (:table, :bintable) ? FORMKEYS : FIELDKEYS, key)
	source == :compressed || return false
	occursin(ZCOMPRESSIONKEYS, key) || occursin(ZTABLEKEYS, key) || haskey(ZRESTORED, key) || key == "ZBLANK" ||
		target != :image && occursin(IMAGEDATAKEYS, key)
end

#  The keywords of cards of the same layout that are of another kind of header: of an extension for a primary array, and of a primary array for an IMAGE extension
otherkind(::Type, key::AbstractString) = false

#  Whether the HDU of the type takes all the cards of the layout `source`, which a compressed image does of those of another compressed image
takes(type::Type, source::Symbol) = layout(type) == source

#  The cards that an HDU of the type is made from, which are those that are given, without the keywords of another kind of header, and, if the cards are those of
#  another layout, e.g., an image's for a table, without the keywords of the structure and of the data of that layout, which are made from the data
function recast(type::Type, cards::Cards, standard::Standard)
	target, source = layout(type), layout(cards, standard)
	(isnothing(target) || isnothing(source)) && return cards
	unwanted = takes(type, source) ? key -> otherkind(type, key) : key -> foreign(key, source, target)
	kards, j = Card{<:Any}[], 1
	while j <= length(cards)
		last = lastcard(cards, j)
		unwanted(cards[j].key) || append!(kards, @view cards[j:last])
		j = last + 1
	end
	kards
end

#  The keywords of a table that was compressed are restored for the data that are given, except for a compressed table, whose settings they give
restored(::Type, cards::Cards) = haskey(cards, "ZTABLE") ? originalcards(cards) : cards

#  The data of an HDU that is made without data are those that its cards describe, so they cannot be of another layout
function verifylayout(type::Type, cards::Cards, standard::Standard)
	target, source = layout(type), layout(cards, standard)
	isnothing(target) || isnothing(source) || takes(type, source) || throw(ArgumentError("The cards are those of $(describe(Val(source))), " *
		"which cannot make an HDU of the type $(nameof(type)) without data."))
	nothing
end
describe(::Val{:image}) = "an image"
describe(::Val{:table}) = "an ASCII table"
describe(::Val{:bintable}) = "a binary table"
describe(::Val{:compressed}) = "a compressed image"
describe(::Val{:random}) = "random groups"
describe(::Val{:other}) = "another extension"

#  The INHERIT of an extension that is made is immediately after the mandatory keywords, the last of which is TFIELDS of a table and GCOUNT of another extension
#  (Sect. 4.4.2.6). The primary header, which has no INHERIT, is left as it is
function inherit!(cards::Cards)
	haskey(cards, "XTENSION") || return cards
	j = Base.findfirst("INHERIT", cards)
	last = Base.findfirst("TFIELDS", cards)
	ismissing(last) && (last = Base.findfirst("GCOUNT", cards))
	(ismissing(j) || ismissing(last) || j == last + 1) && return cards
	card = popat!(cards, j)
	insert!(cards, j < last ? last : last + 1, card)
	cards
end

#  The keywords of a WCS that have an index (Sect. 8)
const WCSROOTS = String["CTYPE", "CRPIX", "CRVAL", "CDELT", "CUNIT", "CROTA", "CRDER", "CSYER", "CNAME"]
#  The keywords of the coordinate types of an image and of the columns of a table
const CTYPEKEY = r"^(CTYPE\d+|\d+CTYP\d+|TCTYP\d+)[A-Z]?$"

#  An indexed keyword is a root and a positive integer index without leading zeros, which is from 1 to 999 (Sect. 4.1.2.1), e.g., NAXIS1, and the keywords of the
#  coordinates of a WCS that have an alternate version letter are a root and the letter, e.g., WCSAXESA (Sect. 8.1). An index of 0 is also matched, for the verification
#  of the keyword of its type of HDU that says that it is not the keyword of a parameter or of a field (e.g., PTYPE0), and an index with leading zeros is not (see `verifyindexes`).
const KEYVERSION = r"^(WCSAXES|EQUINOX)[A-Z]$"

#  Whether the keyword is one of the roots, or is a root with an index or a version letter. The index is the digits at the end of the keyword, which are 1 to 3, with no leading zero
#  unless it is the one digit 0. The keyword is looked at as bytes, since a keyword is of ASCII characters, and a regular expression makes a match for each card.
function isrootkey(roots::AbstractVector{<:AbstractString}, key::AbstractString)
	key in roots && return true
	n = ncodeunits(key)
	i = n
	while i > 0 && UInt8('0') <= codeunit(key, i) <= UInt8('9')
		i -= 1
	end
	digits = n - i
	if 1 <= digits <= 3 && (digits == 1 || codeunit(key, i + 1) != UInt8('0'))
		return SubString(key, 1, thisind(key, i)) in roots
	end
	occursin(KEYVERSION, key)
end

#  A mandatory keyword, or one of a compression, that is repeated has the value of the first of its cards, as cfitsio reads it, and another has that
#  of the last. A header that was read with `standard = :lenient` or :fitsv4 is written with the values of `every` record that has no value indicator,
#  which it was read with, and that of data that do not say how they were read with those of its mandatory keywords (`unchecked`)
function getreservedkeys(cards::Cards; unchecked::Bool = false, every::Bool = false)
	mankeys = Dict{AbstractString, ValueType}()
	reskeys = Dict{AbstractString, ValueType}()
	records = Int[]
	others = Pair{String, ValueType}[]
	for (j, card) in enumerate(cards)
		#  (a record without a value indicator has no value, but `standard = :lenient` reads the number that it has)
		if commentary(card)
			(unmarked(governing()) || unchecked || every) && push!(records, j)
			continue
		end
		key, value = keyed(card, cards, j)
		mandatorykey = isrootkey(MANDATORYKEYS, key)
		first_ = mandatorykey || occursin(ZCOMPRESSIONKEYS, key)
		mandatorykey && haskey(mankeys, key) && push!(others, key => value)
		mandatorykey && !haskey(mankeys, key) && (mankeys[key] = value)
		isrootkey(RESERVEDKEYS, key) && !(first_ && haskey(reskeys, key)) && (reskeys[key] = value)
	end
	for j in records
		key, text = cards[j].key, joinvalue(cards, j)
		mandatorykey = isrootkey(MANDATORYKEYS, key)
		#  (a header that was read with another standard is written with the values of its mandatory keywords only)
		every || unmarked(governing()) || mandatorykey || continue
		numbered_ = occursin(UNMARKEDNUMBERS, key)
		number = mandatorykey || numbered_ ? recordvalue(text) : nothing
		#  (these are read from such a record only if it has a number)
		numbered_ && isnothing(number) && continue
		value = isnothing(number) ? interpret(text) : number
		mandatorykey && !haskey(mankeys, key) && (mankeys[key] = value)
		isrootkey(RESERVEDKEYS, key) && !haskey(reskeys, key) && (reskeys[key] = value)
	end
	isempty(others) || settle!(mankeys, reskeys, others)
	(mankeys, reskeys)
end

#  The keywords of the fields of a table, the copies of which may be told apart by the rows of the table
const FIELDCOPYKEYS = r"^(TFORM|ZFORM|TBCOL)[0-9]+$"

#  The copy of a repeated keyword of a field that fits the rows of the table is read, if only one does, and otherwise the first is
function settle!(mankeys::AbstractDict, reskeys::AbstractDict, others::AbstractVector)
	copies = Dict{String, Vector{ValueType}}()
	for (key, value) in others
		values = get!(() -> ValueType[mankeys[key]], copies, key)
		any(isequal(value), values) || push!(values, value)
	end
	filter!(entry -> length(last(entry)) > 1 && occursin(FIELDCOPYKEYS, first(entry)), copies)
	isempty(copies) && return nothing
	for (key, value) in fitrows(Val(Symbol(xtensionvalue(mankeys))), mankeys, copies)
		mankeys[key] = value
		haskey(reskeys, key) && (reskeys[key] = value)
	end
end

#  The values of the copies that fit the rows, by the XTENSION of the table
fitrows(::Val, mankeys::AbstractDict, copies::AbstractDict) = ()

#  The first card of each keyword of a field that has the value that is read, of those that have copies with other values
function chosencopies(cards::Cards)
	mankeys = getreservedkeys(cards)[1]
	found, differing = Dict{String, Int}(), Set{String}()
	for (j, card) in enumerate(cards)
		!commentary(card) && occursin(FIELDCOPYKEYS, card.key) || continue
		key, value = keyed(card, cards, j)
		isequal(value, get(mankeys, key, value)) ? get!(found, key, j) : push!(differing, key)
	end
	filter!(entry -> first(entry) in differing, found)
end

#  A card that the standard that is followed does not read, as cfitsio reads it
reread(card::Card) = card
reread(card::Card{Invalid}) = readcard(card_image(card); standard = CFITSio())

#  Whether the data cannot be determined without the keyword: a mandatory one, one of a compression, or the name of a column of a compressed image
structural(key::AbstractString, value) = isrootkey(MANDATORYKEYS, key) || occursin(ZCOMPRESSIONKEYS, key) || compressedcolumn(key, value)
compressedcolumn(key::AbstractString, value) = false
compressedcolumn(key::AbstractString, value::AbstractString) =
	indexed(key) == "TTYPEn" && uppercase(strip(value)) in (NEEDEDCOLUMNS..., SCALECOLUMNS...)

#  The keyword and the value of a card for the dictionaries: such a keyword has its value though its card is not read by the standard that is followed,
#  which is a warning of the record (see `verifyrecords`), so that the data can be read
keyed(card::Card, cards::Cards, j::Integer) = card.key, joinvalue(cards, j)
function keyed(card::Card{Invalid}, cards::Cards, j::Integer)
	again = reread(card)
	!(again isa Card{Invalid}) && structural(uppercase(card.key), again.value) ? (again.key, again.value) : (card.key, joinvalue(cards, j))
end

#  Whether the header of the data may have the numbers of such records: that of data that are not read yet says whether it was read with
#  `standard = :lenient` or :fitsv4, and data that are in memory, e.g., random groups that are read, do not say
recorded(source) = lenientread(source) || checkedread(source)
recorded(::Nothing) = true

#  The seed of the dither of a compressed image and the values of the parameters of its algorithm, which are read from a record that has no value
#  indicator only if it has a number
const ZDITHER0 = "ZDITHER0"
const ZVAL = "ZVAL"
const UNMARKEDNUMBERS = Regex("^($(ZDITHER0)|$(ZVAL)[0-9]+)\$")

#  Whether the values of records that have no value indicator are read: the text of the standard reads them as a lenient read does
unmarked(::Standard) = silenced()
unmarked(::FITSv4) = true

#  The text of a record that has no value indicator, in which `standard = :lenient` reads a control character as a space, as it does in a card
unblanked(text::AbstractString) = replace(text, blanked(Lenient()) => SPACE)

#  The number or the logical of the text of a record that has no value indicator, before its comment, or nothing
function recordvalue(text)
	text isa AbstractString || return nothing
	body = strip(first(split(unblanked(text), '/'; limit = 2)))
	body == "T" ? true : body == "F" ? false : quotednumber(body)
end

#  The value of the text of a record that has no value indicator, which is read as that of a record that has one
function interpret(text::AbstractString)
	parsed = parsevaluecomment(Value, unblanked(text); standard = Lenient(), units = false)
	isnothing(parsed) ? text : first(parsed)
end

#  The first keyword of a header says whether it is that of the primary HDU or of an extension (Sects. 4.4.1.1 and 4.4.1.2), as cfitsio takes it
isprimary(cards::Cards) = !isempty(cards) && first(cards).key == "SIMPLE"

#  XTENSION is not used in a primary header
function disclaim!(mankeys::AbstractDict, cards::Cards)
	isprimary(cards) && haskey(mankeys, "XTENSION") || return mankeys
	@problem "XTENSION must not appear in the primary header (Sect. 4.4.1.1), whose first keyword is SIMPLE. It is read as it is, and is not used."
	delete!(mankeys, "XTENSION")
	mankeys
end

typeofhdu(::HDU{T}) where T = T

"""
	typeofhdu(data)
	typeofhdu(dict)
	typeofhdu(data, dict)

Determine the HDU type based on the data structure, the mandatory keywords, or
both.
"""
function typeofhdu(data::U) where
	U <: Union{AbstractArray, Tuple, NamedTuple, Missing}

	ismissing(data) && return missing
	for type in HDUTYPES
		fromdata(type, data) && return type
	end
	error("Unknown HDU")
end

function typeofhdu(mankeys::Dict{S, V}) where {S <: AbstractString, V <: ValueType}
	#  SIMPLE is T if the file conforms to the Standard, and F if it does not (Sect. 4.4.1.1)
	if !haskey(mankeys, "XTENSION") && haskey(mankeys, "SIMPLE")
		simple = mankeys["SIMPLE"]
		simple isa Bool ||
			throw(ArgumentError("SIMPLE must be a logical, T or F, but its value is $(repr(simple))."))
	end
	for type in HDUTYPES
		frommandatory(type, mankeys) && return type
	end
	throw(ArgumentError("The type of the HDU cannot be determined from its header, which has neither SIMPLE nor XTENSION (Sect. 4.4.1)."))
end

function typeofhdu(data::U, mankeys::Dict{S, V}) where
{U <: Union{AbstractArray, Tuple, NamedTuple, Missing},
	S <: AbstractString, V <: ValueType}

	#  The mandatory keywords, if there are any, take precedence over the data
	isempty(mankeys) || return typeofhdu(mankeys)
	for type in HDUTYPES
		fromdata(type, data) && return type
	end
	error("Unknown HDU")
end

####    Array-like Functions

function datasize(mankeys::Dict, start::Integer = 1)
	#  Determine the shape of the array
	N = get(mankeys, "NAXIS", 0)
	N > 0 ? Tuple(mankeys["NAXIS$j"] for j ∈ start:N) : ()
end

#  The value of a mandatory keyword of the cards, which `standard = :lenient` reads from a record that has no value indicator too
function keyvalue(cards::Cards, key::AbstractString, default)
	j = Base.findfirst(key, cards)
	ismissing(j) ? counted(default) : counted(reread(cards[j]).value)
end

#  A number that is in a string, or in a record that has no value indicator, and a whole number as an integer
counted(value) = something(wholenumber(value), value)
counted(value::AbstractString) = counted(recordvalue(value), value)
counted(::Nothing, text) = text
counted(value, text) = counted(value)

datatype(cards::Cards) = BITS2TYPE[keyvalue(cards, "BITPIX", 32)]
datadims(cards::Cards) = keyvalue(cards, "NAXIS", 0)

function datasize(cards::Cards, start::Integer = 1)
	#  Determine the shape of the array
	N = datadims(cards)
	N > 0 ? Tuple(keyvalue(cards, "NAXIS$j", 0) for j ∈ start:N) : ()
end

####    Generic IO Functions

#  The number of bytes that are left to read in `io`, or the largest integer if they are not known.
unreadbytes(io::IOBuffer) = bytesavailable(io)
unreadbytes(io::IOStream) = filesize(io) - position(io)
unreadbytes(io::IO) = typemax(Int)

#  Data that are decompressed are made in memory from sizes that the header says, which the file does not bound, so more than the memory of the
#  machine holds are an error
function verifymemory(nbytes::Integer)
	nbytes <= Sys.total_memory() || throw(ArgumentError("The data of the HDU are $nbytes bytes decompressed, as its header says, which is more " *
		"than the $(Sys.total_memory()) bytes of memory of the machine."))
	nothing
end

"""
	readbytes(io, n)

Read the `n` bytes of the data of an HDU. An error says that the file is shorter than the header says if
it has fewer bytes, instead of the data failing to match the shape of the array.
"""
function readbytes(io::IO, n::Integer)
	n > unreadbytes(io) && throw(shortdata(n, unreadbytes(io)))
	bytes = read(io, n)
	length(bytes) < n && throw(shortdata(n, length(bytes)))
	bytes
end

shortdata(n::Integer, m::Union{Integer, Nothing}) = ArgumentError("The data of the HDU is $n bytes, as its header says, but the file has " *
	"only $(isnothing(m) ? "fewer" : m) of them.")

"""
	readarray(io, type, shape)

Read the array of the values of `type` and the `shape` of the data of an HDU, which are in network (big-endian) byte order, into the array, and
swap them in place, so that the array is the only copy of the data that is made (`readbytes` reads the bytes and the swap makes a second array). An error says
that the file is shorter than the header says, as `readbytes` does.
"""
function readarray(io::IO, ::Type{T}, shape::Tuple{Vararg{Integer}}) where T
	n = sizeof(T)*prod(shape)
	n > unreadbytes(io) && throw(shortdata(n, unreadbytes(io)))
	data = Array{T}(undef, shape)
	try
		read!(io, data)
	catch e
		e isa EOFError ? throw(shortdata(n, nothing)) : rethrow()
	end
	map!(ntoh, data, data)
end

function padblock(io::IO, format::DataFormat, pad::UInt8 = 0x00)
	#  Pad remaining data block to BLOCKLEN length (2880 bytes)
	N = format.leng*sizeof(format.type)
	nbloks = div(N, BLOCKLEN, RoundUp)
	Base.write(io, fill(pad, nbloks*BLOCKLEN-N))
end


####    Dictionary key behaviour functions for Cards

#  Whether the keyword of the card is `upkey`, which is in upper case, without regard to the case of the keyword of the card, and without making a string of it, which is
#  what a search of a long list of cards does for each card
function samekey(card::Card, upkey::AbstractString)
	key = card.key
	key == upkey && return true
	ncodeunits(key) == ncodeunits(upkey) || return false
	for (a, b) in zip(key, upkey)
		uppercase(a) == b || return false
	end
	true
end

Base.haskey(cards::Cards, key::AbstractString) = !ismissing(Base.findfirst(key, cards))

#  The card with another keyword, whose value and comment are written as they are
rename(card::Card, key::AbstractString) = key == card.key ? card :
	Card(typename(card), key, card.value, card.units, card.comment, reformat(card.format))

"""
    joinvalue(cards, j)

Return the value of the card at index `j`. The value of a continued string is the value of the
card joined with the CONTINUE cards that follow it.
"""
joinvalue(cards::Cards, j::Integer) =
	basetype(typename(cards[j])) == Value && continued(cards[j]) ?
	joincards(@view cards[j:end]).value : cards[j].value

"""
    units(card)
    units(cards, key)

Return the units of a card, or of the first card of a list of cards with the keyword, which are
`nothing` if the value has no units. The units are not part of the value.
"""
units(card::Card) = card.units

function units(cards::Cards, key::AbstractString)
	j = Base.findfirst(key, cards)
	ismissing(j) && throw(KeyError(key))
	cards[j].units
end

function Base.getindex(cards::Cards, key::AbstractString)
	j = Base.findfirst(key, cards)
	ismissing(j) && throw(KeyError(key))
	joinvalue(cards, j)
end

function Base.get(cards::Cards, key::AbstractString, default = nothing)
	j = Base.findfirst(key, cards)
	ismissing(j) ? default : joinvalue(cards, j)
end

"""
    get(cards, key, default)
    get(cards, keys, defaults)

Return the value of the first card with the keyword `key`, or `default` if there is no such card.
With a list of keys, which is a `Vector` of strings or a tuple of strings, return the tuple of the values of the first cards with the keywords, in the order
of the keys, where the default of a keyword that is not found is the default at the same position. The
types of the values are the types of the cards, and not the types of the defaults. The value of a
continued string is the joined string. Indexes, e.g., a range or a tuple of integers, are those of `Base.get` for an array. See [`getall`](@ref) for the values of all the cards with a
keyword.
"""
#  The keys are a Vector or a tuple of strings, and a tuple has a key, so that the method is not ambiguous with the methods of Base for the indexes of an array, e.g., a range or a tuple of integers
function Base.get(cards::Cards, keys::Union{Vector{<:AbstractString}, Tuple{AbstractString, Vararg{AbstractString}}},
	defaults::Union{AbstractArray, Tuple})

	length(keys) == length(defaults) ||
		throw(DimensionMismatch("The keys and the defaults have different lengths."))
	values = Any[defaults...]
	for (j, key) in enumerate(keys)
		k = Base.findfirst(key, cards)
		ismissing(k) || (values[j] = joinvalue(cards, k))
	end
	(values...,)
end

function Base.findfirst(key::AbstractString, cards::Cards)
	upkey = uppercase(key)
	for (j, card) in enumerate(cards)
		samekey(card, upkey) && return j
	end
	missing
end

"""
    findall(key, cards)

Return the indexes of all the cards with the keyword `key`, in the order of the header. The indexes
are empty if there is no such card.
"""
function Base.findall(key::AbstractString, cards::Cards)
	upkey = uppercase(key)
	found = Int[]
	for (j, card) in enumerate(cards)
		samekey(card, upkey) && push!(found, j)
	end
	found
end

"""
    getall(cards, key)
    getall(cards, keys)

Return the values of all the cards with the keyword `key`, in the order of the header, e.g., the
values of the `COMMENT` or `HISTORY` cards, which are the vector of the values, or an empty vector if
there is no such card. With a list of keys, return the tuple of the vectors of the keys. The value of
a continued string is the joined string, and the `CONTINUE` cards of the string are not values.
"""
getall(cards::Cards, key::AbstractString) = [joinvalue(cards, j) for j in Base.findall(key, cards)]
getall(cards::Cards, keys::Union{AbstractArray, Tuple}) = Tuple(getall(cards, key) for key in keys)

"""
    setvalue!(cards, key, value; <keywords>)

Replace the value of the first card with the keyword `key`. A string that does not fit on a card
is split into the cards of a long string, and the CONTINUE cards of a string that is replaced
are removed. The keywords, i.e., `fixed`, `append`, `slash`, `lpad`, `rpad`, `upad`, `truncate`,
and `splitat`, are those of `setvalue!(card, value)`, where the default of a layout keyword is the
layout of the card. The cards are always replaced, which is the way to split the value again.
"""
#  The index of the last card of the value of the card j, which is j, or the last of the CONTINUE cards that continue its string
function lastcard(cards::Cards, j::Integer)
	n = j
	while n < length(cards) && continued(cards[n]) && basetype(typename(cards[n+1])) == Continue
		n += 1
	end
	n
end

function setvalue!(cards::Cards, key::AbstractString, value::ValueInput; kwds...)

	j = Base.findfirst(key, cards)
	ismissing(j) && throw(KeyError(key))
	n = lastcard(cards, j)
	new = setvalue!(cards[j], value; kwds...)
	pieces = new isa Card ? [new] : new
	#  A list of cards of one type, e.g., [Card("A", 1)], cannot have a card of another type, which a new value can need
	for card in pieces
		card isa eltype(cards) || throw(ArgumentError("The value $(repr(value)) of $key needs a card of the type $(typeof(card)), but the list of cards is a $(typeof(cards)), " *
			"which has only cards of the type $(eltype(cards)). Make the list of cards with Card[...], a Vector{Card}, which has cards of any type."))
	end
	splice!(cards, j:n, pieces)
	cards
end

#  Setting the value that the cards have leaves the cards as they are, including the pieces
#  of a long string.
function Base.setindex!(cards::Cards, value::ValueInput, key::AbstractString)
	j = Base.findfirst(key, cards)
	ismissing(j) && throw(KeyError(key))
	old = joinvalue(cards, j)
	same = old isa AbstractString && value isa AbstractString && trimvalue(old) == trimvalue(value)
	same || setvalue!(cards, key, value)
	return
end

"""
    popat!(cards, key, default = Card())

Remove the first card with the keyword `key`, and the `CONTINUE` cards that continue its string, and return the card. Return `default` if there is
no such card.
"""
function Base.popat!(cards::Cards, key::AbstractString, default = Card())
	j = Base.findfirst(key, cards)
	ismissing(j) && return default
	card = cards[j]
	splice!(cards, j:lastcard(cards, j))
	card
end
