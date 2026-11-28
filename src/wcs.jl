####    World-coordinate system keywords (Sect. 8 of the standard)

#  The keywords of the description of a world-coordinate system (WCS) of an array are read from the header of the HDU, with the default values of
#  the standard, for each version of the description. They are the keywords of Table 22 of the standard for an image, which has the keywords
#  with the version code (an alternative description has a letter from A to Z appended to its keywords, and the primary description has none).
#  The keywords are the input of the transformation from the pixel coordinates to the world coordinates, which is made from them by another package.

#  The keywords of an axis: CTYPEia, CUNITia, CRVALia, CDELTia, CRPIXja, CNAMEia, CRDERia, and CSYERia (Sect. 8.2)
const WCSAXISPATTERN = r"^(CTYPE|CUNIT|CRVAL|CDELT|CRPIX|CNAME|CRDER|CSYER)([1-9]\d?)([A-Z]?)$"
#  The keywords of a matrix and of the parameters: PCi_ja and CDi_ja, which have the pixel and world axes, and PVi_ma and PSi_ma, which have the
#  axis and the number of the parameter, which is from 0 to 99 (Sect. 8.2)
const WCSMATRIXPATTERN = r"^(PC|CD)([1-9]\d?)_([1-9]\d?)([A-Z]?)$"
const WCSPARAMETERPATTERN = r"^(PV|PS)([1-9]\d?)_(0|[1-9]\d?)([A-Z]?)$"
#  The keywords of the description: WCSAXESa, WCSNAMEa, LONPOLEa, LATPOLEa, EQUINOXa, RADESYSa (Sect. 8.3), and RESTFRQa, RESTWAVa, SPECSYSa,
#  SSYSOBSa, SSYSSRCa, VELOSYSa, ZSOURCEa, and VELANGLa (Sect. 8.4)
const WCSGLOBALPATTERN = r"^(WCSAXES|WCSNAME|LONPOLE|LATPOLE|EQUINOX|RADESYS|RESTFRQ|RESTWAV|SPECSYS|SSYSOBS|SSYSSRC|VELOSYS|ZSOURCE|VELANGL)([A-Z]?)$"
#  CROTAi has no version code. It is deprecated (Sect. 8.2).
const WCSROTATIONPATTERN = r"^CROTA([1-9]\d?)$"

#  The deprecated keywords that other keywords replace (Table 22), which are read for the primary description: the keyword => its replacement
const WCSDEPRECATED = ["EPOCH" => "EQUINOX", "RADECSYS" => "RADESYS", "RESTFREQ" => "RESTFRQ"]

#  The values of RADESYSa (Table 24), and of SPECSYSa, SSYSOBSa, and SSYSSRCa (Table 27)
const WCSRADESYS = ["ICRS", "FK5", "FK4", "FK4-NO-E", "GAPPT"]
const WCSSPECSYS = ["TOPOCENT", "GEOCENTR", "BARYCENT", "HELIOCEN", "LSRK", "LSRD", "GALACTOC", "LOCALGRP", "CMBDIPOL", "SOURCE"]

