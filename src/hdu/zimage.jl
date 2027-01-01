####    ZImage HDU functions (Sect. 10.1 and 10.2 of the standard)

#  A compressed image is a binary table whose rows are the compressed tiles of an image (ZIMAGE = T), so its header is that of a binary table, which has the keywords that describe
#  the image and its compression (ZBITPIX, ZNAXISn, ZTILEn, ZCMPTYPE, ZNAMEi and ZVALi, ZQUANTIZ, ZDITHER0), and its data on the disk are those of a binary table, in the
#  column COMPRESSED_DATA of arrays of the heap. The data of the HDU are the image, whose tiles are decompressed by the compression type of the algorithm of ZCMPTYPE (see
#  `CompressionType`), with the keywords as its parameters, as the stored values of an image whose BSCALE, BZERO, and BLANK are those of the header.
struct ZImage <: AbstractHDU end
layout(::Type{ZImage}) = :image
takes(::Type{ZImage}, source::Symbol) = source in (:image, :compressed)

#  A compressed image is a binary table, so it is tried before the Bintable HDU
detectpriority(::Type{ZImage}) = 1
recorded(::Type{ZImage}, cards::Cards) = named(get(cards, STANDARDKEY, nothing))
options(::Type{ZImage}, standard::Standard, kwds) = (; kwds..., standard = Symbol(standard))
frommandatory(::Type{ZImage}, mankeys) = isequal(xtensionvalue(mankeys), "BINTABLE") && get(mankeys, "ZIMAGE", false) === true
registerhdu!(ZImage)

#  The mandatory and reserved keywords of the HDU (see `getreservedkeys`): the keywords of the image are reserved too, since the fields of the HDU have them
union!(MANDATORYKEYS, ["ZIMAGE", "ZBITPIX", "ZNAXIS", "ZCMPTYPE"])
union!(RESERVEDKEYS, ["ZIMAGE", "ZBITPIX", "ZNAXIS", "ZCMPTYPE", "ZTILE", "ZNAME", "ZVAL", "ZMASKCMP", "ZQUANTIZ", "ZDITHER0", "ZSIMPLE", "ZEXTEND", "ZBLOCKED",
    "ZTENSION", "ZPCOUNT", "ZGCOUNT", "ZBLANK", "ZHECKSUM", "ZDATASUM"])

"""
	Base.size(hdu::HDU{ZImage})

The dimensions of the image that a ZIMAGE extension holds, which are its ZNAXISn, not the NAXISn of the table of the compressed tiles that are in the file.
"""
Base.size(hdu::HDU{ZImage}) = Tuple(wholenumber(getfield(hdu, :cards), "ZNAXIS$j", 0) for j in 1:wholenumber(getfield(hdu, :cards), "ZNAXIS", 0))

#  The fill after the data is zeros, as for a binary table (see `verifyfill`)
fillrule(::Type{ZImage}) = (0x00, "zeros", "Sect. 7.3.3")

#  The values of ZCMPTYPE (Table 36 of the standard)
const ZIMAGEALGORITHMS = ["RICE_1", "GZIP_1", "GZIP_2", "PLIO_1", "HCOMPRESS_1", "NOCOMPRESS"]
#  The names of ZCMPTYPE that cfitsio reads and the standard does not have, and the names that they are
const ZALIASES = Dict("RICE_ONE" => "RICE_1")
canonical(standard::Standard, algorithm::AbstractString) = accepting(standard) ? get(ZALIASES, algorithm, algorithm) : algorithm
#  The block sizes of Rice of Table 37
const RICEBLOCKSIZES = (16, 32)
#  The greatest index of ZNAMEi and ZVALi (Sect. 10.1.2)
const ZPARAMETERS = 999
#  The names of the parameters of an algorithm in their places (Tables 37 and 39), by which cfitsio takes their values
const PARAMETERNAMES = Dict("RICE_1" => ("BLOCKSIZE", "BYTEPIX"), "HCOMPRESS_1" => ("SCALE", "SMOOTH"))
placednames(algorithm) = isnothing(algorithm) ? () : get(PARAMETERNAMES, get(ZALIASES, algorithm, algorithm), ())
#  The algorithms whose first parameter cfitsio requires
const ZVALUED = ("RICE_1", "HCOMPRESS_1")
#  The values of ZQUANTIZ (Sect. 10.2.1), which is NO_DITHER if the header does not have it
const ZIMAGEQUANTIZATIONS = ["NO_DITHER", "SUBTRACTIVE_DITHER_1", "SUBTRACTIVE_DITHER_2"]
#  The values of ZQUANTIZ that are dithered, and the seed of a dither that has no ZDITHER0
const ZDITHERS = ZIMAGEQUANTIZATIONS[2:3]
const ZSEED = 1
#  The value of ZQUANTIZ that cfitsio writes for floating-point values that are not quantized, which the standard does not have
const ZUNQUANTIZED = "NONE"
#  The quantization level if none is given, in units of the noise of a tile, which is that of cfitsio
const ZQUANTIZELEVEL = 4
#  The values of ZMASKCMP that are read (Sect. 10.2.2), which are the algorithms without loss, and those that are written
const ZMASKALGORITHMS = ["PLIO_1", "GZIP_1", "GZIP_2", "RICE_1", "NOCOMPRESS"]
const ZMASKWRITTEN = ["PLIO_1", "GZIP_1"]

"""
    ZImageField(table, image, shape, tile, algorithm, parameters, quantization, dither, blank)

The descriptor of the data of a compressed image: the fields of the binary table that has the tiles, the descriptor of the values of the image, the shape of the image and of its tiles,
the algorithm and its parameters (ZNAMEi and ZVALi), the quantization of the floating-point values, and the seed of its dither, and the integer of the undefined values of the quantized
values (ZBLANK).
"""
struct ZImageField <: AbstractField
    "The fields of the binary table"
    table::Vector{BinaryField}
    "The descriptor of the values of the image: the type, BSCALE, BZERO, and BLANK"
    image::ImageField
    "The shape of the image (ZNAXISn)"
    shape::Tuple{Vararg{Int}}
    "The shape of a tile (ZTILEn)"
    tile::Tuple{Vararg{Int}}
    "The compression algorithm (ZCMPTYPE)"
    algorithm::String
    "The parameters of the algorithm (ZNAMEi => ZVALi)"
    parameters::Dict{String, Any}
    "The quantization of the floating-point values (ZQUANTIZ)"
    quantization::String
    "The seed of the dither (ZDITHER0)"
    dither::Int
    "The quantized integer of the undefined values (ZBLANK)"
    blank::Union{Int, Nothing}
    "The algorithm of the masks of the undefined values (ZMASKCMP)"
    maskcompression::Union{String, Nothing}
end

#  The keywords that describe the compressed image are integers (Sect. 10.1), and the header is that of a binary table
function verify!(standard::Standard, ::Type{ZImage}, cards::Cards, mankeys::AbstractDict, reskeys::AbstractDict)
    cards = verify!(standard, Bintable, cards, mankeys, reskeys)
    verifytypes!(keywords(ZImage), mankeys, reskeys)
    verifymandatory(ZImage, cards, mankeys, reskeys)
    verifyaxes(mankeys, reskeys)
    verifyparameters(reskeys)
    verifyseed(mankeys, reskeys)
    verifyorigin(mankeys, reskeys)
    verifysentinel(reskeys, get(mankeys, "ZBITPIX", nothing))
    cards
end

#  cfitsio does not open a compressed image with a seed of the dither that is not from 1 to ZRANDOMLENGTH, whether or not the values are
#  dithered, nor one with an axis of no pixels whose tiles are of 1 pixel or less, which then has no rows of tiles
function verifyranges(::Type{ZImage}, mankeys::AbstractDict, reskeys::AbstractDict)
    seed = get(reskeys, "ZDITHER0", nothing)
    seed isa Integer && !(seed in 1:ZRANDOMLENGTH) && refuse("whose ZDITHER0, $seed, is not from 1 to $ZRANDOMLENGTH")
    for d in 1:get(mankeys, "ZNAXIS", 0)
        extent = get(() -> get(reskeys, "ZNAXIS$d", nothing), mankeys, "ZNAXIS$d")
        #  (the tiles are the rows of the image if the header does not have their size)
        tile = get(reskeys, "ZTILE$d", d == 1 ? extent : 1)
        extent isa Integer && tile isa Integer && extent == 0 && tile <= 1 &&
            refuse("whose ZNAXIS$d is 0 and whose ZTILE$d is $tile")
    end
end

#  The keywords of a compressed image that are mandatory besides those of its table (Sect. 10.1.1), which are anywhere in the header
mandatory(::Type{ZImage}, mankeys::AbstractDict) = (header = "a compressed image", section = "Sect. 10.1.1",
    ordered = (), others = ("ZIMAGE", "ZBITPIX", "ZNAXIS", "ZNAXISn", "ZCMPTYPE"), sequence = ())

#  The types of the values of the parameters of the algorithms (Table 37), ZVALi, which the names ZNAMEi give. A value that is a string is
#  checked when it is used (see `numeric`)
const ZPARAMETERTYPES = Dict{String, Tuple}("BLOCKSIZE" => (Integer => Used(),), "BYTEPIX" => (Integer => Used(),),
    "SMOOTH" => (Integer => Used(),), "SCALE" => (Real => Used(),))

function verifyparameters(reskeys::AbstractDict)
    for k in 1:ZPARAMETERS
        name, value = get(reskeys, "ZNAME$k", nothing), get(reskeys, "ZVAL$k", nothing)
        name isa AbstractString && !isnothing(value) && !ismissing(value) && !(value isa AbstractString) || continue
        verifytypes!(ZPARAMETERTYPES, Dict(uppercase(strip(name)) => value))
    end
end

#  The keywords of a compressed image, which are those of the image and of its tiles (Sect. 10.1), besides those of the binary table that holds them
const ZIMAGETYPES = merge(ARRAYTYPES, Dict{String, Tuple}("ZBITPIX" => INTEGER, "ZNAXIS" => SIZE, "ZNAXISn" => SIZE, "ZPCOUNT" => SIZE,
    "ZGCOUNT" => SIZE, "ZTILEn" => SIZE, "ZDITHER0" => INTEGER, "ZBLANK" => (Integer => Refused(),),
    "ZSIMPLE" => LOGICAL, "ZEXTEND" => LOGICAL, "ZBLOCKED" => LOGICAL, "ZTENSION" => TEXT, "ZHECKSUM" => TEXT, "ZDATASUM" => TEXT,
    "ZQUANTIZ" => TEXT, "ZMASKCMP" => TEXT))
keywords(::Type{ZImage}) = ZIMAGETYPES

#  The PCOUNT and the GCOUNT of an IMAGE extension (Sect. 7.1.1)
const ZCOUNTS = Dict("ZPCOUNT" => 0, "ZGCOUNT" => 1)

#  The keywords of the structure of the original image are those of a primary array, or those of an IMAGE extension, so a header does not have both (Sect. 10.1.2)
function verifyorigin(mankeys::AbstractDict, reskeys::AbstractDict)
    present(keys) = filter(key -> haskey(mankeys, key) || haskey(reskeys, key), collect(keys))
    primary, extension = present(ZPRIMARYKEYS), present(ZEXTENSIONKEYS)
    isempty(primary) || isempty(extension) || @problem "The header has $(join(primary, ", ")) of a primary array, and $(join(extension, ", ")) of an IMAGE extension, but the image that was compressed was one of them (Sect. 10.1.2). It is read as it is, and restored as a primary array if it has ZSIMPLE."
    for (key, value) in ZCOUNTS
        given = get(mankeys, key, get(reskeys, key, value))
        given isa Integer && given != value && @problem "$key is $given, but that of an IMAGE extension is $value (Sects. 7.1.1 and 10.1.2). It is read as it is, and $value is restored."
    end
end

#  The sizes of the axes of the image are positive (Sect. 10.1.1). This is verified too when an HDU is made from an image (see `verifycards!`)
function verifyaxes(mankeys::AbstractDict, reskeys::AbstractDict)
    #  (ZNAXIS is the NAXIS of the image, which has its limits)
    verifyvalue(mankeys, "ZNAXIS", 0:MAXAXES, "an integer from 0 to $MAXAXES")
    for d in 1:get(mankeys, "ZNAXIS", 0)
        value = get(() -> get(reskeys, "ZNAXIS$d", nothing), mankeys, "ZNAXIS$d")
        value isa Integer && value == 0 && @problem "ZNAXIS$d is 0, but the sizes of the axes of a compressed image are positive (Sect. 10.1.1). It is read as it is."
    end
    verifyextent(mankeys, reskeys)
end

#  The axes and the sizes of the tiles beyond ZNAXIS are not used
function verifyextent(headers::AbstractDict...)
    for key in sort!(collect(union(keys.(headers)...)))
        occursin(r"^(ZNAXIS|ZTILE)\d+$", key) && surplus(key, headers...) &&
            @problem "$key is beyond ZNAXIS $(something((get(header, "ZNAXIS", nothing) for header in headers)...)), and is not used."
    end
end
function verifycards!(::Type{ZImage}, cards::Cards, mankeys::AbstractDict, reskeys::AbstractDict, format::DataFormat)
    verifycommon(Bintable, cards, mankeys, reskeys)
    verifytypes!(keywords(ZImage), mankeys, reskeys)
    verifyaxes(mankeys, reskeys)
    verifyseed(mankeys, reskeys)
    verifyorigin(mankeys, reskeys)
    verifyparameters(reskeys)
    verifysentinel(reskeys, get(mankeys, "ZBITPIX", nothing))
    cards
end

#  The values of a floating-point image that are dithered have the seed of the dither, ZDITHER0, without which they are not those that were quantized (Sect. 10.2.1)
function verifyseed(mankeys::AbstractDict, reskeys::AbstractDict)
    quantization = get(reskeys, "ZQUANTIZ", nothing)
    quantization isa AbstractString && uppercase(strip(quantization)) in ZDITHERS || return
    get(() -> get(reskeys, "ZBITPIX", 0), mankeys, "ZBITPIX") < 0 || return
    seed = get(reskeys, "ZDITHER0", nothing)
    if isnothing(seed)
        @problem "ZDITHER0, the seed of the dither of the quantized values, is missing (Sect. 10.2.1). The seed is read as $ZSEED."
    elseif seed isa Integer && !(seed in 1:ZRANDOMLENGTH)
        @problem "ZDITHER0 is $seed, but the seed of the dither is from 1 to $ZRANDOMLENGTH (Sect. 10.2.1). It is read as it is."
    end
end

#  The raw value of the undefined pixels of an image, or nothing. Those of an integer image are BLANK (Sect. 10.1.3), but cfitsio takes them from ZBLANK, which the standard has for
#  floating-point images, if the header has it: from the column of the table, tile by tile (see `mark!`), and if there is none, from the keyword. The image has one value for them, which is
#  its BLANK when it is restored: that of the keyword, or, for a column, BLANK, or a value at the end of the range of the type if there is no BLANK. A keyword ZBLANK that is
#  not a value of the type is not used (cfitsio takes its low bits, which are those of other values). (`blank` is BLANK, `zblank` the keyword ZBLANK, and `column` whether the table has a
#  column ZBLANK)
sentinel(::Standard, type::Type, blank, zblank, column::Bool) = blank
function sentinel(::CFITSio, type::Type{<:Integer}, blank, zblank, column::Bool)
    column && return something(blank, Int(type <: Signed ? typemin(type) : typemax(type)))
    !isnothing(zblank) && typemin(type) <= zblank <= typemax(type) ? Int(zblank) : blank
