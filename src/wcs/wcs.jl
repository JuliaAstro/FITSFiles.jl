####    World-coordinate system keywords (Sect. 8 of the standard)

#  The keywords of the description of a world-coordinate system (WCS) of an array are read from the header of the HDU, with the default values of
#  the standard, for each version of the description. They are the keywords of Table 22 of the standard for an image, which has the keywords
#  with the version code (an alternative description has a letter from A to Z appended to its keywords, and the primary description has none).
#  The keywords are the input of the transformation from the pixel coordinates to the world coordinates, which is made from them by another package.

#  The keywords of an axis: CTYPEia, CUNITia, CRVALia, CDELTia, CRPIXja, CNAMEia, CRDERia, and CSYERia (Sect. 8.2)
const WCSAXISPATTERN = r"^(CTYPE|CUNIT|CRVAL|CDELT|CRPIX|CNAME|CRDER|CSYER|CZPHS|CPERI)([1-9]\d?)([A-Z]?)$"
#  The keywords of a matrix and of the parameters: PCi_ja and CDi_ja, which have the pixel and world axes, and PVi_ma and PSi_ma, which have the
#  axis and the number of the parameter, which is from 0 to 99 (Sect. 8.2)
const WCSMATRIXPATTERN = r"^(PC|CD)([1-9]\d?)_([1-9]\d?)([A-Z]?)$"
const WCSPARAMETERPATTERN = r"^(PV|PS)([1-9]\d?)_(0|[1-9]\d?)([A-Z]?)$"
#  The keywords of the description: WCSAXESa, WCSNAMEa, LONPOLEa, LATPOLEa, EQUINOXa, RADESYSa (Sect. 8.3), and RESTFRQa, RESTWAVa, SPECSYSa,
#  SSYSOBSa, SSYSSRCa, VELOSYSa, ZSOURCEa, and VELANGLa (Sect. 8.4)
const WCSGLOBALPATTERN = r"^(WCSAXES|WCSNAME|LONPOLE|LATPOLE|EQUINOX|RADESYS|RESTFRQ|RESTWAV|SPECSYS|SSYSOBS|SSYSSRC|VELOSYS|ZSOURCE|VELANGL|DVERR)([A-Z]?)$"
#  The distortion of an axis of Paper IV: its code, e.g., 'Polynomial', the largest correction, and the parameters of the record-valued keywords, 'field-specifier: float'
const WCSDISTORTION = NamedTuple{(:code, :error, :parameters), Tuple{String, Union{Float64, Nothing}, Dict{String, Float64}}}
#  The keywords of the distortions of Paper IV (Calabretta et al.), which have the axis: CPDISja and CQDISia, the codes of the prior and sequent distortions, CPERRja and CQERRia,
#  their largest corrections, and DPja and DQia, their record-valued parameters, 'field-specifier: float'
const WCSDISTORTIONPATTERN = r"^(CPDIS|CQDIS|CPERR|CQERR|DP|DQ)([1-9]\d?)([A-Z]?)$"
#  The keywords of the SIP convention of a distortion (Shupe et al. 2005): A_ORDER, A_p_q, B_ORDER, B_p_q, AP_ORDER, AP_p_q, BP_ORDER, and BP_p_q, which have no version code
const WCSSIPPATTERN = r"^(A|B|AP|BP)_(ORDER|\d+_\d+)$"
#  The cards of the WAT convention of the TNX and ZPX projections (NOAO/IRAF): WATi_nnn, which have the axis i (from 0) and the number nnn of the card of a string, and no version code
const WCSWATPATTERN = r"^WAT(\d)_(\d{3})$"
#  CROTAi has no version code. It is deprecated (Sect. 8.2).
const WCSROTATIONPATTERN = r"^CROTA([1-9]\d?)$"

#  The deprecated keywords that other keywords replace (Table 22), which are read for the primary description: the keyword => its replacement
const WCSDEPRECATED = ["EPOCH" => "EQUINOX", "RADECSYS" => "RADESYS", "RESTFREQ" => "RESTFRQ"]

#  The values of RADESYSa (Table 24), and of SPECSYSa, SSYSOBSa, and SSYSSRCa (Table 27)
const WCSRADESYS = ["ICRS", "FK5", "FK4", "FK4-NO-E", "GAPPT"]
const WCSSPECSYS = ["TOPOCENT", "GEOCENTR", "BARYCENT", "HELIOCEN", "LSRK", "LSRD", "GALACTOC", "LOCALGRP", "CMBDIPOL", "SOURCE"]

