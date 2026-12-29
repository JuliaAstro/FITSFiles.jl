#  The time keywords (Sect. 9 of the standard, and Rots et al. 2015, Paper VII): the time scale, the reference time, position, and direction, the time unit, errors, and the global
#  times of an observation, which have no axis or version code, and the zero point and period of a phase axis, which have. The time axis of an image is linear (Sect. 9.8.2), whose
#  world coordinate is the elapsed time since the reference time, in CUNITia, or the unit of TIMEUNIT, so the transformation is that of a linear axis.

#  The global time keywords, and the type of their values: a character string, a floating-point number, or an integer. The keywords that are in the fields of the WCS, DATE-OBS,
#  MJD-OBS, DATE-AVG, MJD-AVG, and OBSGEO-X, -Y, and -Z, are not here.
const WCSTIMEKEYWORDS = Dict("TIMESYS" => String, "DATEREF" => String, "TREFPOS" => String, "TREFDIR" => String, "PLEPHEM" => String, "TIMEUNIT" => String, "DATE-BEG" => String,
    "DATE-END" => String, "OBSORBIT" => String, "MJDREF" => Float64, "JDREF" => Float64, "MJDREFI" => Int, "MJDREFF" => Float64, "JDREFI" => Int, "JDREFF" => Float64,
    "TIMEOFFS" => Float64, "TIMSYER" => Float64, "TIMRDER" => Float64, "TIMEDEL" => Float64, "TIMEPIXR" => Float64, "MJD-BEG" => Float64, "MJD-END" => Float64, "TSTART" => Float64,
    "TSTOP" => Float64, "XPOSURE" => Float64, "TELAPSE" => Float64, "JEPOCH" => Float64, "BEPOCH" => Float64, "OBSGEO-B" => Float64, "OBSGEO-L" => Float64, "OBSGEO-H" => Float64)

#  The order in which they are written
const WCSTIMEORDER = ["TIMESYS", "MJDREF", "MJDREFI", "MJDREFF", "JDREF", "JDREFI", "JDREFF", "DATEREF", "TREFPOS", "TREFDIR", "PLEPHEM", "TIMEUNIT", "TIMEOFFS", "TIMSYER", "TIMRDER",
    "TIMEDEL", "TIMEPIXR", "DATE-BEG", "DATE-END", "MJD-BEG", "MJD-END", "TSTART", "TSTOP", "XPOSURE", "TELAPSE", "JEPOCH", "BEPOCH", "OBSGEO-B", "OBSGEO-L", "OBSGEO-H", "OBSORBIT"]

#  The time scales of Table 30, which are the values of CTYPEia of a time axis, with TIME, and the first three characters of the reference positions of Table 31, which are the
#  only significant ones, and the units of Table 34
const WCSTIMESCALES = ["TAI", "TT", "TDT", "ET", "IAT", "UT1", "UTC", "GMT", "GPS", "TCG", "TCB", "TDB", "LOCAL"]
const WCSTIMEPOSITIONS = ["TOP", "GEO", "BAR", "REL", "CUS", "HEL", "GAL", "EMB", "MER", "VEN", "MAR", "JUP", "SAT", "URA", "NEP"]
const WCSTIMEUNITS = ["s", "d", "a", "cy", "min", "h", "yr", "ta", "Ba"]

#  The time reference direction is the names of the longitude and latitude (Sect. 9.2.4)
const WCSTIMEDIRECTION = r"^[^,]+,[^,]+$"
#  The Julian Date of the Modified Julian Date 0
const WCSMJDZERO = 2400000.5
#  The two forms of the coordinates of the observatory, of which a header has one (Sect. 9.2.3)
const WCSGEOCENTRIC = ["OBSGEO-X", "OBSGEO-Y", "OBSGEO-Z"]
const WCSGEODETIC = ["OBSGEO-B", "OBSGEO-L", "OBSGEO-H"]
#  The numbers of Table 35 that are fields of a WCS
const WCSTIMENUMBERS = [WCSGEOCENTRIC; "MJD-OBS"; "MJD-AVG"]

#  The time scale of a coordinate type, which is one of Table 30 with a realization in parentheses that may follow it, e.g., TT(TAI), or TIME, which is the time scale of
#  TIMESYS, or `nothing` if it is not a time axis
function timescale(ctype::AbstractString)
    scale = uppercase(strip(first(split(ctype, '('))))
    scale == "TIME" || scale in WCSTIMESCALES ? scale : nothing
end