"""
    WCSKeywords(hdu::HDU, version = ' ')
    WCSKeywords(cards, version = ' ')

The keywords of the world-coordinate system (WCS) of an HDU, or of a vector of cards, with the default values of the standard (Sect. 8). The
`version` is the version code of the description: a blank for the primary description, and a letter from `'A'` to `'Z'` for an alternative
description (Sect. 8.2.1). [`wcsversions`](@ref) gives the versions that a header has.

A header is always read: a value that is not of its type, e.g., a CRPIX that is a string, is a warning, and the keyword has its default value, and a
value that does not satisfy the standard, e.g., a CDELT of 0, is a warning, and is read as it is. A WCS that is written is checked in the same way
(`check = false` to `write` writes it as it is).

The fields are:

- `version`, `name` (WCSNAMEa, default `""`), and `naxes`, the number of axes of the WCS (WCSAXESa, default NAXIS or the largest index of the
  keywords, which is more than the number of axes of the array when the WCS has more)
- `ctype`, `cunit`, and `cname`, the strings of each axis (`""` if there is none), `crpix`, the reference pixel of each pixel axis (default 0.0), `crval`,
  the world coordinate of the reference point of each axis (default 0.0), `cdelt`, the increment of each axis (default 1.0), `crder` and `csyer`, the
  random and systematic errors of each axis (default 0.0), and `crota`, the rotation of each axis (default 0.0), which is deprecated and is read for the
  primary description only
- `pc`, the linear-transformation matrix of the pixel axes to the intermediate-coordinate axes (default the identity), and `cd`, the matrix that has the
  scale, which is `nothing` if the header does not have a CDi_ja keyword, and has zeros for the elements that it does not have if it does; the
  header is in the CDi_ja form if there is one and in the PCi_ja form otherwise (see [`linearmatrix`](@ref))
- `pv` and `ps`, the numeric and string parameters of the axes, whose keys are the tuples of the axis and the number of the parameter
- `lonpole` and `latpole`, which are `nothing` if the header does not have them, since their default values depend on the projection, `radesys`, which
  is ICRS if the header has neither a RADESYS nor an EQUINOX, and FK4 or FK5 for an EQUINOX before or after 1984, and `equinox`, which is 1950.0 for FK4 and
  FK4-NO-E, and 2000.0 for FK5, if it is not given, and `nothing` for the other systems
- `restfrq` and `restwav`, `specsys`, `ssysobs` (default `"TOPOCENT"`), `ssyssrc`, `velosys`, `zsource`, and `velangl` (default 90.0) of a spectral
  axis (Sect. 8.4), and `obsgeo`, the position of the observation, `mjdobs` and `dateobs`, and `mjdavg` and `dateavg`, which are `nothing` if they
  are not given, except for `mjdobs`, which is that of `dateobs` if the header has a DATE-OBS only (Sect. 8.3)

A keyword that is deprecated, i.e., CROTAi, EPOCH, RADECSYS, and RESTFREQ, is read for the primary description, with a warning, since a new FITS file
should not have it. A keyword that has an axis whose number is more than WCSAXESa is not used.
"""
struct WCSKeywords
    version::Char
    name::String
    naxes::Int
    ctype::Vector{String}
    cunit::Vector{String}
    cname::Vector{String}
    crpix::Vector{Float64}
    crval::Vector{Float64}
    cdelt::Vector{Float64}
    crder::Vector{Float64}
    csyer::Vector{Float64}
    crota::Vector{Float64}
    pc::Matrix{Float64}
    cd::Union{Matrix{Float64}, Nothing}
    pv::Dict{Tuple{Int, Int}, Float64}
    ps::Dict{Tuple{Int, Int}, String}
    lonpole::Union{Float64, Nothing}
    latpole::Union{Float64, Nothing}
    radesys::String
    equinox::Union{Float64, Nothing}
    restfrq::Union{Float64, Nothing}
    restwav::Union{Float64, Nothing}
    specsys::Union{String, Nothing}
    ssysobs::String
    ssyssrc::Union{String, Nothing}
    velosys::Union{Float64, Nothing}
    zsource::Union{Float64, Nothing}
    velangl::Float64
    obsgeo::Union{NTuple{3, Float64}, Nothing}
    mjdobs::Union{Float64, Nothing}
    dateobs::Union{String, Nothing}
    mjdavg::Union{Float64, Nothing}
    dateavg::Union{String, Nothing}
end

function Base.show(io::IO, wcs::WCSKeywords)
    print(io, "WCSKeywords(version ", repr(wcs.version), ", ", wcs.naxes, " axes: ", join(repr.(wcs.ctype), ", "), ")")
end

#  A card of a WCS keyword: the name of the keyword, the axes i and j (0 if it has none), the version, and the index of the card
struct WCSCard
    name::String
    i::Int
    j::Int
    version::Char
    index::Int
end

#  The version code of the text of a pattern, which is a blank if it has none
versioncode(text::AbstractString) = isempty(text) ? ' ' : first(text)

