####    The WCS keywords of the columns of a table (Sect. 8.2, Table 22 of the standard, and Table 2 of Paper I)

#  The image of an array in the cell of a column of a binary table, and the list of the pixels in the columns of a binary or ASCII table, have the keywords of an image with other
#  names: the axis is a prefix of the keyword and the column n the suffix for the first, so `1CRVL3` is CRVAL1 of the image of column 3, and a keyword of the list refers to the
#  column and not to the axis, so `TCRVL3` is CRVAL of the axis of column 3. The names have at most eight characters, so the version code replaces a letter of a keyword of an
#  alternative description (`1CRV3A`). The keywords of the cells that differ from row to row (the Green Bank convention) and the cross references of the columns are not read. The time keywords of a column are the
#  reference position and direction, TRPOSn and TRDIRn, which override TREFPOS and TREFDIR, and the zero point and period of a phase axis (Sect. 9.6). `key` and `parse` of the forms
#  `BintableForm` and `PixelListForm` make a key of a keyword and read it (see `WCSForm`).

#  The keywords of an axis of a binary table, which have the axis (a digit) as a prefix and the column as a suffix: the name, and the patterns of the primary and the alternative
#  description, which have the version code after the column
const BINTABLEAXISKEYS = [("CTYPE", r"^(\d)CTYP(\d{1,3})()$", r"^(\d)CTY(\d{1,3})([A-Z])$"), ("CUNIT", r"^(\d)CUNI(\d{1,3})()$", r"^(\d)CUN(\d{1,3})([A-Z])$"),
    ("CRVAL", r"^(\d)CRVL(\d{1,3})()$", r"^(\d)CRV(\d{1,3})([A-Z])$"), ("CDELT", r"^(\d)CDLT(\d{1,3})()$", r"^(\d)CDE(\d{1,3})([A-Z])$"),
    ("CRPIX", r"^(\d)CRPX(\d{1,3})()$", r"^(\d)CRP(\d{1,3})([A-Z])$"), ("CROTA", r"^(\d)CROT(\d{1,3})()$", r"^$"), ("CNAME", r"^(\d)CNA(\d{1,3})([A-Z]?)$", r"^$"),
    ("CRDER", r"^(\d)CRD(\d{1,3})([A-Z]?)$", r"^$"), ("CSYER", r"^(\d)CSY(\d{1,3})([A-Z]?)$", r"^$"), ("CZPHS", r"^(\d)CZPH(\d{1,3})()$", r"^(\d)CZP(\d{1,3})([A-Z])$"),
    ("CPERI", r"^(\d)CPER(\d{1,3})()$", r"^(\d)CPR(\d{1,3})([A-Z])$")]
#  The keywords of the pixel list, whose suffix is the column of the axis: the same names with the prefix T
const PIXELLISTAXISKEYS = [("CTYPE", r"^TCTYP(\d{1,3})()$", r"^TCTY(\d{1,3})([A-Z])$"), ("CUNIT", r"^TCUNI(\d{1,3})()$", r"^TCUN(\d{1,3})([A-Z])$"),
    ("CRVAL", r"^TCRVL(\d{1,3})()$", r"^TCRV(\d{1,3})([A-Z])$"), ("CDELT", r"^TCDLT(\d{1,3})()$", r"^TCDE(\d{1,3})([A-Z])$"),
    ("CRPIX", r"^TCRPX(\d{1,3})()$", r"^TCRP(\d{1,3})([A-Z])$"), ("CROTA", r"^TCROT(\d{1,3})()$", r"^$"), ("CNAME", r"^TCNA(\d{1,3})([A-Z]?)$", r"^$"),
    ("CRDER", r"^TCRD(\d{1,3})([A-Z]?)$", r"^$"), ("CSYER", r"^TCSY(\d{1,3})([A-Z]?)$", r"^$"), ("CZPHS", r"^TCZPH(\d{1,3})()$", r"^TCZP(\d{1,3})([A-Z])$"),
    ("CPERI", r"^TCPER(\d{1,3})()$", r"^TCPR(\d{1,3})([A-Z])$")]
