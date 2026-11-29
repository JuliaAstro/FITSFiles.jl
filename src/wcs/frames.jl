####    The reference frames of the spectral coordinates (Sect. 7 of Greisen et al. 2006, WCS Paper III)

#  A spectral coordinate is that of a frame of rest, SPECSYSa (Table 12 of Paper III), and the frequency, wavelength, or apparent radial velocity of the same radiation in another
#  frame differs by the Doppler shift of the velocity of the frames, which depends on the direction of the source, so it varies over the field (Sect. 7 and 10.2). The frames are
#  given as the velocity of the origin of each frame with respect to the barycenter, v_F, in the International Celestial Reference System, so that the frequency in the frame is
#
#      ν_F = ν_B γ_F (1 + v_F · n / c),   γ_F = 1 / sqrt(1 - |v_F|² / c²),
#
#  for the unit vector n to the source, and ν_B, the frequency that the barycenter has (the special relativistic formula for the observer that moves at v_F, as Paper III says in its
#  footnote 5). The frequency in frame B is that in frame A times g_B / g_A, for g_F = γ_F (1 + v_F · n / c), whatever the velocities are. The velocity of the Earth and the Sun are
#  those of the SOFA ephemeris (epv00), and of the observatory that of the rotation of the Earth, which the observatory position (OBSGEO-X, -Y, and -Z), and the date, MJD-AVG or
#  DATE-AVG, or MJD-OBS or DATE-OBS, give. The others are the velocities that Table 12 and its erratum give with respect to the Sun.

const WCSSPEEDOFLIGHT = 299792458.0
#  The astronomical unit in meters, and the angular rate of the rotation of the Earth in radians per second (IERS conventions)
const WCSASTRONOMICALUNIT = 149597870700.0
const WCSEARTHRATE = 7.292115e-5

#  The unit vector of the galactic longitude and latitude, in degrees, and the rotation of galactic Cartesian coordinates to those of the ICRS, which is the transpose of the matrix of
#  the Hipparcos catalogue (ESA 1997)
const WCSGALACTIC = [-0.0548755604162154 -0.8734370902348850 -0.4838350155487132; +0.4941094278755837 -0.4448296299600112 +0.7469822444972189; -0.8676661490190047 -0.1980763734312015 +0.4559837761750669]
unitvector(longitude, latitude) = [cosd(latitude) * cosd(longitude), cosd(latitude) * sind(longitude), sind(latitude)]
galactic(vector) = WCSGALACTIC' * vector

#  The velocity of the Sun with respect to the frames of Table 12 (m/s): the local standard of rest of the kinematic definition, which is 20 km/s toward the position at 18 hours and
#  +30 degrees of 1900, which is 18h03m50.29s and +30°00'16.8" in J2000, the dynamical definition, which is (9, 12, 7) km/s in galactic Cartesian coordinates (the erratum of Paper
#  III), the Galactic center, which the local standard of rest has 220 km/s from toward l = 90°, b = 0, the Local Group, 300 km/s toward the same direction, and the cosmic microwave
#  background dipole, 368 km/s toward l = 263.85°, b = 48.25°, which the barycenter has
const WCSSOLARMOTION = (
    LSRK = 20.0e3 * unitvector(15 * (18 + 3 / 60 + 50.29 / 3600), 30 + 16.8 / 3600),
    LSRD = 1.0e3 * galactic([9.0, 12.0, 7.0]),
    GALACTOC = 220.0e3 * galactic(unitvector(90.0, 0.0)),
    LOCALGRP = 300.0e3 * galactic(unitvector(90.0, 0.0)),
    CMBDIPOL = 368.0e3 * galactic(unitvector(263.85, 48.25)),
)

#  The frames that need the date, and the observatory: the frames of the Earth and the Sun, and those that are defined with respect to the Sun
const WCSFRAMEDATE = ["TOPOCENT", "GEOCENTR", "HELIOCEN", "LSRK", "LSRD", "GALACTOC", "LOCALGRP"]