"""
    timeaxes(wcs::WCS)

The axes of a [`WCS`](@ref) that are time axes, whose `CTYPE` is `TIME` or one of the time scales of Table 30 of the standard, e.g., `UTC` or `TT`, and may have a
realization in parentheses (Sect. 9.2.1). An image has at most one.
"""
timeaxes(wcs::Union{WCS, NamedTuple}) = [i for (i, ctype) in enumerate(wcs.ctype) if !isnothing(timescale(ctype))]

"""
    timereference(wcs::WCS)

The reference time of the time keywords of a [`WCS`](@ref) in Modified Julian Date, as the integer part and the fractional part, so that the precision is not lost (Sect. 9.2.2):
`MJDREF`, or `MJDREFI` and `MJDREFF`, if the WCS has them, else `JDREF`, or `JDREFI` and `JDREFF`, else `DATEREF`, else 0.0. Both parts have precedence over the single
value, and the single value over one part. The time offset TIMEOFFS is not added.
"""
function timereference(wcs::Union{WCS, NamedTuple})
    time = wcs.time
    #  The terms that add up to the reference time of the single value, or of the integer and fractional parts
    function terms(single, integer, fraction)
        haskey(time, single) && !(haskey(time, integer) && haskey(time, fraction)) && return (Float64(time[single]),)
        haskey(time, integer) || haskey(time, fraction) ? (get(time, integer, 0.0), get(time, fraction, 0.0)) : nothing
    end
    mjd = terms("MJDREF", "MJDREFI", "MJDREFF")
    if isnothing(mjd)
        jd = terms("JDREF", "JDREFI", "JDREFF")
        isnothing(jd) || (mjd = (jd..., -WCSMJDZERO))
    end
    if isnothing(mjd) && haskey(time, "DATEREF")
        date = datetomjd(time["DATEREF"])
        isnothing(date) || (mjd = (date,))
    end
    isnothing(mjd) && return (0, 0.0)
    #  (the integer and fractional parts of the terms are added apart, so that the precision is not lost)
    fraction = sum(term - floor(term) for term in mjd)
    sum(term -> floor(Int, term), mjd) + floor(Int, fraction), fraction - floor(fraction)
end

#  The time keywords of the cards that have them, with the problems that they have in an image (Sect. 9). The keywords of a table, which has the form of a column, are those of the column
#  of the form: TRPOSn and TRDIRn override TREFPOS and TREFDIR, and TIMEOFFS, TIMEDEL, and TIMEPIXR are allowed (Sects. 9.4 and 9.2.3)
function readtime(cards, @nospecialize(problem); form::WCSForm = ImageForm(), table::Bool = !(form isa ImageForm))
    time = Dict{String, Union{Float64, String}}()
    named = Dict{String, String}()
    for keyword in WCSTIMEORDER
        type = WCSTIMEKEYWORDS[keyword]
        name = table ? key(form, keyword, 0, 0, ' ') : keyword
        k = findfirst(card -> card.key == name, cards)
        isnothing(k) && (name = keyword; k = findfirst(card -> card.key == keyword, cards))
        isnothing(k) && continue
        value = joinvalue(cards, k)
        #  (a keyword may have no value, Sect. 4.1.2.3)
        ismissing(value) && continue
        if type == String
            value isa AbstractString ? (time[keyword] = String(strip(value))) : problem("$name must be a character string, but its value is $(repr(value)). It is not used.")
        elseif value isa Real && !(value isa Bool) && (type == Float64 || isinteger(value))
            time[keyword] = Float64(value)
        else
            problem("$name must be $(type == Int ? "an integer" : "a floating-point number"), but its value is $(repr(value)). It is not used.")
        end
        named[keyword] = name
    end
    #  The reference position has three significant characters (Sect. 9.2.3), and the unit is one of Table 34 (Sect. 9.3)
    haskey(time, "TREFPOS") && verifyposition(named["TREFPOS"], time["TREFPOS"], problem)
    haskey(time, "TREFDIR") && verifydirection(named["TREFDIR"], time["TREFDIR"], problem)
    haskey(time, "TIMESYS") && uppercase(time["TIMESYS"]) == "TIME" && problem("TIMESYS must be a time scale, e.g., 'UTC', and not 'TIME' (Sect. 9.2.1). It is read as it is.")
    present(names) = any(card -> card.key in names && !ismissing(card.value), cards)
    present(WCSGEOCENTRIC) && present(WCSGEODETIC) && problem("The header has both OBSGEO-X, -Y, -Z and OBSGEO-B, -L, -H, but only one set of coordinates is allowed (Sect. 9.2.3). " *
        "It is read as it is.")
    haskey(time, "TIMEUNIT") && !(time["TIMEUNIT"] in WCSTIMEUNITS) && problem("TIMEUNIT must be one of $(join(WCSTIMEUNITS, ", ", ", or ")) (Table 34 of the standard), " *
        "but its value is $(repr(time["TIMEUNIT"])). It is read as it is.")
    haskey(time, "TIMEPIXR") && !(0 <= time["TIMEPIXR"] <= 1) && problem("TIMEPIXR must be from 0.0 to 1.0 (Sect. 9.4.2), but its value is $(time["TIMEPIXR"]). It is read as it is.")
    #  (TIMEOFFS, TIMEDEL, and TIMEPIXR are for tables, and must not be in an image, Sects. 9.4.1 and 9.4.2)
    table || for key in ("TIMEOFFS", "TIMEDEL", "TIMEPIXR")
        haskey(time, key) && problem("$key must be used in a table and not in an image (Sect. 9.4). It is read as it is.")
    end
    time
