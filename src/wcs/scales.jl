####    The time scales and units of the time axis (Sect. 4.1.1 and 4.2 of Rots et al. 2015, WCS Paper VII)

#  The world coordinate of a time axis is the time since the reference time (MJDREF, JDREF, or DATEREF), in the time scale of the axis (Table 30 of the standard, Table 2 of Paper VII),
#  in the unit CUNIT, or TIMEUNIT (Table 34), and the reference time has no scale of its own: it is the same number of days in every scale (Sect. 4.1.2). The instant of a pixel in
#  one scale is the reference time and the elapsed time, and in another scale it is the instant of the first scale in that scale, so the world coordinate in the other scale is the
#  time of that instant since the same reference time, in the unit that was asked for. The conversions of the scales are those of SOFA (via TAI): TAI and its synonym IAT, TT and its
#  synonyms TDT and ET, GPS, which is 19 s behind TAI, UTC and its synonym GMT, UT1, TCG, TDB, and TCB. The reference position of the time (Sect. 4.1.3) is that where the time is valid, and the time at another position is the time plus the light time
#  between the two along the reference direction (Sect. 4.1.4), (r_A - r_B) · n / c for the unit vector n to the source, in the barycentric system, where the position of the Earth
#  and the Sun are those of the SOFA ephemeris, that of the Moon is its model, and the observatory is that of OBSGEO-X, -Y, and -Z. The relativistic delays of the Sun are not applied.

#  The number of seconds in the units of Table 34: the year of 365.25 days is a and yr, the century is cy, and the tropical and Besselian years are those of the formulas of Sect. 4.2
#  at J2000 and J1900
const WCSTIMEUNITSECONDS = Dict("s" => 1.0, "min" => 60.0, "h" => 3600.0, "d" => 86400.0, "a" => 365.25 * 86400, "yr" => 365.25 * 86400, "cy" => 36525.0 * 86400,
    "ta" => 365.24219040211236 * 86400, "Ba" => 365.2421987817 * 86400)

#  The time scales that the conversion knows, with their synonyms, which are the scale that SOFA has: the first is the canonical name
const WCSTIMESYNONYMS = Dict("IAT" => "TAI", "TDT" => "TT", "ET" => "TT", "GMT" => "UTC")
const WCSTIMECONVERTED = ["TAI", "TT", "GPS", "UTC", "UT1", "TCG", "TDB", "TCB"]

#  The canonical time scale of the name, which has no realization (`TT(TAI)` is `TT`), or an error for the scale that has no conversion, `LOCAL`, or is not one
function canonicalscale(name::AbstractString)
    scale = uppercase(strip(first(split(name, '('))))
    scale = get(WCSTIMESYNONYMS, scale, scale)
    scale == "LOCAL" && throw(ArgumentError("The time scale LOCAL is a local clock, with no conversion to another time scale (Sect. 4.1.1 of Paper VII)."))
    scale in WCSTIMECONVERTED || throw(ArgumentError("The time scale $(repr(name)) is not one that has a conversion: $(join(vcat(WCSTIMECONVERTED, sort!(collect(keys(WCSTIMESYNONYMS)))), ", ", " or "))."))
    scale
end

#  What the conversion of the scales needs besides the instant: the position of the observatory for the topocentric terms of TDB, which is the geocenter if it is not given, and the
#  difference of UT1 and UTC in seconds for UT1, which the time of the observation does not give
struct TimeContext
    observatory::Union{Nothing, NTuple{3, Float64}}
    dut1::Union{Nothing, Float64}
end

instant(t) = (t.day, t.fraction)

#  The difference TDB − TT in seconds at the instant (the model of SOFA, whose topocentric terms are those of the observatory, from the longitude, the distance from the axis, and the
#  height over the equatorial plane in km)
function tdbminustt(jd, context::TimeContext)
    ut = mod(mod(jd[1], 1) + mod(jd[2], 1) + 0.5, 1)
    x, y, z = isnothing(context.observatory) ? (0.0, 0.0, 0.0) : context.observatory
    SOFA.dtdb(jd[1], jd[2], ut, atan(y, x), hypot(x, y) / 1000, z / 1000)