#  The WCS keyword of a card, or `nothing` if the key is not one (the tables of a binary table, which have other names, are not read)
function wcscard(key::AbstractString, index::Integer)
    m = match(WCSAXISPATTERN, key)
    isnothing(m) || return WCSCard(m[1], parse(Int, m[2]), 0, versioncode(m[3]), index)
    m = match(WCSMATRIXPATTERN, key)
    isnothing(m) || return WCSCard(m[1], parse(Int, m[2]), parse(Int, m[3]), versioncode(m[4]), index)
    m = match(WCSPARAMETERPATTERN, key)
    isnothing(m) || return WCSCard(m[1], parse(Int, m[2]), parse(Int, m[3]), versioncode(m[4]), index)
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
the letters `'A'` to `'Z'` of the alternative descriptions (Sect. 8.2.1). [`WCSKeywords`](@ref) reads a version.
"""
function wcsversions(cards::Cards)
    versions = Set{Char}()
    for (index, card) in enumerate(cards)
        wcs = wcscard(card.key, index)
        isnothing(wcs) || push!(versions, wcs.version)
    end
    sort!(collect(versions))
end
wcsversions(hdu::HDU) = wcsversions(getfield(hdu, :cards))

WCSKeywords(hdu::HDU, version::Char = ' ') = WCSKeywords(getfield(hdu, :cards), version)

function WCSKeywords(cards::Cards, version::Char = ' ')
    (version == ' ' || 'A' <= version <= 'Z') || throw(ArgumentError(
        "The version of a WCS is a blank, for the primary description, or a letter from A to Z, but it is $(repr(version)) (Sect. 8.2.1)."))
    #  The cards of the version, with their values
    found = WCSCard[]
    values = Any[]
    for (index, card) in enumerate(cards)
        wcs = wcscard(card.key, index)
        if !isnothing(wcs) && wcs.version == version
            push!(found, wcs)
            push!(values, joinvalue(cards, index))
        end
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
    function integer(k, default)
        value = values[k]
        value isa Integer && !(value isa Bool) && return Int(value)
        @problem "$(keyword(found[k])) must be an integer, but its value is $(repr(value)). It is read as $default."
        default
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
    declared = isnothing(k) ? nothing : integer(k, 0)
    if !isnothing(declared) && declared < 1
        @problem "WCSAXES$(version == ' ' ? "" : version) must be a positive integer (Sect. 8.2), but its value is $declared. It is read as the number of axes of the keywords."
        declared = nothing
    end
    naxis = findfirst(card -> card.key == "NAXIS", cards)
    naxis = isnothing(naxis) ? 0 : (v = joinvalue(cards, naxis); v isa Integer && !(v isa Bool) ? Int(v) : 0)
    #  (the number of a parameter, which PVi_ma and PSi_ma have as j, is not an axis)
    largest = maximum((wcs.name in ("PV", "PS") ? wcs.i : max(wcs.i, wcs.j) for wcs in found); init = 0)
    naxes = isnothing(declared) ? max(naxis, largest) : declared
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
    for (key, value, allowed) in (("SPECSYS", specsys, WCSSPECSYS), ("SSYSOBS", ssysobs, WCSSPECSYS),
        ("SSYSSRC", ssyssrc, filter(!=("SOURCE"), WCSSPECSYS)))
        isnothing(value) || value in allowed || @problem "$key$(version == ' ' ? "" : version) must be one of $(join(allowed, ", ", ", or ")) (Table 27 of the standard), " *
            "but its value is $(repr(value)). It is read as it is."
    end
    velosys = fromheader("VELOSYS", number, nothing)
    zsource = fromheader("ZSOURCE", number, nothing)
    velangl = fromheader("VELANGL", number, 90.0)

    #  The keywords of the observation, which do not have the version code
    function unversioned(key, convert, default)
        k = findfirst(card -> card.key == key, cards)
        isnothing(k) && return default
        value = joinvalue(cards, k)
        if convert === Float64
            value isa Real && !(value isa Bool) && return Float64(value)
            @problem "$key must be a floating-point number, but its value is $(repr(value)). It is not used."
        else
            value isa AbstractString && return String(strip(value))
            @problem "$key must be a character string, but its value is $(repr(value)). It is not used."
        end
        default
    end
    obsgeo = (unversioned("OBSGEO-X", Float64, nothing), unversioned("OBSGEO-Y", Float64, nothing), unversioned("OBSGEO-Z", Float64, nothing))
    obsgeo = any(isnothing, obsgeo) ? nothing : obsgeo
    dateobs = unversioned("DATE-OBS", String, nothing)
    mjdobs = unversioned("MJD-OBS", Float64, nothing)
    #  The MJD-OBS is that of DATE-OBS if it is not given (Sect. 8.3)
    isnothing(mjdobs) && !isnothing(dateobs) && (mjdobs = datetomjd(dateobs))

    WCSKeywords(version, name, naxes, ctype, cunit, cname, crpix, crval, cdelt, crder, csyer, crota, pc, cd, pv, ps, lonpole, latpole,
        radesys, equinox, restfrq, restwav, specsys, ssysobs, ssyssrc, velosys, zsource, velangl, obsgeo, mjdobs, dateobs,
        unversioned("MJD-AVG", Float64, nothing), unversioned("DATE-AVG", String, nothing))
end

"""
    linearmatrix(wcs::WCSKeywords)

The matrix of the linear transformation of the pixel coordinates `p` to the intermediate world coordinates `x`, which is `x = M (p - r)` for the
reference pixel `r` (`crpix`) (Eqs. 9 to 11 of the standard): the `cd` matrix, which has the scale, if the keywords are in the CDi_ja form, and the product of
`cdelt` and the `pc` matrix, `M[i, j] = cdelt[i] pc[i, j]`, if they are in the PCi_ja form.
"""
linearmatrix(wcs::WCSKeywords) = isnothing(wcs.cd) ? wcs.cdelt .* wcs.pc : copy(wcs.cd)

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
    jdn = day + (153mm + 2) ÷ 5 + 365y + y ÷ 4 - y ÷ 100 + y ÷ 400 - 32045
    fraction = isnothing(m[4]) ? 0.0 : (parse(Int, m[4]) + parse(Int, m[5]) / 60 + parse(Float64, m[6]) / 3600) / 24
    Float64(jdn - 2400001) + fraction
end

#  The WCS keywords of a header are verified when the header is read, which warns, and written, which is an error unless the check is turned off (see `problem`).
#  A description that is an alternative to the primary description is specified only if the primary description is (Sect. 8.2.1).
function verifywcs(cards::Cards)
    versions = wcsversions(cards)
    isempty(versions) && return cards
    for version in versions
        WCSKeywords(cards, version)
    end
    if ' ' ∉ versions
        @problem "The header has the WCS of version $(join(repr.(versions), ", ", " and ")), but an alternative description must not be specified unless " *
            "the primary description is also specified (Sect. 8.2.1). It is read as it is."
    end
    cards
end