#  A card of a WCS keyword: the name of the keyword, the axes i and j (0 if it has none), the version, the index of the card, and the column that the keyword has in a table
struct WCSCard
    name::String
    i::Int
    j::Int
    version::Char
    index::Int
    column::Int
end
WCSCard(name, i, j, version, index) = WCSCard(name, i, j, version, index, 0)

#  The forms that the keywords of a WCS have (Sect. 8.2 and Table 22 of the standard): the image of an array, which has the axes and the version code in its keywords, the image in the
#  cells of a column of a binary table, whose keywords have the axis and the column, and the list of the pixels in the columns of a table, whose keywords have the columns of the axes.
#  A form gives the key of a keyword of a WCS, `key`, and reads the keyword of a key, `parse`.
abstract type WCSForm end
"The form of the keywords of the WCS of an image array (Sect. 8.2)."
struct ImageForm <: WCSForm end
"The form of the keywords of the WCS of the image in the cells of the column `column` of a binary table (Table 2 of Paper I, and Table 22 of the standard)."
struct BintableForm <: WCSForm
    column::Int
end
BintableForm() = BintableForm(0)
"""
The form of the keywords of the WCS of a list of pixels, whose coordinates are the columns `columns` of a table (Table 2 of Paper I, and Table 22 of the standard). The column of the
time axis is `time`. A form that has no columns, the default, reads the keywords, whose axes are the numbers of the columns, and the columns are those of the keywords.
"""
struct PixelListForm <: WCSForm
    columns::Vector{Int}
    time::Int
end
PixelListForm() = PixelListForm(Int[], 0)
PixelListForm(columns::AbstractVector{<:Integer}) = PixelListForm(Vector{Int}(columns), isempty(columns) ? 0 : first(columns))

"""
    key(form::WCSForm, name, i, j, version)

The key of the keyword `name` of a WCS in a form: `name` is that of the keyword of an image without the axes and the version code, e.g., `"CTYPE"`, `"PC"`, `"PV"`, or
`"LONPOLE"`, the axes are `i` and `j` (0 if the keyword has none, and `i` and the number of the parameter for `"PV"` and `"PS"`), and the version is `' '` for the primary
description. The keywords that have no version code, e.g., `"DATE-OBS"`, `"TIMESYS"`, or `"A_ORDER"`, are given with their own names. The key is `nothing` if the form has no
such keyword (WCSAXESa of a pixel list), and an `ArgumentError` if the form cannot have it (the SIP convention in a table, or a key of more than eight characters).

```julia
key(ImageForm(), "CTYPE", 1, 0, 'A')        # "CTYPE1A"
key(BintableForm(2), "CTYPE", 1, 0, 'A')    # "1CTY2A"
key(PixelListForm([3, 5]), "CTYPE", 2, 0, ' ')    # "TCTYP5"
```
"""
function key end


#  The version code of the text of a pattern, which is a blank if it has none
versioncode(text::AbstractString) = isempty(text) ? ' ' : first(text)

#  The names of the keywords of an image by their form: those of an axis, of the matrix and of the parameters, and of the description
const WCSAXISNAMES = ["CTYPE", "CUNIT", "CRVAL", "CDELT", "CRPIX", "CNAME", "CRDER", "CSYER", "CZPHS", "CPERI", "CPDIS", "CQDIS", "CPERR", "CQERR", "DP", "DQ"]
const WCSMATRIXNAMES = ["PC", "CD", "PV", "PS"]
const WCSGLOBALNAMES = ["WCSAXES", "WCSNAME", "LONPOLE", "LATPOLE", "EQUINOX", "RADESYS", "RESTFRQ", "RESTWAV", "SPECSYS", "SSYSOBS", "SSYSSRC", "VELOSYS", "ZSOURCE", "VELANGL", "DVERR"]

function key(::ImageForm, name::AbstractString, i::Integer, j::Integer, version::Char)
    a = version == ' ' ? "" : string(version)
    name in WCSAXISNAMES ? "$name$i$a" : name in WCSMATRIXNAMES ? "$name$(i)_$j$a" : name in WCSGLOBALNAMES ? "$name$a" : String(name)