#  The keywords of the description of both forms, which have the column as a suffix: the name of the keyword of an image, and the first characters of the keyword of the table
const TABLEGLOBALKEYS = ["LONPOLE" => "LONP", "LATPOLE" => "LATP", "EQUINOX" => "EQUI", "RADESYS" => "RADE", "RESTFRQ" => "RFRQ", "RESTWAV" => "RWAV", "SPECSYS" => "SPEC",
    "SSYSOBS" => "SOBS", "SSYSSRC" => "SSRC", "VELOSYS" => "VSYS", "ZSOURCE" => "ZSOU", "VELANGL" => "VANG"]
const TABLEGLOBALPATTERN = Regex("^(" * join(last.(TABLEGLOBALKEYS), "|") * ")(\\d{1,3})([A-Z]?)\$")
#  The keywords of the observation of the table, which have the column as a suffix and no version code
const WCSOBSERVATIONKEYS = Dict("OBSGEO-X" => "OBSGX", "OBSGEO-Y" => "OBSGY", "OBSGEO-Z" => "OBSGZ", "DATE-OBS" => "DOBS", "MJD-OBS" => "MJDOB", "DATE-AVG" => "DAVG", "MJD-AVG" => "MJDA")

#  The names of the keywords of an axis in a table, which are those of the primary description and of the alternative description, which has the version code after the column
const WCSTABLEAXISSTEMS = Dict("CTYPE" => ("CTYP", "CTY"), "CUNIT" => ("CUNI", "CUN"), "CRVAL" => ("CRVL", "CRV"), "CDELT" => ("CDLT", "CDE"), "CRPIX" => ("CRPX", "CRP"),
    "CNAME" => ("CNA", "CNA"), "CRDER" => ("CRD", "CRD"), "CSYER" => ("CSY", "CSY"), "CZPHS" => ("CZPH", "CZP"), "CPERI" => ("CPER", "CPR"))
#  The keywords of the reference position and direction of the time of a column, which override the global keywords
const WCSTABLETIMEKEYS = Dict("TREFPOS" => "TRPOS", "TREFDIR" => "TRDIR")
#  The keywords of the time, of the observation, and of a phase axis are reserved too (Sects. 9.2 to 9.6)
union!(RESERVEDKEYS, keys(WCSTIMEKEYWORDS), keys(WCSOBSERVATIONKEYS), values(WCSTABLETIMEKEYS), ("CZPHS", "CPERI"))

#  The keywords of the description that are shared by the two forms, since the name of a keyword is the same
tableglobal(key::AbstractString, index::Integer) = begin
    m = match(TABLEGLOBALPATTERN, key)
    isnothing(m) ? nothing : WCSCard(first(name for (name, short) in TABLEGLOBALKEYS if short == m[1]), 0, 0, versioncode(m[3]), index, parse(Int, m[2]))
end

#  The key of a keyword that the two forms share: the description, which has the column, the keywords of the observation, which have it but not the version, the reference position
#  and direction of the time of the column, and the other global keywords of the time, which are those of the header. `lead` is the column of the keywords of the description and
#  the observation, and `time` that of the time axis.
function sharedkey(name::AbstractString, lead::Integer, time::Integer, version::Char)
    a = version == ' ' ? "" : string(version)
    name == "WCSNAME" && return "WCSN$lead$a"
    short = findfirst(pair -> pair.first == name, TABLEGLOBALKEYS)
    isnothing(short) || return "$(TABLEGLOBALKEYS[short].second)$lead$a"
    haskey(WCSOBSERVATIONKEYS, name) && return WCSOBSERVATIONKEYS[name] * string(lead)
    haskey(WCSTABLETIMEKEYS, name) && return WCSTABLETIMEKEYS[name] * string(time)
    name in WCSTIMEORDER && return String(name)
    throw(ArgumentError("The keyword $name of a WCS has no form in a table (Table 22 of the standard): the SIP convention, the WAT convention, and the distortions of Paper IV are those of an image."))