#  The date of the observation as the two-part Julian date of its time scale, TIMESYS (UTC if it is not given), in the time scale of the Terrestrial Time, and the Universal Time
#  (which is the UTC, and not the UT1, which is within a second)
function framedates(keywords)
    mjd = !isnothing(keywords.mjdavg) ? keywords.mjdavg : !isnothing(keywords.dateavg) ? datetomjd(keywords.dateavg) :
        !isnothing(keywords.mjdobs) ? keywords.mjdobs : !isnothing(keywords.dateobs) ? datetomjd(keywords.dateobs) : nothing
    isnothing(mjd) && throw(ArgumentError("The velocity of the frames of the Earth and the Sun needs the date of the observation, MJD-AVG, DATE-AVG, MJD-OBS, or DATE-OBS, " *
        "which the WCS does not have."))
    scale = get(keywords.time, "TIMESYS", "UTC")
    scale in ("UTC", "TAI", "TT", "TDT", "TDB") || throw(ArgumentError("The date of the observation is in the time scale $(repr(scale)), but the velocity of the frames needs UTC, TAI, TT, or TDB."))
    utc = (2400000.5, mjd)
    tt = if scale == "UTC"
        tai = SOFA.utctai(utc...)
        t = SOFA.taitt(tai.day, tai.fraction)
        (t.day, t.fraction)
    elseif scale == "TAI"
        t = SOFA.taitt(utc...)
        (t.day, t.fraction)
    else
        utc
    end
    (tt = tt, ut = scale == "UTC" ? utc : tt)
end

#  The velocity of the Earth and of the Sun, which the heliocentric frame has, with respect to the barycenter, in m/s
function earthvelocities(dates)
    pvh, pvb = SOFA.epv00(dates.tt...)
    scale = WCSASTRONOMICALUNIT / 86400
    earth = collect(Float64, pvb[2]) * scale
    earth, earth - collect(Float64, pvh[2]) * scale
end

#  The velocity of the observatory, from the rotation of the Earth, in m/s in the celestial system: the position in the terrestrial system, OBSGEO-X, -Y, and -Z, is rotated by the
#  Earth rotation angle to the intermediate system, whose velocity is that of the rotation, and the celestial-to-intermediate matrix gives the celestial system. The polar motion
#  and the difference of the UT1 and the UTC, which are meters per second at most, are not applied.
function observatorystate(obsgeo, tt, ut)
    x, y, z = obsgeo
    era = SOFA.era00(ut...)
    c, s = cos(era), sin(era)
    intermediate = [c * x - s * y, s * x + c * y, z]
    velocity = WCSEARTHRATE * [-intermediate[2], intermediate[1], 0.0]
    rotation = collect(Float64, SOFA.c2i06a(tt...))'
    (rotation * intermediate, rotation * velocity)
end
function observatoryvelocity(keywords, dates)
    isnothing(keywords.obsgeo) && throw(ArgumentError("The velocity of the topocentric frame needs the position of the observatory, OBSGEO-X, OBSGEO-Y, and OBSGEO-Z, which the WCS does not have."))
    last(observatorystate(keywords.obsgeo, dates.tt, dates.ut))
end

#  The velocity of the frame with respect to the barycenter, which is zero for the barycenter, or `nothing` for the frame of the source, which is not a velocity
function framevelocity(frame::AbstractString, keywords, dates)
    frame == "BARYCENT" && return zeros(3)
    frame == "CMBDIPOL" && return -WCSSOLARMOTION.CMBDIPOL
    frame in WCSFRAMEDATE || throw(ArgumentError("The reference frame $(repr(frame)) is not one of the frames that have a velocity: $(join(vcat(WCSFRAMEDATE, ["BARYCENT", "CMBDIPOL"]), ", ", " or "))."))
    earth, sun = earthvelocities(dates)
    frame == "HELIOCEN" && return sun
    frame == "GEOCENTR" && return earth
    frame == "TOPOCENT" && return earth + observatoryvelocity(keywords, dates)
    #  (the local standard of rest and the others are the velocity of the Sun less the motion of the Sun with respect to them, and the Galactic center, the local standard of
    #  rest that is 220 km/s from it)
    frame == "GALACTOC" && return sun - WCSSOLARMOTION.LSRD - WCSSOLARMOTION.GALACTOC
    sun - WCSSOLARMOTION[Symbol(frame)]
end

#  A frame as the Doppler factor of its velocity, and the factor of the frame of the source: g = scale γ (1 + v · n / c)
struct FrameFactor
    velocity::Vector{Float64}
    scale::Float64
end
function (frame::FrameFactor)(n::AbstractVector)
    v = frame.velocity
    frame.scale * (1 + sum(v .* n) / WCSSPEEDOFLIGHT) / sqrt(1 - sum(abs2, v) / WCSSPEEDOFLIGHT^2)
end

#  The frame of the keywords as a factor: the source frame is that of the redshift ZSOURCEa in the frame SSYSSRCa, whose frequency is 1 + z times that of the frame
function framefactor(frame::AbstractString, keywords, dates)
    if frame == "SOURCE"
        (isnothing(keywords.zsource) || isnothing(keywords.ssyssrc)) && throw(ArgumentError("The source frame needs the redshift ZSOURCEa and its frame SSYSSRCa, which the WCS does not have."))
        return FrameFactor(framevelocity(keywords.ssyssrc, keywords, dates), 1 + keywords.zsource)
    end
    FrameFactor(framevelocity(frame, keywords, dates), 1.0)