end
sentinel(standard::Standard, fields::ZImageField) = sentinel(standard, fields.image.type, fields.image.miss, fields.blank, hascolumn(fields, "ZBLANK"))

#  Whether the table of the tiles has a column of the name
hascolumn(fields::ZImageField, name::AbstractString) = any(field -> uppercase(field.name) == name, fields.table)

#  The fields of an image whose undefined pixels are those of the standard that is followed
function adopt(standard::Standard, fields::ZImageField)
    miss = sentinel(standard, fields)
    miss == fields.image.miss && return fields
    image = fields.image
    ZImageField(fields.table, ImageField(image.type, image.zero, image.scale, miss, image.dmin, image.dmax), fields.shape, fields.tile, fields.algorithm, fields.parameters,
        fields.quantization, fields.dither, fields.blank, fields.maskcompression)
end

#  Give the cards of an image the BLANK of its undefined pixels, if it is not the one that they have
function undefine!(cards::Cards, miss::Union{Integer, Nothing})
    isnothing(miss) && return cards
    k = Base.findfirst("BLANK", cards)
    if ismissing(k)
        push!(cards, Card("BLANK", miss))
    elseif cards[k].value != miss
        cards[k] = Card("BLANK", miss, cards[k].comment)
    end
    cards
end

#  What of the header of a compressed image is that of one standard only is said when it is read with the other. An integer image whose undefined pixels cfitsio takes from ZBLANK is read as
#  cfitsio reads it, which is said too, and the Rice of 64-bit integers, which cfitsio does not have, is read as the standard has it
function verify!(standard::CFITSio, ::Type{ZImage}, cards::Cards, fields::ZImageField)
    bytepix = get(fields.parameters, "BYTEPIX", nothing)
    canonical(standard, fields.algorithm) == "RICE_1" && bytepix isa Integer && bytepix > ricelimit(standard) &&
        @warn "BYTEPIX is $bytepix, but cfitsio has no Rice of 64-bit integers. It is read as the standard has it (Table 37)."
    canonical(standard, fields.algorithm) == "NOCOMPRESS" &&
        @warn "ZCMPTYPE is 'NOCOMPRESS', but cfitsio has no images that are not compressed, so it cannot read this one. Use standard = :fitsv4 for no warning."
    type, zblank = fields.image.type, fields.blank
    #  (cfitsio writes unsigned integers by PLIO_1 as their values, and takes none of them as undefined)
    fields.algorithm == "PLIO_1" && offsettype(type, fields.image.scale, fields.image.zero) === UInt16 && !(isnothing(fields.image.miss) && isnothing(zblank)) &&
        @warn "The image has unsigned 16-bit integers that are compressed by PLIO_1, whose undefined pixels cfitsio reads as numbers. Use another compression for no warning."
    type <: Integer || return nothing
    type === Int64 && @warn "The image has 64-bit integers (ZBITPIX = 64), but cfitsio has no compressed images of them, so it may not read this one. " *
        "Use standard = :fitsv4 for no warning."
    isnothing(zblank) || typemin(type) <= zblank <= typemax(type) ||
        @warn "ZBLANK is $zblank, which is not a value of the type $type of the image, so it is not used for its undefined pixels (Sect. 10.1.3)."
    hascolumn(fields, "ZBLANK") || sentinel(standard, fields) != fields.image.miss || return nothing
    @warn "The integer image has ZBLANK, but the undefined pixels of integers are those of BLANK (Sect. 10.1.3). The pixels of ZBLANK are read as undefined, as cfitsio reads them. " *
        "Use standard = :fitsv4 to read those of BLANK."
end

#  What cfitsio has and the standard does not is not read as cfitsio reads it (the block sizes of Rice are read all the same, since the tiles have no other meaning)
function verify!(::FITSv4, ::Type{ZImage}, cards::Cards, fields::ZImageField)
    algorithm, parameters = fields.algorithm, fields.parameters
    haskey(ZALIASES, algorithm) &&
        @warn "ZCMPTYPE is $(repr(algorithm)), the name that cfitsio has for $(ZALIASES[algorithm]), which is not a value of Table 36 of the standard. The image cannot be decompressed with standard = :fitsv4."
    fields.quantization == ZUNQUANTIZED &&
        @warn "ZQUANTIZ is 'NONE', which cfitsio writes for values that are not quantized, but it is one of $(join(ZIMAGEQUANTIZATIONS, ", ", " or ")) (Sect. 10.2.1). It is disregarded."
    strings = quoted(cards)
    isempty(strings) || @warn "The values of $(join(strings, ", ")) are character strings, but the parameters are numbers (Tables 37 and 39). They are read as the numbers that they have, as cfitsio reads them."
    if algorithm == "RICE_1"
        blocksize = get(parameters, "BLOCKSIZE", nothing)
        isnothing(blocksize) || blocksize in RICEBLOCKSIZES ||
            @warn "The block size of the Rice compression is $blocksize pixels, but it is $(join(RICEBLOCKSIZES, " or ")) (Table 37 of the standard). It is read as it is."
    elseif algorithm == "HCOMPRESS_1"
        scale, smooth = get(parameters, "SCALE", 0), get(parameters, "SMOOTH", 0)
        scale isa Real && scale < 0 &&
            @warn "SCALE is $scale, but it is 0.0 or larger (Table 39 of the standard), and cfitsio writes a divisor as a negative SCALE. The values are those of the tiles."
        smooth isa Real && !iszero(smooth) &&
            @warn "SMOOTH is $smooth, a parameter of cfitsio that Table 39 of the standard does not have. The image is not smoothed."
    end
    hascolumn(fields, "UNCOMPRESSED_DATA") && @warn "The column UNCOMPRESSED_DATA of cfitsio is not one of the columns of Sect. 10.1.3 of the standard. It is not read."
    #  (a header that records :fitsv4 was written without the shift)
    shifted(fields) && recorded(ZImage, cards) !== :fitsv4 &&
        @warn "cfitsio adds $PLIOSHIFT to the integers of the unsigned 16-bit images that it compresses by PLIO_1, which the standard does not. They are read without the shift with standard = :fitsv4."
    nothing
end

#  The keywords of the parameters whose values are numbers that are written as character strings, which cfitsio reads as the numbers
quoted(cards::Cards) = String[card.key for card in cards if !commentary(card) && occursin(r"^ZVAL\d+$", card.key) && card.value isa AbstractString &&
    numeric(card.value) isa Number]

#  The tiles of a compressed image have pixels on each axis
function untiled(standard::Standard, tile::Tuple)
    message = "The tiles of a compressed image have 1 pixel or more on each axis, but ZTILEn are $(join(tile, ", ")) (Sect. 10.1.2)."
    refusing(standard) && throw(ArgumentError(message))
    @problem "$message It is read as it is, but its image cannot be decompressed."
end

#  ZQUANTIZ = 'NONE' is the quantization of the values that are not quantized for cfitsio
unquantized(standard::Standard, quantization::AbstractString) = accepting(standard) && quantization == ZUNQUANTIZED

#  The image of an algorithm, a quantization, or masks that are not known cannot be decompressed (see `decodable`). An image of no axes has no data, but its table may have rows, whose
#  bytes are kept in the same way
decodable(::Type{ZImage}, fields::ZImageField, standard::Standard) = !isempty(fields.shape) && canonical(standard, fields.algorithm) in ZIMAGEALGORITHMS && isnothing(unknown(fields, standard))

#  What the image needs to be decompressed and is not known, or nothing: the quantization of an image that has the scales of quantized values, and the algorithm of the masks of an image
#  that has masks
function unknown(fields::ZImageField, standard::Standard)
    if any(<(1), fields.tile)
        "ZTILEn are $(join(fields.tile, ", ")), but the tiles have 1 pixel or more on each axis (Sect. 10.1.2)."
    elseif fields.image.type <: AbstractFloat && hascolumn(fields, "ZSCALE") && !(fields.quantization in ZIMAGEQUANTIZATIONS || unquantized(standard, fields.quantization))
        "ZQUANTIZ is $(repr(fields.quantization)), but it is one of $(join(ZIMAGEQUANTIZATIONS, ", ", " or ")) (Sect. 10.2.1)."
    elseif !isnothing(fields.maskcompression) && !(fields.maskcompression in ZMASKALGORITHMS) && hascolumn(fields, "NULL_PIXEL_MASK")
        "ZMASKCMP is $(repr(fields.maskcompression)), but it is one of $(join(ZMASKALGORITHMS, ", ", " or ")) (Sect. 10.2.2)."
    end
end
function check(fields::ZImageField, standard::Standard)
    message = unknown(fields, standard)
    isnothing(message) || throw(ArgumentError("The image cannot be decompressed: $message"))
end

#  The format of the data on the disk is that of a binary table
DataFormat(::Type{ZImage}, data::Union{Missing, AbstractArray}, mankeys::Dict{S, V}) where {S <: AbstractString, V <: ValueType} = DataFormat(Bintable, missing, mankeys)
verify!(::Type{ZImage}, cards::Cards, format::DataFormat, mankeys::AbstractDict) = verify!(Bintable, cards, format, mankeys)

function FieldFormat(::Type{ZImage}, format::DataFormat, reskeys::Dict{S, V}, data::Union{Missing, AbstractArray}; kwds...) where {S <: AbstractString, V <: ValueType}
    table = FieldFormat(Bintable, format, filter(pair -> !ofbytes(first(pair), reskeys), reskeys), missing; kwds...)
    for key in ("ZBITPIX", "ZNAXIS", "ZCMPTYPE")
        haskey(reskeys, key) || throw(ArgumentError("$key is missing, but it is a mandatory keyword of a compressed image (Sect. 10.1.1)."))
    end
    haskey(BITS2TYPE, reskeys["ZBITPIX"]) || throw(ArgumentError("ZBITPIX is $(reskeys["ZBITPIX"]), but it is one of $(join(sort!(collect(keys(BITS2TYPE))), ", ", " or ")) (Sect. 10.1.1)."))
    type = BITS2TYPE[reskeys["ZBITPIX"]]
    naxis = reskeys["ZNAXIS"]
    for d in 1:naxis
        haskey(reskeys, "ZNAXIS$d") || throw(ArgumentError("ZNAXIS$d is missing, but ZNAXIS is $naxis (Sect. 10.1.1)."))
    end
    shape = ntuple(d -> Int(reskeys["ZNAXIS$d"]), naxis)
    all(>=(0), shape) || throw(ArgumentError("ZNAXISn are the sizes of the axes of the image, which are not negative, but they are $(join(shape, ", ")) (Sect. 10.1.1)."))
    #  The tiles are the rows of the image if the header does not have their size (Sect. 10.1.2)
    tile = ntuple(d -> Int(get(reskeys, "ZTILE$d", d == 1 ? shape[1] : 1)), naxis)
    #  (an image of such tiles cannot be decompressed, see `unknown`)
    all(d -> tile[d] >= 1 || shape[d] == 0, 1:naxis) || untiled(governing(), tile)
    #  (an axis of no pixels has no tiles, whatever their size is said to be)
    tile = ntuple(d -> shape[d] == 0 ? max(tile[d], 1) : tile[d], naxis)
    ntiles = naxis == 0 ? 0 : prod(d -> big(cld(shape[d], max(tile[d], 1))), 1:naxis)
    format.shape[2] > ntiles && @problem "NAXIS2 of the compressed image is $(format.shape[2]), but the image has $ntiles tiles, each of " *
        "which is a row (Sect. 10.1). The rows after them are not read."
    algorithm = word(reskeys, "ZCMPTYPE")
    #  (the header of an image whose algorithm is not known is read, and its bytes are copied, but it cannot be decompressed)
    algorithm in ZIMAGEALGORITHMS || haskey(ZALIASES, algorithm) ||
        @problem "ZCMPTYPE is $(repr(algorithm)), but it is one of $(join(ZIMAGEALGORITHMS, ", ", " or ")) (Table 36 of the standard). It is read as it is, but its image cannot be decompressed."
    parameters = Dict{String, Any}()
    names = placednames(algorithm)
    for k in 1:ZPARAMETERS
        #  (a name without a value is not given)
        named = !ismissing(get(reskeys, "ZNAME$k", missing))
        placed = !named && k <= length(names) && haskey(reskeys, "ZVAL$k")
        named || placed || (k < length(names) ? continue : break)
        placed && @problem "ZNAME$k is missing, but it is the name of the parameter of ZVAL$k (Sect. 10.1.2). It is read as '$(names[k])', the " *
            "parameter of that place."
        ismissing(get(reskeys, "ZVAL$k", nothing)) && @problem "ZVAL$k has no value, but it is that of the parameter ZNAME$k (Sect. 10.1.2), " *
            "which has its default value."
        #  (cfitsio takes the names of the parameters in either case)
        parameters[named ? word(reskeys, "ZNAME$k"; anycase = true) : names[k]] = numeric(get(reskeys, "ZVAL$k", nothing))
    end
    quantization = ismissing(get(reskeys, "ZQUANTIZ", missing)) ? "NO_DITHER" : word(reskeys, "ZQUANTIZ")
    message = "ZQUANTIZ is $(repr(quantization)), but it is one of $(join(ZIMAGEQUANTIZATIONS, ", ", " or ")) (Sect. 10.2.1)."
    #  (the header of an image whose quantization is not known is read, and its bytes are copied, but the values that are quantized with it cannot be decompressed)
    #  (NONE is that of cfitsio, which `verify` says for :fitsv4)
    if !(quantization in ZIMAGEQUANTIZATIONS || quantization == ZUNQUANTIZED)
        @problem "$message It is read as it is, but an image that is quantized with it cannot be decompressed."
    end
    #  The values of the image are described as those of an image
    image = FieldFormat(Image, DataFormat(type, prod(shape), shape, 0, 1, 0), reskeys, data)
    blank = get(reskeys, "ZBLANK", nothing)
    #  The algorithm of the masks of the undefined pixels, which are compressed without loss (Sect. 10.2.2)
    maskcompression = ismissing(get(reskeys, "ZMASKCMP", missing)) ? nothing : word(reskeys, "ZMASKCMP")
    isnothing(maskcompression) || maskcompression in ZMASKALGORITHMS ||
        @problem "ZMASKCMP is $(repr(maskcompression)), but it is one of $(join(ZMASKALGORITHMS, ", ", " or ")), the algorithms without loss (Sect. 10.2.2). It is read as it is, but an image that has masks cannot be decompressed."
    ZImageField(table, image, shape, tile, algorithm, parameters, quantization, isint(get(reskeys, "ZDITHER0", ZSEED)) ? Int(get(reskeys, "ZDITHER0", ZSEED)) : ZSEED, isint(blank) ? Int(blank) : nothing, maskcompression)