end

"""
    parse(form::WCSForm, key, index = 0)

The keyword of a WCS that the key of a card is in a form, as a `FITSFiles.WCSCard` of the name, the axes, the version, the `index`, and the column in a table, or `nothing` if the key is not
a keyword of the form: most cards of a header are not. It is the inverse of [`key`](@ref FITSFiles.key), and does not throw.
"""
function Base.parse(::ImageForm, key::AbstractString, index::Integer = 0)
    m = match(WCSAXISPATTERN, key)
    isnothing(m) || return WCSCard(m[1], parse(Int, m[2]), 0, versioncode(m[3]), index)
    m = match(WCSMATRIXPATTERN, key)
    isnothing(m) || return WCSCard(m[1], parse(Int, m[2]), parse(Int, m[3]), versioncode(m[4]), index)
    m = match(WCSPARAMETERPATTERN, key)
    isnothing(m) || return WCSCard(m[1], parse(Int, m[2]), parse(Int, m[3]), versioncode(m[4]), index)
    m = match(WCSDISTORTIONPATTERN, key)
    isnothing(m) || return WCSCard(m[1], parse(Int, m[2]), 0, versioncode(m[3]), index)
    m = match(WCSGLOBALPATTERN, key)
    isnothing(m) || return WCSCard(m[1], 0, 0, versioncode(m[2]), index)
    m = match(WCSROTATIONPATTERN, key)
    isnothing(m) || return WCSCard("CROTA", parse(Int, m[1]), 0, ' ', index)
    haskey(WCSDEPRECATEDKEYS, key) ? WCSCard(key, 0, 0, ' ', index) : nothing
end
const WCSDEPRECATEDKEYS = Dict(WCSDEPRECATED)

"""
    wcsversions(hdu::HDU)
    wcsversions(cards)

The versions of the world-coordinate system (WCS) that a header has, sorted: `' '` for the primary description, if it has any of its keywords, and
the letters `'A'` to `'Z'` of the alternative descriptions (Sect. 8.2.1). [`WCS`](@ref) reads a version.
"""
function wcsversions(cards::Cards)
    versions = Set{Char}()
    for (index, card) in enumerate(cards)
        wcs = parse(ImageForm(), card.key, index)
        isnothing(wcs) || push!(versions, wcs.version)
    end
    #  (the plate solution of the DSS is the primary description, if the header has no keywords of the linear transformation)
    ' ' in versions || isnothing(dsskeywords(cards)) || push!(versions, ' ')
    sort!(collect(versions))
end
wcsversions(hdu::HDU) = wcsversions(getfield(hdu, :cards))

wcskeywords(hdu::HDU, version::Char = ' ') = wcskeywords(getfield(hdu, :cards), version)

#  The cards of a version in a form, and their values. The image of a column is that of its column.
function versioncards(cards::Cards, version::Char, form::WCSForm)
    found = WCSCard[]
    values = Any[]
    for (index, card) in enumerate(cards)
        wcs = parse(form, card.key, index)
        if !isnothing(wcs) && wcs.version == version && (!(form isa BintableForm) || wcs.column == form.column)
            push!(found, wcs)
            push!(values, joinvalue(cards, index))
        end
    end
    found, values
end

#  The number of axes of the image of a header, which is NAXIS, or ZNAXIS for a compressed image (ZIMAGE = T), whose NAXIS is that of the table of its tiles (Sect. 10.1.1)
function naxis(cards::Cards)
    key = get(cards, "ZIMAGE", false) === true ? "ZNAXIS" : "NAXIS"
    value = something(wholenumber(get(cards, key, 0)), get(cards, key, 0))
    isint(value) ? Int(value) : 0
end