end

#  The axes of the longitude and the latitude of the celestial coordinates of the WCS, whether they are galactic, and the unit vector of the celestial reference value in the ICRS, which the
#  velocity of the frames and the light time of the reference positions need for the direction of the source: the axes must be equatorial (ICRS, or FK5 of the equinox 2000) or galactic
function celestialreference(wcs::WCS, purpose::AbstractString)
    keywords = NamedTuple{fieldnames(WCS)[1:fieldcount(WCS) - 2]}(keywordsof(wcs))
    celestial = celestialaxes(keywords)
    isnothing(celestial) && throw(ArgumentError("The WCS has no celestial axes, whose directions give $purpose."))
    longitude, latitude = celestial[1:2]
    equatorial = occursin(r"^RA", wcs.ctype[longitude])
    galacticaxes = occursin(r"^GLON", wcs.ctype[longitude])
    (equatorial || galacticaxes) || throw(ArgumentError("The celestial axes are $(repr(first(splitctype(wcs.ctype[longitude])))) and $(repr(first(splitctype(wcs.ctype[latitude])))), but " *
        "they must be equatorial (RA and DEC) or galactic (GLON and GLAT) to give the direction of the source."))
    equatorial && !(wcs.radesys == "ICRS" || (wcs.radesys == "FK5" && wcs.equinox == 2000.0)) && throw(ArgumentError("The equatorial coordinates are $(wcs.radesys) " *
        "$(isnothing(wcs.equinox) ? "" : "of the equinox $(wcs.equinox) ")but they must be ICRS, or FK5 of the equinox 2000, to give the direction of the source."))
    #  (the reference direction is the celestial reference value, in the system of the axes)
    reference = unitvector(wcs.crval[longitude], wcs.crval[latitude])
    galacticaxes && (reference = galactic(reference))
    longitude, latitude, galacticaxes, reference
end

#  The conversion of a spectral coordinate S, in the units of CUNIT, to the frequency, and the converse, with the rest frequency or wavelength, through the variable P that the
#  type is linearly related to (Table 1 of Paper III)
function spectraltofrequency(T, P, scale, rest, value)
    spectralconvert(P, WC.Frequency, spectralconvert(T, P, value * scale, rest), rest)
end
function spectralfromfrequency(T, P, scale, rest, value)
    spectralconvert(P, T, spectralconvert(WC.Frequency, P, value, rest), rest) / scale
end

#  The shift of the frame of the spectral axis, for the axes of the spectral coordinate, the longitude, and the latitude of the world coordinates
struct FrameShift{T, P}
    axes::NTuple{3, Int}
    galactic::Bool
    scale::Float64
    rest::Tuple{Union{Nothing, Float64}, Union{Nothing, Float64}}
    reference::Vector{Float64}
    from::FrameFactor
    observed::FrameFactor
    to::FrameFactor
end

#  The factor of the frequency of a pixel of the direction n: the plane of the image has the frequency of the frame of the observation, SSYSOBSa, which the coordinate at the
#  reference direction gives, and the coordinate at the direction is the plane in the frame of the result
function (shift::FrameShift)(n::AbstractVector)
    nref = shift.reference
    (shift.observed(nref) / shift.from(nref)) * (shift.to(n) / shift.observed(n))
end

#  The direction of the world coordinates of the longitude and latitude, in degrees, in the ICRS
function framedirection(shift::FrameShift, world::AbstractVector)
    n = unitvector(world[shift.axes[2]], world[shift.axes[3]])
    shift.galactic ? galactic(n) : n
end

#  The spectral coordinate of the frame of the result for the one of the keywords at the world coordinates `world`, and the converse
function shiftworld!(shift::FrameShift{T, P}, world::Vector{Float64}, inverse::Bool) where {T, P}
    factor = shift(framedirection(shift, world))
    i = shift.axes[1]
    ν = spectraltofrequency(T, P, shift.scale, shift.rest, world[i])
    world[i] = spectralfromfrequency(T, P, shift.scale, shift.rest, inverse ? ν / factor : ν * factor)
    world
end

#  The transformation of the pixel to the world coordinates of the WCS, and its inverse, of the frame of the spectral coordinate: the world coordinates have the spectral coordinate
#  of the new frame
struct ReframedForward{F, S} <: DerivedTransform
    inner::F
    shift::S
end
(t::ReframedForward)(pixel::AbstractVector) = shiftworld!(t.shift, Vector{Float64}(t.inner(pixel)), false)
struct ReframedBackward{B, S} <: DerivedTransform
    inner::B
    shift::S
end
(t::ReframedBackward)(world::AbstractVector) = t.inner(shiftworld!(t.shift, Vector{Float64}(world), true))