end

#  The value of a keyword that names an algorithm or a parameter, which is a string, in upper case and without the spaces around it
function word(keys::AbstractDict, key::AbstractString; anycase::Bool = false)
    value = keys[key]
    value isa AbstractString || throw(ArgumentError("$key must be a character string, but its value is $(repr(value))."))
    anycase || strip(value) == uppercase(strip(value)) ||
        @problem "$key is $(repr(value)), but the names of the compression are upper case (Sect. 10). It is read in upper case."
    uppercase(strip(value))
end

#  The value of a parameter, which may be of any type (Sect. 10.1.2): a number that is written as a character string is that number
numeric(value) = value
#  (a parameter without a value is not given)
numeric(::Missing) = nothing
numeric(value::AbstractString) = something(tryparse(Int, strip(value)), tryparse(Float64, strip(value)), value)

#  The value of a parameter of the algorithm that is a number, or the default if the header does not have it
function number(fields::ZImageField, key::AbstractString, default::Number)
    value = get(fields.parameters, key, nothing)
    isnothing(value) && return default
    value isa Number || throw(ArgumentError("The parameter $key of $(fields.algorithm) must be a number, but its value is $(repr(value))."))
    value
end

#  The same for a parameter that is an integer
function whole(fields::ZImageField, key::AbstractString, default::Integer)
    value = number(fields, key, default)
    isinteger(value) && typemin(Int) <= value <= typemax(Int) || throw(ArgumentError("The parameter $key of $(fields.algorithm) must be an integer, but its value is $value."))
    Int(value)
end

#  The random numbers of the subtractive dither (Appendix I of the standard): the 10000 values of the generator of Park and Miller (1988) with the seed 1, as 32-bit floating-point numbers
const ZRANDOMLENGTH = 10000
#  The columns of the compressed bytes of the tiles, and of their masks
const ZBYTECOLUMNS = ("COMPRESSED_DATA", "GZIP_COMPRESSED_DATA", "NULL_PIXEL_MASK")

#  A column of compressed bytes is read as it is, whatever the keywords say of how the values of its field are read
const ZVALUEKEYS = r"^(TSCAL|TZERO|TNULL|TDIM)([0-9]+)$"
function ofbytes(key::AbstractString, keywords)
    m = match(ZVALUEKEYS, key)
    isnothing(m) && return false
    name = get(keywords, "TTYPE" * m[2], nothing)
    name isa AbstractString && uppercase(strip(name)) in ZBYTECOLUMNS
end

#  cfitsio applies a TSCALn or a TZEROn that is a number to the compressed bytes too, so it cannot read the image
function verifyunused(::Type{ZImage}, cards::Cards)
    for card in cards
        ofbytes(card.key, cards) && card.value isa Real || continue
        unchanged = startswith(card.key, "TSCAL") ? 1 : startswith(card.key, "TZERO") ? 0 : nothing
        isnothing(unchanged) || card.value == unchanged || @problem "$(card.key) is $(card.value), but its column holds the compressed " *
            "bytes of the tiles, which are not scaled (Sect. 10.1.3). It is not used."
    end
end
function zrandom()
    values = Vector{Float32}(undef, ZRANDOMLENGTH)
    seed = 1.0
    a, m = 16807.0, 2147483647.0
    for k in 1:ZRANDOMLENGTH
        temp = a * seed
        seed = temp - m * trunc(temp / m)
        values[k] = Float32(seed / m)
    end
    values
end
const ZRANDOM = zrandom()

#  The compression of a tile that has `npix` values of the type `type`: the algorithm of ZCMPTYPE with its parameters, whose values that the tile does not say are the type of the values
#  (the quantized values are 32-bit integers) and the number of pixels, and the level of gzip is that of the compression that the HDU was made with
function tilecompression(fields::ZImageField, npix::Integer, type::Type, standard::Standard = CFITSio(); level::Integer = GZIPLEVEL)
    algorithm = canonical(standard, fields.algorithm)
    if algorithm == "RICE_1"
        Rice{integertype(whole(fields, "BYTEPIX", 4))}(; blocksize = whole(fields, "BLOCKSIZE", 32), npix)
    elseif algorithm == "GZIP_1"
        Gzip{type}(; shuffle = false, level)
    elseif algorithm == "GZIP_2"
        Gzip{type}(; shuffle = true, level)
    elseif algorithm == "PLIO_1"
        PLIO(; npix)
    elseif algorithm == "HCOMPRESS_1"
        zval = number(fields, "SCALE", 0)
        HCompress(; scale = max(zval, 0), divisor = trunc(Int, min(max(-zval, 0) + 0.5, typemax(Int32))), smooth = smoothed(standard, fields))
    elseif algorithm == "NOCOMPRESS"
        NoCompression{type}()
    else
        hint = haskey(ZALIASES, algorithm) ? " It is read as $(ZALIASES[algorithm]) with standard = :cfitsio." : ""
        throw(ArgumentError("The image cannot be decompressed: ZCMPTYPE is $(repr(algorithm)), but it is one of $(join(ZIMAGEALGORITHMS, ", ", " or ")) (Table 36 of the standard).$hint"))
    end
end

#  SMOOTH, the smoothing of the values of a lossy H-compress, is a parameter of cfitsio, which Table 39 of the standard does not have
smoothed(::CFITSio, fields::ZImageField) = number(fields, "SMOOTH", 0) != 0
smoothed(::FITSv4, fields::ZImageField) = false

#  The shift of the integers of a PLIO tile: PLIO has no negative integers, so cfitsio adds 32768 to the stored integers of the unsigned 16-bit images (BZERO = 32768) before it compresses them, and the
#  reader subtracts it. The standard does not have it, so its images of that type have no stored integers that are negative. It is 0 for other images and algorithms
const PLIOSHIFT = 32768
shifted(fields::ZImageField) = fields.algorithm == "PLIO_1" && fields.image.type == Int16 && fields.image.zero == PLIOSHIFT
pliooffset(::CFITSio, fields::ZImageField) = shifted(fields) ? PLIOSHIFT : 0
pliooffset(::FITSv4, fields::ZImageField) = 0

#  Whether the standard can compress the stored integers of an image by the algorithm
checkshift(::CFITSio, fields::ZImageField, image::AbstractArray) = nothing
checkshift(::FITSv4, fields::ZImageField, image::AbstractArray) = shifted(fields) && any(<(0), image) &&
    throw(ArgumentError("PLIO_1 compresses the integers from 0 (Sect. 10.4.3), but the unsigned 16-bit image has values below $PLIOSHIFT, whose stored integers are negative. " *
        "Use another compression, or standard = :cfitsio, which shifts them."))

#  The column of the table of a name, whose case is not significant (Sect. 10.1.3), or nothing
function tilecolumn(table::NamedTuple, name::AbstractString)
    for key in keys(table)
        uppercase(String(key)) == name && return table[key]
    end
    nothing
end

#  The index (from 0) of the random number that gives the first offset of a tile of the row `row` of the table, I0 of Eq. 15, which is `row - 1 + ZDITHER0`. The files of cfitsio begin one place
#  earlier, which a file that cfitsio wrote shows
onset(::CFITSio, row::Integer, seed::Integer) = mod(row - 2 + seed, ZRANDOMLENGTH)
onset(::FITSv4, row::Integer, seed::Integer) = mod(row - 1 + seed, ZRANDOMLENGTH)
#  The offsets of a tile are less than 500 (Eq. 16)
const ZOFFSETS = 500
#  The index at which the random numbers of a tile are started again, at the offset of the next of the first numbers: the standard says at 500, and cfitsio goes on to the end of the numbers,
#  which a tile of more than 500 pixels shows
bound(::CFITSio) = ZRANDOMLENGTH
bound(::FITSv4) = ZOFFSETS

#  The random numbers of the subtractive dither of the tile of the row `row` of the table, for each of its `n` pixels (Appendix I and Sect. 10.2.1)
ditherrandoms(n::Integer, row::Integer, seed::Integer, standard::Standard = CFITSio()) = ditherrandoms!(Vector{Float64}(undef, n), row, seed, standard)

function ditherrandoms!(randoms::AbstractVector{Float64}, row::Integer, seed::Integer, standard::Standard = CFITSio())
    i0 = onset(standard, row, seed)
    i1 = trunc(Int, ZRANDOM[i0 + 1] * ZOFFSETS)
    for k in eachindex(randoms)
        randoms[k] = ZRANDOM[i1 + 1]
        i1 += 1
        if i1 == bound(standard)
            i0 += 1
            i0 == ZRANDOMLENGTH && (i0 = 0)
            i1 = trunc(Int, ZRANDOM[i0 + 1] * ZOFFSETS)
        end
    end
    randoms
end

#  The values of a tile as the floating-point numbers of its pixels: the quantized integers I of the tile are F = (I - R + 0.5) ZSCALE + ZZERO for the
#  random numbers R of the subtractive dither of the tile (Eq. 14 and Sect. 10.2.1), F = I ZSCALE + ZZERO if there are none, which is without the dither (Eq. 12),
#  the pixels of ZBLANK are NaN, and, if `second` is true, which is the second dither, the integer of `iszeropixel` is the pixel of 0.0
#  (the multiplication and the addition are fused, as cfitsio has them, which matters if the zero is near the integers: those near the undefined pixels)
function dequantize!(pixels::AbstractArray{T}, ints::AbstractVector{<:Integer}, zscale::Float64, zzero::Float64, randoms::AbstractVector{Float64}, second::Bool,
    blank::Union{Integer, Nothing}, standard::Standard = CFITSio()) where T

    dithered = !isempty(randoms)
    k = 0
    for i in eachindex(pixels)
        k += 1
        integer = ints[k]
        value = fma(dithered ? Float64(integer) - randoms[k] + 0.5 : Float64(integer), zscale, zzero)
        second && iszeropixel(standard, integer) && (value = 0.0)
        pixels[i] = !isnothing(blank) && integer == blank ? T(NaN) : T(value)
    end
    pixels
end

#  The value of the type of the pixels of a value of a tile: an integer wraps in the type
cast(::Type{T}, value) where T <: Integer = value % T
cast(::Type{T}, value) where T = T(value)
#  The same for a value that is limited to the range of the type
saturate(::Type{T}, value) where T <: Integer = clamp(value, T)
#  The same for a value that must be in the range
narrow(::Type{T}, value) where T <: Integer = typemin(T) <= value <= typemax(T) ? value % T :
    throw(ArgumentError("A tile has the integer $value, which is not a value of the type $T of the image. cfitsio shifts the integers of PLIO_1 of unsigned 16-bit images: use standard = :cfitsio."))

#  How the values of a tile are put in pixels of the type `T`. A lossy H-compress gives values that are beyond the range of the type of the image, which are limited to it, as cfitsio
#  limits those of 8 and 16 bits. It wraps those of 32 bits, which the standard does not say, and are limited for `:fitsv4`, whose values are decompressed as 64-bit integers for it
conversion(::CompressionType, ::Standard, ::Type) = cast
conversion(::HCompress, ::Standard, ::Type{<:Union{UInt8, Int16}}) = saturate
conversion(::HCompress, ::FITSv4, ::Type{Int32}) = saturate
#  (a PLIO_1 tile of a 16-bit image has integers beyond its range only if they were shifted, as cfitsio shifts them, which `:fitsv4` does not read)
conversion(::PLIO, ::FITSv4, ::Type{Int16}) = narrow
valuetype(compression::CompressionType, ::Standard) = eltype(compression)
valuetype(::HCompress, ::FITSv4) = Int64

#  The values of a tile, less the shift of its integers, in its pixels
function store!(pixels::AbstractArray{T}, values::AbstractArray, offset::Integer = 0, convert_::F = cast) where {T, F}
    k = firstindex(values) - 1
    for i in eachindex(pixels)
        k += 1
        pixels[i] = convert_(T, iszero(offset) ? values[k] : values[k] - offset)
    end
    pixels
end

#  The columns of the table of the tiles that are read, which are looked up once: each is nothing if the table does not have it
struct TileColumns{C, G, U, S, Z, B, M}
    compressed::C
    gzipped::G
    uncompressed::U
    zscale::S
    zzero::Z
    blank::B
    masks::M
end
#  (UNCOMPRESSED_DATA is a column of cfitsio)
TileColumns(table::NamedTuple, standard::Standard) = TileColumns(tilecolumn(table, "COMPRESSED_DATA"), tilecolumn(table, "GZIP_COMPRESSED_DATA"),
    accepting(standard) ? tilecolumn(table, "UNCOMPRESSED_DATA") : nothing, (tilecolumn(table, name) for name in ("ZSCALE", "ZZERO", "ZBLANK", "NULL_PIXEL_MASK"))...)

#  What the tiles of an image are read with, which is the same for all of them: the columns, the compression, and the quantization
struct TileReader{K <: TileColumns, C <: CompressionType, S <: Standard}
    columns::K
    compression::C
    quantized::Bool
    offset::Int
    dithered::Bool
    second::Bool
    seed::Int
    blank::Union{Int, Nothing}
    standard::S
end

#  The arrays that the tiles of one task are read into, which are reused: the values of a tile, the random numbers of its dither, and the workspace of the compression
struct TileSpace{V, W <: Workspace}
    values::Vector{V}
    randoms::Vector{Float64}
    workspace::W
end
TileSpace(compression::CompressionType, standard::Standard) = TileSpace(Vector{valuetype(compression, standard)}(), Float64[], Workspace(compression))
Base.close(space::TileSpace) = close(space.workspace)

#  The number of values of a tile is that of its pixels
checktile(n::Integer, row::Integer, pixels::AbstractArray) = n == length(pixels) ||
    throw(ArgumentError("The tile $row of the compressed image has $n values, but its size is $(join(size(pixels), "×")) (Sect. 10.1)."))

#  The columns of a tile that has no values, and the column that is not read
emptycolumns(::CFITSio) = "COMPRESSED_DATA, GZIP_COMPRESSED_DATA, and UNCOMPRESSED_DATA are empty"
emptycolumns(::FITSv4) = "COMPRESSED_DATA and GZIP_COMPRESSED_DATA are empty"
unread(::CFITSio) = ""
unread(::FITSv4) = " The column UNCOMPRESSED_DATA of cfitsio is read with standard = :cfitsio."