end

#  The reference position has three significant characters, and is case-sensitive (Sect. 9.2.3)
function verifyposition(name::AbstractString, value::AbstractString, @nospecialize(problem))
    first(value, 3) in WCSTIMEPOSITIONS || problem("$name must be one of the reference positions of Table 31 of the standard, e.g., 'TOPOCENTER' or 'BARYCENTER', " *
        "but its value is $(repr(value)). It is read as it is.")
    nothing
end

function verifydirection(name::AbstractString, value::AbstractString, @nospecialize(problem))
    occursin(WCSTIMEDIRECTION, value) || problem("$name must be the names of the longitude and the latitude, separated by a comma (Sect. 9.2.4), but its value is " *
        "$(repr(value)). It is read as it is.")
    nothing
end

#  The keywords of the columns that override TREFPOS and TREFDIR
const WCSTIMECOLUMNS = [r"^TRPOS\d{1,3}$" => verifyposition, r"^TRDIR\d{1,3}$" => verifydirection]

#  Warn about the time keywords of a header that are not those of a WCS
function verifytime(cards; table::Bool = false)
    any(card -> haskey(WCSTIMEKEYWORDS, card.key), cards) && readtime(cards, problem; table)
    for card in cards
        value = card.value
        ismissing(value) && continue
        card.key in WCSTIMENUMBERS && !(value isa Real && !(value isa Bool)) &&
            problem("$(card.key) must be a floating-point number, but its value is $(repr(value)). It is read as it is.")
        table || continue
        for (pattern, verifier) in WCSTIMECOLUMNS
            occursin(pattern, card.key) || continue
            value isa AbstractString ? verifier(card.key, String(strip(value)), problem) :
                problem("$(card.key) must be a character string, but its value is $(repr(value)). It is read as it is.")
        end
    end
    nothing
end

verifytime(::Type{<:AbstractHDU}, cards) = verifytime(cards)

#  The time keywords of a WCS from a dictionary, or a vector of pairs, of the keyword and the value
function maketime(given)
    made = Dict{String, Union{Float64, String}}()
    for (key, value) in given
        haskey(WCSTIMEKEYWORDS, key) || throw(ArgumentError("$(repr(key)) is not a global time keyword of a WCS (Sect. 9): $(join(WCSTIMEORDER, ", ", " or "))."))
        type = WCSTIMEKEYWORDS[key]
        (type == String ? value isa AbstractString : value isa Real && !(value isa Bool) && (type == Float64 || isinteger(value))) || throw(ArgumentError(
            "The time keyword $key of a WCS is $(type == String ? "a character string" : type == Int ? "an integer" : "a floating-point number"), but it is $(repr(value))."))
        made[key] = type == String ? String(value) : Float64(value)
    end
    made
end

#  The phase keywords of a WCS from a dictionary, or a vector of pairs, of :zero or :period and the axis, and the value
function makephase(given)
    made = Dict{Tuple{Symbol, Int}, Float64}()
    for (key, value) in given
        (key isa Tuple{Symbol, Integer} && key[1] in (:zero, :period) && key[2] >= 1) || throw(ArgumentError(
            "The keys of the phase keywords of a WCS are (:zero, i) for CZPHSia and (:period, i) for CPERIia, but a key is $(repr(key))."))
        made[(key[1], Int(key[2]))] = Float64(value)
    end
    made
end