end

#  The key of a keyword in the form of the image of a column of a binary table, `nothing` if it has none, which has the eight characters at most
function tablekey(form::BintableForm, name::AbstractString, i::Integer, j::Integer, version::Char)
    a = version == ' ' ? "" : string(version)
    c = form.column
    haskey(WCSTABLEAXISSTEMS, name) && return "$i$(WCSTABLEAXISSTEMS[name][version == ' ' ? 1 : 2])$c$a"
    name in ("PC", "CD") && return "$i$j$name$c$a"
    name in ("PV", "PS") && return "$i$(name == "PV" ? "V" : "S")$(c)_$j$a"
    name == "WCSAXES" && return "WCAX$c$a"
    sharedkey(name, c, c, version)
end

#  and in the form of the list of pixels, whose keywords have the column of the axis, and the first column for the description and the observation
function tablekey(form::PixelListForm, name::AbstractString, i::Integer, j::Integer, version::Char)
    a = version == ' ' ? "" : string(version)
    column(axis) = axis in eachindex(form.columns) ? form.columns[axis] : axis
    haskey(WCSTABLEAXISSTEMS, name) && return "T$(WCSTABLEAXISSTEMS[name][version == ' ' ? 1 : 2])$(column(i))$a"
    name in ("PC", "CD") && return "T$(name == "PC" ? "P" : "C")$(column(i))_$(column(j))$a"
    name in ("PV", "PS") && return "T$(name == "PV" ? "V" : "S")$(column(i))_$j$a"
    name == "WCSAXES" && return nothing
    sharedkey(name, isempty(form.columns) ? 0 : first(form.columns), form.time, version)
end

function key(form::Union{BintableForm, PixelListForm}, name::AbstractString, i::Integer, j::Integer, version::Char)
    new = tablekey(form, name, i, j, version)
    isnothing(new) || length(new) <= 8 || throw(ArgumentError("The keyword $(key(ImageForm(), name, i, j, version)) of the WCS of version $(repr(version)) is $new in " *
        "$(form isa BintableForm ? "the image of column $(form.column)" : "the pixel list"), which has more than eight characters ($(length(new))): the column number is too long for it."))
    new
end

#  The keyword of a key in the form of the image of a column of a binary table, whose column is that of the keyword
function Base.parse(::BintableForm, key::AbstractString, index::Integer = 0)
    isempty(key) && return nothing
    for (name, primary, alternative) in BINTABLEAXISKEYS, pattern in (primary, alternative)
        m = match(pattern, key)
        isnothing(m) || return WCSCard(name, parse(Int, m[1]), 0, versioncode(m[3]), index, parse(Int, m[2]))
    end
    m = match(r"^(\d)(\d)(PC|CD)(\d{1,3})([A-Z]?)$", key)
    isnothing(m) || return WCSCard(m[3], parse(Int, m[1]), parse(Int, m[2]), versioncode(m[5]), index, parse(Int, m[4]))
    m = match(r"^(\d)(PV|V|PS|S)(\d{1,3})_(\d{1,2})([A-Z]?)$", key)
    isnothing(m) || return WCSCard(m[2] in ("PV", "V") ? "PV" : "PS", parse(Int, m[1]), parse(Int, m[4]), versioncode(m[5]), index, parse(Int, m[3]))
    m = match(r"^WCAX(\d{1,3})([A-Z]?)$", key)
    isnothing(m) || return WCSCard("WCSAXES", 0, 0, versioncode(m[2]), index, parse(Int, m[1]))
    m = match(r"^WCSN(\d{1,3})([A-Z]?)$", key)
    isnothing(m) || return WCSCard("WCSNAME", 0, 0, versioncode(m[2]), index, parse(Int, m[1]))
    #  (the cross reference WCSXna is the description of the version, which is that of the target WCSTna, and the target is a label of its description, which is not a keyword of it)
    m = match(r"^WCSX(\d{1,3})([A-Z]?)$", key)
    isnothing(m) || return WCSCard("WCSXREF", 0, 0, versioncode(m[2]), index, parse(Int, m[1]))
    tableglobal(key, index)