#  The keywords of a version of a WCS, as a `NamedTuple` of the fields of a `WCS`, with the default values of the standard. The form of the keywords is `ImageForm()`, for an image array,
#  `BintableForm(column)`, for the image array of the column of a binary table, or `PixelListForm()`, for the columns of the coordinates of a pixel list, which are found from the
#  keywords (Sect. 8.2 and Table 22).
function wcskeywords(cards::Cards, version::Char = ' '; form::WCSForm = ImageForm())
    (version == ' ' || 'A' <= version <= 'Z') || throw(ArgumentError(
        "The version of a WCS is a blank, for the primary description, or a letter from A to Z, but it is $(repr(version)) (Sect. 8.2.1)."))
    #  The cards of the version, with their values
    found, values = versioncards(cards, version, form isa PixelListForm ? PixelListForm() : form)
    #  The description of the image of a column that is a cross reference, WCSXna, which must not have the other keywords of its version (Paper I, Sect. 3.5)
    if form isa BintableForm && any(wcs -> wcs.name == "WCSXREF", found)
        k = findfirst(wcs -> wcs.name == "WCSXREF", found)
        if length(found) == 1
            return crossreference(cards, version, form, found[k], values[k])
        end
        @problem "WCSX$(form.column)$(version == ' ' ? "" : version) must not be combined with the other keywords of its version (Paper I, Sect. 3.5), which are used, and not the " *
            "coordinate system that it refers to."
    end
    #  The plate solution of the DSS is the primary description of a header that has no keywords of the linear transformation (Paper IV, Sect. 5.2)
    if form isa ImageForm && version == ' ' && !any(wcs -> wcs.name in ("CTYPE", "CRPIX", "CRVAL", "CDELT", "PC", "CD"), found)
        dss = dsskeywords(cards)
        isnothing(dss) || return dss
    end
    #  The axes of a pixel list are the columns of its coordinates, which the keywords number, and the axes of the WCS are those columns in order
    axiscolumns = Int[]
    if form isa PixelListForm
        axiscolumns = sort!(unique!(reduce(vcat, (pixellistcolumns(wcs) for wcs in found); init = Int[])))
        found, values = versioncards(cards, version, PixelListForm(axiscolumns))
    end
    #  The keyword of a card, which the messages say
    keyword(wcs::WCSCard) = cards[wcs.index].key
    lookup(name) = findfirst(wcs -> wcs.name == name && wcs.i == 0, found)

    #  The values that are numbers, strings, and integers, which have a default value if the value is not of the type
    function number(k, default)
        value = values[k]
        value isa Real && !(value isa Bool) && return Float64(value)
        @problem "$(keyword(found[k])) must be a floating-point number, but its value is $(repr(value)). It is read as $default."
        default
    end
    function text(k, default)
        value = values[k]
        value isa AbstractString && return String(strip(value))
        @problem "$(keyword(found[k])) must be a character string, but its value is $(repr(value)). It is read as $(repr(default))."
        default
    end
    #  (that of WCSAXESa, which is nothing if the value is not a whole number)
    function integer(k)
        value = values[k]
        value isa Integer && !(value isa Bool) && return value
        whole = wholenumber(value)
        @problem "$(keyword(found[k])) must be an integer, but its value is $(repr(value)). It is read as $(something(whole, "the number of axes of the keywords"))."
        whole
    end
    #  The value of a global keyword, or the default, with the deprecated keyword of the primary description if the keyword is not there
    function fromheader(name, convert, default; deprecated = nothing)
        k = lookup(name)
        if isnothing(k) && !isnothing(deprecated)
            k = lookup(deprecated)
            isnothing(k) || @warn "$deprecated is deprecated, and $name should be used instead (Table 22 of the standard)."
        end
        isnothing(k) ? default : convert(k, default)
    end

    #  The number of axes is WCSAXESa, or NAXIS and the largest axis that a keyword has (Sect. 8.2). The keywords of an axis that is more than WCSAXESa are
    #  not used
    k = lookup("WCSAXES")
    declared = isnothing(k) ? nothing : integer(k)
    if !isnothing(declared) && declared < 1
        @problem "WCSAXES$(version == ' ' ? "" : version) must be a positive integer (Sect. 8.2), but its value is $declared. It is read as the number of axes of the keywords."
        declared = nothing
    elseif !isnothing(declared) && declared > MAXAXES
        @problem "WCSAXES$(version == ' ' ? "" : version) must be at most $MAXAXES, the most axes that an array has, but its value is $declared. It is read as the number of axes of the keywords."
        declared = nothing
    end
    dimensions = if form isa ImageForm
        naxis(cards)
    elseif form isa BintableForm
        tabledimensions(cards, form.column)
    else
        length(axiscolumns)
    end
    #  (the number of a parameter, which PVi_ma and PSi_ma have as j, is not an axis)
    largest = maximum((wcs.name in ("PV", "PS") ? wcs.i : max(wcs.i, wcs.j) for wcs in found); init = 0)
    naxes = isnothing(declared) ? max(dimensions, largest) : Int(declared)
    #  WCSAXESa must precede the other keywords of the WCS (Sect. 8.2)
    if !isnothing(k) && any(wcs -> wcs.index < found[k].index, found)
        @problem "WCSAXES$(version == ' ' ? "" : version) must precede the other keywords of the WCS (Sect. 8.2), but keyword $(found[k].index) of the header follows $(count(wcs -> wcs.index < found[k].index, found)) of them. It is read as it is."
    end
    used(wcs::WCSCard) = max(wcs.i, wcs.name in ("PV", "PS") ? 0 : wcs.j) <= naxes
    for (m, wcs) in enumerate(found)
        used(wcs) || @problem "$(keyword(wcs)) has an axis that is more than the $naxes axes of the WCS (WCSAXES$(version == ' ' ? "" : version), Sect. 8.2). It is not used."
    end

    #  The keywords of the axes, whose values are default if the header does not have them
    ctype, cunit, cname = fill("", naxes), fill("", naxes), fill("", naxes)
    crpix, crval, cdelt = zeros(naxes), zeros(naxes), ones(naxes)
    crder, csyer, crota = zeros(naxes), zeros(naxes), zeros(naxes)
    pc = Matrix{Float64}(I, naxes, naxes)
    cd = nothing
    pv, ps = Dict{Tuple{Int, Int}, Float64}(), Dict{Tuple{Int, Int}, String}()
    #  The distortions of Paper IV: the code, the largest correction, and the parameters of each axis of the prior (CPDISja) and sequent (CQDISia) corrections
    phase = Dict{Tuple{Symbol, Int}, Float64}()
    codes, errors, parameters = Dict{Tuple{Symbol, Int}, String}(), Dict{Tuple{Symbol, Int}, Float64}(), Dict{Tuple{Symbol, Int}, Dict{String, Float64}}()
    for (m, wcs) in enumerate(found)
        used(wcs) || continue
        name, i, j = wcs.name, wcs.i, wcs.j
        if name == "CTYPE" ctype[i] = text(m, "")
        elseif name == "CUNIT" cunit[i] = text(m, "")
        elseif name == "CNAME" cname[i] = text(m, "")
        elseif name == "CRPIX" crpix[i] = number(m, 0.0)
        elseif name == "CRVAL" crval[i] = number(m, 0.0)
        elseif name == "CDELT"
            cdelt[i] = number(m, 1.0)
            iszero(cdelt[i]) && @problem "$(keyword(wcs)) must not be zero (Sect. 8.2). It is read as it is."
        elseif name == "CRDER" || name == "CSYER"
            value = number(m, 0.0)
            value < 0 && @problem "$(keyword(wcs)) must not be negative (Sect. 8.2), but its value is $value. It is read as it is."
            (name == "CRDER" ? crder : csyer)[i] = value
        elseif name in ("CZPHS", "CPERI")
            phase[(name == "CZPHS" ? :zero : :period, i)] = number(m, 0.0)
        elseif name == "CROTA"
            crota[i] = number(m, 0.0)
        elseif name == "PC"
            pc[i, j] = number(m, i == j ? 1.0 : 0.0)
        elseif name == "CD"
            isnothing(cd) && (cd = zeros(naxes, naxes))
            cd[i, j] = number(m, 0.0)
        elseif name == "PV"
            pv[(i, j)] = number(m, 0.0)
        elseif name == "PS"
            ps[(i, j)] = text(m, "")
        elseif name in ("CPDIS", "CQDIS")
            codes[(name == "CPDIS" ? :prior : :sequent, i)] = text(m, "")
        elseif name in ("CPERR", "CQERR")
            value = number(m, 0.0)
            value < 0 && @problem "$(keyword(wcs)) must not be negative (Paper IV, Sect. 2.5.3), but its value is $value. It is read as it is."
            errors[(name == "CPERR" ? :prior : :sequent, i)] = value
        elseif name in ("DP", "DQ")
            #  (a record-valued keyword, 'field-specifier: float', where the field is a name and indices that are separated by periods, Paper IV, Sect. 2.4.2)
            record = values[m] isa AbstractString ? match(r"^\s*([A-Za-z_][A-Za-z0-9_]*(?:\.[A-Za-z0-9_]+)*)\s*:\s*(\S+)\s*$", values[m]) : nothing
            parsed = isnothing(record) ? nothing : tryparse(Float64, replace(record[2], r"[dD]" => "E"))
            if isnothing(parsed)
                @problem "$(keyword(wcs)) must be a record-valued keyword, 'field-specifier: float' (Paper IV, Sect. 2.4.2), but its value is $(repr(values[m])). It is not used."
            else
                get!(parameters, (name == "DP" ? :prior : :sequent, i), Dict{String, Float64}())[record[1]] = parsed
            end
        end
    end
    distortions = Dict{Tuple{Symbol, Int}, WCSDISTORTION}()
    for key in sort!(collect(union(keys(codes), keys(errors), keys(parameters))))
        if !haskey(codes, key)
            @problem "The WCS of version $(repr(version)) has the $(key[1] == :prior ? "CPERR or DP" : "CQERR or DQ")$(key[2]) keywords of a distortion, but not $(key[1] == :prior ? "CPDIS" : "CQDIS")$(key[2]), " *
                "which gives its code (Paper IV, Sect. 2.4.1). They are not used."
        else
            distortions[key] = (code = codes[key], error = get(errors, key, nothing), parameters = get(parameters, key, Dict{String, Float64}()))
        end
    end
    keywords = Set(wcs.name for wcs in found)
    #  The matrices are one form: CDi_ja, or PCi_ja, which CROTAi, PVi_ma, and PSi_ma do not accompany (Sect. 8.2, Table 22)
    if !isnothing(cd) && "PC" in keywords
        @problem "The WCS of version $(repr(version)) has CDi_j$(version == ' ' ? "" : version) and PCi_j$(version == ' ' ? "" : version) keywords, but they are alternative forms of the " *
            "matrix, which must not appear together (Sect. 8.2). The CD form is used."
    end
    if "CROTA" in keywords
        @warn "CROTAi is deprecated, and the PCi_j or CDi_j keywords should be used instead (Sect. 8.2)."
        ("PC" in keywords || "PV" in keywords || "PS" in keywords) && @problem "CROTAi must not be used with the PCi_j, PVi_m, or PSi_m keywords (Sect. 8.2, Table 22). It is read as it is."
    end
    for (name, matrix) in (("PC", pc), ("CD", cd))
        if !isnothing(matrix) && (name == "CD" || name in keywords) && naxes > 0 && !(abs(det(matrix)) > 0)
            @problem "The $(name)i_j$(version == ' ' ? "" : version) matrix must not be singular (Sect. 8.2), but its determinant is $(det(matrix)). It is read as it is."
        end
    end

    #  An image has at most one time axis (Sect. 9.8.2)
    axes = timeaxes((; ctype))
    form isa PixelListForm && (form = PixelListForm(axiscolumns, ctype))
    !(form isa PixelListForm) && length(axes) > 1 && @problem "The WCS of version $(repr(version)) has the time axes $(join(axes, ", ", " and ")), but an image has at most one time axis (Sect. 9.8.2). " *
        "It is read as it is."

    #  The keywords of the description
    name = fromheader("WCSNAME", text, "")
    lonpole = fromheader("LONPOLE", number, nothing)
    latpole = fromheader("LATPOLE", number, nothing)
    equinox = fromheader("EQUINOX", number, nothing; deprecated = "EPOCH")
    !isnothing(equinox) && equinox < 0 && @problem "EQUINOX$(version == ' ' ? "" : version) must not be negative (Sect. 8.3), but its value is $equinox. It is read as it is."
    radesys = fromheader("RADESYS", text, nothing; deprecated = "RADECSYS")
    if isnothing(radesys)
        #  The reference frame is FK4 before 1984, FK5 after it, and ICRS if the equinox is not given (Sect. 8.3)
        radesys = isnothing(equinox) ? "ICRS" : equinox < 1984 ? "FK4" : "FK5"
    elseif !(radesys in WCSRADESYS)
        @problem "RADESYS$(version == ' ' ? "" : version) must be one of $(join(WCSRADESYS, ", ", ", or ")) (Table 24 of the standard), but its value is $(repr(radesys)). It is read as it is."
    end
    #  The equinox is 1950.0 for FK4 and FK4-NO-E, and 2000.0 for FK5, if it is not given (Calabretta & Greisen 2002, Sect. 3.1)
    isnothing(equinox) && (equinox = radesys in ("FK4", "FK4-NO-E") ? 1950.0 : radesys == "FK5" ? 2000.0 : nothing)
    restfrq = fromheader("RESTFRQ", number, nothing; deprecated = "RESTFREQ")
    restwav = fromheader("RESTWAV", number, nothing)
    specsys = fromheader("SPECSYS", text, nothing)
    ssysobs = fromheader("SSYSOBS", text, "TOPOCENT")
    ssyssrc = fromheader("SSYSSRC", text, nothing)
    #  The coordinate types of AIPS are those of the standard with `standard = :cfitsio` (see `translate!`)
    if accepting(governing())
        frame = translate!(ctype, pv, crval, get(cards, "VELREF", nothing))
        isnothing(specsys) && (specsys = frame)
    end
    for (key, value, allowed) in (("SPECSYS", specsys, WCSSPECSYS), ("SSYSOBS", ssysobs, WCSSPECSYS),
        ("SSYSSRC", ssyssrc, filter(!=("SOURCE"), WCSSPECSYS)))
        isnothing(value) || value in allowed || @problem "$key$(version == ' ' ? "" : version) must be one of $(join(allowed, ", ", ", or ")) (Table 27 of the standard), " *
            "but its value is $(repr(value)). It is read as it is."
    end
    velosys = fromheader("VELOSYS", number, nothing)
    zsource = fromheader("ZSOURCE", number, nothing)
    velangl = fromheader("VELANGL", number, 90.0)
    dverr = fromheader("DVERR", number, nothing)

    #  The keywords of the observation, which do not have the version code
    function unversioned(keyword, convert, default)
        #  (the keywords of the observation of a table have the column, DOBSn, MJDOBn, DAVGn, MJDAn, OBSGXn, OBSGYn, and OBSGZn, and the others are those of the header)
        k = findfirst(card -> card.key == key(form, keyword, 0, 0, ' '), cards)
        isnothing(k) && (k = findfirst(card -> card.key == keyword, cards))
        isnothing(k) && return default
        value = joinvalue(cards, k)
        if convert === Float64
            value isa Real && !(value isa Bool) && return Float64(value)
            @problem "$keyword must be a floating-point number, but its value is $(repr(value)). It is not used."
        else
            value isa AbstractString && return String(strip(value))
            @problem "$keyword must be a character string, but its value is $(repr(value)). It is not used."
        end
        default
    end
    obsgeo = (unversioned("OBSGEO-X", Float64, nothing), unversioned("OBSGEO-Y", Float64, nothing), unversioned("OBSGEO-Z", Float64, nothing))
    obsgeo = any(isnothing, obsgeo) ? nothing : obsgeo
    #  (and the keywords of the SIP convention, whose orders are integers)
    sip = Dict{String, Float64}()
    for (k, card) in enumerate(cards)
        occursin(WCSSIPPATTERN, card.key) || continue
        value = joinvalue(cards, k)
        if !(value isa Real) || value isa Bool || (endswith(card.key, "_ORDER") && !isinteger(value))
            @problem "$(card.key) must be $(endswith(card.key, "_ORDER") ? "an integer" : "a floating-point number") (SIP convention), but its value is $(repr(value)). It is not used."
        else
            sip[card.key] = Float64(value)
        end
    end
    #  (and the cards of the WAT convention, whose strings are not stripped, since the cards of a string join without anything between them)
    wat = Dict{Tuple{Int, Int}, String}()
    for (k, card) in enumerate(cards)
        key = watkey(card.key)
        isnothing(key) && continue
        value = joinvalue(cards, k)
        value isa AbstractString ? (wat[key] = String(value)) : @problem "$(card.key) must be a character string (WAT convention), but its value is $(repr(value)). It is not used."
    end
    #  (and the global time keywords of Sect. 9)
    #  (of a table, the keywords of the column of the time axis, which is the column of the image or the first time axis of the pixel list)
    time = readtime(cards, message -> @problem message; form)
    dateobs = unversioned("DATE-OBS", String, nothing)
    mjdobs = unversioned("MJD-OBS", Float64, nothing)
    #  The MJD-OBS is that of DATE-OBS if it is not given (Sect. 8.3)
    isnothing(mjdobs) && !isnothing(dateobs) && (mjdobs = datetomjd(dateobs))

    (; version, name, naxes, columns = form isa BintableForm ? [form.column] : axiscolumns, ctype, cunit, cname, crpix, crval, cdelt, crder, csyer, crota, pc, cd, pv, ps, sip, wat, distortions, lonpole, latpole, radesys, equinox, restfrq, restwav, specsys, ssysobs, ssyssrc, velosys, zsource, velangl, dverr, obsgeo, mjdobs, dateobs,
        mjdavg = unversioned("MJD-AVG", Float64, nothing), dateavg = unversioned("DATE-AVG", String, nothing), time, phase)