end

#  The reference positions of Table 3 that have a position (the first three characters are the significant ones, Sect. 4.1.3), and those that do not
const WCSPOSITIONNAMES = Dict("TOP" => "TOPOCENTER", "GEO" => "GEOCENTER", "BAR" => "BARYCENTER", "HEL" => "HELIOCENTER", "EMB" => "EMBARYCENTER")
const WCSPOSITIONOTHERS = ["REL", "CUS", "GAL", "MER", "VEN", "MAR", "JUP", "SAT", "URA", "NEP"]

function canonicalposition(name::AbstractString)
    key = uppercase(first(strip(name), 3))
    haskey(WCSPOSITIONNAMES, key) && return WCSPOSITIONNAMES[key]
    key in WCSPOSITIONOTHERS && throw(ArgumentError("The time reference position $(repr(name)) has no position: the positions are $(join(sort!(collect(values(WCSPOSITIONNAMES))), ", ", " and "))."))
    throw(ArgumentError("The time reference position $(repr(name)) is not one of Table 3 of Paper VII: the positions that the conversion knows are $(join(sort!(collect(values(WCSPOSITIONNAMES))), ", ", " and "))."))
end

#  The position of the reference position at the instant, in meters in the barycentric system of the ICRS, for the Terrestrial Time `tt` (which gives the ephemeris within a millisecond,
#  and the position of the Earth moves 30 m in it), and the Universal Time for the rotation of the Earth
const WCSEARTHMOONMASSES = 81.30056907419062
function positionvector(name::AbstractString, tt, ut, context::TimeContext)
    name == "BARYCENTER" && return zeros(3)
    pvh, pvb = SOFA.epv00(tt...)
    earth = collect(Float64, pvb[1]) * WCSASTRONOMICALUNIT
    name == "GEOCENTER" && return earth
    name == "HELIOCENTER" && return earth - collect(Float64, pvh[1]) * WCSASTRONOMICALUNIT
    name == "EMBARYCENTER" && return earth + collect(Float64, SOFA.moon98(tt...)[1]) * WCSASTRONOMICALUNIT / (1 + WCSEARTHMOONMASSES)
    isnothing(context.observatory) && throw(ArgumentError("The time reference position TOPOCENTER needs the position of the observatory, OBSGEO-X, OBSGEO-Y, and OBSGEO-Z, which the WCS does not have."))
    earth + first(observatorystate(context.observatory, tt, ut))
end

#  The first day of the UTC of SOFA, which has no leap seconds, or drift seconds, before 1960-01-01 (JD 2436934.5)
const WCSUTCSTART = 2436934.5

#  The conversions of UTC and TAI of SOFA, whose two-part Julian dates are those of the instants, which are an error before the UTC has a definition, instead of the
#  failed assertion of SOFA
function checkutc(jd)
    sum(jd) >= WCSUTCSTART || throw(ArgumentError("The Modified Julian Date $(sum(jd) - WCSMJDZERO) is before 1960-01-01 (36934), from which the UTC of SOFA is defined, " *
        "so it cannot be converted to or from another time scale."))
    jd
end
utctotai(jd) = SOFA.utctai(checkutc(jd)...)
taitoutc(jd) = SOFA.taiutc(checkutc(jd)...)