end

#  and in the form of the list of pixels, whose axes are the numbers of the columns, or the axes of the columns of the form if it has them
function Base.parse(form::PixelListForm, key::AbstractString, index::Integer = 0)
    wcs = parsepixellist(key, index)
    (isnothing(wcs) || isempty(form.columns) || isempty(pixellistcolumns(wcs))) && return wcs
    axis(column) = something(findfirst(==(column), form.columns), column)
    WCSCard(wcs.name, axis(wcs.i), wcs.name in ("PC", "CD") ? axis(wcs.j) : wcs.j, wcs.version, wcs.index, wcs.column)
end

function parsepixellist(key::AbstractString, index::Integer)
    isempty(key) && return nothing
    for (name, primary, alternative) in PIXELLISTAXISKEYS, pattern in (primary, alternative)
        m = match(pattern, key)
        isnothing(m) || return WCSCard(name, parse(Int, m[1]), 0, versioncode(m[2]), index, 0)
    end
    m = match(r"^T(PC|P|CD|C)(\d{1,3})_(\d{1,3})([A-Z]?)$", key)
    isnothing(m) || return WCSCard(m[1] in ("PC", "P") ? "PC" : "CD", parse(Int, m[2]), parse(Int, m[3]), versioncode(m[4]), index, 0)
    m = match(r"^T(PV|V|PS|S)(\d{1,3})_(\d{1,2})([A-Z]?)$", key)
    isnothing(m) || return WCSCard(m[1] in ("PV", "V") ? "PV" : "PS", parse(Int, m[2]), parse(Int, m[3]), versioncode(m[4]), index, 0)
    #  (the name of the description is WCSNna, as for the image of a column, and TWCSna, which Table 2 of Paper I gave, must still be read, Paper I, erratum 3, and so is WCSna,
    #  which Table 22 of the standard gives)
    m = match(r"^(?:WCSN|TWCS|WCS)(\d{1,3})([A-Z]?)$", key)
    isnothing(m) || return WCSCard("WCSNAME", 0, 0, versioncode(m[2]), index, parse(Int, m[1]))
    tableglobal(key, index)
end

#  The form of the pixel list that has the columns of the axes of a WCS, whose time column is that of its first time axis, or its first column if it has none
function PixelListForm(columns::AbstractVector{<:Integer}, ctype::AbstractVector{<:AbstractString})
    axes = timeaxes((; ctype))
    isempty(columns) ? PixelListForm() : PixelListForm(Vector{Int}(columns), get(columns, isempty(axes) ? 1 : first(axes), first(columns)))
end

#  The keywords of the version of the image of a column that has the cross reference WCSXna, which are those of the coordinate system of the target WCSTma with the same value, as the
#  keywords of the version and the column of the reference (Paper I, Sect. 3.5), or an error if the reference is not one that can be followed
function crossreference(cards::Cards, version::Char, form::BintableForm, card::WCSCard, value)
    a = version == ' ' ? "" : string(version)
    label = "WCSX$(form.column)$a"
    value isa AbstractString || throw(ArgumentError("$label must be a character string, but its value is $(repr(value))."))
    targets = Tuple{Int, Char}[]
    for (index, other) in enumerate(cards)
        m = match(r"^WCST(\d{1,3})([A-Z]?)$", other.key)
        isnothing(m) && continue
        target = joinvalue(cards, index)
        target isa AbstractString && strip(target) == strip(value) && push!(targets, (parse(Int, m[1]), versioncode(m[2])))
    end
    isempty(targets) && throw(ArgumentError("$label is $(repr(strip(value))), but no WCSTna has that value, which names the target coordinate system (Paper I, Sect. 3.5)."))
    length(targets) > 1 && throw(ArgumentError("$label is $(repr(strip(value))), which more than one WCSTna has, but the target coordinate system must be one (Paper I, Sect. 3.5)."))
    column, target = only(targets)
    (column, target) == (form.column, version) && throw(ArgumentError("$label refers to itself (Paper I, Sect. 3.5)."))
    found, _ = versioncards(cards, target, BintableForm(column))
    any(wcs -> wcs.name == "WCSXREF", found) && throw(ArgumentError("$label refers to the coordinate system of the column $column, which is itself a cross reference (Paper I, Sect. 3.5)."))
    keywords = wcskeywords(cards, target; form = BintableForm(column))
    merge(keywords, (; version, columns = [form.column]))