#  The values of the tile of the row `row` of the table, in `pixels`, which is the part of the image of the tile: the compressed bytes of the row, decompressed by the algorithm, or the pixels that the
#  table has for the tiles that are not compressed by it, the pixels that are compressed by gzip (GZIP_COMPRESSED_DATA) and the pixels as they are (UNCOMPRESSED_DATA)
function readtile!(pixels::AbstractArray{T}, reader::TileReader, space::TileSpace, row::Integer) where T
    columns = reader.columns
    if hasvalues(columns.compressed, row, "COMPRESSED_DATA")
        values = resize!(space.values, length(pixels))
        unpack!(values, reader.compression, columns.compressed, row, space.workspace)
        reader.quantized || return store!(pixels, values, reader.offset, conversion(reader.compression, reader.standard, T))
        randoms = resize!(space.randoms, reader.dithered ? length(pixels) : 0)
        ditherrandoms!(randoms, row, reader.seed, reader.standard)
        blank = isnothing(columns.blank) ? reader.blank : tilenumber(columns.blank, row, "ZBLANK")
        scale, zero_ = Float64(tilenumber(columns.zscale, row, "ZSCALE")), Float64(tilenumber(columns.zzero, row, "ZZERO"))
        return dequantize!(pixels, values, scale, zero_, randoms, reader.second, blank, reader.standard)
    end
    gzipped, uncompressed = columns.gzipped, columns.uncompressed
    values = if !isnothing(gzipped) && hasvalues(gzipped, row, "GZIP_COMPRESSED_DATA")
        decode(Gzip{T}(), tilearray(gzipped, UInt8, row, "GZIP_COMPRESSED_DATA"))
    elseif !isnothing(uncompressed) && hasvalues(uncompressed, row, "UNCOMPRESSED_DATA")
        tilearray(uncompressed, Real, row, "UNCOMPRESSED_DATA")
    else
        throw(ArgumentError("The tile $row of the compressed image has no values: its row of $(emptycolumns(reader.standard)) (Sect. 10.1.3).$(unread(reader.standard))"))
    end
    checktile(length(values), row, pixels)
    store!(pixels, values)
end

#  The values of the tile of the row `row` of the column of the compressed tiles. The tiles that are not compressed (NOCOMPRESS) are the bytes of their values, or an array of them
#  (Sect. 10.1.3 has columns of bytes and of 16 and 32-bit integers)
unpack!(values::Vector, compression::CompressionType, column, row::Integer, workspace) =
    decode!(values, compression, tilearray(column, listtype(compression), row, "COMPRESSED_DATA"); space = workspace)
function unpack!(values::Vector{T}, compression::NoCompression{T}, column, row::Integer, workspace) where T
    array = column[row]
    array isa AbstractVector{T} && T != UInt8 || return decode!(values, compression, tilearray(column, UInt8, row, "COMPRESSED_DATA"); space = workspace)
    length(array) == length(values) || throw(ArgumentError("The tile $row of the compressed image has $(length(array)) values, but it has $(length(values)) pixels (Sect. 10.1)."))
    copyto!(values, array)
end

#  The type of the elements of the arrays of the compressed tiles, which are bytes, and the 16-bit integers of its list for PLIO (Sect. 10.4.3)
listtype(::CompressionType) = UInt8
listtype(::PLIO) = Int16

#  The value of the row `row` of a column, which has none if its TFORMn has no elements
entry(column, row::Integer, name::AbstractString) = row <= length(column) ? column[row] :
    throw(ArgumentError("The row $row of the column $name of the compressed image has no value (Sect. 10.1.3)."))

#  The array of the row `row` of a column of the table of the tiles, whose elements are of the type `T`, and the number of the row of a column of numbers
function tilearray(column, ::Type{T}, row::Integer, name::AbstractString) where T
    array = entry(column, row, name)
    array isa AbstractVector{<:T} || throw(ArgumentError("The row $row of the column $name of the compressed image must be an array of $T (Sect. 10.1.3), but it is a $(typeof(array))."))
    array
end
#  Whether the array of the row `row` of a column has values, which is an error if the column is not of arrays
hasvalues(column, row::Integer, name::AbstractString) = hascells(entry(column, row, name), row, name)
hascells(array::AbstractVector, row::Integer, name::AbstractString) = !isempty(array)
hascells(value, row::Integer, name::AbstractString) = throw(ArgumentError("The row $row of the column $name of the compressed image must " *
    "be an array (Sect. 10.1.3), but it is a $(typeof(value))."))
function tilenumber(column, row::Integer, name::AbstractString)
    value = entry(column, row, name)
    value isa Real || throw(ArgumentError("The row $row of the column $name of the compressed image must be a number (Sect. 10.2), but it is a $(typeof(value))."))
    value
end

#  The mask of the undefined pixels of the tile of the row `row`, which is a vector that is true for each of them, or nothing if the tile has none: the column NULL_PIXEL_MASK has the integers
#  of the mask (0 for a pixel that is defined, and 1 for one that is not) compressed by the algorithm of ZMASKCMP, in an array that is empty for a tile that has no undefined pixels (Sects. 10.1.3
#  and 10.2.2). The integers of the mask are the bytes of a gzip stream or of the tile as it is (of any size, which is the number of its bytes by the pixel), and are 8-bit integers of Rice
function tilemask(fields::ZImageField, column, row::Integer, npix::Integer)
    (isnothing(column) || row > length(column) || !hasvalues(column, row, "NULL_PIXEL_MASK")) && return nothing
    algorithm = fields.maskcompression
    isnothing(algorithm) && throw(ArgumentError("The tile $row of the compressed image has a null pixel mask, but ZMASKCMP, the algorithm that compressed it, is missing (Sect. 10.2.2)."))
    #  (the arrays are the 16-bit integers of a PLIO list, the bytes of the other algorithms, or the integers of the mask as they are)
    buffer = tilearray(column, algorithm == "PLIO_1" ? Int16 : algorithm == "NOCOMPRESS" ? Integer : UInt8, row, "NULL_PIXEL_MASK")
    mask = if algorithm == "PLIO_1"
        decode(PLIO(; npix), Vector{Int16}(buffer))
    elseif algorithm == "RICE_1"
        decode(Rice{Int8}(; blocksize = whole(fields, "BLOCKSIZE", 32), npix), Vector{UInt8}(buffer))
    elseif algorithm == "NOCOMPRESS"
        Vector{UInt8}(reinterpret(UInt8, vec(buffer)))
    else
        decode(Gzip{UInt8}(), Vector{UInt8}(buffer))
    end
    #  (an integer of more than one byte is undefined if any of its bytes is not 0, and the bytes of GZIP_2 are shuffled: all of the first bytes, then of the second, and so on)
    if eltype(mask) == UInt8 && length(mask) != npix && npix > 0 && length(mask) % npix == 0
        mask = algorithm == "GZIP_2" ? vec(any(!iszero, reshape(mask, npix, :); dims = 2)) : vec(any(!iszero, reshape(mask, :, npix); dims = 1))
    end
    length(mask) == npix || throw(ArgumentError("The tile $row of the compressed image has a null pixel mask of $(length(mask)) pixels, but it has $npix pixels (Sect. 10.2.2)."))
    mask .!= 0
end

#  The pixels of a tile of an integer image that are the ZBLANK of its row are undefined for cfitsio, and are given the value of the undefined pixels of the image (see `sentinel`)
mark!(pixels::AbstractArray, ::Standard, miss, column, row::Integer) = pixels
function mark!(pixels::AbstractArray{T}, ::CFITSio, miss::Integer, column, row::Integer) where T <: Integer
    zblank = tilenumber(column, row, "ZBLANK")
    replace!(value -> value == zblank ? miss % T : value, pixels)
end

#  The pixels of the tile of the row `row` that the null pixel mask says are undefined are BLANK for the integers, and NaN for the floating-point numbers (Sect. 10.2.2)
function masktile!(pixels::AbstractArray{T}, fields::ZImageField, column, row::Integer) where T
    mask = tilemask(fields, column, row, length(pixels))
    isnothing(mask) && return pixels
    if T <: AbstractFloat
        reshape(pixels, :)[mask] .= NaN
    elseif !isnothing(fields.image.miss)
        reshape(pixels, :)[mask] .= fields.image.miss % T
    else
        @warn "The compressed image has a null pixel mask, but its integers have no BLANK for the undefined pixels, which are the values that were read (Sect. 10.2.2)." maxlog = 1
    end
    pixels
end

#  The tiles of the table, which are numbered as the rows, in the order of the axes of the image, the first fastest, are put in the array of the image
function decompress(fields::ZImageField, table::NamedTuple, standard::Standard)
    check(fields, standard)
    shape, tile = fields.shape, fields.tile
    N = length(shape)
    type = fields.image.type
    ntiles = prod(d -> big(cld(shape[d], tile[d])), 1:N)
    columns = TileColumns(table, standard)
    isnothing(columns.compressed) && throw(ArgumentError("The table of the compressed image has no column COMPRESSED_DATA (Sect. 10.1.3)."))
    length(columns.compressed) >= ntiles || throw(ArgumentError("The compressed image has $ntiles tiles, but its table has $(length(columns.compressed)) rows (Sect. 10.1)."))
    verifymemory(sizeof(type) * prod(big, shape))
    image = Array{type, N}(undef, shape...)
    scaled = type <: AbstractFloat && !unquantized(standard, fields.quantization)
    #  (the values that are quantized have both, without which the integers would be read as floating-point numbers)
    scaled && isnothing(columns.zscale) != isnothing(columns.zzero) && throw(ArgumentError("The table of the compressed image has one of the columns ZSCALE and ZZERO, but the values that are quantized have both (Sects. 10.1.3 and 10.2)."))
    quantized = scaled && !isnothing(columns.zscale)
    #  (the number of pixels of the compression is that of a whole tile, and the tiles at the edges of the image are smaller)
    compression = tilecompression(fields, max(prod(tile), 1), quantized ? Int32 : type, standard)
    reader = TileReader(columns, compression, quantized, pliooffset(standard, fields), fields.quantization != "NO_DITHER", fields.quantization == "SUBTRACTIVE_DITHER_2",
        fields.dither, fields.blank, standard)
    decompress!(image, fields, reader, tile)
end

#  The tiles are decompressed on the threads, each task with its own arrays, and each is put in its own part of the image
function decompress!(image::Array{T, N}, fields::ZImageField, reader::TileReader, tile::Tuple) where {T, N}
    extent = ntuple(d -> Int(tile[d]), Val(N))
    indices = CartesianIndices(ntuple(d -> cld(size(image, d), extent[d]), Val(N)))
    Threads.@threads for rows in taskranges(length(indices))
        space = TileSpace(reader.compression, reader.standard)
        try
            for row in rows
                index = indices[row]
                ranges = ntuple(d -> (index[d] - 1) * extent[d] + 1:min(index[d] * extent[d], size(image, d)), Val(N))
                pixels = view(image, ranges...)
                readtile!(pixels, reader, space, row)
                isnothing(reader.columns.blank) || mark!(pixels, reader.standard, fields.image.miss, reader.columns.blank, row)
                isnothing(reader.columns.masks) || masktile!(pixels, fields, reader.columns.masks, row)
            end
        finally
            close(space)
        end
    end
    image
end

function Base.read(io::IO, ::Type{ZImage}, format::DataFormat, fields::ZImageField; scale::Bool = true, standard::Symbol = STANDARD, kwds...)
    #  (an image of no axes has no data, as an image of NAXIS = 0, Sect. 7.1.1)
    isempty(fields.shape) && return missing
    #  (the arrays of the compressed bytes are views of the heap, which is read once)
    table = readviews(field -> uppercase(field.name) in ZBYTECOLUMNS && viewable(field), io, format, fields.table)
    fields = adopt(Standard(standard), fields)
    data = decompress(fields, table, Standard(standard))
    #  The undefined values are the ones equal to BLANK, and the values are those of the BSCALE and BZERO, as for an image
    data = setmissing(data, fields.image.miss)
    scale || return data
    values = physical(data, fields.image.type, fields.image.scale, fields.image.zero)
    physicalfloat(fields.image) ? ScaledArray(values, fields.image.scale, fields.image.zero) : values
end


####    The HDU that is made from an image, and its write

#  The keywords of the table are made when it is written (the structure of the table is that of the tiles that are made then), so the cards of an HDU that is made from an image have those of
#  the table of its tiles with no values, which are its structure
function createcards!(::Type{ZImage}, format::DataFormat, fields::ZImageField, cards::Cards; standard::Union{Symbol, Nothing} = nothing, kwds...)
    verify!(Standard(ZImage, cards, standard), ZImage, cards, fields)
    offsetcards!(cards, fields.image)
end
scalecards!(::Type{ZImage}, cards::Cards, data::ScaledArray) = scalecards!(Image, cards, data)
Base.write(io::IO, ::Type{ZImage}, data::Missing, format::DataFormat, fields::ZImageField; kwds...) = nothing
#  The data of an HDU that is made from its cards are the image of zeros, which an image of no axes does not have
createdata(::Type{ZImage}, format::DataFormat, fields::ZImageField; kwds...) = isempty(fields.shape) ? missing : zeros(fields.image.type, fields.shape...)

#  The keywords of the header of the table that are made when the HDU is written (the structure of the table, which the tiles that are made then give), and the keywords of the compression
#  that are made when the HDU is made (the keywords of the image and of the compression, and the keywords that the options of the compression make)
const ZTABLEKEYS = r"^(XTENSION|BITPIX|NAXIS\d*|PCOUNT|GCOUNT|TFIELDS|THEAP|T(FORM|TYPE|DIM|UNIT|DISP|SCAL|ZERO|NULL)\d+)$"
#  The keywords of the structure of an image that is compressed, and the Z keywords that keep their values and comments (Sect. 10.1.1)
const ZORIGINAL = Dict("SIMPLE" => "ZSIMPLE", "EXTEND" => "ZEXTEND", "BLOCKED" => "ZBLOCKED", "XTENSION" => "ZTENSION", "PCOUNT" => "ZPCOUNT", "GCOUNT" => "ZGCOUNT",
    "CHECKSUM" => "ZHECKSUM", "DATASUM" => "ZDATASUM")
#  The keywords of the type and of the shape of an image, whose comments are kept, and the Z keywords that keep them
const SHAPEKEYS = r"^(BITPIX|NAXIS\d*)$"
const ZSHAPEKEYS = r"^Z(BITPIX|NAXIS\d*)$"
const ZCOMPRESSIONKEYS = r"^(ZIMAGE|ZBITPIX|ZNAXIS\d*|ZTILE\d+|ZCMPTYPE|ZNAME\d+|ZVAL\d+|ZQUANTIZ|ZDITHER0|ZMASKCMP|FZQVALUE)$"

riceinteger(::Rice{T}) where T = T

#  The name of the algorithm and the parameters of a compression type, which are the keywords ZCMPTYPE and ZNAMEi and ZVALi of the header (Table 36 of the standard)
compressionkeys(rice::Rice{T}) where T = ("RICE_1", Pair{String, Any}["BLOCKSIZE" => rice.blocksize, "BYTEPIX" => sizeof(T)])
compressionkeys(gzip::Gzip) = (gzip.shuffle ? "GZIP_2" : "GZIP_1", Pair{String, Any}[])
compressionkeys(::PLIO) = ("PLIO_1", Pair{String, Any}[])
#  H-compress is lossy if it has a scale or a divisor
lossy(hcompress::HCompress) = hcompress.scale > 0 || hcompress.divisor > 0
compressionkeys(hcompress::HCompress) = ("HCOMPRESS_1", Pair{String, Any}["SCALE" => hcompress.divisor > 0 ? -Float64(hcompress.divisor) : parse(Float64, string(hcompress.scale)), "SMOOTH" => Int(hcompress.smooth)])
compressionkeys(::NoCompression) = ("NOCOMPRESS", Pair{String, Any}[])