end

#  The Modified Julian Date of a date of the standard, 'yyyy-mm-dd' or 'yyyy-mm-ddThh:mm:ss[.sss]' (Sect. 9.1.1), which the Gregorian calendar gives, or `nothing`
#  if the text is not one (the old format, 'dd/mm/yy', is not read)
function datetomjd(text::AbstractString)
    m = match(r"^\s*([+-]?\d{4,})-(\d\d)-(\d\d)(?:T(\d\d):(\d\d):(\d\d(?:\.\d*)?))?\s*$", text)
    isnothing(m) && return nothing
    year, month, day = parse(Int, m[1]), parse(Int, m[2]), parse(Int, m[3])
    (1 <= month <= 12 && 1 <= day <= 31) || return nothing
    #  The days since the epoch of the Modified Julian Date (the Gregorian calendar, with the year from March)
    a = month <= 2 ? 1 : 0
    y, mm = year + 4800 - a, month + 12a - 3
    jdn = day + (153mm + 2) ÷ 5 + 365y + fld(y, 4) - fld(y, 100) + fld(y, 400) - 32045
    fraction = isnothing(m[4]) ? 0.0 : (parse(Int, m[4]) + parse(Int, m[5]) / 60 + parse(Float64, m[6]) / 3600) / 24
    Float64(jdn - 2400001) + fraction