"""
    reframe(wcs::WCS, frame)

The [`WCS`](@ref) whose spectral coordinate is that of the reference `frame`, a value of Table 12 of Paper III (`"LSRK"`, `"BARYCENT"`, `"TOPOCENT"`, ...), instead of its `SPECSYS`.
The coordinates of the pixels of the image are those of the frame of the observation, `SSYSOBS` (`TOPOCENT` if it is not given), which have no variation over the image, and the
reference value and the increment are those of `SPECSYS` at the reference point (Sect. 7 and 10.2 of Paper III), so the new frequency, wavelength, or velocity of a pixel is that of the
frame, which differs by the Doppler shift of the velocity of the frames in the direction of the celestial coordinates of the pixel, and varies over the field. The inverse of the result
is the transformation of the world coordinates in the new frame to the pixels.

The velocity of the Earth and the Sun are those of the SOFA ephemeris, and the frames that are defined with respect to the Sun are those of Table 12 (the velocity of the kinematic
local standard of rest, `LSRK`, is 20 km/s toward `18h03m50.29s +30°00'16.8"`, that of the dynamic one, `LSRD`, is (9, 12, 7) km/s in galactic Cartesian coordinates, that of the
Galactic center, `GALACTOC`, is 220 km/s from it, that of the Local Group, `LOCALGRP`, is 300 km/s toward the same direction, and the cosmic microwave background, `CMBDIPOL`, is 368 km/s
toward `l = 263.85°, b = 48.25°`). The frames of the Earth and the Sun need the date of the observation, `MJD-AVG`, `DATE-AVG`, `MJD-OBS`, or `DATE-OBS`, in the time scale `TIMESYS`
(UTC if it is not given), and the topocentric frame needs the position of the observatory, `OBSGEO-X`, `-Y`, and `-Z`. The frame of the source, `SOURCE`, is that of the redshift `ZSOURCE`
in the frame `SSYSSRC`. The celestial coordinates are equatorial (ICRS, or FK5 of the equinox 2000) or galactic. The frequency, and the velocity, are those of the special relativistic
Doppler shift.

The keywords of the result are those of the WCS, except `specsys`, and not those of its transformation, so its cards are not made: it is an error to give it to an HDU.

```julia
julia> w = hdu.wcs.default;    # SPECSYS = 'TOPOCENT', CTYPE3 = 'VRAD', OBSGEO-X, -Y, -Z, and DATE-OBS

julia> reframe(w, "LSRK")([10.0, 20.0, 5.0])    # the radio velocity of the pixel in the kinematic local standard of rest
```
"""
function reframe(wcs::WCS, frame::AbstractString)
    frame = String(frame)
    isnothing(wcs.specsys) && throw(ArgumentError("The WCS does not have SPECSYS, the reference frame of its spectral coordinate."))
    frame == wcs.specsys && return wcs
    spectral = [i for (i, ctype) in enumerate(wcs.ctype) if haskey(WCSSPECTRAL, splitctype(ctype)[1])]
    isempty(spectral) && throw(ArgumentError("The WCS has no spectral axis, whose CTYPE is one of $(join(sort!(collect(keys(WCSSPECTRAL))), ", ", " or "))."))
    length(spectral) > 1 && throw(ArgumentError("The WCS has the spectral axes $(join(spectral, ", ", " and ")), but the frame is that of one of them."))
    longitude, latitude, galacticaxes, reference = celestialreference(wcs, "the velocity of the frames")
    #  The velocity of the frames, which need the date if they are those of the Earth and the Sun
    observed = wcs.ssysobs
    frames = (wcs.specsys, observed, frame)
    needsdate = any(f -> f in WCSFRAMEDATE || (f == "SOURCE" && !isnothing(wcs.ssyssrc) && wcs.ssyssrc in WCSFRAMEDATE), frames)
    dates = needsdate ? framedates(wcs) : nothing
    factors = [framefactor(f, wcs, dates) for f in frames]
    #  The conversions of the spectral coordinate to the frequency
    i = only(spectral)
    coordinate = splitctype(wcs.ctype[i])[1]
    T, P, unit = WCSSPECTRAL[coordinate]
    scale = Logging.with_logger(Logging.NullLogger()) do
        spectralscale(wcs.cunit[i], unit, i)
    end
    rest = spectralrest(wcs)
    shift = FrameShift{T, P}((i, longitude, latitude), galacticaxes, scale, rest, reference, factors...)
    fields = Any[keywordsof(wcs)...]
    fields[findfirst(==(:specsys), fieldnames(WCS))] = frame
    WCS(fields..., ReframedForward(wcs.forward, shift), ReframedBackward(wcs.backward, shift))
end