#  The same for a standard. SMOOTH is not a keyword of Table 39, so `:fitsv4` does not have it
compressionkeys(compression::CompressionType, ::Standard) = compressionkeys(compression)
function compressionkeys(hcompress::HCompress, ::FITSv4)
    algorithm, parameters = compressionkeys(hcompress)
    (algorithm, filter(parameter -> parameter.first != "SMOOTH", parameters))
end

#  The parameters that the standard does not have: Table 37 has blocks of 16 or 32 pixels for Rice, and Table 39 a SCALE of 0.0 or larger for H-compress, which has no divisor and no
#  smoothing. cfitsio reads blocks of any size, writes a divisor as a negative SCALE, and has SMOOTH
checkparameters(::Standard, ::Union{CompressionType, Nothing}) = nothing
function checkparameters(::FITSv4, rice::Rice)
    rice.blocksize in RICEBLOCKSIZES || throw(ArgumentError("The block size of the Rice compression is $(join(RICEBLOCKSIZES, " or ")) pixels (Table 37), but it is $(rice.blocksize). Use standard = :cfitsio, which has any size."))
end
function checkparameters(::FITSv4, hcompress::HCompress)
    hcompress.divisor == 0 || throw(ArgumentError("The SCALE of the H-compress compression is 0.0 or larger (Table 39), so it has no divisor, but it is $(hcompress.divisor). Use a scale, or standard = :cfitsio."))
    hcompress.smooth && throw(ArgumentError("Table 39 has no SMOOTH for the H-compress compression, which cfitsio has. Use smooth = false, or standard = :cfitsio."))
end

#  The compression of an image if none is given: RICE_1, whose integers are of the size of the pixels (BYTEPIX is the number of bytes of an original pixel, Table 37), or of the 32 bits of the
#  quantized values
defaultcompression(::Type{T}) where T <: Integer = Rice{signed(T)}(; npix = 1)
defaultcompression(::Type) = Rice{Int32}(; npix = 1)
#  cfitsio has no Rice of 64-bit integers, so they are compressed by GZIP_2 for it
defaultcompression(::Standard, ::Type{T}) where T = defaultcompression(T)
defaultcompression(::CFITSio, ::Type{Int64}) = Gzip{Int64}(; shuffle = true)

#  The columns of the table of the tiles of an image of `shape` that has `rows` tiles, with no values, which have the structure of the table of the keywords of an HDU that is made
function tilecolumns(compressed, rows::Integer, quantized::Bool)
    #  (the cells are one empty array, since only the cards of the table are used)
    columns = Pair{Symbol, Any}[:COMPRESSED_DATA => fill(similar(compressed, 0), rows)]
    quantized && push!(columns, :ZSCALE => zeros(rows), :ZZERO => zeros(rows))
    (; columns...)
end

#  The tile of an image that H-compress has if it is not given, which is cfitsio's: the rows of the first axis, all of them if the image has 30 or fewer, and 16 (or another number of 14 to 30, if the last tile
#  would have fewer than 4 rows) otherwise, and one pixel of the other axes. The two dimensions of H-compress are not row by row, which compresses poorly
function hcompresstile(shape::Tuple)
    length(shape) < 2 && return (max(shape[1], 1),)
    rows = max(shape[2], 1)
    heights = (16, 24, 20, 30, 28, 26, 22, 18, 14)
    height = rows <= 30 ? rows : get(heights, something(findfirst(h -> rows % h == 0 || rows % h > 3, heights), 0), 17)
    (max(shape[1], 1), height, ntuple(_ -> 1, length(shape) - 2)...)
end

#  The tile of H-compress is the two dimensions of the first two axes of the image (Sect. 10.4.4), whose sizes the standard does not limit. cfitsio has tiles of HCOMPRESSLEAST pixels or more
#  on each (it refuses a smaller tile, and cannot read the tile of one pixel that is the last of a row or a column), so the last tile of an axis has as many or more, or the size of the tiles
#  is a little more, as cfitsio makes it, which the message of the error says
const HCOMPRESSLEAST = 4
function checkhcompresstile(standard::Standard, shape::Tuple, tile::Tuple)
    length(shape) >= 2 || throw(ArgumentError("The H-compress compression is of images of two dimensions, but the image has the size $shape."))
    checktilesize(standard, shape, tile)
end

#  Whether the last tile of an axis of `n` pixels in tiles of `size` has too few pixels for cfitsio
isshort(n::Integer, size::Integer) = 0 < n % size < HCOMPRESSLEAST

istilesize(::CFITSio, shape::Tuple, tile::Tuple) = length(shape) >= 2 && all(d -> tile[d] >= HCOMPRESSLEAST && !isshort(shape[d], tile[d]), 1:2)

istilesize(::FITSv4, shape::Tuple, tile::Tuple) = true

checktilesize(::FITSv4, shape::Tuple, tile::Tuple) = nothing
function checktilesize(::CFITSio, shape::Tuple, tile::Tuple)
    hint = "Use standard = :fitsv4, which has any size."
    all(>=(HCOMPRESSLEAST), tile[1:2]) || throw(ArgumentError("The H-compress compression is of tiles of two dimensions of $HCOMPRESSLEAST pixels or more, as cfitsio has it, but the tile has the size $(tile[1:2]) for the image of size $shape. $hint"))
    for d in 1:2
        isshort(shape[d], tile[d]) || continue
        remainder = shape[d] % tile[d]
        grown = tile[d] + cld(remainder, shape[d] ÷ tile[d])
        advice = isshort(shape[d], grown) ? "use another size" : "use the size $grown, as cfitsio does"
        throw(ArgumentError("The last tile of the axis $d of the H-compress image has $remainder pixels, but a tile has $HCOMPRESSLEAST pixels or more at least (as cfitsio has it): the image has $(shape[d]) pixels and the tile $(tile[d]); $advice. $hint"))
    end
end

#  The tiles of an HDU that is made with H-compress are those that the standard of the write has
checktiles(::Standard, ::Union{CompressionType, Nothing}, shape::Tuple, tile::Tuple) = nothing
checktiles(standard::Standard, ::HCompress, shape::Tuple, tile::Tuple) = checkhcompresstile(standard, shape, tile)

#  The level of gzip is not a keyword of the header, so the HDU keeps the compression that it is made with
retain(::Type{ZImage}; compression = nothing, kwds...) = compression

buffered(::Type{ZImage}) = true
places(::Type{ZImage}) = TABLEPLACES
tabless(::Type{ZImage}) = (TABLETABS..., "ZBITPIX", "ZNAXIS", "ZNAXISn", "ZVALn")
crashing(::Type{ZImage}) = CRASHTABS
capitalized(::Type{ZImage}) = ("TFORM",)
untabbed(::Type{ZImage}) = ("TFORMn", "ZCMPTYPE", "ZQUANTIZ")
lowered(::Type{ZImage}) = ("ZIMAGE",)
misled(::Type{ZImage}) = ("ZDITHERn",)
deceived(::Type{ZImage}) = ("ZIMAGE",)
arrayed(::Type{ZImage}) = false

function needed(::Type{ZImage}, mankeys::AbstractDict, reskeys::AbstractDict)
    algorithm = uppercase(strip(string(get(() -> get(reskeys, "ZCMPTYPE", ""), mankeys, "ZCMPTYPE"))))
    get(ZALIASES, algorithm, algorithm) in ZVALUED ? ("ZVAL1",) : ()
end

#  cfitsio finds the columns of a compressed image by the TTYPEn that are in upper case: without those of the compressed data and of the zeros it cannot
#  decompress the image, and without that of the scales it reads other values
const NEEDEDCOLUMNS = ("COMPRESSED_DATA", "GZIP_COMPRESSED_DATA", "ZZERO")
const SCALECOLUMNS = ("ZSCALE",)

function verifynames(::Type{ZImage}, cards::Cards)
    for card in cards
        indexed(card.key) == "TTYPEn" && (!inplace(card, card.key) || led(card)) || continue
        name = uppercase(strip(string(card.value)))
        name in NEEDEDCOLUMNS && refuse("whose keyword $(card.key), of the column $name, is in lower case or has a tab before its value")
        name in SCALECOLUMNS && @warn "The keyword $(card.key), of the column $name, is in lower case or has a tab before its value, " *
            "so CFITSIO reads other values. It is read as it is."
    end
end

verifywidth(::Type{ZImage}, mankeys::AbstractDict, reskeys::AbstractDict) = verifywidth(Bintable, mankeys, reskeys)
#  Its PCOUNT is that of a binary table
infer!(::Type{ZImage}, mankeys::AbstractDict, reskeys::AbstractDict, io::IO) = infer!(Bintable, mankeys, reskeys, io)
recount!(::Type{ZImage}, cards::Cards, mankeys::AbstractDict, reskeys::AbstractDict, data) = recount!(Bintable, cards, mankeys, reskeys, data)
complete!(::Type{ZImage}, cards::Cards, mankeys::AbstractDict, format::DataFormat) = complete!(Bintable, cards, mankeys, format)
recounted(::Type{ZImage}, cards::Cards, format::DataFormat) = recounted(Bintable, cards, format)
#  (the sums of the image that was read are not those of the data that were changed)
outdate(::Type{ZImage}, cards::Cards) = unsum(cards)
level(gzip::Gzip) = gzip.level
level(::Union{CompressionType, Nothing}) = GZIPLEVEL

#  The quantization level of floating-point values if none is given, which is none for the tiles that are not compressed, whose values are those of the image
quantizelevel(::Union{CompressionType, Nothing}) = ZQUANTIZELEVEL
quantizelevel(::NoCompression) = nothing

#  The cards of the HDU that is made from an image: the cards that are given, except the keywords that the image and its compression give, and the structure of the table of the tiles, then those of the
#  image and the compression (`compression` is the type of compression of the tiles, `tile` their size, `quantize` the quantization of floating-point values in units of their noise, or a negative scale (the absolute value is the step), which is not
#  done if nothing or 0, `dither` is the dither of the quantization, 0 for none, 1 and 2 for the subtractive dithers, and `seed` is the seed of the dither, which is the keyword ZDITHER0 and is from the values of the image if it is nothing, and `mask`
#  is the algorithm of the masks of the undefined pixels of a lossy compression (H-compress with a scale), which is ZMASKCMP, or nothing for no masks, and `standard` is `:cfitsio` or `:fitsv4`)
function keywordcards!(::Type{ZImage}, cards::Cards, data::AbstractArray; compression::Union{CompressionType, Nothing} = nothing, tile = nothing,
    quantize::Union{Real, Nothing, Missing} = missing, dither::Union{Integer, Nothing} = nothing, seed::Union{Integer, Nothing} = nothing,
    mask::Union{AbstractString, Nothing, Missing} = missing, standard::Union{Symbol, Nothing} = nothing, kwds...)

    followed = Standard(ZImage, cards, standard)
    stored = data isa ScaledArray ? data.parent : data
    #  (the cards of an image that is compressed again have the BITPIX of the image in ZBITPIX)
    type = data isa ScaledArray ? storedtype(nonmissingtype(eltype(stored))) :
        storedtype(stored, wholenumber(get(cards, haskey(cards, "ZIMAGE") ? "ZBITPIX" : "BITPIX", nothing)), get(cards, "BSCALE", 1), get(cards, "BZERO", 0))
    shape = size(stored)
    N = length(shape)
    N >= 1 || throw(ArgumentError("The image of a compressed image has at least one axis, but the array has none (Sect. 10.1.1)."))
    haskey(TYPE2BITS, type) || throw(ArgumentError("The array has the type $(eltype(stored)), whose stored values are of the type $type, which is not one of the types of an image (Table 8)."))
    #  The settings that are not given are those of the cards of a compressed image, if they can compress this one
    floating = type <: AbstractFloat
    if ismissing(quantize)
        level = headerquantize(cards)
        lossless = isnothing(compression) ? headeralgorithm(followed, cards) in ZLOSSLESSFLOATS : compression isa Union{Gzip, NoCompression}
        quantize = !floating || ismissing(level) || iszero(level) && !lossless ? quantizelevel(compression) : level
        !ismissing(level) && !iszero(level) && isnothing(dither) && (dither = headerdither(cards))
    end
    if isnothing(compression)
        headed = isnothing(tile) ? headertile(cards, shape) : tile
        compression = headercompression(followed, cards, type, nonmissingtype(eltype(data)), floating && !isnothing(quantize) && !iszero(quantize), shape, headed)
        isnothing(compression) || (tile = headed)
    end
    compression = isnothing(compression) ? defaultcompression(followed, type) : compression
    checkparameters(followed, compression)
    isnothing(dither) && (dither = 1)
    isnothing(seed) && (seed = headerseed(cards))
    ismissing(mask) && (mask = headermask(cards))
    #  The size of the tiles is the first axis whole, and one of the others if it is not given (Sect. 10.1.1), but the tiles of H-compress are of rows, as cfitsio makes them
    tile = isnothing(tile) ? (compression isa HCompress ? hcompresstile(shape) : (max(shape[1], 1), ntuple(_ -> 1, N - 1)...)) : tile
    length(tile) <= N || throw(ArgumentError("The tile has $(length(tile)) axes, but the image has $N."))
    tile = ntuple(d -> d <= length(tile) ? Int(tile[d]) : 1, N)
    all(>=(1), tile) || throw(ArgumentError("The tile has axes of 1 or more pixels, but its size is $tile."))
    tile = min.(tile, max.(shape, 1))
    isnothing(quantize) || isfinite(quantize) || throw(ArgumentError("The quantization is a number of the units of the noise, a negative number of the units of the values, or 0 or nothing for none, but it is $quantize."))
    #  A level of 0 is no quantization, as `fits_set_quantize_level` of cfitsio has it
    quantize = isnothing(quantize) || iszero(Float32(quantize)) ? nothing : quantize
    quantized = floating && !isnothing(quantize)
    dither in 0:2 || throw(ArgumentError("The dither is 0 for none, 1 for the first subtractive dither, or 2 for the second, but it is $dither (Sect. 10.2.1)."))
    isnothing(seed) || seed in 1:ZRANDOMLENGTH || throw(ArgumentError("The seed of the dither is from 1 to $ZRANDOMLENGTH, but it is $seed (Sect. 10.2.1)."))
    zcmptype, parameters = compressionkeys(compression, followed)
    #  The tiles are compressed as integers of the size of the type of the image, or of 32 bits if they are quantized
    if compression isa Rice
        size_ = sizeof(riceinteger(compression))
        size_ <= ricelimit(followed) || throw(ArgumentError("cfitsio compresses the 8, 16, or 32-bit integers by Rice (BYTEPIX is 1, 2, or 4), but the compression is of $(8 * size_)-bit integers. Use GZIP, or standard = :fitsv4, which has BYTEPIX = 8 (Sect. 10.4.1)."))
        need = quantized ? 4 : sizeof(type)
        size_ >= need || throw(ArgumentError("The Rice compression is of $(8 * size_)-bit integers, but the $(quantized ? "quantized values" : "values of the type $type") need $(8 * need) bits."))
    elseif compression isa PLIO
        floating && throw(ArgumentError("The PLIO compression is of integer images, but the image has the type $type."))
    elseif compression isa HCompress
        #  the tiles are the images of two dimensions (Sect. 10.4.4): the first two axes of the tiles are the axes of the image, and the others have one pixel
        all(==(1), tile[3:end]) || throw(ArgumentError("The H-compress compression is of images of two dimensions, but the tile has the size $tile, whose axes after the second have more than one pixel."))
        checkhcompresstile(followed, shape, tile)
        !floating || quantized || throw(ArgumentError("The H-compress compression is of integers, but the floating-point values are not quantized."))
        sizeof(type) <= 4 || quantized || throw(ArgumentError("The H-compress compression is of integers of 32 bits or less, but the image has the type $type."))
        quantized && dither == 2 && !keepszeros(followed, compression) && throw(ArgumentError("The H-compress compression does not keep the pixels of 0.0 of the second dither if it is lossy, and cfitsio does not allow it at all: use dither = 1, or 0, or standard = :fitsv4 and a scale of 0."))
    end
    if floating && !quantized && !(compression isa Union{Gzip, NoCompression})
        throw(ArgumentError("The floating-point values that are not quantized (quantize = nothing) are compressed without loss by GZIP or not compressed, but not by $zcmptype."))
    end
    rows = prod(cld.(shape, tile))
    table = HDU(Bintable, tilecolumns(compression isa PLIO ? Int16[] : UInt8[], rows, quantized); variable = (; COMPRESSED_DATA = "P"))
    required = Pair{String, Any}[card.key => card.value for card in getfield(table, :cards)]
    push!(required, "ZIMAGE" => true, "ZBITPIX" => TYPE2BITS[type], "ZNAXIS" => N)
    for d in 1:N push!(required, "ZNAXIS$d" => shape[d]) end
    for d in 1:N push!(required, "ZTILE$d" => tile[d]) end
    push!(required, "ZCMPTYPE" => zcmptype)
    for (k, (name, value)) in enumerate(parameters) push!(required, "ZNAME$k" => name, "ZVAL$k" => value) end
    if quantized
        push!(required, "ZQUANTIZ" => ("NO_DITHER", "SUBTRACTIVE_DITHER_1", "SUBTRACTIVE_DITHER_2")[dither + 1])
        dither > 0 && push!(required, "ZDITHER0" => isnothing(seed) ? ditherseed(stored) : Int(seed))
        push!(required, "FZQVALUE" => quantize)
    end
    #  The undefined pixels of a lossy compression are in masks (Sect. 10.2.2), whose keyword is dropped when the HDU is written if the image has no undefined pixels
    isnothing(mask) || uppercase(mask) in ZMASKWRITTEN || throw(ArgumentError("The compression of the masks of the undefined pixels is $(join(ZMASKWRITTEN, ", ", " or ")), or nothing for no masks, but it is $(repr(mask))."))
    isnothing(mask) || !(compression isa HCompress && lossy(compression)) || push!(required, "ZMASKCMP" => uppercase(mask))
    #  The cards of an image that is not compressed (the header of a primary array or of an IMAGE extension) have the keywords of its structure, which are kept as the Z keywords (Sect. 10.1.1), with
    #  their values and comments, and are not in the header of the table. The cards of a compressed image (ZIMAGE) have them as the Z keywords already.
    moved = Card{<:Any}[]
    if !haskey(cards, "ZIMAGE")
        names = String[]
        haskey(cards, "SIMPLE") && append!(names, ("SIMPLE", "EXTEND", "BLOCKED"))
        haskey(cards, "XTENSION") && append!(names, ("XTENSION", "PCOUNT", "GCOUNT"))
        append!(names, ("CHECKSUM", "DATASUM"))
        moved = Card{<:Any}[Card(ZORIGINAL[card.key], card.value, card.comment) for card in cards if card.key in names]
        cards = Card{<:Any}[card for card in cards if !(card.key in names)]
    end
    #  (the comments of BITPIX, NAXIS, and NAXISn of an image are those of ZBITPIX, ZNAXIS, and ZNAXISn, which the cards of a compressed image have, Sect. 10.1.1)
    comments = Dict{String, String}()
    for card in cards
        if haskey(cards, "ZIMAGE")
            occursin(ZSHAPEKEYS, card.key) && (comments[card.key] = card.comment)
        elseif occursin(SHAPEKEYS, card.key)
            comments["Z" * card.key] = card.comment
        end
    end
    kards = Card{<:Any}[card for card in cards if !occursin(ZTABLEKEYS, card.key) && !occursin(ZCOMPRESSIONKEYS, card.key)]
    front = Card{<:Any}[haskey(comments, key) ? Card(key, value, comments[key]) : Card(key, value) for (key, value) in required]
    #  (the keywords of the original come after ZIMAGE, as cfitsio has them)
    index = findfirst(card -> card.key == "ZIMAGE", front)
    splice!(front, index + 1:index, moved)
    pushfirst!(kards, front...)
    record!(kards, followed)
