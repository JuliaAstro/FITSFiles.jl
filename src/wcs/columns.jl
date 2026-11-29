####    The WCS keywords of the columns of a table (Sect. 8.2, Table 22 of the standard, and Table 2 of Paper I)

#  The image of an array in the cell of a column of a binary table, and the list of the pixels in the columns of a binary or ASCII table, have the keywords of an image with other
#  names: the axis is a prefix of the keyword and the column n the suffix for the first, so `1CRVL3` is CRVAL1 of the image of column 3, and a keyword of the list refers to the
#  column and not to the axis, so `TCRVL3` is CRVAL of the axis of column 3. The names have at most eight characters, so the version code replaces a letter of a keyword of an
#  alternative description (`1CRV3A`). The keywords of the cells that differ from row to row (the Green Bank convention) and the cross references of the columns are not read. The time keywords of a column are the
#  reference position and direction, TRPOSn and TRDIRn, which override TREFPOS and TREFDIR, and the zero point and period of a phase axis (Sect. 9.6).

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

#  The keywords of the description that are shared by the two forms, since the name of a keyword is the same
tableglobal(key::AbstractString, index::Integer) = begin
    m = match(TABLEGLOBALPATTERN, key)
    isnothing(m) ? nothing : WCSCard(first(name for (name, short) in TABLEGLOBALKEYS if short == m[1]), 0, 0, versioncode(m[3]), index, parse(Int, m[2]))
end

#  The WCS keyword of a card of the image in the column of a binary table, with the column as `column`, or `nothing` if the key is not one
function bintablecard(key::AbstractString, index::Integer)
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
    tableglobal(key, index)
end

#  The WCS keyword of a card of the pixel list, where the columns are the axes
function pixellistcard(key::AbstractString, index::Integer)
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
        wcs = bintablecard(card.key, index)
        isnothing(wcs) || wcs.name in shared || push!(get!(images, wcs.column, Set{Char}()), wcs.version)
        wcs = pixellistcard(card.key, index)
        isnothing(wcs) || wcs.name in shared || push!(pixels, wcs.version)
    end
    images, pixels
end

#  The WCS of a version in a form, which cannot be made if it has a problem of the keywords that the transformation needs, as for an image: a warning that says why, and is not used
function columnwcs(cards::Cards, version::Char, form::Symbol, column::Integer, label::AbstractString)
    try
        keywords = Logging.with_logger(Logging.NullLogger()) do
            wcskeywords(cards, version; form, column)
        end
        forward, backward = transforms(keywords)
        WCS(values(keywords)..., forward, backward)
    catch e
        e isa InterruptException && rethrow()
        message = e isa ArgumentError ? e.msg : sprint(showerror, e)
        @warn "The WCS of version $(repr(version)) of $label cannot be made: $message$(endswith(message, '.') ? "" : ".") It is not used."
        nothing
    end
end

#  The WCSs of a table: those of the pixel list, whose keys are `default` and the letters of the versions, and those of the image of each column of a binary table, whose key is the
#  name of the column (TTYPEn, or `column` and its number if it has none), which is a `NamedTuple` of the versions in the same way. The WCSs of a table are read from the cards
#  as they are, and are not given.
function makecolumnwcs(cards::Cards, given)
    isempty(given) || throw(ArgumentError("The WCSs of the columns of a table cannot be given to the HDU: its keywords have the column numbers (Sect. 8.2)."))
    images, pixels = columnversions(cards)
    made = Pair{Symbol, Any}[]
    for version in sort!(collect(pixels))
        wcs = columnwcs(cards, version, :pixellist, 0, "the pixel list")
        isnothing(wcs) || push!(made, wcskey(version) => wcs)
    end
    for column in sort!(collect(keys(images)))
        name = strip(string(get(cards, "TTYPE$column", "")))
        label = isempty(name) ? "column$column" : name
        versions = Pair{Symbol, WCS}[]
        for version in sort!(collect(images[column]))
            wcs = columnwcs(cards, version, :bintable, column, "the column $label")
            isnothing(wcs) || push!(versions, wcskey(version) => wcs)
        end
        isempty(versions) || push!(made, Symbol(label) => (; versions...))
    end
    (; made...)
end

#  The WCSs of an HDU of a type: those of the keywords of an image, or those of the columns of a table
makewcs(::Type{S}, cards::Cards, given = ()) where S = (S === Table || S === Bintable) ? makecolumnwcs(cards, given) : makewcs(cards, given)