end

#  The columns that a keyword of a pixel list refers to as axes: the column of an axis keyword, and the two of a matrix element (the parameter number of PV and PS is not a column)
pixellistcolumns(wcs::WCSCard) = wcs.name in ("PC", "CD") ? [wcs.i, wcs.j] : wcs.name in ("CTYPE", "CUNIT", "CRVAL", "CDELT", "CRPIX", "CROTA", "CNAME", "CRDER", "CSYER", "CZPHS", "CPERI", "PV", "PS") ? [wcs.i] : Int[]

#  The number of the dimensions of the image in a column, which TDIMn gives, or 1 for a vector
function tabledimensions(cards::Cards, column::Integer)
    dims = get(cards, "TDIM$column", nothing)
    dims isa AbstractString ? count(==(','), dims) + 1 : 1
end

#  The versions of the WCS that the cards have in each form: the columns of the images of a binary table, and the pixel list.
function columnversions(cards::Cards)
    #  (the name of the description, WCSNna, is the same for the two forms, and the others are those of the description, so none of them makes a WCS by itself)
    shared = Set([first.(TABLEGLOBALKEYS); "WCSNAME"])
    images = Dict{Int, Set{Char}}()
    pixels = Set{Char}()
    for (index, card) in enumerate(cards)
        wcs = parse(BintableForm(), card.key, index)
        isnothing(wcs) || wcs.name in shared || push!(get!(images, wcs.column, Set{Char}()), wcs.version)
        wcs = parse(PixelListForm(), card.key, index)
        isnothing(wcs) || wcs.name in shared || push!(pixels, wcs.version)
    end
    images, pixels
end

####    The keywords that are the columns of a table (the Green Bank convention, Appendix L of the standard)

#  The column of the array of the parameters of an image, iVn_Xa, whose cell has the parameters m = 0, 1, ... of the axis i of the image in the column n (Paper I, Sect. 3.4)
const WCSROWPARAMETERS = r"^(\d)(?:PV|V)(\d{1,3})_X([A-Z]?)$"
const WCSROWOBSERVATION = Regex("^(?:" * join(values(WCSOBSERVATIONKEYS), "|") * ")\\d{1,3}\$")

#  The image column and the version that a keyword of a binary table, whose name is that of a column, gives the values of in each row, or `nothing` if the name is not one of a keyword
#  of a WCS version: the keywords of the axes, the matrix, the parameters, and the description (Table 22 of the standard), and the arrays of the parameters
function rowkeyword(name::AbstractString)
    m = match(WCSROWPARAMETERS, name)
    isnothing(m) || return (parse(Int, m[2]), versioncode(m[3]))
    card = parse(BintableForm(), name)
    isnothing(card) ? nothing : (card.column, card.version)
end

#  The names of the columns that are the keywords that a WCS reads in each row: those of a version, and the keywords of the observation and the time, which every version has
wcsrowname(name::AbstractString) = !isnothing(rowkeyword(name)) || haskey(WCSOBSERVATIONKEYS, name) || occursin(WCSROWOBSERVATION, name) || name in WCSTIMEORDER || occursin(r"^TR(POS|DIR)\d{1,3}$", name)