#  The instant of the scale in TAI, and the instant of TAI in the scale, as the two-part Julian date
function totai(scale::AbstractString, jd, context::TimeContext)
    scale == "TAI" && return jd
    scale == "TT" && return instant(SOFA.tttai(jd...))
    scale == "GPS" && return (jd[1], jd[2] + 19 / 86400)
    scale == "UTC" && return instant(utctotai(jd))
    if scale == "UT1"
        isnothing(context.dut1) && throw(ArgumentError("The conversion of UT1 needs UT1 − UTC in seconds, dut1, which the keywords of the WCS do not have."))
        return totai("UTC", instant(SOFA.ut1utc(jd..., context.dut1)), context)
    end
    scale == "TCG" && return totai("TT", instant(SOFA.tcgtt(jd...)), context)
    if scale == "TDB"
        #  (the difference of TDB and TT is that of the instant, which the TDB date gives within a millisecond)
        return totai("TT", instant(SOFA.tdbtt(jd..., tdbminustt(jd, context))), context)
    end
    totai("TDB", instant(SOFA.tcbtdb(jd...)), context)
end

function fromtai(scale::AbstractString, jd, context::TimeContext)
    scale == "TAI" && return jd
    scale == "TT" && return instant(SOFA.taitt(jd...))
    scale == "GPS" && return (jd[1], jd[2] - 19 / 86400)
    scale == "UTC" && return instant(taitoutc(jd))
    if scale == "UT1"
        isnothing(context.dut1) && throw(ArgumentError("The conversion of UT1 needs UT1 − UTC in seconds, dut1, which the keywords of the WCS do not have."))
        return instant(SOFA.utcut1(fromtai("UTC", jd, context)..., context.dut1))
    end
    scale == "TCG" && return instant(SOFA.tttcg(fromtai("TT", jd, context)...))
    if scale == "TDB"
        tt = fromtai("TT", jd, context)
        return instant(SOFA.tttdb(tt..., tdbminustt(tt, context)))
    end
    instant(SOFA.tdbtcb(fromtai("TDB", jd, context)...))
end

#  The shift of the time scale and unit of the time axis: the axis, the scales and the seconds of the units of the keywords and of the result, and the reference time as the Julian date
struct TimeShift
    axis::Int
    from::String
    to::String
    fromunit::Float64
    tounit::Float64
    reference::NTuple{2, Float64}
    context::TimeContext
    fromposition::String
    toposition::String
    direction::Vector{Float64}
end

#  The light time in seconds from the reference position of the keywords to the other one for the instant of the scale of the keywords, which the time at the other position has added:
#  the time that the wavefront from the direction n reaches the position is earlier, by r · n / c, if the position is toward the source
function lighttime(shift::TimeShift, jd)
    shift.fromposition == shift.toposition && return 0.0
    tai = totai(shift.from, jd, shift.context)
    tt = fromtai("TT", tai, shift.context)
    utc = fromtai("UTC", tai, shift.context)
    ut = isnothing(shift.context.dut1) ? utc : instant(SOFA.utcut1(utc..., shift.context.dut1))
    delta = positionvector(shift.fromposition, tt, ut, shift.context) - positionvector(shift.toposition, tt, ut, shift.context)
    sum(delta .* shift.direction) / WCSSPEEDOFLIGHT
end

#  The world coordinate of the other scale and unit, for the instant of the reference time and the time since it, whose scale is that of the keywords, and the converse
function shifttime(shift::TimeShift, t::Float64, inverse::Bool)
    r1, r2 = shift.reference
    if !inverse
        jd = (r1, r2 + t * shift.fromunit / 86400)
        jd = (jd[1], jd[2] + lighttime(shift, jd) / 86400)
        out = shift.from == shift.to ? jd : fromtai(shift.to, totai(shift.from, jd, shift.context), shift.context)
        return ((out[1] - r1) + (out[2] - r2)) * 86400 / shift.tounit
    end
    #  (the converse converts the scale, and takes the light time from the instant of the scale of the keywords, which is the instant that it gives: the fixed point of the converse)
    jd = (r1, r2 + t * shift.tounit / 86400)
    jd = shift.from == shift.to ? jd : fromtai(shift.from, totai(shift.to, jd, shift.context), shift.context)
    x = jd
    for _ in 1:3
        x = (jd[1], jd[2] - lighttime(shift, x) / 86400)
    end
    ((x[1] - r1) + (x[2] - r2)) * 86400 / shift.fromunit