end

####    The settings of the cards of a compressed image

#  The algorithms that compress floating-point values that are not quantized
const ZLOSSLESSFLOATS = ("GZIP_1", "GZIP_2", "NOCOMPRESS")

compressedcards(cards::Cards) = haskey(cards, "ZIMAGE") && haskey(cards, "ZCMPTYPE")

headerword(cards::Cards, key::AbstractString, default::AbstractString) = uppercase(strip(string(get(cards, key, default))))

headeralgorithm(standard::Standard, cards::Cards) = compressedcards(cards) ? canonical(standard, headerword(cards, "ZCMPTYPE", "")) : nothing

#  The level of the quantization of a floating-point image, 0 if its values are not quantized, or missing if the cards do not say
function headerquantize(cards::Cards)
    compressedcards(cards) && haskey(cards, "TTYPE1") && wholenumber(cards, "ZBITPIX", 0) < 0 || return missing
    scaled = any(card -> occursin(r"^TTYPE\d+$", card.key) && uppercase(strip(string(card.value))) == "ZSCALE", cards)
    scaled && headerword(cards, "ZQUANTIZ", first(ZIMAGEQUANTIZATIONS)) != ZUNQUANTIZED || return 0
    level = get(cards, "FZQVALUE", 0)
    level isa Real && !iszero(level) ? level : ZQUANTIZELEVEL
end

function headerdither(cards::Cards)
    k = findfirst(==(headerword(cards, "ZQUANTIZ", first(ZIMAGEQUANTIZATIONS))), ZIMAGEQUANTIZATIONS)
    isnothing(k) ? nothing : k - 1
end

function headerseed(cards::Cards)
    seed = compressedcards(cards) ? wholenumber(get(cards, "ZDITHER0", nothing)) : nothing
    !isnothing(seed) && seed in 1:ZRANDOMLENGTH ? seed : nothing
end

function headermask(cards::Cards)
    mask = compressedcards(cards) ? headerword(cards, "ZMASKCMP", "") : ""
    mask in ZMASKWRITTEN ? mask : first(ZMASKWRITTEN)
end

#  The tiles of the cards, which are those of an image of the same size
function headertile(cards::Cards, shape::Tuple)
    compressedcards(cards) && wholenumber(cards, "ZNAXIS", 0) == length(shape) || return nothing
    all(d -> wholenumber(cards, "ZNAXIS$d", -1) == shape[d], eachindex(shape)) || return nothing
    tile = ntuple(d -> wholenumber(cards, "ZTILE$d", d == 1 ? max(shape[1], 1) : 1), length(shape))
    all(>(0), tile) ? tile : nothing
end

#  The compression of the cards of a compressed image, or nothing if it cannot compress an image of the type `type` with the standard
function headercompression(standard::Standard, cards::Cards, type::Type, values::Type, quantized::Bool, shape::Tuple, tile)
    algorithm = headeralgorithm(standard, cards)
    isnothing(algorithm) && return nothing
    parameters = Dict{String, Any}()
    names = placednames(algorithm)
    for k in 1:ZPARAMETERS
        named = haskey(cards, "ZNAME$k") && !ismissing(cards["ZNAME$k"])
        named || (k <= length(names) && haskey(cards, "ZVAL$k")) || (k < length(names) ? continue : break)
        parameters[named ? headerword(cards, "ZNAME$k", "") : names[k]] = numeric(get(cards, "ZVAL$k", nothing))
    end
    parameter(key, default) = (value = get(parameters, key, default); value isa Real ? value : default)
    integer = quantized ? Int32 : type
    if algorithm == "RICE_1"
        bytepix, blocksize = parameter("BYTEPIX", 4), parameter("BLOCKSIZE", 32)
        integer <: Integer && wholenumber(cards, "ZBITPIX", 0) == TYPE2BITS[type] && bytepix in map(sizeof, RICETYPES) &&
            sizeof(integer) <= bytepix <= ricelimit(standard) || return nothing
        Rice{integertype(Int(bytepix))}(; blocksize = isblocksize(standard, blocksize) ? Int(blocksize) : last(RICEBLOCKSIZES), npix = 1)
    elseif algorithm in ("GZIP_1", "GZIP_2")
        Gzip{integer}(; shuffle = algorithm == "GZIP_2")
    elseif algorithm == "PLIO_1"
        #  (the unsigned integers of 32 and 64 bits are stored with an offset, so they have negative integers, which PLIO does not have)
        type <: Integer && !(values <: Union{UInt32, UInt64}) ? PLIO(; npix = 1) : nothing
    elseif algorithm == "HCOMPRESS_1"
        integer <: Integer && sizeof(integer) <= sizeof(Int32) && length(shape) >= 2 &&
            istilesize(standard, shape, isnothing(tile) ? hcompresstile(shape) : tile) || return nothing
        scale = parameter("SCALE", 0)
        headerhcompress(standard, max(scale, 0), trunc(Int, min(max(-scale, 0) + 0.5, typemax(Int32))), parameter("SMOOTH", 0) != 0)
    elseif algorithm == "NOCOMPRESS"
        NoCompression{integer}()
    end
end

headerhcompress(::CFITSio, scale::Real, divisor::Integer, smooth::Bool) = HCompress(; scale, divisor, smooth)
headerhcompress(::FITSv4, scale::Real, divisor::Integer, smooth::Bool) = divisor > 0 ? HCompress() : HCompress(; scale)

#  The most bytes of the integers of Rice: BYTEPIX is 1, 2, 4, or 8 (Table 37), and cfitsio has no 8
ricelimit(::CFITSio) = sizeof(Int32)
ricelimit(::FITSv4) = sizeof(Int64)

#  cfitsio does not allow the second dither with H-compress, and the standard keeps its pixels of 0.0 where the compression is without loss
keepszeros(::CFITSio, ::HCompress) = false
keepszeros(::FITSv4, hcompress::HCompress) = !lossy(hcompress)

#  The seed of the dither of an image, if none is given: it is from the bytes of its values, so that an image is written the same each time, and different images have different dithers
#  (Sect. 10.2.1 asks for a seed that is more or less random, so that images that are subtracted or added do not have the same dither)
ditherseed(image::AbstractArray) = Int(sum(bytesum, skipmissing(image); init = zero(UInt)) % ZRANDOMLENGTH) + 1
bytesum(value::AbstractFloat) = sum(reinterpret(NTuple{sizeof(value), UInt8}, value))

#  The integers of a quantized tile that are reserved: that of an undefined pixel (NaN), which is ZBLANK, and that of a pixel of 0.0 of the second dither. The standard recommends the least 32-bit
#  integer for the first (Sect. 10.1.3) and says that the second is -2147483647 (Sect. 10.2.1), which cfitsio writes for the first, and -2147483646 for the second. RESERVEDVALUES is the number of
#  the integers that cfitsio keeps from NULLVALUE for the reserved values
const NULLVALUE = -2147483647
const ZEROVALUE = -2147483646
const RESERVEDVALUES = 10
nullvalue(::CFITSio) = NULLVALUE
nullvalue(::FITSv4) = Int(typemin(Int32))
zerovalue(::CFITSio) = ZEROVALUE
zerovalue(::FITSv4) = NULLVALUE

#  Whether the integer of a tile of the second dither is a pixel of 0.0. cfitsio reads that of the standard as 0.0 too
iszeropixel(::CFITSio, integer::Integer) = integer == ZEROVALUE || integer == NULLVALUE
iszeropixel(standard::FITSv4, integer::Integer) = integer == zerovalue(standard)

#  The arrays that a tile is quantized with: those of its noise, the random numbers of its dither, and its integers
struct QuantizeSpace{T}
    noise::NoiseSpace{T}
    randoms::Vector{Float64}
    ints::Vector{Int32}
end
QuantizeSpace{T}() where T = QuantizeSpace(NoiseSpace{T}(), Float64[], Int32[])

#  The noise of the pixels `values` of a tile whose rows have `nx` pixels, as FnNoise5_float and FnNoise5_double of cfitsio (R. White; Stoehr et al., 2007) estimate it: for each row of the pixels that
#  are not NaN, the median of the absolute values of the differences `v5 - v7` (2nd order), `2 v5 - v3 - v7` (3rd), and `6 v5 - 4 v3 - 4 v7 + v1 + v9` (5th) of the pixels, which are not those of a constant
#  region, and then the median of the rows, times 1.0483579, 0.6052697, and 0.1772048. The arithmetic is that of the type of the pixels, and the medians are those of the C code, which takes that of
#  the 2nd order differences from as many differences as those of the other orders, so that its unset values count (see `hnoise`). A tile of rows of fewer than 9 pixels is one row, and the noises
#  are 0 if there are too few pixels. The result is the 2nd, 3rd, and 5th order noises.
function floatnoise(values::AbstractVector{T}, nx::Integer, space::NoiseSpace{T} = NoiseSpace{T}()) where T <: AbstractFloat
    npix = length(values)
    ny = npix ÷ nx
    if nx < 9
        nx, ny = npix, 1
    end
    nx < 9 && return (0.0, 0.0, 0.0)
    resize!(space, nx)
    differences2, differences3, differences5, row = space.differences2, space.differences3, space.differences5, space.row
    for j in 1:ny
        m = 0
        for i in 1:nx
            v = values[(j - 1) * nx + i]
            isnan(v) && continue
            row[m += 1] = v
        end
        m < 9 && continue
        nvals = nvals2 = 0
        for k in 9:m
            v1, v3, v4, v5, v6, v7, v9 = row[k - 8], row[k - 6], row[k - 5], row[k - 4], row[k - 3], row[k - 2], row[k]
            if !(v5 == v6 && v6 == v7)
                differences2[nvals2 += 1] = abs(v5 - v7)
            end
            if !(v3 == v4 && v4 == v5 && v5 == v6 && v6 == v7)
                nvals += 1
                differences3[nvals] = abs(2v5 - v3 - v7)
                differences5[nvals] = abs(fma(T(6), v5, -4v3) - 4v7 + v1 + v9)
            end
        end
        nvals == 0 && continue
        push!(space, nvals, nvals2)
    end
    1.0483579 * rowsmedian!(space.medians2), 0.6052697 * rowsmedian!(space.medians3), 0.1772048 * rowsmedian!(space.medians5)
end