#  The versions of the images of the columns of a table whose keywords have a value in each row, which are not those of a WCS of the header (see `WCS(hdu, column, row)`)
function rowversions(cards::Cards)
    versions = Set{Tuple{Int, Char}}()
    for n in 1:wholenumber(cards, "TFIELDS", 0)
        name = get(cards, "TTYPE$n", nothing)
        name isa AbstractString || continue
        found = rowkeyword(strip(name))
        isnothing(found) || push!(versions, found)
    end
    versions
end

#  The value of a cell of a row of a column, which is the number or the text of the keyword, or the values of an array
function rowvalue(column::AbstractArray, row::Integer)
    cell = eltype(column) <: AbstractArray ? column[row] : ndims(column) > 1 ? vec(selectdim(column, 1, row)) : column[row]
    cell isa AbstractString ? String(strip(cell)) : cell isa AbstractArray ? cell : cell isa Bool ? cell : cell isa Integer ? Int(cell) : cell isa Real ? Float64(cell) : cell
end

#  The cards of the header with the values of the row for the keywords that are columns, which have precedence over the keywords of the header (Appendix L of the standard)
function rowcards(hdu::HDU, row::Integer)
    cards = Card{<:Any}[original(typeofhdu(hdu), getfield(hdu, :cards))...]
    data = hdu.data
    data isa NamedTuple || throw(ArgumentError("The table does not have its columns as a NamedTuple, which the keywords that are columns need."))
    rows = wholenumber(cards, "NAXIS2", 0)
    1 <= row <= rows || throw(ArgumentError("The row $row is not one of the $rows rows of the table."))
    function put(key, value)
        k = findfirst(card -> card.key == key, cards)
        isnothing(k) ? push!(cards, Card(key, value)) : (cards[k] = Card(key, value))
    end
    for n in 1:wholenumber(cards, "TFIELDS", 0)
        name = strip(string(get(cards, "TTYPE$n", "")))
        wcsrowname(name) && haskey(data, Symbol(name)) || continue
        value = rowvalue(data[Symbol(name)], row)
        m = match(WCSROWPARAMETERS, name)
        if isnothing(m)
            put(name, value)
        else
            value isa AbstractArray || throw(ArgumentError("The column $name is the array of the parameters of an axis, so its cells are arrays."))
            for (k, parameter) in enumerate(value)
                put("$(m[1])V$(m[2])_$(k - 1)$(m[3])", Float64(parameter))
            end
        end
    end
    cards
end

#  The number of the column of a binary table that is given by the number or by the name (TTYPEn)
function columnnumber(hdu::HDU, column)
    cards = getfield(hdu, :cards)
    fields = wholenumber(cards, "TFIELDS", 0)
    if column isa Integer
        1 <= column <= fields || throw(ArgumentError("The column $column is not one of the $fields columns of the table."))
        return Int(column)
    end
    name = string(column)
    for n in 1:fields
        strip(string(get(cards, "TTYPE$n", ""))) == name && return n
    end
    throw(ArgumentError("The table has no column named $(repr(name)) (TTYPEn)."))
end

"""
    WCS(hdu::HDU, column, row, version = ' '; tables = nothing)

The [`WCS`](@ref) of the image in the cell of the `row` of the `column` of a binary table (a `Bintable`, or a compressed table, a `ZTable`), which is given by its number or its name (`TTYPEn`), for a version. The keywords of the WCS that are columns
of the table have their value in the row, and have precedence over the keywords of the header (the Green Bank convention, Appendix L of the standard): a column named as the keyword of
the table, e.g., `1CRVL2` for the reference value of the first axis of the image in column 2, and the column `2V3_X` of the array of the parameters of the second axis of the image in
column 3, whose cell has the parameters `PV2_0`, `PV2_1`, ... Their values are those of the observation too: the columns `DATE-OBS`, `OBSGEO-X`, `TIMESYS`, ... A version whose keywords have
a value in each row is not in `hdu.wcs`.

```julia
julia> hdu = fits("spectra.fits")[2];    # the column 1CRVL2 has the reference value of the images of the column 2 in each row

julia> WCS(hdu, :flux, 3)([1.0])
```
"""
function WCS(hdu::HDU, column, row::Integer, version::Char = ' '; tables = nothing)
    columnar(typeofhdu(hdu)) === Bintable || throw(ArgumentError("The WCS of the image in the cell of a row is that of a binary table, and the HDU is a $(typeofhdu(hdu))."))
    keywords = wcskeywords(rowcards(hdu, row), version; form = BintableForm(columnnumber(hdu, column)))
    forward, backward = transforms(keywords, tables)
    WCS(values(keywords)..., forward, backward)