end

#  The transformation of the pixel to the world coordinates of the time axis, and its inverse, in the other scale and unit
struct RetimedForward{F} <: DerivedTransform
    inner::F
    shift::TimeShift
end
function (t::RetimedForward)(pixel::AbstractVector)
    world = Vector{Float64}(t.inner(pixel))
    world[t.shift.axis] = shifttime(t.shift, world[t.shift.axis], false)
    world
end
struct RetimedBackward{B} <: DerivedTransform
    inner::B
    shift::TimeShift
end
function (t::RetimedBackward)(world::AbstractVector)
    world = Vector{Float64}(world)
    world[t.shift.axis] = shifttime(t.shift, world[t.shift.axis], true)
    t.inner(world)
end

"""
    retime(wcs::WCS; scale = nothing, unit = nothing, position = nothing, direction = nothing, dut1 = nothing)

The [`WCS`](@ref) whose time axis has the time `scale`, the `unit`, and the reference `position`, instead of those of the keywords: a time scale of Table 30 of the standard, e.g., `"TT"`, `"UTC"`, `"TDB"`, and
a unit of Table 34, `"s"`, `"min"`, `"h"`, `"d"`, `"a"`, `"yr"`, `"cy"`, `"ta"`, or `"Ba"`. The world coordinate of the axis is the time since the reference time (`MJDREF`, `JDREF`, or
`DATEREF`), which is the same time in every scale (Sect. 4.1.2 of Paper VII): the instant of the time since it in the scale of the keywords is converted to the instant in the other scale,
and the result is the time of that instant since the reference time, in the unit. The scale of the keywords is that of `CTYPE` of the axis, or `TIMESYS` (UTC) if `CTYPE` is `TIME`, and
the unit is `CUNIT`, or `TIMEUNIT` (s). The conversions are those of SOFA, through TAI: `TAI` (`IAT`), `TT` (`TDT`, `ET`), `GPS` (TAI − 19 s), `UTC` (`GMT`), `UT1`, `TCG`, `TDB`, and `TCB`.
The leap seconds of the UTC are those of SOFA, and the difference of the TDB and the TT, which depends on the position, is that of the SOFA model for
the observatory (`OBSGEO-X`, `-Y`, and `-Z`), or the geocenter if the WCS has none. UT1 − UTC in seconds, `dut1`, is needed for `UT1`.

The reference `position` (Table 3 of Paper VII) is where the time is valid: `"TOPOCENTER"` (`TREFPOS` of the WCS if it has none, the default), `"GEOCENTER"`, `"BARYCENTER"`, `"HELIOCENTER"`, or `"EMBARYCENTER"` (the
first three characters are the significant ones). The time at another position is the time plus the light time between the positions along the reference direction, `(r_A - r_B) · n / c`, with the positions of
the SOFA ephemeris (the observatory is `OBSGEO-X`, `-Y`, and `-Z`, and the Earth-Moon barycenter is from the SOFA model of the Moon), whose unit vector `n` to the source is the `direction`,
`(longitude, latitude)` in degrees of the ICRS, or the celestial reference value of the WCS if it is not given (`TREFDIR` refers to keywords that the WCS does not have). The relativistic delays of the Sun
are not applied. The inverse of the result is the transformation of the world coordinates in the new scale, unit, and position to the pixels.

The keywords of the result are those of the WCS, except the `CUNIT` and the `CTYPE` or `TIMESYS` of the time axis, and the `TREFPOS`, and not those of its transformation, so its cards are not made: it is an
error to give it to an HDU.

```julia
julia> w = hdu.wcs.default;    # CTYPE3 = 'UTC', CUNIT3 = 's', MJDREF = 54746.0

julia> retime(w; scale = "TT", unit = "d")([1.0, 1.0, 12.0])[3]    # the time of the 12th frame in days of TT since the reference time
```
"""
function retime(wcs::WCS; scale = nothing, unit = nothing, position = nothing, direction = nothing, dut1 = nothing)
    isnothing(scale) && isnothing(unit) && isnothing(position) && return wcs
    axes = timeaxes(wcs)
    isempty(axes) && throw(ArgumentError("The WCS has no time axis, whose CTYPE is TIME or one of the time scales of Table 30 of the standard."))
    i = only(axes)
    ctypescale = timescale(wcs.ctype[i])
    from = canonicalscale(ctypescale == "TIME" ? get(wcs.time, "TIMESYS", "UTC") : wcs.ctype[i])
    to = isnothing(scale) ? from : canonicalscale(scale)
    currentunit = !isempty(strip(wcs.cunit[i])) ? strip(wcs.cunit[i]) : get(wcs.time, "TIMEUNIT", "s")
    haskey(WCSTIMEUNITSECONDS, currentunit) || throw(ArgumentError("The unit of the time axis is $(repr(currentunit)), but it must be one of $(join(sort!(collect(keys(WCSTIMEUNITSECONDS))), ", ", " or ")) (Table 34 of the standard)."))
    newunit = isnothing(unit) ? currentunit : String(unit)
    haskey(WCSTIMEUNITSECONDS, newunit) || throw(ArgumentError("The unit $(repr(newunit)) is not one of $(join(sort!(collect(keys(WCSTIMEUNITSECONDS))), ", ", " or ")) (Table 34 of the standard)."))
    mjd, fraction = timereference(wcs)
    context = TimeContext(wcs.obsgeo, isnothing(dut1) ? nothing : Float64(dut1))
    #  The reference positions, and the direction of the light time, which the keywords of the celestial axes give if it is not asked for, if the positions are not the same
    fromposition = isnothing(position) ? "" : canonicalposition(get(wcs.time, "TREFPOS", "TOPOCENTER"))
    toposition = isnothing(position) ? "" : canonicalposition(position)
    n = Float64[]
    if fromposition != toposition
        if isnothing(direction)
            n = celestialreference(wcs, "the reference direction of the time")[4]
        else
            (direction isa Union{Tuple, AbstractVector} && length(direction) == 2 && all(x -> x isa Real, direction)) || throw(ArgumentError(
                "The direction is the longitude and the latitude in degrees of the ICRS, (longitude, latitude), but it is $(repr(direction))."))
            n = unitvector(Float64(direction[1]), Float64(direction[2]))
        end
    end
    shift = TimeShift(i, from, to, WCSTIMEUNITSECONDS[currentunit], WCSTIMEUNITSECONDS[newunit], (WCSMJDZERO + mjd, fraction), context, fromposition, toposition, n)
    fields = Any[keywordsof(wcs)...]
    names = fieldnames(WCS)
    #  (the keywords of the time axis are the unit, and the scale, which the coordinate type has, or TIMESYS if the coordinate type is TIME)
    cunit = copy(wcs.cunit)
    cunit[i] = newunit
    fields[findfirst(==(:cunit), names)] = cunit
    if !isnothing(position)
        time = copy(wcs.time)
        time["TREFPOS"] = toposition
        fields[findfirst(==(:time), names)] = time
    end
    if !isnothing(scale)
        if ctypescale == "TIME"
            time = copy(fields[findfirst(==(:time), names)])
            time["TIMESYS"] = to
            fields[findfirst(==(:time), names)] = time
        else
            ctype = copy(wcs.ctype)
            ctype[i] = to
            fields[findfirst(==(:ctype), names)] = ctype
        end
    end
    WCS(fields..., RetimedForward(wcs.forward, shift), RetimedBackward(wcs.backward, shift))
end