end

#  The time scales that cannot be in the alternative descriptions of one image (Sect. 9.8.2): TDB and TCB, which are not linear in the others, cannot be combined with TAI, TT, UT1,
#  UTC, GPS, and their synonyms (the first nine of Table 30, except ET, which the standard says may be specified with TDB, and TCG, which is linear in TT), and LOCAL is by itself
const WCSTIMETERRESTRIAL = ["TAI", "IAT", "TT", "TDT", "UT1", "UTC", "GMT", "GPS", "TCG"]
const WCSTIMEDYNAMICAL = ["TDB", "TCB"]

function verifytimescales(scales::AbstractVector{<:Pair{Char, String}})
    conflict(a, b) = a != b && (a == "LOCAL" || b == "LOCAL" || (a in WCSTIMEDYNAMICAL && b in WCSTIMETERRESTRIAL) || (b in WCSTIMEDYNAMICAL && a in WCSTIMETERRESTRIAL))
    for (j, (version, scale)) in enumerate(scales), (other, otherscale) in scales[j+1:end]
        conflict(scale, otherscale) && @problem "The WCS of version $(repr(version)) has the time scale $scale, and that of version $(repr(other)) has $otherscale, but the time scales " *
            "TDB and TCB cannot be combined with the others, and LOCAL is by itself, in the alternative descriptions of an image (Sect. 9.8.2). It is read as it is."
    end
    nothing
end

#  The WCS keywords of a header are verified when the header is read, which warns, and written, which is an error unless the check is turned off (see `problem`).
#  A description that is an alternative to the primary description is specified only if the primary description is (Sect. 8.2.1).
function verifywcs(cards::Cards)
    versions = wcsversions(cards)
    if isempty(versions)
        verifytime(cards)
        return cards
    end
    scales = Pair{Char, String}[]
    for version in versions
        keywords = wcskeywords(cards, version)
        for i in timeaxes((; keywords.ctype))
            scale = timescale(keywords.ctype[i])
            scale == "TIME" && (scale = timescale(get(keywords.time, "TIMESYS", "UTC")))
            isnothing(scale) || push!(scales, version => scale)
        end
    end
    verifytimescales(scales)
    if ' ' ∉ versions
        @problem "The header has the WCS of version $(join(repr.(versions), ", ", " and ")), but an alternative description must not be specified unless " *
            "the primary description is also specified (Sect. 8.2.1). It is read as it is."
    end
    cards
end