end

#  The WCS of a version in a form, which cannot be made if it has a problem of the keywords that the transformation needs, as for an image: a warning that says why, and is not used
function columnwcs(cards::Cards, version::Char, form::WCSForm, label::AbstractString, tables = nothing)
    try
        keywords = Logging.with_logger(Logging.NullLogger()) do
            wcskeywords(cards, version; form)
        end
        #  A WCS of a -TAB axis needs the table of another HDU of the file, so it is made after all of the HDUs are read (see `maketables!`), which makes only those
        if needstables(keywords)
            isnothing(tables) && get(task_local_storage(), TABLATER, false) && return nothing
        elseif !isnothing(tables)
            return nothing
        end
        forward, backward = transforms(keywords, tables)
        WCS(values(keywords)..., forward, backward)
    catch e
        e isa InterruptException && rethrow()
        message = e isa ArgumentError ? e.msg : sprint(showerror, e)
        @warn "The WCS of version $(repr(version)) of $label cannot be made: $message$(endswith(message, '.') ? "" : ".") It is not used."
        nothing
    end
end

#  The WCSs that are given to a table, `wcs` of the HDU, as the WCSs of the pixel list, and the WCSs of the image of each column of a binary table by the number of the column. They
#  are as `hdu.wcs` has them: a `WCS`, a tuple or a vector of WCSs, or a `NamedTuple` whose values are the WCSs of the pixel list (the key is `default` or a letter), and the WCSs of the
#  image of a column under the name of the column (a `WCS`, or a tuple, vector, or `NamedTuple` of them).
function givencolumnwcs(cards::Cards, wcs, S::Type)
    pixels = WCS[]
    images = Dict{Int, Vector{WCS}}()
    (isnothing(wcs) || !(wcs isa WCS) && isempty(wcs)) && return pixels, images
    function wcslist(value)
        list = value isa WCS ? (value,) : value isa NamedTuple ? values(value) : value
        (list isa Union{Tuple, AbstractVector} && all(w -> w isa WCS, list)) || throw(ArgumentError(
            "The keyword wcs of a table is a WCS, or a tuple, vector, or NamedTuple of WCSs, with those of the image of a column of a binary table under the name of the column, " *
            "but it is $(repr(wcs))."))
        list
    end
    function columnnumber(name)
        S === Bintable || throw(ArgumentError("The WCS of the image of the column $name is given to a table of ASCII text, which has no images in its columns."))
        for n in 1:999
            haskey(cards, "TTYPE$n") && strip(string(cards["TTYPE$n"])) == name && return n
        end
        m = match(r"^column(\d+)$", name)
        isnothing(m) || return parse(Int, m[1])
        throw(ArgumentError("The table has no column named $(repr(name)) (TTYPEn), which the keyword wcs gives a WCS of its image."))
    end
    if wcs isa NamedTuple
        for (key, value) in pairs(wcs)
            if value isa WCS && (key === :default || length(string(key)) == 1 && isuppercase(first(string(key))))
                push!(pixels, value)
            else
                column = columnnumber(string(key))
                for w in wcslist(value)
                    push!(get!(images, column, WCS[]), withcolumns(w, [column], "the image of column $(repr(string(key)))"))
                end
            end
        end
    else
        append!(pixels, wcslist(wcs))
    end
    for w in pixels
        issorted(w.columns; lt = <=) && length(w.columns) == w.naxes || throw(ArgumentError(
            "The WCS of version $(repr(w.version)) that is given to the pixel list of a table has the columns $(w.columns), but it has $(w.naxes) axes, and their columns must be " *
            "different and in order, as the keyword columns of the WCS (WCS(; columns = [3, 5], ...))."))
    end
    allunique(w.version for w in pixels) || throw(ArgumentError("The keyword wcs has more than one WCS of the pixel list of the same version."))
    for list in values(images)
        allunique(w.version for w in list) || throw(ArgumentError("The keyword wcs has more than one WCS of the image of a column of the same version."))
    end
    pixels, images