#  The scale of the quantization of a tile of values (`defined` if some are not NaN) for a level: the absolute value of a negative level, or the least noise of the tile over a positive level, as cfitsio has it
#  (the 3rd order noise, unless the 2nd or the 5th order one is smaller and not 0, and 1 if no value is defined)
function quantizescale(values::AbstractVector{<:AbstractFloat}, nx::Integer, level::Real, defined::Bool, space::NoiseSpace)
    level < 0 && return -level
    defined || return 1 / level
    noise2, noise3, noise5 = floatnoise(values, nx, space)
    minimum(noise -> iszero(noise) ? noise3 : noise, (noise2, noise3, noise5)) / level
end

#  The quantization of a tile of floating-point values, as `fits_quantize_float` and `fits_quantize_double` of cfitsio make it, which is its integers, the scale and the zero of its values (Eq. 14):
#  I = NINT((F - ZZERO) / ZSCALE + R - 0.5) for the random number R of the subtractive dither, and NINT((F - ZZERO) / ZSCALE) without the dither, a NaN is `NULLVALUE`, and a 0.0 of the second
#  dither is `ZEROVALUE`. The scale is the least of the noises of the tile (`floatnoise`) over the quantization level `quantize`, or the level itself if it is negative (an absolute scale). The zero is the least value, which is moved to a multiple of the scale,
#  if the integers are positive (they are all above `NULLVALUE`, if the tile has a NaN or the dither is the second), or the middle of the range if it is too wide. The rows of the tile have `nx`
#  pixels. The result is nothing if the values cannot be quantized (a tile of one pixel, an infinite value, or a noise that is 0 or not finite, or a range of more than 2^32 of the scale), which are compressed
#  without loss.
function quantizetile(values::AbstractVector{T}, nx::Integer, quantize::Real, dither::Integer, row::Integer, seed::Integer, space::QuantizeSpace{T} = QuantizeSpace{T}(),
    standard::Standard = CFITSio()) where T <: AbstractFloat

    npix = length(values)
    npix <= 1 && return nothing
    any(isinf, values) && return nothing
    ngood = count(!isnan, values)
    level = Float64(Float32(quantize))
    #  (the range of a tile of NaN only is, for cfitsio, that of a noise of 1, or the least above the greatest if the scale is absolute)
    minval, maxval = ngood == 0 ? (level < 0 ? (floatmax(T), -floatmax(T)) : (zero(T), one(T))) : extrema(Iterators.filter(!isnan, values))
    delta = quantizescale(values, nx, level, ngood > 0, space.noise)
    #  (the noise of values near the greatest of their type is infinite, and the scale with it, as is that of a level that is too large for a `Float32`)
    0 < delta < Inf || return nothing
    (maxval - minval) / delta > 2 * 2147483647.0 - RESERVEDVALUES && return nothing
    if ngood != npix || dither == 2
        zero_ = fma(-delta, Float64(NULLVALUE + RESERVEDVALUES), Float64(minval))
    elseif (maxval - minval) / delta < 2147483647.0 - RESERVEDVALUES
        #  (a multiple of the scale, unless the number of them is too large for an integer, as it is for a scale that is tiny beside the values)
        steps = Float64(minval) / delta + 0.5
        zero_ = abs(steps) < typemax(Int64) ? trunc(Int64, steps) * delta : Float64(minval)
    else
        #  (the sum of two values near the greatest of their type is not finite, so their halves are added)
        middle = Float64(minval + maxval) / 2
        zero_ = isfinite(middle) ? middle : Float64(minval) / 2 + Float64(maxval) / 2
    end
    isfinite(zero_) || return nothing
    #  (the zero of a scale that is finer than the precision of the values is rounded by many steps, which the integers may not hold)
    ngood == 0 || (Float64(minval) - zero_) / delta > ZEROVALUE + 1 && (Float64(maxval) - zero_) / delta < typemax(Int32) || return nothing
    nint(x) = x >= 0 ? trunc(Int32, x + 0.5) : trunc(Int32, x - 0.5)
    randoms = resize!(space.randoms, dither > 0 ? npix : 0)
    dither > 0 && ditherrandoms!(randoms, row, seed, standard)
    ints = resize!(space.ints, npix)
    for k in 1:npix
        value = values[k]
        ints[k] = if isnan(value)
            nullvalue(standard)
        elseif dither == 2 && value == 0
            zerovalue(standard)
        elseif dither > 0
            nint((Float64(value) - zero_) / delta + randoms[k] - 0.5)
        else
            nint((Float64(value) - zero_) / delta)
        end
    end
    (ints, delta, zero_)
end

#  The tile of the integers or of the pixels `values`, whose size is `extents`, compressed into `buffer`
compresstile!(buffer::Vector, compression::CompressionType, values::AbstractVector{<:Number}, extents; undefined = nothing, space = nothing) =
    encode!(buffer, compression, values; space)
#  (the tile of H-compress is the matrix of the first axis of the tile and the others, which have one pixel; the divisor of its coefficients is the scale times the noise of the pixels that are not `undefined`,
#  which are those of BLANK or ZBLANK, if the scale is positive, as cfitsio has it)
function compresstile!(buffer::Vector, compression::HCompress, values::AbstractVector{<:Integer}, extents; undefined = nothing, space = nothing)
    #  (the matrix is of a view of the values, since reshaping the vector itself would stop it being resized on Julia 1.10)
    image = reshape(view(values, :), extents[1], :)
    (isnothing(undefined) || compression.scale <= 0) && return encode!(buffer, compression, image; space)
    noise = isnothing(space) ? NoiseSpace{Int64}() : space.state.noise
    encode!(buffer, HCompress(; divisor = hscale(compression, values, extents[1], undefined, noise), smooth = compression.smooth), image; space)
end

#  The undefined pixels of a tile that a lossy compression would change are put aside in a mask (Sect. 10.2.2), and are replaced by the mean of the other pixels, which costs few bits. The
#  tile is changed, and the mask is returned, which is nothing if no pixel is undefined
function maskpixels!(tile::AbstractVector{<:Integer}, undefined::Integer)
    mask = tile .== undefined
    count = sum(mask)
    count == 0 && return nothing
    defined = length(tile) - count
    mean = defined == 0 ? 0 : round(Int, sum(Float64(x) for (x, m) in zip(tile, mask) if !m) / defined)
    tile[mask] .= mean % eltype(tile)
    mask
end

#  The bytes of the mask of a tile, which is compressed without loss by the algorithm of ZMASKCMP, as the integers 0 (a pixel that is defined) and 1 (an undefined pixel) (Sect. 10.2.2)
compressmask(algorithm::AbstractString, mask::AbstractVector{Bool}) = algorithm == "PLIO_1" ? encode(PLIO(; npix = length(mask)), Int16.(mask)) : encode(Gzip{UInt8}(), UInt8.(mask))

#  A column of the compressed tiles, of `rows` empty vectors, which is of its type if it has no rows too
emptycells(::Type{T}, rows::Integer) where T = Vector{T}[T[] for _ in 1:rows]

#  What the tiles of an image are compressed with, which is the same for all of them, where `V` is the type of the values of a tile: the image, the compression of its tiles and that of the tiles that
#  cannot be quantized, the size of a tile, the shift of the integers, the quantization, and the masks, which are not made if `maskcompression` is nothing
struct TileWriter{V, I <: AbstractArray, N, C <: CompressionType, G <: Gzip, B, M, S <: Standard}
    image::I
    compression::C
    lossless::G
    tile::NTuple{N, Int}
    offset::Int
    quantized::Bool
    quantize::Float64
    dither::Int
    seed::Int
    blank::B
    miss::M
    maskcompression::Union{String, Nothing}
    standard::S
end
TileWriter{V}(image::I, compression::C, lossless::G, tile::NTuple{N, Int}, offset, quantized, quantize, dither, seed, blank::B, miss::M, maskcompression, standard::S) where {V, I, N, C, G, B, M, S} =
    TileWriter{V, I, N, C, G, B, M, S}(image, compression, lossless, tile, offset, quantized, quantize, dither, seed, blank, miss, maskcompression, standard)

#  The arrays that the tiles of one task are compressed with, which are reused: the values of a tile, the arrays of its quantization, and the workspaces of the compressions
struct TileEncoder{V, W <: Workspace, G <: Workspace}
    values::Vector{V}
    quantizer::QuantizeSpace{V}
    space::W
    gzip::G
end
TileEncoder(writer::TileWriter{V}) where V = TileEncoder(V[], QuantizeSpace{V}(), Workspace(writer.compression), Workspace(writer.lossless))
Base.close(encoder::TileEncoder) = (close(encoder.space); close(encoder.gzip))

#  Put the mask of the undefined pixels of the tile of the row `row`, which are replaced, in the column of the masks, and return true if it has any
function writemask!(masks, writer::TileWriter, row::Integer, values::AbstractVector{<:Integer}, undefined::Integer)
    mask = maskpixels!(values, undefined)
    isnothing(mask) && return false
    masks[row] = compressmask(writer.maskcompression, mask)
    true
end

#  Compress the pixels of the tile of the row `row` of the table into the columns of that row
function writetile!(columns::NamedTuple, writer::TileWriter{V}, encoder::TileEncoder{V}, pixels::AbstractArray, row::Integer) where V
    values = copyto!(resize!(encoder.values, length(pixels)), pixels)
    iszero(writer.offset) || (values .+= writer.offset)   # (the unsigned 16-bit integers of PLIO are shifted)
    extents = size(pixels)
    masking = !isnothing(writer.maskcompression)
    if writer.quantized
        quantization = quantizetile(values, extents[1], writer.quantize, writer.dither, row, writer.seed, encoder.quantizer, writer.standard)
        if isnothing(quantization)
            #  (as cfitsio has them: gzip, and a scale and a zero of 0)
            encode!(columns.gzipped[row], writer.lossless, values; space = encoder.gzip)
        else
            ints, columns.zscale[row], columns.zzero[row] = quantization
            masked = masking && writemask!(columns.masks, writer, row, ints, nullvalue(writer.standard))
            compresstile!(columns.compressed[row], writer.compression, ints, extents; undefined = masked ? nothing : writer.blank, space = encoder.space)
        end
    else
        masked = masking && !isnothing(writer.miss) && writemask!(columns.masks, writer, row, values, writer.miss)
        compresstile!(columns.compressed[row], writer.compression, values, extents; undefined = masked ? nothing : writer.miss, space = encoder.space)
    end
end

#  Compress the tiles of the rows `rows` of the table, whose places in the image are `indices`, with the arrays of one task
function writerows!(columns::NamedTuple, writer::TileWriter{V, I, N}, indices::CartesianIndices{N}, rows) where {V, I, N}
    image, extent = writer.image, writer.tile
    encoder = TileEncoder(writer)
    try
        for row in rows
            index = indices[row]
            ranges = ntuple(d -> (index[d] - 1) * extent[d] + 1:min(index[d] * extent[d], size(image, d)), Val(N))
            writetile!(columns, writer, encoder, view(image, ranges...), row)
        end
    finally
        close(encoder)
    end
end

#  The tiles are compressed on the threads, each task with its own arrays, and each has its own row of the columns
function writetiles!(columns::NamedTuple, writer::TileWriter{V, I, N}) where {V, I, N}
    indices = CartesianIndices(ntuple(d -> cld(size(writer.image, d), writer.tile[d]), Val(N)))
    Threads.@threads for rows in taskranges(length(indices)) writerows!(columns, writer, indices, rows) end
end

#  The algorithm of the masks of the undefined pixels of a lossy compression (Sect. 10.2.2), or nothing for none. An HDU that is made (`compression` is that which it was made with) has none
#  if its `mask` is nothing, which it does not have in ZMASKCMP. An HDU that is read has them, though the image that was read had no undefined pixels, and no ZMASKCMP
function maskalgorithm(fields::ZImageField, compression::Union{CompressionType, Nothing})
    fields.algorithm == "HCOMPRESS_1" && number(fields, "SCALE", 0) != 0 || return nothing
    fields.maskcompression in ZMASKWRITTEN && return fields.maskcompression
    #  (a file may have an algorithm that is read and not written)
    isnothing(compression) || !isnothing(fields.maskcompression) ? first(ZMASKWRITTEN) : nothing
end

#  The table of the tiles of an image, whose rows are the tiles in the order of the axes of the image, the first fastest, as the table of the compressed HDU has them, and the keyword ZBLANK
#  if the values that are quantized have NaN, which is nothing if it has none. The undefined pixels of a lossy compression (H-compress with a scale) are in the column NULL_PIXEL_MASK, if the
#  algorithm of `maskalgorithm` compresses them (the column is not in the table if no tile has an undefined pixel)
function compress(fields::ZImageField, image::AbstractArray, cards::Cards, standard::Standard; compression::Union{CompressionType, Nothing} = nothing)
    check(fields, standard)
    checkshift(standard, fields, image)
    shape, tile = fields.shape, fields.tile
    gziplevel = level(compression)
    N = length(shape)
    type = fields.image.type
    #  floating-point values are quantized if the table has their scales, without which they are compressed without loss (Sect. 10.2)
    quantized = type <: AbstractFloat && fields.quantization != ZUNQUANTIZED && any(field -> uppercase(field.name) == "ZSCALE", fields.table)
    #  (the level is FZQVALUE, which is not in every file, and 0 is the default level, as in cfitsio)
    fzqvalue = get(cards, "FZQVALUE", 0)
    quantize = quantized ? Float64(iszero(fzqvalue) ? ZQUANTIZELEVEL : fzqvalue) : nothing
    dither = quantized ? findfirst(==(fields.quantization), ZIMAGEQUANTIZATIONS) - 1 : 0
    blank = quantized && any(isnan, image) ? nullvalue(standard) : nothing
    rows = prod(ntuple(d -> cld(shape[d], tile[d]), N))
    offset = pliooffset(standard, fields)
    #  (the columns are of their types when they have no rows too)
    compressed = emptycells(fields.algorithm == "PLIO_1" ? Int16 : UInt8, rows)
    #  (the columns of the tiles that are not quantized, and of the masks, have no rows if the image cannot have them)
    gzipped = emptycells(UInt8, quantized ? rows : 0)
    zscale, zzero = zeros(rows), zeros(rows)
    maskcompression = maskalgorithm(fields, compression)
    masking = !isnothing(maskcompression)
    masks = emptycells(maskcompression == "PLIO_1" ? Int16 : UInt8, masking ? rows : 0)
    #  (the compression of the largest tile, which is that of all the tiles, since the number of the pixels is that of the values that are compressed)
    pixels = max(prod(tile), 1)
    writer = TileWriter{iszero(offset) ? eltype(image) : Int32}(image, tilecompression(fields, pixels, quantized ? Int32 : type, standard; level = gziplevel), Gzip{type}(; level = gziplevel),
        ntuple(d -> Int(tile[d]), N), offset, quantized, something(quantize, 0.0), dither, Int(fields.dither), blank, fields.image.miss, maskcompression, standard)
    writetiles!((; compressed, gzipped, masks, zscale, zzero), writer)
    columns = Pair{Symbol, Any}[:COMPRESSED_DATA => compressed]
    quantized && any(!isempty, gzipped) && push!(columns, :GZIP_COMPRESSED_DATA => gzipped)
    quantized && push!(columns, :ZSCALE => zscale, :ZZERO => zzero)
    masking && any(!isempty, masks) && push!(columns, :NULL_PIXEL_MASK => masks)
    (; columns...), blank, maskcompression