end

#  The WCS with the column of the image of a column of a binary table, which it has if it is the number of the column, and is the number if it has none
function withcolumns(wcs::WCS, columns::Vector{Int}, label::AbstractString)
    isempty(wcs.columns) || wcs.columns == columns || throw(ArgumentError("The WCS of version $(repr(wcs.version)) that is given as $label has the columns $(wcs.columns), " *
        "but its column is $(only(columns))."))
    fields = Any[keywordsof(wcs)...]
    fields[findfirst(==(:columns), fieldnames(WCS))] = columns
    WCS(fields..., wcs.forward, wcs.backward)
end

#  The WCSs of a table: those of the pixel list, whose keys are `default` and the letters of the versions, and those of the image of each column of a binary table, whose key is the
#  name of the column (TTYPEn, or `column` and its number if it has none), which is a `NamedTuple` of the versions in the same way. The WCSs are made from the cards, and those that
#  are given replace the WCSs of the same version, and have their cards made when the table is written (see `writewcs`). The WCSs of the -TAB axes are made after all of the HDUs of a file
#  are read (see `maketables!`), with the `tables` that have their tables.
function makecolumnwcs(cards::Cards, given, S::Type = Bintable, tables = nothing)
    images, pixels = columnversions(cards)
    rowwise = rowversions(cards)
    givenpixels, givenimages = givencolumnwcs(cards, given, S)
    pixelwcs = Dict{Char, WCS}()
    for version in sort!(collect(pixels))
        any(w -> w.version == version, givenpixels) && continue
        wcs = columnwcs(cards, version, PixelListForm(), "the pixel list", tables)
        isnothing(wcs) || (pixelwcs[version] = wcs)
    end
    for w in givenpixels
        pixelwcs[w.version] = w
    end
    made = Pair{Symbol, Any}[wcskey(version) => pixelwcs[version] for version in sort!(collect(keys(pixelwcs)))]
    for column in sort!(collect(union(keys(images), keys(givenimages))))
        name = strip(string(get(cards, "TTYPE$column", "")))
        label = isempty(name) ? "column$column" : name
        versions = Dict{Char, WCS}()
        for version in sort!(collect(get(images, column, Set{Char}())))
            any(w -> w.version == version, get(givenimages, column, WCS[])) && continue
            (column, version) in rowwise && continue
            wcs = columnwcs(cards, version, BintableForm(column), "the column $label", tables)
            isnothing(wcs) || (versions[version] = wcs)
        end
        for w in get(givenimages, column, WCS[])
            versions[w.version] = w
        end
        isempty(versions) || push!(made, Symbol(label) => (; (wcskey(version) => versions[version] for version in sort!(collect(keys(versions))))...))
    end
    (; made...)
end

#  The type of the table whose columns the keywords of the WCSs of an HDU of a type describe, or nothing for an image. A type of HDU that is a table defines it
columnar(::Type) = nothing
#  The cards of the header of that table, which are those of the HDU, unless its type defines others
original(::Type, cards::Cards) = cards

#  The WCSs of an HDU of a type: those of the keywords of an image, or those of the columns of a table
function makewcs(::Type{S}, cards::Cards, given = ()) where S
    T = columnar(S)
    isnothing(T) ? makewcs(cards, givenwcs(given)) : makecolumnwcs(original(S, cards), given, T)
end