end

#  The descriptor of the arrays of the tiles, which is 32-bit (P) if the heap that has all of them can be addressed by it, and 64-bit (Q) otherwise (Sect. 10.1.3)
heappointer(bytes::Integer) = bytes > typemax(Int32) ? "Q" : "P"

#  The cards of the table of the tiles that are made: those of the HDU without the structure of its table, with ZBLANK if a floating-point image has NaN (`blank` is its integer, or nothing),
#  and ZMASKCMP if the table has masks (`mask` is their algorithm, or nothing). A ZBLANK of a floating-point image that was read is not kept, since its new integers may have its value.
#  The BLANK and the ZBLANK of an integer image are kept as they are, unless the standard of the write reads other pixels as undefined from them than the data have, or they are those of a
#  column ZBLANK, which is not written: then BLANK is that of the data, and there is no ZBLANK
function tablecards(cards::Cards, fields::ZImageField, blank::Union{Integer, Nothing}, mask::Union{AbstractString, Nothing}, standard::Standard)
    integer = fields.image.type <: Integer
    kept = integer && !hascolumn(fields, "ZBLANK") && sentinel(standard, fields.image.type, get(cards, "BLANK", nothing), fields.blank, false) == fields.image.miss
    kards = Card{<:Any}[card for card in cards if !occursin(ZTABLEKEYS, card.key) && !(card.key == "ZBLANK" && !kept) && !(card.key == "ZMASKCMP" && isnothing(mask)) && !omitted(standard, card)]
    integer && !kept && undefine!(kards, fields.image.miss)
    record!(kards, standard)
    isnothing(blank) || push!(kards, Card("ZBLANK", blank))
    isnothing(mask) && return kards
    index = findfirst(card -> card.key == "ZMASKCMP", kards)
    if isnothing(index)
        push!(kards, Card("ZMASKCMP", mask))
    elseif mask != fields.maskcompression
        kards[index] = Card("ZMASKCMP", mask, kards[index].comment)
    end
    kards
end

#  cfitsio writes ZQUANTIZ = 'NONE' for the values that are not quantized, which the standard does not have, and which says no more than that the image has no columns ZSCALE and ZZERO
omitted(::CFITSio, card) = false
omitted(::FITSv4, card) = card.key == "ZQUANTIZ" && uppercase(strip(card.value)) == ZUNQUANTIZED

#  The compression that an image that was read is compressed again by is that of its header, or, where the standard of the write does not have it, another: cfitsio has no Rice of
#  64-bit integers, so the integers of 4 bytes or fewer, and the quantized values, have BYTEPIX = 4, and those of 8 bytes are compressed by GZIP_2. Table 37 has blocks of 16 or 32 pixels,
#  and Table 39 no divisor of H-compress, whose pixels are kept by compressing them without loss. cfitsio has no small tiles of H-compress, which are compressed by Rice
revised(::Standard, compression::CompressionType, fields::ZImageField) = compression
function revised(standard::Standard, rice::Rice{T}, fields::ZImageField) where T
    type = fields.image.type
    blocksize = isblocksize(standard, rice.blocksize) ? rice.blocksize : last(RICEBLOCKSIZES)
    sizeof(T) <= ricelimit(standard) && return Rice{T}(; blocksize, rice.npix)
    type <: AbstractFloat || sizeof(type) <= ricelimit(standard) ? Rice{integertype(ricelimit(standard))}(; blocksize, rice.npix) : Gzip{type}(; shuffle = true)
end
revised(::FITSv4, hcompress::HCompress, fields::ZImageField) = hcompress.divisor > 0 ? HCompress() : HCompress(; hcompress.scale)
revised(standard::CFITSio, hcompress::HCompress, fields::ZImageField) =
    istilesize(standard, fields.shape, fields.tile) ? hcompress : defaultcompression(standard, fields.image.type)

isblocksize(::CFITSio, blocksize::Integer) = true
isblocksize(::FITSv4, blocksize::Integer) = blocksize in RICEBLOCKSIZES

#  Whether the header has a parameter that the standard does not have, though the compression is the same: GZIP and PLIO have none (Sects. 10.4.2 and 10.4.3)
surplus(::Standard, ::CompressionType, fields::ZImageField) = false
surplus(::FITSv4, ::Union{Gzip, PLIO}, fields::ZImageField) = !isempty(fields.parameters)
surplus(::FITSv4, hcompress::HCompress, fields::ZImageField) = haskey(fields.parameters, "SMOOTH") || number(fields, "SCALE", 0) < 0
#  Whether the header has the numbers of its parameters as character strings, which the standard does not
restated(::Standard, cards::Cards) = false
restated(::FITSv4, cards::Cards) = !isempty(quoted(cards))

#  The cards and the descriptor of an image that is compressed again, whose keywords of the compression are those of the header if the compression is (see `revised`)
function rewritten(cards::Cards, fields::ZImageField, standard::Standard)
    type = fields.image.type
    compression = tilecompression(fields, 1, type)
    changed = revised(standard, compression, fields)
    algorithm, parameters = compressionkeys(changed, standard)
    #  (a name that the standard of the write has, as cfitsio has RICE_ONE, is kept)
    changed == compression && algorithm == canonical(standard, fields.algorithm) && !surplus(standard, changed, fields) && !restated(standard, cards) && return (cards, fields)
    kards = Card{<:Any}[card for card in cards if !occursin(r"^Z(NAME|VAL)\d+$", card.key)]
    k = Base.findfirst("ZCMPTYPE", kards)
    kards[k] = Card("ZCMPTYPE", algorithm, kards[k].comment)
    named_ = Card{<:Any}[card for (j, (name, value)) in enumerate(parameters) for card in (Card("ZNAME$j", name), Card("ZVAL$j", value))]
    splice!(kards, k + 1:k, named_)
    (kards, ZImageField(fields.table, fields.image, fields.shape, fields.tile, algorithm, Dict{String, Any}(parameters), fields.quantization, fields.dither, fields.blank, fields.maskcompression))
end

#  An HDU that is made from an image is written as the binary table of the tiles that its image is compressed into, as an HDU of the data that are read from a file and are not read is written as it is
function writehdu(io::IO, hdu::HDU{ZImage}; checksum::Bool = false, standard::Union{Symbol, Nothing} = nothing, kwds...)
    image, target = written(hdu, standard)
    if isnothing(lazysource(image)) && !ismissing(image)
        cards = writewcs(ZImage, getfield(hdu, :cards), getfield(hdu, :wcs))
        mankeys, reskeys = getreservedkeys(cards; unchecked = !get(kwds, :check, true))
        #  (the undefined values of the data are those of the standard of the HDU, whatever that of the write is)
        cards, format, fields = verify!(ZImage, cards, mankeys, reskeys; standard = target, path = Compressing()) do format
            adopt(getfield(hdu, :standard), FieldFormat(ZImage, format, reskeys, image))
        end
        stored = image
        if image isa ScaledArray && unscaled(target, cards)
            @warn "cfitsio does not use the BSCALE and BZERO of a quantized floating-point image, so the physical values are compressed, without them."
            stored = image.parent
            cards = Card{<:Any}[card for card in cards if !occursin(SCALEKEYS, card.key)]
        end
        values = unsetmissing(storedvalues(stored, fields.image.type, fields.image.scale, fields.image.zero, fields.image.miss; check = get(kwds, :check, true)), fields.image.miss, fields.image.type)
        size(values) == fields.shape || throw(ArgumentError("The array has the size $(size(values)), but the image of the header has the size $(fields.shape) (ZNAXISn). Make an HDU of the array to change it."))
        #  (the parameters of an HDU that is made from an image are those that were asked for, which are not changed, as those of a file that was read are)
        checkparameters(target, getfield(hdu, :compression))
        checktiles(target, getfield(hdu, :compression), fields.shape, fields.tile)
        cards, fields = rewritten(cards, fields, target)
        table, blank, maskcompression = compress(fields, values, cards, target; compression = getfield(hdu, :compression))
        kards = tablecards(cards, fields, blank, haskey(table, :NULL_PIXEL_MASK) ? maskcompression : nothing, target)
        arrays = Tuple(key for key in (:COMPRESSED_DATA, :GZIP_COMPRESSED_DATA, :NULL_PIXEL_MASK) if haskey(table, key))
        pointer_ = heappointer(sum(sum(sizeof, table[key]; init = 0) for key in arrays))
        made = HDU(Bintable, table, kards; variable = NamedTuple{arrays}(map(_ -> pointer_, arrays)))
        if outdated(getfield(made, :cards), getfield(hdu, :data), checksum)
            buffer = IOBuffer()
            write(buffer, made; check = false)
            resum!(getfield(made, :cards), take!(buffer), target)
        end
        #  (the header of the compressed image is verified with the standard that it is written with)
        return writehdu(io, made; checksum, standard = Symbol(target), kwds...)
    end
    invoke(writehdu, Tuple{IO, HDU{<:AbstractHDU}}, io, hdu; checksum, standard, kwds...)
end

####    The HDU of the image that is compressed, and the HDU that it is restored as

"""
    HDU(ZImage, hdu::HDU{<:Union{Primary, Image}}; kwds...)

The compressed image of the primary array or of the IMAGE extension `hdu`, whose array is the image and whose cards are those of the header, except the keywords of its structure (`SIMPLE`, `EXTEND`, `BLOCKED`,
`XTENSION`, `PCOUNT`, `GCOUNT`, `CHECKSUM`, and `DATASUM`), which are kept as `ZSIMPLE`, `ZEXTEND`, `ZBLOCKED`, `ZTENSION`, `ZPCOUNT`, `ZGCOUNT`, `ZHECKSUM`, and `ZDATASUM` with their values and
comments (Sect. 10.1.1 of the standard). The keywords are those of `HDU(ZImage, array, cards; kwds...)`, whose cards may be those of an image too.
"""
function HDU(::Type{ZImage}, hdu::HDU{<:Union{Primary, Image}}; kwds...)
    data = hdu.data
    ismissing(data) && throw(ArgumentError("The HDU has no data, but a compressed image has an image."))
    #  (a compressed image is read with the numbers of a BSCALE and BZERO that are strings, so those that the data were not read with are left out)
    HDU(ZImage, data, usedcards(hdu); standard = inherited(getfield(hdu, :standard)), kwds...)
end

#  The keywords of the structure of the original image, which the Z keywords have, of the primary array or of the IMAGE extension, and of both
const ZRESTORED = Dict(zip(values(ZORIGINAL), keys(ZORIGINAL)))
const ZPRIMARYKEYS = ("ZSIMPLE", "ZEXTEND", "ZBLOCKED")
const ZEXTENSIONKEYS = ("ZTENSION", "ZPCOUNT", "ZGCOUNT")

#  cfitsio names an image that it compresses and that has no name COMPRESSED_IMAGE, which is not a keyword of the image, so it is not restored, as cfitsio does not restore it. The standard
#  does not have the name
added(::CFITSio, card::Card) = card.key == "EXTNAME" && card.value == "COMPRESSED_IMAGE"
added(::FITSv4, card::Card) = false

"""
    HDU(hdu::HDU{ZImage}) -> HDU{Primary} or HDU{Image}
    HDU(Primary, hdu::HDU{ZImage})
    HDU(Image, hdu::HDU{ZImage})

The HDU of the image that was compressed, which has its array (the data of the compressed image, which are decompressed if they are not yet) and the cards of its header: the keywords of the structure that were
kept (`ZSIMPLE`, `ZEXTEND`, `ZBLOCKED` for the primary array, `ZTENSION`, `ZPCOUNT`, `ZGCOUNT` for an IMAGE extension, and `ZHECKSUM` and `ZDATASUM`) are `SIMPLE`, `EXTEND`, `BLOCKED`, `XTENSION`, `PCOUNT`, `GCOUNT`,
`CHECKSUM`, and `DATASUM` again, with their values and comments, and the keywords of the table and of the compression are not there (Sect. 10.1.1 of the standard). It is the primary array if the header has
`ZSIMPLE`, and an IMAGE extension if it does not, as the standard describes, unless the type is given. The name `EXTNAME = 'COMPRESSED_IMAGE'`, which cfitsio gives an image that has none when it compresses
it, is not restored with `standard = :cfitsio`. An integer image whose undefined pixels are read from `ZBLANK`, as with `standard = :cfitsio`, has them as its `BLANK`.
"""
function HDU(type::Type{<:Union{Primary, Image}}, hdu::HDU{ZImage}; kwds...)
    given = getfield(hdu, :cards)
    standard = getfield(hdu, :standard)
    #  (a BSCALE and BZERO that cfitsio does not use of a quantized image are not used by the image that is restored either)
    cards = lenientread(lazysource(getfield(hdu, :data))) ? numbered(given, "") : adapted(given, standard, "", true)
    unscaled(standard, given) && (cards = Card{<:Any}[card for card in cards if !occursin(SCALEKEYS, card.key)])
    own = type === Primary ? ZPRIMARYKEYS : ZEXTENSIONKEYS
    kards = Card{<:Any}[]
    sums = Card{<:Any}[]
    for card in cards
        key = card.key
        if isstandard(card) || added(getfield(hdu, :standard), card)
        elseif key in own
            push!(kards, Card(ZRESTORED[key], get(ZCOUNTS, key, card.value), card.comment))
        elseif occursin(ZSHAPEKEYS, key)
            #  (the keyword without its Z, whose value is that of the array)
            push!(kards, Card(chop(key; head = 1, tail = 0), something(wholenumber(card.value), card.value), card.comment))
        elseif key in ("ZHECKSUM", "ZDATASUM")
            #  (the checksums are the last cards of a header)
            push!(sums, Card(ZRESTORED[key], card.value, card.comment))
        elseif !(occursin(ZTABLEKEYS, key) || occursin(ZCOMPRESSIONKEYS, key) || key in ZPRIMARYKEYS || key in ZEXTENSIONKEYS || key in ("ZBLANK", "CHECKSUM", "DATASUM"))
            push!(kards, card)
        end
    end
    #  (the undefined pixels of an integer image are those of the BLANK of the image that is restored)
    column = any(card -> occursin(r"^TTYPE\d+$", card.key) && uppercase(strip(card.value)) == "ZBLANK", cards)
    bitpix = wholenumber(cards, "ZBITPIX", 8)
    undefine!(kards, sentinel(getfield(hdu, :standard), BITS2TYPE[bitpix], get(cards, "BLANK", nothing), get(cards, "ZBLANK", nothing), column))
    data = hdu.data
    #  (an image of no pixels has no data, and an array of its size is the data of the HDU that is made, but an image of no axes has none)
    ismissing(data) && !isempty(size(hdu)) && (data = zeros(BITS2TYPE[bitpix], size(hdu)...))
    HDU(type, data, append!(kards, sums); standard = inherited(getfield(hdu, :standard)), kwds...)
end
HDU(hdu::HDU{ZImage}; kwds...) = HDU(haskey(getfield(hdu, :cards), "ZSIMPLE") ? Primary : Image, hdu; kwds...)
